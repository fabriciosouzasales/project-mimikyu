/*
Pokédex P9-2 — REVERSÃO da 5403/5404 (proporcional: só as duas funções de leitura; nenhuma tabela,
dado, permissão de terceiros ou função existente é tocada). Usar só com autorização, se a P9-2 for
abandonada antes da interface depender delas.
*/

begin;

drop function if exists public.get_my_species_inventory_items(integer, integer, integer, text);
drop function if exists public.get_card_variant_species(uuid);

do $chk$
begin
  if to_regprocedure('public.get_my_species_inventory_items(integer, integer, integer, text)') is not null
     or to_regprocedure('public.get_card_variant_species(uuid)') is not null then
    raise exception 'ROLLBACK P9-2: função ainda existe';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
