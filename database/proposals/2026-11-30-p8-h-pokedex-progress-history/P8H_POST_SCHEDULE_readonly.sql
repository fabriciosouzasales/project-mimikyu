/*
Pokédex P8-H — 5402: POST SOMENTE LEITURA do agendamento (um SELECT, modo gate). PASS = booleanos
true e dependencias_md5 igual ao do POST da 5401 (R2-F e fontes canônicas intocados).
*/

select jsonb_build_object(
  'executor',                 current_user,
  'job_p8h_conforme',         exists (select 1 from cron.job j where j.jobname = 'pokedex-progress-daily-capture' and j.schedule = '10 3 * * *' and j.active and j.username = current_user and md5(j.command) = '1d7158ab6e9f5265f267a72c74b8371e'),
  'um_job_p8h',               (select count(*) from cron.job j where j.command like '%capture_pokedex_progress%') = 1,
  'r2f_job_intacto',          (select md5(j.command) || '|' || j.schedule || '|' || j.active::text from cron.job j where j.jobname = 'collection-completion-daily-capture') = '6b82e8d0501f1ac5f33bc34df381865c|5 3 * * *|true',
  'corpos_md5_ok',            (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)')) = 'd48b7caba9c674c48fcf5de2790449a4' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_pokedex_progress(boolean)')) = '8e58debd709352e6c662605094c44864' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_progress_history(uuid)')) = 'a3bb4e5c72519a4116a5e9eb4484be46',
  'dependencias_md5',         md5(coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.collection_completion_summary(uuid)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_generation_options(uuid)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_collection_completion(boolean)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_collection_completion_history(uuid)')), '') || coalesce((select md5(j.command) || j.schedule || j.active::text from cron.job j where j.jobname = 'collection-completion-daily-capture'), ''))
) as p8h_post_schedule;
