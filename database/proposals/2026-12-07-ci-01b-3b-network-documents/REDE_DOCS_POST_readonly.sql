/*
5418 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_5418.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'tres_publicados_com_hash', exists (select 1 from public.network_consent_document d where d.purpose = 'TERMS_OF_USE' and d.version = '2026-12' and d.status = 'PUBLISHED' and d.content_sha256 = '182a72065a0400d3e45124f52330686e26574a17c9aaac412b15b15277211374') and exists (select 1 from public.network_consent_document d where d.purpose = 'PRIVACY_POLICY' and d.version = '2026-12' and d.status = 'PUBLISHED' and d.content_sha256 = '5e3b9853908faabac49d386967a2ec5b936300fd0fddbbeaaaa7eea75e3f0cfd') and exists (select 1 from public.network_consent_document d where d.purpose = 'AGE_DECLARATION' and d.version = '2026-12' and d.status = 'PUBLISHED' and d.content_sha256 = '71c400114d9e91d4f27a3320c9dd6af605aebe71653fb6c95a77f104b7aa7ca8'),
  'so_tres_documentos', (select count(*) from public.network_consent_document) = 3,
  'sem_autorizacoes', not exists (select 1 from public.network_consent),
  'descoberta_fechada', coalesce(not public.network_discovery_open(), false),
  'documentos_gerais_nao_publicados', not exists (select 1 from public.platform_legal_document),
  'participacoes_md5', md5(coalesce((select string_agg(p.user_id::text || '/' || p.status, ',' order by p.user_id) from public.network_participation p), '')),
  'participacoes', (select count(*) from public.network_participation)
) as rede_docs_post;
