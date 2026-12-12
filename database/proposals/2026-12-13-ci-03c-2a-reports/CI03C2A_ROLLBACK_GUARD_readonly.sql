/*
5427 — GUARDA DO ROLLBACK, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c2a.py (não editar).
Passo 2 do CI03C2A_ROLLBACK_MANIFEST.txt: o executor para se qualquer booleano for false. Todos true = nenhuma denúncia,
caso, evidência, anotação, registro de auditoria, moderador ou evento de papel — só então o rollback destrutivo pode
seguir. Caso contrário: NÃO há rollback; a recuperação é por correção progressiva (nova migration).
A mesma condição é reconferida dentro da transação do rollback, com as tabelas travadas.
*/

select jsonb_build_object(
  'executor', current_user,
  'sem_moderator', not exists (select 1 from public.network_moderator),
  'sem_moderator_event', not exists (select 1 from public.network_moderator_event),
  'sem_case', not exists (select 1 from public.network_case),
  'sem_report', not exists (select 1 from public.network_report),
  'sem_report_evidence', not exists (select 1 from public.network_report_evidence),
  'sem_case_note', not exists (select 1 from public.network_case_note),
  'sem_moderation_access', not exists (select 1 from public.network_moderation_access)
) as ci03c2a_rollback_guard;
