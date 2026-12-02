/*
Pokédex P8-H — 5402: POST SOMENTE LEITURA do agendamento (um SELECT, modo gate). PASS = booleanos
true e dependencias_md5 igual ao do POST da 5401 (R2-F e fontes canônicas intocados).
*/

select jsonb_build_object(
  'executor',                 current_user,
  'job_p8h_conforme',         exists (select 1 from cron.job j where j.jobname = 'pokedex-progress-daily-capture' and j.schedule = '10 3 * * *' and j.active and j.username = current_user and md5(j.command) = '__MD5_P8H_JOB__'),
  'um_job_p8h',               (select count(*) from cron.job j where j.command like '%capture_pokedex_progress%') = 1,
  'r2f_job_intacto',          (select md5(j.command) || '|' || j.schedule || '|' || j.active::text from cron.job j where j.jobname = 'collection-completion-daily-capture') = '__MD5_R2F_JOB__|5 3 * * *|true',
  'corpos_md5_ok',            (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)')) = '__MD5_WORKER__' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_pokedex_progress(boolean)')) = '__MD5_CAPTURE__' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_progress_history(uuid)')) = '__MD5_READ__',
  'dependencias_md5',         md5(coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.collection_completion_summary(uuid)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_generation_options(uuid)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_collection_completion(boolean)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_collection_completion_history(uuid)')), '') || coalesce((select md5(j.command) || j.schedule || j.active::text from cron.job j where j.jobname = 'collection-completion-daily-capture'), ''))
) as p8h_post_schedule;
