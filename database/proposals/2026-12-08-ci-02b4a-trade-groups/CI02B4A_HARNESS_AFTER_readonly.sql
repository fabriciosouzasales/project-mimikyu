/*
5907 — conferência posterior, SOMENTE LEITURA (um SELECT, modo gate). Prova que nada do ensaio 5907 permaneceu
depois do aborto deliberado: procura SÓ os identificadores próprios do ensaio (usuários wh907…@example.invalid,
expansão TD_… "TD Harness …", Sets TD… "TD Set …" e as cartas desses Sets) e o que dependeria deles (inventários,
exemplares, classificações e avisos de troca). Nenhum registro legítimo usa esses padrões (domínio .invalid
reservado, RFC 2606). Repete trade_5419_md5 e trade_5420_md5: no manifesto, vem depois do POST e o executor
compara os dois.
*/

select jsonb_build_object(
  'executor', current_user,
  'sem_usuarios_ensaio', not exists (select 1 from auth.users u
                                      where u.email like 'wh907%@example.invalid'),
  'sem_inventarios_ensaio', not exists (select 1 from public.inventory i join auth.users u on u.id = i.owner_user_id
                                         where u.email like 'wh907%@example.invalid'),
  'sem_exemplares_ensaio', not exists (select 1 from public.physical_card pc
                                         join public.inventory i on i.id = pc.inventory_id
                                         join auth.users u on u.id = i.owner_user_id
                                        where u.email like 'wh907%@example.invalid'),
  'sem_classificacoes_ensaio', not exists (select 1 from public.trade_availability t
                                             join public.inventory i on i.id = t.inventory_id
                                             join auth.users u on u.id = i.owner_user_id
                                            where u.email like 'wh907%@example.invalid')
    and not exists (select 1 from public.trade_availability_revocation r
                      join public.inventory i on i.id = r.inventory_id
                      join auth.users u on u.id = i.owner_user_id
                     where u.email like 'wh907%@example.invalid'),
  'sem_catalogo_ensaio', not exists (select 1 from public.expansion e
                                      where e.code like 'TD\_%' and e.name like 'TD Harness %')
    and not exists (select 1 from public.card_set cs
                     where cs.code like 'TD%' and cs.name like 'TD Set %')
    and not exists (select 1 from public.card c join public.card_set cs on cs.id = c.card_set_id
                     where c.name like 'TD %' and cs.name like 'TD Set %'),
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
) as ci02b4a_harness_after;
