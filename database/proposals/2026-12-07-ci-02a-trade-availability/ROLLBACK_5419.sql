/*
================================================================
ROLLBACK_5419 — remove a fundação da disponibilidade de exemplares (CI-02A).
Status......: PROPOSTA — NÃO EXECUTADA. Só com autorização expressa, pelo executor STD-005 (modo write).
Efeito......: retira os quatro gatilhos P7 de collection_allocation e collection_layout_slot_assignment, as duas
              tabelas (com o gatilho de integridade) e as onze funções da 5419. Nada mais muda: alocações,
              bolsos, exemplares, coleções e Rede ficam como estão.
Proteção....: se algum titular já classificou exemplares, a reversão APAGA essas escolhas. Por isso recusa,
              salvo confirmação explícita na mesma sessão:
                select set_config('mmkyu.rollback_5419', 'DESCARTAR_CLASSIFICACOES', false);
              Sem classificação nenhuma (estado logo após a 5419), roda sem confirmação.
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if to_regclass('public.trade_availability') is null or to_regclass('public.trade_availability_revocation') is null then
    raise exception 'ROLLBACK 5419: a 5419 não está aplicada';
  end if;
  if (exists (select 1 from public.trade_availability) or exists (select 1 from public.trade_availability_revocation))
     and coalesce(current_setting('mmkyu.rollback_5419', true), '') <> 'DESCARTAR_CLASSIFICACOES' then
    raise exception 'ROLLBACK 5419: há classificações de titulares; a reversão as apagaria — confirmar explicitamente (ver cabeçalho)';
  end if;
end
$pre$;

drop trigger trg_trade_revoke_on_allocation_insert on public.collection_allocation;
drop trigger trg_trade_revoke_on_allocation_update on public.collection_allocation;
drop trigger trg_trade_revoke_on_slot_insert on public.collection_layout_slot_assignment;
drop trigger trg_trade_revoke_on_slot_update on public.collection_layout_slot_assignment;

drop function public.set_my_trade_classification(uuid[], text);
drop function public.get_my_trade_overview();
drop function public.get_my_trade_candidates(text, uuid, integer);
drop function public.get_my_trade_classified(text, uuid, integer);
drop function public.get_my_trade_states(uuid[]);
drop function public.get_my_trade_revocations(integer);
drop function public.dismiss_my_trade_revocations(uuid[]);
drop function public.trade_candidates(uuid, text);
drop function public.trade_copy_flags(uuid);

drop table public.trade_availability_revocation;
drop table public.trade_availability;

drop function public.trade_availability_revoke_on_organize();
drop function public.trade_availability_guard();

do $chk$
begin
  if to_regclass('public.trade_availability') is not null
     or to_regclass('public.trade_availability_revocation') is not null
     or exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                 where n.nspname = 'public' and (p.proname like '%my\_trade\_%' or p.proname like 'trade\_%'))
     or exists (select 1 from pg_catalog.pg_trigger t where t.tgname like 'trg\_trade\_%') then
    raise exception 'ROLLBACK 5419: resíduo após a reversão';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
