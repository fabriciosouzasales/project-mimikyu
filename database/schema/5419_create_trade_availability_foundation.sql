/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5419 - CI-02A: fundação da disponibilidade de exemplares para troca
Versão......: 1.2 (2026-12-07, CI-02A REVIEW-FIX-01: classificação, gravação e contagem do MAKE_AVAILABLE num só
              comando + invariante das contagens; 1.1: motivos dos inelegíveis; 1.0: rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Executar só pelo executor STD-005 (CI02A_MANIFEST.txt), com
              autorização expressa: PRE (gate) → 5419 → POST (gate).
Autor.......: Fabrício Sales / Claude
Contrato....: docs/domain-modeling/connections/ci-01-collector-profile-contract.md §20 (premissas P1–P7 do
              CI-02, aprovadas pelo proprietário em 2026-12-07); concept-decisions C-53, C-54, C-101; D-15.
Objetivo....: o titular adulto classifica, de forma privada, exemplares do PRÓPRIO acervo para futuras trocas.
              Nada fica visível a terceiros: não existe leitura de outro titular e network_discovery_open()
              continua false. Sem solicitação, contato, negociação, reserva, matching, venda ou marketplace.
Estados.....: SEM MARCAÇÃO (ausência de linha) | AVAILABLE (disponível para troca) | NOT_NEGOTIABLE (protegido).
              Uma linha por exemplar: disponibilidade e proteção são mutuamente exclusivas por construção.
Transições..: MAKE_AVAILABLE  sem marcação → AVAILABLE, só exemplar LIVRE (P1); protegido é inelegível (P5:
                              nunca remove a proteção implicitamente); exige titular adulto (5414).
              WITHDRAW        AVAILABLE → sem marcação.
              PROTECT         sem marcação | AVAILABLE → NOT_NEGOTIABLE (restringe; vale para qualquer exemplar
                              do acervo, organizado ou não).
              UNPROTECT       NOT_NEGOTIABLE → sem marcação (ação expressa; não disponibiliza).
              Repetir uma ação é idempotente (conta como "inalterado").
Elegível....: exemplar do inventário do titular, sem alocação em coleção (collection_allocation), sem bolso em
              fichário digital (collection_layout_slot_assignment) e sem proteção (P1).
P7..........: gatilhos POR INSTRUÇÃO em collection_allocation e collection_layout_slot_assignment (INSERT e
              UPDATE) retiram a disponibilidade de todo exemplar associado/alocado, QUALQUER que seja o escritor
              (RPC do titular, EDITOR, montagem/auto-organização do fichário, cadastro em lote ou escrita
              direta). Registram um aviso discreto por exemplar (trade_availability_revocation). Desvincular
              depois NÃO restaura nada. A proteção não é afetada (organizar não a contradiz).
Integridade.: gatilho BEFORE em trade_availability trava o exemplar (FOR UPDATE) e recusa AVAILABLE para
              exemplar organizado ou fora de inventário, e NOT_NEGOTIABLE → AVAILABLE direto. A trava conflita
              com a trava de chave estrangeira (KEY SHARE) que toda inserção de alocação/bolso toma no
              exemplar: disponibilizar × organizar em paralelo serializam — ou a organização espera e o
              gatilho P7 retira a disponibilidade, ou a disponibilização espera e encontra o exemplar
              organizado. inventory_id do exemplar é imutável (gatilho F1 da 5405), então a titularidade da
              classificação não muda; sair do acervo apaga a classificação e o aviso (ON DELETE CASCADE).
Rede........: independente da participação (P6): pausar ou sair não toca nestas tabelas; a futura
              visibilidade (CI-04) exigirá participação ativa — nada aqui expõe dados.
Estratégias.: candidatos, nunca disponibilização automática (P2/P3). Identidade canônica de "carta" =
              variante + idioma (R1-B/R1-G, "Cartas repetidas"). ALL_FREE = todos os exemplares livres sem
              marcação. KEEP_ONE = os mesmos, menos um exemplar por grupo quando nenhum exemplar do grupo já
              está preservado (em coleção, em fichário ou protegido); o exemplar mantido é o de melhor
              condição (card_condition.condition_order), depois o mais antigo.
Escala......: lote de até 500 exemplares por chamada; leituras paginadas por chave (p_after, até 500 linhas).
              Um acervo de 5.000 exemplares é classificado em ~10 chamadas, sem depender da página da tela.
Contrato....:
  set_my_trade_classification(p_physical_card_ids uuid[], p_action text)
      → (requested_count, changed_count, unchanged_count, ineligible_count,
         ineligible_protected, ineligible_collection, ineligible_binder)   — contagens reais, motivo por exemplar
  get_my_trade_overview()                                         → jsonb (contagens e candidatos)
  get_my_trade_candidates(p_strategy, p_after, p_limit)           → exemplares candidatos (keyset)
  get_my_trade_classified(p_state, p_after, p_limit)              → exemplares classificados (keyset)
  get_my_trade_states(p_physical_card_ids uuid[])                 → estado e impedimento por exemplar
  get_my_trade_revocations(p_limit)                               → avisos de retirada automática
  dismiss_my_trade_revocations(p_physical_card_ids uuid[])        → descarta avisos (null = todos)
Erros.......: 28000 NOT_AUTHENTICATED; 22023 INVALID_ACTION | INVALID_STRATEGY | INVALID_STATE | INVALID_BATCH |
              BATCH_TOO_LARGE | INVALID_LIMIT | PHYSICAL_CARD_NOT_FOUND (lote todo ou nada na titularidade);
              42501 AGE_RESTRICTED (5414); 55000 TRADE_NOT_IN_INVENTORY | TRADE_NOT_ELIGIBLE | TRADE_PROTECTED |
              TRADE_IMMUTABLE_IDENTITY (gatilho; inalcançáveis pelas RPCs) | TRADE_COUNT_MISMATCH (invariante do
              resultado do lote; desfaz a chamada inteira).
Acesso......: duas tabelas com RLS ligada, NENHUMA política e nenhum privilégio para anon/authenticated. Sete
              funções do titular (SECURITY DEFINER, search_path vazio, auth.uid() obrigatório, só o inventário
              do próprio titular) com EXECUTE só para authenticated. Quatro funções internas sem EXECUTE para
              anon e authenticated. EDITOR de coleção compartilhada não ganha nenhum direito aqui.
Não altera..: physical_card (nenhum gatilho novo nela; lista de gatilhos da F1 preservada), inventário,
              coleções, fichários, completude, Rede, documentos ou contas.
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if to_regclass('public.trade_availability') is not null
     or to_regclass('public.trade_availability_revocation') is not null then
    raise exception 'PRECHECK 5419: tabelas de disponibilidade já existem';
  end if;
  if exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public' and (p.proname like '%my\_trade\_%' or p.proname like 'trade\_%')) then
    raise exception 'PRECHECK 5419: funções de disponibilidade já existem';
  end if;
  if to_regprocedure('public.platform_require_adult(uuid)') is null
     or to_regprocedure('public.platform_age_band(integer)') is null
     or to_regprocedure('public.network_discovery_open()') is null then
    raise exception 'PRECHECK 5419: dependências 5409/5413/5414 ausentes';
  end if;
  if (select string_agg(c.code || ':' || c.condition_order, ',' order by c.condition_order) from public.card_condition c)
     is distinct from 'M:1,NM:2,LP:3,MP:4,HP:5,DMG:6' then
    raise exception 'PRECHECK 5419: escala card_condition diverge (C-105)';
  end if;
  if not exists (select 1 from pg_catalog.pg_trigger t
                  where t.tgrelid = 'public.physical_card'::regclass
                    and t.tgname = 'trg_f1_physical_card_identity_guard' and t.tgenabled = 'O') then
    raise exception 'PRECHECK 5419: guarda de identidade do exemplar (5405) ausente — inventory_id precisa ser imutável';
  end if;
  if not exists (select 1 from pg_catalog.pg_constraint k where k.conrelid = 'public.collection_allocation'::regclass
                  and k.contype = 'u' and k.conkey = array[(select a.attnum from pg_catalog.pg_attribute a
                    where a.attrelid = 'public.collection_allocation'::regclass and a.attname = 'physical_card_id')]::int2[])
     or not exists (select 1 from pg_catalog.pg_constraint k where k.conrelid = 'public.collection_layout_slot_assignment'::regclass
                  and k.contype in ('u', 'p') and k.conkey = array[(select a.attnum from pg_catalog.pg_attribute a
                    where a.attrelid = 'public.collection_layout_slot_assignment'::regclass and a.attname = 'physical_card_id')]::int2[])
  then
    raise exception 'PRECHECK 5419: physical_card_id não é único em alocação ou bolso';
  end if;
  if exists (select 1 from pg_catalog.pg_trigger t
              where t.tgrelid in ('public.collection_allocation'::regclass, 'public.collection_layout_slot_assignment'::regclass)
                and t.tgname like 'trg\_trade\_%') then
    raise exception 'PRECHECK 5419: gatilhos de disponibilidade já existem';
  end if;
end
$pre$;

-- ---------------------------------------------------------------- tabelas

create table public.trade_availability (
  physical_card_id uuid        not null,
  inventory_id     uuid        not null,
  state            text        not null,
  classified_at    timestamptz not null default now(),
  constraint pk_trade_availability primary key (physical_card_id),
  constraint fk_trade_availability_card foreign key (physical_card_id)
    references public.physical_card (id) on update restrict on delete cascade,
  constraint fk_trade_availability_inventory foreign key (inventory_id)
    references public.inventory (id) on update restrict on delete cascade,
  constraint chk_trade_availability_state check (state in ('AVAILABLE', 'NOT_NEGOTIABLE'))
);

comment on table public.trade_availability is
  'CI-02A (C-53): classificação privada do titular por exemplar — AVAILABLE (disponível para troca) ou NOT_NEGOTIABLE (protegido); sem linha = sem marcação. Escrita só por set_my_trade_classification; AVAILABLE só para exemplar livre (gatilho trg_trade_availability_guard); retirada automática ao organizar (P7). Nunca lida por terceiros.';

create index ix_trade_availability_inventory_state
  on public.trade_availability (inventory_id, state, physical_card_id);

create table public.trade_availability_revocation (
  physical_card_id uuid        not null,
  inventory_id     uuid        not null,
  reason           text        not null,
  revoked_at       timestamptz not null default now(),
  constraint pk_trade_availability_revocation primary key (physical_card_id),
  constraint fk_trade_availability_revocation_card foreign key (physical_card_id)
    references public.physical_card (id) on update restrict on delete cascade,
  constraint fk_trade_availability_revocation_inventory foreign key (inventory_id)
    references public.inventory (id) on update restrict on delete cascade,
  constraint chk_trade_availability_revocation_reason check (reason in ('COLLECTION', 'BINDER'))
);

comment on table public.trade_availability_revocation is
  'CI-02A (P7): aviso discreto ao titular de que a disponibilidade de um exemplar foi retirada automaticamente ao associá-lo a uma coleção (COLLECTION) ou alocá-lo em fichário digital (BINDER). Um aviso por exemplar (o mais recente); descartado pelo titular ou ao reclassificar; sai com o exemplar.';

create index ix_trade_availability_revocation_inventory
  on public.trade_availability_revocation (inventory_id, revoked_at desc);

alter table public.trade_availability enable row level security;
alter table public.trade_availability_revocation enable row level security;

revoke all on table public.trade_availability from public;
revoke all on table public.trade_availability from anon;
revoke all on table public.trade_availability from authenticated;
revoke all on table public.trade_availability_revocation from public;
revoke all on table public.trade_availability_revocation from anon;
revoke all on table public.trade_availability_revocation from authenticated;

-- ---------------------------------------------------------------- integridade (BEFORE, por linha)

create function public.trade_availability_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_inv uuid;
begin
  if tg_op = 'UPDATE' and new.physical_card_id is distinct from old.physical_card_id then
    raise exception 'TRADE_IMMUTABLE_IDENTITY' using errcode = '55000';
  end if;
  -- Trava o exemplar: serializa com a trava de chave estrangeira de toda alocação/bolso nova.
  select pc.inventory_id into v_inv
    from public.physical_card pc
   where pc.id = new.physical_card_id
     for update;
  if v_inv is null then
    raise exception 'TRADE_NOT_IN_INVENTORY' using errcode = '55000';
  end if;
  new.inventory_id := v_inv;
  if tg_op = 'UPDATE' and old.state = 'NOT_NEGOTIABLE' and new.state = 'AVAILABLE' then
    raise exception 'TRADE_PROTECTED' using errcode = '55000';
  end if;
  if new.state = 'AVAILABLE'
     and (exists (select 1 from public.collection_allocation a where a.physical_card_id = new.physical_card_id)
          or exists (select 1 from public.collection_layout_slot_assignment s where s.physical_card_id = new.physical_card_id)) then
    raise exception 'TRADE_NOT_ELIGIBLE' using errcode = '55000';
  end if;
  return new;
end
$fn$;

create trigger trg_trade_availability_guard
  before insert or update on public.trade_availability
  for each row execute function public.trade_availability_guard();

-- ---------------------------------------------------------------- P7: retirada automática ao organizar

-- Por instrução, com a tabela de transição: um DELETE por instrução, qualquer que seja o tamanho do lote.
-- tg_argv[0] = motivo do aviso ('COLLECTION' | 'BINDER'). Proteção (NOT_NEGOTIABLE) não é tocada.
create function public.trade_availability_revoke_on_organize()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  with gone as (
    delete from public.trade_availability t
     where t.state = 'AVAILABLE'
       and t.physical_card_id in (select n.physical_card_id from new_rows n where n.physical_card_id is not null)
    returning t.physical_card_id, t.inventory_id
  )
  insert into public.trade_availability_revocation as r (physical_card_id, inventory_id, reason, revoked_at)
  select g.physical_card_id, g.inventory_id, tg_argv[0], now() from gone g
  on conflict (physical_card_id) do update
     set reason = excluded.reason, revoked_at = excluded.revoked_at;
  return null;
end
$fn$;

create trigger trg_trade_revoke_on_allocation_insert
  after insert on public.collection_allocation
  referencing new table as new_rows
  for each statement execute function public.trade_availability_revoke_on_organize('COLLECTION');

create trigger trg_trade_revoke_on_allocation_update
  after update on public.collection_allocation
  referencing new table as new_rows
  for each statement execute function public.trade_availability_revoke_on_organize('COLLECTION');

create trigger trg_trade_revoke_on_slot_insert
  after insert on public.collection_layout_slot_assignment
  referencing new table as new_rows
  for each statement execute function public.trade_availability_revoke_on_organize('BINDER');

create trigger trg_trade_revoke_on_slot_update
  after update on public.collection_layout_slot_assignment
  referencing new table as new_rows
  for each statement execute function public.trade_availability_revoke_on_organize('BINDER');

-- ---------------------------------------------------------------- leituras internas

-- Um registro por exemplar do inventário: classificação e organização (coleção, fichário).
create function public.trade_copy_flags(p_inventory_id uuid)
returns table (
  physical_card_id uuid,
  card_variant_id  uuid,
  language_id      uuid,
  condition_code   text,
  condition_order  integer,
  created_at       timestamptz,
  state            text,
  in_collection    boolean,
  in_binder        boolean
)
language sql
stable
set search_path = ''
as $fn$
  select pc.id, pc.card_variant_id, pc.language_id, pc.condition_code, cc.condition_order::integer, pc.created_at,
         t.state,
         exists (select 1 from public.collection_allocation a where a.physical_card_id = pc.id),
         exists (select 1 from public.collection_layout_slot_assignment s where s.physical_card_id = pc.id)
    from public.physical_card pc
    join public.card_condition cc on cc.code = pc.condition_code
    left join public.trade_availability t on t.physical_card_id = pc.id
   where pc.inventory_id = p_inventory_id
$fn$;

-- Candidatos por estratégia (P2): só exemplares livres e sem marcação. Grupo = variante + idioma (R1-B).
create function public.trade_candidates(p_inventory_id uuid, p_strategy text)
returns table (
  physical_card_id uuid,
  card_variant_id  uuid,
  language_id      uuid,
  condition_code   text,
  group_copies     integer,
  group_preserved  integer
)
language sql
stable
set search_path = ''
as $fn$
  with f as (
    select c.physical_card_id, c.card_variant_id, c.language_id, c.condition_code, c.condition_order, c.created_at,
           c.state, c.in_collection, c.in_binder,
           (c.state is null and not c.in_collection and not c.in_binder) as is_free
      from public.trade_copy_flags(p_inventory_id) c
  ), g as (
    select f.*,
           count(*) over w as n_copies,
           count(*) filter (where f.in_collection or f.in_binder or f.state = 'NOT_NEGOTIABLE') over w as n_preserved,
           row_number() over (partition by f.card_variant_id, f.language_id, f.is_free
                              order by f.condition_order, f.created_at, f.physical_card_id) as free_rank
      from f
    window w as (partition by f.card_variant_id, f.language_id)
  )
  select g.physical_card_id, g.card_variant_id, g.language_id, g.condition_code,
         g.n_copies::integer, g.n_preserved::integer
    from g
   where g.is_free
     and (p_strategy = 'ALL_FREE'
          or (p_strategy = 'KEEP_ONE' and (g.n_preserved > 0 or g.free_rank > 1)))
$fn$;

-- ---------------------------------------------------------------- funções do titular

create function public.set_my_trade_classification(p_physical_card_ids uuid[], p_action text)
returns table (
  requested_count       integer,
  changed_count         integer,
  unchanged_count       integer,
  ineligible_count      integer,
  ineligible_protected  integer,
  ineligible_collection integer,
  ineligible_binder     integer
)
language plpgsql
security definer
volatile
set search_path = ''
set lock_timeout = '5s'
as $fn$
#variable_conflict use_column
declare
  v_uid        uuid := auth.uid();
  v_inv        uuid;
  v_ids        uuid[];
  v_locked     integer;
  v_changed    integer := 0;
  v_unchanged  integer := 0;
  v_ineligible integer := 0;
  v_in_prot    integer := 0;
  v_in_coll    integer := 0;
  v_in_bind    integer := 0;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_action is null or p_action not in ('MAKE_AVAILABLE', 'WITHDRAW', 'PROTECT', 'UNPROTECT') then
    raise exception 'INVALID_ACTION' using errcode = '22023';
  end if;
  if p_physical_card_ids is null or cardinality(p_physical_card_ids) = 0
     or array_ndims(p_physical_card_ids) <> 1 or array_position(p_physical_card_ids, null) is not null then
    raise exception 'INVALID_BATCH' using errcode = '22023';
  end if;
  if cardinality(p_physical_card_ids) > 500 then
    raise exception 'BATCH_TOO_LARGE' using errcode = '22023';
  end if;
  if p_action = 'MAKE_AVAILABLE' then
    perform public.platform_require_adult(v_uid);
  end if;

  select array_agg(distinct x) into v_ids from unnest(p_physical_card_ids) as x;
  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;
  if v_inv is null then
    raise exception 'PHYSICAL_CARD_NOT_FOUND' using errcode = '22023';
  end if;

  -- Trava primeiro (ordem de id, como 5364) e conta só o conjunto travado: todos do titular ou nenhum.
  select count(*) into v_locked
    from (select 1 from public.physical_card pc
           where pc.id = any (v_ids) and pc.inventory_id = v_inv
           order by pc.id
             for update) as locked;
  if v_locked <> cardinality(v_ids) then
    raise exception 'PHYSICAL_CARD_NOT_FOUND' using errcode = '22023';
  end if;

  if p_action = 'MAKE_AVAILABLE' then
    -- P1/P5: protegido, em coleção ou em fichário → inelegível (nunca remove a proteção). Classificação de cada
    -- exemplar, gravação e contagem num ÚNICO comando, a partir da mesma leitura (q): o que é contado como
    -- inelegível é exatamente o que não foi gravado, e os gravados vêm do RETURNING (nada presumido). Um motivo
    -- por exemplar, nesta precedência: protegido > coleção > fichário; já disponível = inalterado.
    with q as (
      select x.id,
             exists (select 1 from public.trade_availability t where t.physical_card_id = x.id and t.state = 'NOT_NEGOTIABLE') as prot,
             exists (select 1 from public.collection_allocation a where a.physical_card_id = x.id) as coll,
             exists (select 1 from public.collection_layout_slot_assignment s where s.physical_card_id = x.id) as bind,
             exists (select 1 from public.trade_availability t where t.physical_card_id = x.id and t.state = 'AVAILABLE') as avail
        from unnest(v_ids) as x(id)
    ), ins as (
      insert into public.trade_availability (physical_card_id, inventory_id, state)
      select q.id, v_inv, 'AVAILABLE'
        from q
       where not q.prot and not q.coll and not q.bind and not q.avail
      returning physical_card_id
    ), clr as (
      delete from public.trade_availability_revocation r where r.physical_card_id in (select ins.physical_card_id from ins)
    )
    select (select count(*) from ins)::integer,
           (count(*) filter (where q.avail and not q.prot and not q.coll and not q.bind))::integer,
           (count(*) filter (where q.prot))::integer,
           (count(*) filter (where not q.prot and q.coll))::integer,
           (count(*) filter (where not q.prot and not q.coll and q.bind))::integer
      into v_changed, v_unchanged, v_in_prot, v_in_coll, v_in_bind
      from q;
  elsif p_action = 'WITHDRAW' then
    delete from public.trade_availability t
     where t.physical_card_id = any (v_ids) and t.inventory_id = v_inv and t.state = 'AVAILABLE';
    get diagnostics v_changed = row_count;
    v_unchanged := cardinality(v_ids) - v_changed;
  elsif p_action = 'PROTECT' then
    with up as (
      insert into public.trade_availability as t (physical_card_id, inventory_id, state)
      select x.id, v_inv, 'NOT_NEGOTIABLE' from unnest(v_ids) as x(id)
      on conflict (physical_card_id) do update
         set state = 'NOT_NEGOTIABLE', classified_at = now()
       where t.state = 'AVAILABLE'
      returning t.physical_card_id
    ), clr as (
      delete from public.trade_availability_revocation r where r.physical_card_id in (select up.physical_card_id from up)
    )
    select count(*) into v_changed from up;
    v_unchanged := cardinality(v_ids) - v_changed;
  else -- UNPROTECT
    delete from public.trade_availability t
     where t.physical_card_id = any (v_ids) and t.inventory_id = v_inv and t.state = 'NOT_NEGOTIABLE';
    get diagnostics v_changed = row_count;
    v_unchanged := cardinality(v_ids) - v_changed;
  end if;

  -- Invariante do resultado: nada negativo e pedidos = alterados + inalterados + inelegíveis. Se não fechar, a
  -- chamada inteira é desfeita (nenhum resultado incoerente é devolvido, nenhuma gravação parcial fica).
  v_ineligible := v_in_prot + v_in_coll + v_in_bind;
  if v_changed < 0 or v_unchanged < 0 or v_ineligible < 0
     or v_changed + v_unchanged + v_ineligible <> cardinality(v_ids) then
    raise exception 'TRADE_COUNT_MISMATCH' using errcode = '55000';
  end if;

  return query select cardinality(v_ids), v_changed, v_unchanged, v_ineligible, v_in_prot, v_in_coll, v_in_bind;
end
$fn$;

create function public.get_my_trade_overview()
returns jsonb
language plpgsql
security definer
stable
set search_path = ''
as $fn$
declare
  v_uid   uuid := auth.uid();
  v_inv   uuid;
  v_adult boolean;
  v_c     record;
  v_keep  integer;
  v_rev   integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  select public.platform_age_band(public.platform_age_years(p.birth_year, p.birth_month, current_date)) = 'ADULT'
    into v_adult
    from public.user_age_profile p where p.user_id = v_uid;
  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;

  select count(*)::integer                                                                       as copies,
         count(*) filter (where f.state = 'AVAILABLE')::integer                                  as available,
         count(*) filter (where f.state = 'NOT_NEGOTIABLE')::integer                             as not_negotiable,
         count(*) filter (where f.state is null and not f.in_collection and not f.in_binder)::integer as free,
         count(*) filter (where f.state is null and (f.in_collection or f.in_binder))::integer   as organized
    into v_c
    from public.trade_copy_flags(v_inv) f;
  select count(*)::integer into v_keep from public.trade_candidates(v_inv, 'KEEP_ONE');
  select count(*)::integer into v_rev from public.trade_availability_revocation r where r.inventory_id = v_inv;

  return jsonb_build_object(
    'can_offer',      coalesce(v_adult, false),
    'copies',         v_c.copies,
    'available',      v_c.available,
    'not_negotiable', v_c.not_negotiable,
    'free',           v_c.free,
    'organized',      v_c.organized,
    'candidates',     jsonb_build_object('KEEP_ONE', v_keep, 'ALL_FREE', v_c.free),
    'revocations',    v_rev,
    'discovery_open', coalesce(public.network_discovery_open(), false)
  );
end
$fn$;

create function public.get_my_trade_candidates(p_strategy text, p_after uuid default null, p_limit integer default 500)
returns table (
  physical_card_id uuid,
  card_variant_id  uuid,
  language_id      uuid,
  condition_code   text,
  group_copies     integer,
  group_preserved  integer
)
language plpgsql
security definer
stable
set search_path = ''
as $fn$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_inv uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_strategy is null or p_strategy not in ('KEEP_ONE', 'ALL_FREE') then
    raise exception 'INVALID_STRATEGY' using errcode = '22023';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 500 then
    raise exception 'INVALID_LIMIT' using errcode = '22023';
  end if;
  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;
  return query
    select c.physical_card_id, c.card_variant_id, c.language_id, c.condition_code, c.group_copies, c.group_preserved
      from public.trade_candidates(v_inv, p_strategy) c
     where p_after is null or c.physical_card_id > p_after
     order by c.physical_card_id
     limit p_limit;
end
$fn$;

create function public.get_my_trade_classified(p_state text, p_after uuid default null, p_limit integer default 500)
returns table (
  physical_card_id uuid,
  card_variant_id  uuid,
  language_id      uuid,
  condition_code   text,
  state            text,
  classified_at    timestamptz
)
language plpgsql
security definer
stable
set search_path = ''
as $fn$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_inv uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_state is null or p_state not in ('AVAILABLE', 'NOT_NEGOTIABLE') then
    raise exception 'INVALID_STATE' using errcode = '22023';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 500 then
    raise exception 'INVALID_LIMIT' using errcode = '22023';
  end if;
  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;
  return query
    select t.physical_card_id, pc.card_variant_id, pc.language_id, pc.condition_code, t.state, t.classified_at
      from public.trade_availability t
      join public.physical_card pc on pc.id = t.physical_card_id
     where t.inventory_id = v_inv and t.state = p_state
       and (p_after is null or t.physical_card_id > p_after)
     order by t.physical_card_id
     limit p_limit;
end
$fn$;

create function public.get_my_trade_states(p_physical_card_ids uuid[])
returns table (
  physical_card_id uuid,
  state            text,
  blocked_by       text
)
language plpgsql
security definer
stable
set search_path = ''
as $fn$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_inv uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_physical_card_ids is null or cardinality(p_physical_card_ids) = 0
     or array_ndims(p_physical_card_ids) <> 1 or array_position(p_physical_card_ids, null) is not null then
    raise exception 'INVALID_BATCH' using errcode = '22023';
  end if;
  if cardinality(p_physical_card_ids) > 500 then
    raise exception 'BATCH_TOO_LARGE' using errcode = '22023';
  end if;
  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;
  -- Exemplar alheio ou inexistente simplesmente não aparece (nenhuma informação de terceiros).
  return query
    select pc.id,
           coalesce(t.state, 'NONE'),
           case
             when t.state = 'AVAILABLE' then null
             when t.state = 'NOT_NEGOTIABLE' then 'NOT_NEGOTIABLE'
             when exists (select 1 from public.collection_allocation a where a.physical_card_id = pc.id) then 'COLLECTION'
             when exists (select 1 from public.collection_layout_slot_assignment s where s.physical_card_id = pc.id) then 'BINDER'
             else null
           end
      from public.physical_card pc
      left join public.trade_availability t on t.physical_card_id = pc.id
     where pc.id = any (p_physical_card_ids) and pc.inventory_id = v_inv
     order by pc.id;
end
$fn$;

create function public.get_my_trade_revocations(p_limit integer default 100)
returns table (
  physical_card_id uuid,
  card_variant_id  uuid,
  language_id      uuid,
  reason           text,
  revoked_at       timestamptz
)
language plpgsql
security definer
stable
set search_path = ''
as $fn$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_inv uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 500 then
    raise exception 'INVALID_LIMIT' using errcode = '22023';
  end if;
  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;
  return query
    select r.physical_card_id, pc.card_variant_id, pc.language_id, r.reason, r.revoked_at
      from public.trade_availability_revocation r
      join public.physical_card pc on pc.id = r.physical_card_id
     where r.inventory_id = v_inv
     order by r.revoked_at desc, r.physical_card_id
     limit p_limit;
end
$fn$;

create function public.dismiss_my_trade_revocations(p_physical_card_ids uuid[] default null)
returns integer
language plpgsql
security definer
volatile
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_inv uuid;
  v_n   integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_physical_card_ids is not null then
    if cardinality(p_physical_card_ids) = 0 or array_ndims(p_physical_card_ids) <> 1
       or array_position(p_physical_card_ids, null) is not null then
      raise exception 'INVALID_BATCH' using errcode = '22023';
    end if;
    if cardinality(p_physical_card_ids) > 500 then
      raise exception 'BATCH_TOO_LARGE' using errcode = '22023';
    end if;
  end if;
  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;
  delete from public.trade_availability_revocation r
   where r.inventory_id = v_inv
     and (p_physical_card_ids is null or r.physical_card_id = any (p_physical_card_ids));
  get diagnostics v_n = row_count;
  return v_n;
end
$fn$;

-- ---------------------------------------------------------------- privilégios

revoke all on function public.trade_availability_guard() from public, anon, authenticated;
revoke all on function public.trade_availability_revoke_on_organize() from public, anon, authenticated;
revoke all on function public.trade_copy_flags(uuid) from public, anon, authenticated;
revoke all on function public.trade_candidates(uuid, text) from public, anon, authenticated;

revoke all on function public.set_my_trade_classification(uuid[], text) from public, anon;
revoke all on function public.get_my_trade_overview() from public, anon;
revoke all on function public.get_my_trade_candidates(text, uuid, integer) from public, anon;
revoke all on function public.get_my_trade_classified(text, uuid, integer) from public, anon;
revoke all on function public.get_my_trade_states(uuid[]) from public, anon;
revoke all on function public.get_my_trade_revocations(integer) from public, anon;
revoke all on function public.dismiss_my_trade_revocations(uuid[]) from public, anon;

grant execute on function public.set_my_trade_classification(uuid[], text) to authenticated;
grant execute on function public.get_my_trade_overview() to authenticated;
grant execute on function public.get_my_trade_candidates(text, uuid, integer) to authenticated;
grant execute on function public.get_my_trade_classified(text, uuid, integer) to authenticated;
grant execute on function public.get_my_trade_states(uuid[]) to authenticated;
grant execute on function public.get_my_trade_revocations(integer) to authenticated;
grant execute on function public.dismiss_my_trade_revocations(uuid[]) to authenticated;

-- ---------------------------------------------------------------- postcheck

do $chk$
begin
  if not (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.trade_availability'::regclass)
     or not (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.trade_availability_revocation'::regclass)
     or exists (select 1 from pg_catalog.pg_policy p
                 where p.polrelid in ('public.trade_availability'::regclass, 'public.trade_availability_revocation'::regclass)) then
    raise exception 'POSTCHECK 5419: RLS ausente ou política inesperada';
  end if;
  if has_table_privilege('anon', 'public.trade_availability', 'SELECT, INSERT, UPDATE, DELETE')
     or has_table_privilege('authenticated', 'public.trade_availability', 'SELECT, INSERT, UPDATE, DELETE')
     or has_table_privilege('anon', 'public.trade_availability_revocation', 'SELECT, INSERT, UPDATE, DELETE')
     or has_table_privilege('authenticated', 'public.trade_availability_revocation', 'SELECT, INSERT, UPDATE, DELETE') then
    raise exception 'POSTCHECK 5419: privilégio de tabela para cliente';
  end if;
  if (select count(*) from pg_catalog.pg_trigger t
       where t.tgname in ('trg_trade_availability_guard', 'trg_trade_revoke_on_allocation_insert',
                          'trg_trade_revoke_on_allocation_update', 'trg_trade_revoke_on_slot_insert',
                          'trg_trade_revoke_on_slot_update')
         and t.tgenabled = 'O') <> 5 then
    raise exception 'POSTCHECK 5419: gatilhos ausentes ou desligados';
  end if;
  if exists (select 1 from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass
              and not t.tgisinternal and t.tgname like 'trg\_trade\_%') then
    raise exception 'POSTCHECK 5419: gatilho novo em physical_card';
  end if;
  if exists (select 1 from public.trade_availability) or exists (select 1 from public.trade_availability_revocation) then
    raise exception 'POSTCHECK 5419: dado inesperado';
  end if;
  if coalesce(public.network_discovery_open(), true) then
    raise exception 'POSTCHECK 5419: descoberta da Rede aberta';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
