/*
CI-01A — PRE SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Confere que nada do pacote existe, que auth.users e auth.uid() existem e que o papel pode criar.
*/

select jsonb_build_object(
  'executor',            current_user,
  'objetos_ausentes',    to_regclass('public.geo_br_federative_unit') is null
                         and to_regclass('public.geo_br_municipality') is null
                         and to_regclass('public.collector_location') is null
                         and to_regprocedure('public.get_my_collector_location()') is null
                         and to_regprocedure('public.set_my_collector_location(integer, integer, text, text)') is null
                         and to_regprocedure('public.clear_my_collector_location()') is null,
  'auth_disponivel',     to_regclass('auth.users') is not null and to_regprocedure('auth.uid()') is not null,
  'perfil_intacto',      to_regclass('public.user_profile') is not null
                         and not exists (select 1 from pg_catalog.pg_attribute a
                                          where a.attrelid = 'public.user_profile'::regclass and a.attnum > 0 and not a.attisdropped
                                            and a.attname in ('neighborhood', 'postal_code', 'municipality_code')),
  'pode_criar',          pg_catalog.has_schema_privilege(current_user, 'public', 'CREATE')
) as ci01a_pre;
