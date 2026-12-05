/*
CI-01B-1 — POST SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Tabelas fechadas; funções do titular seguras; internas sem EXECUTE para clientes; nenhuma participação;
nenhum texto publicado; descoberta fechada; só as funções previstas citam a participação.
*/

select jsonb_build_object(
  'executor',               current_user,
  'tabelas_rls',            (select count(*) from pg_catalog.pg_class c where c.oid in ('public.network_consent_document'::regclass, 'public.network_participation'::regclass, 'public.network_consent'::regclass, 'public.network_consent_event'::regclass) and c.relrowsecurity) = 4
                            and not exists (select 1 from pg_catalog.pg_policies p
                                             where p.schemaname = 'public' and p.tablename in ('network_consent_document', 'network_participation', 'network_consent', 'network_consent_event')),
  'tabelas_fechadas',       not pg_catalog.has_table_privilege('anon', 'public.network_consent_document', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
                            and not pg_catalog.has_table_privilege('authenticated', 'public.network_consent_document', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
                            and not pg_catalog.has_table_privilege('anon', 'public.network_participation', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
                            and not pg_catalog.has_table_privilege('authenticated', 'public.network_participation', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
                            and not pg_catalog.has_table_privilege('anon', 'public.network_consent', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
                            and not pg_catalog.has_table_privilege('authenticated', 'public.network_consent', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
                            and not pg_catalog.has_table_privilege('anon', 'public.network_consent_event', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
                            and not pg_catalog.has_table_privilege('authenticated', 'public.network_consent_event', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),
  'funcoes_titular_seguras', (select count(*) from pg_catalog.pg_proc p
                               where p.oid in (to_regprocedure('public.get_my_network_status()'), to_regprocedure('public.save_my_network_profile(text, text)'), to_regprocedure('public.grant_my_network_consent(text, text)'), to_regprocedure('public.revoke_my_network_consent(text)'), to_regprocedure('public.activate_my_network_participation()'), to_regprocedure('public.pause_my_network_participation()'), to_regprocedure('public.resume_my_network_participation()'), to_regprocedure('public.leave_my_network_participation()')) and p.prosecdef and p.proconfig = array['search_path=""']) = 8,
  'funcoes_internas_comuns', (select count(*) from pg_catalog.pg_proc p
                               where p.oid in (to_regprocedure('public.network_nickname_normalize(text)'), to_regprocedure('public.network_nickname_key(text)'), to_regprocedure('public.network_nickname_issue(text)'), to_regprocedure('public.network_missing_requirements(boolean, boolean, text, text, text[], text[])'), to_regprocedure('public.network_derived_status(text, text[])'), to_regprocedure('public.network_effective_reach(text, text, boolean)'), to_regprocedure('public.network_transition(text, text)'), to_regprocedure('public.network_discovery_open()'), to_regprocedure('public.network_status_for(uuid)'), to_regprocedure('public.network_apply(uuid, text)')) and not p.prosecdef and p.proconfig = array['search_path=""']) = 10,
  'execucao_titular',       pg_catalog.has_function_privilege('authenticated', 'public.get_my_network_status()', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.get_my_network_status()', 'EXECUTE')
                            and pg_catalog.has_function_privilege('authenticated', 'public.save_my_network_profile(text, text)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.save_my_network_profile(text, text)', 'EXECUTE')
                            and pg_catalog.has_function_privilege('authenticated', 'public.grant_my_network_consent(text, text)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.grant_my_network_consent(text, text)', 'EXECUTE')
                            and pg_catalog.has_function_privilege('authenticated', 'public.revoke_my_network_consent(text)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.revoke_my_network_consent(text)', 'EXECUTE')
                            and pg_catalog.has_function_privilege('authenticated', 'public.activate_my_network_participation()', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.activate_my_network_participation()', 'EXECUTE')
                            and pg_catalog.has_function_privilege('authenticated', 'public.pause_my_network_participation()', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.pause_my_network_participation()', 'EXECUTE')
                            and pg_catalog.has_function_privilege('authenticated', 'public.resume_my_network_participation()', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.resume_my_network_participation()', 'EXECUTE')
                            and pg_catalog.has_function_privilege('authenticated', 'public.leave_my_network_participation()', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.leave_my_network_participation()', 'EXECUTE'),
  'execucao_interna',       not pg_catalog.has_function_privilege('authenticated', 'public.network_nickname_normalize(text)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_nickname_normalize(text)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_nickname_key(text)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_nickname_key(text)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_nickname_issue(text)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_nickname_issue(text)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_missing_requirements(boolean, boolean, text, text, text[], text[])', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_missing_requirements(boolean, boolean, text, text, text[], text[])', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_derived_status(text, text[])', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_derived_status(text, text[])', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_effective_reach(text, text, boolean)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_effective_reach(text, text, boolean)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_transition(text, text)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_transition(text, text)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_discovery_open()', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_discovery_open()', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_status_for(uuid)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_status_for(uuid)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_apply(uuid, text)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_apply(uuid, text)', 'EXECUTE'),
  'sem_participacao',       not exists (select 1 from public.network_participation)
                            and not exists (select 1 from public.network_consent)
                            and not exists (select 1 from public.network_consent_event),
  'sem_texto_publicado',    not exists (select 1 from public.network_consent_document),
  'descoberta_fechada',     not public.network_discovery_open(),
  'dependentes_previstos',  (select count(*) from pg_catalog.pg_proc p
                              join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                             where n.nspname = 'public' and p.prosrc like '%network_participation%') = 4,
  'localizacao_intacta',    (select count(*) from pg_catalog.pg_proc p
                              where p.oid in (to_regprocedure('public.get_my_collector_location()'),
                                              to_regprocedure('public.set_my_collector_location(integer, integer, text, text)'),
                                              to_regprocedure('public.clear_my_collector_location()'))) = 3
                            and not pg_catalog.has_table_privilege('authenticated', 'public.collector_location', 'SELECT')
) as ci01b1_post;
