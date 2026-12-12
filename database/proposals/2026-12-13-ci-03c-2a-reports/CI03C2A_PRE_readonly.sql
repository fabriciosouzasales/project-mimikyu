/*
5427 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c2a.py (não editar).
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o POST (a 5427 não altera
nenhuma função, tabela ou permissão existente).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', to_regclass('public.network_moderator') is null and to_regclass('public.network_moderator_event') is null and to_regclass('public.network_case') is null and to_regclass('public.network_report') is null and to_regclass('public.network_report_evidence') is null and to_regclass('public.network_case_note') is null and to_regclass('public.network_moderation_access') is null
    and to_regprocedure('public.network_report_priority(text)') is null
    and to_regprocedure('public.network_is_moderator(uuid)') is null
    and to_regprocedure('public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb)') is null
    and to_regprocedure('public.network_moderation_log(uuid, uuid, uuid, text, text)') is null
    and to_regprocedure('public.network_report_purge()') is null
    and to_regprocedure('public.report_collector(text, uuid, text, text, uuid)') is null
    and to_regprocedure('public.report_message(uuid, uuid, text, text, uuid)') is null
    and to_regprocedure('public.list_my_reports(integer, integer)') is null
    and to_regprocedure('public.moderation_whoami()') is null
    and to_regprocedure('public.moderation_list_cases(text, integer, integer)') is null
    and to_regprocedure('public.moderation_get_case(uuid, text)') is null
    and to_regprocedure('public.moderation_start_review(uuid, text)') is null
    and to_regprocedure('public.moderation_set_priority(uuid, text, text)') is null
    and to_regprocedure('public.moderation_get_evidence(uuid, uuid, text)') is null
    and to_regprocedure('public.moderation_reveal_reporter(uuid, uuid, text)') is null
    and to_regprocedure('public.moderation_add_note(uuid, text)') is null
    and to_regprocedure('public.moderation_close_case(uuid, text)') is null
    and to_regprocedure('public.moderation_indicators()') is null
    and to_regprocedure('public.admin_grant_network_moderator(uuid, boolean, text)') is null
    and to_regprocedure('public.admin_revoke_network_moderator(uuid, text)') is null,
  'fundacao', to_regclass('public.admin_user') is not null
    and to_regclass('public.network_message') is not null
    and to_regclass('public.network_block') is not null
    and to_regclass('public.network_opportunity_reveal') is not null
    and to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)') is not null,
  'pg_cron_presente', to_regclass('cron.job') is not null,
  'sem_agendamento', not exists (select 1 from cron.job j where j.jobname = 'network-reports-daily-purge'),
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'conversas_fechadas', not coalesce(public.network_conversations_open(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'funcoes_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('is_admin', 'network_status_for', 'network_discovery_open', 'network_conversations_open', 'network_conversation_view', 'network_opportunity_blocked', 'network_request_status', 'network_message_send_core', 'network_message_purge', 'list_my_messages', 'list_my_conversations', 'block_my_collector', 'unblock_my_collector', 'network_block_core', 'network_unblock_core', 'network_block_purge')), '')),
  'acl_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || coalesce(p.proacl::text, ''), ',' order by p.proname, p.proacl::text)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('is_admin', 'network_status_for', 'network_discovery_open', 'network_conversations_open', 'network_conversation_view', 'network_opportunity_blocked', 'network_request_status', 'network_message_send_core', 'network_message_purge', 'list_my_messages', 'list_my_conversations', 'block_my_collector', 'unblock_my_collector', 'network_block_core', 'network_unblock_core', 'network_block_purge')), '')
    || coalesce((select string_agg(c.relname::text || ':' || coalesce(c.relacl::text, '') || ':' || c.relrowsecurity::text, ',' order by c.relname)
      from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname in ('admin_user', 'network_connection_request', 'network_connection', 'network_conversation', 'network_conversation_member', 'network_message', 'network_block', 'network_conversation_block')), '')),
  'tabelas_base_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.admin_user x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_connection_request x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_connection x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_conversation x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_conversation_member x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_message x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_block x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_conversation_block x), ''))
) as ci03c2a_pre;
