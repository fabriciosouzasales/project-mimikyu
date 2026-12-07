/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5418 - Publicação dos documentos da Rede de Conexão Inteligente (versão 2026-12)
Versão......: 1.0 (rodada A — PROPOSTA, NÃO EXECUTADA). Gerada por build_5418.py (não editar).
Contrato....: CI-01 §18 — alternativa 2(a): só os registros exigidos para a adesão à Rede (Termos da Rede =
              aceite; Política de privacidade = ciência; Declaração 18+ = declaração). Documentos gerais do
              cadastro (5413) NÃO são publicados. Descoberta segue fechada; restrições etárias inalteradas.
Escopo......: três versões PUBLISHED em network_consent_document, com o sha256 dos textos canônicos
              (web/content/legal), o mesmo registrado no site (web/lib/legal/published.generated.ts).
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if exists (select 1 from public.network_consent_document) then
    raise exception '5418: já existem documentos da Rede; nada publicado';
  end if;
  if public.network_discovery_open() then
    raise exception '5418: descoberta aberta';
  end if;
end
$pre$;

insert into public.network_consent_document (purpose, version, status, content_sha256, published_at) values
  ('TERMS_OF_USE', '2026-12', 'PUBLISHED', '182a72065a0400d3e45124f52330686e26574a17c9aaac412b15b15277211374', now()),
  ('PRIVACY_POLICY', '2026-12', 'PUBLISHED', '5e3b9853908faabac49d386967a2ec5b936300fd0fddbbeaaaa7eea75e3f0cfd', now()),
  ('AGE_DECLARATION', '2026-12', 'PUBLISHED', '71c400114d9e91d4f27a3320c9dd6af605aebe71653fb6c95a77f104b7aa7ca8', now());

do $chk$
begin
  if (select count(*) from public.network_consent_document d where d.status = 'PUBLISHED' and d.version = '2026-12'
        and ((d.purpose = 'TERMS_OF_USE' and d.content_sha256 = '182a72065a0400d3e45124f52330686e26574a17c9aaac412b15b15277211374') or (d.purpose = 'PRIVACY_POLICY' and d.content_sha256 = '5e3b9853908faabac49d386967a2ec5b936300fd0fddbbeaaaa7eea75e3f0cfd') or (d.purpose = 'AGE_DECLARATION' and d.content_sha256 = '71c400114d9e91d4f27a3320c9dd6af605aebe71653fb6c95a77f104b7aa7ca8'))) <> 3 then
    raise exception '5418: publicação divergente';
  end if;
end
$chk$;

commit;
