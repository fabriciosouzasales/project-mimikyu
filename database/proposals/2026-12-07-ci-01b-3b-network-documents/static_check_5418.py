"""CI-01B-3b / 5418 — verificação estática proporcional (sem banco). Executar nesta pasta: python -B static_check_5418.py
Enquanto houver [[CONFIRMAR…]], o gerador recusa; o pipeline é conferido numa cópia temporária com os marcadores
substituídos (só para teste — nada é gravado no repositório).
"""
import hashlib
import os
import re
import shutil
import sys
import tempfile

import build_5418 as b

FORBIDDEN_RO = r"(?i)\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|lock|comment|copy|call|do|execute|vacuum|analyze|refresh|reindex|cluster|set_config|nextval|setval|pg_terminate_backend|pg_cancel_backend|dblink)\b"


def strip(s):
    return re.sub(r"--[^\r\n]*", " ", re.sub(r"/\*[\s\S]*?\*/", " ", s))


def readonly(sql):
    s = re.sub(r"'(?:[^']|'')*'", "''", strip(sql)).strip()
    return bool(re.match(r"(?i)^select\b", s)) and s.count(";") == 1 and s.endswith(";") and "$" not in s and not re.search(FORBIDDEN_RO, s)


def confirmed_copy():
    tmp = tempfile.mkdtemp()
    for _, name in b.DOCS:
        with open(os.path.join(b.CONTENT, name), encoding="utf-8") as f:
            text = re.sub(r"\[\[CONFIRMAR[^\]]*\]\]", "valor confirmado de teste", f.read())
        with open(os.path.join(tmp, name), "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
    return tmp


def checks():
    r = []
    add = lambda n, ok: r.append((n, bool(ok)))
    real = b.read_docs()
    pending = [d["file"] for d in real.values() if d["unconfirmed"]]
    with open(b.GENERATED, encoding="utf-8") as f:
        gen = f.read()
    if pending:
        add("com pendência, o registro do site está vazio (trava do site fechada)", "Record<string, string>> = {};" in gen)
    else:
        add("sem pendência, o registro do site confere com os textos", gen == b.generated_ts(real))
    tmp = confirmed_copy()
    try:
        docs = b.read_docs(tmp)
        mig, pre, post = b.migration(docs), b.pre_sql(), b.post_sql(docs)
        add("migration: transação, pré-condição (sem documentos, descoberta fechada) e três versões PUBLISHED",
            mig.count("begin;") == 1 and "commit;" in mig and "já existem documentos da Rede" in mig and "descoberta aberta" in mig
            and len(re.findall(r"\('(TERMS_OF_USE|PRIVACY_POLICY|AGE_DECLARATION)', '2026-12', 'PUBLISHED', '[0-9a-f]{64}', now\(\)\)", mig)) == 3)
        add("mesmo sha256 no banco e no site", all(d["sha"] in mig and d["sha"] in post and f'"{d["file"]}": "{d["sha"]}"' in b.generated_ts(docs) for d in docs.values()))
        add("migration não publica documentos gerais nem toca em participação/autorização",
            not re.search(r"(?i)platform_legal_document|network_participation|network_consent\b(?!_document)|update|delete", strip(mig)))
        add("PRE e POST somente leitura", readonly(pre) and readonly(post))
        add("POST exige descoberta fechada, documentos gerais não publicados e participações intactas",
            "'descoberta_fechada'" in post and "'documentos_gerais_nao_publicados'" in post and "'participacoes_md5'" in pre and "'participacoes_md5'" in post)
        add("rollback só sem registros de adesão", "raise exception 'ROLLBACK 5418" in b.ROLLBACK and "network_consent_event" in b.ROLLBACK)
        add("sha = sha256 dos bytes do arquivo", all(d["sha"] == hashlib.sha256(d["raw"]).hexdigest() for d in docs.values()))
    finally:
        shutil.rmtree(tmp)
    add("gerador recusa texto com marcador", any(d["unconfirmed"] for d in real.values()) == bool(pending))
    return r, pending


def main():
    res, pending = checks()
    fails = [n for n, ok in res if not ok]
    for n, ok in res:
        print(("PASS " if ok else "FAIL ") + n)
    print("pendências de confirmação:", ", ".join(pending) if pending else "nenhuma")
    print(f"{len(res)} verificações, {len(fails)} falhas")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
