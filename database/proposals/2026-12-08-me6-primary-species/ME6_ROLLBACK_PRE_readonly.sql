/*
ME6-SPECIES-RECOVERY-02 — gate próprio do rollback, SOMENTE LEITURA (um SELECT, modo gate). GERADO por build_me6.py.
Independe do POST completo: só exige que a ME6 tenha exatamente as 114 linhas da operação 2278 e nenhuma outra.
As chaves *_md5 são as mesmas do PRE, que roda depois do rollback (nada colateral pode mudar).
*/
select jsonb_build_object(
  'executor', current_user,
  'me6_so_operacao_2278', (select count(*) filter (where x.source_evidence->>'operation' = '2278') = 114
                                   and count(*) = 114
                              from public.card_primary_species x join (public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id) on c.id = x.card_id),
  'catalogo_me6_md5', (select md5(coalesce(string_agg(c.id::text || '/' || c.collector_number || '/' || c.name || '/' || cc.code || '/' || c.is_active::text, ',' order by c.id::text), '')) from public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id),
  'cps_fora_me6_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.card_primary_species x where not exists (select 1 from public.card c join public.card_set s on s.id = c.card_set_id where c.id = x.card_id and s.code = 'ME6')),
  'exemplares_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.physical_card x),
  'alocacoes_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.collection_allocation x),
  'vinculos_pokedex_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.collection_pokedex_position_assignment x),
  'bolsos_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.collection_layout_slot_assignment x),
  'colecoes_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.collection x),
  'locais_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.storage_container x),
  'funcoes_md5', (select md5(coalesce(string_agg(p.oid::regprocedure::text || '/' || md5(p.prosrc) || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ';'), ''), ',' order by p.oid::regprocedure::text), '')) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in ('get_my_pokedex_positions', 'get_my_pokedex_link_candidates', 'admin_resolve_card_primary_species', 'resolve_card_primary_species_bulk', 'resolve_card_primary_species_for_catalog_import_job', 'auto_assign_pokedex_position_species_match')),
  'gatilhos_md5', (select md5(coalesce(string_agg(t.tgrelid::regclass::text || '/' || t.tgname || '/' || t.tgenabled::text || '/' || t.tgfoid::regproc::text, ',' order by t.tgrelid::regclass::text, t.tgname), '')) from pg_catalog.pg_trigger t where not t.tgisinternal and t.tgrelid in ('public.card_primary_species'::regclass, 'public.collection_allocation'::regclass, 'public.collection_pokedex_position_assignment'::regclass))
) as me6_rollback_pre;
