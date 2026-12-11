/*
5425 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03b.py (não editar).
Confere: três tabelas privadas e vazias; onze funções com os corpos exatos da migration; sete públicas só para
authenticated; quatro internas fechadas; retenção agendada (pg_cron); SECURITY DEFINER só nas públicas; search_path vazio;
sem sobrecarga; exclusão da conta anonimiza (FKs set null) sem apagar o histórico do outro; descoberta e conversas
fechadas; WISHLIST_MATCHING não publicado; *_md5 iguais aos do PRE.
*/

select jsonb_build_object(
  'executor', current_user,
  'aplicada', to_regclass('public.network_conversation') is not null and to_regclass('public.network_conversation_member') is not null and to_regclass('public.network_message') is not null
    and to_regprocedure('public.network_conversations_open()') is not null
    and to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)') is not null
    and to_regprocedure('public.network_message_send_core(uuid, uuid, text, uuid)') is not null
    and to_regprocedure('public.network_message_purge()') is not null
    and to_regprocedure('public.send_my_message(uuid, text, uuid)') is not null
    and to_regprocedure('public.list_my_conversations(integer, integer)') is not null
    and to_regprocedure('public.list_my_messages(uuid, timestamp with time zone, integer)') is not null
    and to_regprocedure('public.mark_my_conversation_read(uuid)') is not null
    and to_regprocedure('public.hide_my_conversation(uuid)') is not null
    and to_regprocedure('public.list_my_message_notifications(integer)') is not null
    and to_regprocedure('public.mark_my_message_notifications_read(uuid[])') is not null,
  'tabelas_privadas', (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_conversation'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_conversation')
    and not has_table_privilege('authenticated', 'public.network_conversation', 'SELECT') and not has_table_privilege('authenticated', 'public.network_conversation', 'INSERT')
    and not has_table_privilege('anon', 'public.network_conversation', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_conversation_member'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_conversation_member')
    and not has_table_privilege('authenticated', 'public.network_conversation_member', 'SELECT') and not has_table_privilege('authenticated', 'public.network_conversation_member', 'INSERT')
    and not has_table_privilege('anon', 'public.network_conversation_member', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_message'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_message')
    and not has_table_privilege('authenticated', 'public.network_message', 'SELECT') and not has_table_privilege('authenticated', 'public.network_message', 'INSERT')
    and not has_table_privilege('anon', 'public.network_message', 'SELECT'),
  'tabelas_vazias', not exists (select 1 from public.network_conversation) and not exists (select 1 from public.network_conversation_member) and not exists (select 1 from public.network_message),
  'corpos_conferem', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_conversations_open()')) = '1c0b95fc17b9b3f6469e454482cb4a49'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)')) = '777caf8ba24b05e4e1e51097df06b32a'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_message_send_core(uuid, uuid, text, uuid)')) = 'b1cf623afc7820a7aaa519fbf561d421'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_message_purge()')) = '9a870521855655ef6869b6ba4958d772'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.send_my_message(uuid, text, uuid)')) = '2c9b20cbddb64c894a1b6ab8961e96c1'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_conversations(integer, integer)')) = '2fdd5a420d7134afec13fd1cea2c131e'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_messages(uuid, timestamp with time zone, integer)')) = '1e4bb0600381c2940578c97ad7bd1cd9'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.mark_my_conversation_read(uuid)')) = '4140c6b67e9a814c05644adddc57616c'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.hide_my_conversation(uuid)')) = '6a1d0c104135b065f7a3a62ad1c30884'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_message_notifications(integer)')) = 'f3f5af81335343c9add21f79ddacfb2b'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.mark_my_message_notifications_read(uuid[])')) = 'f1841354bec96206dfbb1700498d2e1a',
  'publicas_so_authenticated', has_function_privilege('authenticated', 'public.send_my_message(uuid, text, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.send_my_message(uuid, text, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.send_my_message(uuid, text, uuid)'))
    and has_function_privilege('authenticated', 'public.list_my_conversations(integer, integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.list_my_conversations(integer, integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_conversations(integer, integer)'))
    and has_function_privilege('authenticated', 'public.list_my_messages(uuid, timestamp with time zone, integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.list_my_messages(uuid, timestamp with time zone, integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_messages(uuid, timestamp with time zone, integer)'))
    and has_function_privilege('authenticated', 'public.mark_my_conversation_read(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.mark_my_conversation_read(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.mark_my_conversation_read(uuid)'))
    and has_function_privilege('authenticated', 'public.hide_my_conversation(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.hide_my_conversation(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.hide_my_conversation(uuid)'))
    and has_function_privilege('authenticated', 'public.list_my_message_notifications(integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.list_my_message_notifications(integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_message_notifications(integer)'))
    and has_function_privilege('authenticated', 'public.mark_my_message_notifications_read(uuid[])', 'EXECUTE') and not has_function_privilege('anon', 'public.mark_my_message_notifications_read(uuid[])', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.mark_my_message_notifications_read(uuid[])')),
  'internas_fechadas', not has_function_privilege('authenticated', 'public.network_conversations_open()', 'EXECUTE') and not has_function_privilege('anon', 'public.network_conversations_open()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_conversations_open()'))
    and not has_function_privilege('authenticated', 'public.network_conversation_view(uuid, uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_conversation_view(uuid, uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_message_send_core(uuid, uuid, text, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_message_send_core(uuid, uuid, text, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_message_send_core(uuid, uuid, text, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_message_purge()', 'EXECUTE') and not has_function_privilege('anon', 'public.network_message_purge()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_message_purge()')),
  'definer_so_publicas', (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.send_my_message(uuid, text, uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_conversations(integer, integer)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_messages(uuid, timestamp with time zone, integer)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.mark_my_conversation_read(uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.hide_my_conversation(uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_message_notifications(integer)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.mark_my_message_notifications_read(uuid[])'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_conversations_open()'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_message_send_core(uuid, uuid, text, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_message_purge()')),
  'search_path_vazio', (select count(*) from pg_catalog.pg_proc p
                          where p.oid in (to_regprocedure('public.network_conversations_open()'), to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)'), to_regprocedure('public.network_message_send_core(uuid, uuid, text, uuid)'), to_regprocedure('public.network_message_purge()'), to_regprocedure('public.send_my_message(uuid, text, uuid)'), to_regprocedure('public.list_my_conversations(integer, integer)'), to_regprocedure('public.list_my_messages(uuid, timestamp with time zone, integer)'), to_regprocedure('public.mark_my_conversation_read(uuid)'), to_regprocedure('public.hide_my_conversation(uuid)'), to_regprocedure('public.list_my_message_notifications(integer)'), to_regprocedure('public.mark_my_message_notifications_read(uuid[])'))
                            and p.proconfig = array['search_path=""']) = 11,
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname in ('network_conversations_open', 'network_conversation_view', 'network_message_send_core', 'network_message_purge', 'send_my_message', 'list_my_conversations', 'list_my_messages', 'mark_my_conversation_read', 'hide_my_conversation', 'list_my_message_notifications', 'mark_my_message_notifications_read')) = 11,
  'conversas_fechadas', not public.network_conversations_open(),
  'exclusao_anonimiza', (select count(*) from pg_catalog.pg_constraint k
                           where k.contype = 'f' and k.confdeltype = 'n'
                             and k.conrelid in ('public.network_message'::regclass, 'public.network_conversation'::regclass)
                             and k.conname in ('fk_network_message_author', 'fk_network_conversation_user_low',
                                               'fk_network_conversation_user_high', 'fk_network_conversation_connection')) = 4
    and exists (select 1 from pg_catalog.pg_constraint k
                 where k.conname = 'fk_network_conversation_member_user' and k.confdeltype = 'c'),
  'agendamento', (select count(*) from cron.job j where j.jobname = 'network-messages-daily-purge') = 1
    and exists (select 1 from cron.job j where j.jobname = 'network-messages-daily-purge' and j.schedule = '35 3 * * *' and j.active
                 and md5(j.command) = '57df045e5c29ec5d102fccbf994eaf93'),
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'funcoes_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('network_status_for', 'network_discovery_open', 'network_opportunity_blocked', 'network_opportunity_core', 'network_eligible_participants', 'network_trade_cards_core', 'search_my_wishlist_trade', 'network_connection_suspended', 'network_request_left', 'network_request_match', 'network_request_purge', 'network_request_status', 'network_request_card', 'network_request_send_core', 'network_request_accept_core', 'send_my_connection_request', 'accept_my_connection_request', 'refuse_my_connection_request', 'cancel_my_connection_request', 'list_my_connection_requests', 'list_my_connections', 'list_my_network_notifications', 'mark_my_network_notifications_read')), '')),
  'acl_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || coalesce(p.proacl::text, ''), ',' order by p.proname, p.proacl::text)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('network_status_for', 'network_discovery_open', 'network_opportunity_blocked', 'network_opportunity_core', 'network_eligible_participants', 'network_trade_cards_core', 'search_my_wishlist_trade', 'network_connection_suspended', 'network_request_left', 'network_request_match', 'network_request_purge', 'network_request_status', 'network_request_card', 'network_request_send_core', 'network_request_accept_core', 'send_my_connection_request', 'accept_my_connection_request', 'refuse_my_connection_request', 'cancel_my_connection_request', 'list_my_connection_requests', 'list_my_connections', 'list_my_network_notifications', 'mark_my_network_notifications_read')), '')
    || coalesce((select string_agg(c.relname::text || ':' || coalesce(c.relacl::text, '') || ':' || c.relrowsecurity::text, ',' order by c.relname)
      from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname in ('network_connection_request', 'network_connection', 'network_notification', 'network_trade_match')), '')),
  'tabelas_base_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_connection_request x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_connection x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_notification x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_trade_match x), ''))
) as ci03b_post;
