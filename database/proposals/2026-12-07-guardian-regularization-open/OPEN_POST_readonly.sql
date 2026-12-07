/*
5416 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_5416.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'regularizacao_aberta', coalesce(public.platform_guardian_regularization_open(), false),
  'funcao_5416', coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.platform_guardian_regularization_open()'::regprocedure) = '12121c1c821d63ac9833861df2e81850', false),
  'sem_vinculos', not exists (select 1 from public.platform_guardian_consent),
  'cadastro_menores_fechado', coalesce(not public.platform_minor_signup_open(), false),
  'cadastro_md5', md5(coalesce((select p.prosrc from pg_catalog.pg_proc p where p.oid = 'public.platform_record_signup()'::regprocedure), '') || '|' || coalesce((select p.prosrc from pg_catalog.pg_proc p where p.oid = 'public.platform_minor_signup_open()'::regprocedure), '')),
  'restricoes_md5', md5(coalesce((select string_agg(md5(p.prosrc), ',' order by p.oid::regprocedure::text) from pg_catalog.pg_proc p where p.oid in ('public.platform_require_adult(uuid)'::regprocedure, 'public.set_my_collector_location(integer, integer, text, text)'::regprocedure, 'public.set_collection_visibility(uuid, text)'::regprocedure, 'public.save_my_network_profile(text, text)'::regprocedure, 'public.grant_my_network_consent(text, text)'::regprocedure, 'public.network_apply(uuid, text)'::regprocedure, 'public.platform_invites_allowed(uuid)'::regprocedure, 'public.invite_collection_member(uuid, text, text)'::regprocedure, 'public.respond_collection_invite(uuid, boolean)'::regprocedure, 'public.admin_record_guardian_consent(uuid, text, text, text, text, date, text)'::regprocedure, 'public.admin_revoke_guardian_consent(uuid, text)'::regprocedure, 'public.platform_status_for(uuid)'::regprocedure)), '')),
  'vinculos_md5', md5(coalesce((select string_agg(g.id::text || '/' || coalesce(g.revoked_at::text, '-'), ',' order by g.id) from public.platform_guardian_consent g), '')),
  'perfis_etarios_md5', md5(coalesce((select string_agg(p.user_id::text || '/' || p.birth_year || '/' || p.birth_month || '/' || p.source, ',' order by p.user_id) from public.user_age_profile p), '')),
  'contas', (select count(*) from auth.users)
) as open_post;
