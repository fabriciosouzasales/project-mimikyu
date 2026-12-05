/*
================================================================
Projeto.....: Project Mimikyu
Query.......: 5406 - F1-A1: agendamento da captura diária, criado DESATIVADO
Versão......: 1.0 (2026-12-04, DASH-V1-F1-A1-BUILD-01, rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Depende da 5405. O job nasce active = false; ativar só com
              F1A1_ACTIVATE_JOB.sql, por decisão própria (etapa 4).
Horário.....: a cada 15 minutos, das 03h às 06h45 GMT (cron.timezone) = 00:00-03:45 em Brasília. A própria rotina decide:
              antes de 00:15 OUTSIDE_WINDOW; 00:15-02:59 tentativa; a partir de 03:00 fecha o dia (GAP).
              Não colide com R2-F (00:05) nem P8-H (00:10): a primeira tentativa útil é 00:15.
================================================================
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture') then
    raise exception 'PRECHECK 5406: JÁ AGENDADO ou ESTADO DIVERGENTE';
  end if;
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_capture(text)')) is distinct from '05140feed4abf75cac157a93e48db6d7' then
    raise exception 'PRECHECK 5406: 5405 ausente ou divergente';
  end if;
  if pg_catalog.current_setting('cron.timezone', true) is distinct from 'GMT' then
    raise exception 'PRECHECK 5406: cron.timezone diferente de GMT';
  end if;
end;
$pre$;

select cron.alter_job(
  cron.schedule(
    'f1-reference-daily-capture',
    '*/15 3-6 * * *',
    $cron$ set statement_timeout = '10min'; select internal.f1_capture('RUN'); $cron$),
  active := false) is null as agendado_desativado;

do $post$
begin
  if not exists (select 1 from cron.job j
                 where j.jobname = 'f1-reference-daily-capture' and j.schedule = '*/15 3-6 * * *' and not j.active
                   and j.username = current_user and md5(j.command) = '8a09133bb9cb413dc0df286f734f67b5') then
    raise exception 'POSTCHECK 5406: job ausente, ativo ou diferente do arquivo';
  end if;
end;
$post$;

commit;
