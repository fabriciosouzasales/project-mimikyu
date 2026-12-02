/*
Pokédex P8-H — N2: segundo fechamento real e rotina diária de acompanhamento. SOMENTE LEITURA, um
SELECT (modo gate). Só contagens, datas, estados e códigos. PASS = booleanos true.
v1.1 (correção B2 da auditoria): cada dia de referência fechado precisa ter exatamente UMA execução
bem-sucedida do job pokedex-progress-daily-capture (mesmo comando e papel, dentro da janela) e
exatamente uma captura COMPLETED iniciada dentro dela; nenhuma captura fora do job; nenhuma execução
do job falhada. Mesmo limite da N1: ligação temporal (sem pid gravado na captura); por isso o
controle operacional "nenhuma execução manual da rotina" vale até N2. Depois de N2, a mesma consulta
serve de verificação periódica.
*/

select jsonb_build_object(
  'executor',                  current_user,
  'job_conforme',              exists (select 1 from cron.job j where j.jobname = 'pokedex-progress-daily-capture' and j.active and j.schedule = '10 3 * * *' and j.username = current_user and md5(j.command) = '1d7158ab6e9f5265f267a72c74b8371e'),
  'job_sem_falha',             not exists (select 1 from cron.job_run_details d join cron.job j on j.jobid = d.jobid where j.jobname = 'pokedex-progress-daily-capture' and d.status = 'failed'),
  'job_conforme_em_todas',     not exists (select 1 from cron.job_run_details d join cron.job j on j.jobid = d.jobid where j.jobname = 'pokedex-progress-daily-capture' and (d.username <> current_user or md5(d.command) <> '1d7158ab6e9f5265f267a72c74b8371e' or (d.start_time at time zone 'America/Sao_Paulo')::time >= time '03:00')),
  'uma_execucao_job_por_dia',  not exists (select 1 from cron.job_run_details d join cron.job j on j.jobid = d.jobid where j.jobname = 'pokedex-progress-daily-capture' group by (d.start_time at time zone 'America/Sao_Paulo')::date having count(*) > 1),
  'cada_dia_ligado_ao_job',    not exists (select 1 from public.pokedex_progress_capture_run r where r.status in ('COMPLETED', 'PARTIAL', 'FAILED') and (select count(*) from cron.job_run_details d join cron.job j on j.jobid = d.jobid and j.jobname = 'pokedex-progress-daily-capture' where d.status = 'succeeded' and r.started_at between d.start_time and d.end_time and (d.start_time at time zone 'America/Sao_Paulo')::date = r.reference_day + 1) <> 1),
  'cada_job_com_uma_captura',  not exists (select 1 from cron.job_run_details d join cron.job j on j.jobid = d.jobid and j.jobname = 'pokedex-progress-daily-capture' where d.status = 'succeeded' and (select count(*) from public.pokedex_progress_capture_run r where r.started_at between d.start_time and d.end_time) <> 1),
  'sem_captura_fora_do_job',   not exists (select 1 from public.pokedex_progress_capture_run r where not exists (select 1 from cron.job_run_details d join cron.job j on j.jobid = d.jobid and j.jobname = 'pokedex-progress-daily-capture' where r.started_at between d.start_time and coalesce(d.end_time, r.started_at))),
  'dois_fechamentos_pelo_job', (select count(*) >= 2 from public.pokedex_progress_capture_run r join cron.job_run_details d on r.started_at between d.start_time and d.end_time join cron.job j on j.jobid = d.jobid and j.jobname = 'pokedex-progress-daily-capture' where r.status = 'COMPLETED' and d.status = 'succeeded'),
  'ultimo_dia_coberto',        (select bool_and(k.covered_to = (clock_timestamp() at time zone 'America/Sao_Paulo')::date - 1) from public.pokedex_progress_coverage k where (k.collection_id, k.covered_to) in (select k2.collection_id, max(k2.covered_to) from public.pokedex_progress_coverage k2 group by k2.collection_id)),
  'um_fechamento_por_dia',     not exists (select 1 from public.pokedex_progress_capture_run r where r.status in ('COMPLETED', 'PARTIAL') group by r.reference_day having count(*) > 1),
  'execucoes_validas',         (select count(*) >= 2 from public.pokedex_progress_capture_run r where r.status = 'COMPLETED'),
  'sem_falha',                 not exists (select 1 from public.pokedex_progress_capture_run r where r.failed_count > 0 or r.late_count > 0 or r.status in ('PARTIAL', 'FAILED')),
  'vetor_coerente',            not exists (select 1 from public.pokedex_progress_snapshot l where l.total_species <> (select coalesce(sum(x.species_count), 0) from public.pokedex_progress_snapshot_generation x where x.collection_id = l.collection_id and x.reference_day = l.reference_day and x.is_selected) or l.conquered_species <> (select coalesce(sum(x.conquered_count), 0) from public.pokedex_progress_snapshot_generation x where x.collection_id = l.collection_id and x.reference_day = l.reference_day and x.is_selected)),
  'nenhuma_fotografia_orfa',   not exists (select 1 from public.pokedex_progress_snapshot l where not exists (select 1 from public.pokedex_progress_coverage k where k.collection_id = l.collection_id and l.reference_day between k.covered_from and k.covered_to)),
  'r2f_job_intacto',           (select md5(j.command) || '|' || j.schedule || '|' || j.active::text from cron.job j where j.jobname = 'collection-completion-daily-capture') = '6b82e8d0501f1ac5f33bc34df381865c|5 3 * * *|true',
  'intervalos_max_por_colecao',(select max(n) from (select count(*) as n from public.pokedex_progress_coverage group by collection_id) z),
  'fotografias',               (select count(*) from public.pokedex_progress_snapshot),
  'linhas_vetor',              (select count(*) from public.pokedex_progress_snapshot_generation),
  'execucoes_job',             (select count(*) from cron.job_run_details d join cron.job j on j.jobid = d.jobid where j.jobname = 'pokedex-progress-daily-capture'),
  'ms_ultima',                 (select round(extract(epoch from (r.finished_at - r.started_at)) * 1000) from public.pokedex_progress_capture_run r where r.status = 'COMPLETED' order by r.started_at desc limit 1)
) as p8h_n2;
