/*
CI-01B-1 — ROLLBACK da 5409 (proposto; só com autorização). Recusa se houver qualquer participação,
autorização, histórico ou texto cadastrado (dado do usuário e trilha de consentimento não são apagados
como efeito colateral de rollback). Não toca na 5408.
*/

begin;

do $guard$
begin
  if to_regclass('public.network_participation') is not null
     and (exists (select 1 from public.network_participation)
          or exists (select 1 from public.network_consent)
          or exists (select 1 from public.network_consent_event)
          or exists (select 1 from public.network_consent_document)) then
    raise exception 'ROLLBACK CI-01B-1 recusado: existem dados da rede';
  end if;
end
$guard$;

drop function if exists public.get_my_network_status();
drop function if exists public.save_my_network_profile(text, text);
drop function if exists public.grant_my_network_consent(text, text);
drop function if exists public.revoke_my_network_consent(text);
drop function if exists public.activate_my_network_participation();
drop function if exists public.pause_my_network_participation();
drop function if exists public.resume_my_network_participation();
drop function if exists public.leave_my_network_participation();
drop function if exists public.network_apply(uuid, text);
drop function if exists public.network_status_for(uuid);
drop table if exists public.network_consent_event;
drop table if exists public.network_consent;
drop table if exists public.network_participation;
drop table if exists public.network_consent_document;
drop function if exists public.network_nickname_normalize(text);
drop function if exists public.network_nickname_key(text);
drop function if exists public.network_nickname_issue(text);
drop function if exists public.network_missing_requirements(boolean, boolean, text, text, text[], text[]);
drop function if exists public.network_derived_status(text, text[]);
drop function if exists public.network_effective_reach(text, text, boolean);
drop function if exists public.network_transition(text, text);
drop function if exists public.network_discovery_open();

do $chk$
begin
  if to_regclass('public.network_participation') is not null
     or to_regclass('public.network_consent_document') is not null
     or to_regprocedure('public.network_nickname_issue(text)') is not null
     or to_regprocedure('public.get_my_network_status()') is not null then
    raise exception 'ROLLBACK CI-01B-1: objeto ainda existe';
  end if;
  if to_regclass('public.collector_location') is null then
    raise exception 'ROLLBACK CI-01B-1: 5408 afetada';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
