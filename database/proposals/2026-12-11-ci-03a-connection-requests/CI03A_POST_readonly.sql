/*
5424 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03a.py (não editar).
Confere: três tabelas privadas e vazias; dezesseis funções com os corpos exatos da migration; oito públicas só para
authenticated; oito internas fechadas; retenção agendada (pg_cron); SECURITY DEFINER só nas públicas; search_path vazio; sem sobrecarga; descoberta
fechada; WISHLIST_MATCHING não publicado; *_md5 iguais aos do PRE (5409/5422/5423 intactas).
*/

select jsonb_build_object(
  'executor', current_user,
  'aplicada', to_regclass('public.network_connection_request') is not null and to_regclass('public.network_connection') is not null and to_regclass('public.network_notification') is not null
    and to_regprocedure('public.network_connection_suspended()') is not null
    and to_regprocedure('public.network_request_left(uuid, timestamp with time zone)') is not null
    and to_regprocedure('public.network_request_match(uuid, uuid, uuid)') is not null
    and to_regprocedure('public.network_request_status(public.network_connection_request, uuid)') is not null
    and to_regprocedure('public.network_request_card(uuid, uuid, text)') is not null
    and to_regprocedure('public.network_request_send_core(uuid, uuid, uuid, uuid)') is not null
    and to_regprocedure('public.network_request_accept_core(uuid, uuid)') is not null
    and to_regprocedure('public.network_request_purge()') is not null
    and to_regprocedure('public.send_my_connection_request(uuid, uuid, uuid)') is not null
    and to_regprocedure('public.accept_my_connection_request(uuid)') is not null
    and to_regprocedure('public.refuse_my_connection_request(uuid)') is not null
    and to_regprocedure('public.cancel_my_connection_request(uuid)') is not null
    and to_regprocedure('public.list_my_connection_requests(text, integer, integer)') is not null
    and to_regprocedure('public.list_my_connections(integer, integer)') is not null
    and to_regprocedure('public.list_my_network_notifications(integer)') is not null
    and to_regprocedure('public.mark_my_network_notifications_read(uuid[])') is not null,
  'tabelas_privadas', (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_connection_request'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_connection_request')
    and not has_table_privilege('authenticated', 'public.network_connection_request', 'SELECT') and not has_table_privilege('authenticated', 'public.network_connection_request', 'INSERT')
    and not has_table_privilege('anon', 'public.network_connection_request', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_connection'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_connection')
    and not has_table_privilege('authenticated', 'public.network_connection', 'SELECT') and not has_table_privilege('authenticated', 'public.network_connection', 'INSERT')
    and not has_table_privilege('anon', 'public.network_connection', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_notification'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_notification')
    and not has_table_privilege('authenticated', 'public.network_notification', 'SELECT') and not has_table_privilege('authenticated', 'public.network_notification', 'INSERT')
    and not has_table_privilege('anon', 'public.network_notification', 'SELECT'),
  'tabelas_vazias', not exists (select 1 from public.network_connection_request) and not exists (select 1 from public.network_connection) and not exists (select 1 from public.network_notification),
  'corpos_conferem', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_connection_suspended()')) = '1c0b95fc17b9b3f6469e454482cb4a49'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_left(uuid, timestamp with time zone)')) = '7ee2393a6b81eba91303402deb31a0cc'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_match(uuid, uuid, uuid)')) = '5c6ab486015285ed908f6ee7024555d1'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_status(public.network_connection_request, uuid)')) = 'ab7ad82ac050ed4c64a4204280523133'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_card(uuid, uuid, text)')) = '01bf77635d2ed67943acbb235c6f54b3'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_send_core(uuid, uuid, uuid, uuid)')) = '2276c17725251e6d732d12f5c615430b'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_accept_core(uuid, uuid)')) = 'd449ef8bb730c50540d415c6adc19177'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_purge()')) = 'f7e68cfbc0a74d1e02c41a8c9072a481'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.send_my_connection_request(uuid, uuid, uuid)')) = 'd07336830c6985404abb7cb544e6ac38'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.accept_my_connection_request(uuid)')) = '7e54a98b5f1c689e272519ff8217de2f'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.refuse_my_connection_request(uuid)')) = '5e94ca1930a36083b53b65e6b6518ffc'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.cancel_my_connection_request(uuid)')) = 'fef5edf971af4dae6f06ccb453688b3c'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_connection_requests(text, integer, integer)')) = '2a355c942c8f18d3cb5c1289473d4953'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_connections(integer, integer)')) = '78acfe4fa03e9f54a0aab96271e2f57e'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_network_notifications(integer)')) = 'dd3876eb4216d96f4e70ce639f0139ed'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.mark_my_network_notifications_read(uuid[])')) = '64d92408b4ac61a604d0d7409f460592',
  'publicas_so_authenticated', has_function_privilege('authenticated', 'public.send_my_connection_request(uuid, uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.send_my_connection_request(uuid, uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.send_my_connection_request(uuid, uuid, uuid)'))
    and has_function_privilege('authenticated', 'public.accept_my_connection_request(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.accept_my_connection_request(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.accept_my_connection_request(uuid)'))
    and has_function_privilege('authenticated', 'public.refuse_my_connection_request(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.refuse_my_connection_request(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.refuse_my_connection_request(uuid)'))
    and has_function_privilege('authenticated', 'public.cancel_my_connection_request(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.cancel_my_connection_request(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.cancel_my_connection_request(uuid)'))
    and has_function_privilege('authenticated', 'public.list_my_connection_requests(text, integer, integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.list_my_connection_requests(text, integer, integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_connection_requests(text, integer, integer)'))
    and has_function_privilege('authenticated', 'public.list_my_connections(integer, integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.list_my_connections(integer, integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_connections(integer, integer)'))
    and has_function_privilege('authenticated', 'public.list_my_network_notifications(integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.list_my_network_notifications(integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_network_notifications(integer)'))
    and has_function_privilege('authenticated', 'public.mark_my_network_notifications_read(uuid[])', 'EXECUTE') and not has_function_privilege('anon', 'public.mark_my_network_notifications_read(uuid[])', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.mark_my_network_notifications_read(uuid[])')),
  'internas_fechadas', not has_function_privilege('authenticated', 'public.network_connection_suspended()', 'EXECUTE') and not has_function_privilege('anon', 'public.network_connection_suspended()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_connection_suspended()'))
    and not has_function_privilege('authenticated', 'public.network_request_left(uuid, timestamp with time zone)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_request_left(uuid, timestamp with time zone)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_left(uuid, timestamp with time zone)'))
    and not has_function_privilege('authenticated', 'public.network_request_match(uuid, uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_request_match(uuid, uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_match(uuid, uuid, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_request_status(public.network_connection_request, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_request_status(public.network_connection_request, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_status(public.network_connection_request, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_request_card(uuid, uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_request_card(uuid, uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_card(uuid, uuid, text)'))
    and not has_function_privilege('authenticated', 'public.network_request_send_core(uuid, uuid, uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_request_send_core(uuid, uuid, uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_send_core(uuid, uuid, uuid, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_request_accept_core(uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_request_accept_core(uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_accept_core(uuid, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_request_purge()', 'EXECUTE') and not has_function_privilege('anon', 'public.network_request_purge()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_purge()')),
  'definer_so_publicas', (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.send_my_connection_request(uuid, uuid, uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.accept_my_connection_request(uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.refuse_my_connection_request(uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.cancel_my_connection_request(uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_connection_requests(text, integer, integer)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_connections(integer, integer)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_network_notifications(integer)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.mark_my_network_notifications_read(uuid[])'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_connection_suspended()'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_left(uuid, timestamp with time zone)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_match(uuid, uuid, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_status(public.network_connection_request, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_card(uuid, uuid, text)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_send_core(uuid, uuid, uuid, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_accept_core(uuid, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_purge()')),
  'search_path_vazio', (select count(*) from pg_catalog.pg_proc p
                          where p.oid in (to_regprocedure('public.network_connection_suspended()'), to_regprocedure('public.network_request_left(uuid, timestamp with time zone)'), to_regprocedure('public.network_request_match(uuid, uuid, uuid)'), to_regprocedure('public.network_request_status(public.network_connection_request, uuid)'), to_regprocedure('public.network_request_card(uuid, uuid, text)'), to_regprocedure('public.network_request_send_core(uuid, uuid, uuid, uuid)'), to_regprocedure('public.network_request_accept_core(uuid, uuid)'), to_regprocedure('public.network_request_purge()'), to_regprocedure('public.send_my_connection_request(uuid, uuid, uuid)'), to_regprocedure('public.accept_my_connection_request(uuid)'), to_regprocedure('public.refuse_my_connection_request(uuid)'), to_regprocedure('public.cancel_my_connection_request(uuid)'), to_regprocedure('public.list_my_connection_requests(text, integer, integer)'), to_regprocedure('public.list_my_connections(integer, integer)'), to_regprocedure('public.list_my_network_notifications(integer)'), to_regprocedure('public.mark_my_network_notifications_read(uuid[])'))
                            and p.proconfig = array['search_path=""']) = 16,
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname in ('network_connection_suspended', 'network_request_left', 'network_request_match', 'network_request_status', 'network_request_card', 'network_request_send_core', 'network_request_accept_core', 'network_request_purge', 'send_my_connection_request', 'accept_my_connection_request', 'refuse_my_connection_request', 'cancel_my_connection_request', 'list_my_connection_requests', 'list_my_connections', 'list_my_network_notifications', 'mark_my_network_notifications_read')) = 16,
  'agendamento', (select count(*) from cron.job j where j.jobname = 'network-requests-daily-purge') = 1
    and exists (select 1 from cron.job j where j.jobname = 'network-requests-daily-purge' and j.schedule = '25 3 * * *' and j.active
                 and md5(j.command) = '1c08032e3e1d2a26c8a84a24683d5992'),
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'funcoes_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('get_my_wishlist_opportunities', 'hide_my_wishlist_opportunity', 'unhide_my_wishlist_opportunity', 'list_my_hidden_wishlist_opportunities', 'network_reach_rank', 'network_band_rank', 'network_pair_in_reach', 'network_opportunity_blocked', 'network_eligible_participants', 'network_opportunity_core', 'network_opportunity_hide_core', 'network_opportunity_unhide_core', 'network_opportunity_hidden_core', 'network_status_for', 'network_discovery_open', 'network_trade_record', 'network_trade_cards_core', 'search_my_wishlist_trade', 'hide_my_wishlist_trade', 'list_my_trade_cards')), '')),
  'acl_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || coalesce(p.proacl::text, ''), ',' order by p.proname, p.proacl::text)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('get_my_wishlist_opportunities', 'hide_my_wishlist_opportunity', 'unhide_my_wishlist_opportunity', 'list_my_hidden_wishlist_opportunities', 'network_reach_rank', 'network_band_rank', 'network_pair_in_reach', 'network_opportunity_blocked', 'network_eligible_participants', 'network_opportunity_core', 'network_opportunity_hide_core', 'network_opportunity_unhide_core', 'network_opportunity_hidden_core', 'network_status_for', 'network_discovery_open', 'network_trade_record', 'network_trade_cards_core', 'search_my_wishlist_trade', 'hide_my_wishlist_trade', 'list_my_trade_cards')), '')
    || coalesce((select string_agg(c.relname::text || ':' || coalesce(c.relacl::text, '') || ':' || c.relrowsecurity::text, ',' order by c.relname)
      from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname in ('network_opportunity_query', 'network_opportunity_reveal', 'network_opportunity_hidden', 'network_opportunity_view', 'network_trade_match')), '')),
  'tabelas_base_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_query x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_reveal x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_hidden x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_view x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_trade_match x), ''))
) as ci03a_post;
