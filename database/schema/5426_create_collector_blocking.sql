/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5426_create_collector_blocking.sql — CI-03c-1: bloqueio entre colecionadores (Rede)
Versão......: 1.0 (2026-12-12, CI-03c-1-IMPLEMENTATION-01; PROPOSTA, NÃO EXECUTADA)
Depende de..: 5409, 5422 v1.1, 5423 v1.1, 5424 v1.1 e 5425 v1.1 (homologadas no LIVE). Os arquivos dessas migrations
              não mudam; três FUNÇÕES delas são substituídas aqui, por create or replace controlado (corpo homologado
              conferido antes; mesma assinatura, mesmo retorno, mesma ACL):
                network_opportunity_blocked (5422)  gancho C3 — passa a ler network_block: bloqueio VIGENTE em
                                                    qualquer sentido (impedimento bilateral de interação, D1)
                network_request_status (5424)       + solicitações anteriores a um bloqueio do par ficam neutras para
                                                    sempre (D3: nada volta com o desbloqueio)
                network_conversation_view (5425)    leitura DIRECIONAL pelas marcas de bloqueio da conversa (D2, D3,
                                                    D6), em vez do gancho em duas direções
Decisões....: CI-03c-1 D1–D7 e R1–R4 (proprietário, 2026-12-12). network_connection_suspended continua sendo só a
              suspensão administrativa global; não representa bloqueio entre pessoas.
Objetos.....:
  tabelas privadas (RLS ligada, nenhuma política, nenhum privilégio):
    network_block                 um registro por bloqueio (autor → destinatário); mútuos são registros independentes
    network_conversation_block    marca por conversa e LADO de quem bloqueou (sem identidade)
  internas (sem EXECUTE para anon/authenticated):
    network_block_core(uuid, uuid, uuid) · network_unblock_core(uuid, uuid) · network_block_purge()
  públicas (SECURITY DEFINER, search_path vazio, só authenticated; nenhum id de usuário entra nem sai):
    block_my_collector(text, uuid, uuid) · unblock_my_collector(uuid) · list_my_blocked_collectors(integer, integer)
Efeitos.....: bloquear = (1) registro; (2) solicitações PENDENTES do par, nos dois sentidos → UNAVAILABLE;
              (3) conexão ativa → ended_at, end_reason 'BLOCKED' (definitivo); (4) conversas do par → encerradas,
              marcadas pelo lado de quem bloqueou; N3 de quem bloqueou dada como lida. Nada é apagado (D7).
              Desbloquear = só ended_at no registro (D3). Reconexão exige nova solicitação e novo aceite; a conversa
              nova tem ciclo de vida próprio (5425: uma por conexão).
Leitura.....: quem bloqueou lê as conversas do par por 30 dias (só leitura, D2); quem foi bloqueado não lê — nem
              depois do desbloqueio, nem se o autor excluir a conta (D3); bloqueio mútuo: ninguém lê (D6).
Retenção....: bloqueio ativo enquanto as duas contas existirem; desfeito: 90 dias, depois purga diária
              ('network-blocks-daily-purge', 04h05 UTC) (D4). Marcas: com a conversa (purga da 5425).
Exclusão....: FKs para auth.users em cascata (o registro do bloqueio sai com qualquer das contas); as marcas não têm
              identidade (só o lado) e continuam negando a leitura a quem foi bloqueado.
Concorrência: trava do autor ('ci03c-block:'), do par ('ci03a-pair:', a mesma do envio e do aceite da 5424) e de envio
              dos dois ('ci03b-send:', a mesma do envio da 5425), sempre nessa ordem.
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if to_regclass('public.network_connection') is null or to_regclass('public.network_message') is null
     or to_regclass('public.network_opportunity_reveal') is null
     or to_regprocedure('public.network_opportunity_blocked(uuid, uuid)') is null
     or to_regprocedure('public.network_request_status(public.network_connection_request, uuid)') is null
     or to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)') is null then
    raise exception 'PRECHECK 5426: fundação 5422/5424/5425 ausente';
  end if;
  if to_regclass('public.network_block') is not null or to_regclass('public.network_conversation_block') is not null
     or exists (select 1 from cron.job j where j.jobname = 'network-blocks-daily-purge') then
    raise exception 'PRECHECK 5426: já aplicada';
  end if;
  -- Só substitui os corpos HOMOLOGADOS (5422 v1.1, 5424 v1.1, 5425 v1.1).
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.network_opportunity_blocked(uuid, uuid)'::regprocedure)
       <> '1c0b95fc17b9b3f6469e454482cb4a49'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p
          where p.oid = 'public.network_request_status(public.network_connection_request, uuid)'::regprocedure)
       <> 'ab7ad82ac050ed4c64a4204280523133'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.network_conversation_view(uuid, uuid, uuid)'::regprocedure)
       <> '777caf8ba24b05e4e1e51097df06b32a' then
    raise exception 'PRECHECK 5426: corpo homologado divergente — RECUSAR';
  end if;
  if public.network_discovery_open() or public.network_conversations_open() then
    raise exception 'PRECHECK 5426: descoberta ou conversas abertas — RECUSAR';
  end if;
end
$pre$;

-- ---------------------------------------------------------------- tabelas privadas
create table public.network_block (
  id          uuid        not null default gen_random_uuid(),
  blocker_id  uuid        not null,
  blocked_id  uuid        not null,
  pair_low    uuid        generated always as (least(blocker_id, blocked_id)) stored,
  pair_high   uuid        generated always as (greatest(blocker_id, blocked_id)) stored,
  block_key   uuid        not null,
  created_at  timestamptz not null default clock_timestamp(),
  ended_at    timestamptz null,
  constraint pk_network_block primary key (id),
  constraint fk_network_block_blocker foreign key (blocker_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_network_block_blocked foreign key (blocked_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint uq_network_block_key unique (blocker_id, block_key),
  constraint chk_network_block_self check (blocker_id <> blocked_id),
  constraint chk_network_block_end check (ended_at is null or ended_at >= created_at)
);
-- Um bloqueio ATIVO por sentido; o mútuo são dois registros independentes (D6).
create unique index uq_network_block_active on public.network_block (blocker_id, blocked_id) where ended_at is null;
create index ix_network_block_pair_active on public.network_block (pair_low, pair_high) where ended_at is null;
create index ix_network_block_pair on public.network_block (pair_low, pair_high, created_at);
create index ix_network_block_blocked on public.network_block (blocked_id);
create index ix_network_block_ended on public.network_block (ended_at) where ended_at is not null;

create table public.network_conversation_block (
  conversation_id uuid        not null,
  blocker_side    text        not null,
  marked_at       timestamptz not null default clock_timestamp(),
  constraint pk_network_conversation_block primary key (conversation_id, blocker_side),
  constraint fk_network_conversation_block_conversation foreign key (conversation_id)
    references public.network_conversation (id) on update restrict on delete cascade,
  constraint chk_network_conversation_block_side check (blocker_side in ('LOW', 'HIGH'))
);

comment on table public.network_block is
  'CI-03c-1 (5426): bloqueio entre colecionadores na Rede (autor → destinatário). Privada; só funções. Desfeito: 90 dias.';
comment on table public.network_conversation_block is
  'CI-03c-1 (5426): marca permanente de bloqueio por conversa e lado (sem identidade); decide a leitura direcional.';

alter table public.network_block enable row level security;
alter table public.network_conversation_block enable row level security;
revoke all on table public.network_block from public;
revoke all on table public.network_block from anon;
revoke all on table public.network_block from authenticated;
revoke all on table public.network_conversation_block from public;
revoke all on table public.network_conversation_block from anon;
revoke all on table public.network_conversation_block from authenticated;

-- ---------------------------------------------------------------- substituições controladas
-- (a) 5422 — gancho C3: impedimento de interação, simétrico, só bloqueio VIGENTE.
create or replace function public.network_opportunity_blocked(p_a uuid, p_b uuid)
returns boolean
language sql
stable
set search_path = ''
as $fn$
  select p_a is not null and p_b is not null and p_a <> p_b
     and exists (select 1 from public.network_block b
                  where b.pair_low = least(p_a, p_b) and b.pair_high = greatest(p_a, p_b) and b.ended_at is null)
$fn$;

-- (b) 5424 — estado da solicitação: além do bloqueio vigente, qualquer bloqueio do par criado depois da solicitação a
-- deixa neutra para sempre (solicitante: UNAVAILABLE; destinatário: invisível). Desbloquear não devolve solicitações,
-- aceites nem notificações N1/N2 antigas (D3).
create or replace function public.network_request_status(r public.network_connection_request, p_viewer uuid)
returns text
language sql
stable
set search_path = ''
as $fn$
  select case
    when p_viewer = r.requester_id then
      case
        when public.network_opportunity_blocked(r.requester_id, r.recipient_id)
             or public.network_opportunity_blocked(r.recipient_id, r.requester_id)
             or exists (select 1 from public.network_block b
                         where b.pair_low = least(r.requester_id, r.recipient_id)
                           and b.pair_high = greatest(r.requester_id, r.recipient_id)
                           and b.created_at >= r.created_at) then 'UNAVAILABLE'
        when r.status = 'ACCEPTED' then 'ACCEPTED'
        when r.status = 'CANCELLED' or r.entry_id is null then 'CANCELLED'
        when r.status = 'UNAVAILABLE' or public.network_request_left(r.recipient_id, r.created_at) then 'UNAVAILABLE'
        when pg_catalog.clock_timestamp() < r.expires_at then 'AWAITING'
        else 'NO_RESPONSE'
      end
    when p_viewer = r.recipient_id then
      case
        when public.network_opportunity_blocked(r.requester_id, r.recipient_id)
             or public.network_opportunity_blocked(r.recipient_id, r.requester_id)
             or exists (select 1 from public.network_block b
                         where b.pair_low = least(r.requester_id, r.recipient_id)
                           and b.pair_high = greatest(r.requester_id, r.recipient_id)
                           and b.created_at >= r.created_at) then null
        when public.network_request_left(r.requester_id, r.created_at) then null
        when r.status = 'ACCEPTED' then 'ACCEPTED'
        when r.status in ('CANCELLED', 'UNAVAILABLE') or r.entry_id is null then null
        when r.status = 'REFUSED' then 'REFUSED'
        when pg_catalog.clock_timestamp() >= r.expires_at then 'EXPIRED'
        when exists (select 1 from public.network_participation p
                      where p.user_id = r.requester_id and p.status = 'PAUSED') then null
        else 'PENDING'
      end
  end
$fn$;

-- (c) 5425 — estado da conversa para quem lê: leitura direcional pelas marcas (D2, D3, D6).
create or replace function public.network_conversation_view(p_connection_id uuid, p_conversation_id uuid, p_viewer uuid)
returns table (conv_state text, readable boolean, sendable boolean, other_id uuid, conversation_id uuid,
               connection_id uuid, o_ended_at timestamptz, viewer_side text)
language plpgsql
stable
set search_path = ''
as $fn$
#variable_conflict error
declare
  c        public.network_connection%rowtype;
  v        public.network_conversation%rowtype;
  v_low    uuid;
  v_high   uuid;
  v_other  uuid;
  v_side   text;
  v_since  timestamptz;
  v_end    timestamptz;
  v_blocked boolean;
  v_mark_me  boolean;
  v_mark_oth boolean;
  v_left_o boolean;
  v_left_m boolean;
begin
  if p_viewer is null or (p_connection_id is null and p_conversation_id is null) then
    return;
  end if;
  if p_conversation_id is not null then
    select * into v from public.network_conversation x where x.id = p_conversation_id;
    if v.connection_id is not null then
      select * into c from public.network_connection n where n.id = v.connection_id;
    end if;
  else
    select * into c from public.network_connection n where n.id = p_connection_id;
    -- A chave pública é o id da conexão (5424); continua válida depois que a conexão é apagada.
    select * into v from public.network_conversation x where x.connection_key = p_connection_id;
  end if;
  if c.id is null and v.id is null then
    return;
  end if;
  -- Lados da conversa. Conta excluída: o lado do titular é null (anonimizado) — o outro continua participante.
  v_low := coalesce(c.user_low, v.user_low);
  v_high := coalesce(c.user_high, v.user_high);
  if p_viewer is distinct from v_low and p_viewer is distinct from v_high then
    return;
  end if;
  v_side := case when p_viewer = v_low then 'LOW' else 'HIGH' end;
  v_other := case when v_side = 'LOW' then v_high else v_low end;
  conversation_id := v.id;
  connection_id := coalesce(c.id, v.connection_key);
  other_id := v_other;
  viewer_side := v_side;
  -- CI-03c-1 (5426): marcas de bloqueio DESTA conversa, por lado — permanentes até a purga da conversa (D2, D3, D6).
  -- Lado de quem lê marcado = quem lê bloqueou; lado do outro marcado = quem lê foi bloqueado (nunca mais lê esta).
  v_mark_me := v.id is not null
               and exists (select 1 from public.network_conversation_block k
                            where k.conversation_id = v.id and k.blocker_side = v_side);
  v_mark_oth := v.id is not null
                and exists (select 1 from public.network_conversation_block k
                             where k.conversation_id = v.id and k.blocker_side <> v_side);
  if v_other is null then
    -- Conta do outro participante excluída: encerrada, sem envio; leitura por 30 dias para quem fica — salvo se quem
    -- fica foi bloqueado nesta conversa (a exclusão do autor do bloqueio não devolve o histórico).
    v_end := coalesce(v.closed_at, c.ended_at, pg_catalog.clock_timestamp());
    conv_state := 'CLOSED'; readable := not v_mark_oth and v_end > pg_catalog.clock_timestamp() - interval '30 days'; sendable := false;
    o_ended_at := v_end;
    return next;
    return;
  end if;
  v_since := coalesce(c.created_at, v.created_at);
  -- Impedimento de interação: simétrico (qualquer bloqueio vigente no par). Não decide leitura sozinho.
  v_blocked := public.network_opportunity_blocked(p_viewer, v_other);
  v_left_o := public.network_request_left(v_other, v_since);
  v_left_m := public.network_request_left(p_viewer, v_since);
  v_end := coalesce(v.closed_at, c.ended_at,
                    (select p.left_at from public.network_participation p
                      where p.user_id = v_other and p.left_at is not null and p.left_at >= v_since),
                    pg_catalog.clock_timestamp());

  -- Sem leitura: quem lê foi bloqueado nesta conversa (inclusive bloqueio mútuo, D6); quem lê saiu; ou há bloqueio
  -- vigente sem marca de quem lê (conversa sem histórico autorizado).
  if v_mark_oth or v_left_m or (v_blocked and not v_mark_me) then
    conv_state := 'CLOSED'; readable := false; sendable := false; o_ended_at := v_end;
  -- Só leitura por 30 dias: encerrada por qualquer motivo; inclui quem bloqueou (D2), sem envio.
  elsif c.id is null or c.ended_at is not null or v.closed_at is not null or v_left_o or v_blocked or v_mark_me then
    conv_state := 'CLOSED'; readable := v_end > pg_catalog.clock_timestamp() - interval '30 days'; sendable := false;
    o_ended_at := v_end;
  elsif exists (select 1 from public.network_participation p where p.user_id in (v_low, v_high) and p.status = 'PAUSED') then
    conv_state := 'PAUSED'; readable := true; sendable := false; o_ended_at := null;
  elsif public.network_status_for(p_viewer) ->> 'status' is distinct from 'ACTIVE'
        or public.network_status_for(v_other) ->> 'status' is distinct from 'ACTIVE' then
    conv_state := 'UNAVAILABLE'; readable := true; sendable := false; o_ended_at := null;
  else
    conv_state := 'ACTIVE'; readable := true; sendable := true; o_ended_at := null;
  end if;
  return next;
end
$fn$;

-- ---------------------------------------------------------------- internas
-- Bloquear (autor p_viewer → p_other). Idempotente pela chave do autor e pelo sentido. Antiabuso proporcional (não
-- impede a autoproteção): até 200 bloqueios novos por 24 h e 5.000 ativos por conta.
create function public.network_block_core(p_viewer uuid, p_other uuid, p_key uuid)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  c_day    constant integer := 200;
  c_active constant integer := 5000;
  v_now    timestamptz;
  v_low    uuid;
  v_high   uuid;
  v_side   text;
  v_id     uuid;
  v_at     timestamptz;
  v_end    timestamptz;
begin
  if p_viewer is null or p_other is null or p_key is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  if p_viewer = p_other then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c-block:' || p_viewer::text, 0));

  -- Idempotência pela chave: o mesmo pedido devolve o mesmo bloqueio.
  select b.id, b.created_at, b.ended_at into v_id, v_at, v_end
    from public.network_block b where b.blocker_id = p_viewer and b.block_key = p_key;
  if found then
    if v_end is null then
      return jsonb_build_object('status', 'BLOCKED', 'block_id', v_id, 'blocked_at', v_at);
    end if;
    return jsonb_build_object('status', 'STALE_KEY');
  end if;

  v_low := least(p_viewer, p_other);
  v_high := greatest(p_viewer, p_other);
  -- Mesmas travas do envio/aceite (5424) e do envio de mensagens (5425), nesta ordem.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03a-pair:' || v_low::text || ':' || v_high::text, 0));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03b-send:' || v_low::text, 0));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03b-send:' || v_high::text, 0));
  v_now := pg_catalog.clock_timestamp();

  -- Já bloqueado neste sentido: o mesmo bloqueio (idempotente pelo sentido).
  select b.id, b.created_at into v_id, v_at
    from public.network_block b where b.blocker_id = p_viewer and b.blocked_id = p_other and b.ended_at is null;
  if found then
    return jsonb_build_object('status', 'BLOCKED', 'block_id', v_id, 'blocked_at', v_at);
  end if;
  if (select count(*) from public.network_block b where b.blocker_id = p_viewer and b.created_at > v_now - interval '24 hours') >= c_day
     or (select count(*) from public.network_block b where b.blocker_id = p_viewer and b.ended_at is null) >= c_active then
    return jsonb_build_object('status', 'LIMIT');
  end if;

  insert into public.network_block (blocker_id, blocked_id, block_key, created_at)
  values (p_viewer, p_other, p_key, v_now)
  returning id into v_id;

  -- Solicitações pendentes do par, nos dois sentidos: encerradas (não voltam com o desbloqueio).
  update public.network_connection_request q
     set status = 'UNAVAILABLE', closed_at = v_now
   where q.status = 'PENDING'
     and ((q.requester_id = p_viewer and q.recipient_id = p_other) or (q.requester_id = p_other and q.recipient_id = p_viewer));
  -- Conexão ativa: encerrada em definitivo.
  update public.network_connection n
     set ended_at = v_now, end_reason = 'BLOCKED'
   where n.user_low = v_low and n.user_high = v_high and n.ended_at is null;
  -- Conversas do par: encerradas e marcadas pelo lado de quem bloqueou; a N3 de quem bloqueou é dada como lida.
  v_side := case when p_viewer = v_low then 'LOW' else 'HIGH' end;
  update public.network_conversation x
     set closed_at = v_now
   where x.user_low = v_low and x.user_high = v_high and x.closed_at is null;
  insert into public.network_conversation_block (conversation_id, blocker_side, marked_at)
  select x.id, v_side, v_now from public.network_conversation x where x.user_low = v_low and x.user_high = v_high
  on conflict on constraint pk_network_conversation_block do nothing;
  update public.network_conversation_member mm
     set note_read_at = v_now
   where mm.user_id = p_viewer
     and mm.conversation_id in (select x.id from public.network_conversation x where x.user_low = v_low and x.user_high = v_high);

  return jsonb_build_object('status', 'BLOCKED', 'block_id', v_id, 'blocked_at', v_now);
end
$fn$;

-- Desbloquear: só o autor, só o próprio registro. Nada é restaurado (D3). Idempotente.
create function public.network_unblock_core(p_viewer uuid, p_block_id uuid)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  b public.network_block%rowtype;
begin
  if p_viewer is null or p_block_id is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  select * into b from public.network_block x where x.id = p_block_id and x.blocker_id = p_viewer;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c-block:' || p_viewer::text, 0));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03a-pair:' || b.pair_low::text || ':' || b.pair_high::text, 0));
  update public.network_block x set ended_at = pg_catalog.clock_timestamp()
   where x.id = p_block_id and x.blocker_id = p_viewer and x.ended_at is null;
  return jsonb_build_object('status', 'UNBLOCKED');
end
$fn$;

-- Retenção (D4): bloqueios desfeitos há mais de 90 dias saem. Ativos ficam (e saem com qualquer das contas).
create function public.network_block_purge()
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_n integer;
begin
  delete from public.network_block b
   where b.ended_at is not null and b.ended_at < pg_catalog.clock_timestamp() - interval '90 days';
  get diagnostics v_n = row_count;
  return jsonb_build_object('blocks_deleted', v_n);
end
$fn$;

-- ---------------------------------------------------------------- públicas
-- Bloquear a partir do que a tela já tem: conexão/conversa (chave da conexão), solicitação ou referência opaca de
-- oportunidade. O outro colecionador é resolvido aqui; a resposta não depende de quem o outro bloqueou.
create function public.block_my_collector(p_context text, p_ref uuid, p_block_key uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid   uuid := auth.uid();
  v_other uuid;
  v_found boolean := false;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_context is null or p_context not in ('CONNECTION', 'REQUEST', 'OPPORTUNITY') or p_ref is null or p_block_key is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  -- Autoproteção: vale com a descoberta e as conversas fechadas e durante a suspensão global (só restringe).
  if not exists (select 1 from public.network_participation p where p.user_id = v_uid and p.status <> 'LEFT') then
    return jsonb_build_object('status', 'NOT_PARTICIPANT');
  end if;

  if p_context = 'CONNECTION' then
    select case when n.user_low = v_uid then n.user_high else n.user_low end, true into v_other, v_found
      from public.network_connection n where n.id = p_ref and v_uid in (n.user_low, n.user_high);
    if not coalesce(v_found, false) then
      select case when x.user_low = v_uid then x.user_high else x.user_low end into v_other
        from public.network_conversation x where x.connection_key = p_ref and v_uid in (x.user_low, x.user_high);
    end if;
  elsif p_context = 'REQUEST' then
    select case when q.requester_id = v_uid then q.recipient_id else q.requester_id end into v_other
      from public.network_connection_request q where q.id = p_ref and v_uid in (q.requester_id, q.recipient_id);
  else
    select x.owner_id into v_other from public.network_opportunity_reveal x where x.viewer_id = v_uid and x.ref = p_ref;
  end if;

  if v_other is null or v_other = v_uid then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  return public.network_block_core(v_uid, v_other, p_block_key);
end
$fn$;

create function public.unblock_my_collector(p_block_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_block_id is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  return public.network_unblock_core(v_uid, p_block_id);
end
$fn$;

-- Bloqueios do próprio autor (nunca os recebidos). Apelido atual, ou null se o outro saiu da Rede.
create function public.list_my_blocked_collectors(p_limit integer default 50, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid  uuid := auth.uid();
  v_rows jsonb;
  v_n    integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_limit is null or p_offset is null or p_limit not between 1 and 100 or p_offset not between 0 and 10000 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  with page as (
    select b.id, b.blocked_id, b.created_at from public.network_block b
     where b.blocker_id = v_uid and b.ended_at is null
     order by b.created_at desc, b.id
     limit p_limit + 1 offset p_offset
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'block_id', pg.id,
           'nickname', (select p.nickname from public.network_participation p where p.user_id = pg.blocked_id and p.status <> 'LEFT'),
           'blocked_at', pg.created_at)
           order by pg.created_at desc, pg.id), '[]'::jsonb), count(*)
    into v_rows, v_n
    from page pg;
  if v_n > p_limit then
    v_rows := v_rows - p_limit;
  end if;
  return jsonb_build_object('status', 'OK', 'blocked', v_rows, 'has_more', v_n > p_limit);
end
$fn$;

comment on function public.block_my_collector(text, uuid, uuid) is
  'CI-03c-1 (5426): bloquear um colecionador da Rede a partir de conexão, solicitação ou oportunidade; idempotente.';
comment on function public.unblock_my_collector(uuid) is
  'CI-03c-1 (5426): desbloquear (só quem bloqueou); não restaura solicitações, conexão, conversa nem notificações.';
comment on function public.list_my_blocked_collectors(integer, integer) is
  'CI-03c-1 (5426): colecionadores bloqueados pelo próprio titular (apelido atual; null se saiu da Rede).';

-- ---------------------------------------------------------------- privilégios
revoke all on function public.network_block_core(uuid, uuid, uuid) from public;
revoke all on function public.network_block_core(uuid, uuid, uuid) from anon;
revoke all on function public.network_block_core(uuid, uuid, uuid) from authenticated;
revoke all on function public.network_unblock_core(uuid, uuid) from public;
revoke all on function public.network_unblock_core(uuid, uuid) from anon;
revoke all on function public.network_unblock_core(uuid, uuid) from authenticated;
revoke all on function public.network_block_purge() from public;
revoke all on function public.network_block_purge() from anon;
revoke all on function public.network_block_purge() from authenticated;
revoke all on function public.block_my_collector(text, uuid, uuid) from public;
revoke all on function public.block_my_collector(text, uuid, uuid) from anon;
revoke all on function public.unblock_my_collector(uuid) from public;
revoke all on function public.unblock_my_collector(uuid) from anon;
revoke all on function public.list_my_blocked_collectors(integer, integer) from public;
revoke all on function public.list_my_blocked_collectors(integer, integer) from anon;
grant execute on function public.block_my_collector(text, uuid, uuid) to authenticated;
grant execute on function public.unblock_my_collector(uuid) to authenticated;
grant execute on function public.list_my_blocked_collectors(integer, integer) to authenticated;

-- ---------------------------------------------------------------- retenção (pg_cron)
select cron.schedule(
  'network-blocks-daily-purge',
  '5 4 * * *',
  $cron$ set statement_timeout = '5min'; select public.network_block_purge(); $cron$
);

do $post$
begin
  if not exists (select 1 from cron.job j where j.jobname = 'network-blocks-daily-purge' and j.schedule = '5 4 * * *') then
    raise exception 'POSTCHECK 5426: agendamento ausente';
  end if;
  -- As substituídas mantêm a ACL homologada (fechadas para anon/authenticated).
  if has_function_privilege('authenticated', 'public.network_opportunity_blocked(uuid, uuid)', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.network_request_status(public.network_connection_request, uuid)', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.network_conversation_view(uuid, uuid, uuid)', 'EXECUTE') then
    raise exception 'POSTCHECK 5426: função substituída aberta';
  end if;
end
$post$;

commit;
