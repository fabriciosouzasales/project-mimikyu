/*
5426 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c1.py (não editar).
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o POST (as fundações que a 5426
não substitui não mudam; as três substituídas são conferidas em 'corpos_homologados' aqui e em 'corpos_conferem' no POST).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', to_regclass('public.network_block') is null and to_regclass('public.network_conversation_block') is null
    and to_regprocedure('public.network_block_core(uuid, uuid, uuid)') is null
    and to_regprocedure('public.network_unblock_core(uuid, uuid)') is null
    and to_regprocedure('public.network_block_purge()') is null
    and to_regprocedure('public.block_my_collector(text, uuid, uuid)') is null
    and to_regprocedure('public.unblock_my_collector(uuid)') is null
    and to_regprocedure('public.list_my_blocked_collectors(integer, integer)') is null,
  'corpos_homologados', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_opportunity_blocked(uuid, uuid)')) = '1c0b95fc17b9b3f6469e454482cb4a49'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_status(public.network_connection_request, uuid)')) = 'ab7ad82ac050ed4c64a4204280523133'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)')) = '777caf8ba24b05e4e1e51097df06b32a',
  'fundacao', to_regclass('public.network_connection') is not null
    and to_regclass('public.network_message') is not null
    and to_regclass('public.network_opportunity_reveal') is not null
    and to_regprocedure('public.network_conversations_open()') is not null,
  'pg_cron_presente', to_regclass('cron.job') is not null,
  'sem_agendamento', not exists (select 1 from cron.job j where j.jobname = 'network-blocks-daily-purge'),
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'conversas_fechadas', not coalesce(public.network_conversations_open(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'funcoes_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('network_status_for', 'network_discovery_open', 'network_opportunity_core', 'network_eligible_participants', 'network_trade_cards_core', 'search_my_wishlist_trade', 'network_connection_suspended', 'network_request_left', 'network_request_match', 'network_request_purge', 'network_request_card', 'network_request_send_core', 'network_request_accept_core', 'send_my_connection_request', 'accept_my_connection_request', 'refuse_my_connection_request', 'cancel_my_connection_request', 'list_my_connection_requests', 'list_my_connections', 'list_my_network_notifications', 'mark_my_network_notifications_read', 'network_conversations_open', 'network_message_send_core', 'network_message_purge', 'send_my_message', 'list_my_conversations', 'list_my_messages', 'mark_my_conversation_read', 'hide_my_conversation', 'list_my_message_notifications', 'mark_my_message_notifications_read')), '')),
  'acl_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || coalesce(p.proacl::text, ''), ',' order by p.proname, p.proacl::text)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('network_status_for', 'network_discovery_open', 'network_opportunity_core', 'network_eligible_participants', 'network_trade_cards_core', 'search_my_wishlist_trade', 'network_connection_suspended', 'network_request_left', 'network_request_match', 'network_request_purge', 'network_request_card', 'network_request_send_core', 'network_request_accept_core', 'send_my_connection_request', 'accept_my_connection_request', 'refuse_my_connection_request', 'cancel_my_connection_request', 'list_my_connection_requests', 'list_my_connections', 'list_my_network_notifications', 'mark_my_network_notifications_read', 'network_conversations_open', 'network_message_send_core', 'network_message_purge', 'send_my_message', 'list_my_conversations', 'list_my_messages', 'mark_my_conversation_read', 'hide_my_conversation', 'list_my_message_notifications', 'mark_my_message_notifications_read', 'network_opportunity_blocked', 'network_request_status', 'network_conversation_view')), '')
    || coalesce((select string_agg(c.relname::text || ':' || coalesce(c.relacl::text, '') || ':' || c.relrowsecurity::text, ',' order by c.relname)
      from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname in ('network_connection_request', 'network_connection', 'network_notification', 'network_trade_match', 'network_conversation', 'network_conversation_member', 'network_message')), '')),
  'tabelas_base_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_connection_request x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_connection x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_notification x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_trade_match x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_conversation x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_conversation_member x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_message x), ''))
) as ci03c1_pre;
