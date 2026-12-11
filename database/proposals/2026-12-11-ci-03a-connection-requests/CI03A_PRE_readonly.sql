/*
5424 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03a.py (não editar).
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o POST (5409/5422/5423 não mudam).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', to_regclass('public.network_connection_request') is null and to_regclass('public.network_connection') is null and to_regclass('public.network_notification') is null
    and to_regprocedure('public.network_connection_suspended()') is null
    and to_regprocedure('public.network_request_left(uuid, timestamp with time zone)') is null
    and to_regprocedure('public.network_request_match(uuid, uuid, uuid)') is null
    and to_regprocedure('public.network_request_card(uuid, uuid, text)') is null
    and to_regprocedure('public.network_request_send_core(uuid, uuid, uuid, uuid)') is null
    and to_regprocedure('public.network_request_accept_core(uuid, uuid)') is null
    and to_regprocedure('public.network_request_purge()') is null
    and to_regprocedure('public.send_my_connection_request(uuid, uuid, uuid)') is null
    and to_regprocedure('public.accept_my_connection_request(uuid)') is null
    and to_regprocedure('public.refuse_my_connection_request(uuid)') is null
    and to_regprocedure('public.cancel_my_connection_request(uuid)') is null
    and to_regprocedure('public.list_my_connection_requests(text, integer, integer)') is null
    and to_regprocedure('public.list_my_connections(integer, integer)') is null
    and to_regprocedure('public.list_my_network_notifications(integer)') is null
    and to_regprocedure('public.mark_my_network_notifications_read(uuid[])') is null,
  'fundacao', to_regclass('public.network_trade_match') is not null
    and to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)') is not null
    and to_regclass('public.network_opportunity_reveal') is not null
    and to_regprocedure('public.network_eligible_participants()') is not null
    and to_regprocedure('public.network_opportunity_blocked(uuid, uuid)') is not null
    and to_regprocedure('public.network_status_for(uuid)') is not null
    and to_regclass('public.card_wishlist_entry') is not null
    and to_regclass('public.trade_availability') is not null,
  'pg_cron_presente', to_regclass('cron.job') is not null,
  'sem_agendamento', not exists (select 1 from cron.job j where j.jobname = 'network-requests-daily-purge'),
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'funcoes_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('get_my_wishlist_opportunities', 'hide_my_wishlist_opportunity', 'unhide_my_wishlist_opportunity', 'list_my_hidden_wishlist_opportunities', 'network_reach_rank', 'network_band_rank', 'network_pair_in_reach', 'network_opportunity_blocked', 'network_eligible_participants', 'network_opportunity_core', 'network_opportunity_hide_core', 'network_opportunity_unhide_core', 'network_opportunity_hidden_core', 'network_status_for', 'network_discovery_open', 'network_trade_record', 'network_trade_cards_core', 'search_my_wishlist_trade', 'hide_my_wishlist_trade', 'list_my_trade_cards')), '')),
  'acl_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || coalesce(p.proacl::text, ''), ',' order by p.proname, p.proacl::text)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('get_my_wishlist_opportunities', 'hide_my_wishlist_opportunity', 'unhide_my_wishlist_opportunity', 'list_my_hidden_wishlist_opportunities', 'network_reach_rank', 'network_band_rank', 'network_pair_in_reach', 'network_opportunity_blocked', 'network_eligible_participants', 'network_opportunity_core', 'network_opportunity_hide_core', 'network_opportunity_unhide_core', 'network_opportunity_hidden_core', 'network_status_for', 'network_discovery_open', 'network_trade_record', 'network_trade_cards_core', 'search_my_wishlist_trade', 'hide_my_wishlist_trade', 'list_my_trade_cards')), '')
    || coalesce((select string_agg(c.relname::text || ':' || coalesce(c.relacl::text, '') || ':' || c.relrowsecurity::text, ',' order by c.relname)
      from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname in ('network_opportunity_query', 'network_opportunity_reveal', 'network_opportunity_hidden', 'network_opportunity_view', 'network_trade_match')), '')),
  'tabelas_base_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_query x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_reveal x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_hidden x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_view x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_trade_match x), ''))
) as ci03a_pre;
