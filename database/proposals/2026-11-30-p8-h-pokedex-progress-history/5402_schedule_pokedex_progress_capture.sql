/*
================================================================
Projeto.....: Project Mimikyu
Query.......: 5402 - Agendamento diário da captura do progresso da Pokédex (P8-H)
Versão......: 1.0 (2026-11-30, P8-H rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Só depois da 5401 confirmada e da validação 5899 PASS, pelo
              executor por arquivo (P8H_SCHEDULE_MANIFEST.txt), com autorização própria.
O que faz...: agenda internal.capture_pokedex_progress() (5401) às 03h10 UTC = 00h10 de
              America/Sao_Paulo, todos os dias, como o papel que agenda (postgres, dono da rotina).
              Cinco minutos depois do job do R2-F (00h05): as duas rotinas não disputam a mesma
              janela de início e têm travas próprias. statement_timeout de 10 min só no comando.
              O primeiro fechamento válido é o da primeira execução depois desta migration; nada é
              capturado no momento do agendamento.
Não altera..: o job do R2-F (collection-completion-daily-capture) — conferido antes e depois.
Atomicidade.: cron.schedule grava em cron.job dentro desta transação; falha = nenhum job.
              Depois do COMMIT o job passa a rodar sozinho: a reversão é ROLLBACK_5402.sql
              (cron.unschedule), que preserva o histórico já gravado.
================================================================
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if exists (select 1 from cron.job j where j.jobname = 'pokedex-progress-daily-capture') then
    raise exception 'PRECHECK 5402: JÁ AGENDADO ou ESTADO DIVERGENTE';
  end if;
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_pokedex_progress(boolean)')) is distinct from '8e58debd709352e6c662605094c44864'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)')) is distinct from 'd48b7caba9c674c48fcf5de2790449a4' then
    raise exception 'PRECHECK 5402: 5401 ausente ou divergente';
  end if;
  if (select md5(j.command) from cron.job j where j.jobname = 'collection-completion-daily-capture') is distinct from '6b82e8d0501f1ac5f33bc34df381865c' then
    raise exception 'PRECHECK 5402: job do R2-F diferente do canônico';
  end if;
end;
$pre$;

select cron.schedule(
  'pokedex-progress-daily-capture',
  '10 3 * * *',
  $cron$ set statement_timeout = '10min'; select internal.capture_pokedex_progress(); $cron$
) is not null as agendado;

do $post$
begin
  if not exists (select 1 from cron.job j
                 where j.jobname = 'pokedex-progress-daily-capture' and j.schedule = '10 3 * * *' and j.active
                   and j.username = current_user and md5(j.command) = '1d7158ab6e9f5265f267a72c74b8371e') then
    raise exception 'POSTCHECK 5402: job ausente ou diferente do arquivo';
  end if;
  if (select md5(j.command) || '|' || j.schedule || '|' || j.active::text from cron.job j
      where j.jobname = 'collection-completion-daily-capture') is distinct from '6b82e8d0501f1ac5f33bc34df381865c|5 3 * * *|true' then
    raise exception 'POSTCHECK 5402: job do R2-F alterado';
  end if;
end;
$post$;

commit;
