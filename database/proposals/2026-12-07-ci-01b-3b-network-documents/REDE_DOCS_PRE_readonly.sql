/*
5418 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_5418.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'sem_documentos', not exists (select 1 from public.network_consent_document),
  'sem_autorizacoes', not exists (select 1 from public.network_consent),
  'descoberta_fechada', coalesce(not public.network_discovery_open(), false),
  'documentos_gerais_nao_publicados', not exists (select 1 from public.platform_legal_document),
  'participacoes_md5', md5(coalesce((select string_agg(p.user_id::text || '/' || p.status, ',' order by p.user_id) from public.network_participation p), '')),
  'participacoes', (select count(*) from public.network_participation)
) as rede_docs_pre;
