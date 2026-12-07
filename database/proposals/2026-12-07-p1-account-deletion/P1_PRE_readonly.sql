/*
P1 / 5417 — PRE da instalação, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_p1.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'objetos_ausentes', to_regclass('public.account_deletion_request') is null and to_regprocedure('public.p1_purge_account_data(bigint, text, text)') is null,
  'evidencia_5415_presente', to_regclass('public.platform_guardian_consent') is not null,
  'evidencia_ainda_em_cascata', coalesce((select c.confdeltype = 'c' from pg_catalog.pg_constraint c where c.conrelid = 'public.platform_guardian_consent'::regclass and c.conname = 'fk_platform_guardian_consent_minor'), false),
  'operador_ignora_rls', coalesce((select r.rolbypassrls from pg_catalog.pg_roles r where r.rolname = current_user), false),
  'evidencias_md5', md5(coalesce((select string_agg(g.id::text || '/' || coalesce(g.revoked_at::text, '-'), ',' order by g.id) from public.platform_guardian_consent g), '')),
  'contas', (select count(*) from auth.users)
) as p1_pre;
