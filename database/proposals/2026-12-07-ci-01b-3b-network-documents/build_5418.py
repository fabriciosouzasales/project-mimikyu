"""CI-01B-3b / 5418 — publicação versionada dos documentos da Rede.

Lê os textos canônicos (web/content/legal), RECUSA se houver informação não confirmada ([[CONFIRMAR…]]),
calcula o sha256 de cada arquivo e gera, de uma vez: o registro do site (web/lib/legal/published.generated.ts),
a migration 5418 (três versões PUBLISHED com o mesmo sha256), o PRE, o POST, o rollback e o manifesto.
Site e banco saem do mesmo cálculo: a trava dupla só abre com os dois publicados e iguais.
Executar nesta pasta: python -B build_5418.py
"""
import hashlib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
PKG = "database\\proposals\\2026-12-07-ci-01b-3b-network-documents"
CONTENT = os.path.join(REPO, "web", "content", "legal")
GENERATED = os.path.join(REPO, "web", "lib", "legal", "published.generated.ts")
VERSION = "2026-12"
DOCS = [("TERMS_OF_USE", "rede-termos-2026-12.md"), ("PRIVACY_POLICY", "privacidade-2026-12.md"), ("AGE_DECLARATION", "rede-maioridade-2026-12.md")]
MARKER = "[[CONFIRMAR"


def read_docs(content_dir=CONTENT):
    out = {}
    for purpose, name in DOCS:
        with open(os.path.join(content_dir, name), "rb") as f:
            raw = f.read()
        out[purpose] = {"file": name, "raw": raw, "sha": hashlib.sha256(raw).hexdigest(), "unconfirmed": MARKER.encode() in raw}
    return out


def generated_ts(docs):
    lines = "\n".join(f'  "{d["file"]}": "{d["sha"]}",' for d in docs.values())
    return f"""// GERADO por database/proposals/2026-12-07-ci-01b-3b-network-documents/build_5418.py — não editar.
// Arquivo canônico (web/content/legal) → sha256 publicado. Vazio enquanto houver informação não confirmada.

export const PUBLISHED_LEGAL_SHA256: Readonly<Record<string, string>> = {{
{lines}
}};
"""


def migration(docs):
    values = ",\n  ".join(f"('{p}', '{VERSION}', 'PUBLISHED', '{d['sha']}', now())" for p, d in docs.items())
    expect = " or ".join(f"(d.purpose = '{p}' and d.content_sha256 = '{d['sha']}')" for p, d in docs.items())
    return f"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5418 - Publicação dos documentos da Rede de Conexão Inteligente (versão {VERSION})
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
  {values};

do $chk$
begin
  if (select count(*) from public.network_consent_document d where d.status = 'PUBLISHED' and d.version = '{VERSION}'
        and ({expect})) <> 3 then
    raise exception '5418: publicação divergente';
  end if;
end
$chk$;

commit;
"""


def pre_sql():
    return """/*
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
"""


def post_sql(docs):
    checks = " and ".join(f"exists (select 1 from public.network_consent_document d where d.purpose = '{p}' and d.version = '{VERSION}' and d.status = 'PUBLISHED' and d.content_sha256 = '{d['sha']}')" for p, d in docs.items())
    return f"""/*
5418 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_5418.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'tres_publicados_com_hash', {checks},
  'so_tres_documentos', (select count(*) from public.network_consent_document) = 3,
  'sem_autorizacoes', not exists (select 1 from public.network_consent),
  'descoberta_fechada', coalesce(not public.network_discovery_open(), false),
  'documentos_gerais_nao_publicados', not exists (select 1 from public.platform_legal_document),
  'participacoes_md5', md5(coalesce((select string_agg(p.user_id::text || '/' || p.status, ',' order by p.user_id) from public.network_participation p), '')),
  'participacoes', (select count(*) from public.network_participation)
) as rede_docs_post;
"""


ROLLBACK = """/*
5418 — ROLLBACK (fora do manifesto; só com autorização expressa). Despublica os três documentos — só se ninguém
registrou aceite, ciência ou declaração; com registros, PARA sem alterar nada. Gerado por build_5418.py.
*/
begin;

set local lock_timeout = '5s';

do $rb$
begin
  if exists (select 1 from public.network_consent) or exists (select 1 from public.network_consent_event) then
    raise exception 'ROLLBACK 5418: há registros de adesão; nada foi alterado.';
  end if;
end
$rb$;

delete from public.network_consent_document d where d.version = '2026-12' and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION');

commit;
"""

STEPS = [("REDE_DOCS_PRE_readonly.sql", "gate"), ("5418_publish_network_documents.sql", "write"), ("REDE_DOCS_POST_readonly.sql", "gate")]


def write(path, text):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def sha_file(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def main():
    docs = read_docs()
    pending = [d["file"] for d in docs.values() if d["unconfirmed"]]
    if pending:
        print("RECUSADO: informação não confirmada em", ", ".join(pending))
        print("Nada gerado; o registro do site continua vazio (trava dupla fechada).")
        sys.exit(2)
    write(GENERATED, generated_ts(docs))
    write(os.path.join(HERE, "REDE_DOCS_PRE_readonly.sql"), pre_sql())
    write(os.path.join(HERE, "5418_publish_network_documents.sql"), migration(docs))
    write(os.path.join(HERE, "REDE_DOCS_POST_readonly.sql"), post_sql(docs))
    write(os.path.join(HERE, "ROLLBACK_5418.sql"), ROLLBACK)
    lines = ["# CI-01B-3b / 5418 — publicação dos documentos da Rede (STD-005 §3, executor v1.4). passo|arquivo|sha256|modo"]
    for i, (n, m) in enumerate(STEPS, 1):
        lines.append(f"{i}|{PKG}\\{n}|{sha_file(os.path.join(HERE, n))}|{m}")
    write(os.path.join(HERE, "REDE_DOCS_MANIFEST.txt"), "\n".join(lines) + "\n")
    for p, d in docs.items():
        print(p, d["file"], d["sha"])
    print("\n".join(lines))
    print("manifesto", sha_file(os.path.join(HERE, "REDE_DOCS_MANIFEST.txt")))


if __name__ == "__main__":
    main()
