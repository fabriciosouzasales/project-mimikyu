/*
================================================================
ROLLBACK_5420 — remove a leitura enriquecida dos exemplares (CI-02B-1).
Status......: PROPOSTA — NÃO EXECUTADA. Só com autorização expressa, pelo executor STD-005 (modo write).
Efeito......: remove só public.get_my_trade_copy_details(uuid[]). Nenhum dado é tocado (a 5420 não grava nada);
              a 5419 e as classificações dos titulares ficam intactas. A interface CI-02B-2 deixa de identificar
              as cartas no painel até a função voltar.
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if to_regprocedure('public.get_my_trade_copy_details(uuid[])') is null then
    raise exception 'ROLLBACK 5420: a 5420 não está aplicada';
  end if;
end
$pre$;

drop function public.get_my_trade_copy_details(uuid[]);

do $chk$
begin
  if exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public' and p.proname = 'get_my_trade_copy_details') then
    raise exception 'ROLLBACK 5420: resíduo após a reversão';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
