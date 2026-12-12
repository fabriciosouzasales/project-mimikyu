/*
CI-OPEN-02 / 5429 — PRE da abertura: estado homologado antes da 5429. SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_5429.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'portas_existem', (select count(*) from pg_proc p where p.oid in (to_regprocedure('public.network_discovery_open()'), to_regprocedure('public.network_conversations_open()'), to_regprocedure('public.network_connection_suspended()'))) = 3,
  'portas_fechadas_aos_clientes', not has_function_privilege('authenticated', 'public.network_discovery_open()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.network_discovery_open()', 'EXECUTE')
      and not has_function_privilege('authenticated', 'public.network_conversations_open()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.network_conversations_open()', 'EXECUTE')
      and not has_function_privilege('authenticated', 'public.network_connection_suspended()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.network_connection_suspended()', 'EXECUTE'),
  'portas_imutaveis_sem_argumentos', (select count(*) from pg_proc p where p.oid in (to_regprocedure('public.network_discovery_open()'), to_regprocedure('public.network_conversations_open()'), to_regprocedure('public.network_connection_suspended()'))
      and p.provolatile = 'i' and p.pronargs = 0 and p.prorettype = 'boolean'::regtype and not p.prosecdef
      and p.proconfig = array['search_path=""']) = 3,
  'funcoes_md5', (select md5(string_agg(p.oid::regprocedure::text || ':' || md5(p.prosrc) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid::regprocedure::text))
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname not in ('network_discovery_open', 'network_conversations_open', 'network_connection_suspended')),
  'portas_acl_md5', (select md5(string_agg(coalesce(p.proacl::text, '-'), ',' order by p.proname)) from pg_proc p where p.oid in (to_regprocedure('public.network_discovery_open()'), to_regprocedure('public.network_conversations_open()'), to_regprocedure('public.network_connection_suspended()'))),
  'participacoes_md5', md5(coalesce((select string_agg(p.user_id::text || '/' || p.status, ',' order by p.user_id) from public.network_participation p), '')),
  'consentimentos_md5', md5(coalesce((select string_agg(c.user_id::text || '/' || c.purpose || '/' || c.version || '/' || c.granted_at::text, ',' order by c.user_id, c.purpose) from public.network_consent c), '')),
  'eventos_consentimento_md5', md5(coalesce((select string_agg(e.user_id::text || '/' || e.purpose || '/' || e.version || '/' || e.action, ',' order by e.user_id, e.purpose, e.version, e.action) from public.network_consent_event e), '')),
  'participantes', (select count(*) from public.network_participation),
  'participantes_ativos', (select count(*) from public.network_participation p where p.status = 'ACTIVE'),
  'ativos_com_exemplar_disponivel', (select count(distinct p.user_id) from public.network_participation p
      join public.inventory i on i.owner_user_id = p.user_id
      join public.trade_availability t on t.inventory_id = i.id and t.state = 'AVAILABLE'
     where p.status in ('ACTIVE', 'PAUSED')),
  'descoberta_fechada', coalesce(not public.network_discovery_open(), false),
  'conversas_fechadas', coalesce(not public.network_conversations_open(), false),
  'suspensao_global_desligada', coalesce(not public.network_connection_suspended(), false),
  'documentos_2026_12_publicados_com_hash', exists (select 1 from public.network_consent_document d where d.purpose = 'TERMS_OF_USE' and d.version = '2026-12' and d.status = 'PUBLISHED' and d.content_sha256 = '182a72065a0400d3e45124f52330686e26574a17c9aaac412b15b15277211374') and exists (select 1 from public.network_consent_document d where d.purpose = 'PRIVACY_POLICY' and d.version = '2026-12' and d.status = 'PUBLISHED' and d.content_sha256 = '5e3b9853908faabac49d386967a2ec5b936300fd0fddbbeaaaa7eea75e3f0cfd') and exists (select 1 from public.network_consent_document d where d.purpose = 'AGE_DECLARATION' and d.version = '2026-12' and d.status = 'PUBLISHED' and d.content_sha256 = '71c400114d9e91d4f27a3320c9dd6af605aebe71653fb6c95a77f104b7aa7ca8'),
  'so_os_tres_documentos_2026_12', (select count(*) from public.network_consent_document) = 3,
  'sem_autorizacao_lista_de_desejos', not exists (select 1 from public.network_consent c where c.purpose = 'WISHLIST_MATCHING'),
  'migration_5428_presente', to_regclass('public.network_decision') is not null and to_regclass('public.network_reviewer') is not null
) as rede_open_pre;
