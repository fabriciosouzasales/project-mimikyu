/*
5427 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c2a.py (não editar).
Confere: sete tabelas privadas e vazias (inclusive nenhum moderador concedido); vinte funções com os corpos exatos da
migration; quinze públicas só para authenticated; cinco internas fechadas; SECURITY DEFINER só nas públicas;
search_path vazio; sem sobrecarga; identidades com FK SET NULL (a exclusão de conta não destrói evidências); retenção
agendada; descoberta e conversas fechadas; WISHLIST_MATCHING não publicado; *_md5 iguais aos do PRE.
*/

select jsonb_build_object(
  'executor', current_user,
  'aplicada', to_regclass('public.network_moderator') is not null and to_regclass('public.network_moderator_event') is not null and to_regclass('public.network_case') is not null and to_regclass('public.network_report') is not null and to_regclass('public.network_report_evidence') is not null and to_regclass('public.network_case_note') is not null and to_regclass('public.network_moderation_access') is not null
    and to_regprocedure('public.network_report_priority(text)') is not null
    and to_regprocedure('public.network_is_moderator(uuid)') is not null
    and to_regprocedure('public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb)') is not null
    and to_regprocedure('public.network_moderation_log(uuid, uuid, uuid, text, text)') is not null
    and to_regprocedure('public.network_report_purge()') is not null
    and to_regprocedure('public.report_collector(text, uuid, text, text, uuid)') is not null
    and to_regprocedure('public.report_message(uuid, uuid, text, text, uuid)') is not null
    and to_regprocedure('public.list_my_reports(integer, integer)') is not null
    and to_regprocedure('public.moderation_whoami()') is not null
    and to_regprocedure('public.moderation_list_cases(text, integer, integer)') is not null
    and to_regprocedure('public.moderation_get_case(uuid, text)') is not null
    and to_regprocedure('public.moderation_start_review(uuid, text)') is not null
    and to_regprocedure('public.moderation_set_priority(uuid, text, text)') is not null
    and to_regprocedure('public.moderation_get_evidence(uuid, uuid, text)') is not null
    and to_regprocedure('public.moderation_reveal_reporter(uuid, uuid, text)') is not null
    and to_regprocedure('public.moderation_add_note(uuid, text)') is not null
    and to_regprocedure('public.moderation_close_case(uuid, text)') is not null
    and to_regprocedure('public.moderation_indicators()') is not null
    and to_regprocedure('public.admin_grant_network_moderator(uuid, boolean, text)') is not null
    and to_regprocedure('public.admin_revoke_network_moderator(uuid, text)') is not null,
  'tabelas_privadas', (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_moderator'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_moderator')
    and not has_table_privilege('authenticated', 'public.network_moderator', 'SELECT') and not has_table_privilege('authenticated', 'public.network_moderator', 'INSERT')
    and not has_table_privilege('anon', 'public.network_moderator', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_moderator_event'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_moderator_event')
    and not has_table_privilege('authenticated', 'public.network_moderator_event', 'SELECT') and not has_table_privilege('authenticated', 'public.network_moderator_event', 'INSERT')
    and not has_table_privilege('anon', 'public.network_moderator_event', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_case'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_case')
    and not has_table_privilege('authenticated', 'public.network_case', 'SELECT') and not has_table_privilege('authenticated', 'public.network_case', 'INSERT')
    and not has_table_privilege('anon', 'public.network_case', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_report'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_report')
    and not has_table_privilege('authenticated', 'public.network_report', 'SELECT') and not has_table_privilege('authenticated', 'public.network_report', 'INSERT')
    and not has_table_privilege('anon', 'public.network_report', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_report_evidence'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_report_evidence')
    and not has_table_privilege('authenticated', 'public.network_report_evidence', 'SELECT') and not has_table_privilege('authenticated', 'public.network_report_evidence', 'INSERT')
    and not has_table_privilege('anon', 'public.network_report_evidence', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_case_note'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_case_note')
    and not has_table_privilege('authenticated', 'public.network_case_note', 'SELECT') and not has_table_privilege('authenticated', 'public.network_case_note', 'INSERT')
    and not has_table_privilege('anon', 'public.network_case_note', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_moderation_access'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_moderation_access')
    and not has_table_privilege('authenticated', 'public.network_moderation_access', 'SELECT') and not has_table_privilege('authenticated', 'public.network_moderation_access', 'INSERT')
    and not has_table_privilege('anon', 'public.network_moderation_access', 'SELECT'),
  'tabelas_vazias', not exists (select 1 from public.network_moderator) and not exists (select 1 from public.network_moderator_event) and not exists (select 1 from public.network_case) and not exists (select 1 from public.network_report) and not exists (select 1 from public.network_report_evidence) and not exists (select 1 from public.network_case_note) and not exists (select 1 from public.network_moderation_access),
  'corpos_conferem', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_priority(text)')) = '0ba64b12fd3dba0a0857053ce212c7a8'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_is_moderator(uuid)')) = '6182b1fa15d868f1f4f1039d7d12982f'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb)')) = '3ecb23361d58fa52ff874378a421c794'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_moderation_log(uuid, uuid, uuid, text, text)')) = '6cbf4793dd759587c28cc0cab84e6e58'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_purge()')) = 'ba6c69d810bf790af321e59735c17b95'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.report_collector(text, uuid, text, text, uuid)')) = '7877c81e1214ffd9d8e21f8add3c89d7'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.report_message(uuid, uuid, text, text, uuid)')) = '796681ae9d3712e89a24e2c3234131db'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_reports(integer, integer)')) = '53c9bcc4d384a3842dc3b68a0410adde'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_whoami()')) = '2a47d7b9b1217b2d57995db4354daa5a'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_list_cases(text, integer, integer)')) = '9e589d17f7aec55eb2c0a2f0e19d14a6'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_case(uuid, text)')) = 'bbdd3c543ad8c9f651e966038609d096'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_start_review(uuid, text)')) = 'ea0068000b2278ecabc1736810b3babf'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_set_priority(uuid, text, text)')) = 'eac4f2b56818f2cb4a1195c172e062aa'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_evidence(uuid, uuid, text)')) = 'd687ea9876a83214f0f61954b2c77cc8'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_reveal_reporter(uuid, uuid, text)')) = '349ed4e3754aabe2e0aabf915fd6ad5e'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_add_note(uuid, text)')) = '4c70f1fe71a1656d91d81fc1a5f28412'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_close_case(uuid, text)')) = 'e2ec958e5ef764a4c86af42ca6b3f53b'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_indicators()')) = 'efbeda265c440c26611475ca32226cbb'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.admin_grant_network_moderator(uuid, boolean, text)')) = '3a965ec0f9481e6a41943f217198aec8'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.admin_revoke_network_moderator(uuid, text)')) = '1d125eeaeb1155fcd27df68464fccbef',
  'publicas_so_authenticated', has_function_privilege('authenticated', 'public.report_collector(text, uuid, text, text, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.report_collector(text, uuid, text, text, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.report_collector(text, uuid, text, text, uuid)'))
    and has_function_privilege('authenticated', 'public.report_message(uuid, uuid, text, text, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.report_message(uuid, uuid, text, text, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.report_message(uuid, uuid, text, text, uuid)'))
    and has_function_privilege('authenticated', 'public.list_my_reports(integer, integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.list_my_reports(integer, integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_reports(integer, integer)'))
    and has_function_privilege('authenticated', 'public.moderation_whoami()', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_whoami()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_whoami()'))
    and has_function_privilege('authenticated', 'public.moderation_list_cases(text, integer, integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_list_cases(text, integer, integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_list_cases(text, integer, integer)'))
    and has_function_privilege('authenticated', 'public.moderation_get_case(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_get_case(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_case(uuid, text)'))
    and has_function_privilege('authenticated', 'public.moderation_start_review(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_start_review(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_start_review(uuid, text)'))
    and has_function_privilege('authenticated', 'public.moderation_set_priority(uuid, text, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_set_priority(uuid, text, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_set_priority(uuid, text, text)'))
    and has_function_privilege('authenticated', 'public.moderation_get_evidence(uuid, uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_get_evidence(uuid, uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_evidence(uuid, uuid, text)'))
    and has_function_privilege('authenticated', 'public.moderation_reveal_reporter(uuid, uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_reveal_reporter(uuid, uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_reveal_reporter(uuid, uuid, text)'))
    and has_function_privilege('authenticated', 'public.moderation_add_note(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_add_note(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_add_note(uuid, text)'))
    and has_function_privilege('authenticated', 'public.moderation_close_case(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_close_case(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_close_case(uuid, text)'))
    and has_function_privilege('authenticated', 'public.moderation_indicators()', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_indicators()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_indicators()'))
    and has_function_privilege('authenticated', 'public.admin_grant_network_moderator(uuid, boolean, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.admin_grant_network_moderator(uuid, boolean, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.admin_grant_network_moderator(uuid, boolean, text)'))
    and has_function_privilege('authenticated', 'public.admin_revoke_network_moderator(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.admin_revoke_network_moderator(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.admin_revoke_network_moderator(uuid, text)')),
  'internas_fechadas', not has_function_privilege('authenticated', 'public.network_report_priority(text)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_report_priority(text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_priority(text)'))
    and not has_function_privilege('authenticated', 'public.network_is_moderator(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_is_moderator(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_is_moderator(uuid)'))
    and not has_function_privilege('authenticated', 'public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb)'))
    and not has_function_privilege('authenticated', 'public.network_moderation_log(uuid, uuid, uuid, text, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_moderation_log(uuid, uuid, uuid, text, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_moderation_log(uuid, uuid, uuid, text, text)'))
    and not has_function_privilege('authenticated', 'public.network_report_purge()', 'EXECUTE') and not has_function_privilege('anon', 'public.network_report_purge()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_purge()')),
  'definer_so_publicas', (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.report_collector(text, uuid, text, text, uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.report_message(uuid, uuid, text, text, uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_reports(integer, integer)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_whoami()'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_list_cases(text, integer, integer)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_case(uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_start_review(uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_set_priority(uuid, text, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_evidence(uuid, uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_reveal_reporter(uuid, uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_add_note(uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_close_case(uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_indicators()'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.admin_grant_network_moderator(uuid, boolean, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.admin_revoke_network_moderator(uuid, text)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_priority(text)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_is_moderator(uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_moderation_log(uuid, uuid, uuid, text, text)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_purge()')),
  'search_path_vazio', (select count(*) from pg_catalog.pg_proc p
                          where p.oid in (to_regprocedure('public.network_report_priority(text)'), to_regprocedure('public.network_is_moderator(uuid)'), to_regprocedure('public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb)'), to_regprocedure('public.network_moderation_log(uuid, uuid, uuid, text, text)'), to_regprocedure('public.network_report_purge()'), to_regprocedure('public.report_collector(text, uuid, text, text, uuid)'), to_regprocedure('public.report_message(uuid, uuid, text, text, uuid)'), to_regprocedure('public.list_my_reports(integer, integer)'), to_regprocedure('public.moderation_whoami()'), to_regprocedure('public.moderation_list_cases(text, integer, integer)'), to_regprocedure('public.moderation_get_case(uuid, text)'), to_regprocedure('public.moderation_start_review(uuid, text)'), to_regprocedure('public.moderation_set_priority(uuid, text, text)'), to_regprocedure('public.moderation_get_evidence(uuid, uuid, text)'), to_regprocedure('public.moderation_reveal_reporter(uuid, uuid, text)'), to_regprocedure('public.moderation_add_note(uuid, text)'), to_regprocedure('public.moderation_close_case(uuid, text)'), to_regprocedure('public.moderation_indicators()'), to_regprocedure('public.admin_grant_network_moderator(uuid, boolean, text)'), to_regprocedure('public.admin_revoke_network_moderator(uuid, text)'))
                            and p.proconfig = array['search_path=""']) = 20,
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname in ('network_report_priority', 'network_is_moderator', 'network_report_create', 'network_moderation_log', 'network_report_purge', 'report_collector', 'report_message', 'list_my_reports', 'moderation_whoami', 'moderation_list_cases', 'moderation_get_case', 'moderation_start_review', 'moderation_set_priority', 'moderation_get_evidence', 'moderation_reveal_reporter', 'moderation_add_note', 'moderation_close_case', 'moderation_indicators', 'admin_grant_network_moderator', 'admin_revoke_network_moderator')) = 20,
  'evidencias_sem_cascata_de_conta', (select count(*) from pg_catalog.pg_constraint k
                                        where k.contype = 'f' and k.confdeltype = 'n'
                                          and k.conname in ('fk_network_report_reporter', 'fk_network_report_reported',
                                                            'fk_network_case_reported')) = 3
    and not exists (select 1 from pg_catalog.pg_constraint k
                     where k.contype = 'f' and k.conrelid = 'public.network_report_evidence'::regclass
                       and k.confrelid <> 'public.network_report'::regclass),
  'agendamento', (select count(*) from cron.job j where j.jobname = 'network-reports-daily-purge') = 1
    and exists (select 1 from cron.job j where j.jobname = 'network-reports-daily-purge' and j.schedule = '15 4 * * *' and j.active
                 and md5(j.command) = 'e24ffa233181b2bbbaff12df87b22852'),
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
) as ci03c2a_post;
