/*
================================================================
Projeto.....: Project Mimikyu
Query.......: 5405 - F1-A1: fundação do histórico patrimonial prospectivo (saídas de exemplar,
              referência diária de preço por variante, verificação de inventário, execuções,
              guardas de inventário, rotina de captura e eliminação por inventário)
Versão......: 1.0 (2026-12-04, DASH-V1-F1-A1-BUILD-01, rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Execução só pelo executor por arquivo (F1A1_MANIFEST.txt),
              com PRE aprovado, auditoria independente e autorização expressa do proprietário.
Contrato....: dashboard-product-contract.md §§34-38; README.md do pacote.
Cria........: internal.f1_settings                 instante de ativação (linha única)
              internal.f1_capture_run              execuções (operacional, 400 dias, sem dado pessoal)
              internal.f1_competence               um registro por dia de competência: CAPTURED ou GAP
              internal.f1_variant_reference        referência diária por variante (compartilhada, imutável)
              internal.f1_physical_card_exit       saídas de exemplar (pessoal, por inventário)
              internal.f1_inventory_check          verificação diária por inventário (pessoal)
              internal.f1_history_floor            marco de reinício após eliminação (pessoal)
              internal.f1_reference_at(timestamptz, uuid[])   regra da 3989 com filtro de conhecimento
              internal.f1_rule_fingerprint()                  impressão da regra
              internal.f1_inventory_position(uuid, timestamptz) posição reconstruída
              internal.f1_open_transactions(timestamptz)       barreira de consistência
              internal.f1_capture(text)                        rotina diária ('RUN' | 'DRY_RUN')
              internal.f1_purge_inventory_history(uuid, text)  eliminação por inventário
              gatilhos em public.physical_card: saída (AFTER DELETE por instrução), identidade imutável
              (BEFORE UPDATE), TRUNCATE recusado; REVOKE TRUNCATE de service_role.
Não altera..: 3989, get_cards_pricing_summary, pricing_latest_manual_price, RPCs de inventário,
              gatilhos existentes de physical_card, barreira 5389. Nenhum agendamento (fica na 5406).
Semântica...: competência D = dia civil de America/Sao_Paulo; corte = 00:00 de D+1. Exemplar pertence
              a D se a transação que o criou começou antes do corte e foi confirmada; saída idem
              (now() = início da transação). Preço conhecido = created_at < corte. NÃO equivale ao
              estado confirmado à meia-noite (track_commit_timestamp desligado).
Atomicidade.: tudo numa transação; postcheck interno. Reversão: ROLLBACK_5405.sql (só sem histórico).
================================================================
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if to_regclass('internal.f1_settings') is not null
     or to_regclass('internal.f1_capture_run') is not null
     or to_regclass('internal.f1_competence') is not null
     or to_regclass('internal.f1_variant_reference') is not null
     or to_regclass('internal.f1_physical_card_exit') is not null
     or to_regclass('internal.f1_inventory_check') is not null
     or to_regclass('internal.f1_history_floor') is not null
     or to_regprocedure('internal.f1_reference_at(timestamp with time zone, uuid[])') is not null
     or to_regprocedure('internal.f1_capture(text)') is not null
     or exists (select 1 from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass and t.tgname like 'trg_f1_%') then
    raise exception 'PRECHECK 5405: JÁ APLICADA ou ESTADO DIVERGENTE';
  end if;
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_card_variants_pricing_summary(uuid[])')) is distinct from 'e253fcc5613bbef1181c6564b56f5b8a'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_cards_pricing_summary(uuid[])')) is distinct from '7bc92ffacc3773ee92a25dba46e1fe39'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.pricing_latest_manual_price(uuid, uuid)')) is distinct from 'c7611dc8e0bf8271f2358b3d67c6892f' then
    raise exception 'PRECHECK 5405: funções de preço diferem do canônico';
  end if;
  if (select string_agg(t.tgname, ',' order by t.tgname) from pg_catalog.pg_trigger t
      where t.tgrelid = 'public.physical_card'::regclass and not t.tgisinternal)
     is distinct from 'trg_guard_card_variant_active,trg_physical_card_binder_position_guard,trg_physical_card_set_updated_at' then
    raise exception 'PRECHECK 5405: gatilhos de physical_card diferem do retrato';
  end if;
  if pg_catalog.has_schema_privilege('authenticated', 'internal', 'USAGE')
     or pg_catalog.has_schema_privilege('anon', 'internal', 'USAGE')
     or pg_catalog.has_schema_privilege('service_role', 'internal', 'USAGE') then
    raise exception 'PRECHECK 5405: schema internal acessível a cliente';
  end if;
  if pg_catalog.current_setting('track_commit_timestamp') <> 'off'
     or not exists (select 1 from pg_catalog.pg_timezone_names where name = 'America/Sao_Paulo') then
    raise exception 'PRECHECK 5405: premissa temporal divergente';
  end if;
end;
$pre$;

-- Trava: nenhuma escrita concorrente em physical_card entre o instante de ativação e a instalação
-- do gatilho de saída (conflita com ROW EXCLUSIVE). Ocupado → 55P03, nada persiste.
lock table public.physical_card in share row exclusive mode nowait;

-- ---------------------------------------------------------------------------------------------
-- 1. Estruturas (schema internal: fora da API; RLS ligado, sem política, sem privilégio de cliente)
-- ---------------------------------------------------------------------------------------------

create table internal.f1_settings (
  id           smallint    primary key,
  activated_at timestamptz not null,
  constraint chk_f1_settings_single check (id = 1)
);

insert into internal.f1_settings (id, activated_at) values (1, clock_timestamp());

create table internal.f1_capture_run (
  id                    uuid        primary key default gen_random_uuid(),
  competence_day        date        not null,
  cutoff_at             timestamptz not null,
  started_at            timestamptz not null default clock_timestamp(),
  finished_at           timestamptz null,
  status                text        not null,
  open_transactions     integer     null,
  parity_checked        integer     null,
  parity_divergent      integer     null,
  changed_after_cutoff  integer     null,
  unexplained_changes   integer     null,
  variants_captured     integer     null,
  inventories_checked   integer     null,
  inventories_divergent integer     null,
  error_sqlstate        text        null,
  error_code            text        null,
  constraint chk_f1_run_status check (status in ('RUNNING', 'CAPTURED', 'ALREADY_CAPTURED', 'BLOCKED_OPEN_TX', 'SKIPPED_CONCURRENT',
                                                 'OUTSIDE_WINDOW', 'WINDOW_CLOSED', 'BEFORE_ACTIVATION', 'FAILED')),
  constraint chk_f1_run_finished check (finished_at is null or finished_at >= started_at),
  constraint chk_f1_run_error_code check (error_code is null or error_code ~ '^F1_[A-Z_]{1,40}$')
);

create index ix_f1_run_day on internal.f1_capture_run (competence_day, started_at);

create table internal.f1_competence (
  competence_day        date        primary key,
  status                text        not null,
  cutoff_at             timestamptz not null,
  run_id                uuid        null,
  captured_at           timestamptz not null default clock_timestamp(),
  rule_fingerprint      text        null,
  variants_count        integer     null,
  priced_count          integer     null,
  variant_basis_count   integer     null,
  fallback_auto_count   integer     null,
  manual_count          integer     null,
  no_price_count        integer     null,
  zero_price_count      integer     null,
  state_changed_count   integer     null,
  sum_control_cents     bigint      null,
  parity_checked        integer     null,
  parity_divergent      integer     null,
  unexplained_changes   integer     null,
  inventories_checked   integer     null,
  inventories_divergent integer     null,
  gap_reason            text        null,
  constraint chk_f1_comp_status check (status in ('CAPTURED', 'GAP')),
  constraint chk_f1_comp_captured check (status <> 'CAPTURED' or (run_id is not null and rule_fingerprint ~ '^[0-9a-f]{32}$'
                                          and variants_count > 0 and parity_divergent = 0 and unexplained_changes = 0)),
  constraint chk_f1_comp_gap check (status <> 'GAP' or (gap_reason is not null and variants_count is null))
);

create table internal.f1_variant_reference (
  competence_day             date          not null,
  card_variant_id            uuid          not null,
  card_id                    uuid          not null,
  has_pricing                boolean       not null,
  brl_amount                 numeric(14,2) null,
  source_amount              numeric(12,2) null,
  source_currency            text          null,
  fx_status                  text          null,
  price_basis                text          null,
  price_origin               text          null,
  printing_label             text          null,
  observed_at                timestamptz   null,
  observation_id             uuid          null,
  manual_price_id            uuid          null,
  pricing_product_id         uuid          null,
  fx_rate                    numeric(18,8) null,
  fx_rate_date               date          null,
  state_changed_after_cutoff boolean       not null,
  run_id                     uuid          not null,
  captured_at                timestamptz   not null,
  constraint pk_f1_variant_reference primary key (competence_day, card_variant_id),
  constraint fk_f1_reference_competence foreign key (competence_day) references internal.f1_competence (competence_day)
    on update restrict on delete restrict deferrable initially deferred,
  constraint chk_f1_ref_basis check (price_basis is null or price_basis in ('VARIANT', 'CARD_FALLBACK')),
  constraint chk_f1_ref_origin check (price_origin is null or price_origin in ('AUTOMATIC', 'MANUAL')),
  constraint chk_f1_ref_priced check (has_pricing = (brl_amount is not null and price_basis is not null))
);

create table internal.f1_physical_card_exit (
  physical_card_id uuid        primary key,
  inventory_id     uuid        not null references public.inventory(id) on update restrict on delete cascade,
  card_variant_id  uuid        not null,
  language_id      uuid        not null,
  entered_at       timestamptz not null,
  exited_at        timestamptz not null,
  exit_xact        xid8        not null,
  recorded_at      timestamptz not null default clock_timestamp()
);

create index ix_f1_exit_inventory on internal.f1_physical_card_exit (inventory_id, exited_at);

create table internal.f1_inventory_check (
  competence_day date        not null,
  inventory_id   uuid        not null references public.inventory(id) on update restrict on delete cascade,
  copies_count   integer     not null,
  items_count    integer     not null,
  position_md5   text        not null,
  run_id         uuid        not null,
  constraint pk_f1_inventory_check primary key (competence_day, inventory_id),
  constraint chk_f1_check_counts check (copies_count >= 0 and items_count >= 0 and items_count <= copies_count),
  constraint chk_f1_check_md5 check (position_md5 ~ '^[0-9a-f]{32}$')
);

create index ix_f1_check_inventory on internal.f1_inventory_check (inventory_id, competence_day desc);

create table internal.f1_history_floor (
  inventory_id uuid        primary key references public.inventory(id) on update restrict on delete cascade,
  floor_at     timestamptz not null,
  reason       text        not null,
  created_at   timestamptz not null default clock_timestamp(),
  constraint chk_f1_floor_reason check (reason in ('HOLDER_REQUEST', 'ACCOUNT_DELETION', 'OPERATOR_CORRECTION'))
);

comment on table internal.f1_variant_reference is
  'F1-A1 (5405): referência NM por variante conhecida até o corte do dia de competência (regra da 3989 + filtro created_at < corte). Compartilhada, sem dado pessoal, imutável.';
comment on table internal.f1_physical_card_exit is
  'F1-A1 (5405): saída de exemplar registrada na mesma transação do DELETE. Dado pessoal (inventário → titular). Eliminada com o inventário ou por internal.f1_purge_inventory_history.';
comment on table internal.f1_inventory_check is
  'F1-A1 (5405): contagem e impressão da posição reconstruída no corte. Dado pessoal. Eliminada com o inventário ou pela eliminação de histórico.';
comment on table internal.f1_history_floor is
  'F1-A1 (5405): marco de reinício — posições anteriores a floor_at não são reconstruíveis depois de uma eliminação.';
comment on table internal.f1_competence is
  'F1-A1 (5405): um registro por dia de competência: CAPTURED (com contagens e controles) ou GAP (motivo). Dia sem registro = lacuna. Imutável.';
comment on table internal.f1_capture_run is
  'F1-A1 (5405): execuções da captura (400 dias). Só contagens e códigos; nunca ids de inventário ou de usuário.';

alter table internal.f1_settings           enable row level security;
alter table internal.f1_capture_run        enable row level security;
alter table internal.f1_competence         enable row level security;
alter table internal.f1_variant_reference  enable row level security;
alter table internal.f1_physical_card_exit enable row level security;
alter table internal.f1_inventory_check    enable row level security;
alter table internal.f1_history_floor      enable row level security;

revoke all on table internal.f1_settings           from public, anon, authenticated, service_role;
revoke all on table internal.f1_capture_run        from public, anon, authenticated, service_role;
revoke all on table internal.f1_competence         from public, anon, authenticated, service_role;
revoke all on table internal.f1_variant_reference  from public, anon, authenticated, service_role;
revoke all on table internal.f1_physical_card_exit from public, anon, authenticated, service_role;
revoke all on table internal.f1_inventory_check    from public, anon, authenticated, service_role;
revoke all on table internal.f1_history_floor      from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- 2. Regra de referência (gerada do mesmo modelo dos harnesses H1/H2/H4; nunca editar à mão)
-- ---------------------------------------------------------------------------------------------

create function internal.f1_reference_at(p_at timestamptz, p_variant_ids uuid[] default null)
returns table (
  card_variant_id uuid, card_id uuid, has_pricing boolean, brl_amount numeric, source_amount numeric,
  source_currency text, fx_status text, printing_label text, price_basis text, price_origin text,
  observed_at timestamptz, observation_id uuid, manual_price_id uuid, pricing_product_id uuid,
  fx_rate numeric, fx_rate_date date)
language sql
stable
security definer
set search_path = ''
as $fn$
WITH
asof_nm AS (SELECT id FROM public.card_condition WHERE code = 'NM'),
asof_v AS (
  SELECT cv.id AS card_variant_id, cv.card_id, c.price, c.currency_code, c.source_printing_label, c.observed_at, c.obs_id, c.product_id,
         (c.price IS NOT NULL AND (c.currency_code = 'BRL' OR fx.rate IS NOT NULL)) AS usable,
         CASE WHEN c.currency_code = 'BRL' THEN c.price WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS brl,
         fx.rate, fx.rate_date
    FROM (SELECT x.id FROM public.card_variant x WHERE p_variant_ids IS NULL OR x.id = ANY (p_variant_ids)) vs JOIN public.card_variant cv ON cv.id = vs.id
    LEFT JOIN LATERAL (
      SELECT o.price, o.currency_code, o.observed_at, pp.source_printing_label, o.id AS obs_id, pp.id AS product_id
        FROM public.pricing_product pp
        JOIN public.pricing_card_mapping pcm ON pcm.id = pp.pricing_card_mapping_id AND pcm.match_status = 'CONFIRMED' AND pcm.card_id = cv.card_id
        JOIN public.pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
        JOIN public.pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
        CROSS JOIN LATERAL (
          SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM public.pricing_observation po
           WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM asof_nm) AND po.price_type = 'MARKET' AND po.created_at < p_at
           ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
       WHERE pp.card_variant_id = cv.id AND pp.is_active
       ORDER BY o.observed_at DESC, o.created_at DESC, o.id DESC LIMIT 1) c ON TRUE
    LEFT JOIN LATERAL (
      SELECT r.rate, r.rate_date FROM public.pricing_fx_rate r
       WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < p_at
       ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
),
asof_fbcards AS (SELECT DISTINCT card_id FROM asof_v WHERE NOT usable),
asof_cbp AS (
  SELECT DISTINCT ON (pcm.card_id, pp.source_printing_label) pcm.card_id, pp.source_printing_label, o.price, o.currency_code, o.observed_at,
         o.id AS obs_id, pp.id AS product_id
    FROM asof_fbcards f
    JOIN public.pricing_card_mapping pcm ON pcm.card_id = f.card_id AND pcm.match_status = 'CONFIRMED'
    JOIN public.pricing_product pp ON pp.pricing_card_mapping_id = pcm.id AND pp.is_active
         AND pp.source_printing_label IN ('Normal','Holofoil','Reverse Holofoil','Unlimited','Unlimited Holofoil','1st Edition','1st Edition Holofoil')
    JOIN public.pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
    JOIN public.pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
    CROSS JOIN LATERAL (
      SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM public.pricing_observation po
       WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM asof_nm) AND po.price_type = 'MARKET' AND po.created_at < p_at
       ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
   ORDER BY pcm.card_id, pp.source_printing_label, o.observed_at DESC, o.created_at DESC, o.id DESC
),
asof_cand AS (
  SELECT DISTINCT ON (card_id) * FROM asof_cbp
   ORDER BY card_id, CASE source_printing_label WHEN 'Normal' THEN 1 WHEN 'Holofoil' THEN 2 WHEN 'Reverse Holofoil' THEN 3 WHEN 'Unlimited' THEN 4
            WHEN 'Unlimited Holofoil' THEN 5 WHEN '1st Edition' THEN 6 WHEN '1st Edition Holofoil' THEN 7 ELSE 8 END
),
asof_fb AS (
  SELECT f.card_id,
         (c.price IS NOT NULL) AS a_has, (fx.rate IS NOT NULL) AS a_usable,
         CASE WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS a_brl, c.source_printing_label AS a_label,
         c.obs_id AS a_obs_id, c.product_id AS a_product_id, fx.rate AS a_rate, fx.rate_date AS a_rate_date,
         (mp.price IS NOT NULL) AS m_has,
         (mp.price IS NOT NULL AND (mp.currency_code = 'BRL' OR mfx.rate IS NOT NULL)) AS m_usable,
         CASE WHEN mp.price IS NULL THEN NULL WHEN mp.currency_code = 'BRL' THEN mp.price WHEN mfx.rate IS NOT NULL THEN round(mp.price * mfx.rate, 2) END AS m_brl,
         mp.id AS m_id, mfx.rate AS m_rate, mfx.rate_date AS m_rate_date
    FROM asof_fbcards f
    LEFT JOIN asof_cand c ON c.card_id = f.card_id
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM public.pricing_fx_rate r WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL'
         AND r.rate_source_code = 'BCB_PTAX' AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < p_at
         ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
    LEFT JOIN LATERAL (SELECT m.id, m.price, m.currency_code, m.observed_at FROM public.pricing_manual_price m
         WHERE m.card_id = f.card_id AND m.condition_id = (SELECT id FROM asof_nm) AND m.created_at < p_at
         ORDER BY m.observed_at DESC, m.created_at DESC, m.id DESC LIMIT 1) mp ON TRUE
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM public.pricing_fx_rate r WHERE mp.currency_code IS NOT NULL AND mp.currency_code <> 'BRL'
         AND r.from_currency = mp.currency_code AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (mp.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < p_at
         ORDER BY r.rate_date DESC LIMIT 1) mfx ON TRUE
),
asof AS (
  SELECT v.card_variant_id, v.card_id,
    CASE WHEN v.usable THEN TRUE ELSE COALESCE(fb.a_usable OR fb.m_usable, FALSE) END AS has_pricing,
    CASE WHEN v.usable THEN v.brl WHEN fb.a_usable THEN fb.a_brl WHEN fb.m_usable THEN fb.m_brl END AS brl_amount,
    CASE WHEN v.usable THEN v.price END AS source_amount,
    CASE WHEN v.usable THEN v.currency_code END AS source_currency,
    CASE WHEN v.usable THEN 'CONVERTED'
         WHEN fb.a_usable OR fb.m_usable THEN 'CONVERTED'
         WHEN COALESCE(fb.a_has,FALSE) OR COALESCE(fb.m_has,FALSE) THEN 'FX_RATE_UNAVAILABLE'
         WHEN v.price IS NOT NULL THEN 'FX_RATE_UNAVAILABLE' END AS fx_status,
    CASE WHEN v.usable THEN v.source_printing_label ELSE fb.a_label END AS printing_label,
    CASE WHEN v.usable THEN 'VARIANT' WHEN fb.a_usable OR fb.m_usable THEN 'CARD_FALLBACK' END AS price_basis,
    CASE WHEN v.usable THEN 'AUTOMATIC' WHEN fb.a_usable THEN 'AUTOMATIC' WHEN fb.m_usable THEN 'MANUAL' END AS price_origin,
    CASE WHEN v.usable THEN v.observed_at END AS observed_at,
    CASE WHEN v.usable THEN v.obs_id WHEN fb.a_usable THEN fb.a_obs_id END AS observation_id,
    CASE WHEN v.usable THEN NULL WHEN fb.a_usable THEN NULL WHEN fb.m_usable THEN fb.m_id END AS manual_price_id,
    CASE WHEN v.usable THEN v.product_id WHEN fb.a_usable THEN fb.a_product_id END AS pricing_product_id,
    CASE WHEN v.usable THEN v.rate WHEN fb.a_usable THEN fb.a_rate WHEN fb.m_usable THEN fb.m_rate END AS fx_rate,
    CASE WHEN v.usable THEN v.rate_date WHEN fb.a_usable THEN fb.a_rate_date WHEN fb.m_usable THEN fb.m_rate_date END AS fx_rate_date
  FROM asof_v v LEFT JOIN asof_fb fb ON fb.card_id = v.card_id
)
SELECT a.card_variant_id, a.card_id, a.has_pricing, a.brl_amount, a.source_amount, a.source_currency, a.fx_status,
       a.printing_label, a.price_basis, a.price_origin, a.observed_at, a.observation_id, a.manual_price_id,
       a.pricing_product_id, a.fx_rate, a.fx_rate_date
FROM asof a
$fn$;

revoke all on function internal.f1_reference_at(timestamptz, uuid[]) from public, anon, authenticated, service_role;

create function internal.f1_rule_fingerprint()
returns text
language sql
stable
security definer
set search_path = ''
as $fn$
SELECT pg_catalog.md5(pg_catalog.string_agg(coalesce(pg_catalog.md5(p.prosrc), '-'), ':' ORDER BY x.ord))
FROM (VALUES (1, 'public.get_card_variants_pricing_summary(uuid[])'),
             (2, 'public.get_cards_pricing_summary(uuid[])'),
             (3, 'public.pricing_latest_manual_price(uuid, uuid)'),
             (4, 'internal.f1_reference_at(timestamp with time zone, uuid[])')) AS x(ord, sig)
LEFT JOIN pg_catalog.pg_proc p ON p.oid = pg_catalog.to_regprocedure(x.sig)
$fn$;

revoke all on function internal.f1_rule_fingerprint() from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- 3. Posição reconstruída de um inventário num instante (início de transação confirmada)
-- ---------------------------------------------------------------------------------------------

create function internal.f1_inventory_position(p_inventory_id uuid, p_at timestamptz)
returns table (physical_card_id uuid, card_variant_id uuid, language_id uuid)
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict use_column
declare
  v_act   timestamptz;
  v_floor timestamptz;
begin
  select s.activated_at into v_act from internal.f1_settings s where s.id = 1;
  select f.floor_at into v_floor from internal.f1_history_floor f where f.inventory_id = p_inventory_id;
  if p_inventory_id is null or p_at is null or v_act is null or p_at < v_act or (v_floor is not null and p_at < v_floor) then
    raise exception using errcode = 'P0001', message = 'F1_HISTORY_UNAVAILABLE';
  end if;
  return query
    select pc.id, pc.card_variant_id, pc.language_id
    from public.physical_card pc
    where pc.inventory_id = p_inventory_id and pc.created_at < p_at
    union all
    select e.physical_card_id, e.card_variant_id, e.language_id
    from internal.f1_physical_card_exit e
    where e.inventory_id = p_inventory_id and e.entered_at < p_at and e.exited_at >= p_at;
end;
$fn$;

revoke all on function internal.f1_inventory_position(uuid, timestamptz) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- 4. Gatilhos de inventário e de imutabilidade
-- ---------------------------------------------------------------------------------------------

create function internal.f1_record_physical_card_exit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  insert into internal.f1_physical_card_exit (physical_card_id, inventory_id, card_variant_id, language_id, entered_at, exited_at, exit_xact)
  select o.id, o.inventory_id, o.card_variant_id, o.language_id, o.created_at, pg_catalog.now(), pg_catalog.pg_current_xact_id()
  from f1_old o;
  return null;
end;
$fn$;

create function internal.f1_guard_physical_card_identity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  if new.id is distinct from old.id
     or new.card_variant_id is distinct from old.card_variant_id
     or new.language_id is distinct from old.language_id
     or new.inventory_id is distinct from old.inventory_id
     or new.created_at is distinct from old.created_at then
    raise exception using errcode = '55000', message = 'F1_PHYSICAL_CARD_IDENTITY_IMMUTABLE';
  end if;
  return new;
end;
$fn$;

create function internal.f1_refuse_truncate()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  raise exception using errcode = '55000', message = 'F1_TRUNCATE_REFUSED';
end;
$fn$;

create function internal.f1_refuse_mutation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  raise exception using errcode = '55000', message = 'F1_IMMUTABLE_RECORD';
end;
$fn$;

revoke all on function internal.f1_record_physical_card_exit() from public, anon, authenticated, service_role;
revoke all on function internal.f1_guard_physical_card_identity() from public, anon, authenticated, service_role;
revoke all on function internal.f1_refuse_truncate() from public, anon, authenticated, service_role;
revoke all on function internal.f1_refuse_mutation() from public, anon, authenticated, service_role;

create trigger trg_f1_physical_card_exit
  after delete on public.physical_card
  referencing old table as f1_old
  for each statement execute function internal.f1_record_physical_card_exit();

create trigger trg_f1_physical_card_identity_guard
  before update of id, card_variant_id, language_id, inventory_id, created_at on public.physical_card
  for each row execute function internal.f1_guard_physical_card_identity();

create trigger trg_f1_physical_card_no_truncate
  before truncate on public.physical_card
  for each statement execute function internal.f1_refuse_truncate();

revoke truncate on table public.physical_card from service_role;

create trigger trg_f1_reference_immutable before update or delete on internal.f1_variant_reference
  for each row execute function internal.f1_refuse_mutation();
create trigger trg_f1_competence_immutable before update or delete on internal.f1_competence
  for each row execute function internal.f1_refuse_mutation();
create trigger trg_f1_exit_no_update before update on internal.f1_physical_card_exit
  for each row execute function internal.f1_refuse_mutation();
create trigger trg_f1_check_no_update before update on internal.f1_inventory_check
  for each row execute function internal.f1_refuse_mutation();
create trigger trg_f1_reference_no_truncate before truncate on internal.f1_variant_reference
  for each statement execute function internal.f1_refuse_truncate();
create trigger trg_f1_competence_no_truncate before truncate on internal.f1_competence
  for each statement execute function internal.f1_refuse_truncate();
create trigger trg_f1_exit_no_truncate before truncate on internal.f1_physical_card_exit
  for each statement execute function internal.f1_refuse_truncate();
create trigger trg_f1_check_no_truncate before truncate on internal.f1_inventory_check
  for each statement execute function internal.f1_refuse_truncate();

-- ---------------------------------------------------------------------------------------------
-- 4b. Barreira de consistência: transações ainda abertas que começaram antes de um instante
--     (escrevendo ou não; inclui transações preparadas). Usada pela rotina e pelo roteiro H3.
-- ---------------------------------------------------------------------------------------------

create function internal.f1_open_transactions(p_before timestamptz)
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
begin
  -- Estatísticas de atividade ficam em cache dentro da transação: limpar antes de ler.
  perform pg_catalog.pg_stat_clear_snapshot();
  return ((select count(*) from pg_catalog.pg_stat_activity a
           where a.pid <> pg_catalog.pg_backend_pid() and a.xact_start < p_before
             and a.backend_type in ('client backend', 'background worker'))
        + (select count(*) from pg_catalog.pg_prepared_xacts x where x.prepared < p_before))::integer;
end;
$fn$;

revoke all on function internal.f1_open_transactions(timestamptz) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- 5. Rotina diária. READ COMMITTED de propósito: cada etapa é UMA instrução (um snapshot), e a
--    barreira é conferida antes delas — toda instrução seguinte enxerga os commits das transações
--    iniciadas antes do corte. 'DRY_RUN': mesmo percurso, sem escrita nenhuma e sem janela.
-- ---------------------------------------------------------------------------------------------

create function internal.f1_capture(p_mode text default 'RUN')
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_start   timestamptz := clock_timestamp();
  v_local   timestamp   := (clock_timestamp() at time zone 'America/Sao_Paulo');
  v_day     date        := (clock_timestamp() at time zone 'America/Sao_Paulo')::date - 1;
  v_cutoff  timestamptz;
  v_dstart  timestamptz;
  v_dry     boolean;
  v_act     timestamptz;
  v_run     uuid;
  v_status  text;
  v_code    text;
  v_state   text;
  v_fp      text;
  v_open    integer := 0;
  v_par_n   integer;
  v_par_div integer;
  v_chg     integer;
  v_unexp   integer;
  v_n       integer;
  v_priced  integer;
  v_var     integer;
  v_fba     integer;
  v_man     integer;
  v_none    integer;
  v_zero    integer;
  v_cents   bigint;
  v_n2      integer;
  v_cents2  bigint;
  v_stchg   integer;
  v_inv     integer := 0;
  v_invdiv  integer := 0;
  v_sub     constant text := '00000000-0000-4000-8000-00000000f1a1';
begin
  if p_mode is null or p_mode not in ('RUN', 'DRY_RUN') then
    raise exception using errcode = '22023', message = 'F1_INVALID_ARGUMENT';
  end if;
  v_dry := p_mode = 'DRY_RUN';
  v_cutoff := ((v_day + 1)::timestamp) at time zone 'America/Sao_Paulo';
  v_dstart := (v_day::timestamp) at time zone 'America/Sao_Paulo';
  select s.activated_at into v_act from internal.f1_settings s where s.id = 1;

  -- Guardas de inventário desligadas (contenção ou manutenção) = saídas possivelmente sem registro:
  -- nenhuma captura nem verificação até a retomada (F1A1_RESUME_GUARDS.sql reinicia o histórico).
  if (select count(*) from pg_catalog.pg_trigger t
      where t.tgrelid = 'public.physical_card'::regclass
        and t.tgname in ('trg_f1_physical_card_exit', 'trg_f1_physical_card_identity_guard', 'trg_f1_physical_card_no_truncate')
        and t.tgenabled = 'O') <> 3 then
    if not v_dry then
      insert into internal.f1_capture_run (competence_day, cutoff_at, status, finished_at, error_code)
      values (v_day, v_cutoff, 'FAILED', clock_timestamp(), 'F1_GUARDS_DISABLED');
    end if;
    return jsonb_build_object('status', 'FAILED', 'competence_day', v_day, 'error_code', 'F1_GUARDS_DISABLED');
  end if;

  if v_act is null or v_cutoff <= v_act then
    if not v_dry then
      insert into internal.f1_capture_run (competence_day, cutoff_at, status, finished_at)
      values (v_day, v_cutoff, 'BEFORE_ACTIVATION', clock_timestamp());
    end if;
    return jsonb_build_object('status', 'BEFORE_ACTIVATION', 'competence_day', v_day);
  end if;

  if not v_dry then
    if v_local::time < time '00:15' then
      insert into internal.f1_capture_run (competence_day, cutoff_at, status, finished_at)
      values (v_day, v_cutoff, 'OUTSIDE_WINDOW', clock_timestamp());
      return jsonb_build_object('status', 'OUTSIDE_WINDOW', 'competence_day', v_day, 'local_time', v_local);
    end if;
    if v_local::time >= time '03:00' then
      if not exists (select 1 from internal.f1_competence c where c.competence_day = v_day) then
        insert into internal.f1_competence (competence_day, status, cutoff_at, gap_reason)
        values (v_day, 'GAP', v_cutoff,
                coalesce((select r.status from internal.f1_capture_run r
                          where r.competence_day = v_day and r.status not in ('OUTSIDE_WINDOW', 'WINDOW_CLOSED')
                          order by r.started_at desc limit 1), 'NO_ATTEMPT'));
      end if;
      insert into internal.f1_capture_run (competence_day, cutoff_at, status, finished_at)
      values (v_day, v_cutoff, 'WINDOW_CLOSED', clock_timestamp());
      return jsonb_build_object('status', 'WINDOW_CLOSED', 'competence_day', v_day,
                                'competence_status', (select c.status from internal.f1_competence c where c.competence_day = v_day));
    end if;
  end if;

  if exists (select 1 from internal.f1_competence c where c.competence_day = v_day) then
    if not v_dry then
      insert into internal.f1_capture_run (competence_day, cutoff_at, status, finished_at)
      values (v_day, v_cutoff, 'ALREADY_CAPTURED', clock_timestamp());
    end if;
    return jsonb_build_object('status', 'ALREADY_CAPTURED', 'competence_day', v_day);
  end if;

  if not v_dry and not pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtext('mmkyu.f1.patrimonial_capture')) then
    insert into internal.f1_capture_run (competence_day, cutoff_at, status, finished_at)
    values (v_day, v_cutoff, 'SKIPPED_CONCURRENT', clock_timestamp());
    return jsonb_build_object('status', 'SKIPPED_CONCURRENT', 'competence_day', v_day);
  end if;

  -- Barreira de consistência: nenhuma transação aberta desde antes do corte (escrevendo ou não).
  v_open := internal.f1_open_transactions(v_cutoff);
  if v_open > 0 then
    if not v_dry then
      insert into internal.f1_capture_run (competence_day, cutoff_at, status, finished_at, open_transactions)
      values (v_day, v_cutoff, 'BLOCKED_OPEN_TX', clock_timestamp(), v_open);
    end if;
    return jsonb_build_object('status', 'BLOCKED_OPEN_TX', 'competence_day', v_day, 'open_transactions', v_open);
  end if;

  if not v_dry then
    delete from internal.f1_capture_run r where r.started_at < clock_timestamp() - interval '400 days';
    insert into internal.f1_capture_run (competence_day, cutoff_at, status, open_transactions)
    values (v_day, v_cutoff, 'RUNNING', 0)
    returning id into v_run;
  end if;

  begin
    v_fp := internal.f1_rule_fingerprint();

    -- A. Uma instrução, um snapshot: paridade com a 3989 (instante atual, sem filtro), mudanças
    --    entre o corte e agora e sua explicação, e os agregados da referência do corte.
    perform pg_catalog.set_config('request.jwt.claim.sub', v_sub, true);
    perform pg_catalog.set_config('request.jwt.claims', pg_catalog.json_build_object('sub', v_sub, 'role', 'authenticated')::text, true);
    with cut as (select * from internal.f1_reference_at(v_cutoff, null)),
         cur as (select * from internal.f1_reference_at('infinity'::timestamptz, null)),
         off as (select s.* from (select pg_catalog.array_agg(x.id) as ids
                                  from (select v.id, (pg_catalog.row_number() over (order by v.id) - 1) / 100 as g from public.card_variant v) x
                                  group by x.g) c
                 cross join lateral public.get_card_variants_pricing_summary(c.ids) s),
         par as (select (o.card_variant_id is null or a.card_variant_id is null
                         or o.has_pricing is distinct from a.has_pricing or o.brl_amount is distinct from a.brl_amount
                         or o.source_amount is distinct from a.source_amount or o.source_currency is distinct from a.source_currency
                         or o.fx_status is distinct from a.fx_status or o.printing_label is distinct from a.printing_label
                         or o.price_basis is distinct from a.price_basis or o.price_origin is distinct from a.price_origin
                         or o.observed_at is distinct from a.observed_at) as divergent
                 from off o full join cur a on a.card_variant_id = o.card_variant_id),
         chg_cards as (select m.card_id from public.pricing_observation po
                         join public.pricing_product pp on pp.id = po.pricing_product_id
                         join public.pricing_card_mapping m on m.id = pp.pricing_card_mapping_id
                       where po.created_at >= v_cutoff
                       union select mp.card_id from public.pricing_manual_price mp where mp.created_at >= v_cutoff
                       union select m.card_id from public.pricing_card_mapping m where m.updated_at >= v_cutoff
                       union select m.card_id from public.pricing_card_mapping m join public.pricing_product pp on pp.pricing_card_mapping_id = m.id where pp.updated_at >= v_cutoff
                       union select m.card_id from public.pricing_card_mapping m join public.pricing_source_card_identity i on i.pricing_card_mapping_id = m.id where i.updated_at >= v_cutoff),
         glob as (select exists (select 1 from public.pricing_fx_rate r where r.created_at >= v_cutoff)
                      or exists (select 1 from public.pricing_source s where s.updated_at >= v_cutoff) as any_change),
         diff as (select k.card_id,
                         (k.has_pricing is distinct from u.has_pricing or k.brl_amount is distinct from u.brl_amount
                          or k.price_basis is distinct from u.price_basis or k.price_origin is distinct from u.price_origin
                          or k.observation_id is distinct from u.observation_id or k.manual_price_id is distinct from u.manual_price_id
                          or k.fx_rate_date is distinct from u.fx_rate_date) as changed
                  from cut k join cur u on u.card_variant_id = k.card_variant_id)
    select (select count(*) from par), (select count(*) from par where par.divergent),
           (select count(*) from diff where diff.changed),
           (select count(*) from diff where diff.changed and not (select g.any_change from glob g)
                                        and diff.card_id not in (select cc.card_id from chg_cards cc where cc.card_id is not null)),
           (select count(*) from cut), (select count(*) from cut where cut.has_pricing),
           (select count(*) from cut where cut.price_basis = 'VARIANT'),
           (select count(*) from cut where cut.price_basis = 'CARD_FALLBACK' and cut.price_origin = 'AUTOMATIC'),
           (select count(*) from cut where cut.price_origin = 'MANUAL'),
           (select count(*) from cut where not cut.has_pricing),
           (select count(*) from cut where cut.has_pricing and cut.brl_amount <= 0),
           (select coalesce(sum(pg_catalog.round(cut.brl_amount * 100)), 0)::bigint from cut where cut.has_pricing and cut.brl_amount > 0)
    into v_par_n, v_par_div, v_chg, v_unexp, v_n, v_priced, v_var, v_fba, v_man, v_none, v_zero, v_cents;
    perform pg_catalog.set_config('request.jwt.claims', '', true);
    perform pg_catalog.set_config('request.jwt.claim.sub', '', true);

    if v_par_div <> 0 then
      raise exception using errcode = 'P0001', message = 'F1_PARITY_DIVERGENCE';
    end if;
    if v_unexp <> 0 then
      raise exception using errcode = 'P0001', message = 'F1_UNEXPLAINED_CHANGE';
    end if;
    if v_n <> v_par_n or v_n = 0 then
      raise exception using errcode = 'P0001', message = 'F1_CATALOG_MISMATCH';
    end if;

    if not v_dry then
      -- B. Gravação da referência do corte (+ marcação de estado alterado depois do corte).
      insert into internal.f1_variant_reference (
        competence_day, card_variant_id, card_id, has_pricing, brl_amount, source_amount, source_currency, fx_status,
        price_basis, price_origin, printing_label, observed_at, observation_id, manual_price_id, pricing_product_id,
        fx_rate, fx_rate_date, state_changed_after_cutoff, run_id, captured_at)
      with st as (select m.card_id from public.pricing_card_mapping m where m.updated_at >= v_cutoff
                  union select m.card_id from public.pricing_card_mapping m join public.pricing_product pp on pp.pricing_card_mapping_id = m.id where pp.updated_at >= v_cutoff
                  union select m.card_id from public.pricing_card_mapping m join public.pricing_source_card_identity i on i.pricing_card_mapping_id = m.id where i.updated_at >= v_cutoff),
           src as (select exists (select 1 from public.pricing_source s where s.updated_at >= v_cutoff) as changed)
      select v_day, r.card_variant_id, r.card_id, r.has_pricing, r.brl_amount, r.source_amount, r.source_currency, r.fx_status,
             r.price_basis, r.price_origin, r.printing_label, r.observed_at, r.observation_id, r.manual_price_id, r.pricing_product_id,
             r.fx_rate, r.fx_rate_date,
             (r.card_id in (select st.card_id from st where st.card_id is not null) or (select src.changed from src)),
             v_run, clock_timestamp()
      from internal.f1_reference_at(v_cutoff, null) r;

      select count(*), coalesce(sum(pg_catalog.round(f.brl_amount * 100)) filter (where f.has_pricing and f.brl_amount > 0), 0)::bigint,
             count(*) filter (where f.state_changed_after_cutoff)
      into v_n2, v_cents2, v_stchg
      from internal.f1_variant_reference f where f.competence_day = v_day;
      if v_n2 <> v_n or v_cents2 <> v_cents then
        raise exception using errcode = 'P0001', message = 'F1_CAPTURE_UNSTABLE';
      end if;

      -- C. Verificação de inventário: inventários com movimento no dia, nunca verificados ou com a
      --    última verificação há 7 dias ou mais. Reconfere a verificação anterior de cada um.
      with alvo as (
        select i.id as inventory_id
        from public.inventory i
        left join internal.f1_history_floor fl on fl.inventory_id = i.id
        where (fl.floor_at is null or fl.floor_at <= v_cutoff)
          and (exists (select 1 from public.physical_card pc where pc.inventory_id = i.id)
               or exists (select 1 from internal.f1_physical_card_exit e where e.inventory_id = i.id))
          and (not exists (select 1 from internal.f1_inventory_check k where k.inventory_id = i.id and k.competence_day > v_day - 7)
               or exists (select 1 from public.physical_card pc where pc.inventory_id = i.id and pc.created_at >= v_dstart and pc.created_at < v_cutoff)
               or exists (select 1 from internal.f1_physical_card_exit e where e.inventory_id = i.id
                          and ((e.exited_at >= v_dstart and e.exited_at < v_cutoff) or (e.entered_at >= v_dstart and e.entered_at < v_cutoff))))
      ),
      prev as (
        select a.inventory_id, k.competence_day, k.position_md5
        from alvo a
        join lateral (select k2.competence_day, k2.position_md5 from internal.f1_inventory_check k2
                      left join internal.f1_history_floor fl2 on fl2.inventory_id = k2.inventory_id
                      where k2.inventory_id = a.inventory_id and k2.competence_day < v_day
                        and (((k2.competence_day + 1)::timestamp) at time zone 'America/Sao_Paulo') >= v_act
                        and (fl2.floor_at is null or (((k2.competence_day + 1)::timestamp) at time zone 'America/Sao_Paulo') >= fl2.floor_at)
                      order by k2.competence_day desc limit 1) k on true
      ),
      novo as (
        insert into internal.f1_inventory_check (competence_day, inventory_id, copies_count, items_count, position_md5, run_id)
        select v_day, a.inventory_id, p.copies, p.items, p.md5, v_run
        from alvo a
        cross join lateral (
          select count(*)::integer as copies,
                 count(distinct (x.card_variant_id, x.language_id))::integer as items,
                 pg_catalog.md5(coalesce(pg_catalog.string_agg(x.physical_card_id::text, ',' order by x.physical_card_id), '')) as md5
          from internal.f1_inventory_position(a.inventory_id, v_cutoff) x) p
        returning 1
      )
      select (select count(*) from novo),
             (select count(*) from prev pv
              where pv.position_md5 <> (select pg_catalog.md5(coalesce(pg_catalog.string_agg(y.physical_card_id::text, ',' order by y.physical_card_id), ''))
                                        from internal.f1_inventory_position(pv.inventory_id, ((pv.competence_day + 1)::timestamp) at time zone 'America/Sao_Paulo') y))
      into v_inv, v_invdiv;

      insert into internal.f1_competence (
        competence_day, status, cutoff_at, run_id, rule_fingerprint, variants_count, priced_count, variant_basis_count,
        fallback_auto_count, manual_count, no_price_count, zero_price_count, state_changed_count, sum_control_cents,
        parity_checked, parity_divergent, unexplained_changes, inventories_checked, inventories_divergent)
      values (v_day, 'CAPTURED', v_cutoff, v_run, v_fp, v_n, v_priced, v_var, v_fba, v_man, v_none, v_zero, v_stchg, v_cents,
              v_par_n, v_par_div, v_unexp, v_inv, v_invdiv);
    else
      select count(*) into v_inv
      from public.inventory i
      where exists (select 1 from public.physical_card pc where pc.inventory_id = i.id);
    end if;

    v_status := case when v_dry then 'DRY_RUN_OK' else 'CAPTURED' end;
    v_code := case when v_invdiv > 0 then 'F1_INTEGRITY_DIVERGENCE' end;
  exception
    when query_canceled then
      -- statement_timeout ou cancelamento: OTHERS não captura 57014; sem este ramo a transação do
      -- job inteira seria desfeita e a falha não ficaria registrada.
      v_status := 'FAILED';
      v_state := sqlstate;
      v_code := 'F1_CANCELED';
    when others then
      v_status := 'FAILED';
      v_state := sqlstate;
      v_code := case when sqlerrm ~ '^F1_[A-Z_]{1,40}$' then sqlerrm else 'F1_UNEXPECTED_ERROR' end;
  end;

  perform pg_catalog.set_config('request.jwt.claims', '', true);
  perform pg_catalog.set_config('request.jwt.claim.sub', '', true);

  if not v_dry then
    update internal.f1_capture_run r
    set finished_at = clock_timestamp(), status = v_status, parity_checked = v_par_n, parity_divergent = v_par_div,
        changed_after_cutoff = v_chg, unexplained_changes = v_unexp, variants_captured = case when v_status = 'CAPTURED' then v_n end,
        inventories_checked = v_inv, inventories_divergent = v_invdiv, error_sqlstate = v_state, error_code = v_code
    where r.id = v_run;
  end if;

  return jsonb_build_object(
    'status', v_status, 'mode', p_mode, 'competence_day', v_day, 'cutoff_at', v_cutoff, 'run_id', v_run,
    'rule_fingerprint', v_fp, 'parity_checked', v_par_n, 'parity_divergent', v_par_div,
    'changed_after_cutoff', v_chg, 'unexplained_changes', v_unexp, 'variants', v_n, 'priced', v_priced,
    'variant_basis', v_var, 'fallback_auto', v_fba, 'manual', v_man, 'no_price', v_none, 'zero_price', v_zero,
    'sum_control_cents', v_cents, 'inventories_checked', v_inv, 'inventories_divergent', v_invdiv,
    'error_sqlstate', v_state, 'error_code', v_code,
    'identity_clear', coalesce(pg_catalog.current_setting('request.jwt.claims', true), '') = ''
                      and coalesce(pg_catalog.current_setting('request.jwt.claim.sub', true), '') = '',
    'ms', pg_catalog.round(extract(epoch from (clock_timestamp() - v_start)) * 1000));
end;
$fn$;

revoke all on function internal.f1_capture(text) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- 6. Eliminação do histórico de um inventário (roteiro manual; só o dono do banco)
-- ---------------------------------------------------------------------------------------------

create function internal.f1_purge_inventory_history(p_inventory_id uuid, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_checks integer;
  v_exits  integer;
  v_floor  timestamptz;
begin
  if p_inventory_id is null or p_reason is null
     or p_reason not in ('HOLDER_REQUEST', 'ACCOUNT_DELETION', 'OPERATOR_CORRECTION') then
    raise exception using errcode = '22023', message = 'F1_INVALID_ARGUMENT';
  end if;
  if not exists (select 1 from public.inventory i where i.id = p_inventory_id) then
    raise exception using errcode = 'P0002', message = 'F1_INVENTORY_NOT_FOUND';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('mmkyu.f1.patrimonial_capture'));
  delete from internal.f1_inventory_check k where k.inventory_id = p_inventory_id;
  get diagnostics v_checks = row_count;
  delete from internal.f1_physical_card_exit e where e.inventory_id = p_inventory_id;
  get diagnostics v_exits = row_count;
  v_floor := clock_timestamp();
  insert into internal.f1_history_floor (inventory_id, floor_at, reason)
  values (p_inventory_id, v_floor, p_reason)
  on conflict (inventory_id) do update set floor_at = excluded.floor_at, reason = excluded.reason, created_at = clock_timestamp();
  if exists (select 1 from internal.f1_inventory_check k where k.inventory_id = p_inventory_id)
     or exists (select 1 from internal.f1_physical_card_exit e where e.inventory_id = p_inventory_id and e.exited_at < v_floor) then
    raise exception using errcode = 'P0001', message = 'F1_PURGE_INCOMPLETE';
  end if;
  return jsonb_build_object('checks_deleted', v_checks, 'exits_deleted', v_exits, 'floor_at', v_floor, 'reason', p_reason);
end;
$fn$;

revoke all on function internal.f1_purge_inventory_history(uuid, text) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- 7. Postcheck (mesma transação)
-- ---------------------------------------------------------------------------------------------

do $post$
begin
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_reference_at(timestamp with time zone, uuid[])')) is distinct from '3569398fa050ac031364dfec329dde29'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_rule_fingerprint()')) is distinct from 'deae2ab61af66e3d8941862a5c35f40f'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_inventory_position(uuid, timestamp with time zone)')) is distinct from '53cf37588076715062828ba6ec9af87d'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_record_physical_card_exit()')) is distinct from 'e3dd1977d8355f011e2382c613dc46c0'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_guard_physical_card_identity()')) is distinct from 'aad9064ac9aab91868888ddbd0ee50f3'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_refuse_truncate()')) is distinct from 'd48594d234f2f59a1ebf78f5a93810fc'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_refuse_mutation()')) is distinct from '96ef064aa4d106c8dcf7b2fd3406ace0'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_open_transactions(timestamp with time zone)')) is distinct from 'b588babd66867e8d9b097f405e918365'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_capture(text)')) is distinct from '05140feed4abf75cac157a93e48db6d7'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_purge_inventory_history(uuid, text)')) is distinct from '588e45decb10bc56df373d5cfdaa82e5' then
    raise exception 'POSTCHECK 5405: corpo das funções diverge do arquivo';
  end if;
  if exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'internal' and p.proname like 'f1\_%'
               and not (p.prosecdef and p.proconfig = array['search_path=""'])) then
    raise exception 'POSTCHECK 5405: função F1 sem SECURITY DEFINER ou search_path vazio';
  end if;
  if exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
             cross join (values ('anon'), ('authenticated'), ('service_role')) r(n)
             where n.nspname = 'internal' and p.proname like 'f1\_%' and pg_catalog.has_function_privilege(r.n, p.oid, 'EXECUTE'))
     or exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                where n.nspname = 'internal' and p.proname like 'f1\_%' and a.grantee = 0) then
    raise exception 'POSTCHECK 5405: função F1 executável por cliente ou PUBLIC';
  end if;
  if exists (select 1 from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
             cross join (values ('anon'), ('authenticated'), ('service_role')) r(n)
             where n.nspname = 'internal' and c.relname like 'f1\_%' and c.relkind = 'r'
               and pg_catalog.has_table_privilege(r.n, c.oid, 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER'))
     or (select count(*) from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
         where n.nspname = 'internal' and c.relname like 'f1\_%' and c.relkind = 'r' and c.relrowsecurity) <> 7
     or exists (select 1 from pg_catalog.pg_policy p join pg_catalog.pg_class c on c.oid = p.polrelid join pg_catalog.pg_namespace n on n.oid = c.relnamespace
                where n.nspname = 'internal' and c.relname like 'f1\_%') then
    raise exception 'POSTCHECK 5405: tabelas F1 com privilégio, política ou sem RLS';
  end if;
  if (select string_agg(t.tgname, ',' order by t.tgname) from pg_catalog.pg_trigger t
      where t.tgrelid = 'public.physical_card'::regclass and not t.tgisinternal)
     is distinct from 'trg_f1_physical_card_exit,trg_f1_physical_card_identity_guard,trg_f1_physical_card_no_truncate,trg_guard_card_variant_active,trg_physical_card_binder_position_guard,trg_physical_card_set_updated_at'
     or pg_catalog.has_table_privilege('service_role', 'public.physical_card', 'TRUNCATE') then
    raise exception 'POSTCHECK 5405: gatilhos ou TRUNCATE de physical_card fora do previsto';
  end if;
  if (select count(*) from pg_catalog.pg_constraint k where k.contype = 'f' and k.confdeltype = 'c' and k.confrelid = 'public.inventory'::regclass
      and k.conrelid in ('internal.f1_physical_card_exit'::regclass, 'internal.f1_inventory_check'::regclass, 'internal.f1_history_floor'::regclass)) <> 3 then
    raise exception 'POSTCHECK 5405: dados pessoais sem eliminação em cascata pelo inventário';
  end if;
  if (select count(*) from internal.f1_settings) <> 1
     or exists (select 1 from internal.f1_capture_run) or exists (select 1 from internal.f1_competence)
     or exists (select 1 from internal.f1_variant_reference) or exists (select 1 from internal.f1_physical_card_exit)
     or exists (select 1 from internal.f1_inventory_check) or exists (select 1 from internal.f1_history_floor) then
    raise exception 'POSTCHECK 5405: estado inicial divergente';
  end if;
end;
$post$;

commit;
