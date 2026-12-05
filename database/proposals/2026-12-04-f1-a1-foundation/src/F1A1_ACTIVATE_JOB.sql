/*
F1-A1 — etapa 4: ATIVAR o job f1-reference-daily-capture (5406). Escrita mínima: só active = true.
Executar somente com a etapa 3 aprovada e autorização própria. Reversão operacional: o mesmo
comando com active := false (F1A1_DEACTIVATE_JOB.sql), sem perda de dados.
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if not exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture' and not j.active
                 and j.schedule = '*/15 3-6 * * *' and md5(j.command) = '__MD5_JOB__') then
    raise exception 'PRECHECK ATIVAÇÃO: job ausente, já ativo ou diferente do arquivo';
  end if;
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_capture(text)')) is distinct from '__MD5_FN_CAPTURE__' then
    raise exception 'PRECHECK ATIVAÇÃO: rotina divergente';
  end if;
end;
$pre$;

select cron.alter_job((select j.jobid from cron.job j where j.jobname = 'f1-reference-daily-capture'), active := true) is null as ativado;

do $post$
begin
  if not exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture' and j.active and md5(j.command) = '__MD5_JOB__') then
    raise exception 'POSTCHECK ATIVAÇÃO: job não ficou ativo';
  end if;
end;
$post$;

commit;
