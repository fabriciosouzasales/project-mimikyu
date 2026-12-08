/*
5421 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Todo booleano do topo precisa ser true; as chaves *_md5
(corpos das funções da 5419; corpo da 5420) são comparadas pelo executor com o POST: 5419 e 5420 ficam intactas.
trade_5419_md5 usa a mesma fórmula dos gates da 5420 (só exclui também as duas funções novas): o valor esperado
continua b747e019192aed9fc9fe35e191afe142 (registrado em todos os gates do CI-02B-1).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', not exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                               where n.nspname = 'public' and p.proname in ('get_my_trade_groups', 'get_my_trade_group_facets')),
  'ci02a_presente', to_regclass('public.trade_availability') is not null
    and to_regclass('public.ix_trade_availability_inventory_state') is not null
    and to_regprocedure('public.get_my_trade_classified(text, uuid, integer)') is not null
    and to_regprocedure('public.set_my_trade_classification(uuid[], text)') is not null,
  'ci02b1_presente', (select md5(p.prosrc) from pg_catalog.pg_proc p
                       where p.oid = to_regprocedure('public.get_my_trade_copy_details(uuid[])')) = '770805c82bdb7a98e7a3e167e7266026',
  'dependencias', to_regprocedure('extensions.unaccent(text)') is not null
    and to_regclass('public.rarity') is not null
    and to_regclass('public.card_printing_profile') is not null
    and to_regclass('public.card_edition_context_profile') is not null
    and to_regclass('public.card_asset') is not null,
  'escala_condicao', (select string_agg(c.code || ':' || c.condition_order, ',' order by c.condition_order)
                        from public.card_condition c) = 'M:1,NM:2,LP:3,MP:4,HP:5,DMG:6',
  'ci02a_intacta', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and (p.proname like '%my\_trade\_%' or p.proname like 'trade\_%')
       and p.proname not in ('get_my_trade_copy_details', 'get_my_trade_groups', 'get_my_trade_group_facets')), ''))
    = 'b747e019192aed9fc9fe35e191afe142',
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'trade_5419_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and (p.proname like '%my\_trade\_%' or p.proname like 'trade\_%')
       and p.proname not in ('get_my_trade_copy_details', 'get_my_trade_groups', 'get_my_trade_group_facets')), '')),
  'trade_5420_md5', md5(coalesce((
    select string_agg(md5(p.prosrc), ',' order by p.oid)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'get_my_trade_copy_details'), ''))
) as ci02b4a_pre;
