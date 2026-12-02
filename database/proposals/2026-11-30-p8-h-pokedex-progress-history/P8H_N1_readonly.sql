/*
Pokédex P8-H — N1: primeiro fechamento real (manhã seguinte à 5402). SOMENTE LEITURA, um SELECT
(modo gate). Só contagens, datas, estados e códigos — nenhum dado de usuário. PASS = booleanos true.
v1.1 (correção B2 da auditoria): o fechamento precisa estar ligado a uma execução BEM-SUCEDIDA do job
pokedex-progress-daily-capture em cron.job_run_details (mesmo comando, mesmo papel, dentro da janela),
e a execução de captura precisa ter começado DENTRO do intervalo dessa execução do job.
Limite declarado: a ligação é temporal (início da captura entre start_time e end_time da execução do
job); a captura não grava o pid do job. Uma execução manual simultânea seria barrada pela trava
(SKIPPED_CONCURRENT) e apareceria como captura sem execução do job — por isso N1 exige zero capturas
fora do job (controle operacional: nenhuma execução manual da rotina durante N1/N2).
*/

select jsonb_build_object(
  'executor',                 current_user,
  'job_conforme',             exists (select 1 from cron.job j where j.jobname = 'pokedex-progress-daily-capture' and j.active and j.schedule = '10 3 * * *' and j.username = current_user and md5(j.command) = '1d7158ab6e9f5265f267a72c74b8371e'),
  'cron_execucao_do_dia',     (select count(*) = 1 from cron.job_run_details d join cron.job j on j.jobid = d.jobid where j.jobname = 'pokedex-progress-daily-capture' and (d.start_time at time zone 'America/Sao_Paulo')::date = (clock_timestamp() at time zone 'America/Sao_Paulo')::date),
  'cron_sucesso',             exists (select 1 from cron.job_run_details d join cron.job j on j.jobid = d.jobid where j.jobname = 'pokedex-progress-daily-capture' and d.status = 'succeeded' and d.username = current_user and md5(d.command) = '1d7158ab6e9f5265f267a72c74b8371e' and (d.start_time at time zone 'America/Sao_Paulo')::date = (clock_timestamp() at time zone 'America/Sao_Paulo')::date and (d.start_time at time zone 'America/Sao_Paulo')::time < time '03:00'),
  'captura_ligada_ao_cron',   exists (select 1 from public.pokedex_progress_capture_run r join cron.job_run_details d on r.started_at between d.start_time and d.end_time join cron.job j on j.jobid = d.jobid and j.jobname = 'pokedex-progress-daily-capture' where r.status = 'COMPLETED' and d.status = 'succeeded' and r.reference_day = (clock_timestamp() at time zone 'America/Sao_Paulo')::date - 1 and (d.start_time at time zone 'America/Sao_Paulo')::date = r.reference_day + 1),
  'sem_captura_fora_do_job',  not exists (select 1 from public.pokedex_progress_capture_run r where not exists (select 1 from cron.job_run_details d join cron.job j on j.jobid = d.jobid and j.jobname = 'pokedex-progress-daily-capture' where r.started_at between d.start_time and coalesce(d.end_time, r.started_at))),
  'sem_tentativa_repetida',   not exists (select 1 from public.pokedex_progress_capture_run r group by r.reference_day having count(*) > 1),
  'execucao_valida',          exists (select 1 from public.pokedex_progress_capture_run r where r.status = 'COMPLETED' and r.reference_day = (clock_timestamp() at time zone 'America/Sao_Paulo')::date - 1),
  'dentro_da_janela',         (select bool_and((r.started_at at time zone 'America/Sao_Paulo')::date = r.reference_day + 1 and (r.started_at at time zone 'America/Sao_Paulo')::time < time '03:00') from public.pokedex_progress_capture_run r where r.status in ('COMPLETED', 'PARTIAL', 'FAILED')),
  'balanco',                  (select bool_and(r.expected_count = r.processed_count + r.skipped_count + r.failed_count + r.late_count) from public.pokedex_progress_capture_run r where r.status in ('COMPLETED', 'PARTIAL', 'FAILED')),
  'sem_falha',                not exists (select 1 from public.pokedex_progress_capture_run r where r.failed_count > 0 or r.late_count > 0 or r.status in ('PARTIAL', 'FAILED')),
  'uma_fotografia_inicial',   (select count(*) = (select max(r.processed_count) from public.pokedex_progress_capture_run r where r.status = 'COMPLETED') and bool_and(l.opens_coverage) from public.pokedex_progress_snapshot l),
  'cobertura_de_um_dia',      (select bool_and(k.covered_from = k.covered_to) from public.pokedex_progress_coverage k),
  'vetor_coerente',           not exists (select 1 from public.pokedex_progress_snapshot l where l.total_species <> (select coalesce(sum(x.species_count), 0) from public.pokedex_progress_snapshot_generation x where x.collection_id = l.collection_id and x.reference_day = l.reference_day and x.is_selected) or l.conquered_species <> (select coalesce(sum(x.conquered_count), 0) from public.pokedex_progress_snapshot_generation x where x.collection_id = l.collection_id and x.reference_day = l.reference_day and x.is_selected)),
  'r2f_job_intacto',          (select md5(j.command) || '|' || j.schedule || '|' || j.active::text from cron.job j where j.jobname = 'collection-completion-daily-capture') = '6b82e8d0501f1ac5f33bc34df381865c|5 3 * * *|true',
  'execucoes_captura',        (select count(*) from public.pokedex_progress_capture_run),
  'execucoes_job',            (select count(*) from cron.job_run_details d join cron.job j on j.jobid = d.jobid where j.jobname = 'pokedex-progress-daily-capture'),
  'ms_ultima',                (select round(extract(epoch from (r.finished_at - r.started_at)) * 1000) from public.pokedex_progress_capture_run r where r.status = 'COMPLETED' order by r.started_at desc limit 1),
  'job_ultimo_status',        (select d.status from cron.job_run_details d join cron.job j on j.jobid = d.jobid where j.jobname = 'pokedex-progress-daily-capture' order by d.start_time desc limit 1)
) as p8h_n1;
