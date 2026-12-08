/*
5420 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Todo booleano do topo precisa ser true; a chave *_md5
(corpos das funções da 5419) é comparada pelo executor com o POST: a 5419 fica intacta.
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', to_regprocedure('public.get_my_trade_copy_details(uuid[])') is null
    and not exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                     where n.nspname = 'public' and p.proname = 'get_my_trade_copy_details'),
  'ci02a_presente', to_regclass('public.trade_availability') is not null
    and to_regprocedure('public.get_my_trade_candidates(text, uuid, integer)') is not null
    and to_regprocedure('public.get_my_trade_classified(text, uuid, integer)') is not null
    and to_regprocedure('public.get_my_trade_revocations(integer)') is not null,
  'catalogo', to_regclass('public.card_printing_profile') is not null
    and to_regclass('public.card_edition_context_profile') is not null
    and to_regclass('public.card_asset') is not null
    and to_regclass('public.card_asset_type') is not null,
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'trade_5419_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and (p.proname like '%my\_trade\_%' or p.proname like 'trade\_%')
       and p.proname <> 'get_my_trade_copy_details'), ''))
) as ci02b1_pre;
