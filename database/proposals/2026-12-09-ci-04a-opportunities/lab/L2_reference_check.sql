/*
CI-04a — L2: conferência do laboratório depois da carga do esquema e da referência sintética, ANTES da 5422.
SOMENTE LEITURA (um SELECT; sem cifrão e sem palavras de escrita, como os gates do executor). NÃO EXECUTADO.
Avaliação: python lab/lab_gate_check.py <saída>.json — todo booleano do topo precisa ser true e executor = postgres.
Prova a compatibilidade dos dados sintéticos com o que PRE, harness 5909 (F.1) e fixture C1 exigem.
*/
select jsonb_build_object(
  'executor', current_user,
  'banco_laboratorio', current_database() = 'mmkyu_lab_ci04a',
  'postgres_17', current_setting('server_version_num')::int between 170000 and 179999,
  'sem_usuarios', not exists (select 1 from auth.users),
  'gatilhos_auth_users', (select count(*) from pg_catalog.pg_trigger g
                           where g.tgrelid = 'auth.users'::regclass and not g.tgisinternal
                             and g.tgname in ('on_auth_user_created', 'on_auth_user_created_inventory', 'on_auth_user_created_platform')) = 3,
  'colunas_auth_users', (select count(*) from information_schema.columns c
                          where c.table_schema = 'auth' and c.table_name = 'users'
                            and c.column_name in ('id', 'aud', 'role', 'email', 'raw_user_meta_data', 'email_confirmed_at',
                                                  'created_at', 'updated_at')) = 8,
  'papeis_supabase', (select count(*) from pg_catalog.pg_roles r where r.rolname in ('anon', 'authenticated', 'service_role')) = 3,
  'dependencias_5422', to_regclass('public.trade_availability') is not null
    and to_regclass('public.card_wishlist_entry') is not null
    and to_regclass('public.collector_location') is not null
    and to_regclass('public.user_age_profile') is not null
    and to_regprocedure('public.network_status_for(uuid)') is not null
    and to_regprocedure('public.network_effective_reach(text, text, boolean)') is not null
    and to_regprocedure('public.network_distance_band(jsonb)') is not null
    and to_regprocedure('public.platform_age_band(integer)') is not null,
  '5422_ausente', to_regclass('public.network_opportunity_query') is null
    and to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)') is null,
  'escala_condicao', (select string_agg(c.code || ':' || c.condition_order, ',' order by c.condition_order) from public.card_condition c)
    = 'M:1,NM:2,LP:3,MP:4,HP:5,DMG:6',
  'catalogo_minimo', exists (select 1 from public.game g where g.code = 'POKEMON')
    and (select count(*) from public.language l where l.code in ('pt-BR', 'en')) = 2
    and exists (select 1 from public.card_variant_type t join public.game g on g.id = t.game_id where g.code = 'POKEMON' and t.code = 'STANDARD')
    and exists (select 1 from public.card_category c join public.game g on g.id = c.game_id where g.code = 'POKEMON' and c.code = 'POKEMON')
    and exists (select 1 from public.card c0 join public.card_set s on s.id = c0.card_set_id
                  join public.expansion e on e.id = s.expansion_id join public.game g on g.id = e.game_id where g.code = 'POKEMON'),
  'geografia_f1', exists (select 1 from public.geo_br_municipality m join public.geo_br_municipality_point p on p.municipality_code = m.code
                           group by m.federative_unit_code having count(distinct m.immediate_region_code) >= 2)
    and exists (select 1 from public.geo_br_municipality m join public.geo_br_municipality_point p on p.municipality_code = m.code
                 group by m.immediate_region_code having count(*) >= 2)
    and (select count(distinct m.federative_unit_code) from public.geo_br_municipality m
           join public.geo_br_municipality_point p on p.municipality_code = m.code) >= 2,
  'documentos_rede_publicados', (select count(*) from public.network_consent_document d where d.status = 'PUBLISHED'
                                   and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3,
  'documentos_plataforma_publicados', (select count(*) from public.platform_legal_document d where d.status = 'PUBLISHED'
                                         and d.purpose in ('GENERAL_TERMS', 'PRIVACY_POLICY')) = 2,
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'sem_dados_de_colecionador', not exists (select 1 from public.network_participation)
    and not exists (select 1 from public.network_consent)
    and not exists (select 1 from public.collector_location)
    and not exists (select 1 from public.physical_card)
    and not exists (select 1 from public.card_wishlist_entry)
    and not exists (select 1 from public.trade_availability)
    and not exists (select 1 from public.inventory),
  'sem_fixture_residual', to_regclass('public.lab_ci04a_ids') is null
) as ci04a_lab_l2;
