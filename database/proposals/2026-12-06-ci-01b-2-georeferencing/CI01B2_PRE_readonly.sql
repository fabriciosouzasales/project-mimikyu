/*
CI-01B-2 — PRE SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Nada da 5410 existe; 5407, 5408 e 5409 presentes; descoberta fechada; papel pode criar.
*/

select jsonb_build_object(
  'executor',            current_user,
  'objetos_ausentes',    to_regclass('public.geo_br_municipality_point') is null
                         and to_regclass('public.collector_postal_check') is null
                         and to_regprocedure('public.svc_begin_collector_postal_check(uuid)') is null
                         and to_regprocedure('public.network_distance_between(uuid, uuid)') is null
                         and to_regprocedure('public.collector_postal_check_forget()') is null
                         and not exists (select 1 from pg_catalog.pg_trigger t
                                          where t.tgrelid = 'public.collector_location'::regclass and not t.tgisinternal),
  'dependencias',        to_regclass('public.geo_br_municipality') is not null
                         and to_regclass('public.collector_location') is not null
                         and to_regprocedure('public.network_status_for(uuid)') is not null
                         and to_regprocedure('public.network_discovery_open()') is not null,
  'service_role_existe', exists (select 1 from pg_catalog.pg_roles r where r.rolname = 'service_role'),
  'descoberta_fechada',  not public.network_discovery_open(),
  'pode_criar',          pg_catalog.has_schema_privilege(current_user, 'public', 'CREATE')
) as ci01b2_pre;
