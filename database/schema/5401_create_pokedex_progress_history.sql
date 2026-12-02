/*
================================================================
Projeto.....: Project Mimikyu
Query.......: 5401 - Histórico do Progresso da Pokédex (P8-H): fotografias, vetor por geração,
              cobertura, execuções, rotina interna de captura e leitura do titular
Versão......: 1.0 (2026-11-30, P8-H rodada A)
Status......: EXECUTADA / CANÔNICA. Aplicada no LIVE mimikyu-core em 2026-12-01T00:00:44Z (21h00 de
              30/11 em Brasília) pelo executor por arquivo (P8H_MANIFEST.txt, sha256 6d76af85…e9fb;
              run-20261201T000039Z: PRE PASS, exit 0, POST PASS), com autorização expressa do
              proprietário. Texto aplicado = arquivo integral de database/proposals/2026-11-30-p8-h-
              pokedex-progress-history/5401_create_pokedex_progress_history.sql (sha256 fa6b8674…cafb);
              este arquivo difere dele só neste bloco Status. Corpos no LIVE (md5 de prosrc) conferidos
              em 2026-12-01 iguais aos deste arquivo. Agendamento (5402) NÃO aplicado.
Contrato....: 05d §Pokédex P8 (P8-H D1–D4) e README.md do pacote. Regras funcionais do R2-F
              (reports-product-contract.md §4n, D1–D8 e D12), com mecanismos próprios (H2).
Cria........: public.pokedex_progress_capture_run          execuções (operacional, 400 dias)
              public.pokedex_progress_snapshot             fotografias (uma por mudança)
              public.pokedex_progress_snapshot_generation  vetor por geração de cada fotografia
              public.pokedex_progress_coverage             cobertura por coleção (intervalos)
              internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)
                                                           fechamento de UMA coleção (interna)
              internal.capture_pokedex_progress(boolean)   rotina diária (interna; agendada na 5402)
              public.get_my_pokedex_progress_history(uuid) leitura do titular
Não altera..: R2-F (5358/5359: tabelas, funções, permissões, agendamento), 5188, 5201, 5203, P8-A,
              P8-B, P7. Nenhum gatilho em tabela existente. Nenhum agendamento (fica na 5402).
Autoridade..: a completude é a da 5188 (collection_completion_summary, ramo REFERENCE_POSITION) e o
              vetor por geração é o da 5201 (get_my_pokedex_generation_options). A rotina CHAMA as
              duas com a identidade do titular; não recalcula nada. A soma das gerações selecionadas
              precisa ser igual aos totais da 5188, senão a coleção falha e o dia fica sem cobertura.
Versão da...: rule_fingerprint = md5(md5(prosrc 5188) || ':' || md5(prosrc 5201)), lida do catálogo
regra         no instante da captura. Mudou entre duas fotografias = mudança de método registrada.
Tempo.......: dia de referência D = dia civil anterior em America/Sao_Paulo; a leitura vale como
              fechamento de D só se começar antes de 03h00 de D+1 (mesma janela do R2-F). Cada
              fotografia guarda D, o instante efetivo da leitura e a execução que a produziu.
Atomicidade.: tudo numa transação; postcheck interno. Reversão: ROLLBACK_5401.sql (só sem histórico).
================================================================
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if to_regclass('public.pokedex_progress_capture_run') is not null
     or to_regclass('public.pokedex_progress_snapshot') is not null
     or to_regclass('public.pokedex_progress_snapshot_generation') is not null
     or to_regclass('public.pokedex_progress_coverage') is not null
     or to_regprocedure('internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)') is not null
     or to_regprocedure('internal.capture_pokedex_progress(boolean)') is not null
     or to_regprocedure('public.get_my_pokedex_progress_history(uuid)') is not null then
    raise exception 'PRECHECK P8-H: JÁ APLICADA ou ESTADO DIVERGENTE';
  end if;
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.collection_completion_summary(uuid)')) is distinct from '27ccf51208b270822f01fe5188de06a1'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_generation_options(uuid)')) is distinct from '64ba37698aad910c9fec176a80a4659c' then
    raise exception 'PRECHECK P8-H: 5188/5201 diferem do canônico';
  end if;
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_collection_completion(boolean)')) is distinct from '827139f6dfad0549c0ffd505b120e2b8'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_collection_completion_history(uuid)')) is distinct from '1cfb2bff78014099c283862a7e720062'
     or (select md5(j.command) from cron.job j where j.jobname = 'collection-completion-daily-capture') is distinct from '6b82e8d0501f1ac5f33bc34df381865c' then
    raise exception 'PRECHECK P8-H: R2-F diferente do canônico';
  end if;
  if pg_catalog.has_schema_privilege('authenticated', 'internal', 'USAGE')
     or pg_catalog.has_schema_privilege('anon', 'internal', 'USAGE')
     or pg_catalog.has_schema_privilege('service_role', 'internal', 'USAGE') then
    raise exception 'PRECHECK P8-H: schema internal acessível a cliente';
  end if;
  if not exists (select 1 from pg_catalog.pg_timezone_names where name = 'America/Sao_Paulo') then
    raise exception 'PRECHECK P8-H: fuso America/Sao_Paulo ausente';
  end if;
end;
$pre$;

-- ---------------------------------------------------------------------------------------------
-- 1. Estruturas
-- ---------------------------------------------------------------------------------------------

create table public.pokedex_progress_capture_run (
  id                  uuid        primary key default gen_random_uuid(),
  reference_day       date        not null,
  started_at          timestamptz not null default clock_timestamp(),
  finished_at         timestamptz null,
  status              text        not null,
  expected_count      integer     not null default 0,
  processed_count     integer     not null default 0,
  written_count       integer     not null default 0,
  skipped_count       integer     not null default 0,
  failed_count        integer     not null default 0,
  late_count          integer     not null default 0,
  last_error_sqlstate text        null,
  last_error_code     text        null,
  constraint chk_pp_run_status check (status in ('RUNNING', 'COMPLETED', 'PARTIAL', 'FAILED', 'OUTSIDE_WINDOW', 'SKIPPED_CONCURRENT')),
  constraint chk_pp_run_counts check (expected_count >= 0 and processed_count >= 0 and written_count >= 0
                                      and skipped_count >= 0 and failed_count >= 0 and late_count >= 0
                                      and written_count <= processed_count),
  constraint chk_pp_run_balance check (status not in ('COMPLETED', 'PARTIAL', 'FAILED')
                                       or expected_count = processed_count + skipped_count + failed_count + late_count),
  constraint chk_pp_run_finished check (finished_at is null or finished_at >= started_at),
  constraint chk_pp_run_error_code check (last_error_code is null or last_error_code ~ '^P8H_[A-Z_]{1,40}$')
);

create index ix_pp_run_day on public.pokedex_progress_capture_run (reference_day, started_at);

comment on table public.pokedex_progress_capture_run is
  'P8-H (5401): execuções da captura diária do progresso da Pokédex (operacional, 400 dias). NÃO prova cobertura — ver pokedex_progress_coverage. Só códigos de erro, nunca dados de usuário.';

create table public.pokedex_progress_snapshot (
  collection_id       uuid        not null references public.collection(id) on update restrict on delete cascade,
  reference_day       date        not null,
  captured_at         timestamptz not null,
  run_id              uuid        null references public.pokedex_progress_capture_run(id) on update restrict on delete set null,
  lifecycle_status    text        not null,
  total_species       integer     not null,
  conquered_species   integer     not null,
  progress_percentage numeric     not null,
  rule_fingerprint    text        not null,
  opens_coverage      boolean     not null,
  constraint pk_pokedex_progress_snapshot primary key (collection_id, reference_day),
  constraint chk_pp_snapshot_counts check (total_species >= 0 and conquered_species >= 0 and conquered_species <= total_species),
  constraint chk_pp_snapshot_percentage check (progress_percentage >= 0 and progress_percentage <= 100),
  constraint chk_pp_snapshot_fingerprint check (rule_fingerprint ~ '^[0-9a-f]{32}$'),
  constraint chk_pp_snapshot_lifecycle check (lifecycle_status in ('ACTIVE', 'ARCHIVED'))
);

comment on table public.pokedex_progress_snapshot is
  'P8-H (5401): fotografia do progresso da coleção Pokédex devolvido pela 5188 no fechamento do dia de referência; gravada só quando algo muda ou quando a cobertura (re)começa.';

create table public.pokedex_progress_snapshot_generation (
  collection_id      uuid    not null,
  reference_day      date    not null,
  generation_code    text    not null,
  generation_ordinal integer not null,
  species_count      integer not null,
  conquered_count    integer not null,
  is_selected        boolean not null,
  constraint pk_pokedex_progress_snapshot_generation primary key (collection_id, reference_day, generation_code),
  constraint fk_pp_snapshot_generation_snapshot foreign key (collection_id, reference_day)
    references public.pokedex_progress_snapshot (collection_id, reference_day) on update restrict on delete cascade,
  constraint chk_pp_generation_code check (btrim(generation_code) <> ''),
  constraint chk_pp_generation_ordinal check (generation_ordinal > 0),
  constraint chk_pp_generation_counts check (species_count >= 0 and conquered_count >= 0 and conquered_count <= species_count)
);

comment on table public.pokedex_progress_snapshot_generation is
  'P8-H (5401): vetor da 5201 na fotografia — TODAS as gerações catalogadas, selecionadas ou não (espécies, conquistadas, seleção). Soma das selecionadas = totais da fotografia.';

create table public.pokedex_progress_coverage (
  collection_id uuid not null references public.collection(id) on update restrict on delete cascade,
  covered_from  date not null,
  covered_to    date not null,
  constraint pk_pokedex_progress_coverage primary key (collection_id, covered_from),
  constraint chk_pp_coverage_range check (covered_to >= covered_from)
);

create index ix_pp_coverage_collection_to on public.pokedex_progress_coverage (collection_id, covered_to desc);

comment on table public.pokedex_progress_coverage is
  'P8-H (5401): dias de fechamento comprovados por coleção Pokédex, em intervalos contínuos. Dia fora de todo intervalo = lacuna.';

alter table public.pokedex_progress_capture_run          enable row level security;
alter table public.pokedex_progress_snapshot             enable row level security;
alter table public.pokedex_progress_snapshot_generation  enable row level security;
alter table public.pokedex_progress_coverage             enable row level security;

revoke all on table public.pokedex_progress_capture_run         from public, anon, authenticated, service_role;
revoke all on table public.pokedex_progress_snapshot            from public, anon, authenticated, service_role;
revoke all on table public.pokedex_progress_snapshot_generation from public, anon, authenticated, service_role;
revoke all on table public.pokedex_progress_coverage            from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- 2. Fechamento de UMA coleção (interna). Chamada pela rotina diária, sempre dentro de um bloco
--    com EXCEPTION próprio (subtransação): uma falha desfaz cobertura, fotografia e identidade
--    daquela coleção. Retorna 'written' | 'processed' | 'skipped'; falha = exceção.
--    p_write = false: mesmo percurso (identidade + 5188 + 5201 + conferências), sem escrita.
-- ---------------------------------------------------------------------------------------------

create function internal.capture_pokedex_progress_collection(
  p_collection_id uuid,
  p_day           date,
  p_run           uuid,
  p_write         boolean
)
returns text
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_today      date := (clock_timestamp() at time zone 'America/Sao_Paulo')::date;
  v_owner      uuid;
  v_life       text;
  v_s_id       text;
  v_s_policy   text;
  v_s_total    bigint;
  v_s_sat      bigint;
  v_s_pct      numeric;
  v_gen        jsonb;
  v_n          integer;
  v_distinct   integer;
  v_valid      boolean;
  v_sel_total  bigint;
  v_sel_conq   bigint;
  v_fp         text;
  v_cov_from   date;
  v_cov_to     date;
  v_has_cov    boolean;
  v_opens      boolean;
  v_last       record;
  v_has_last   boolean;
  v_last_gen   jsonb;
begin
  if p_collection_id is null or p_day is null or p_write is null then
    raise exception using errcode = '22023', message = 'P8H_INVALID_ARGUMENT';
  end if;
  -- Só dias já encerrados: nunca o dia corrente nem o futuro.
  if p_day > v_today - 1 then
    raise exception using errcode = 'P0001', message = 'P8H_FUTURE_DAY';
  end if;

  select c.owner_user_id, c.lifecycle_status into v_owner, v_life
  from public.collection c
  join public.collection_reference cr on cr.collection_id = c.id and cr.reference_kind = 'POKEDEX'
  join public.collection_pokedex_reference cpr on cpr.collection_reference_id = cr.id
  where c.id = p_collection_id
    and c.mode = 'REFERENCE_BASED'
    and c.completion_policy = 'REFERENCE_POSITION';
  if v_owner is null then
    raise exception using errcode = 'P0001', message = 'P8H_NOT_POKEDEX';
  end if;

  if p_write then
    -- Idempotência: dia já coberto para esta coleção.
    if exists (select 1 from public.pokedex_progress_coverage k
               where k.collection_id = p_collection_id and p_day between k.covered_from and k.covered_to) then
      return 'skipped';
    end if;
    -- Nunca retroativo: nada em dia anterior ao último comprovado ou fotografado (nem em lacuna).
    if exists (select 1 from public.pokedex_progress_coverage k
               where k.collection_id = p_collection_id and k.covered_to >= p_day)
       or exists (select 1 from public.pokedex_progress_snapshot l
                  where l.collection_id = p_collection_id and l.reference_day >= p_day) then
      raise exception using errcode = 'P0001', message = 'P8H_RETROACTIVE_DAY';
    end if;
  end if;

  -- Identidade do titular SÓ aqui, nas duas configurações lidas por auth.uid(); conferida antes
  -- das leituras canônicas e limpa logo depois delas. Em falha, o bloco do chamador a desfaz.
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  if (select auth.uid()) is distinct from v_owner then
    raise exception using errcode = 'P0001', message = 'P8H_IDENTITY_MISMATCH';
  end if;

  select count(*), min(r.collection_id::text), min(r.completion_policy), min(r.total_positions), min(r.satisfied_positions), min(r.progress_percentage)
    into v_n, v_s_id, v_s_policy, v_s_total, v_s_sat, v_s_pct
  from public.collection_completion_summary(p_collection_id) r;
  if v_n <> 1 or v_s_id is distinct from p_collection_id::text then
    raise exception using errcode = 'P0001', message = 'P8H_SUMMARY_MISMATCH';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'code', g.generation_code, 'ordinal', g.generation_ordinal, 'species', g.species_count,
           'conquered', g.satisfied_count, 'selected', g.is_selected)
           order by g.generation_ordinal, g.generation_code), '[]'::jsonb),
         count(*),
         count(distinct g.generation_code),
         bool_and(g.generation_code is not null and btrim(g.generation_code) <> '' and g.generation_ordinal > 0
                  and g.species_count >= 0 and g.satisfied_count >= 0 and g.satisfied_count <= g.species_count
                  and g.is_selected is not null),
         coalesce(sum(g.species_count) filter (where g.is_selected), 0),
         coalesce(sum(g.satisfied_count) filter (where g.is_selected), 0)
    into v_gen, v_n, v_distinct, v_valid, v_sel_total, v_sel_conq
  from public.get_my_pokedex_generation_options(p_collection_id) g;

  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);

  if v_s_policy is distinct from 'REFERENCE_POSITION' or v_s_total is null or v_s_sat is null or v_s_pct is null
     or v_s_total < 0 or v_s_sat < 0 or v_s_sat > v_s_total or v_s_pct < 0 or v_s_pct > 100 then
    raise exception using errcode = 'P0001', message = 'P8H_SUMMARY_MISMATCH';
  end if;
  if v_n = 0 or v_distinct <> v_n or not coalesce(v_valid, false)
     or v_sel_total <> v_s_total or v_sel_conq <> v_s_sat then
    raise exception using errcode = 'P0001', message = 'P8H_GENERATION_MISMATCH';
  end if;

  v_fp := md5(coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.collection_completion_summary(uuid)')), '')
              || ':' ||
              coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_generation_options(uuid)')), ''));

  if not p_write then
    return 'processed';
  end if;

  -- Cobertura: contínua (fim = D−1) estende; senão abre intervalo novo (início ou retomada).
  select k.covered_from, k.covered_to into v_cov_from, v_cov_to
  from public.pokedex_progress_coverage k
  where k.collection_id = p_collection_id
  order by k.covered_to desc
  limit 1;
  v_has_cov := found;
  v_opens := not v_has_cov or v_cov_to <> p_day - 1;
  if v_opens then
    insert into public.pokedex_progress_coverage (collection_id, covered_from, covered_to)
    values (p_collection_id, p_day, p_day);
  else
    update public.pokedex_progress_coverage k
    set covered_to = p_day
    where k.collection_id = p_collection_id and k.covered_from = v_cov_from;
  end if;

  -- Fotografia: ao abrir intervalo, sempre; senão só se mudou algo (totais, percentual, situação,
  -- versão da regra ou qualquer valor do vetor por geração).
  select l.reference_day, l.lifecycle_status, l.total_species, l.conquered_species, l.progress_percentage, l.rule_fingerprint
    into v_last
  from public.pokedex_progress_snapshot l
  where l.collection_id = p_collection_id
  order by l.reference_day desc
  limit 1;
  v_has_last := found;
  if v_has_last then
    select coalesce(jsonb_agg(jsonb_build_object(
             'code', x.generation_code, 'ordinal', x.generation_ordinal, 'species', x.species_count,
             'conquered', x.conquered_count, 'selected', x.is_selected)
             order by x.generation_ordinal, x.generation_code), '[]'::jsonb)
      into v_last_gen
    from public.pokedex_progress_snapshot_generation x
    where x.collection_id = p_collection_id and x.reference_day = v_last.reference_day;
  end if;

  if v_opens or not v_has_last
     or v_last.total_species       is distinct from v_s_total::integer
     or v_last.conquered_species   is distinct from v_s_sat::integer
     or v_last.progress_percentage is distinct from v_s_pct
     or v_last.lifecycle_status    is distinct from v_life
     or v_last.rule_fingerprint    is distinct from v_fp
     or v_last_gen                 is distinct from v_gen then
    insert into public.pokedex_progress_snapshot (
      collection_id, reference_day, captured_at, run_id, lifecycle_status,
      total_species, conquered_species, progress_percentage, rule_fingerprint, opens_coverage)
    values (
      p_collection_id, p_day, clock_timestamp(), p_run, v_life,
      v_s_total, v_s_sat, v_s_pct, v_fp, v_opens);
    insert into public.pokedex_progress_snapshot_generation (
      collection_id, reference_day, generation_code, generation_ordinal, species_count, conquered_count, is_selected)
    select p_collection_id, p_day, e.code, e.ordinal, e.species, e.conquered, e.selected
    from jsonb_to_recordset(v_gen) as e(code text, ordinal integer, species integer, conquered integer, selected boolean);
    return 'written';
  end if;

  return 'processed';
end;
$fn$;

revoke all on function internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean) from public, anon, authenticated, service_role;

comment on function internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean) is
  'P8-H (5401): fechamento de UMA coleção Pokédex num dia encerrado (5188 + 5201 com a identidade do titular restrita à chamada). Nunca retroativo, idempotente por dia. Interna: só o dono do banco.';

-- ---------------------------------------------------------------------------------------------
-- 3. Rotina diária (interna). Mesma semântica do R2-F (dia D, janela até 03h00, trava, contadores),
--    com trava e registro próprios. p_dry_run = true: percurso completo sem escrita e sem janela.
-- ---------------------------------------------------------------------------------------------

create function internal.capture_pokedex_progress(p_dry_run boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_local      timestamp := (clock_timestamp() at time zone 'America/Sao_Paulo');
  v_day        date      := (clock_timestamp() at time zone 'America/Sao_Paulo')::date - 1;
  v_run        uuid;
  v_expected   integer := 0;
  v_processed  integer := 0;
  v_written    integer := 0;
  v_skipped    integer := 0;
  v_failed     integer := 0;
  v_late       integer := 0;
  v_last_state text;
  v_last_code  text;
  v_status     text;
  v_started    timestamptz := clock_timestamp();
  v_now_local  timestamp;
  v_outcome    text;
  c            record;
begin
  if p_dry_run is null then
    raise exception using errcode = '22023', message = 'P8H_INVALID_ARGUMENT';
  end if;

  if not p_dry_run then
    if v_local::time >= time '03:00' then
      insert into public.pokedex_progress_capture_run (reference_day, status, finished_at)
      values (v_day, 'OUTSIDE_WINDOW', clock_timestamp())
      returning id into v_run;
      return jsonb_build_object('status', 'OUTSIDE_WINDOW', 'reference_day', v_day, 'local_time', v_local, 'run_id', v_run);
    end if;
    if not pg_try_advisory_xact_lock(hashtext('mmkyu.p8h.pokedex_progress_capture')) then
      insert into public.pokedex_progress_capture_run (reference_day, status, finished_at)
      values (v_day, 'SKIPPED_CONCURRENT', clock_timestamp())
      returning id into v_run;
      return jsonb_build_object('status', 'SKIPPED_CONCURRENT', 'reference_day', v_day, 'run_id', v_run);
    end if;
    delete from public.pokedex_progress_capture_run r where r.started_at < clock_timestamp() - interval '400 days';
    insert into public.pokedex_progress_capture_run (reference_day, status)
    values (v_day, 'RUNNING')
    returning id into v_run;
  end if;

  select count(*) into v_expected
  from public.collection col
  join public.collection_reference cr on cr.collection_id = col.id and cr.reference_kind = 'POKEDEX'
  join public.collection_pokedex_reference cpr on cpr.collection_reference_id = cr.id
  where col.mode = 'REFERENCE_BASED'
    and col.completion_policy = 'REFERENCE_POSITION';

  for c in
    select col.id
    from public.collection col
    join public.collection_reference cr on cr.collection_id = col.id and cr.reference_kind = 'POKEDEX'
    join public.collection_pokedex_reference cpr on cpr.collection_reference_id = cr.id
    where col.mode = 'REFERENCE_BASED'
      and col.completion_policy = 'REFERENCE_POSITION'
    order by col.id
  loop
    if not p_dry_run then
      v_now_local := (clock_timestamp() at time zone 'America/Sao_Paulo');
      if v_now_local::date <> v_day + 1 or v_now_local::time >= time '03:00' then
        exit;
      end if;
    end if;

    begin
      v_outcome := internal.capture_pokedex_progress_collection(c.id, v_day, v_run, not p_dry_run);
    exception when others then
      -- A subtransação desfez cobertura, fotografia e identidade desta coleção.
      v_outcome := 'failed';
      v_last_state := sqlstate;
      v_last_code := case when sqlerrm ~ '^P8H_[A-Z_]{1,40}$' then sqlerrm else null end;
    end;

    if v_outcome = 'written' then
      v_processed := v_processed + 1;
      v_written := v_written + 1;
    elsif v_outcome = 'processed' then
      v_processed := v_processed + 1;
    elsif v_outcome = 'skipped' then
      v_skipped := v_skipped + 1;
    else
      v_failed := v_failed + 1;
    end if;
  end loop;

  v_late := v_expected - v_processed - v_skipped - v_failed;

  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);

  v_status := case when v_failed = 0 and v_late = 0 then 'COMPLETED'
                   when v_processed + v_skipped > 0 then 'PARTIAL'
                   else 'FAILED' end;

  if not p_dry_run then
    update public.pokedex_progress_capture_run r
    set finished_at = clock_timestamp(), status = v_status, expected_count = v_expected, processed_count = v_processed,
        written_count = v_written, skipped_count = v_skipped, failed_count = v_failed, late_count = v_late,
        last_error_sqlstate = v_last_state, last_error_code = v_last_code
    where r.id = v_run;
  end if;

  return jsonb_build_object(
    'status', v_status,
    'dry_run', p_dry_run,
    'reference_day', v_day,
    'run_id', v_run,
    'expected', v_expected,
    'processed', v_processed,
    'written', v_written,
    'skipped', v_skipped,
    'failed', v_failed,
    'late', v_late,
    'last_error_sqlstate', v_last_state,
    'last_error_code', v_last_code,
    'identity_clear', coalesce(current_setting('request.jwt.claims', true), '') = ''
                      and coalesce(current_setting('request.jwt.claim.sub', true), '') = '',
    'ms', round(extract(epoch from (clock_timestamp() - v_started)) * 1000));
end;
$fn$;

revoke all on function internal.capture_pokedex_progress(boolean) from public, anon, authenticated, service_role;

comment on function internal.capture_pokedex_progress(boolean) is
  'P8-H (5401): fechamento diário do progresso das coleções Pokédex (regras do R2-F, mecanismo próprio). Interna: só o dono (pg_cron, 5402). p_dry_run = percurso completo sem escrita.';

-- ---------------------------------------------------------------------------------------------
-- 4. Leitura do titular. Só a coleção Pokédex do próprio titular; o resto → P0002 neutro.
--    Somente leitura: consultar nunca gera fotografia.
-- ---------------------------------------------------------------------------------------------

create function public.get_my_pokedex_progress_history(p_collection_id uuid)
returns jsonb
language plpgsql
security definer
stable
set search_path = ''
as $fn$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if p_collection_id is null then
    raise exception 'INVALID_ARGUMENT' using errcode = '22023';
  end if;
  perform 1
  from public.collection c
  join public.collection_reference cr on cr.collection_id = c.id and cr.reference_kind = 'POKEDEX'
  join public.collection_pokedex_reference cpr on cpr.collection_reference_id = cr.id
  where c.id = p_collection_id
    and c.owner_user_id = v_uid
    and c.mode = 'REFERENCE_BASED'
    and c.completion_policy = 'REFERENCE_POSITION';
  if not found then
    raise exception 'COLLECTION_NOT_FOUND' using errcode = 'P0002';
  end if;

  return jsonb_build_object(
    'tracking_since',   (select min(k.covered_from) from public.pokedex_progress_coverage k where k.collection_id = p_collection_id),
    'last_covered_day', (select max(k.covered_to)   from public.pokedex_progress_coverage k where k.collection_id = p_collection_id),
    'coverage', coalesce((
      select jsonb_agg(jsonb_build_object('from', k.covered_from, 'to', k.covered_to) order by k.covered_from)
      from public.pokedex_progress_coverage k
      where k.collection_id = p_collection_id), '[]'::jsonb),
    'snapshots', coalesce((
      select jsonb_agg(jsonb_build_object(
               'day', l.reference_day,
               'captured_at', l.captured_at,
               'lifecycle_status', l.lifecycle_status,
               'total', l.total_species,
               'conquered', l.conquered_species,
               'progress', l.progress_percentage,
               'rule_fingerprint', l.rule_fingerprint,
               'opens_coverage', l.opens_coverage,
               'generations', coalesce((
                 select jsonb_agg(jsonb_build_object(
                          'code', x.generation_code, 'ordinal', x.generation_ordinal, 'species', x.species_count,
                          'conquered', x.conquered_count, 'selected', x.is_selected)
                          order by x.generation_ordinal, x.generation_code)
                 from public.pokedex_progress_snapshot_generation x
                 where x.collection_id = l.collection_id and x.reference_day = l.reference_day), '[]'::jsonb))
             order by l.reference_day)
      from public.pokedex_progress_snapshot l
      where l.collection_id = p_collection_id), '[]'::jsonb));
end;
$fn$;

revoke all on function public.get_my_pokedex_progress_history(uuid) from public, anon, service_role;
grant execute on function public.get_my_pokedex_progress_history(uuid) to authenticated;

comment on function public.get_my_pokedex_progress_history(uuid) is
  'P8-H (5401): histórico do progresso da coleção Pokédex do titular — início do acompanhamento, cobertura, fotografias e vetor por geração. auth.uid() obrigatório; coleção alheia, compartilhada com você, de outro tipo ou inexistente → P0002 neutro. Somente leitura.';

-- ---------------------------------------------------------------------------------------------
-- 5. Postcheck (mesma transação)
-- ---------------------------------------------------------------------------------------------

do $post$
declare
  v_t text;
begin
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)')) is distinct from 'd48b7caba9c674c48fcf5de2790449a4'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_pokedex_progress(boolean)')) is distinct from '8e58debd709352e6c662605094c44864'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_progress_history(uuid)')) is distinct from 'a3bb4e5c72519a4116a5e9eb4484be46' then
    raise exception 'POSTCHECK P8-H: corpo das funções diverge do arquivo';
  end if;
  if exists (select 1 from pg_catalog.pg_proc p
             where p.oid in (to_regprocedure('internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)'),
                             to_regprocedure('internal.capture_pokedex_progress(boolean)'),
                             to_regprocedure('public.get_my_pokedex_progress_history(uuid)'))
               and not (p.prosecdef and p.proconfig = array['search_path=""'])) then
    raise exception 'POSTCHECK P8-H: função sem SECURITY DEFINER ou search_path vazio';
  end if;
  if (select p.provolatile from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_progress_history(uuid)')) <> 's' then
    raise exception 'POSTCHECK P8-H: leitura não é STABLE';
  end if;
  if exists (select 1 from (values ('anon'), ('authenticated'), ('service_role')) r(n)
             where pg_catalog.has_function_privilege(r.n, to_regprocedure('internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)'), 'EXECUTE')
                or pg_catalog.has_function_privilege(r.n, to_regprocedure('internal.capture_pokedex_progress(boolean)'), 'EXECUTE')) then
    raise exception 'POSTCHECK P8-H: rotina interna executável por cliente';
  end if;
  if not pg_catalog.has_function_privilege('authenticated', to_regprocedure('public.get_my_pokedex_progress_history(uuid)'), 'EXECUTE')
     or pg_catalog.has_function_privilege('anon', to_regprocedure('public.get_my_pokedex_progress_history(uuid)'), 'EXECUTE')
     or pg_catalog.has_function_privilege('service_role', to_regprocedure('public.get_my_pokedex_progress_history(uuid)'), 'EXECUTE') then
    raise exception 'POSTCHECK P8-H: privilégio da leitura diferente do contrato';
  end if;
  if exists (select 1 from pg_catalog.pg_proc pr cross join lateral aclexplode(coalesce(pr.proacl, acldefault('f', pr.proowner))) a
             where pr.oid in (to_regprocedure('internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)'),
                              to_regprocedure('internal.capture_pokedex_progress(boolean)'),
                              to_regprocedure('public.get_my_pokedex_progress_history(uuid)'))
               and a.grantee = 0) then
    raise exception 'POSTCHECK P8-H: EXECUTE para PUBLIC';
  end if;
  for v_t in select unnest(array['public.pokedex_progress_capture_run', 'public.pokedex_progress_snapshot',
                                 'public.pokedex_progress_snapshot_generation', 'public.pokedex_progress_coverage']) loop
    if not (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass(v_t))
       or exists (select 1 from pg_catalog.pg_policy p where p.polrelid = to_regclass(v_t))
       or exists (select 1 from (values ('anon'), ('authenticated'), ('service_role')) r(n)
                  where pg_catalog.has_table_privilege(r.n, v_t, 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')) then
      raise exception 'POSTCHECK P8-H: tabela % com acesso de cliente, política ou sem RLS', v_t;
    end if;
  end loop;
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_collection_completion(boolean)')) is distinct from '827139f6dfad0549c0ffd505b120e2b8'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_collection_completion_history(uuid)')) is distinct from '1cfb2bff78014099c283862a7e720062'
     or (select md5(j.command) from cron.job j where j.jobname = 'collection-completion-daily-capture') is distinct from '6b82e8d0501f1ac5f33bc34df381865c'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.collection_completion_summary(uuid)')) is distinct from '27ccf51208b270822f01fe5188de06a1'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_generation_options(uuid)')) is distinct from '64ba37698aad910c9fec176a80a4659c' then
    raise exception 'POSTCHECK P8-H: R2-F, 5188 ou 5201 alterados';
  end if;
  if exists (select 1 from cron.job j where j.jobname = 'pokedex-progress-daily-capture') then
    raise exception 'POSTCHECK P8-H: agendamento não pertence à 5401';
  end if;
end;
$post$;

commit;
