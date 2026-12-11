/*
5423 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_r3.py (não editar).
Confere: tabela privada vazia; cinco funções com os corpos exatos da migration; públicas só para authenticated;
internas fechadas; SECURITY DEFINER só nas públicas; search_path vazio; descoberta fechada; *_md5 iguais aos do PRE
(5422 intacta).
*/

select jsonb_build_object(
  'executor', current_user,
  'aplicada', to_regclass('public.network_trade_match') is not null
    and to_regprocedure('public.list_my_trade_cards(integer, integer)') is not null and to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)') is not null and to_regprocedure('public.search_my_wishlist_trade(uuid, text[])') is not null and to_regprocedure('public.hide_my_wishlist_trade(uuid, uuid)') is not null and to_regprocedure('public.network_trade_record(uuid, uuid, jsonb, text, boolean)') is not null,
  'tabela_privada', (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_trade_match'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_trade_match')
    and not has_table_privilege('authenticated', 'public.network_trade_match', 'SELECT')
    and not has_table_privilege('authenticated', 'public.network_trade_match', 'INSERT')
    and not has_table_privilege('anon', 'public.network_trade_match', 'SELECT'),
  'tabela_vazia', not exists (select 1 from public.network_trade_match),
  'corpos_conferem', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_trade_cards(integer, integer)')) = '5d7fa2bca27c4f8468c743b3c31f6cdf'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)')) = 'f8e708fbae040863bd5417bba278dd14'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.search_my_wishlist_trade(uuid, text[])')) = '574810035599defb994fecbb45450f5f'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.hide_my_wishlist_trade(uuid, uuid)')) = '1fc606457df48d861184999d4c1a3b53'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_trade_record(uuid, uuid, jsonb, text, boolean)')) = '6fb81d95b22424d8631b1029ac07a748',
  'publicas_so_authenticated', has_function_privilege('authenticated', 'public.list_my_trade_cards(integer, integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.list_my_trade_cards(integer, integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_trade_cards(integer, integer)'))
    and has_function_privilege('authenticated', 'public.search_my_wishlist_trade(uuid, text[])', 'EXECUTE') and not has_function_privilege('anon', 'public.search_my_wishlist_trade(uuid, text[])', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.search_my_wishlist_trade(uuid, text[])'))
    and has_function_privilege('authenticated', 'public.hide_my_wishlist_trade(uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.hide_my_wishlist_trade(uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.hide_my_wishlist_trade(uuid, uuid)')),
  'internas_fechadas', not has_function_privilege('authenticated', 'public.network_trade_cards_core(uuid, integer, integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_trade_cards_core(uuid, integer, integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)'))
    and not has_function_privilege('authenticated', 'public.network_trade_record(uuid, uuid, jsonb, text, boolean)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_trade_record(uuid, uuid, jsonb, text, boolean)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_trade_record(uuid, uuid, jsonb, text, boolean)')),
  'definer_so_publicas', (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_trade_cards(integer, integer)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.search_my_wishlist_trade(uuid, text[])'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.hide_my_wishlist_trade(uuid, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_trade_record(uuid, uuid, jsonb, text, boolean)')),
  'search_path_vazio', (select count(*) from pg_catalog.pg_proc p
                          where p.oid in (to_regprocedure('public.list_my_trade_cards(integer, integer)'), to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)'), to_regprocedure('public.search_my_wishlist_trade(uuid, text[])'), to_regprocedure('public.hide_my_wishlist_trade(uuid, uuid)'), to_regprocedure('public.network_trade_record(uuid, uuid, jsonb, text, boolean)'))
                            and p.proconfig = array['search_path=""']) = 5,
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname in ('list_my_trade_cards', 'network_trade_cards_core', 'search_my_wishlist_trade', 'hide_my_wishlist_trade', 'network_trade_record')) = 5,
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
) as r3_post;
