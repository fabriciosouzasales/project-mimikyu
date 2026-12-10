/*
5422 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci04a.py (não editar).
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o POST (nada existente muda).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', to_regclass('public.network_opportunity_query') is null and to_regclass('public.network_opportunity_reveal') is null and to_regclass('public.network_opportunity_hidden') is null and to_regclass('public.network_opportunity_view') is null
    and to_regclass('public.ix_physical_card_card_variant') is null
    and to_regprocedure('public.get_my_wishlist_opportunities(uuid, text[])') is null and to_regprocedure('public.hide_my_wishlist_opportunity(uuid, uuid)') is null and to_regprocedure('public.unhide_my_wishlist_opportunity(uuid, uuid)') is null and to_regprocedure('public.list_my_hidden_wishlist_opportunities(uuid)') is null and to_regprocedure('public.network_reach_rank(text)') is null and to_regprocedure('public.network_band_rank(text)') is null and to_regprocedure('public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean)') is null and to_regprocedure('public.network_opportunity_blocked(uuid, uuid)') is null and to_regprocedure('public.network_eligible_participants()') is null and to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)') is null and to_regprocedure('public.network_opportunity_hide_core(uuid, uuid, uuid)') is null and to_regprocedure('public.network_opportunity_unhide_core(uuid, uuid, uuid)') is null and to_regprocedure('public.network_opportunity_hidden_core(uuid, uuid)') is null,
  'dependencias',
    to_regclass('public.trade_availability') is not null
    and to_regclass('public.card_wishlist_entry') is not null
    and to_regclass('public.collector_location') is not null
    and to_regclass('public.geo_br_municipality_point') is not null
    and to_regclass('public.user_age_profile') is not null
    and to_regprocedure('public.network_status_for(uuid)') is not null
    and to_regprocedure('public.network_effective_reach(text, text, boolean)') is not null
    and to_regprocedure('public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision)') is not null
    and to_regprocedure('public.network_distance_band(jsonb)') is not null
    and to_regprocedure('public.platform_age_band(integer)') is not null
    and to_regprocedure('public.platform_age_years(integer, integer, date)') is not null,
  'escala_condicao', (select string_agg(c.code || ':' || c.condition_order, ',' order by c.condition_order) from public.card_condition c)
    = 'M:1,NM:2,LP:3,MP:4,HP:5,DMG:6',
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'documentos_rede_publicados', (select count(*) from public.network_consent_document d where d.status = 'PUBLISHED'
                                   and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3,
  'funcoes_existentes_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and (p.proname like 'network\_%' or p.proname like '%trade%' or p.proname like '%wishlist%'
            or p.proname like 'platform\_age%')
       and p.proname not in ('get_my_wishlist_opportunities', 'hide_my_wishlist_opportunity', 'unhide_my_wishlist_opportunity', 'list_my_hidden_wishlist_opportunities', 'network_reach_rank', 'network_band_rank', 'network_pair_in_reach', 'network_opportunity_blocked', 'network_eligible_participants', 'network_opportunity_core', 'network_opportunity_hide_core', 'network_opportunity_unhide_core', 'network_opportunity_hidden_core')), '')),
  'dados_rede_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_participation x), '')
                     || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_consent x), '')
                     || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_consent_document x), '')
                     || coalesce((select string_agg(x::text, ',' order by x::text) from public.collector_location x), '')),
  'dados_troca_desejos_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.trade_availability x), '')
                     || coalesce((select string_agg(x::text, ',' order by x::text) from public.card_wishlist_entry x), '')),
  'exemplares_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.physical_card x), '')),
  'estrutura_existente_md5', md5(coalesce((
    select string_agg(t.k, ',' order by t.k) from (
      select 'col:' || a.attrelid::regclass::text || '.' || a.attname || ':' || format_type(a.atttypid, a.atttypmod)
             || ':' || a.attnotnull::text || ':' || coalesce(pg_catalog.pg_get_expr(ad.adbin, ad.adrelid), '') as k
        from pg_catalog.pg_attribute a
        left join pg_catalog.pg_attrdef ad on ad.adrelid = a.attrelid and ad.adnum = a.attnum
       where a.attrelid = any (array['public.physical_card'::regclass, 'public.trade_availability'::regclass, 'public.card_wishlist_entry'::regclass, 'public.inventory'::regclass, 'public.card_condition'::regclass, 'public.language'::regclass, 'public.network_participation'::regclass, 'public.network_consent'::regclass, 'public.network_consent_document'::regclass, 'public.collector_location'::regclass, 'public.user_age_profile'::regclass, 'public.geo_br_municipality'::regclass, 'public.geo_br_municipality_point'::regclass, 'public.geo_br_federative_unit'::regclass]) and a.attnum > 0 and not a.attisdropped
      union all
      select 'con:' || k.conrelid::regclass::text || '.' || k.conname || ':' || pg_catalog.pg_get_constraintdef(k.oid)
        from pg_catalog.pg_constraint k where k.conrelid = any (array['public.physical_card'::regclass, 'public.trade_availability'::regclass, 'public.card_wishlist_entry'::regclass, 'public.inventory'::regclass, 'public.card_condition'::regclass, 'public.language'::regclass, 'public.network_participation'::regclass, 'public.network_consent'::regclass, 'public.network_consent_document'::regclass, 'public.collector_location'::regclass, 'public.user_age_profile'::regclass, 'public.geo_br_municipality'::regclass, 'public.geo_br_municipality_point'::regclass, 'public.geo_br_federative_unit'::regclass])
      union all
      select 'trg:' || g.tgrelid::regclass::text || '.' || g.tgname || ':' || g.tgenabled::text || ':' || g.tgfoid::regproc::text
        from pg_catalog.pg_trigger g where g.tgrelid = any (array['public.physical_card'::regclass, 'public.trade_availability'::regclass, 'public.card_wishlist_entry'::regclass, 'public.inventory'::regclass, 'public.card_condition'::regclass, 'public.language'::regclass, 'public.network_participation'::regclass, 'public.network_consent'::regclass, 'public.network_consent_document'::regclass, 'public.collector_location'::regclass, 'public.user_age_profile'::regclass, 'public.geo_br_municipality'::regclass, 'public.geo_br_municipality_point'::regclass, 'public.geo_br_federative_unit'::regclass]) and not g.tgisinternal
      union all
      select 'idx:' || ix.indrelid::regclass::text || '.' || ix.indexrelid::regclass::text || ':' || pg_catalog.pg_get_indexdef(ix.indexrelid)
        from pg_catalog.pg_index ix
       where ix.indrelid = any (array['public.physical_card'::regclass, 'public.trade_availability'::regclass, 'public.card_wishlist_entry'::regclass, 'public.inventory'::regclass, 'public.card_condition'::regclass, 'public.language'::regclass, 'public.network_participation'::regclass, 'public.network_consent'::regclass, 'public.network_consent_document'::regclass, 'public.collector_location'::regclass, 'public.user_age_profile'::regclass, 'public.geo_br_municipality'::regclass, 'public.geo_br_municipality_point'::regclass, 'public.geo_br_federative_unit'::regclass]) and ix.indexrelid::regclass::text <> 'ix_physical_card_card_variant'
      union all
      select 'pol:' || po.tablename || '.' || po.policyname || ':' || po.cmd || ':' || coalesce(po.qual, '')
        from pg_catalog.pg_policies po
       where po.schemaname = 'public' and po.tablename in ('physical_card', 'trade_availability', 'card_wishlist_entry', 'inventory', 'card_condition', 'language', 'network_participation', 'network_consent', 'network_consent_document', 'collector_location', 'user_age_profile', 'geo_br_municipality', 'geo_br_municipality_point', 'geo_br_federative_unit')) t), ''))
) as ci04a_pre;
