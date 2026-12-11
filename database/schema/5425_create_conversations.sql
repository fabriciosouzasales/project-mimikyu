/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5425_create_conversations.sql — CI-03b: conversas entre colecionadores e Central N3
Versão......: 1.1 (2026-12-11, CI-03b-AUDIT-FIX-01; PROPOSTA, NÃO EXECUTADA). v1.0: CI-03b-IMPLEMENTATION-01.
Depende de..: 5409 (participação), 5422 v1.1, 5423 v1.1 e 5424 v1.1 (homologadas no LIVE).
              NÃO altera nenhuma função, tabela ou permissão existente.
Decisões....: CI03B-D01 (retenção), D02 (privacidade; sem leitura administrativa), D03 (estados), D04 (parâmetros),
              D05 (N3). Contrato §21.6, D-14, D-22, D-25.
Objetos.....:
  tabelas privadas (RLS ligada, nenhuma política, nenhum privilégio):
    network_conversation          uma por conexão aceita (5424), criada na primeira mensagem
    network_conversation_member   estado por participante: última leitura, leitura da N3, "apagar para mim"
    network_message               só texto, 1..1000 caracteres, chave de idempotência por autor
  internas (sem EXECUTE para anon/authenticated):
    network_conversations_open()                 porta das conversas reais (false até a publicação e o aceite dos
                                                 novos Termos e Política; só muda por migration revisada)
    network_conversation_view(uuid, uuid, uuid)  estado para quem lê: ACTIVE | PAUSED | UNAVAILABLE | CLOSED
    network_message_send_core(uuid, uuid, text, uuid)
    network_message_purge()                      retenção (pg_cron 'network-messages-daily-purge', 03h35 UTC)
  públicas (SECURITY DEFINER, search_path vazio, só authenticated; a chave é a conexão da 5424):
    send_my_message · list_my_conversations · list_my_messages · mark_my_conversation_read · hide_my_conversation
    list_my_message_notifications · mark_my_message_notifications_read
Portas......: suspensão administrativa (network_connection_suspended, 5424) → SUSPENDED em tudo. Envio: também
              descoberta (DISCOVERY_CLOSED) e conversas (CONVERSATIONS_CLOSED). Leitura, "lida", "apagar para mim" e
              Central continuam com a descoberta fechada (histórico próprio).
Retenção....: ativa: cada mensagem por 12 meses (janela móvel individual). Encerrada: leitura por 30 dias para quem
              permanece autorizado; exclusão física aos 90 dias. "Apagar para mim": some só para quem apagou;
              exclusão física quando os dois apagaram.
Exclusão....: (v1.1, achado A da auditoria) a exclusão da conta NÃO apaga o histórico do outro participante: as
              referências ao titular são anonimizadas (network_message.author_id e o lado do titular em
              network_conversation viram null; o estado dele em network_conversation_member sai), a autoria continua
              funcional pelo lado (author_side LOW/HIGH, sem identidade) e a conversa fica encerrada: leitura por 30
              dias para quem fica, exclusão física aos 90 dias (ou logo que ninguém mais participa). A chave pública
              (connection_key = id da conexão da 5424) sobrevive à exclusão da conexão. Nenhuma retenção indefinida.
              Evidências de denúncia: CI-03c (tabela própria, fora desta purga). Nenhuma leitura administrativa.
================================================================
*/
begin;

set local lock_timeout = '5s';

-- ---------------------------------------------------------------- pré-condições (falha rápida)
do $pre$
begin
  if public.network_discovery_open() then
    raise exception 'PRECHECK 5425: descoberta aberta — RECUSAR';
  end if;
  if to_regclass('public.network_connection') is null
     or to_regprocedure('public.network_connection_suspended()') is null
     or to_regprocedure('public.network_request_left(uuid, timestamp with time zone)') is null
     or to_regprocedure('public.network_request_card(uuid, uuid, text)') is null
     or to_regprocedure('public.network_opportunity_blocked(uuid, uuid)') is null
     or to_regprocedure('public.network_status_for(uuid)') is null then
    raise exception 'PRECHECK 5425: 5409/5422/5424 ausente';
  end if;
  if to_regclass('cron.job') is null then
    raise exception 'PRECHECK 5425: pg_cron ausente';
  end if;
  if to_regclass('public.network_conversation') is not null
     or to_regclass('public.network_message') is not null
     or to_regclass('public.network_conversation_member') is not null
     or exists (select 1 from cron.job j where j.jobname = 'network-messages-daily-purge') then
    raise exception 'PRECHECK 5425: já aplicada';
  end if;
end
$pre$;

-- ---------------------------------------------------------------- tabelas privadas
create table public.network_conversation (
  id              uuid        not null default gen_random_uuid(),
  connection_id   uuid        null,
  connection_key  uuid        not null,
  user_low        uuid        null,
  user_high       uuid        null,
  created_at      timestamptz not null default clock_timestamp(),
  last_message_at timestamptz not null,
  closed_at       timestamptz null,
  constraint pk_network_conversation primary key (id),
  constraint fk_network_conversation_connection foreign key (connection_id)
    references public.network_connection (id) on update restrict on delete set null,
  constraint uq_network_conversation_connection unique (connection_id),
  constraint uq_network_conversation_connection_key unique (connection_key),
  -- Exclusão da conta: o lado do titular vira null (anonimização); o outro participante continua identificado.
  constraint fk_network_conversation_user_low foreign key (user_low)
    references auth.users (id) on update restrict on delete set null,
  constraint fk_network_conversation_user_high foreign key (user_high)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_network_conversation_order check (user_low < user_high)
);
create index ix_network_conversation_low on public.network_conversation (user_low);
create index ix_network_conversation_high on public.network_conversation (user_high);
create index ix_network_conversation_closed on public.network_conversation (closed_at) where closed_at is not null;

create table public.network_conversation_member (
  conversation_id uuid        not null,
  user_id         uuid        not null,
  last_read_at    timestamptz null,
  note_read_at    timestamptz null,
  hidden_before   timestamptz null,
  constraint pk_network_conversation_member primary key (conversation_id, user_id),
  constraint fk_network_conversation_member_conversation foreign key (conversation_id)
    references public.network_conversation (id) on update restrict on delete cascade,
  constraint fk_network_conversation_member_user foreign key (user_id)
    references auth.users (id) on update restrict on delete cascade
);
create index ix_network_conversation_member_user on public.network_conversation_member (user_id);

create table public.network_message (
  id              uuid        not null default gen_random_uuid(),
  conversation_id uuid        not null,
  author_id       uuid        null,
  author_side     text        not null,
  client_key      uuid        not null,
  body            text        not null,
  created_at      timestamptz not null default clock_timestamp(),
  constraint pk_network_message primary key (id),
  constraint fk_network_message_conversation foreign key (conversation_id)
    references public.network_conversation (id) on update restrict on delete cascade,
  -- Exclusão da conta: a mensagem continua para o outro participante, sem a identidade do autor (author_id null);
  -- a autoria funcional é o lado (author_side), que não identifica ninguém.
  constraint fk_network_message_author foreign key (author_id)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_network_message_side check (author_side in ('LOW', 'HIGH')),
  constraint uq_network_message_client_key unique (author_id, client_key),
  constraint chk_network_message_body check (char_length(body) between 1 and 1000 and btrim(body) <> '')
);
create index ix_network_message_conversation on public.network_message (conversation_id, created_at desc, id);
create index ix_network_message_author on public.network_message (author_id, created_at desc);
create index ix_network_message_created on public.network_message (created_at);

comment on table public.network_conversation is
  'CI-03b (5425): conversa de uma conexão aceita (5424), criada na primeira mensagem. Privada; só funções.';
comment on table public.network_conversation_member is
  'CI-03b (5425): estado de cada participante na conversa (leitura, leitura da N3, apagar para mim). Privada.';
comment on table public.network_message is
  'CI-03b (5425): mensagens de texto (1..1000). Privada; sem leitura administrativa; retenção pela purga diária. Conta excluída: author_id null, autoria só pelo lado.';

alter table public.network_conversation enable row level security;
alter table public.network_conversation_member enable row level security;
alter table public.network_message enable row level security;
revoke all on table public.network_conversation from public;
revoke all on table public.network_conversation from anon;
revoke all on table public.network_conversation from authenticated;
revoke all on table public.network_conversation_member from public;
revoke all on table public.network_conversation_member from anon;
revoke all on table public.network_conversation_member from authenticated;
revoke all on table public.network_message from public;
revoke all on table public.network_message from anon;
revoke all on table public.network_message from authenticated;

-- ---------------------------------------------------------------- internas
-- Porta das conversas reais: false até os novos Termos e Política publicados e aceitos (piloto). Só muda por migration.
create function public.network_conversations_open()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select false
$fn$;

-- Estado da conversa de uma conexão para quem lê. Sem linha = quem lê não é participante da conexão/conversa.
--   CLOSED (conexão encerrada, saída, bloqueio): leitura por 30 dias para quem permanece autorizado; quem saiu ou
--   quem foi bloqueado não lê. PAUSED: qualquer participante pausado (só leitura, aviso neutro). UNAVAILABLE: algum
--   participante sem os requisitos vigentes (ex.: novo documento a aceitar). ACTIVE: os dois ACTIVE.
create function public.network_conversation_view(p_connection_id uuid, p_conversation_id uuid, p_viewer uuid)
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
  v_by_oth boolean;
  v_by_me  boolean;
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
  if v_other is null then
    -- Conta do outro participante excluída: encerrada, sem envio; leitura por 30 dias para quem fica.
    v_end := coalesce(v.closed_at, c.ended_at, pg_catalog.clock_timestamp());
    conv_state := 'CLOSED'; readable := v_end > pg_catalog.clock_timestamp() - interval '30 days'; sendable := false;
    o_ended_at := v_end;
    return next;
    return;
  end if;
  v_since := coalesce(c.created_at, v.created_at);
  v_by_oth := public.network_opportunity_blocked(v_other, p_viewer);
  v_by_me := public.network_opportunity_blocked(p_viewer, v_other);
  v_left_o := public.network_request_left(v_other, v_since);
  v_left_m := public.network_request_left(p_viewer, v_since);
  v_end := coalesce(v.closed_at, c.ended_at,
                    (select p.left_at from public.network_participation p
                      where p.user_id = v_other and p.left_at is not null and p.left_at >= v_since),
                    pg_catalog.clock_timestamp());

  if v_by_oth or v_left_m then
    conv_state := 'CLOSED'; readable := false; sendable := false; o_ended_at := v_end;
  elsif c.id is null or c.ended_at is not null or v.closed_at is not null or v_left_o or v_by_me then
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

-- Envio (núcleo). A pública só acrescenta as portas (auth.uid(), suspensão, descoberta, conversas).
create function public.network_message_send_core(p_viewer uuid, p_connection_id uuid, p_body text, p_client_key uuid)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  c_hour   constant integer := 60;  -- CI03B-D04: por conta, janela móvel de 1 h
  c_minute constant integer := 20;  -- CI03B-D04: por conversa, janela móvel de 1 min
  v_now    timestamptz;
  v_id     uuid;
  v_at     timestamptz;
  v_conv   uuid;
  r        record;
  c        public.network_connection%rowtype;
begin
  if p_viewer is null or p_connection_id is null or p_client_key is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  -- Só texto: 1..1000 caracteres, não vazio, sem caracteres de controle além de quebra de linha e tabulação.
  if p_body is null or char_length(p_body) not between 1 and 1000 or btrim(p_body) = ''
     or pg_catalog.replace(pg_catalog.replace(pg_catalog.replace(p_body, E'\n', ''), E'\r', ''), E'\t', '') ~ '[[:cntrl:]]' then
    return jsonb_build_object('status', 'INVALID_MESSAGE');
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03b-send:' || p_viewer::text, 0));

  -- Idempotência: a mesma chave devolve a mesma mensagem.
  select m.id, m.created_at into v_id, v_at from public.network_message m
   where m.author_id = p_viewer and m.client_key = p_client_key;
  if found then
    return jsonb_build_object('status', 'SENT', 'message_id', v_id, 'created_at', v_at);
  end if;

  select * into r from public.network_conversation_view(p_connection_id, null, p_viewer);
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if r.conv_state = 'PAUSED' then
    return jsonb_build_object('status', 'PAUSED');
  end if;
  if not r.sendable then
    return jsonb_build_object('status', 'UNAVAILABLE');
  end if;

  v_now := pg_catalog.clock_timestamp();
  if (select count(*) from public.network_message m
       where m.author_id = p_viewer and m.created_at > v_now - interval '1 hour') >= c_hour then
    return jsonb_build_object('status', 'HOURLY_LIMIT');
  end if;
  if r.conversation_id is not null
     and (select count(*) from public.network_message m
           where m.conversation_id = r.conversation_id and m.author_id = p_viewer
             and m.created_at > v_now - interval '1 minute') >= c_minute then
    return jsonb_build_object('status', 'MINUTE_LIMIT');
  end if;

  select * into c from public.network_connection n where n.id = p_connection_id;
  insert into public.network_conversation as x (connection_id, connection_key, user_low, user_high, created_at, last_message_at)
  values (c.id, c.id, c.user_low, c.user_high, v_now, v_now)
  on conflict on constraint uq_network_conversation_connection_key do nothing;
  select x.id into v_conv from public.network_conversation x where x.connection_key = c.id;
  insert into public.network_conversation_member (conversation_id, user_id)
  values (v_conv, c.user_low), (v_conv, c.user_high)
  on conflict on constraint pk_network_conversation_member do nothing;

  insert into public.network_message (conversation_id, author_id, author_side, client_key, body, created_at)
  values (v_conv, p_viewer, r.viewer_side, p_client_key, p_body, v_now)
  returning id into v_id;
  update public.network_conversation x set last_message_at = v_now where x.id = v_conv;
  update public.network_conversation_member mm set last_read_at = v_now
   where mm.conversation_id = v_conv and mm.user_id = p_viewer;

  return jsonb_build_object('status', 'SENT', 'message_id', v_id, 'created_at', v_now);
end
$fn$;

-- Retenção (CI03B-D01), diária por pg_cron (já usado em 5359/5402/5424). Sem preservação de evidências nesta etapa:
-- a CI-03c guardará evidências em tabela própria, fora desta purga.
create function public.network_message_purge()
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_now    timestamptz := pg_catalog.clock_timestamp();
  v_closed integer;
  v_conv   integer;
  v_old    integer;
  v_hidden integer;
  v_gone   integer;
begin
  -- Encerramento efetivo (conexão encerrada ou apagada, saída de um dos dois, bloqueio) passa a ter data.
  update public.network_conversation x
     set closed_at = v_now
   where x.closed_at is null
     and (x.connection_id is null or x.user_low is null or x.user_high is null
          or exists (select 1 from public.network_connection n where n.id = x.connection_id and n.ended_at is not null)
          or public.network_request_left(x.user_low, x.created_at) or public.network_request_left(x.user_high, x.created_at)
          or public.network_opportunity_blocked(x.user_low, x.user_high) or public.network_opportunity_blocked(x.user_high, x.user_low));
  get diagnostics v_closed = row_count;
  -- Encerrada há mais de 90 dias: sai inteira (mensagens e estados em cascata).
  delete from public.network_conversation x where x.closed_at is not null and x.closed_at < v_now - interval '90 days';
  get diagnostics v_conv = row_count;
  -- Ninguém mais participa (as duas contas excluídas): sai logo, sem esperar os 90 dias.
  delete from public.network_conversation x where x.user_low is null and x.user_high is null;
  get diagnostics v_gone = row_count;
  -- Janela móvel de 12 meses, por mensagem.
  delete from public.network_message m where m.created_at < v_now - interval '12 months';
  get diagnostics v_old = row_count;
  -- "Apagar para mim" dos dois lados: o que os dois apagaram sai.
  delete from public.network_message m
   where m.created_at <= (select min(mm.hidden_before) from public.network_conversation_member mm
                           where mm.conversation_id = m.conversation_id having count(mm.hidden_before) = 2);
  get diagnostics v_hidden = row_count;
  return jsonb_build_object('conversations_closed', v_closed, 'conversations_deleted', v_conv + v_gone,
                            'messages_expired', v_old, 'messages_hidden_by_both', v_hidden);
end
$fn$;

-- ---------------------------------------------------------------- públicas
create function public.send_my_message(p_connection_id uuid, p_body text, p_client_key uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if public.network_connection_suspended() then
    return jsonb_build_object('status', 'SUSPENDED');
  end if;
  -- Nova mensagem cria exposição nova: só com a descoberta aberta e as conversas liberadas (Termos e Política).
  if not public.network_discovery_open() then
    return jsonb_build_object('status', 'DISCOVERY_CLOSED');
  end if;
  if not public.network_conversations_open() then
    return jsonb_build_object('status', 'CONVERSATIONS_CLOSED');
  end if;
  return public.network_message_send_core(v_uid, p_connection_id, p_body, p_client_key);
end
$fn$;

create function public.list_my_conversations(p_limit integer default 20, p_offset integer default 0)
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
  v_open boolean;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if public.network_connection_suspended() then
    return jsonb_build_object('status', 'SUSPENDED');
  end if;
  if p_limit is null or p_offset is null or p_limit not between 1 and 50 or p_offset not between 0 and 10000 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if not exists (select 1 from public.network_participation p where p.user_id = v_uid and p.status <> 'LEFT') then
    return jsonb_build_object('status', 'NOT_PARTICIPANT');
  end if;
  v_open := public.network_discovery_open() and public.network_conversations_open();

  with mine as (
    select x.id, x.connection_key as connection_id, mm.last_read_at, mm.hidden_before, w.conv_state, w.readable, w.sendable,
           w.other_id, w.o_ended_at, w.viewer_side
      from public.network_conversation_member mm
      join public.network_conversation x on x.id = mm.conversation_id
      cross join lateral public.network_conversation_view(null, x.id, v_uid) w
     where mm.user_id = v_uid and w.readable
  ),
  visible as (
    select mi.*,
           (select max(m.created_at) from public.network_message m
             where m.conversation_id = mi.id and m.created_at > coalesce(mi.hidden_before, '-infinity'::timestamptz)
               and m.created_at > pg_catalog.clock_timestamp() - interval '12 months') as last_at,
           (select count(*) from public.network_message m
             where m.conversation_id = mi.id and m.author_side <> mi.viewer_side
               and m.created_at > coalesce(mi.hidden_before, '-infinity'::timestamptz)
               and m.created_at > coalesce(mi.last_read_at, '-infinity'::timestamptz)
               and m.created_at > pg_catalog.clock_timestamp() - interval '12 months') as unread
      from mine mi
  ),
  page as (
    select vi.* from visible vi where vi.last_at is not null
     order by vi.last_at desc, vi.id limit p_limit + 1 offset p_offset
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'connection_id', pg.connection_id,
           'state', pg.conv_state,
           'can_send', pg.sendable and v_open,
           'counterpart_nickname',
             (select p.nickname from public.network_participation p where p.user_id = pg.other_id and p.status <> 'LEFT'),
           'card', (select public.network_request_card(q.card_variant_id, q.copy_language_id, q.copy_condition)
                      from public.network_connection n join public.network_connection_request q on q.id = n.request_id
                     where n.id = pg.connection_id),
           'last_message_at', pg.last_at,
           'unread_count', least(pg.unread, 99),
           'read_only_until', case when pg.conv_state = 'CLOSED' then pg.o_ended_at + interval '30 days' end)
           order by pg.last_at desc, pg.id), '[]'::jsonb), count(*)
    into v_rows, v_n
    from page pg;

  if v_n > p_limit then
    v_rows := v_rows - p_limit;
  end if;
  return jsonb_build_object('status', 'OK', 'conversations', v_rows, 'has_more', v_n > p_limit, 'can_send_any', v_open);
end
$fn$;

-- Histórico paginado (mais novas primeiro; p_before = cursor). Não marca como lida.
create function public.list_my_messages(p_connection_id uuid, p_before timestamptz default null, p_limit integer default 50)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid    uuid := auth.uid();
  v_rows   jsonb;
  v_n      integer;
  v_hidden timestamptz;
  r        record;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if public.network_connection_suspended() then
    return jsonb_build_object('status', 'SUSPENDED');
  end if;
  if p_limit is null or p_limit not between 1 and 100 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if not exists (select 1 from public.network_participation p where p.user_id = v_uid and p.status <> 'LEFT') then
    return jsonb_build_object('status', 'NOT_PARTICIPANT');
  end if;
  select * into r from public.network_conversation_view(p_connection_id, null, v_uid);
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if not r.readable then
    return jsonb_build_object('status', 'CLOSED');
  end if;
  select mm.hidden_before into v_hidden from public.network_conversation_member mm
   where mm.conversation_id = r.conversation_id and mm.user_id = v_uid;

  with page as (
    select m.id, m.author_side, m.body, m.created_at
      from public.network_message m
     where m.conversation_id = r.conversation_id
       and m.created_at > coalesce(v_hidden, '-infinity'::timestamptz)
       and m.created_at > pg_catalog.clock_timestamp() - interval '12 months'
       and (p_before is null or m.created_at < p_before)
     order by m.created_at desc, m.id desc
     limit p_limit + 1
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'message_id', pg.id, 'mine', pg.author_side = r.viewer_side, 'body', pg.body, 'created_at', pg.created_at)
           order by pg.created_at desc, pg.id desc), '[]'::jsonb), count(*)
    into v_rows, v_n
    from page pg;
  if v_n > p_limit then
    v_rows := v_rows - p_limit;
  end if;

  return jsonb_build_object(
    'status', 'OK',
    'conversation', jsonb_build_object(
      'connection_id', r.connection_id,
      'state', r.conv_state,
      'can_send', r.sendable and public.network_discovery_open() and public.network_conversations_open(),
      'counterpart_nickname',
        (select p.nickname from public.network_participation p where p.user_id = r.other_id and p.status <> 'LEFT'),
      'card', (select public.network_request_card(q.card_variant_id, q.copy_language_id, q.copy_condition)
                 from public.network_connection n join public.network_connection_request q on q.id = n.request_id
                where n.id = r.connection_id),
      'read_only_until', case when r.conv_state = 'CLOSED' then r.o_ended_at + interval '30 days' end),
    'messages', v_rows,
    'has_more', v_n > p_limit);
end
$fn$;

create function public.mark_my_conversation_read(p_connection_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  r     record;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if public.network_connection_suspended() then
    return jsonb_build_object('status', 'SUSPENDED');
  end if;
  select * into r from public.network_conversation_view(p_connection_id, null, v_uid);
  if not found or not r.readable or r.conversation_id is null then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  -- Ler encerra também a N3 da conversa (uma nova mensagem a rearma).
  update public.network_conversation_member mm
     set last_read_at = pg_catalog.clock_timestamp(), note_read_at = pg_catalog.clock_timestamp()
   where mm.conversation_id = r.conversation_id and mm.user_id = v_uid;
  return jsonb_build_object('status', 'OK');
end
$fn$;

-- "Apagar conversa para mim": some só para quem apagou (o outro mantém o histórico); exclusão física quando os dois
-- apagarem ou pela retenção.
create function public.hide_my_conversation(p_connection_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_now timestamptz := pg_catalog.clock_timestamp();
  r     record;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if public.network_connection_suspended() then
    return jsonb_build_object('status', 'SUSPENDED');
  end if;
  select * into r from public.network_conversation_view(p_connection_id, null, v_uid);
  if not found or r.conversation_id is null then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  update public.network_conversation_member mm
     set hidden_before = v_now, last_read_at = v_now, note_read_at = v_now
   where mm.conversation_id = r.conversation_id and mm.user_id = v_uid;
  return jsonb_build_object('status', 'OK');
end
$fn$;

-- Central N3: uma por conversa enquanto houver mensagem do outro não lida; "não lida" (notificação) se houver
-- mensagem posterior à última leitura da notificação. Sem conteúdo. Contadores separados.
create function public.list_my_message_notifications(p_limit integer default 20)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid   uuid := auth.uid();
  v_items jsonb;
  v_notes integer;
  v_msgs  integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if public.network_connection_suspended() then
    return jsonb_build_object('status', 'SUSPENDED');
  end if;
  if p_limit is null or p_limit not between 1 and 50 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if not exists (select 1 from public.network_participation p where p.user_id = v_uid and p.status <> 'LEFT') then
    return jsonb_build_object('status', 'NOT_PARTICIPANT');
  end if;

  with mine as (
    select x.id, x.connection_key as connection_id, mm.last_read_at, mm.note_read_at, mm.hidden_before, w.other_id,
           w.viewer_side
      from public.network_conversation_member mm
      join public.network_conversation x on x.id = mm.conversation_id
      cross join lateral public.network_conversation_view(null, x.id, v_uid) w
     where mm.user_id = v_uid and w.readable
  ),
  unread as (
    select mi.id, mi.connection_id, mi.other_id,
           count(*) as n,
           max(m.created_at) as latest_at,
           bool_or(m.created_at > coalesce(mi.note_read_at, '-infinity'::timestamptz)) as note_unread
      from mine mi
      join public.network_message m on m.conversation_id = mi.id
     where m.author_side <> mi.viewer_side
       and m.created_at > coalesce(mi.hidden_before, '-infinity'::timestamptz)
       and m.created_at > coalesce(mi.last_read_at, '-infinity'::timestamptz)
       and m.created_at > pg_catalog.clock_timestamp() - interval '12 months'
     group by mi.id, mi.connection_id, mi.other_id
  )
  select (select coalesce(jsonb_agg(jsonb_build_object(
                   'connection_id', u.connection_id,
                   'kind', 'MESSAGE_RECEIVED',
                   'latest_at', u.latest_at,
                   'read', not u.note_unread,
                   'unread_messages', least(u.n, 99),
                   'counterpart_nickname',
                     (select p.nickname from public.network_participation p where p.user_id = u.other_id and p.status <> 'LEFT'))
                   order by u.latest_at desc, u.id), '[]'::jsonb)
            from (select * from unread order by unread.latest_at desc, unread.id limit p_limit) u),
         (select count(*)::integer from unread where unread.note_unread),
         (select coalesce(sum(unread.n), 0)::integer from unread)
    into v_items, v_notes, v_msgs;

  return jsonb_build_object('status', 'OK', 'unread_notifications', v_notes, 'unread_messages', v_msgs, 'items', v_items);
end
$fn$;

create function public.mark_my_message_notifications_read(p_connection_ids uuid[] default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_n   integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if public.network_connection_suspended() then
    return jsonb_build_object('status', 'SUSPENDED');
  end if;
  if p_connection_ids is not null and cardinality(p_connection_ids) > 100 then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  -- Só a leitura da notificação: as mensagens continuam não lidas.
  update public.network_conversation_member mm
     set note_read_at = pg_catalog.clock_timestamp()
   where mm.user_id = v_uid
     and (p_connection_ids is null
          or mm.conversation_id in (select x.id from public.network_conversation x where x.connection_key = any (p_connection_ids)));
  get diagnostics v_n = row_count;
  return jsonb_build_object('status', 'OK', 'updated', v_n);
end
$fn$;

comment on function public.send_my_message(uuid, text, uuid) is
  'CI-03b (5425): envia mensagem de texto numa conexão ativa; idempotente pela chave; DISCOVERY_CLOSED/CONVERSATIONS_CLOSED enquanto fechadas.';
comment on function public.list_my_conversations(integer, integer) is
  'CI-03b (5425): conversas do próprio titular (sem prévia de conteúdo); histórico também com a descoberta fechada.';
comment on function public.list_my_messages(uuid, timestamp with time zone, integer) is
  'CI-03b (5425): histórico paginado de uma conversa do próprio titular; não marca como lida.';
comment on function public.mark_my_conversation_read(uuid) is
  'CI-03b (5425): marca a conversa como lida (encerra a N3 até a próxima mensagem).';
comment on function public.hide_my_conversation(uuid) is
  'CI-03b (5425): apagar conversa para mim (o outro participante mantém o histórico).';
comment on function public.list_my_message_notifications(integer) is
  'CI-03b (5425): Central N3 — uma por conversa com mensagens não lidas; sem conteúdo; contadores separados.';
comment on function public.mark_my_message_notifications_read(uuid[]) is
  'CI-03b (5425): marca notificações N3 como lidas (as mensagens continuam não lidas).';

-- ---------------------------------------------------------------- privilégios
revoke all on function public.network_conversations_open() from public;
revoke all on function public.network_conversations_open() from anon;
revoke all on function public.network_conversations_open() from authenticated;
revoke all on function public.network_conversation_view(uuid, uuid, uuid) from public;
revoke all on function public.network_conversation_view(uuid, uuid, uuid) from anon;
revoke all on function public.network_conversation_view(uuid, uuid, uuid) from authenticated;
revoke all on function public.network_message_send_core(uuid, uuid, text, uuid) from public;
revoke all on function public.network_message_send_core(uuid, uuid, text, uuid) from anon;
revoke all on function public.network_message_send_core(uuid, uuid, text, uuid) from authenticated;
revoke all on function public.network_message_purge() from public;
revoke all on function public.network_message_purge() from anon;
revoke all on function public.network_message_purge() from authenticated;
revoke all on function public.send_my_message(uuid, text, uuid) from public;
revoke all on function public.send_my_message(uuid, text, uuid) from anon;
revoke all on function public.list_my_conversations(integer, integer) from public;
revoke all on function public.list_my_conversations(integer, integer) from anon;
revoke all on function public.list_my_messages(uuid, timestamptz, integer) from public;
revoke all on function public.list_my_messages(uuid, timestamptz, integer) from anon;
revoke all on function public.mark_my_conversation_read(uuid) from public;
revoke all on function public.mark_my_conversation_read(uuid) from anon;
revoke all on function public.hide_my_conversation(uuid) from public;
revoke all on function public.hide_my_conversation(uuid) from anon;
revoke all on function public.list_my_message_notifications(integer) from public;
revoke all on function public.list_my_message_notifications(integer) from anon;
revoke all on function public.mark_my_message_notifications_read(uuid[]) from public;
revoke all on function public.mark_my_message_notifications_read(uuid[]) from anon;
grant execute on function public.send_my_message(uuid, text, uuid) to authenticated;
grant execute on function public.list_my_conversations(integer, integer) to authenticated;
grant execute on function public.list_my_messages(uuid, timestamptz, integer) to authenticated;
grant execute on function public.mark_my_conversation_read(uuid) to authenticated;
grant execute on function public.hide_my_conversation(uuid) to authenticated;
grant execute on function public.list_my_message_notifications(integer) to authenticated;
grant execute on function public.mark_my_message_notifications_read(uuid[]) to authenticated;

-- ---------------------------------------------------------------- agendamento da retenção (03h35 UTC, diário)
select cron.schedule(
  'network-messages-daily-purge',
  '35 3 * * *',
  $cron$ set statement_timeout = '5min'; select public.network_message_purge(); $cron$
) is not null as agendado;

do $post$
begin
  if not exists (select 1 from cron.job j
                  where j.jobname = 'network-messages-daily-purge' and j.schedule = '35 3 * * *' and j.active
                    and j.username = current_user
                    and j.command = ' set statement_timeout = ''5min''; select public.network_message_purge(); ') then
    raise exception 'POSTCHECK 5425: agendamento da retenção ausente ou diferente';
  end if;
end
$post$;

commit;
