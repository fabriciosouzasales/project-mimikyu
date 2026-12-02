/*
================================================================
Projeto.....: Project Mimikyu
Query.......: R5402 - Pausa da captura do progresso da Pokédex (remove só o agendamento da 5402)
Status......: PROPOSTA — NÃO EXECUTADA. Só com autorização específica e com a 5402 confirmada.
Efeito......: a captura diária para; o histórico já gravado (fotografias, vetor, cobertura e
              execuções) é PRESERVADO e continua legível pelo titular. Os dias seguintes ficam sem
              cobertura (lacuna honesta). Reagendar = nova execução da 5402 (o primeiro fechamento
              depois disso abre novo intervalo de cobertura). Não toca o job do R2-F.
Limite......: se uma execução do job estiver em andamento, ela termina normalmente (cron.unschedule
              não interrompe processo em curso); a pausa vale a partir da próxima.
================================================================
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if not exists (select 1 from cron.job j where j.jobname = 'pokedex-progress-daily-capture' and md5(j.command) = '1d7158ab6e9f5265f267a72c74b8371e') then
    raise exception 'PRECHECK R5402: job ausente ou diferente do canônico';
  end if;
end;
$pre$;

select cron.unschedule('pokedex-progress-daily-capture') as removido;

do $post$
begin
  if exists (select 1 from cron.job j where j.jobname = 'pokedex-progress-daily-capture') then
    raise exception 'POSTCHECK R5402: job ainda existe';
  end if;
  if (select md5(j.command) || '|' || j.schedule || '|' || j.active::text from cron.job j
      where j.jobname = 'collection-completion-daily-capture') is distinct from '6b82e8d0501f1ac5f33bc34df381865c|5 3 * * *|true' then
    raise exception 'POSTCHECK R5402: job do R2-F alterado';
  end if;
end;
$post$;

commit;
