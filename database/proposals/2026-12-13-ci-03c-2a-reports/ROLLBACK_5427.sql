/*
ROLLBACK da 5427 — SÓ PARA A JANELA SEM DADOS: admissível apenas enquanto não existe nenhuma denúncia, caso, evidência,
anotação, registro de auditoria, moderador ou evento de papel. Com dados, RECUSA e nada muda: a recuperação passa a ser
por correção progressiva (nova migration), nunca por rollback, porque apagar as tabelas destruiria denúncias, evidências
e a trilha de auditoria. Na janela sem dados: remove o agendamento, as vinte funções e as sete tabelas (vazias).
A 5427 não substitui funções homologadas: nada a restaurar. Gerado por build_ci03c2a.py (não editar).
Só com autorização expressa (CI03C2A_ROLLBACK_MANIFEST.txt, depois da guarda).
*/
begin;

set local lock_timeout = '5s';

-- Trava antes de conferir: nenhuma denúncia ou concessão nova entra entre a conferência e as remoções.
lock table public.network_moderator, public.network_moderator_event, public.network_case, public.network_report, public.network_report_evidence, public.network_case_note, public.network_moderation_access in share row exclusive mode;

do $pre$
begin
  if to_regclass('public.network_moderator') is null or to_regclass('public.network_moderator_event') is null or to_regclass('public.network_case') is null or to_regclass('public.network_report') is null or to_regclass('public.network_report_evidence') is null or to_regclass('public.network_case_note') is null or to_regclass('public.network_moderation_access') is null
     or to_regprocedure('public.report_message(uuid, uuid, text, text, uuid)') is null then
    raise exception 'ROLLBACK 5427: 5427 ausente ou incompleta — nada a desfazer';
  end if;
  -- Proteção de denúncias, evidências e auditoria: com qualquer dado, o rollback destrutivo é RECUSADO.
  if not (not exists (select 1 from public.network_moderator) and not exists (select 1 from public.network_moderator_event) and not exists (select 1 from public.network_case) and not exists (select 1 from public.network_report) and not exists (select 1 from public.network_report_evidence) and not exists (select 1 from public.network_case_note) and not exists (select 1 from public.network_moderation_access)) then
    raise exception 'ROLLBACK 5427 RECUSADO: existem denúncias, evidências, auditoria ou papéis de moderação — usar correção progressiva (nova migration)';
  end if;
end
$pre$;

select cron.unschedule('network-reports-daily-purge');

drop function public.report_collector(text, uuid, text, text, uuid);
drop function public.report_message(uuid, uuid, text, text, uuid);
drop function public.list_my_reports(integer, integer);
drop function public.moderation_whoami();
drop function public.moderation_list_cases(text, integer, integer);
drop function public.moderation_get_case(uuid, text);
drop function public.moderation_start_review(uuid, text);
drop function public.moderation_set_priority(uuid, text, text);
drop function public.moderation_get_evidence(uuid, uuid, text);
drop function public.moderation_reveal_reporter(uuid, uuid, text);
drop function public.moderation_add_note(uuid, text);
drop function public.moderation_close_case(uuid, text);
drop function public.moderation_indicators();
drop function public.admin_grant_network_moderator(uuid, boolean, text);
drop function public.admin_revoke_network_moderator(uuid, text);
drop function public.network_report_priority(text);
drop function public.network_is_moderator(uuid);
drop function public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb);
drop function public.network_moderation_log(uuid, uuid, uuid, text, text);
drop function public.network_report_purge();
drop table public.network_report_evidence;
drop table public.network_case_note;
drop table public.network_report;
drop table public.network_case;
drop table public.network_moderation_access;
drop table public.network_moderator_event;
drop table public.network_moderator;

commit;
