/*
Pokédex P8-H — 5401: PRE SOMENTE LEITURA (um SELECT, modo gate). PASS = booleanos true.
Sem chave de barreira: a P8-H não depende da barreira 5389 (V1-13). dependencias_md5 = retrato de
5188, 5201, R2-F (rotina, leitura e job); deve ser igual em PRE, POST e POST do agendamento.
*/

select jsonb_build_object(
  'executor',                 current_user,
  'objetos_ausentes',         to_regclass('public.pokedex_progress_capture_run') is null and to_regclass('public.pokedex_progress_snapshot') is null and to_regclass('public.pokedex_progress_snapshot_generation') is null and to_regclass('public.pokedex_progress_coverage') is null and to_regprocedure('internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)') is null and to_regprocedure('internal.capture_pokedex_progress(boolean)') is null and to_regprocedure('public.get_my_pokedex_progress_history(uuid)') is null,
  'job_ausente',              not exists (select 1 from cron.job j where j.jobname = 'pokedex-progress-daily-capture'),
  'dependencias_canonicas',   (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.collection_completion_summary(uuid)')) = '__MD5_5188__' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_generation_options(uuid)')) = '__MD5_5201__',
  'r2f_canonico',             (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_collection_completion(boolean)')) = '__MD5_R2F_CAPTURE__' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_collection_completion_history(uuid)')) = '__MD5_R2F_READ__' and (select md5(j.command) || '|' || j.schedule || '|' || j.active::text from cron.job j where j.jobname = 'collection-completion-daily-capture') = '__MD5_R2F_JOB__|5 3 * * *|true',
  'dependencias_md5',         md5(coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.collection_completion_summary(uuid)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_generation_options(uuid)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_collection_completion(boolean)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_collection_completion_history(uuid)')), '') || coalesce((select md5(j.command) || j.schedule || j.active::text from cron.job j where j.jobname = 'collection-completion-daily-capture'), '')),
  'auth_uid_le_as_duas',      coalesce(position('request.jwt.claim.sub' in pg_catalog.pg_get_functiondef(to_regprocedure('auth.uid()'))) > 0 and position('request.jwt.claims' in pg_catalog.pg_get_functiondef(to_regprocedure('auth.uid()'))) > 0, false),
  'internal_sem_uso_cliente', not pg_catalog.has_schema_privilege('authenticated', 'internal', 'USAGE') and not pg_catalog.has_schema_privilege('anon', 'internal', 'USAGE') and not pg_catalog.has_schema_privilege('service_role', 'internal', 'USAGE'),
  'pg_cron',                  exists (select 1 from pg_catalog.pg_extension where extname = 'pg_cron'),
  'fuso_existe',              exists (select 1 from pg_catalog.pg_timezone_names where name = 'America/Sao_Paulo'),
  'pode_criar',               pg_catalog.has_schema_privilege(current_user, 'public', 'CREATE') and pg_catalog.has_schema_privilege(current_user, 'internal', 'CREATE'),
  'colecoes_pokedex',         (select count(*) from public.collection c where c.mode = 'REFERENCE_BASED' and c.completion_policy = 'REFERENCE_POSITION')
) as p8h_pre;
