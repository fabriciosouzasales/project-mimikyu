/*
Pokédex P8-B — 5399+5400: PRE SOMENTE LEITURA (um SELECT, modo gate). PASS = booleanos true.
Sem chave de barreira: as leituras novas não dependem da barreira 5389 (V1-13).
*/

select jsonb_build_object(
  'executor',                    current_user,
  'ausentes_5399_5400',          to_regprocedure('public.get_my_pokedex_missing_summary(uuid)') is null and to_regprocedure('public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)') is null,
  'dependencias_canonicas',      (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_positions(uuid, text, text, integer, integer)')) = '79d2cd331031b5c98c64f2c43ecb077f' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_bulk_link_preview(uuid, text)')) = '2bdd2a7513f91f0055c4609ba3113aa4',
  'dependencias_md5',            md5(coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_positions(uuid, text, text, integer, integer)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_bulk_link_preview(uuid, text)')), '')),
  'invariante_categoria',        exists (select 1 from pg_catalog.pg_trigger t where t.tgrelid = to_regclass('public.card_primary_species') and t.tgname = 'trg_010_enforce_card_primary_species_category' and not t.tgisinternal),
  'pode_criar_em_public',        pg_catalog.has_schema_privilege(current_user, 'public', 'CREATE')
) as p8b_pre;
