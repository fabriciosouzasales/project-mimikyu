/*
F1-A1 — reversão operacional: DESATIVAR o job (active = false). Não apaga referências, saídas nem
verificações; os gatilhos de inventário continuam registrando saídas. Dias seguintes ficam sem
registro (lacuna) até a reativação.
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if not exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture' and md5(j.command) = '8a09133bb9cb413dc0df286f734f67b5') then
    raise exception 'PRECHECK DESATIVAÇÃO: job ausente ou diferente do arquivo';
  end if;
end;
$pre$;

select cron.alter_job((select j.jobid from cron.job j where j.jobname = 'f1-reference-daily-capture'), active := false) is null as desativado;

do $post$
begin
  if exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture' and j.active) then
    raise exception 'POSTCHECK DESATIVAÇÃO: job continua ativo';
  end if;
end;
$post$;

commit;
