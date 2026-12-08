/*
5420 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci02b1.py (não editar).
Todo booleano do topo precisa ser true; trade_5419_md5 precisa ser igual ao do PRE (5419 intacta).
*/

select jsonb_build_object(
  'executor', current_user,
  'funcao', exists (select 1 from pg_catalog.pg_proc q where q.oid = to_regprocedure('public.get_my_trade_copy_details(uuid[])')
    and q.prosecdef and q.provolatile = 's' and q.proconfig @> array['search_path=""']
    and has_function_privilege('authenticated', q.oid, 'EXECUTE')
    and not has_function_privilege('anon', q.oid, 'EXECUTE')),
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                      where n.nspname = 'public' and p.proname = 'get_my_trade_copy_details') = 1,
  'corpo_confere', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_trade_copy_details(uuid[])')) = '770805c82bdb7a98e7a3e167e7266026',
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'trade_5419_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and (p.proname like '%my\_trade\_%' or p.proname like 'trade\_%')
       and p.proname <> 'get_my_trade_copy_details'), ''))
) as ci02b1_post;
