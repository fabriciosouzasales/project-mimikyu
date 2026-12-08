/*
5421 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci02b4a.py (não editar).
Todo booleano do topo precisa ser true; trade_5419_md5 e trade_5420_md5 precisam ser iguais aos do PRE
(5419 e 5420 intactas).
*/

select jsonb_build_object(
  'executor', current_user,
  'funcoes', (select count(*) from pg_catalog.pg_proc q
               where q.oid in (to_regprocedure('public.get_my_trade_groups(text, text, uuid, text, text, text[], integer, integer)'), to_regprocedure('public.get_my_trade_group_facets(text)'))
                 and q.prosecdef and q.provolatile = 's' and q.proconfig @> array['search_path=""']
                 and has_function_privilege('authenticated', q.oid, 'EXECUTE')
                 and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 2,
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                      where n.nspname = 'public' and p.proname in ('get_my_trade_groups', 'get_my_trade_group_facets')) = 2,
  'corpo_grupos_confere', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_trade_groups(text, text, uuid, text, text, text[], integer, integer)')) = '6c1b829ba312b89bec5e8efc71a301e0',
  'corpo_opcoes_confere', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_trade_group_facets(text)')) = '39c70e4661c24f45785aa5423d678481',
  'ci02b1_intacta', (select md5(p.prosrc) from pg_catalog.pg_proc p
                      where p.oid = to_regprocedure('public.get_my_trade_copy_details(uuid[])')) = '770805c82bdb7a98e7a3e167e7266026',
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
) as ci02b4a_post;
