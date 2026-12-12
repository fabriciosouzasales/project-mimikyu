/*
5428 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c2b.py (não editar).
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o POST (as fundações que a 5428
não substitui não mudam; as treze substituídas são conferidas em 'corpos_homologados' aqui e em 'corpos_conferem' no POST).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', to_regclass('public.network_rule') is null and to_regclass('public.network_reviewer') is null and to_regclass('public.network_decision') is null and to_regclass('public.network_decision_event') is null and to_regclass('public.network_appeal') is null and to_regclass('public.network_return_request') is null and to_regclass('public.network_moderation_notice') is null and to_regclass('public.network_evidence_hold') is null and to_regclass('public.network_sanction_audit') is null and to_regclass('public.network_business_holiday') is null
    and to_regprocedure('public.network_append_only_guard()') is null
    and to_regprocedure('public.network_decision_end(uuid)') is null
    and to_regprocedure('public.network_decision_kind(uuid)') is null
    and to_regprocedure('public.network_restriction_info(uuid)') is null
    and to_regprocedure('public.network_restriction_active(uuid)') is null
    and to_regprocedure('public.network_moderation_conflict(uuid, uuid)') is null
    and to_regprocedure('public.network_reviewer_eligible(uuid, uuid, uuid)') is null
    and to_regprocedure('public.network_review_access(uuid, uuid)') is null
    and to_regprocedure('public.network_case_preserved(uuid, timestamptz)') is null
    and to_regprocedure('public.network_sanction_notify(uuid, uuid, text)') is null
    and to_regprocedure('public.network_sanction_log(uuid, uuid, uuid, uuid, text, text)') is null
    and to_regprocedure('public.network_decision_lift_precautions(uuid, uuid, text)') is null
    and to_regprocedure('public.network_sanction_purge()') is null
    and to_regprocedure('public.network_business_due(timestamptz, integer)') is null
    and to_regprocedure('public.network_public_text_issue(uuid, text)') is null
    and to_regprocedure('public.network_text_norm(text)') is null
    and to_regprocedure('public.network_terminate_participation(uuid)') is null
    and to_regprocedure('public.moderation_decision_options(uuid)') is null
    and to_regprocedure('public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)') is null
    and to_regprocedure('public.moderation_list_reviews()') is null
    and to_regprocedure('public.moderation_review_precaution(uuid, text, text)') is null
    and to_regprocedure('public.moderation_review_appeal(uuid, text, text, text, text)') is null
    and to_regprocedure('public.moderation_review_return(uuid, text, text, text)') is null
    and to_regprocedure('public.moderation_hold_evidence(uuid, text, text, integer)') is null
    and to_regprocedure('public.moderation_release_evidence_hold(uuid, text)') is null
    and to_regprocedure('public.moderation_sanction_indicators()') is null
    and to_regprocedure('public.admin_grant_appeal_reviewer(uuid, text)') is null
    and to_regprocedure('public.admin_revoke_appeal_reviewer(uuid, text)') is null
    and to_regprocedure('public.list_my_moderation_decisions()') is null
    and to_regprocedure('public.file_my_appeal(uuid, text)') is null
    and to_regprocedure('public.request_my_return(uuid, text)') is null
    and to_regprocedure('public.mark_my_moderation_notices_read(uuid[])') is null,
  'corpos_homologados', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_status_for(uuid)')) = '9cc82af806f368810421affe26d0c3c3'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_eligible_participants()')) = 'e7aa8db3fb1ced70d5e19cd6a1d1d5a0'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_status(public.network_connection_request, uuid)')) = 'ab60975293b2e030c96b87c4409433e4'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_purge()')) = 'ba6c69d810bf790af321e59735c17b95'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_whoami()')) = '2a47d7b9b1217b2d57995db4354daa5a'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_list_cases(text, integer, integer)')) = '9e589d17f7aec55eb2c0a2f0e19d14a6'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_case(uuid, text)')) = 'bbdd3c543ad8c9f651e966038609d096'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_start_review(uuid, text)')) = 'ea0068000b2278ecabc1736810b3babf'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_set_priority(uuid, text, text)')) = 'eac4f2b56818f2cb4a1195c172e062aa'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_evidence(uuid, uuid, text)')) = 'd687ea9876a83214f0f61954b2c77cc8'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_reveal_reporter(uuid, uuid, text)')) = '349ed4e3754aabe2e0aabf915fd6ad5e'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_add_note(uuid, text)')) = '4c70f1fe71a1656d91d81fc1a5f28412'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_close_case(uuid, text)')) = 'e2ec958e5ef764a4c86af42ca6b3f53b',
  'restricao_do_caso_homologada', (select pg_catalog.pg_get_constraintdef(k.oid) from pg_catalog.pg_constraint k where k.conname = 'chk_network_case_closed' and k.conrelid = 'public.network_case'::regclass) like '%''NO_ACTION''::text, ''EXPIRED''::text]%',
  'restricao_de_consentimento_homologada', (select pg_catalog.pg_get_constraintdef(k.oid) from pg_catalog.pg_constraint k where k.conname = 'chk_network_consent_event_reason' and k.conrelid = 'public.network_consent_event'::regclass) like '%''USER''::text, ''LEAVE''::text]%',
  'fundacao', to_regclass('public.network_case') is not null
    and to_regclass('public.network_report_evidence') is not null
    and to_regclass('public.network_block') is not null
    and to_regprocedure('public.network_apply(uuid, text)') is not null,
  'pg_cron_presente', to_regclass('cron.job') is not null,
  'sem_agendamento', not exists (select 1 from cron.job j where j.jobname = 'network-sanctions-daily-purge'),
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'conversas_fechadas', not coalesce(public.network_conversations_open(), true),
  'suspensao_global_desligada', not coalesce(public.network_connection_suspended(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'funcoes_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('is_admin', 'network_apply', 'network_derived_status', 'network_missing_requirements', 'get_my_network_status', 'network_discovery_open', 'network_conversations_open', 'network_connection_suspended', 'network_conversation_view', 'network_message_send_core', 'network_opportunity_core', 'network_trade_cards_core', 'network_request_accept_core', 'network_request_left', 'list_my_messages', 'list_my_connection_requests', 'list_my_network_notifications', 'block_my_collector', 'network_is_moderator', 'network_moderation_log', 'network_report_create', 'report_message', 'report_collector', 'list_my_reports', 'moderation_indicators', 'admin_grant_network_moderator', 'admin_revoke_network_moderator')), '')),
  'acl_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || coalesce(p.proacl::text, ''), ',' order by p.proname, p.proacl::text)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('is_admin', 'network_apply', 'network_derived_status', 'network_missing_requirements', 'get_my_network_status', 'network_discovery_open', 'network_conversations_open', 'network_connection_suspended', 'network_conversation_view', 'network_message_send_core', 'network_opportunity_core', 'network_trade_cards_core', 'network_request_accept_core', 'network_request_left', 'list_my_messages', 'list_my_connection_requests', 'list_my_network_notifications', 'block_my_collector', 'network_is_moderator', 'network_moderation_log', 'network_report_create', 'report_message', 'report_collector', 'list_my_reports', 'moderation_indicators', 'admin_grant_network_moderator', 'admin_revoke_network_moderator', 'network_status_for', 'network_eligible_participants', 'network_request_status', 'network_report_purge', 'moderation_whoami', 'moderation_list_cases', 'moderation_get_case', 'moderation_start_review', 'moderation_set_priority', 'moderation_get_evidence', 'moderation_reveal_reporter', 'moderation_add_note', 'moderation_close_case')), '')
    || coalesce((select string_agg(c.relname::text || ':' || coalesce(c.relacl::text, '') || ':' || c.relrowsecurity::text, ',' order by c.relname)
      from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname in ('admin_user', 'network_moderator', 'network_moderator_event', 'network_case', 'network_report', 'network_participation', 'network_connection_request', 'network_connection', 'network_block')), '')),
  'tabelas_base_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.admin_user x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_moderator x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_moderator_event x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_case x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_report x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_participation x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_connection_request x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_connection x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_block x), ''))
) as ci03c2b_pre;
