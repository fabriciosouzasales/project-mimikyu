/*
CI-01B-3a / 5412 — POST, SOMENTE LEITURA (um SELECT, modo gate). Só contagens, booleanos e impressões.
*/

select jsonb_build_object(
  'executor', current_user,
  'descoberta_fechada', coalesce(not public.network_discovery_open(), false),
  'participacoes', (select count(*) from public.network_participation),
  'perfis_md5', (select md5(coalesce(string_agg(p.user_id::text || '/' || p.status || '/' || coalesce(p.reach, '-') || '/' || p.nickname_key, ',' order by p.user_id), '')) from public.network_participation p),
  'seguranca_da_funcao', coalesce((select p.prosecdef and p.proconfig = array['search_path=""'] from pg_catalog.pg_proc p where p.oid = 'public.save_my_network_profile(text, text)'::regprocedure), false),
  'permissoes_da_funcao', coalesce(has_function_privilege('authenticated', 'public.save_my_network_profile(text, text)'::regprocedure, 'EXECUTE') and not has_function_privilege('anon', 'public.save_my_network_profile(text, text)'::regprocedure, 'EXECUTE'), false),
  'restricao_com_country', coalesce((select pg_catalog.pg_get_constraintdef(c.oid) from pg_catalog.pg_constraint c where c.conrelid = 'public.network_participation'::regclass and c.conname = 'chk_network_participation_reach') like '%NEIGHBORHOOD%' and (select pg_catalog.pg_get_constraintdef(c.oid) from pg_catalog.pg_constraint c where c.conrelid = 'public.network_participation'::regclass and c.conname = 'chk_network_participation_reach') like '%CITY%' and (select pg_catalog.pg_get_constraintdef(c.oid) from pg_catalog.pg_constraint c where c.conrelid = 'public.network_participation'::regclass and c.conname = 'chk_network_participation_reach') like '%REGION%' and (select pg_catalog.pg_get_constraintdef(c.oid) from pg_catalog.pg_constraint c where c.conrelid = 'public.network_participation'::regclass and c.conname = 'chk_network_participation_reach') like '%STATE%' and (select pg_catalog.pg_get_constraintdef(c.oid) from pg_catalog.pg_constraint c where c.conrelid = 'public.network_participation'::regclass and c.conname = 'chk_network_participation_reach') like '%COUNTRY%', false),
  'restricao_validada', coalesce((select c.convalidated from pg_catalog.pg_constraint c where c.conrelid = 'public.network_participation'::regclass and c.conname = 'chk_network_participation_reach'), false),
  'funcao_5412', coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.save_my_network_profile(text, text)'::regprocedure) = 'dbe99115cbc49ee1fd35225504e214b7', false),
  'alcance_efetivo_country', coalesce(public.network_effective_reach('COUNTRY', null::text, false) = 'COUNTRY', false)
) as ci01b3a_post;
