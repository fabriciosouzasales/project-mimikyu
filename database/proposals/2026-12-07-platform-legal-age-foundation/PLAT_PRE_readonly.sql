/*
Cadastro geral / 5413 + 5414 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_plat.py (não editar).
Só contagens, booleanos e impressões.
*/

select jsonb_build_object(
  'executor', current_user,
  'tabelas_ausentes', to_regclass('public.platform_legal_document') is null and to_regclass('public.platform_legal_acceptance') is null and to_regclass('public.platform_legal_event') is null and to_regclass('public.user_age_profile') is null and to_regclass('public.user_age_event') is null,
  'funcoes_ausentes', to_regprocedure('public.get_my_platform_status()') is null and to_regprocedure('public.platform_record_signup()') is null and to_regprocedure('public.get_published_platform_documents()') is null and to_regprocedure('public.platform_require_adult(uuid)') is null,
  'funcoes_canonicas_intactas', coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.set_my_collector_location(integer, integer, text, text)'::regprocedure) = '669450e1a764173ca5183e5f64fb7bc2', false) and coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.set_collection_visibility(uuid, text)'::regprocedure) = '32d8937b7126720cb00195dc12a32dc7', false) and coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.save_my_network_profile(text, text)'::regprocedure) = 'dbe99115cbc49ee1fd35225504e214b7', false) and coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.grant_my_network_consent(text, text)'::regprocedure) = 'd7020d1d47223599e5c44a4d7b40c976', false) and coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.network_apply(uuid, text)'::regprocedure) = '20f0e9503f7f8643d6f840449b086a24', false),
  'gatilhos_auth_users', (select coalesce(string_agg(t.tgname, ',' order by t.tgname), '') from pg_catalog.pg_trigger t where t.tgrelid = 'auth.users'::regclass and not t.tgisinternal),
  'handle_new_user_md5', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.handle_new_user()'::regprocedure),
  'is_admin_existe', to_regprocedure('public.is_admin()') is not null,
  'contas', (select count(*) from auth.users),
  'perfis', (select count(*) from public.user_profile)
) as plat_pre;
