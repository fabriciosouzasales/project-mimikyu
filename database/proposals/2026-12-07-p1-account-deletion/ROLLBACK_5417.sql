/*
P1 / 5417 — ROLLBACK (fora do manifesto; só com autorização expressa). Só sem pedidos e sem evidência já
desvinculada de conta; com dados, PARA sem alterar nada. Gerado por build_p1.py (não editar).
*/
begin;

set local lock_timeout = '5s';

do $rb$
begin
  if exists (select 1 from public.account_deletion_request)
     or exists (select 1 from public.platform_guardian_consent g where g.minor_user_id is null or g.minor_user_ref is not null) then
    raise exception 'ROLLBACK 5417: há pedidos ou evidências de contas encerradas; nada foi alterado.';
  end if;
end
$rb$;

drop function public.p1_purge_expired_evidence(text);
drop function public.p1_complete_account_deletion(bigint, text);
drop function public.p1_purge_account_data(bigint, text, text);
drop function public.p1_cancel_account_deletion(bigint, text, text);
drop function public.p1_suspend_account(text, text, date, text, integer);
drop function public.p1_user_ref(uuid);
drop table public.account_deletion_request;

alter table public.platform_guardian_consent drop constraint fk_platform_guardian_consent_minor;
alter table public.platform_guardian_consent
  drop constraint chk_platform_guardian_consent_subject,
  drop constraint chk_platform_guardian_consent_ref,
  drop column minor_user_ref,
  drop column account_closed_at,
  drop column retain_until,
  alter column minor_user_id set not null,
  add constraint fk_platform_guardian_consent_minor foreign key (minor_user_id)
    references auth.users (id) on update restrict on delete cascade;

notify pgrst, 'reload schema';

commit;
