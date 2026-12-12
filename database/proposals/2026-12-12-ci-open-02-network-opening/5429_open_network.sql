/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5429 - Abertura da Rede de Conexão Inteligente aos usuários existentes
Versão......: 1.0 (CI-OPEN-02, rodada A — PROPOSTA, NÃO EXECUTADA). Gerada por build_5429.py (não editar).
Contrato....: CI-01 §21 (abertura) + §21.2 (WISHLIST_MATCHING). Pacote CI-OPEN-02.
Escopo......: (1) Termos e Política 2026-12 → RETIRED (nada apagado; aceites e eventos históricos preservados);
              (2) Termos e Política 2026-12.2 e a autorização opcional WISHLIST_MATCHING 2026-12 → PUBLISHED, com o
              sha256 do site (web/lib/legal/published.generated.ts); quem participa fica em "requer atenção" até
              registrar os novos textos (network_status_for, 5409/5428 — inalterada);
              (3) network_discovery_open() e network_conversations_open() → true (mesma assinatura, volatilidade,
              search_path e privilégios). network_connection_suspended() NÃO muda (false).
Não altera..: nenhuma outra função, tabela, política, privilégio, participação ou autorização.
Pré-requisito: site com o registro gerado por build_5429.py já implantado (README, §3).
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if coalesce(public.network_discovery_open(), true) or coalesce(public.network_conversations_open(), true) then
    raise exception '5429: portas já abertas; nada alterado';
  end if;
  if coalesce(public.network_connection_suspended(), true) then
    raise exception '5429: suspensão global ligada; nada alterado';
  end if;
  if (select count(*) from public.network_consent_document) <> 3
     or (select count(*) from public.network_consent_document d where (d.purpose = 'TERMS_OF_USE' and d.version = '2026-12' and d.status = 'PUBLISHED' and d.content_sha256 = '182a72065a0400d3e45124f52330686e26574a17c9aaac412b15b15277211374') or (d.purpose = 'PRIVACY_POLICY' and d.version = '2026-12' and d.status = 'PUBLISHED' and d.content_sha256 = '5e3b9853908faabac49d386967a2ec5b936300fd0fddbbeaaaa7eea75e3f0cfd') or (d.purpose = 'AGE_DECLARATION' and d.version = '2026-12' and d.status = 'PUBLISHED' and d.content_sha256 = '71c400114d9e91d4f27a3320c9dd6af605aebe71653fb6c95a77f104b7aa7ca8')) <> 3 then
    raise exception '5429: documentos da Rede diferentes dos publicados pela 5418; nada alterado';
  end if;
  if has_function_privilege('anon', 'public.network_discovery_open()', 'EXECUTE') then raise exception '5429 PRE: network_discovery_open executável por anon'; end if;
  if has_function_privilege('authenticated', 'public.network_discovery_open()', 'EXECUTE') then raise exception '5429 PRE: network_discovery_open executável por authenticated'; end if;
  if has_function_privilege('anon', 'public.network_conversations_open()', 'EXECUTE') then raise exception '5429 PRE: network_conversations_open executável por anon'; end if;
  if has_function_privilege('authenticated', 'public.network_conversations_open()', 'EXECUTE') then raise exception '5429 PRE: network_conversations_open executável por authenticated'; end if;
  if has_function_privilege('anon', 'public.network_connection_suspended()', 'EXECUTE') then raise exception '5429 PRE: network_connection_suspended executável por anon'; end if;
  if has_function_privilege('authenticated', 'public.network_connection_suspended()', 'EXECUTE') then raise exception '5429 PRE: network_connection_suspended executável por authenticated'; end if;
end
$pre$;

update public.network_consent_document d
   set status = 'RETIRED', retired_at = now()
 where d.status = 'PUBLISHED' and ((d.purpose = 'TERMS_OF_USE' and d.version = '2026-12') or (d.purpose = 'PRIVACY_POLICY' and d.version = '2026-12'));

insert into public.network_consent_document (purpose, version, status, content_sha256, published_at) values
  ('TERMS_OF_USE', '2026-12.2', 'PUBLISHED', '6c36e81c74c25c04505502dd76d72091bf5a1716d13fdbc6f031819c7c1eca53', now()),
  ('PRIVACY_POLICY', '2026-12.2', 'PUBLISHED', 'ae42713b471140165282de977d6e31aef158954ddaaccb5c211011948287d590', now()),
  ('WISHLIST_MATCHING', '2026-12', 'PUBLISHED', '44ebe52f1d0eebee80f867bc4cf0baee33d0701e05ccfe1a2167128c0968b939', now());

-- Porta da descoberta (5409): aberta pela CI-OPEN-02. Só muda por migration.
create or replace function public.network_discovery_open()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select true
$fn$;

-- Porta das conversas reais (5425): aberta pela CI-OPEN-02, com os novos Termos e Política publicados. Só muda por migration.
create or replace function public.network_conversations_open()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select true
$fn$;

do $chk$
begin
  if not public.network_discovery_open() or not public.network_conversations_open() or public.network_connection_suspended() then
    raise exception '5429: portas em estado inesperado';
  end if;
  if (select count(*) from public.network_consent_document d where (d.purpose = 'TERMS_OF_USE' and d.version = '2026-12.2' and d.status = 'PUBLISHED' and d.content_sha256 = '6c36e81c74c25c04505502dd76d72091bf5a1716d13fdbc6f031819c7c1eca53') or (d.purpose = 'PRIVACY_POLICY' and d.version = '2026-12.2' and d.status = 'PUBLISHED' and d.content_sha256 = 'ae42713b471140165282de977d6e31aef158954ddaaccb5c211011948287d590') or (d.purpose = 'WISHLIST_MATCHING' and d.version = '2026-12' and d.status = 'PUBLISHED' and d.content_sha256 = '44ebe52f1d0eebee80f867bc4cf0baee33d0701e05ccfe1a2167128c0968b939')) <> 3
     or (select count(*) from public.network_consent_document d where d.status = 'RETIRED' and ((d.purpose = 'TERMS_OF_USE' and d.version = '2026-12') or (d.purpose = 'PRIVACY_POLICY' and d.version = '2026-12'))) <> 2
     or (select count(*) from public.network_consent_document d where d.status = 'PUBLISHED') <> 4
     or (select count(*) from public.network_consent_document) <> 6 then
    raise exception '5429: publicação divergente';
  end if;
  if has_function_privilege('anon', 'public.network_discovery_open()', 'EXECUTE') then raise exception '5429 POST: network_discovery_open executável por anon'; end if;
  if has_function_privilege('authenticated', 'public.network_discovery_open()', 'EXECUTE') then raise exception '5429 POST: network_discovery_open executável por authenticated'; end if;
  if has_function_privilege('anon', 'public.network_conversations_open()', 'EXECUTE') then raise exception '5429 POST: network_conversations_open executável por anon'; end if;
  if has_function_privilege('authenticated', 'public.network_conversations_open()', 'EXECUTE') then raise exception '5429 POST: network_conversations_open executável por authenticated'; end if;
  if has_function_privilege('anon', 'public.network_connection_suspended()', 'EXECUTE') then raise exception '5429 POST: network_connection_suspended executável por anon'; end if;
  if has_function_privilege('authenticated', 'public.network_connection_suspended()', 'EXECUTE') then raise exception '5429 POST: network_connection_suspended executável por authenticated'; end if;
end
$chk$;

commit;
