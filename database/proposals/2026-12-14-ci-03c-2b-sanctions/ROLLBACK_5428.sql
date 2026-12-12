/*
ROLLBACK da 5428 — SÓ PARA A JANELA SEM DADOS: admissível apenas enquanto não existe nenhum revisor, decisão, evento,
recurso, pedido de retorno, aviso, preservação ou auditoria da 5428, nem caso encerrado com ação. Com dados, RECUSA e
nada muda: a recuperação passa a ser por correção progressiva (nova migration), porque restaurar os corpos homologados
e apagar as tabelas desfaria sanções vigentes, recursos em andamento e a trilha administrativa.
Na janela sem dados: restaura os 13 corpos HOMOLOGADOS substituídos (cópias canônicas 5409/5422/5426/5427, byte a
byte), as restrições originais do encerramento de caso e do motivo de consentimento, remove o agendamento, as 32 funções novas e as nove tabelas.
Gerado por build_ci03c2b.py (não editar). Só com autorização expressa (CI03C2B_ROLLBACK_MANIFEST.txt, depois da guarda).
*/
begin;

set local lock_timeout = '5s';

-- Trava antes de conferir: nenhuma decisão, recurso ou concessão nova entra entre a conferência e as remoções.
lock table public.network_reviewer, public.network_decision, public.network_decision_event, public.network_appeal, public.network_return_request, public.network_moderation_notice, public.network_evidence_hold, public.network_sanction_audit, public.network_case, public.network_consent_event in share row exclusive mode;

do $pre$
begin
  if to_regclass('public.network_rule') is null or to_regclass('public.network_reviewer') is null or to_regclass('public.network_decision') is null or to_regclass('public.network_decision_event') is null or to_regclass('public.network_appeal') is null or to_regclass('public.network_return_request') is null or to_regclass('public.network_moderation_notice') is null or to_regclass('public.network_evidence_hold') is null or to_regclass('public.network_sanction_audit') is null or to_regclass('public.network_business_holiday') is null
     or to_regprocedure('public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)') is null then
    raise exception 'ROLLBACK 5428: 5428 ausente ou incompleta — nada a desfazer';
  end if;
  -- Proteção das pessoas afetadas e da trilha: com qualquer dado, o rollback destrutivo é RECUSADO.
  if not (not exists (select 1 from public.network_reviewer) and not exists (select 1 from public.network_decision) and not exists (select 1 from public.network_decision_event) and not exists (select 1 from public.network_appeal) and not exists (select 1 from public.network_return_request) and not exists (select 1 from public.network_moderation_notice) and not exists (select 1 from public.network_evidence_hold) and not exists (select 1 from public.network_sanction_audit) and not exists (select 1 from public.network_case c where c.close_reason = 'ACTION') and not exists (select 1 from public.network_consent_event e where e.reason = 'MODERATION')) then
    raise exception 'ROLLBACK 5428 RECUSADO: existem decisões, recursos, avisos, revisores, preservações ou auditoria — usar correção progressiva (nova migration)';
  end if;
end
$pre$;

select cron.unschedule('network-sanctions-daily-purge');

create or replace function public.network_status_for(p_uid uuid)
returns jsonb
language plpgsql
stable
set search_path = ''
as $fn$
declare
  r           public.network_participation%rowtype;
  v_email     boolean;
  v_postal    text;
  v_has_loc   boolean;
  v_published text[];
  v_granted   text[];
  v_missing   text[];
begin
  select u.email_confirmed_at is not null into v_email from auth.users u where u.id = p_uid;
  select l.postal_code_status into v_postal from public.collector_location l where l.user_id = p_uid;
  v_has_loc := found;
  select * into r from public.network_participation p where p.user_id = p_uid;
  v_published := array(select d.purpose from public.network_consent_document d where d.status = 'PUBLISHED' order by d.purpose);
  v_granted := array(select c.purpose
                       from public.network_consent c
                       join public.network_consent_document d
                         on d.purpose = c.purpose and d.version = c.version and d.status = 'PUBLISHED'
                      where c.user_id = p_uid
                      order by c.purpose);
  v_missing := public.network_missing_requirements(coalesce(v_email, false), v_has_loc, r.nickname, r.reach, v_published, v_granted);
  return jsonb_build_object(
    'status',            public.network_derived_status(r.status, v_missing),
    'persisted_status',  r.status,
    'nickname',          r.nickname,
    'reach',             r.reach,
    'effective_reach',   case when r.reach is null then null
                              else public.network_effective_reach(r.reach, v_postal, 'SHOW_NEIGHBORHOOD' = any (v_granted)) end,
    'eligible',          cardinality(v_missing) = 0,
    'missing',           to_jsonb(v_missing),
    'documents',         coalesce((select jsonb_object_agg(d.purpose, d.version)
                                     from public.network_consent_document d where d.status = 'PUBLISHED'), '{}'::jsonb),
    'consents',          coalesce((select jsonb_object_agg(c.purpose, jsonb_build_object(
                                            'version', c.version,
                                            'granted_at', c.granted_at,
                                            'current', c.purpose = any (v_granted)))
                                     from public.network_consent c where c.user_id = p_uid), '{}'::jsonb),
    'email_confirmed',   coalesce(v_email, false),
    'has_location',      v_has_loc,
    'postal_code_status', v_postal,
    'nickname_change_available_at', case when r.status in ('ACTIVE', 'PAUSED') and r.nickname_changed_at is not null
                                         then r.nickname_changed_at + interval '30 days' end,
    'activated_at',      r.activated_at,
    'paused_at',         r.paused_at,
    'left_at',           r.left_at,
    'discovery_open',    public.network_discovery_open()
  );
end
$fn$;

create or replace function public.network_eligible_participants()
returns table (
  user_id               uuid,
  nickname              text,
  reach_effective       text,
  municipality_code     integer,
  federative_unit_code  smallint,
  immediate_region_code integer,
  neighborhood_key      text,
  neighborhood_capable  boolean
)
language sql
stable
set search_path = ''
as $fn$
  with docs as (
    select d.purpose, d.version from public.network_consent_document d where d.status = 'PUBLISHED'
  ),
  req as (
    select count(*) filter (where docs.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3 as ok
      from docs
  )
  select p.user_id,
         p.nickname,
         public.network_effective_reach(
           p.reach, l.postal_code_status,
           exists (select 1 from public.network_consent c join docs d on d.purpose = c.purpose and d.version = c.version
                    where c.user_id = p.user_id and c.purpose = 'SHOW_NEIGHBORHOOD')),
         l.municipality_code,
         l.federative_unit_code,
         m.immediate_region_code,
         lower(l.neighborhood),
         l.postal_code_status = 'CONFIRMED'
           and exists (select 1 from public.network_consent c join docs d on d.purpose = c.purpose and d.version = c.version
                        where c.user_id = p.user_id and c.purpose = 'SHOW_NEIGHBORHOOD')
    from public.network_participation p
    join auth.users u on u.id = p.user_id and u.email_confirmed_at is not null
    join public.collector_location l on l.user_id = p.user_id
    join public.geo_br_municipality m on m.code = l.municipality_code
    join public.user_age_profile a on a.user_id = p.user_id
   where p.status = 'ACTIVE'
     and btrim(p.nickname) <> ''
     and p.reach is not null
     and (select req.ok from req)
     and public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date)) = 'ADULT'
     and (select count(*) from public.network_consent c join docs d on d.purpose = c.purpose and d.version = c.version
           where c.user_id = p.user_id and c.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3
$fn$;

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

create or replace function public.network_report_purge()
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

create or replace function public.moderation_whoami()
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

create or replace function public.moderation_list_cases(p_status text default 'ACTIVE', p_limit integer default 50, p_offset integer default 0)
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

create or replace function public.moderation_get_case(p_case uuid, p_justification text)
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

create or replace function public.moderation_start_review(p_case uuid, p_justification text)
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

create or replace function public.moderation_set_priority(p_case uuid, p_priority text, p_justification text)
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

create or replace function public.moderation_get_evidence(p_case uuid, p_report uuid, p_justification text)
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

create or replace function public.moderation_reveal_reporter(p_case uuid, p_report uuid, p_justification text)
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

create or replace function public.moderation_add_note(p_case uuid, p_note text)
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

create or replace function public.moderation_close_case(p_case uuid, p_justification text)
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

alter table public.network_case drop constraint chk_network_case_closed;
alter table public.network_case add constraint chk_network_case_closed check ((status = 'CLOSED') = (closed_at is not null)
                                            and (status = 'CLOSED') = (close_reason is not null)
                                            and (close_reason is null or close_reason in ('NO_ACTION', 'EXPIRED')));
alter table public.network_consent_event drop constraint chk_network_consent_event_reason;
alter table public.network_consent_event add constraint chk_network_consent_event_reason check (reason in ('USER', 'LEAVE'));

drop table public.network_sanction_audit;
drop table public.network_evidence_hold;
drop table public.network_moderation_notice;
drop table public.network_return_request;
drop table public.network_appeal;
drop table public.network_decision_event;
drop table public.network_decision;
drop table public.network_reviewer;
drop table public.network_rule;
drop table public.network_business_holiday;
drop function public.moderation_decision_options(uuid);
drop function public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid);
drop function public.moderation_list_reviews();
drop function public.moderation_review_precaution(uuid, text, text);
drop function public.moderation_review_appeal(uuid, text, text, text, text);
drop function public.moderation_review_return(uuid, text, text, text);
drop function public.moderation_hold_evidence(uuid, text, text, integer);
drop function public.moderation_release_evidence_hold(uuid, text);
drop function public.moderation_sanction_indicators();
drop function public.admin_grant_appeal_reviewer(uuid, text);
drop function public.admin_revoke_appeal_reviewer(uuid, text);
drop function public.list_my_moderation_decisions();
drop function public.file_my_appeal(uuid, text);
drop function public.request_my_return(uuid, text);
drop function public.mark_my_moderation_notices_read(uuid[]);
drop function public.network_append_only_guard();
drop function public.network_decision_end(uuid);
drop function public.network_decision_kind(uuid);
drop function public.network_restriction_info(uuid);
drop function public.network_restriction_active(uuid);
drop function public.network_moderation_conflict(uuid, uuid);
drop function public.network_reviewer_eligible(uuid, uuid, uuid);
drop function public.network_review_access(uuid, uuid);
drop function public.network_case_preserved(uuid, timestamptz);
drop function public.network_sanction_notify(uuid, uuid, text);
drop function public.network_sanction_log(uuid, uuid, uuid, uuid, text, text);
drop function public.network_decision_lift_precautions(uuid, uuid, text);
drop function public.network_sanction_purge();
drop function public.network_business_due(timestamptz, integer);
drop function public.network_public_text_issue(uuid, text);
drop function public.network_text_norm(text);
drop function public.network_terminate_participation(uuid);

commit;
