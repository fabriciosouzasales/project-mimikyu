/*
5428 — GUARDA DO ROLLBACK, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c2b.py (não editar).
Passo 2 do CI03C2B_ROLLBACK_MANIFEST.txt: o executor para se qualquer booleano for false. Todos true = nenhum revisor,
decisão, evento, recurso, pedido de retorno, aviso, preservação ou registro de auditoria da 5428, e nenhum caso encerrado
com ação — só então o rollback destrutivo pode seguir. Caso contrário: NÃO há rollback; correção progressiva.
A mesma condição é reconferida dentro da transação do rollback, com as tabelas travadas.
*/

select jsonb_build_object(
  'executor', current_user,
  'sem_reviewer', not exists (select 1 from public.network_reviewer),
  'sem_decision', not exists (select 1 from public.network_decision),
  'sem_decision_event', not exists (select 1 from public.network_decision_event),
  'sem_appeal', not exists (select 1 from public.network_appeal),
  'sem_return_request', not exists (select 1 from public.network_return_request),
  'sem_moderation_notice', not exists (select 1 from public.network_moderation_notice),
  'sem_evidence_hold', not exists (select 1 from public.network_evidence_hold),
  'sem_sanction_audit', not exists (select 1 from public.network_sanction_audit),
  'sem_caso_com_acao', not exists (select 1 from public.network_case c where c.close_reason = 'ACTION'),
  'sem_revogacao_por_moderacao', not exists (select 1 from public.network_consent_event e where e.reason = 'MODERATION')
) as ci03c2b_rollback_guard;
