/*
CI-01B-2 — POST SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Tabelas fechadas e vazias; svc_* só para service_role; funções de distância sem EXECUTE para clientes;
descoberta fechada; 5408 e 5409 com as funções do titular intactas.
*/

select jsonb_build_object(
  'executor',              current_user,
  'tabelas_rls',           (select count(*) from pg_catalog.pg_class c
                             where c.oid in ('public.geo_br_municipality_point'::regclass, 'public.collector_postal_check'::regclass)
                               and c.relrowsecurity) = 2
                           and not exists (select 1 from pg_catalog.pg_policies p
                                            where p.schemaname = 'public' and p.tablename in ('geo_br_municipality_point', 'collector_postal_check')),
  'tabelas_fechadas',      not pg_catalog.has_table_privilege('anon', 'public.geo_br_municipality_point', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
                            and not pg_catalog.has_table_privilege('authenticated', 'public.geo_br_municipality_point', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
                            and not pg_catalog.has_table_privilege('anon', 'public.collector_postal_check', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
                            and not pg_catalog.has_table_privilege('authenticated', 'public.collector_postal_check', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),
  'tabelas_vazias',        not exists (select 1 from public.geo_br_municipality_point)
                           and not exists (select 1 from public.collector_postal_check),
  'servico_seguro',        (select count(*) from pg_catalog.pg_proc p
                             where p.oid in (to_regprocedure('public.svc_begin_collector_postal_check(uuid)'), to_regprocedure('public.svc_finish_collector_postal_check(uuid, text, integer, text)'))
                               and p.prosecdef and p.proconfig = array['search_path=""']) = 2,
  'execucao_servico',      pg_catalog.has_function_privilege('service_role', 'public.svc_begin_collector_postal_check(uuid)', 'EXECUTE') and not pg_catalog.has_function_privilege('authenticated', 'public.svc_begin_collector_postal_check(uuid)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.svc_begin_collector_postal_check(uuid)', 'EXECUTE')
                            and pg_catalog.has_function_privilege('service_role', 'public.svc_finish_collector_postal_check(uuid, text, integer, text)', 'EXECUTE') and not pg_catalog.has_function_privilege('authenticated', 'public.svc_finish_collector_postal_check(uuid, text, integer, text)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.svc_finish_collector_postal_check(uuid, text, integer, text)', 'EXECUTE'),
  'execucao_interna',      not pg_catalog.has_function_privilege('authenticated', 'public.network_haversine_km(double precision, double precision, double precision, double precision)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_haversine_km(double precision, double precision, double precision, double precision)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_geo_uncertainty_km(double precision)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_geo_uncertainty_km(double precision)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_distance_band(jsonb)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_distance_band(jsonb)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.collector_postal_check_due(boolean, text, text, integer, text, integer, text, timestamptz, timestamptz[], timestamptz)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.collector_postal_check_due(boolean, text, text, integer, text, integer, text, timestamptz, timestamptz[], timestamptz)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.network_distance_between(uuid, uuid)', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.network_distance_between(uuid, uuid)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('authenticated', 'public.collector_postal_check_forget()', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', 'public.collector_postal_check_forget()', 'EXECUTE'),
  'internas_comuns',       (select count(*) from pg_catalog.pg_proc p
                             where p.oid in (to_regprocedure('public.network_haversine_km(double precision, double precision, double precision, double precision)'), to_regprocedure('public.network_geo_uncertainty_km(double precision)'), to_regprocedure('public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision)'), to_regprocedure('public.network_distance_band(jsonb)'), to_regprocedure('public.collector_postal_check_due(boolean, text, text, integer, text, integer, text, timestamptz, timestamptz[], timestamptz)'), to_regprocedure('public.network_distance_between(uuid, uuid)'), to_regprocedure('public.collector_postal_check_forget()'))
                               and not p.prosecdef and p.proconfig = array['search_path=""']) = 7,
  'gatilho_esquecimento',  (select count(*) from pg_catalog.pg_trigger t
                             where t.tgrelid = 'public.collector_location'::regclass and not t.tgisinternal
                               and t.tgname = 'trg_collector_location_forget_postal_check' and t.tgenabled = 'O'
                               and t.tgfoid = to_regprocedure('public.collector_postal_check_forget()')) = 1,
  'descoberta_fechada',    not public.network_discovery_open(),
  'titular_intacto',       (select count(*) from pg_catalog.pg_proc p
                             where p.oid in (to_regprocedure('public.set_my_collector_location(integer, integer, text, text)'),
                                             to_regprocedure('public.get_my_network_status()'),
                                             to_regprocedure('public.activate_my_network_participation()'))) = 3
                           and not pg_catalog.has_table_privilege('authenticated', 'public.collector_location', 'SELECT')
) as ci01b2_post;
