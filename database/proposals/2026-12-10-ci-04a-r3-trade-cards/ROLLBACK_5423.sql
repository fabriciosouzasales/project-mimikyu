/*
ROLLBACK da 5423 — remove SÓ o que a 5423 criou: cinco funções e a tabela privada network_trade_match (registro
por entrada, sem dado de outra fundação). Nada da 5422 muda.
Gerado por build_r3.py (não editar). Só com autorização expressa, pelo executor (R3_ROLLBACK_MANIFEST.txt).
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if to_regclass('public.network_trade_match') is null
     or to_regprocedure('public.list_my_trade_cards(integer, integer)') is null or to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)') is null or to_regprocedure('public.search_my_wishlist_trade(uuid, text[])') is null or to_regprocedure('public.hide_my_wishlist_trade(uuid, uuid)') is null or to_regprocedure('public.network_trade_record(uuid, uuid, jsonb, text, boolean)') is null then
    raise exception 'ROLLBACK 5423: 5423 ausente ou incompleta — nada a desfazer';
  end if;
end
$pre$;

drop function public.list_my_trade_cards(integer, integer);
drop function public.search_my_wishlist_trade(uuid, text[]);
drop function public.hide_my_wishlist_trade(uuid, uuid);
drop function public.network_trade_cards_core(uuid, integer, integer);
drop function public.network_trade_record(uuid, uuid, jsonb, text, boolean);
drop table public.network_trade_match;

commit;
