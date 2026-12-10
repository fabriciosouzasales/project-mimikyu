/*
ROLLBACK_5422 — desfaz a 5422 por inteiro. Gerado por build_ci04a.py (não editar). NÃO EXECUTADO.
Execução só com autorização, pelo executor (CI04A_ROLLBACK_MANIFEST.txt: POST → ROLLBACK → PRE).
Recusa se a descoberta estiver aberta. Com a descoberta fechada as quatro tabelas estão vazias (o POST exige);
nada existente é tocado: só os objetos criados pela 5422 (13 funções, 4 tabelas, 1 índice).
*/
begin;

set local lock_timeout = '5s';

do $rb$
begin
  if public.network_discovery_open() then
    raise exception 'ROLLBACK 5422: descoberta aberta — RECUSAR';
  end if;
  if to_regclass('public.network_opportunity_reveal') is null then
    raise exception 'ROLLBACK 5422: não aplicada';
  end if;
end
$rb$;

drop function public.get_my_wishlist_opportunities(uuid, text[]);
drop function public.hide_my_wishlist_opportunity(uuid, uuid);
drop function public.unhide_my_wishlist_opportunity(uuid, uuid);
drop function public.list_my_hidden_wishlist_opportunities(uuid);
drop function public.network_reach_rank(text);
drop function public.network_band_rank(text);
drop function public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean);
drop function public.network_opportunity_blocked(uuid, uuid);
drop function public.network_eligible_participants();
drop function public.network_opportunity_core(uuid, uuid, text[], text);
drop function public.network_opportunity_hide_core(uuid, uuid, uuid);
drop function public.network_opportunity_unhide_core(uuid, uuid, uuid);
drop function public.network_opportunity_hidden_core(uuid, uuid);
drop table public.network_opportunity_view;
drop table public.network_opportunity_hidden;
drop table public.network_opportunity_reveal;
drop table public.network_opportunity_query;
drop index public.ix_physical_card_card_variant;

commit;
