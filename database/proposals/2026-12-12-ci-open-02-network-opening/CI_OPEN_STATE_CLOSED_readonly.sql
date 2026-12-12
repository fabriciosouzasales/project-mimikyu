/*
CI-OPEN-02 / 5429 — estado esperado: Rede FECHADA (portas da 5429 revertidas). SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_5429.py (não editar).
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
  'descoberta_fechada', coalesce(public.network_discovery_open(), true) = false,
  'conversas_fechadas', coalesce(public.network_conversations_open(), true) = false,
  'suspensao_global_desligada', coalesce(public.network_connection_suspended(), true) = false
) as rede_estado_closed;
