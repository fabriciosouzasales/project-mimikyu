/*
================================================================
ROLLBACK_5421 — remove a leitura paginada dos exemplares classificados (CI-02B-4a).
Status......: PROPOSTA — NÃO EXECUTADA. Só com autorização expressa, pelo executor STD-005 (modo write).
Efeito......: remove só public.get_my_trade_groups(...) e public.get_my_trade_group_facets(text). Nenhum dado é
              tocado (a 5421 não grava nada); 5419, 5420 e as classificações dos titulares ficam intactas. As
              páginas Disponíveis para troca e Cartas protegidas deixam de carregar até a função voltar; o painel
              CI-02B-2 não depende da 5421.
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if to_regprocedure('public.get_my_trade_groups(text, text, uuid, text, text, text[], integer, integer)') is null
     or to_regprocedure('public.get_my_trade_group_facets(text)') is null then
    raise exception 'ROLLBACK 5421: a 5421 não está aplicada por inteiro';
  end if;
end
$pre$;

drop function public.get_my_trade_groups(text, text, uuid, text, text, text[], integer, integer);
drop function public.get_my_trade_group_facets(text);

do $chk$
begin
  if exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public' and p.proname in ('get_my_trade_groups', 'get_my_trade_group_facets')) then
    raise exception 'ROLLBACK 5421: resíduo após a reversão';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
