/*
Pokédex P9-2 — 5403/5404: PRE SOMENTE LEITURA (um SELECT, modo gate). PASS = booleanos true.
dependencias_md5 = retrato das leituras vizinhas que a P9-2 NÃO altera (5261, 5363, 5204 e a leitura
do catálogo por espécie); deve ser igual no PRE e no POST.
*/

select jsonb_build_object(
  'executor',               current_user,
  'funcoes_ausentes',       to_regprocedure('public.get_my_species_inventory_items(integer, integer, integer, text)') is null and to_regprocedure('public.get_card_variant_species(uuid)') is null,
  'uma_especie_por_carta',  exists (select 1 from pg_catalog.pg_constraint c where c.conrelid = 'public.card_primary_species'::regclass and c.contype = 'p' and pg_catalog.pg_get_constraintdef(c.oid) = 'PRIMARY KEY (card_id)'),
  'alocacao_unica',         exists (select 1 from pg_catalog.pg_constraint c where c.conrelid = 'public.collection_allocation'::regclass and c.contype = 'u' and pg_catalog.pg_get_constraintdef(c.oid) = 'UNIQUE (physical_card_id)'),
  'mapa_sem_acesso_direto', (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.card_primary_species'::regclass) and not exists (select 1 from pg_catalog.pg_policies p where p.tablename = 'card_primary_species' and p.policyname <> 'catalog_admin_select'),
  'indices_do_caminho',     to_regclass('public.idx_card_primary_species_pokemon_species_id') is not null and to_regclass('public.ix_physical_card_inventory_variant') is not null and to_regclass('public.collection_allocation_physical_card_id_key') is not null,
  'vizinhas_canonicas',     (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_inventory_items(text, text, text, uuid, boolean, text, integer, integer, uuid, boolean)')) = '58f341e8f1255ac7dfc1258dc964a81b' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_inventory_item_copies(uuid, text)')) = '77abbb9a33f2cb46280925bade22dee5' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_positions(uuid, text, text, integer, integer)')) = '79d2cd331031b5c98c64f2c43ecb077f' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_catalog_cards_for_species(uuid, integer, integer)')) = '389e340e56a2c1c084e9012597690c08',
  'dependencias_md5',       md5(coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_inventory_items(text, text, text, uuid, boolean, text, integer, integer, uuid, boolean)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_inventory_item_copies(uuid, text)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_positions(uuid, text, text, integer, integer)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_catalog_cards_for_species(uuid, integer, integer)')), '')),
  'pode_criar',             pg_catalog.has_schema_privilege(current_user, 'public', 'CREATE')
) as p92_pre;
