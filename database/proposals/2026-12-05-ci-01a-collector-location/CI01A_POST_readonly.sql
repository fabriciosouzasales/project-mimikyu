/*
CI-01A — POST SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Referência completa e íntegra; localização sem acesso direto; funções do titular com o contrato de segurança.
*/

select jsonb_build_object(
  'executor',               current_user,
  'referencia_contagens',   (select count(*) from public.geo_br_federative_unit) = 27
                            and (select count(*) from public.geo_br_municipality) = 5571,
  'referencia_conteudo',    (select md5(string_agg(m.code || '|' || m.federative_unit_code || '|' || m.name || '|' || m.immediate_region_code || '|' || m.immediate_region_name, E'\n' order by m.code))
                               from public.geo_br_municipality m) = '92f258467ffc7aacc5225bf0e73b1b82',
  'referencia_rls',         (select bool_and(c.relrowsecurity) from pg_catalog.pg_class c
                              where c.oid in ('public.geo_br_federative_unit'::regclass, 'public.geo_br_municipality'::regclass))
                            and (select count(*) from pg_catalog.pg_policies p
                                  where p.schemaname = 'public' and p.tablename in ('geo_br_federative_unit', 'geo_br_municipality')
                                    and p.cmd = 'SELECT' and p.roles = '{authenticated}'::name[]) = 2
                            and (select count(*) from pg_catalog.pg_policies p
                                  where p.schemaname = 'public' and p.tablename in ('geo_br_federative_unit', 'geo_br_municipality')) = 2,
  'referencia_privilegios', pg_catalog.has_table_privilege('authenticated', 'public.geo_br_municipality', 'SELECT')
                            and pg_catalog.has_table_privilege('authenticated', 'public.geo_br_federative_unit', 'SELECT')
                            and not pg_catalog.has_table_privilege('authenticated', 'public.geo_br_municipality', 'INSERT,UPDATE,DELETE,TRUNCATE')
                            and not pg_catalog.has_table_privilege('authenticated', 'public.geo_br_federative_unit', 'INSERT,UPDATE,DELETE,TRUNCATE')
                            and not pg_catalog.has_table_privilege('anon', 'public.geo_br_municipality', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE')
                            and not pg_catalog.has_table_privilege('anon', 'public.geo_br_federative_unit', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE'),
  'localizacao_fechada',    (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.collector_location'::regclass)
                            and not exists (select 1 from pg_catalog.pg_policies p where p.schemaname = 'public' and p.tablename = 'collector_location')
                            and not pg_catalog.has_table_privilege('anon', 'public.collector_location', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
                            and not pg_catalog.has_table_privilege('authenticated', 'public.collector_location', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),
  'localizacao_vazia',      not exists (select 1 from public.collector_location),
  'conferencia_padrao',     (select a.attnotnull and pg_catalog.pg_get_expr(d.adbin, d.adrelid) = '''UNVERIFIED''::text'
                               from pg_catalog.pg_attribute a
                               join pg_catalog.pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
                              where a.attrelid = 'public.collector_location'::regclass and a.attname = 'postal_code_status'),
  'funcoes_seguras',        (select count(*) from pg_catalog.pg_proc p
                              where p.oid in (to_regprocedure('public.get_my_collector_location()'),
                                              to_regprocedure('public.set_my_collector_location(integer, integer, text, text)'),
                                              to_regprocedure('public.clear_my_collector_location()'))
                                and p.prosecdef and p.proconfig = array['search_path=""']) = 3,
  'funcoes_execucao',       pg_catalog.has_function_privilege('authenticated', 'public.get_my_collector_location()', 'EXECUTE')
                            and pg_catalog.has_function_privilege('authenticated', 'public.set_my_collector_location(integer, integer, text, text)', 'EXECUTE')
                            and pg_catalog.has_function_privilege('authenticated', 'public.clear_my_collector_location()', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('anon', 'public.get_my_collector_location()', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('anon', 'public.set_my_collector_location(integer, integer, text, text)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('anon', 'public.clear_my_collector_location()', 'EXECUTE'),
  'restricoes',             (select count(*) from pg_catalog.pg_constraint c
                              where c.conrelid = 'public.collector_location'::regclass
                                and c.conname in ('pk_collector_location', 'fk_collector_location_user', 'fk_collector_location_municipality',
                                                  'chk_collector_location_country', 'chk_collector_location_neighborhood',
                                                  'chk_collector_location_postal_code', 'chk_collector_location_postal_status')) = 7,
  'perfil_intacto',         not exists (select 1 from pg_catalog.pg_attribute a
                                         where a.attrelid = 'public.user_profile'::regclass and a.attnum > 0 and not a.attisdropped
                                           and a.attname in ('neighborhood', 'postal_code', 'municipality_code'))
) as ci01a_post;
