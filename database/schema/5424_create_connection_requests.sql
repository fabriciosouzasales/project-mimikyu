/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5424_create_connection_requests.sql — CI-03a: solicitações de conexão, conexões e Central mínima
Versão......: 1.1 (2026-12-11, CI-03a-AUDIT-FIX-01: aceite revalida a carta em comum apresentada — variante, idioma e
              condição registrados; PROPOSTA, NÃO EXECUTADA). 1.0: CI-03a-IMPLEMENTATION-01 / AUDIT-PREP-01.
Depende de..: 5409 (participação), 5419 (disponibilidade), 5422 v1.1 e 5423 v1.1 (homologadas no LIVE).
              NÃO altera nenhuma função, tabela ou permissão existente.
Decisões....: CI03A-D01 (D-10), D02 (recusa silenciosa), D03 (expiração 14 dias), D04 (descoberta fechada × histórico
              privado), D05 (Central mínima: N1 nova solicitação recebida, N2 solicitação aceita). Contrato §5.3, §21.4,
              §21.5, D-14 (§3.1), C3 (gancho de bloqueio).
Objetos.....:
  tabelas privadas (RLS ligada, nenhuma política, nenhum privilégio):
    network_connection_request  solicitação (par, carta em comum no envio, prazo, estado interno)
    network_connection          conexão aceita (base para a CI-03b; nenhuma mensagem)
    network_notification        evento N1/N2 por destinatário (sem texto: exibição composta na leitura)
  internas (sem EXECUTE para anon/authenticated):
    network_connection_suspended()  suspensão administrativa por segurança (false; só muda por migration)
    network_request_left(uuid, timestamptz)   saída da Rede depois de um instante
    network_request_match(uuid, uuid, uuid)   correspondência válida AGORA (mesmos predicados da 5423)
    network_request_status(request, uuid)     estado visível para quem lê (null = invisível)
    network_request_card(uuid, uuid, text)    carta em comum (catálogo + idioma + condição)
    network_request_send_core(uuid, uuid, uuid, uuid) · network_request_accept_core(uuid, uuid)   núcleos
    network_request_purge()   retenção operacional, agendada por pg_cron ('network-requests-daily-purge', 03h25 UTC)
  públicas (SECURITY DEFINER, search_path vazio, só authenticated):
    send_my_connection_request(p_entry_id, p_ref, p_request_key)
    accept_my_connection_request(p_request_id) · refuse_my_connection_request(p_request_id)
    cancel_my_connection_request(p_request_id)
    list_my_connection_requests(p_box, p_limit, p_offset) · list_my_connections(p_limit, p_offset)
    list_my_network_notifications(p_limit) · mark_my_network_notifications_read(p_ids)
Portas......: suspensão administrativa → tudo devolve SUSPENDED (inclusive leitura). Descoberta fechada (fechamento
              normal) → envio e aceite devolvem DISCOVERY_CLOSED; recusar, cancelar, ler e marcar como lido continuam
              (não criam exposição nova). Nenhum aceite durante o fechamento: o prazo de 14 dias não congela.
Recusa......: o solicitante vê AWAITING até expires_at e NO_RESPONSE depois — igual à falta de resposta. responded_at
              nunca sai para o solicitante. A recusa conta como pendente para os limites do solicitante até o prazo.
Proximidade.: Recebidas antes do aceite mostram a faixa de proximidade (§5.2) só quando o município do solicitante tem
              k >= 5 elegíveis (D-26, mesma condição do núcleo da 5422 para exibir faixa); nunca município ou distância.
Retenção....: ocultação do histórico na leitura (30 dias após o fim visível); exclusão física diária por pg_cron (90 dias
              após o fim visível; aceitas, 90 dias após o encerramento da conexão); nenhuma preservação de segurança
              neste incremento (CI-03c).
Reenvio.....: ao mesmo destinatário só em expires_at + 30 dias (recusa, expiração e cancelamento: mesma regra, para não
              permitir inferir a recusa). Primeira data possível: criação + 44 dias.
================================================================
*/
begin;

set local lock_timeout = '5s';

-- ---------------------------------------------------------------- pré-condições (falha rápida)
do $pre$
begin
  if public.network_discovery_open() then
    raise exception 'PRECHECK 5424: descoberta aberta — RECUSAR';
  end if;
  if to_regclass('public.network_trade_match') is null
     or to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)') is null
     or to_regclass('public.network_opportunity_reveal') is null
     or to_regprocedure('public.network_eligible_participants()') is null
     or to_regprocedure('public.network_opportunity_blocked(uuid, uuid)') is null
     or to_regprocedure('public.network_status_for(uuid)') is null then
    raise exception 'PRECHECK 5424: 5409/5422/5423 ausente';
  end if;
  if to_regclass('public.network_connection_request') is not null
     or to_regclass('public.network_connection') is not null
     or to_regclass('public.network_notification') is not null
     or to_regprocedure('public.send_my_connection_request(uuid, uuid, uuid)') is not null
     or exists (select 1 from cron.job j where j.jobname = 'network-requests-daily-purge') then
    raise exception 'PRECHECK 5424: já aplicada';
  end if;
  if to_regclass('cron.job') is null then
    raise exception 'PRECHECK 5424: pg_cron ausente';
  end if;
end
$pre$;

-- ---------------------------------------------------------------- tabelas privadas
create table public.network_connection_request (
  id               uuid        not null default gen_random_uuid(),
  requester_id     uuid        not null,
  recipient_id     uuid        not null,
  request_key      uuid        not null,
  entry_id         uuid        null,
  card_variant_id  uuid        not null,
  wish_language_id uuid        null,
  copy_language_id uuid        not null,
  copy_condition   text        not null,
  status           text        not null default 'PENDING',
  created_at       timestamptz not null default clock_timestamp(),
  expires_at       timestamptz not null,
  responded_at     timestamptz null,
  closed_at        timestamptz null,
  constraint pk_network_connection_request primary key (id),
  constraint fk_network_connection_request_requester foreign key (requester_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_network_connection_request_recipient foreign key (recipient_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_network_connection_request_entry foreign key (entry_id)
    references public.card_wishlist_entry (id) on update restrict on delete set null,
  constraint fk_network_connection_request_variant foreign key (card_variant_id)
    references public.card_variant (id) on update restrict on delete restrict,
  constraint fk_network_connection_request_wish_language foreign key (wish_language_id)
    references public.language (id) on update restrict on delete restrict,
  constraint fk_network_connection_request_copy_language foreign key (copy_language_id)
    references public.language (id) on update restrict on delete restrict,
  constraint uq_network_connection_request_key unique (requester_id, request_key),
  constraint chk_network_connection_request_self check (requester_id <> recipient_id),
  constraint chk_network_connection_request_status
    check (status in ('PENDING', 'ACCEPTED', 'REFUSED', 'CANCELLED', 'UNAVAILABLE', 'EXPIRED')),
  constraint chk_network_connection_request_condition check (copy_condition in ('M', 'NM', 'LP', 'MP', 'HP', 'DMG')),
  constraint chk_network_connection_request_expires check (expires_at = created_at + interval '14 days'),
  constraint chk_network_connection_request_responded
    check ((status in ('ACCEPTED', 'REFUSED')) = (responded_at is not null))
);
-- Uma pendente por par (não ordenado). A recusa também ocupa o par até o prazo — garantido na função, sob trava do par.
create unique index uq_network_connection_request_pair_pending
  on public.network_connection_request (least(requester_id, recipient_id), greatest(requester_id, recipient_id))
  where status = 'PENDING';
create index ix_network_connection_request_requester on public.network_connection_request (requester_id, created_at desc);
create index ix_network_connection_request_recipient on public.network_connection_request (recipient_id, created_at desc);
create index ix_network_connection_request_entry on public.network_connection_request (entry_id);

create table public.network_connection (
  id          uuid        not null default gen_random_uuid(),
  user_low    uuid        not null,
  user_high   uuid        not null,
  request_id  uuid        not null,
  created_at  timestamptz not null default clock_timestamp(),
  ended_at    timestamptz null,
  end_reason  text        null,
  constraint pk_network_connection primary key (id),
  constraint fk_network_connection_low foreign key (user_low)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_network_connection_high foreign key (user_high)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_network_connection_request foreign key (request_id)
    references public.network_connection_request (id) on update restrict on delete cascade,
  constraint uq_network_connection_request unique (request_id),
  constraint chk_network_connection_order check (user_low < user_high),
  constraint chk_network_connection_end check ((ended_at is null) = (end_reason is null)
                                               and (end_reason is null or end_reason in ('LEFT', 'BLOCKED')))
);
create unique index uq_network_connection_pair_active on public.network_connection (user_low, user_high) where ended_at is null;
create index ix_network_connection_high on public.network_connection (user_high);

create table public.network_notification (
  id           uuid        not null default gen_random_uuid(),
  recipient_id uuid        not null,
  kind         text        not null,
  request_id   uuid        not null,
  created_at   timestamptz not null default clock_timestamp(),
  read_at      timestamptz null,
  constraint pk_network_notification primary key (id),
  constraint fk_network_notification_recipient foreign key (recipient_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_network_notification_request foreign key (request_id)
    references public.network_connection_request (id) on update restrict on delete cascade,
  constraint uq_network_notification_event unique (recipient_id, kind, request_id),
  constraint chk_network_notification_kind check (kind in ('REQUEST_RECEIVED', 'REQUEST_ACCEPTED'))
);
create index ix_network_notification_recipient on public.network_notification (recipient_id, created_at desc);
create index ix_network_notification_request on public.network_notification (request_id);

comment on table public.network_connection_request is
  'CI-03a (5424): solicitação de conexão nascida de uma correspondência revelada e válida (5423). Privada; só funções.';
comment on table public.network_connection is
  'CI-03a (5424): conexão aceita entre dois participantes (base da CI-03b; nenhuma mensagem). Privada; só funções.';
comment on table public.network_notification is
  'CI-03a (5424): Central mínima — N1 (REQUEST_RECEIVED) e N2 (REQUEST_ACCEPTED), sem texto. Privada; só funções.';

alter table public.network_connection_request enable row level security;
alter table public.network_connection enable row level security;
alter table public.network_notification enable row level security;
revoke all on table public.network_connection_request from public;
revoke all on table public.network_connection_request from anon;
revoke all on table public.network_connection_request from authenticated;
revoke all on table public.network_connection from public;
revoke all on table public.network_connection from anon;
revoke all on table public.network_connection from authenticated;
revoke all on table public.network_notification from public;
revoke all on table public.network_notification from anon;
revoke all on table public.network_notification from authenticated;

-- ---------------------------------------------------------------- internas
-- Suspensão administrativa por segurança (distinta do fechamento normal da descoberta). Só muda por migration revisada.
create function public.network_connection_suspended()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select false
$fn$;

-- Saiu da Rede depois de p_since (a saída cancela pendentes e encerra conexões — D-14 §3.1).
create function public.network_request_left(p_user uuid, p_since timestamptz)
returns boolean
language sql
stable
set search_path = ''
as $fn$
  select exists (select 1 from public.network_participation p
                  where p.user_id = p_user
                    and (p.status = 'LEFT' or (p.left_at is not null and p.left_at >= p_since)))
$fn$;

-- Correspondência válida AGORA para (interessado, entrada, ref): as mesmas portas e os mesmos predicados de
-- network_trade_cards_core (5423), restritos a um ref. Devolve o dono e o exemplar em comum, ou null.
create function public.network_request_match(p_viewer uuid, p_entry_id uuid, p_ref uuid)
returns jsonb
language plpgsql
stable
set search_path = ''
as $fn$
#variable_conflict error
declare
  c_window constant interval := interval '24 hours'; -- mesma janela da 5423
  v_status jsonb;
  v_out    jsonb;
begin
  if p_viewer is null or p_entry_id is null or p_ref is null then
    return null;
  end if;
  v_status := public.network_status_for(p_viewer);
  if v_status ->> 'status' is distinct from 'ACTIVE' then
    return null;
  end if;
  if not exists (select 1 from public.user_age_profile a
                  where a.user_id = p_viewer
                    and public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date)) = 'ADULT') then
    return null;
  end if;
  if not exists (select 1
                   from public.network_consent c
                   join public.network_consent_document d
                     on d.purpose = c.purpose and d.version = c.version and d.status = 'PUBLISHED'
                  where c.user_id = p_viewer and c.purpose = 'WISHLIST_MATCHING') then
    return null;
  end if;

  with known as (
    select w.id as entry_id, w.card_variant_id, w.language_id, w.created_at, m.conditions, x.owner_id
      from public.network_trade_match m
      join public.card_wishlist_entry w
        on w.id = m.entry_id and w.user_id = p_viewer
      join public.network_opportunity_reveal x
        on x.ref = m.ref and x.viewer_id = p_viewer and x.card_variant_id = w.card_variant_id
     where m.viewer_id = p_viewer
       and m.revealed_at > now() - c_window
       and m.entry_id = p_entry_id and m.ref = p_ref
  ),
  e as materialized (
    select * from public.network_eligible_participants()
  ),
  me as (
    select * from e where e.user_id = p_viewer
  ),
  valid as (
    select k.owner_id, k.card_variant_id, k.language_id, k.conditions
      from known k
      join e o on o.user_id = k.owner_id
      cross join me
     where not exists (select 1 from public.network_opportunity_hidden h
                        where h.viewer_id = p_viewer and h.card_variant_id = k.card_variant_id
                          and h.owner_id = k.owner_id)
       and not public.network_opportunity_blocked(p_viewer, k.owner_id)
       and public.network_pair_in_reach(
             me.reach_effective, me.neighborhood_capable, o.reach_effective, o.neighborhood_capable,
             o.neighborhood_key = me.neighborhood_key,
             o.municipality_code = me.municipality_code,
             o.immediate_region_code = me.immediate_region_code,
             o.federative_unit_code = me.federative_unit_code)
       and exists (select 1
                     from public.physical_card pc
                     join public.trade_availability ta on ta.physical_card_id = pc.id and ta.state = 'AVAILABLE'
                     join public.inventory i on i.id = ta.inventory_id and i.id = pc.inventory_id
                    where pc.card_variant_id = k.card_variant_id
                      and i.owner_user_id = k.owner_id
                      and (k.language_id is null or pc.language_id = k.language_id)
                      and pc.condition_code = any (k.conditions))
  )
  select jsonb_build_object(
           'owner_id', v.owner_id,
           'card_variant_id', v.card_variant_id,
           'wish_language_id', v.language_id,
           'copy_language_id', b.language_id,
           'copy_condition', b.condition_code)
    into v_out
    from valid v
    cross join lateral (
      select pc.language_id, pc.condition_code
        from public.physical_card pc
        join public.trade_availability ta on ta.physical_card_id = pc.id and ta.state = 'AVAILABLE'
        join public.inventory i on i.id = ta.inventory_id and i.id = pc.inventory_id
        join public.card_condition cc on cc.code = pc.condition_code
        join public.language lg on lg.id = pc.language_id
       where pc.card_variant_id = v.card_variant_id
         and i.owner_user_id = v.owner_id
         and (v.language_id is null or pc.language_id = v.language_id)
         and pc.condition_code = any (v.conditions)
       order by cc.condition_order, lg.language_order
       limit 1) b;
  return v_out;
end
$fn$;

-- Retenção operacional (CI-03a, §21.19): exclusão física diária, por pg_cron (já usado em 5359/5402).
--   não aceitas: 90 dias depois do fim visível; aceitas: 90 dias depois do encerramento da conexão (saída/bloqueio);
--   notificações saem em cascata. A ocultação do histórico (30 dias) é feita na leitura, não aqui.
--   Preservação por segurança: nenhuma neste incremento (a retenção de evidências é da CI-03c, §21.8).
create function public.network_request_purge()
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_now   timestamptz := pg_catalog.clock_timestamp();
  v_ended integer;
  v_open  integer;
  v_acc   integer;
begin
  update public.network_connection n
     set ended_at = v_now, end_reason = 'LEFT'
   where n.ended_at is null
     and (public.network_request_left(n.user_low, n.created_at) or public.network_request_left(n.user_high, n.created_at));
  get diagnostics v_ended = row_count;
  delete from public.network_connection_request q
   where q.status <> 'ACCEPTED'
     and greatest(q.expires_at, coalesce(q.closed_at, q.expires_at)) < v_now - interval '90 days';
  get diagnostics v_open = row_count;
  delete from public.network_connection_request q
   where q.status = 'ACCEPTED'
     and exists (select 1 from public.network_connection n
                  where n.request_id = q.id and n.ended_at is not null and n.ended_at < v_now - interval '90 days');
  get diagnostics v_acc = row_count;
  return jsonb_build_object('connections_ended', v_ended, 'requests_deleted', v_open, 'accepted_deleted', v_acc);
end
$fn$;

-- Estado de uma solicitação para quem lê. Solicitante: AWAITING | NO_RESPONSE | ACCEPTED | CANCELLED | UNAVAILABLE
-- (recusa ≡ sem resposta). Destinatário: PENDING | EXPIRED | REFUSED | ACCEPTED, ou null (invisível: cancelada,
-- indisponível, desejo removido, solicitante saiu ou pausado com a solicitação pendente, bloqueio).
create function public.network_request_status(r public.network_connection_request, p_viewer uuid)
returns text
language sql
stable
set search_path = ''
as $fn$
  select case
    when p_viewer = r.requester_id then
      case
        when public.network_opportunity_blocked(r.requester_id, r.recipient_id)
             or public.network_opportunity_blocked(r.recipient_id, r.requester_id) then 'UNAVAILABLE'
        when r.status = 'ACCEPTED' then 'ACCEPTED'
        when r.status = 'CANCELLED' or r.entry_id is null then 'CANCELLED'
        when r.status = 'UNAVAILABLE' or public.network_request_left(r.recipient_id, r.created_at) then 'UNAVAILABLE'
        when pg_catalog.clock_timestamp() < r.expires_at then 'AWAITING'
        else 'NO_RESPONSE'
      end
    when p_viewer = r.recipient_id then
      case
        when public.network_opportunity_blocked(r.requester_id, r.recipient_id)
             or public.network_opportunity_blocked(r.recipient_id, r.requester_id) then null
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

-- Carta em comum: catálogo + idioma e condição do exemplar no envio. Sem dado do titular.
create function public.network_request_card(p_variant uuid, p_language uuid, p_condition text)
returns jsonb
language sql
stable
set search_path = ''
as $fn$
  select jsonb_build_object(
           'card_variant_id', cv.id,
           'card_name', c.name::text,
           'collector_number', c.collector_number::text,
           'collector_total', c.collector_total,
           'card_set_code', cs.code::text,
           'card_set_name', cs.name::text,
           'variant_label', nullif(concat_ws(' · ', vt.name, pp.name, ec.name), ''),
           'language_code', lg.code::text,
           'condition_code', p_condition,
           'image_path_pt', (select max(ca.storage_path) from public.card_asset ca
                               join public.card_asset_type cat on cat.id = ca.asset_type_id
                               join public.language l on l.id = ca.language_id
                              where ca.card_id = c.id and cat.code = 'CARD_FRONT' and ca.is_primary and ca.is_active
                                and l.code = 'pt-BR')::text,
           'image_path_en', (select max(ca.storage_path) from public.card_asset ca
                               join public.card_asset_type cat on cat.id = ca.asset_type_id
                               join public.language l on l.id = ca.language_id
                              where ca.card_id = c.id and cat.code = 'CARD_FRONT' and ca.is_primary and ca.is_active
                                and l.code = 'en')::text)
    from public.card_variant cv
    join public.card c on c.id = cv.card_id
    join public.card_set cs on cs.id = c.card_set_id
    left join public.card_variant_type vt            on vt.id = cv.variant_type_id
    left join public.card_printing_profile pp        on pp.id = cv.printing_profile_id
    left join public.card_edition_context_profile ec on ec.id = cv.edition_context_profile_id
    left join public.language lg                     on lg.id = p_language
   where cv.id = p_variant
$fn$;

-- ---------------------------------------------------------------- núcleos (internos): envio e aceite
-- As públicas só acrescentam as portas (auth.uid(), suspensão, descoberta). Com a descoberta fechada, o harness 5911
-- exercita estes núcleos diretamente, na mesma composição das públicas (como o 5909/5910).
create function public.network_request_send_core(p_viewer uuid, p_entry_id uuid, p_ref uuid, p_request_key uuid)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  c_daily    constant integer := 10;  -- CI03A-D01
  c_novice   constant integer := 5;   -- CI03A-D01: primeiros 7 dias de participação ativa
  c_pending  constant integer := 20;  -- CI03A-D01
  v_uid      uuid := p_viewer;
  v_now      timestamptz;
  v_id       uuid;
  v_match    jsonb;
  v_target   uuid;
  v_low      uuid;
  v_high     uuid;
  v_since    timestamptz;
  v_cap      integer;
  r          public.network_connection_request%rowtype;
begin
  if v_uid is null or p_entry_id is null or p_ref is null or p_request_key is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;

  -- Serializa os envios da conta (limites e idempotência sem corrida).
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03a-send:' || v_uid::text, 0));

  -- Idempotência: a mesma chave devolve a mesma solicitação.
  select q.id into v_id from public.network_connection_request q where q.requester_id = v_uid and q.request_key = p_request_key;
  if found then
    return jsonb_build_object('status', 'SENT', 'request_id', v_id);
  end if;

  -- Correspondência revelada ao PRÓPRIO interessado, para a PRÓPRIA entrada, válida agora (5423).
  v_match := public.network_request_match(v_uid, p_entry_id, p_ref);
  if v_match is null then
    return jsonb_build_object('status', 'UNAVAILABLE');
  end if;
  v_target := (v_match ->> 'owner_id')::uuid;
  v_low := least(v_uid, v_target);
  v_high := greatest(v_uid, v_target);

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03a-pair:' || v_low::text || ':' || v_high::text, 0));
  v_now := pg_catalog.clock_timestamp();

  -- Materialização oportunista (não muda semântica): pendentes vencidas do par.
  update public.network_connection_request q
     set status = 'EXPIRED', closed_at = q.expires_at
   where least(q.requester_id, q.recipient_id) = v_low and greatest(q.requester_id, q.recipient_id) = v_high
     and q.status = 'PENDING' and q.expires_at <= v_now;

  if exists (select 1 from public.network_connection n
              where n.user_low = v_low and n.user_high = v_high and n.ended_at is null
                and not public.network_request_left(v_uid, n.created_at)
                and not public.network_request_left(v_target, n.created_at)) then
    return jsonb_build_object('status', 'ALREADY_CONNECTED');
  end if;

  -- Mesmo sentido: aguardando (pendente ou recusada antes do prazo) ou espera de 30 dias após o fim visível.
  select * into r
    from public.network_connection_request q
   where q.requester_id = v_uid and q.recipient_id = v_target
     and (q.status in ('PENDING', 'REFUSED', 'EXPIRED', 'CANCELLED') or q.entry_id is null)
     and q.status <> 'ACCEPTED'
     and v_now < q.expires_at + interval '30 days'
   order by q.expires_at desc
   limit 1;
  if found then
    if r.status in ('PENDING', 'REFUSED') and r.entry_id is not null and v_now < r.expires_at then
      return jsonb_build_object('status', 'ALREADY_PENDING');
    end if;
    return jsonb_build_object('status', 'COOLDOWN', 'retry_at', r.expires_at + interval '30 days');
  end if;

  -- Sentido inverso ainda aberto: responder (se visível) ou aguardar o fim visível.
  select * into r
    from public.network_connection_request q
   where q.requester_id = v_target and q.recipient_id = v_uid
     and q.status in ('PENDING', 'REFUSED') and q.entry_id is not null and v_now < q.expires_at
   limit 1;
  if found then
    if public.network_request_status(r, v_uid) = 'PENDING' then
      return jsonb_build_object('status', 'REVERSE_PENDING', 'request_id', r.id);
    end if;
    return jsonb_build_object('status', 'PAIR_UNAVAILABLE');
  end if;

  -- D-10: teto por 24 h móveis (5 nos primeiros 7 dias de participação ativa) e pendentes simultâneas.
  select p.activated_at into v_since from public.network_participation p where p.user_id = v_uid;
  v_cap := case when v_since is not null and v_since > v_now - interval '7 days' then c_novice else c_daily end;
  if (select count(*) from public.network_connection_request q
       where q.requester_id = v_uid and q.created_at > v_now - interval '24 hours') >= v_cap then
    return jsonb_build_object('status', 'DAILY_LIMIT');
  end if;
  if (select count(*) from public.network_connection_request q
       where q.requester_id = v_uid and q.created_at > v_now - interval '14 days'
         and public.network_request_status(q, v_uid) = 'AWAITING') >= c_pending then
    return jsonb_build_object('status', 'PENDING_LIMIT');
  end if;

  insert into public.network_connection_request
    (requester_id, recipient_id, request_key, entry_id, card_variant_id, wish_language_id, copy_language_id,
     copy_condition, status, created_at, expires_at)
  values (v_uid, v_target, p_request_key, p_entry_id, (v_match ->> 'card_variant_id')::uuid,
          (v_match ->> 'wish_language_id')::uuid, (v_match ->> 'copy_language_id')::uuid, v_match ->> 'copy_condition',
          'PENDING', v_now, v_now + interval '14 days')
  returning id into v_id;

  insert into public.network_notification (recipient_id, kind, request_id)
  values (v_target, 'REQUEST_RECEIVED', v_id)
  on conflict on constraint uq_network_notification_event do nothing;

  return jsonb_build_object('status', 'SENT', 'request_id', v_id);
end
$fn$;

create function public.network_request_accept_core(p_viewer uuid, p_request_id uuid)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid    uuid := p_viewer;
  v_now    timestamptz;
  v_low    uuid;
  v_high   uuid;
  v_conn   uuid;
  v_status jsonb;
  r        public.network_connection_request%rowtype;
begin
  if v_uid is null or p_request_id is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  select least(q.requester_id, q.recipient_id), greatest(q.requester_id, q.recipient_id) into v_low, v_high
    from public.network_connection_request q where q.id = p_request_id and q.recipient_id = v_uid;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03a-pair:' || v_low::text || ':' || v_high::text, 0));
  select * into r from public.network_connection_request q where q.id = p_request_id and q.recipient_id = v_uid for update;
  v_now := pg_catalog.clock_timestamp();

  -- Idempotente: aceitar de novo devolve a mesma conexão.
  if r.status = 'ACCEPTED' then
    select n.id into v_conn from public.network_connection n where n.request_id = r.id;
    return jsonb_build_object('status', 'ACCEPTED', 'connection_id', v_conn);
  end if;
  -- Pendência efetiva (prazo, recusa, cancelamento, saída, pausa do solicitante, bloqueio).
  if public.network_request_status(r, v_uid) is distinct from 'PENDING' then
    return jsonb_build_object('status', 'NOT_PENDING');
  end if;
  -- Destinatário: ativo ou pausado (pendentes recebidas continuam respondíveis na pausa, D-14) e adulto.
  v_status := public.network_status_for(v_uid);
  if coalesce(v_status ->> 'status', '') not in ('ACTIVE', 'PAUSED')
     or not exists (select 1 from public.user_age_profile a
                     where a.user_id = v_uid
                       and public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date)) = 'ADULT') then
    return jsonb_build_object('status', 'NOT_ELIGIBLE');
  end if;
  -- Solicitante: ativo e adulto agora.
  if public.network_status_for(r.requester_id) ->> 'status' is distinct from 'ACTIVE'
     or not exists (select 1 from public.user_age_profile a
                     where a.user_id = r.requester_id
                       and public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date)) = 'ADULT') then
    return jsonb_build_object('status', 'UNAVAILABLE');
  end if;
  -- Disponibilidade revalidada no aceite (CI-03a-AUDIT-FIX-01): a carta em comum APRESENTADA na solicitação — mesma
  -- variante, mesmo idioma e mesma condição registrados no envio, do próprio destinatário, AVAILABLE (5419). Qualquer
  -- exemplar equivalente serve (não exige o mesmo physical_card). Sem ele, a solicitação termina como indisponível.
  if not exists (select 1
                   from public.physical_card pc
                   join public.trade_availability ta on ta.physical_card_id = pc.id and ta.state = 'AVAILABLE'
                   join public.inventory i on i.id = ta.inventory_id and i.id = pc.inventory_id
                  where pc.card_variant_id = r.card_variant_id
                    and i.owner_user_id = r.recipient_id
                    and pc.language_id = r.copy_language_id
                    and pc.condition_code = r.copy_condition) then
    update public.network_connection_request q set status = 'UNAVAILABLE', closed_at = v_now where q.id = r.id;
    return jsonb_build_object('status', 'UNAVAILABLE');
  end if;

  -- Conexões efetivamente encerradas por saída são materializadas antes de criar a nova.
  update public.network_connection n set ended_at = v_now, end_reason = 'LEFT'
   where n.user_low = v_low and n.user_high = v_high and n.ended_at is null
     and (public.network_request_left(v_low, n.created_at) or public.network_request_left(v_high, n.created_at));
  select n.id into v_conn from public.network_connection n
   where n.user_low = v_low and n.user_high = v_high and n.ended_at is null;
  if v_conn is null then
    insert into public.network_connection (user_low, user_high, request_id, created_at)
    values (v_low, v_high, r.id, v_now)
    returning id into v_conn;
  end if;

  update public.network_connection_request q
     set status = 'ACCEPTED', responded_at = v_now, closed_at = v_now
   where q.id = r.id;
  insert into public.network_notification (recipient_id, kind, request_id)
  values (r.requester_id, 'REQUEST_ACCEPTED', r.id)
  on conflict on constraint uq_network_notification_event do nothing;

  return jsonb_build_object('status', 'ACCEPTED', 'connection_id', v_conn);
end
$fn$;

-- ---------------------------------------------------------------- públicas: envio, aceite, recusa, cancelamento
create function public.send_my_connection_request(p_entry_id uuid, p_ref uuid, p_request_key uuid)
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
  -- Nova solicitação cria exposição nova: só com a descoberta aberta (CI03A-D04).
  if not public.network_discovery_open() then
    return jsonb_build_object('status', 'DISCOVERY_CLOSED');
  end if;
  return public.network_request_send_core(v_uid, p_entry_id, p_ref, p_request_key);
end
$fn$;

create function public.accept_my_connection_request(p_request_id uuid)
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
  -- Aceite cria exposição nova (conexão): só com a descoberta aberta (CI03A-D04). O prazo não congela.
  if not public.network_discovery_open() then
    return jsonb_build_object('status', 'DISCOVERY_CLOSED');
  end if;
  if p_request_id is null then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  return public.network_request_accept_core(v_uid, p_request_id);
end
$fn$;

-- Recusa silenciosa: efeito imediato para o destinatário; nada muda para o solicitante até o prazo.
create function public.refuse_my_connection_request(p_request_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid  uuid := auth.uid();
  v_low  uuid;
  v_high uuid;
  r      public.network_connection_request%rowtype;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if public.network_connection_suspended() then
    return jsonb_build_object('status', 'SUSPENDED');
  end if;
  select least(q.requester_id, q.recipient_id), greatest(q.requester_id, q.recipient_id) into v_low, v_high
    from public.network_connection_request q where q.id = p_request_id and q.recipient_id = v_uid;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03a-pair:' || v_low::text || ':' || v_high::text, 0));
  select * into r from public.network_connection_request q where q.id = p_request_id and q.recipient_id = v_uid for update;
  if r.status = 'REFUSED' then
    return jsonb_build_object('status', 'REFUSED');
  end if;
  if public.network_request_status(r, v_uid) is distinct from 'PENDING' then
    return jsonb_build_object('status', 'NOT_PENDING');
  end if;
  update public.network_connection_request q
     set status = 'REFUSED', responded_at = pg_catalog.clock_timestamp()
   where q.id = r.id;
  return jsonb_build_object('status', 'REFUSED');
end
$fn$;

create function public.cancel_my_connection_request(p_request_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid  uuid := auth.uid();
  v_low  uuid;
  v_high uuid;
  r      public.network_connection_request%rowtype;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if public.network_connection_suspended() then
    return jsonb_build_object('status', 'SUSPENDED');
  end if;
  select least(q.requester_id, q.recipient_id), greatest(q.requester_id, q.recipient_id) into v_low, v_high
    from public.network_connection_request q where q.id = p_request_id and q.requester_id = v_uid;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03a-pair:' || v_low::text || ':' || v_high::text, 0));
  select * into r from public.network_connection_request q where q.id = p_request_id and q.requester_id = v_uid for update;
  if r.status = 'CANCELLED' then
    return jsonb_build_object('status', 'CANCELLED');
  end if;
  -- Pendente ou recusada (o solicitante não distingue): cancelável até o prazo.
  if public.network_request_status(r, v_uid) is distinct from 'AWAITING' then
    return jsonb_build_object('status', 'NOT_PENDING');
  end if;
  update public.network_connection_request q
     set status = 'CANCELLED', responded_at = null, closed_at = pg_catalog.clock_timestamp()
   where q.id = r.id;
  return jsonb_build_object('status', 'CANCELLED');
end
$fn$;

-- ---------------------------------------------------------------- públicas: leituras próprias
create function public.list_my_connection_requests(p_box text, p_limit integer default 30, p_offset integer default 0)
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
  if public.network_connection_suspended() then
    return jsonb_build_object('status', 'SUSPENDED');
  end if;
  if p_box is null or p_box not in ('RECEIVED', 'SENT') or p_limit is null or p_offset is null
     or p_limit not between 1 and 50 or p_offset not between 0 and 10000 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  -- Histórico privado (CI03A-D04): só para quem tem participação (ativa, pausada ou em preparação) — não depende da
  -- descoberta aberta. Quem saiu não lê: a saída cancela pendentes e encerra conexões.
  if not exists (select 1 from public.network_participation p where p.user_id = v_uid and p.status <> 'LEFT') then
    return jsonb_build_object('status', 'NOT_PARTICIPANT');
  end if;

  with mine as (
    select q.*, public.network_request_status(q, v_uid) as shown
      from public.network_connection_request q
     where (p_box = 'SENT' and q.requester_id = v_uid) or (p_box = 'RECEIVED' and q.recipient_id = v_uid)
  ),
  -- Faixa de proximidade antes do aceite (§5.2, D-26): só para Recebidas; conjunto canônico de elegíveis (5422) lido uma
  -- vez; a faixa sai só quando o município do SOLICITANTE tem k >= 5 elegíveis — a mesma condição em que o núcleo da 5422
  -- exibe a faixa (nível município). Município, região, UF, bairro e distância nunca saem.
  elig as materialized (
    select e.user_id, e.municipality_code from public.network_eligible_participants() e where p_box = 'RECEIVED'
  ),
  n_mun as (
    select el.municipality_code, count(*) as n from elig el group by el.municipality_code
  ),
  visible as (
    select m.*,
           case m.shown
             when 'AWAITING' then null
             when 'PENDING' then null
             when 'NO_RESPONSE' then m.expires_at
             when 'EXPIRED' then m.expires_at
             when 'ACCEPTED' then m.responded_at
             when 'REFUSED' then m.responded_at
             else coalesce(m.closed_at, m.expires_at)
           end as ended
      from mine m
     where m.shown is not null
  ),
  page as (
    select v.* from visible v
     where v.ended is null or v.ended > pg_catalog.clock_timestamp() - interval '30 days'
     order by v.created_at desc, v.id
     limit p_limit + 1 offset p_offset
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'request_id', pg.id,
           'status', pg.shown,
           'created_at', pg.created_at,
           'expires_at', pg.expires_at,
           'counterpart_nickname',
             case when pg.shown = 'UNAVAILABLE' then null
                  else (select p.nickname from public.network_participation p
                         where p.user_id = case when p_box = 'SENT' then pg.recipient_id else pg.requester_id end) end,
           'area', case when p_box = 'RECEIVED' and pg.shown = 'PENDING' then jsonb_build_object('level', 'WITHIN_REACH') end,
           'proximity_band',
             case when p_box = 'RECEIVED' and pg.shown = 'PENDING' then (
               select public.network_distance_band(public.network_distance_classify(
                        lm.municipality_code, pm.latitude, pm.longitude, pm.area_km2,
                        lo.municipality_code, po.latitude, po.longitude, po.area_km2))
                 from public.collector_location lm
                 join elig eo on eo.user_id = pg.requester_id
                 join public.collector_location lo on lo.user_id = eo.user_id
                 join n_mun nm on nm.municipality_code = lo.municipality_code and nm.n >= 5
                 left join public.geo_br_municipality_point pm on pm.municipality_code = lm.municipality_code
                 left join public.geo_br_municipality_point po on po.municipality_code = lo.municipality_code
                where lm.user_id = v_uid) end,
           'card', public.network_request_card(pg.card_variant_id, pg.copy_language_id, pg.copy_condition),
           'connection_id', case when pg.shown = 'ACCEPTED' then (select n.id from public.network_connection n where n.request_id = pg.id) end,
           'can_accept', p_box = 'RECEIVED' and pg.shown = 'PENDING',
           'can_refuse', p_box = 'RECEIVED' and pg.shown = 'PENDING',
           'can_cancel', p_box = 'SENT' and pg.shown = 'AWAITING')
           order by pg.created_at desc, pg.id), '[]'::jsonb), count(*)
    into v_rows, v_n
    from page pg;

  if v_n > p_limit then
    v_rows := v_rows - p_limit;
  end if;
  return jsonb_build_object('status', 'OK', 'box', p_box, 'requests', v_rows, 'has_more', v_n > p_limit,
                            'discovery_open', public.network_discovery_open());
end
$fn$;

create function public.list_my_connections(p_limit integer default 30, p_offset integer default 0)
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
  if public.network_connection_suspended() then
    return jsonb_build_object('status', 'SUSPENDED');
  end if;
  if p_limit is null or p_offset is null or p_limit not between 1 and 50 or p_offset not between 0 and 10000 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if not exists (select 1 from public.network_participation p where p.user_id = v_uid and p.status <> 'LEFT') then
    return jsonb_build_object('status', 'NOT_PARTICIPANT');
  end if;

  with mine as (
    select n.id, n.created_at, n.request_id,
           case when n.user_low = v_uid then n.user_high else n.user_low end as other
      from public.network_connection n
     where (n.user_low = v_uid or n.user_high = v_uid) and n.ended_at is null
  ),
  active as (
    select m.* from mine m
     where not public.network_request_left(v_uid, m.created_at)
       and not public.network_request_left(m.other, m.created_at)
       and not public.network_opportunity_blocked(v_uid, m.other)
       and not public.network_opportunity_blocked(m.other, v_uid)
  ),
  page as (
    select a.* from active a order by a.created_at desc, a.id limit p_limit + 1 offset p_offset
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'connection_id', pg.id,
           'connected_at', pg.created_at,
           'counterpart_nickname', (select p.nickname from public.network_participation p where p.user_id = pg.other),
           'card', (select public.network_request_card(q.card_variant_id, q.copy_language_id, q.copy_condition)
                      from public.network_connection_request q where q.id = pg.request_id))
           order by pg.created_at desc, pg.id), '[]'::jsonb), count(*)
    into v_rows, v_n
    from page pg;

  if v_n > p_limit then
    v_rows := v_rows - p_limit;
  end if;
  return jsonb_build_object('status', 'OK', 'connections', v_rows, 'has_more', v_n > p_limit);
end
$fn$;

-- Central mínima: N1/N2 visíveis enquanto a solicitação é visível para o titular (30 dias após o fim); "acionável"
-- = N1 com a solicitação pendente, N2 com a conexão ativa. Não lidas = só as acionáveis.
create function public.list_my_network_notifications(p_limit integer default 20)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid    uuid := auth.uid();
  v_items  jsonb;
  v_unread integer;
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
    select nt.id, nt.kind, nt.created_at, nt.read_at, q.id as request_id, q.requester_id, q.recipient_id,
           q.card_variant_id, q.copy_language_id, q.copy_condition, q.responded_at, q.expires_at,
           public.network_request_status(q, v_uid) as shown,
           (select n.id from public.network_connection n
             where n.request_id = q.id and n.ended_at is null
               and not public.network_request_left(n.user_low, n.created_at)
               and not public.network_request_left(n.user_high, n.created_at)) as connection_id
      from public.network_notification nt
      join public.network_connection_request q on q.id = nt.request_id
     where nt.recipient_id = v_uid
  ),
  visible as (
    select m.*,
           case when m.kind = 'REQUEST_RECEIVED' then m.shown = 'PENDING'
                else m.shown = 'ACCEPTED' and m.connection_id is not null end as actionable
      from mine m
     where (m.kind = 'REQUEST_RECEIVED' and m.recipient_id = v_uid and m.shown is not null
            and (m.shown = 'PENDING'
                 or coalesce(case m.shown when 'EXPIRED' then m.expires_at else m.responded_at end, m.created_at)
                    > pg_catalog.clock_timestamp() - interval '30 days'))
        or (m.kind = 'REQUEST_ACCEPTED' and m.requester_id = v_uid and m.shown = 'ACCEPTED'
            and m.responded_at > pg_catalog.clock_timestamp() - interval '30 days')
  ),
  page as (
    select s.* from visible s order by s.created_at desc, s.id limit p_limit
  )
  select (select coalesce(jsonb_agg(jsonb_build_object(
                   'notification_id', pg.id,
                   'kind', pg.kind,
                   'created_at', pg.created_at,
                   'read', pg.read_at is not null,
                   'actionable', pg.actionable,
                   'request_id', pg.request_id,
                   'connection_id', case when pg.kind = 'REQUEST_ACCEPTED' then pg.connection_id end,
                   'counterpart_nickname', (select p.nickname from public.network_participation p
                                             where p.user_id = case when pg.kind = 'REQUEST_RECEIVED' then pg.requester_id else pg.recipient_id end),
                   'card', public.network_request_card(pg.card_variant_id, pg.copy_language_id, pg.copy_condition))
                   order by pg.created_at desc, pg.id), '[]'::jsonb)
            from page pg),
         (select count(*)::integer from visible s where s.read_at is null and s.actionable)
    into v_items, v_unread;

  return jsonb_build_object('status', 'OK', 'unread', v_unread, 'items', v_items);
end
$fn$;

-- Marca como lidas (todas, ou as indicadas). Só o estado de leitura muda; a solicitação não.
create function public.mark_my_network_notifications_read(p_ids uuid[] default null)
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
  if p_ids is not null and cardinality(p_ids) > 100 then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  update public.network_notification nt
     set read_at = pg_catalog.clock_timestamp()
   where nt.recipient_id = v_uid and nt.read_at is null
     and (p_ids is null or nt.id = any (p_ids));
  get diagnostics v_n = row_count;
  return jsonb_build_object('status', 'OK', 'updated', v_n);
end
$fn$;

comment on function public.send_my_connection_request(uuid, uuid, uuid) is
  'CI-03a (5424): envia solicitação a partir de uma correspondência válida (5423); D-10; idempotente pela chave; DISCOVERY_CLOSED com a Rede fechada.';
comment on function public.accept_my_connection_request(uuid) is
  'CI-03a (5424): aceita (transacional, idempotente; revalida prazo, elegibilidade, bloqueio e disponibilidade); cria a conexão e N2.';
comment on function public.refuse_my_connection_request(uuid) is
  'CI-03a (5424): recusa silenciosa (o solicitante vê aguardando até o prazo e sem resposta depois).';
comment on function public.cancel_my_connection_request(uuid) is
  'CI-03a (5424): o solicitante cancela uma solicitação aguardando resposta.';
comment on function public.list_my_connection_requests(text, integer, integer) is
  'CI-03a (5424): Recebidas/Enviadas do próprio titular; histórico privado também com a descoberta fechada.';
comment on function public.list_my_connections(integer, integer) is
  'CI-03a (5424): conexões ativas do próprio titular (sem conversa até a CI-03b).';
comment on function public.list_my_network_notifications(integer) is
  'CI-03a (5424): Central mínima (N1, N2) do próprio titular, composta na leitura.';
comment on function public.mark_my_network_notifications_read(uuid[]) is
  'CI-03a (5424): marca notificações do próprio titular como lidas.';

-- ---------------------------------------------------------------- privilégios
revoke all on function public.network_connection_suspended() from public;
revoke all on function public.network_connection_suspended() from anon;
revoke all on function public.network_connection_suspended() from authenticated;
revoke all on function public.network_request_left(uuid, timestamptz) from public;
revoke all on function public.network_request_left(uuid, timestamptz) from anon;
revoke all on function public.network_request_left(uuid, timestamptz) from authenticated;
revoke all on function public.network_request_match(uuid, uuid, uuid) from public;
revoke all on function public.network_request_match(uuid, uuid, uuid) from anon;
revoke all on function public.network_request_match(uuid, uuid, uuid) from authenticated;
revoke all on function public.network_request_status(public.network_connection_request, uuid) from public;
revoke all on function public.network_request_status(public.network_connection_request, uuid) from anon;
revoke all on function public.network_request_status(public.network_connection_request, uuid) from authenticated;
revoke all on function public.network_request_card(uuid, uuid, text) from public;
revoke all on function public.network_request_card(uuid, uuid, text) from anon;
revoke all on function public.network_request_card(uuid, uuid, text) from authenticated;
revoke all on function public.network_request_purge() from public;
revoke all on function public.network_request_purge() from anon;
revoke all on function public.network_request_purge() from authenticated;
revoke all on function public.network_request_send_core(uuid, uuid, uuid, uuid) from public;
revoke all on function public.network_request_send_core(uuid, uuid, uuid, uuid) from anon;
revoke all on function public.network_request_send_core(uuid, uuid, uuid, uuid) from authenticated;
revoke all on function public.network_request_accept_core(uuid, uuid) from public;
revoke all on function public.network_request_accept_core(uuid, uuid) from anon;
revoke all on function public.network_request_accept_core(uuid, uuid) from authenticated;
revoke all on function public.send_my_connection_request(uuid, uuid, uuid) from public;
revoke all on function public.send_my_connection_request(uuid, uuid, uuid) from anon;
revoke all on function public.accept_my_connection_request(uuid) from public;
revoke all on function public.accept_my_connection_request(uuid) from anon;
revoke all on function public.refuse_my_connection_request(uuid) from public;
revoke all on function public.refuse_my_connection_request(uuid) from anon;
revoke all on function public.cancel_my_connection_request(uuid) from public;
revoke all on function public.cancel_my_connection_request(uuid) from anon;
revoke all on function public.list_my_connection_requests(text, integer, integer) from public;
revoke all on function public.list_my_connection_requests(text, integer, integer) from anon;
revoke all on function public.list_my_connections(integer, integer) from public;
revoke all on function public.list_my_connections(integer, integer) from anon;
revoke all on function public.list_my_network_notifications(integer) from public;
revoke all on function public.list_my_network_notifications(integer) from anon;
revoke all on function public.mark_my_network_notifications_read(uuid[]) from public;
revoke all on function public.mark_my_network_notifications_read(uuid[]) from anon;
grant execute on function public.send_my_connection_request(uuid, uuid, uuid) to authenticated;
grant execute on function public.accept_my_connection_request(uuid) to authenticated;
grant execute on function public.refuse_my_connection_request(uuid) to authenticated;
grant execute on function public.cancel_my_connection_request(uuid) to authenticated;
grant execute on function public.list_my_connection_requests(text, integer, integer) to authenticated;
grant execute on function public.list_my_connections(integer, integer) to authenticated;
grant execute on function public.list_my_network_notifications(integer) to authenticated;
grant execute on function public.mark_my_network_notifications_read(uuid[]) to authenticated;

-- ---------------------------------------------------------------- agendamento da retenção (03h25 UTC, diário)
select cron.schedule(
  'network-requests-daily-purge',
  '25 3 * * *',
  $cron$ set statement_timeout = '5min'; select public.network_request_purge(); $cron$
) is not null as agendado;

do $post$
begin
  if not exists (select 1 from cron.job j
                  where j.jobname = 'network-requests-daily-purge' and j.schedule = '25 3 * * *' and j.active
                    and j.username = current_user
                    and j.command = ' set statement_timeout = ''5min''; select public.network_request_purge(); ') then
    raise exception 'POSTCHECK 5424: agendamento da retenção ausente ou diferente';
  end if;
end
$post$;

commit;
