/*
5426 — GUARDA DO ROLLBACK, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c1.py (não editar).
Passo 2 do CI03C1_ROLLBACK_MANIFEST.txt: o executor para se qualquer booleano for false. Todos true = nenhum bloqueio
(ativo ou desfeito retido), nenhuma marca de conversa e nenhuma conexão encerrada por bloqueio — só então o rollback
destrutivo pode seguir. Caso contrário: NÃO há rollback; a recuperação é por correção progressiva (nova migration).
A mesma condição é reconferida dentro da transação do rollback, com as tabelas travadas.
*/

select jsonb_build_object(
  'executor', current_user,
  'sem_bloqueios', not exists (select 1 from public.network_block),
  'sem_marcas', not exists (select 1 from public.network_conversation_block),
  'sem_conexoes_bloqueadas', not exists (select 1 from public.network_connection n where n.end_reason = 'BLOCKED')
) as ci03c1_rollback_guard;
