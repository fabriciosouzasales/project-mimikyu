/*
F1-A1 — 5406: POST SOMENTE LEITURA (modo gate). PASS = job criado DESATIVADO, igual ao arquivo, e
jobs vizinhos (R2-F, P8-H) intocados.
*/

select jsonb_build_object(
  'executor',          current_user,
  'job_desativado',    exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture' and not j.active and j.schedule = '*/15 3-6 * * *' and md5(j.command) = '8a09133bb9cb413dc0df286f734f67b5' and j.username = current_user),
  'vizinhos_intactos', (select count(*) = 2 from cron.job j where j.jobname in ('collection-completion-daily-capture', 'pokedex-progress-daily-capture') and j.active),
  'rotina_canonica',   (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_capture(text)')) = '05140feed4abf75cac157a93e48db6d7'
) as f1a1_post_schedule;
