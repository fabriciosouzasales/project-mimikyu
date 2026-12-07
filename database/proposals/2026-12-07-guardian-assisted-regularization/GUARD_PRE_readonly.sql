/*
5415 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_5415.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'fundacao_5413_presente', to_regclass('public.user_age_profile') is not null and to_regprocedure('public.admin_correct_user_birth_month(uuid, integer, integer, text)') is not null,
  'objetos_5415_ausentes', to_regclass('public.platform_guardian_consent') is null and to_regprocedure('public.admin_record_guardian_consent(uuid, text, text, text, text, date, text)') is null,
  'funcoes_canonicas_intactas', coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.platform_status_for(uuid)'::regprocedure) = '0f2a62612798b0ab205fa27d0ccf0209', false) and coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.invite_collection_member(uuid, text, text)'::regprocedure) = '5a5ea20616ded5b1a8e8bfe0487743ff', false) and coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.respond_collection_invite(uuid, boolean)'::regprocedure) = '08f28dcd1bce04bcf50ad2077bddeaa7', false),
  'perfis_etarios', (select count(*) from public.user_age_profile),
  'membros_md5', (select md5(coalesce(string_agg(m.id::text || '/' || m.status, ',' order by m.id), '')) from public.collection_membership m)
) as guard_pre;
