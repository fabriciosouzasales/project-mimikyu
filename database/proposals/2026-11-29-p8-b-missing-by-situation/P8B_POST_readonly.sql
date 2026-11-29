/*
Pokédex P8-B — 5399+5400: POST SOMENTE LEITURA (um SELECT, modo gate). PASS = booleanos true e
dependencias_md5 igual ao do PRE (5204/5211 intocadas).
*/

select jsonb_build_object(
  'executor',                    current_user,
  'funcao_5399_md5_ok',               (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_missing_summary(uuid)')) = '3cdcf4f15a15a3e77be8ec7b7127ef28',
  'funcao_5399_definer_estavel',      (select p.prosecdef and p.provolatile = 's' and array['search_path=""'::text] <@ coalesce(p.proconfig, array[]::text[])
                                 from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_missing_summary(uuid)')),
  'funcao_5399_so_authenticated',     pg_catalog.has_function_privilege('authenticated', to_regprocedure('public.get_my_pokedex_missing_summary(uuid)'), 'EXECUTE')
                                and not pg_catalog.has_function_privilege('anon', to_regprocedure('public.get_my_pokedex_missing_summary(uuid)'), 'EXECUTE')
                                and not pg_catalog.has_function_privilege('service_role', to_regprocedure('public.get_my_pokedex_missing_summary(uuid)'), 'EXECUTE'),
  'funcao_5400_md5_ok',               (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)')) = '46175b6eb5e03da919cd23f02b16642a',
  'funcao_5400_definer_estavel',      (select p.prosecdef and p.provolatile = 's' and array['search_path=""'::text] <@ coalesce(p.proconfig, array[]::text[])
                                 from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)')),
  'funcao_5400_so_authenticated',     pg_catalog.has_function_privilege('authenticated', to_regprocedure('public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)'), 'EXECUTE')
                                and not pg_catalog.has_function_privilege('anon', to_regprocedure('public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)'), 'EXECUTE')
                                and not pg_catalog.has_function_privilege('service_role', to_regprocedure('public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)'), 'EXECUTE'),
  'dependencias_canonicas',      (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_positions(uuid, text, text, integer, integer)')) = '79d2cd331031b5c98c64f2c43ecb077f' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_bulk_link_preview(uuid, text)')) = '2bdd2a7513f91f0055c4609ba3113aa4',
  'dependencias_md5',            md5(coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_positions(uuid, text, text, integer, integer)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_bulk_link_preview(uuid, text)')), ''))
) as p8b_post;
