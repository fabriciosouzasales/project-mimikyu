/*
ROLLBACK 5406 — remove o job f1-reference-daily-capture. Não apaga dados. Executar antes do
ROLLBACK_5405. Nunca automático.
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if not exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture' and md5(j.command) = '8a09133bb9cb413dc0df286f734f67b5') then
    raise exception 'PRECHECK R5406: job ausente ou diferente do arquivo';
  end if;
end;
$pre$;

select cron.unschedule('f1-reference-daily-capture') as removido;

do $post$
begin
  if exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture') then
    raise exception 'POSTCHECK R5406: job continua agendado';
  end if;
end;
$post$;

commit;
