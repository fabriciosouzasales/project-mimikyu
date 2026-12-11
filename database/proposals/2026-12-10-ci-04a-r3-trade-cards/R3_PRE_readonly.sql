/*
5423 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_r3.py (não editar).
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o POST (a 5422 não muda).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', to_regclass('public.network_trade_match') is null
    and to_regprocedure('public.list_my_trade_cards(integer, integer)') is null and to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)') is null and to_regprocedure('public.search_my_wishlist_trade(uuid, text[])') is null and to_regprocedure('public.hide_my_wishlist_trade(uuid, uuid)') is null and to_regprocedure('public.network_trade_record(uuid, uuid, jsonb, text, boolean)') is null,
  'fundacao_5422', to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)') is not null
    and to_regprocedure('public.network_opportunity_hide_core(uuid, uuid, uuid)') is not null
    and to_regprocedure('public.network_eligible_participants()') is not null
    and to_regprocedure('public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean)') is not null
    and to_regprocedure('public.network_opportunity_blocked(uuid, uuid)') is not null
    and to_regprocedure('public.network_status_for(uuid)') is not null
    and to_regclass('public.network_opportunity_view') is not null
    and to_regclass('public.network_opportunity_reveal') is not null
    and to_regclass('public.network_opportunity_hidden') is not null
    and to_regclass('public.card_wishlist_entry') is not null
    and to_regclass('public.trade_availability') is not null,
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'funcoes_5422_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('get_my_wishlist_opportunities', 'hide_my_wishlist_opportunity', 'unhide_my_wishlist_opportunity', 'list_my_hidden_wishlist_opportunities', 'network_reach_rank', 'network_band_rank', 'network_pair_in_reach', 'network_opportunity_blocked', 'network_eligible_participants', 'network_opportunity_core', 'network_opportunity_hide_core', 'network_opportunity_unhide_core', 'network_opportunity_hidden_core', 'network_status_for', 'network_discovery_open')), '')),
  'acl_5422_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || coalesce(p.proacl::text, ''), ',' order by p.proname, p.proacl::text)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('get_my_wishlist_opportunities', 'hide_my_wishlist_opportunity', 'unhide_my_wishlist_opportunity', 'list_my_hidden_wishlist_opportunities', 'network_reach_rank', 'network_band_rank', 'network_pair_in_reach', 'network_opportunity_blocked', 'network_eligible_participants', 'network_opportunity_core', 'network_opportunity_hide_core', 'network_opportunity_unhide_core', 'network_opportunity_hidden_core', 'network_status_for', 'network_discovery_open')), '')
    || coalesce((select string_agg(c.relname::text || ':' || coalesce(c.relacl::text, '') || ':' || c.relrowsecurity::text, ',' order by c.relname)
      from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname in ('network_opportunity_query', 'network_opportunity_reveal', 'network_opportunity_hidden', 'network_opportunity_view')), '')),
  'tabelas_5422_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_query x), '')
    || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_reveal x), '')
    || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_hidden x), '')
    || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_view x), ''))
) as r3_pre;
