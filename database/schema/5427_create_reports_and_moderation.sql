/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5427_create_reports_and_moderation.sql — CI-03c-2a: denúncias, evidências, casos e moderação controlada
Versão......: 1.0 (2026-12-13, CI-03c-2a-IMPLEMENTATION-01; PROPOSTA, NÃO EXECUTADA)
Depende de..: 1050 (admin_user), 5409, 5422 v1.1, 5424 v1.1, 5425 v1.1 e 5426 (homologadas no LIVE).
              NÃO altera nenhuma função, tabela ou permissão existente (nenhuma substituição).
Decisões....: CI-03c-2a D1–D13 e Q1–Q7 (proprietário, 2026-12-13). Sanções, cautelares, suspensão individual,
              encerramento compulsório e recursos pertencem à CI-03c-2b — nada disso existe aqui.
Objetos.....:
  tabelas privadas (RLS ligada, nenhuma política, nenhum privilégio):
    network_moderator            papel de moderação, separado de admin_user (D7); identificação excepcional à parte
    network_moderator_event      auditoria de concessões e revogações (só inclusão)
    network_case                 caso por denunciado (agrupa, não funde, D6)
    network_report               denúncia: categoria, texto opcional, estado e histórico próprios (D6)
    network_report_evidence      cópia da mensagem denunciada e de até 5 anteriores, por PAPEL (sem identidade) (D3)
    network_case_note            anotações administrativas proporcionais (D12)
    network_moderation_access    auditoria de toda consulta de conteúdo e de toda ação de moderação (só inclusão) (D8)
  internas (sem EXECUTE para anon/authenticated):
    network_report_priority · network_is_moderator · network_report_create · network_moderation_log ·
    network_report_purge
  públicas (SECURITY DEFINER, search_path vazio, só authenticated; nenhuma recebe ou devolve id de usuário,
  salvo as duas de administração, que recebem o id do alvo como já faz a área administrativa existente):
    colecionador:  report_collector · report_message · list_my_reports
    moderador:     moderation_whoami · moderation_list_cases · moderation_get_case · moderation_start_review ·
                   moderation_set_priority · moderation_get_evidence · moderation_reveal_reporter ·
                   moderation_add_note · moderation_close_case · moderation_indicators
    administração: admin_grant_network_moderator · admin_revoke_network_moderator
Evidência...: capturada no servidor, na mesma transação da denúncia; separada das mensagens; sem FK para mensagens,
              conversas ou contas — nada a destrói por cascata além do próprio caso na retenção (D3, D4).
Identidades.: denunciante e denunciado com FK ON DELETE SET NULL (a exclusão da conta não expõe nem destrói nada);
              o moderador vê "Denunciante N"; identificação só com autorização adicional, justificativa e registro (D5).
Retenção....: evidências e o caso inteiro: 180 dias depois do encerramento (D9). Regra transitória (sem decisões da
              CI-03c-2b): caso sem encerramento expira sem efeito 365 dias depois da última denúncia e entra nos 180
              dias. Registros de acesso e de papel: 24 meses (transitório, consolidado na CI-03c-2b). Purga diária
              ('network-reports-daily-purge', 04h15 UTC).
Antiabuso...: idempotência pela chave; uma denúncia por mensagem e por denunciante; uma denúncia de colecionador
              aberta por par; até 10 denúncias por 24 h nas categorias comuns; teto geral de 30 por 24 h; acima dele, uma
              denúncia grave ainda é recebida quando é contra pessoa ainda não denunciada como grave pelo mesmo
              denunciante nas 24 h (situação nova), até o teto absoluto de 50 por 24 h (D10, AUDIT-CORRECTION-01).
              Nenhuma sanção automática.
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if to_regclass('public.admin_user') is null or to_regclass('public.network_message') is null
     or to_regclass('public.network_block') is null or to_regclass('public.network_opportunity_reveal') is null
     or to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)') is null then
    raise exception 'PRECHECK 5427: fundação 1050/5422/5424/5425/5426 ausente';
  end if;
  if to_regclass('public.network_report') is not null or to_regclass('public.network_case') is not null
     or to_regclass('public.network_moderator') is not null
     or exists (select 1 from cron.job j where j.jobname = 'network-reports-daily-purge') then
    raise exception 'PRECHECK 5427: já aplicada';
  end if;
  if public.network_discovery_open() or public.network_conversations_open() then
    raise exception 'PRECHECK 5427: descoberta ou conversas abertas — RECUSAR';
  end if;
end
$pre$;

-- ---------------------------------------------------------------- tabelas privadas
create table public.network_moderator (
  user_id                uuid        not null,
  can_identify_reporters boolean     not null default false,
  granted_by             uuid        null,
  granted_at             timestamptz not null default clock_timestamp(),
  constraint pk_network_moderator primary key (user_id),
  constraint fk_network_moderator_user foreign key (user_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_network_moderator_granted_by foreign key (granted_by)
    references auth.users (id) on update restrict on delete set null
);

create table public.network_moderator_event (
  id          bigint      generated always as identity,
  subject_id  uuid        null,
  actor_id    uuid        null,
  action      text        not null,
  reason      text        not null,
  created_at  timestamptz not null default clock_timestamp(),
  constraint pk_network_moderator_event primary key (id),
  constraint fk_network_moderator_event_subject foreign key (subject_id)
    references auth.users (id) on update restrict on delete set null,
  constraint fk_network_moderator_event_actor foreign key (actor_id)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_network_moderator_event_action check (action in ('GRANT', 'REVOKE')),
  constraint chk_network_moderator_event_reason check (char_length(btrim(reason)) between 10 and 500)
);
create index ix_network_moderator_event_created on public.network_moderator_event (created_at);

create table public.network_case (
  id                uuid        not null default gen_random_uuid(),
  reported_id       uuid        null,
  status            text        not null default 'OPEN',
  priority          text        not null,
  priority_manual   boolean     not null default false,
  created_at        timestamptz not null default clock_timestamp(),
  last_report_at    timestamptz not null default clock_timestamp(),
  review_started_at timestamptz null,
  closed_at         timestamptz null,
  close_reason      text        null,
  constraint pk_network_case primary key (id),
  constraint fk_network_case_reported foreign key (reported_id)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_network_case_status check (status in ('OPEN', 'IN_REVIEW', 'CLOSED')),
  constraint chk_network_case_priority check (priority in ('CRITICAL', 'HIGH', 'NORMAL')),
  constraint chk_network_case_closed check ((status = 'CLOSED') = (closed_at is not null)
                                            and (status = 'CLOSED') = (close_reason is not null)
                                            and (close_reason is null or close_reason in ('NO_ACTION', 'EXPIRED')))
);
-- Um caso aberto por denunciado (agrupa denúncias de denunciantes diferentes sem fundi-las).
create unique index uq_network_case_open_reported on public.network_case (reported_id)
  where status <> 'CLOSED' and reported_id is not null;
create index ix_network_case_queue on public.network_case (status, priority, last_report_at);
create index ix_network_case_closed on public.network_case (closed_at) where closed_at is not null;

create table public.network_report (
  id               uuid        not null default gen_random_uuid(),
  case_id          uuid        not null,
  reporter_id      uuid        null,
  reported_id      uuid        null,
  report_key       uuid        not null,
  target_kind      text        not null,
  context_kind     text        not null,
  category         text        not null,
  details          text        null,
  message_id       uuid        null,
  conversation_id  uuid        null,
  context_snapshot jsonb       not null,
  status           text        not null default 'RECEIVED',
  created_at       timestamptz not null default clock_timestamp(),
  updated_at       timestamptz not null default clock_timestamp(),
  constraint pk_network_report primary key (id),
  constraint fk_network_report_case foreign key (case_id)
    references public.network_case (id) on update restrict on delete cascade,
  constraint fk_network_report_reporter foreign key (reporter_id)
    references auth.users (id) on update restrict on delete set null,
  constraint fk_network_report_reported foreign key (reported_id)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_network_report_target check (target_kind in ('MESSAGE', 'COLLECTOR')
                                              and (target_kind = 'MESSAGE') = (message_id is not null)),
  constraint chk_network_report_context check (context_kind in ('MESSAGE', 'CONNECTION', 'REQUEST', 'OPPORTUNITY')
                                               and (context_kind = 'MESSAGE') = (target_kind = 'MESSAGE')),
  constraint chk_network_report_category check (category in ('HARASSMENT', 'FRAUD', 'OFFENSIVE', 'SPAM',
                                                             'PERSONAL_DATA', 'OTHER')),
  constraint chk_network_report_details check (details is null or char_length(btrim(details)) between 1 and 500),
  constraint chk_network_report_status check (status in ('RECEIVED', 'IN_REVIEW', 'CONCLUDED')),
  constraint chk_network_report_self check (reporter_id is null or reported_id is null or reporter_id <> reported_id)
);
create unique index uq_network_report_key on public.network_report (reporter_id, report_key) where reporter_id is not null;
create unique index uq_network_report_message on public.network_report (reporter_id, message_id)
  where reporter_id is not null and message_id is not null;
create unique index uq_network_report_collector_open on public.network_report (reporter_id, reported_id)
  where target_kind = 'COLLECTOR' and status <> 'CONCLUDED' and reporter_id is not null and reported_id is not null;
create index ix_network_report_case on public.network_report (case_id, created_at);
create index ix_network_report_reporter on public.network_report (reporter_id, created_at desc);
create index ix_network_report_reported on public.network_report (reported_id);

create table public.network_report_evidence (
  report_id         uuid        not null,
  ordinal           smallint    not null,
  source_message_id uuid        not null,
  author_role       text        not null,
  body              text        not null,
  sent_at           timestamptz not null,
  constraint pk_network_report_evidence primary key (report_id, ordinal),
  constraint fk_network_report_evidence_report foreign key (report_id)
    references public.network_report (id) on update restrict on delete cascade,
  constraint chk_network_report_evidence_ordinal check (ordinal between 0 and 5),
  constraint chk_network_report_evidence_role check (author_role in ('REPORTER', 'REPORTED'))
);

create table public.network_case_note (
  id           uuid        not null default gen_random_uuid(),
  case_id      uuid        not null,
  moderator_id uuid        null,
  note         text        not null,
  created_at   timestamptz not null default clock_timestamp(),
  constraint pk_network_case_note primary key (id),
  constraint fk_network_case_note_case foreign key (case_id)
    references public.network_case (id) on update restrict on delete cascade,
  constraint fk_network_case_note_moderator foreign key (moderator_id)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_network_case_note_text check (char_length(btrim(note)) between 1 and 2000)
);
create index ix_network_case_note_case on public.network_case_note (case_id, created_at);

-- Auditoria: sem FK para o caso (sobrevive à purga do caso); a justificativa nunca contém conteúdo copiado.
create table public.network_moderation_access (
  id            bigint      generated always as identity,
  moderator_id  uuid        null,
  case_id       uuid        not null,
  report_id     uuid        null,
  kind          text        not null,
  justification text        not null,
  created_at    timestamptz not null default clock_timestamp(),
  constraint pk_network_moderation_access primary key (id),
  constraint fk_network_moderation_access_moderator foreign key (moderator_id)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_network_moderation_access_kind check (kind in ('CASE_VIEW', 'EVIDENCE', 'REPORTER_IDENTITY', 'REVIEW_START',
                                                               'PRIORITY', 'NOTE', 'CLOSE')),
  constraint chk_network_moderation_access_justification check (char_length(btrim(justification)) between 10 and 500)
);
create index ix_network_moderation_access_created on public.network_moderation_access (created_at);
create index ix_network_moderation_access_case on public.network_moderation_access (case_id);

comment on table public.network_moderator is
  'CI-03c-2a (5427): moderadores da Rede (separado de admin_user). Privada; concessão só por administrador, nunca a si mesmo.';
comment on table public.network_case is
  'CI-03c-2a (5427): caso por denunciado; agrupa denúncias sem fundi-las. Retenção: 180 dias depois do encerramento.';
comment on table public.network_report is
  'CI-03c-2a (5427): denúncia (colecionador ou mensagem). Privada; identidade do denunciante nunca sai para o denunciado.';
comment on table public.network_report_evidence is
  'CI-03c-2a (5427): cópia da mensagem denunciada e de até 5 anteriores, por papel; acesso só por consulta auditada.';
comment on table public.network_moderation_access is
  'CI-03c-2a (5427): auditoria das consultas e ações de moderação. Só inclusão; nenhuma função altera ou apaga (salvo a purga).';

alter table public.network_moderator enable row level security;
alter table public.network_moderator_event enable row level security;
alter table public.network_case enable row level security;
alter table public.network_report enable row level security;
alter table public.network_report_evidence enable row level security;
alter table public.network_case_note enable row level security;
alter table public.network_moderation_access enable row level security;
revoke all on table public.network_moderator from public;
revoke all on table public.network_moderator from anon;
revoke all on table public.network_moderator from authenticated;
revoke all on table public.network_moderator_event from public;
revoke all on table public.network_moderator_event from anon;
revoke all on table public.network_moderator_event from authenticated;
revoke all on table public.network_case from public;
revoke all on table public.network_case from anon;
revoke all on table public.network_case from authenticated;
revoke all on table public.network_report from public;
revoke all on table public.network_report from anon;
revoke all on table public.network_report from authenticated;
revoke all on table public.network_report_evidence from public;
revoke all on table public.network_report_evidence from anon;
revoke all on table public.network_report_evidence from authenticated;
revoke all on table public.network_case_note from public;
revoke all on table public.network_case_note from anon;
revoke all on table public.network_case_note from authenticated;
revoke all on table public.network_moderation_access from public;
revoke all on table public.network_moderation_access from anon;
revoke all on table public.network_moderation_access from authenticated;

-- ---------------------------------------------------------------- internas
-- Prioridade inicial pela categoria (D13): graves → HIGH; demais → NORMAL. CRITICAL só por decisão do moderador.
create function public.network_report_priority(p_category text)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case when p_category in ('HARASSMENT', 'FRAUD', 'PERSONAL_DATA') then 'HIGH' else 'NORMAL' end
$fn$;

create function public.network_is_moderator(p_user uuid)
returns boolean
language sql
stable
set search_path = ''
as $fn$
  select p_user is not null and exists (select 1 from public.network_moderator m where m.user_id = p_user)
$fn$;

-- Cria (ou devolve) a denúncia e a liga ao caso aberto do denunciado. Idempotente; antiabuso proporcional (D10).
-- Devolve {status, report_id, created}. Nunca devolve nada sobre o denunciado.
create function public.network_report_create(p_reporter uuid, p_reported uuid, p_target text, p_context text,
                                             p_category text, p_details text, p_key uuid, p_message_id uuid,
                                             p_conversation_id uuid, p_snapshot jsonb)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  c_common constant integer := 10;  -- D10: categorias comuns por 24 h
  c_flood  constant integer := 30;  -- D10: teto geral (todas as categorias) por 24 h
  c_hard   constant integer := 50;  -- D10: teto absoluto por 24 h (disponibilidade); nenhuma exceção o ultrapassa
  v_now    timestamptz;
  v_total  bigint;
  v_common bigint;
  v_id     uuid;
  v_case   uuid;
  v_prio   text;
begin
  if p_reporter is null or p_reported is null or p_key is null or p_snapshot is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2-report:' || p_reporter::text, 0));

  -- Reenvio acidental: a mesma chave devolve a mesma denúncia.
  select r.id into v_id from public.network_report r where r.reporter_id = p_reporter and r.report_key = p_key;
  if found then
    return jsonb_build_object('status', 'RECEIVED', 'report_id', v_id, 'created', false);
  end if;
  -- Duplicada: a mesma mensagem, ou o mesmo colecionador com denúncia ainda aberta, devolve a existente (sem erro).
  if p_target = 'MESSAGE' then
    select r.id into v_id from public.network_report r where r.reporter_id = p_reporter and r.message_id = p_message_id;
  else
    select r.id into v_id from public.network_report r
     where r.reporter_id = p_reporter and r.reported_id = p_reported and r.target_kind = 'COLLECTOR' and r.status <> 'CONCLUDED';
  end if;
  if found then
    return jsonb_build_object('status', 'RECEIVED', 'report_id', v_id, 'created', false);
  end if;

  -- Limites (D10), contados só sobre as denúncias do próprio denunciante nas últimas 24 h, sob a trava dele:
  --   comum: até c_common nas categorias comuns e só enquanto o total estiver abaixo de c_flood;
  --   grave: livre do limite comum; abaixo de c_flood, recebida; a partir de c_flood, recebida só como situação nova
  --          (pessoa sem denúncia grave deste denunciante nas 24 h);
  --   nenhuma categoria passa de c_hard. Excedente = LIMIT, a mesma resposta para todos, sem efeito sobre a conta.
  v_now := pg_catalog.clock_timestamp();
  v_prio := public.network_report_priority(p_category);
  select count(*), count(*) filter (where public.network_report_priority(r.category) = 'NORMAL')
    into v_total, v_common
    from public.network_report r
   where r.reporter_id = p_reporter and r.created_at > v_now - interval '24 hours';
  if v_total >= c_hard then
    return jsonb_build_object('status', 'LIMIT');
  end if;
  if v_prio = 'NORMAL' then
    if v_common >= c_common or v_total >= c_flood then
      return jsonb_build_object('status', 'LIMIT');
    end if;
  elsif v_total >= c_flood
        and exists (select 1 from public.network_report r
                     where r.reporter_id = p_reporter and r.reported_id = p_reported
                       and r.created_at > v_now - interval '24 hours'
                       and public.network_report_priority(r.category) = 'HIGH') then
    return jsonb_build_object('status', 'LIMIT');
  end if;

  -- Caso aberto do denunciado (um por vez), sob trava do denunciado.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2-case:' || p_reported::text, 0));
  select c.id into v_case from public.network_case c where c.reported_id = p_reported and c.status <> 'CLOSED';
  if v_case is null then
    insert into public.network_case (reported_id, priority, created_at, last_report_at)
    values (p_reported, v_prio, v_now, v_now)
    returning id into v_case;
  else
    -- Prioridade sobe com a gravidade, nunca desce sozinha; manual do moderador prevalece.
    update public.network_case c
       set last_report_at = v_now,
           priority = case when c.priority_manual or c.priority = 'CRITICAL' or c.priority = v_prio then c.priority
                           when v_prio = 'HIGH' then 'HIGH' else c.priority end
     where c.id = v_case;
  end if;

  insert into public.network_report (case_id, reporter_id, reported_id, report_key, target_kind, context_kind, category,
                                     details, message_id, conversation_id, context_snapshot, created_at, updated_at)
  values (v_case, p_reporter, p_reported, p_key, p_target, p_context, p_category,
          nullif(btrim(coalesce(p_details, '')), ''), p_message_id, p_conversation_id, p_snapshot, v_now, v_now)
  returning id into v_id;
  return jsonb_build_object('status', 'RECEIVED', 'report_id', v_id, 'created', true);
end
$fn$;

-- Registro de auditoria (só inclusão).
create function public.network_moderation_log(p_moderator uuid, p_case uuid, p_report uuid, p_kind text, p_justification text)
returns void
language sql
volatile
set search_path = ''
as $fn$
  insert into public.network_moderation_access (moderator_id, case_id, report_id, kind, justification)
  values (p_moderator, p_case, p_report, p_kind, btrim(p_justification))
$fn$;

-- Retenção (D9): (1) caso sem encerramento há 365 dias da última denúncia expira sem efeito; (2) caso encerrado há
-- mais de 180 dias sai inteiro (denúncias, evidências e anotações em cascata); (3) auditoria e eventos de papel com
-- mais de 24 meses saem (transitório; consolidado na CI-03c-2b).
create function public.network_report_purge()
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_now     timestamptz := pg_catalog.clock_timestamp();
  v_expired integer;
  v_cases   integer;
  v_access  integer;
  v_events  integer;
begin
  update public.network_case c
     set status = 'CLOSED', closed_at = v_now, close_reason = 'EXPIRED'
   where c.status <> 'CLOSED' and c.last_report_at < v_now - interval '365 days';
  get diagnostics v_expired = row_count;
  update public.network_report r
     set status = 'CONCLUDED', updated_at = v_now
   where r.status <> 'CONCLUDED'
     and r.case_id in (select c.id from public.network_case c where c.status = 'CLOSED');
  delete from public.network_case c where c.status = 'CLOSED' and c.closed_at < v_now - interval '180 days';
  get diagnostics v_cases = row_count;
  delete from public.network_moderation_access a where a.created_at < v_now - interval '24 months';
  get diagnostics v_access = row_count;
  delete from public.network_moderator_event e where e.created_at < v_now - interval '24 months';
  get diagnostics v_events = row_count;
  return jsonb_build_object('cases_expired', v_expired, 'cases_deleted', v_cases, 'access_deleted', v_access,
                            'role_events_deleted', v_events);
end
$fn$;

-- ---------------------------------------------------------------- públicas do colecionador
-- Denunciar um colecionador a partir do que a tela já tem (conexão/conversa, solicitação ou oportunidade revelada).
-- Só referências do próprio denunciante; a resposta não depende de bloqueios, pausa ou saída (D2, D10).
create function public.report_collector(p_context text, p_ref uuid, p_category text, p_details text, p_report_key uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid      uuid := auth.uid();
  v_other    uuid;
  v_since    timestamptz;
  v_card     jsonb;
  v_found    boolean := false;
  q          public.network_connection_request%rowtype;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_context is null or p_context not in ('CONNECTION', 'REQUEST', 'OPPORTUNITY') or p_ref is null or p_report_key is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  if p_category is null or p_category not in ('HARASSMENT', 'FRAUD', 'OFFENSIVE', 'SPAM', 'PERSONAL_DATA', 'OTHER')
     or (p_details is not null and char_length(btrim(p_details)) > 500) then
    return jsonb_build_object('status', 'INVALID');
  end if;

  if p_context = 'CONNECTION' then
    select case when n.user_low = v_uid then n.user_high else n.user_low end, n.created_at, true,
           (select jsonb_build_object('variant_id', r.card_variant_id, 'language_id', r.copy_language_id, 'condition', r.copy_condition)
              from public.network_connection_request r where r.id = n.request_id)
      into v_other, v_since, v_found, v_card
      from public.network_connection n where n.id = p_ref and v_uid in (n.user_low, n.user_high);
    if not coalesce(v_found, false) then
      select case when x.user_low = v_uid then x.user_high else x.user_low end, x.created_at into v_other, v_since
        from public.network_conversation x where x.connection_key = p_ref and v_uid in (x.user_low, x.user_high);
    end if;
  elsif p_context = 'REQUEST' then
    select * into q from public.network_connection_request r where r.id = p_ref and v_uid in (r.requester_id, r.recipient_id);
    if found then
      v_other := case when q.requester_id = v_uid then q.recipient_id else q.requester_id end;
      v_since := q.created_at;
      v_card := jsonb_build_object('variant_id', q.card_variant_id, 'language_id', q.copy_language_id, 'condition', q.copy_condition);
    end if;
  else
    select x.owner_id, x.first_revealed_at, jsonb_build_object('variant_id', x.card_variant_id) into v_other, v_since, v_card
      from public.network_opportunity_reveal x where x.viewer_id = v_uid and x.ref = p_ref;
  end if;

  if v_other is null or v_other = v_uid then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  -- Metadados mínimos do contexto (D3): relação, desde quando, carta em comum e o apelido da Rede no momento.
  return public.network_report_create(v_uid, v_other, 'COLLECTOR', p_context, p_category, p_details, p_report_key, null, null,
    jsonb_build_object('relation', p_context, 'since', v_since, 'card', v_card,
                       'nickname', (select p.nickname from public.network_participation p where p.user_id = v_other)))
    - 'created';
end
$fn$;

-- Denunciar uma mensagem RECEBIDA numa conversa que o denunciante pode ler agora (inclusive quem bloqueou, nos 30
-- dias de leitura). A evidência é copiada aqui, na mesma transação: a mensagem e até 5 anteriores visíveis a ele.
create function public.report_message(p_connection_id uuid, p_message_id uuid, p_category text, p_details text, p_report_key uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid    uuid := auth.uid();
  v_hidden timestamptz;
  v_res    jsonb;
  r        record;
  m        public.network_message%rowtype;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_connection_id is null or p_message_id is null or p_report_key is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  if p_category is null or p_category not in ('HARASSMENT', 'FRAUD', 'OFFENSIVE', 'SPAM', 'PERSONAL_DATA', 'OTHER')
     or (p_details is not null and char_length(btrim(p_details)) > 500) then
    return jsonb_build_object('status', 'INVALID');
  end if;

  -- As permissões de leitura vigentes decidem (5425/5426): sem leitura, sem denúncia de mensagem.
  select * into r from public.network_conversation_view(p_connection_id, null, v_uid);
  if not found or not r.readable or r.conversation_id is null or r.other_id is null then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  select mm.hidden_before into v_hidden from public.network_conversation_member mm
   where mm.conversation_id = r.conversation_id and mm.user_id = v_uid;
  select * into m from public.network_message x
   where x.id = p_message_id and x.conversation_id = r.conversation_id
     and x.created_at > coalesce(v_hidden, '-infinity'::timestamptz)
     and x.created_at > pg_catalog.clock_timestamp() - interval '12 months';
  -- Inexistente, oculta para o denunciante, fora da janela ou escrita por ele mesmo: a mesma resposta.
  if not found or m.author_side = r.viewer_side then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;

  v_res := public.network_report_create(v_uid, r.other_id, 'MESSAGE', 'MESSAGE', p_category, p_details, p_report_key,
             m.id, r.conversation_id,
             jsonb_build_object('relation', 'CONVERSATION', 'conversation_state', r.conv_state,
                                'nickname', (select p.nickname from public.network_participation p where p.user_id = r.other_id)));
  if (v_res ->> 'created')::boolean then
    insert into public.network_report_evidence (report_id, ordinal, source_message_id, author_role, body, sent_at)
    select (v_res ->> 'report_id')::uuid, ev.ord::smallint, ev.id,
           case when ev.author_side = r.viewer_side then 'REPORTER' else 'REPORTED' end, ev.body, ev.created_at
      from (
        select x.id, x.author_side, x.body, x.created_at,
               row_number() over (order by x.created_at desc, x.id desc) - 1 as ord
          from public.network_message x
         where x.conversation_id = r.conversation_id
           and x.created_at > coalesce(v_hidden, '-infinity'::timestamptz)
           and x.created_at > pg_catalog.clock_timestamp() - interval '12 months'
           and (x.created_at, x.id) <= (m.created_at, m.id)
      ) ev
     where ev.ord <= 5;
  end if;
  return v_res - 'created';
end
$fn$;

-- Acompanhamento das próprias denúncias (D11): sem identidades, sem conteúdo de outras denúncias, sem medidas.
create function public.list_my_reports(p_limit integer default 30, p_offset integer default 0)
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
  if p_limit is null or p_offset is null or p_limit not between 1 and 50 or p_offset not between 0 and 10000 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  with page as (
    select r.id, r.target_kind, r.category, r.status, r.created_at, r.updated_at from public.network_report r
     where r.reporter_id = v_uid
     order by r.created_at desc, r.id limit p_limit + 1 offset p_offset
  )
  select coalesce(jsonb_agg(jsonb_build_object('report_id', pg.id, 'target', pg.target_kind, 'category', pg.category,
                                               'status', pg.status, 'created_at', pg.created_at, 'updated_at', pg.updated_at)
                            order by pg.created_at desc, pg.id), '[]'::jsonb), count(*)
    into v_rows, v_n from page pg;
  if v_n > p_limit then
    v_rows := v_rows - p_limit;
  end if;
  return jsonb_build_object('status', 'OK', 'reports', v_rows, 'has_more', v_n > p_limit);
end
$fn$;

-- ---------------------------------------------------------------- públicas do moderador
create function public.moderation_whoami()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  m     public.network_moderator%rowtype;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  select * into m from public.network_moderator x where x.user_id = v_uid;
  return jsonb_build_object('is_moderator', found, 'can_identify_reporters', coalesce(m.can_identify_reporters, false));
end
$fn$;

-- Fila (D8): só metadados — caso opaco, categorias, prioridade, datas, contagens e estado. Nenhum texto.
create function public.moderation_list_cases(p_status text default 'ACTIVE', p_limit integer default 50, p_offset integer default 0)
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
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_status is null or p_status not in ('ACTIVE', 'CLOSED') or p_limit is null or p_offset is null
     or p_limit not between 1 and 100 or p_offset not between 0 and 10000 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  with page as (
    select c.* from public.network_case c
     where (p_status = 'ACTIVE' and c.status <> 'CLOSED') or (p_status = 'CLOSED' and c.status = 'CLOSED')
     order by case c.priority when 'CRITICAL' then 0 when 'HIGH' then 1 else 2 end, c.last_report_at, c.id
     limit p_limit + 1 offset p_offset
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'case_id', pg.id, 'status', pg.status, 'priority', pg.priority,
           'categories', (select jsonb_agg(distinct r.category) from public.network_report r where r.case_id = pg.id),
           'reports', (select count(*) from public.network_report r where r.case_id = pg.id),
           'independent_reporters', (select count(distinct coalesce(r.reporter_id::text, r.id::text)) from public.network_report r where r.case_id = pg.id),
           'created_at', pg.created_at, 'last_report_at', pg.last_report_at,
           'review_started_at', pg.review_started_at, 'closed_at', pg.closed_at)
           order by case pg.priority when 'CRITICAL' then 0 when 'HIGH' then 1 else 2 end, pg.last_report_at, pg.id), '[]'::jsonb),
         count(*)
    into v_rows, v_n from page pg;
  if v_n > p_limit then
    v_rows := v_rows - p_limit;
  end if;
  return jsonb_build_object('status', 'OK', 'cases', v_rows, 'has_more', v_n > p_limit);
end
$fn$;

-- Detalhe do caso (com justificativa registrada): denúncias com "Denunciante N", categorias, textos complementares
-- e anotações. Sem evidências (consulta própria) e sem identidade de denunciante.
create function public.moderation_get_case(p_case uuid, p_justification text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  c     public.network_case%rowtype;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  select * into c from public.network_case x where x.id = p_case;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform public.network_moderation_log(v_uid, c.id, null, 'CASE_VIEW', p_justification);
  return jsonb_build_object(
    'status', 'OK',
    'case', jsonb_build_object('case_id', c.id, 'status', c.status, 'priority', c.priority, 'created_at', c.created_at,
                               'last_report_at', c.last_report_at, 'review_started_at', c.review_started_at,
                               'closed_at', c.closed_at, 'close_reason', c.close_reason,
                               'reported_account_active', c.reported_id is not null,
                               'reported_nickname', (select r.context_snapshot ->> 'nickname' from public.network_report r
                                                      where r.case_id = c.id order by r.created_at desc limit 1)),
    'reports', (select coalesce(jsonb_agg(jsonb_build_object(
                  'report_id', x.id, 'reporter_alias', 'Denunciante ' || x.alias, 'target', x.target_kind,
                  'context', x.context_kind, 'category', x.category, 'details', x.details, 'status', x.status,
                  'created_at', x.created_at, 'evidence_items', (select count(*) from public.network_report_evidence e where e.report_id = x.id))
                  order by x.created_at, x.id), '[]'::jsonb)
                  from (select y.*, dense_rank() over (order by y.first_at, y.rk) as alias
                          from (select r.*, coalesce(r.reporter_id::text, r.id::text) as rk,
                                       min(r.created_at) over (partition by coalesce(r.reporter_id::text, r.id::text)) as first_at
                                  from public.network_report r where r.case_id = c.id) y) x),
    'notes', (select coalesce(jsonb_agg(jsonb_build_object('created_at', n.created_at, 'note', n.note, 'mine', n.moderator_id = v_uid)
                                        order by n.created_at), '[]'::jsonb)
                from public.network_case_note n where n.case_id = c.id));
end
$fn$;

create function public.moderation_start_review(p_case uuid, p_justification text)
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
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  update public.network_case c set status = 'IN_REVIEW', review_started_at = coalesce(c.review_started_at, v_now)
   where c.id = p_case and c.status = 'OPEN';
  if not found then
    return jsonb_build_object('status', case when exists (select 1 from public.network_case c where c.id = p_case and c.status = 'IN_REVIEW')
                                             then 'IN_REVIEW' else 'NOT_FOUND' end);
  end if;
  update public.network_report r set status = 'IN_REVIEW', updated_at = v_now where r.case_id = p_case and r.status = 'RECEIVED';
  perform public.network_moderation_log(v_uid, p_case, null, 'REVIEW_START', p_justification);
  return jsonb_build_object('status', 'IN_REVIEW');
end
$fn$;

create function public.moderation_set_priority(p_case uuid, p_priority text, p_justification text)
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
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  if p_priority is null or p_priority not in ('CRITICAL', 'HIGH', 'NORMAL') then
    return jsonb_build_object('status', 'INVALID');
  end if;
  update public.network_case c set priority = p_priority, priority_manual = true where c.id = p_case and c.status <> 'CLOSED';
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform public.network_moderation_log(v_uid, p_case, null, 'PRIORITY', p_justification);
  return jsonb_build_object('status', 'OK', 'priority', p_priority);
end
$fn$;

-- Evidências de UMA denúncia de UM caso em apuração (D8): justificativa obrigatória e registro antes do retorno;
-- denúncia de outro caso → NOT_FOUND (sem acesso por manipulação de referências).
create function public.moderation_get_evidence(p_case uuid, p_report uuid, p_justification text)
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
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  if not exists (select 1 from public.network_report r join public.network_case c on c.id = r.case_id
                  where r.id = p_report and r.case_id = p_case and c.status = 'IN_REVIEW') then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform public.network_moderation_log(v_uid, p_case, p_report, 'EVIDENCE', p_justification);
  return jsonb_build_object(
    'status', 'OK',
    'context', (select r.context_snapshot from public.network_report r where r.id = p_report),
    'messages', (select coalesce(jsonb_agg(jsonb_build_object('position', e.ordinal, 'author', e.author_role,
                                                              'body', e.body, 'sent_at', e.sent_at)
                                           order by e.ordinal desc), '[]'::jsonb)
                   from public.network_report_evidence e where e.report_id = p_report));
end
$fn$;

-- Identificação EXCEPCIONAL do denunciante (D5, D8): só moderador com autorização adicional, caso em apuração,
-- justificativa registrada. Devolve o apelido da Rede (nunca o id da conta) e o volume recente de denúncias dele.
create function public.moderation_reveal_reporter(p_case uuid, p_report uuid, p_justification text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_rep uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not exists (select 1 from public.network_moderator m where m.user_id = v_uid and m.can_identify_reporters) then
    return jsonb_build_object('status', 'NOT_AUTHORIZED');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  select r.reporter_id into v_rep from public.network_report r join public.network_case c on c.id = r.case_id
   where r.id = p_report and r.case_id = p_case and c.status = 'IN_REVIEW';
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform public.network_moderation_log(v_uid, p_case, p_report, 'REPORTER_IDENTITY', p_justification);
  return jsonb_build_object(
    'status', 'OK',
    'reporter_nickname', (select p.nickname from public.network_participation p where p.user_id = v_rep),
    'account_active', v_rep is not null,
    'reports_last_90_days', (select count(*) from public.network_report r2
                              where v_rep is not null and r2.reporter_id = v_rep and r2.created_at > pg_catalog.clock_timestamp() - interval '90 days'));
end
$fn$;

create function public.moderation_add_note(p_case uuid, p_note text)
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
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_note is null or char_length(btrim(p_note)) not between 1 and 2000 then
    return jsonb_build_object('status', 'INVALID');
  end if;
  if not exists (select 1 from public.network_case c where c.id = p_case and c.status <> 'CLOSED') then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  insert into public.network_case_note (case_id, moderator_id, note) values (p_case, v_uid, btrim(p_note));
  perform public.network_moderation_log(v_uid, p_case, null, 'NOTE', 'Anotação administrativa registrada no caso');
  return jsonb_build_object('status', 'OK');
end
$fn$;

-- Encerramento SEM AÇÃO (D12): arquiva o caso sem nenhum efeito sobre denunciado ou denunciantes (não é decisão
-- sobre culpa; não mexe em participação, bloqueios, conexões ou conversas) e inicia os 180 dias de retenção.
create function public.moderation_close_case(p_case uuid, p_justification text)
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
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  update public.network_case c set status = 'CLOSED', closed_at = v_now, close_reason = 'NO_ACTION'
   where c.id = p_case and c.status <> 'CLOSED';
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  update public.network_report r set status = 'CONCLUDED', updated_at = v_now where r.case_id = p_case;
  perform public.network_moderation_log(v_uid, p_case, null, 'CLOSE', p_justification);
  return jsonb_build_object('status', 'CLOSED');
end
$fn$;

-- Indicadores agregados (D13): nenhuma identidade, nenhum conteúdo.
create function public.moderation_indicators()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_now timestamptz := pg_catalog.clock_timestamp();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  return jsonb_build_object(
    'status', 'OK',
    'reports_30d', (select count(*) from public.network_report r where r.created_at > v_now - interval '30 days'),
    'open_by_priority', (select coalesce(jsonb_object_agg(x.priority, x.n), '{}'::jsonb)
                           from (select c.priority, count(*) as n from public.network_case c where c.status <> 'CLOSED' group by c.priority) x),
    'in_review', (select count(*) from public.network_case c where c.status = 'IN_REVIEW'),
    'oldest_open_hours', (select floor(extract(epoch from v_now - min(c.created_at)) / 3600)
                            from public.network_case c where c.status = 'OPEN'),
    'avg_hours_to_review_90d', (select round((avg(extract(epoch from c.review_started_at - c.created_at)) / 3600)::numeric, 1)
                                  from public.network_case c where c.review_started_at > v_now - interval '90 days'),
    'avg_hours_to_close_90d', (select round((avg(extract(epoch from c.closed_at - c.created_at)) / 3600)::numeric, 1)
                                 from public.network_case c where c.closed_at > v_now - interval '90 days'),
    'exceptional_accesses_30d', (select count(*) from public.network_moderation_access a
                                  where a.kind in ('EVIDENCE', 'REPORTER_IDENTITY') and a.created_at > v_now - interval '30 days'));
end
$fn$;

-- ---------------------------------------------------------------- públicas de administração (D7)
-- Só um ADMINISTRADOR concede ou revoga, nunca a si mesmo; ser administrador não torna ninguém moderador.
create function public.admin_grant_network_moderator(p_user uuid, p_can_identify boolean, p_reason text)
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
  if not exists (select 1 from public.admin_user a where a.id = v_uid) then
    return jsonb_build_object('status', 'NOT_ADMIN');
  end if;
  if p_reason is null or char_length(btrim(p_reason)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  if p_user is null or p_can_identify is null or not exists (select 1 from auth.users u where u.id = p_user) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if p_user = v_uid then
    return jsonb_build_object('status', 'SELF_GRANT_FORBIDDEN');
  end if;
  insert into public.network_moderator as m (user_id, can_identify_reporters, granted_by)
  values (p_user, p_can_identify, v_uid)
  on conflict on constraint pk_network_moderator
  do update set can_identify_reporters = excluded.can_identify_reporters, granted_by = excluded.granted_by,
                granted_at = pg_catalog.clock_timestamp();
  insert into public.network_moderator_event (subject_id, actor_id, action, reason) values (p_user, v_uid, 'GRANT', btrim(p_reason));
  return jsonb_build_object('status', 'GRANTED');
end
$fn$;

create function public.admin_revoke_network_moderator(p_user uuid, p_reason text)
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
  if not exists (select 1 from public.admin_user a where a.id = v_uid) then
    return jsonb_build_object('status', 'NOT_ADMIN');
  end if;
  if p_reason is null or char_length(btrim(p_reason)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  delete from public.network_moderator m where m.user_id = p_user;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  insert into public.network_moderator_event (subject_id, actor_id, action, reason) values (p_user, v_uid, 'REVOKE', btrim(p_reason));
  return jsonb_build_object('status', 'REVOKED');
end
$fn$;

comment on function public.report_collector(text, uuid, text, text, uuid) is
  'CI-03c-2a (5427): denunciar um colecionador (conexão/conversa, solicitação ou oportunidade); idempotente; sem efeito sobre bloqueios.';
comment on function public.report_message(uuid, uuid, text, text, uuid) is
  'CI-03c-2a (5427): denunciar mensagem recebida legível; copia a mensagem e até 5 anteriores visíveis ao denunciante.';
comment on function public.moderation_get_evidence(uuid, uuid, text) is
  'CI-03c-2a (5427): evidências de uma denúncia de um caso em apuração; justificativa obrigatória e auditada.';

-- ---------------------------------------------------------------- privilégios
revoke all on function public.network_report_priority(text) from public;
revoke all on function public.network_report_priority(text) from anon;
revoke all on function public.network_report_priority(text) from authenticated;
revoke all on function public.network_is_moderator(uuid) from public;
revoke all on function public.network_is_moderator(uuid) from anon;
revoke all on function public.network_is_moderator(uuid) from authenticated;
revoke all on function public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb) from public;
revoke all on function public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb) from anon;
revoke all on function public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb) from authenticated;
revoke all on function public.network_moderation_log(uuid, uuid, uuid, text, text) from public;
revoke all on function public.network_moderation_log(uuid, uuid, uuid, text, text) from anon;
revoke all on function public.network_moderation_log(uuid, uuid, uuid, text, text) from authenticated;
revoke all on function public.network_report_purge() from public;
revoke all on function public.network_report_purge() from anon;
revoke all on function public.network_report_purge() from authenticated;
revoke all on function public.report_collector(text, uuid, text, text, uuid) from public;
revoke all on function public.report_collector(text, uuid, text, text, uuid) from anon;
revoke all on function public.report_message(uuid, uuid, text, text, uuid) from public;
revoke all on function public.report_message(uuid, uuid, text, text, uuid) from anon;
revoke all on function public.list_my_reports(integer, integer) from public;
revoke all on function public.list_my_reports(integer, integer) from anon;
revoke all on function public.moderation_whoami() from public;
revoke all on function public.moderation_whoami() from anon;
revoke all on function public.moderation_list_cases(text, integer, integer) from public;
revoke all on function public.moderation_list_cases(text, integer, integer) from anon;
revoke all on function public.moderation_get_case(uuid, text) from public;
revoke all on function public.moderation_get_case(uuid, text) from anon;
revoke all on function public.moderation_start_review(uuid, text) from public;
revoke all on function public.moderation_start_review(uuid, text) from anon;
revoke all on function public.moderation_set_priority(uuid, text, text) from public;
revoke all on function public.moderation_set_priority(uuid, text, text) from anon;
revoke all on function public.moderation_get_evidence(uuid, uuid, text) from public;
revoke all on function public.moderation_get_evidence(uuid, uuid, text) from anon;
revoke all on function public.moderation_reveal_reporter(uuid, uuid, text) from public;
revoke all on function public.moderation_reveal_reporter(uuid, uuid, text) from anon;
revoke all on function public.moderation_add_note(uuid, text) from public;
revoke all on function public.moderation_add_note(uuid, text) from anon;
revoke all on function public.moderation_close_case(uuid, text) from public;
revoke all on function public.moderation_close_case(uuid, text) from anon;
revoke all on function public.moderation_indicators() from public;
revoke all on function public.moderation_indicators() from anon;
revoke all on function public.admin_grant_network_moderator(uuid, boolean, text) from public;
revoke all on function public.admin_grant_network_moderator(uuid, boolean, text) from anon;
revoke all on function public.admin_revoke_network_moderator(uuid, text) from public;
revoke all on function public.admin_revoke_network_moderator(uuid, text) from anon;
grant execute on function public.report_collector(text, uuid, text, text, uuid) to authenticated;
grant execute on function public.report_message(uuid, uuid, text, text, uuid) to authenticated;
grant execute on function public.list_my_reports(integer, integer) to authenticated;
grant execute on function public.moderation_whoami() to authenticated;
grant execute on function public.moderation_list_cases(text, integer, integer) to authenticated;
grant execute on function public.moderation_get_case(uuid, text) to authenticated;
grant execute on function public.moderation_start_review(uuid, text) to authenticated;
grant execute on function public.moderation_set_priority(uuid, text, text) to authenticated;
grant execute on function public.moderation_get_evidence(uuid, uuid, text) to authenticated;
grant execute on function public.moderation_reveal_reporter(uuid, uuid, text) to authenticated;
grant execute on function public.moderation_add_note(uuid, text) to authenticated;
grant execute on function public.moderation_close_case(uuid, text) to authenticated;
grant execute on function public.moderation_indicators() to authenticated;
grant execute on function public.admin_grant_network_moderator(uuid, boolean, text) to authenticated;
grant execute on function public.admin_revoke_network_moderator(uuid, text) to authenticated;

-- ---------------------------------------------------------------- retenção (pg_cron)
select cron.schedule(
  'network-reports-daily-purge',
  '15 4 * * *',
  $cron$ set statement_timeout = '5min'; select public.network_report_purge(); $cron$
);

do $post$
begin
  if not exists (select 1 from cron.job j where j.jobname = 'network-reports-daily-purge' and j.schedule = '15 4 * * *') then
    raise exception 'POSTCHECK 5427: agendamento ausente';
  end if;
  -- Nenhuma concessão automática de moderação (D7).
  if exists (select 1 from public.network_moderator) then
    raise exception 'POSTCHECK 5427: moderador concedido pela migration';
  end if;
end
$post$;

commit;
