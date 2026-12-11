/*
5426 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c1.py (não editar).
Confere: duas tabelas privadas e vazias; seis funções novas e três substituídas com os corpos exatos da migration; três
públicas só para authenticated; internas e substituídas fechadas; SECURITY DEFINER só nas públicas; search_path vazio;
sem sobrecarga; exclusão de conta em cascata no bloqueio; retenção agendada; descoberta e conversas fechadas;
WISHLIST_MATCHING não publicado; *_md5 iguais aos do PRE.
*/

select jsonb_build_object(
  'executor', current_user,
  'aplicada', to_regclass('public.network_block') is not null and to_regclass('public.network_conversation_block') is not null
    and to_regprocedure('public.network_block_core(uuid, uuid, uuid)') is not null
    and to_regprocedure('public.network_unblock_core(uuid, uuid)') is not null
    and to_regprocedure('public.network_block_purge()') is not null
    and to_regprocedure('public.block_my_collector(text, uuid, uuid)') is not null
    and to_regprocedure('public.unblock_my_collector(uuid)') is not null
    and to_regprocedure('public.list_my_blocked_collectors(integer, integer)') is not null,
  'tabelas_privadas', (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_block'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_block')
    and not has_table_privilege('authenticated', 'public.network_block', 'SELECT') and not has_table_privilege('authenticated', 'public.network_block', 'INSERT')
    and not has_table_privilege('anon', 'public.network_block', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_conversation_block'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_conversation_block')
    and not has_table_privilege('authenticated', 'public.network_conversation_block', 'SELECT') and not has_table_privilege('authenticated', 'public.network_conversation_block', 'INSERT')
    and not has_table_privilege('anon', 'public.network_conversation_block', 'SELECT'),
  'tabelas_vazias', not exists (select 1 from public.network_block) and not exists (select 1 from public.network_conversation_block),
  'corpos_conferem', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_block_core(uuid, uuid, uuid)')) = 'e1b2fbe0452e3e380b71af0537e40e92'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_unblock_core(uuid, uuid)')) = 'df675f4dbf9a2ca819d33d979fb143bc'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_block_purge()')) = '0c10f00d4c8ed684fd3520ab3cd04011'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.block_my_collector(text, uuid, uuid)')) = '66721d4719baf370e07de174c5887683'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.unblock_my_collector(uuid)')) = '5a3cda54a9eebb2754f61d349ff20df8'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_blocked_collectors(integer, integer)')) = 'ccb0fb010456a4a7c70432dc2eec0640'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_opportunity_blocked(uuid, uuid)')) = '64e565b788fe4aab57d914574db6b1bb'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_status(public.network_connection_request, uuid)')) = 'ab60975293b2e030c96b87c4409433e4'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)')) = '484451ebc0c27537507430acc414c531',
  'publicas_so_authenticated', has_function_privilege('authenticated', 'public.block_my_collector(text, uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.block_my_collector(text, uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.block_my_collector(text, uuid, uuid)'))
    and has_function_privilege('authenticated', 'public.unblock_my_collector(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.unblock_my_collector(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.unblock_my_collector(uuid)'))
    and has_function_privilege('authenticated', 'public.list_my_blocked_collectors(integer, integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.list_my_blocked_collectors(integer, integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_blocked_collectors(integer, integer)')),
  'internas_fechadas', not has_function_privilege('authenticated', 'public.network_block_core(uuid, uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_block_core(uuid, uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_block_core(uuid, uuid, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_unblock_core(uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_unblock_core(uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_unblock_core(uuid, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_block_purge()', 'EXECUTE') and not has_function_privilege('anon', 'public.network_block_purge()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_block_purge()'))
    and not has_function_privilege('authenticated', 'public.network_opportunity_blocked(uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_opportunity_blocked(uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_opportunity_blocked(uuid, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_request_status(public.network_connection_request, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_request_status(public.network_connection_request, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_status(public.network_connection_request, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_conversation_view(uuid, uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_conversation_view(uuid, uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)')),
  'definer_so_publicas', (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.block_my_collector(text, uuid, uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.unblock_my_collector(uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_blocked_collectors(integer, integer)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_block_core(uuid, uuid, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_unblock_core(uuid, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_block_purge()'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_opportunity_blocked(uuid, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_status(public.network_connection_request, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)')),
  'search_path_vazio', (select count(*) from pg_catalog.pg_proc p
                          where p.oid in (to_regprocedure('public.network_block_core(uuid, uuid, uuid)'), to_regprocedure('public.network_unblock_core(uuid, uuid)'), to_regprocedure('public.network_block_purge()'), to_regprocedure('public.block_my_collector(text, uuid, uuid)'), to_regprocedure('public.unblock_my_collector(uuid)'), to_regprocedure('public.list_my_blocked_collectors(integer, integer)'), to_regprocedure('public.network_opportunity_blocked(uuid, uuid)'), to_regprocedure('public.network_request_status(public.network_connection_request, uuid)'), to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)'))
                            and p.proconfig = array['search_path=""']) = 9,
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname in ('network_block_core', 'network_unblock_core', 'network_block_purge', 'block_my_collector', 'unblock_my_collector', 'list_my_blocked_collectors', 'network_opportunity_blocked', 'network_request_status', 'network_conversation_view')) = 9,
  'exclusao_em_cascata', (select count(*) from pg_catalog.pg_constraint k
                            where k.contype = 'f' and k.confdeltype = 'c' and k.conrelid = 'public.network_block'::regclass
                              and k.conname in ('fk_network_block_blocker', 'fk_network_block_blocked')) = 2,
  'agendamento', (select count(*) from cron.job j where j.jobname = 'network-blocks-daily-purge') = 1
    and exists (select 1 from cron.job j where j.jobname = 'network-blocks-daily-purge' and j.schedule = '5 4 * * *' and j.active
                 and md5(j.command) = '8685f1525dea4303895a766f379ec21e'),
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
) as ci03c1_post;
