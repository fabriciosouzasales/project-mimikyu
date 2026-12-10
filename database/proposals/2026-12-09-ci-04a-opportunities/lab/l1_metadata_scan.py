"""CI-04a LAB-01 — varredura do metadado exportado do LIVE (L1) ANTES de qualquer uso. Somente leitura.

`--schema-only` NÃO garante ausência de segredo: DDL carrega literais em funções, defaults, policies, comentários e
parâmetros de função (SET), além de papéis, servidores FDW e assinaturas. Esta varredura recusa o que não pode existir
e exige decisão explícita de Fabrício para o que só uma pessoa pode julgar.

Uso:
    python -I -B l1_metadata_scan.py --in DIR --out RELATORIO.json [--accept ACEITES.txt]
    python -I -B l1_metadata_scan.py --selftest

DIR contém EXATAMENTE (nada mais):
    live_schema_public.sql   M1  pg_dump --schema-only --schema=public (sem dono, sem publicações/assinaturas)
    auth_users_triggers.sql  M2  uma linha "CREATE TRIGGER … ON auth.users … EXECUTE FUNCTION …;" por gatilho
    extensions.txt           M3  uma linha "nome|versão|esquema" por extensão
    server_version_num.txt   M4  uma linha 17xxxx

Resultado (código de saída):
    0 LIMPO      nenhum BLOQUEIO e todo item de REVISÃO aceito por id em ACEITES.txt
    1 REVISÃO    há itens de revisão sem aceite → STOP até decisão de Fabrício (nova rodada se for o caso)
    2 BLOQUEIO   conteúdo proibido → STOP; apagar DIR imediatamente, registrar só os hashes
    3 USO        arguments/arquivos ausentes
Aceites (ACEITES.txt): uma linha por item, "<id> <justificativa>"; BLOQUEIO nunca é aceitável.
O relatório traz sha256 e tamanho de cada arquivo, contagens e os achados com valor MASCARADO (4 primeiros
caracteres + comprimento). Nenhum valor encontrado é impresso por inteiro. Este script não altera nem apaga nada.
"""

from __future__ import annotations

import hashlib
import json
import re
import sys
import tempfile
from pathlib import Path

FILES = {"M1": "live_schema_public.sql", "M2": "auth_users_triggers.sql", "M3": "extensions.txt",
         "M4": "server_version_num.txt"}
REQUIRED_TRIGGERS = {"on_auth_user_created", "on_auth_user_created_inventory", "on_auth_user_created_platform"}

# BLOQUEIO: nunca pode estar no metadado (dado tabular, credencial, papel, conexão externa, objeto fora de public).
BLOCK = [
    ("dado_copy", re.compile(r"^COPY\s", re.I)),
    ("dado_insert", re.compile(r"^INSERT\s+INTO\s", re.I)),
    ("dado_setval", re.compile(r"\bsetval\s*\(", re.I)),
    ("dado_fim_copy", re.compile(r"^\\\.$")),
    ("meta_comando_psql", re.compile(r"^\\(?!(un)?restrict [A-Za-z0-9]+$)")),
    ("papel", re.compile(r"^\s*(CREATE|ALTER|DROP)\s+(ROLE|USER|GROUP)\b", re.I)),
    ("senha", re.compile(r"\bPASSWORD\s+'", re.I)),
    ("conexao_externa", re.compile(r"\b(CREATE\s+SERVER|USER\s+MAPPING|CREATE\s+SUBSCRIPTION|CREATE\s+PUBLICATION)\b"
                                   r"|\bCONNECTION\s+'|\bdblink_connect\s*\(", re.I)),
    ("config_global", re.compile(r"^\s*ALTER\s+(DATABASE|SYSTEM)\b", re.I)),
    ("visao_materializada_com_dados", re.compile(r"\bWITH\s+DATA\s*;", re.I)),
    ("objeto_fora_de_public", re.compile(
        r"^\s*CREATE\s+(OR\s+REPLACE\s+)?(UNLOGGED\s+)?(TABLE|FUNCTION|PROCEDURE|VIEW|MATERIALIZED\s+VIEW|SEQUENCE|TYPE"
        r"|DOMAIN|AGGREGATE)\s+(?!public\.)\"?[a-z_][a-z0-9_]*\"?\.", re.I)),
    ("jwt", re.compile(r"eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.")),
    ("chave_conhecida", re.compile(r"\b(sk_(live|test)_[A-Za-z0-9]{8,}|sb_secret_[A-Za-z0-9_-]{8,}|sbp_[A-Za-z0-9]{20,}"
                                   r"|ghp_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|xox[baprs]-[A-Za-z0-9-]{10,})")),
    ("chave_privada", re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----")),
    ("url_com_credencial", re.compile(r"[a-z][a-z0-9+.-]*://[^/\s:@']+:[^/\s@']+@", re.I)),
    ("bearer", re.compile(r"\bBearer\s+[A-Za-z0-9._~+/-]{16,}")),
]
# REVISÃO: pode ser legítimo, mas só Fabrício decide (dado pessoal, endpoint, identificador fixo, segredo provável).
REVIEW = [
    ("url", re.compile(r"\bhttps?://[^\s'\")]+", re.I)),
    ("email", re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b")),
    ("uuid_literal", re.compile(r"'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'", re.I)),
    ("ip", re.compile(r"\b(?:\d{1,3}\.){3}\d{1,3}\b")),
    ("literal_opaco_longo", re.compile(r"'[A-Za-z0-9+/=_-]{40,}'")),
    ("parametro_sensivel", re.compile(r"(set_config\s*\(\s*'[^']*(key|secret|token|pass|jwt)[^']*'"
                                      r"|\bSET\s+\"?[a-z_.]*(key|secret|token|pass|jwt)[a-z_.]*\"?\s+(TO|=))", re.I)),
    ("segredo_em_runtime", re.compile(r"\b(vault\.|pgsodium|decrypted_secrets)", re.I)),
    ("agendamento", re.compile(r"\bcron\.(schedule|alter_job)\b", re.I)),
    ("http_externo", re.compile(r"\b(net\.http_(get|post|delete)|extensions\.http\b|http_post\s*\()", re.I)),
]
M2_RE = re.compile(r"^CREATE TRIGGER ([a-z_][a-z0-9_]*) (AFTER|BEFORE) INSERT( OR UPDATE( OF [a-z0-9_, ]+)?)? ON auth\.users "
                   r"FOR EACH ROW EXECUTE FUNCTION (public\.)?[a-z_][a-z0-9_]*\(\);$")
M3_RE = re.compile(r"^[a-z0-9_]+\|[0-9A-Za-z._-]+\|[a-z0-9_]+$")


def mask(v: str) -> str:
    return f"{v[:4]}…(len {len(v)})"


def finding_id(fname: str, line: int, cat: str, value: str) -> str:
    return hashlib.sha256(f"{fname}:{line}:{cat}:{value}".encode()).hexdigest()[:16]


def inside_git(p: Path) -> bool:
    for d in [p, *p.parents]:
        if (d / ".git").exists():
            return True
    return False


def scan(dir_: Path, accepted: set[str]) -> dict:
    rep: dict = {"dir": str(dir_), "files": {}, "block": [], "review": [], "structure": []}
    if not dir_.is_dir():
        rep["structure"].append("diretório ausente")
        return rep
    if inside_git(dir_.resolve()):
        rep["block"].append({"cat": "metadado_dentro_de_repositorio_git", "file": "-", "line": 0, "value": "-"})
    present = sorted(x.name for x in dir_.iterdir())
    for extra in sorted(set(present) - set(FILES.values())):
        rep["block"].append({"cat": "arquivo_inesperado", "file": extra, "line": 0, "value": "-"})
    for tag, name in FILES.items():
        f = dir_ / name
        if not f.is_file():
            rep["structure"].append(f"{tag} ausente: {name}")
            continue
        raw = f.read_bytes()
        rep["files"][name] = {"sha256": hashlib.sha256(raw).hexdigest(), "bytes": len(raw)}
        try:
            text = raw.decode("utf-8")
        except UnicodeDecodeError:
            rep["block"].append({"cat": "nao_utf8", "file": name, "line": 0, "value": "-"})
            continue
        lines = text.splitlines()
        rep["files"][name]["lines"] = len(lines)
        for i, ln in enumerate(lines, 1):
            for cat, rx in BLOCK:
                m = rx.search(ln)
                if m:
                    rep["block"].append({"cat": cat, "file": name, "line": i, "value": mask(m.group(0))})
            for cat, rx in REVIEW:
                for m in rx.finditer(ln):
                    fid = finding_id(name, i, cat, m.group(0))
                    rep["review"].append({"id": fid, "cat": cat, "file": name, "line": i, "value": mask(m.group(0)),
                                          "accepted": fid in accepted})
        body = [ln for ln in lines if ln.strip()]
        if tag == "M1":
            n_tables = sum(1 for ln in lines if re.match(r"^CREATE TABLE public\.", ln))
            rep["files"][name]["create_table_public"] = n_tables
            if n_tables == 0:
                rep["structure"].append("M1 sem CREATE TABLE public.* (exportação incompleta)")
        elif tag == "M2":
            names = set()
            for ln in body:
                m = M2_RE.match(ln.strip())
                if not m:
                    rep["block"].append({"cat": "m2_forma_inesperada", "file": name, "line": lines.index(ln) + 1,
                                         "value": mask(ln.strip())})
                else:
                    names.add(m.group(1))
            if not REQUIRED_TRIGGERS <= names:
                rep["structure"].append(f"M2 sem os gatilhos {sorted(REQUIRED_TRIGGERS - names)}")
        elif tag == "M3":
            for ln in body:
                if not M3_RE.match(ln.strip()):
                    rep["block"].append({"cat": "m3_forma_inesperada", "file": name, "line": lines.index(ln) + 1,
                                         "value": mask(ln.strip())})
        elif tag == "M4":
            if len(body) != 1 or not re.fullmatch(r"17\d{4}", body[0].strip()):
                rep["block"].append({"cat": "m4_nao_pg17", "file": name, "line": 1, "value": mask(" ".join(body))})
    unknown = accepted - {r["id"] for r in rep["review"]}
    rep["accept_ids_sem_achado"] = sorted(unknown)
    return rep


def verdict(rep: dict) -> int:
    if rep["block"]:
        return 2
    if rep["structure"] or rep["accept_ids_sem_achado"]:
        return 3 if rep["structure"] else 1
    return 1 if any(not r["accepted"] for r in rep["review"]) else 0


def load_accept(p: Path | None) -> set[str]:
    if p is None:
        return set()
    ids = set()
    for ln in p.read_text(encoding="utf-8").splitlines():
        ln = ln.strip()
        if not ln or ln.startswith("#"):
            continue
        fid, _, why = ln.partition(" ")
        if not re.fullmatch(r"[0-9a-f]{16}", fid) or not why.strip():
            raise SystemExit(f"aceite inválido (esperado '<id> <justificativa>'): {ln[:40]}")
        ids.add(fid)
    return ids


def selftest() -> int:
    good = {
        "live_schema_public.sql": "\\restrict Abc123\nSET statement_timeout = 0;\nCREATE TABLE public.t (id integer);\n"
                                  "CREATE FUNCTION public.f() RETURNS integer LANGUAGE sql AS $$ select 1 $$;\n\\unrestrict Abc123\n",
        "auth_users_triggers.sql": "\n".join(
            f"CREATE TRIGGER {t} AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.f();"
            for t in sorted(REQUIRED_TRIGGERS)) + "\n",
        "extensions.txt": "pgcrypto|1.3|extensions\nplpgsql|1.0|pg_catalog\n",
        "server_version_num.txt": "170006\n",
    }
    jwt = "eyJhbGciOiJIUzI1NiJ9" + ".eyJyb2xlIjoic2VydmljZV9yb2xlIn0" + ".x"
    cases = [  # (título, alterações {arquivo: texto extra no fim do M1 ou substituição}, código esperado, aceitar?)
        ("limpo", {}, 0),
        ("COPY", {"m1+": "COPY public.t (id) FROM stdin;\n1\n\\.\n"}, 2),
        ("INSERT", {"m1+": "INSERT INTO public.t VALUES (1);\n"}, 2),
        ("setval", {"m1+": "SELECT pg_catalog.setval('public.s', 10, true);\n"}, 2),
        ("meta-comando psql", {"m1+": "\\connect postgres\n"}, 2),
        ("papel com senha", {"m1+": "CREATE ROLE x LOGIN PASSWORD 'abc';\n"}, 2),
        ("servidor FDW", {"m1+": "CREATE SERVER s FOREIGN DATA WRAPPER postgres_fdw;\n"}, 2),
        ("JWT em função", {"m1+": f"CREATE FUNCTION public.g() RETURNS text LANGUAGE sql AS $$ select '{jwt}' $$;\n"}, 2),
        ("URL com credencial", {"m1+": "-- postgres://u:segredo@h/db\n"}, 2),
        ("objeto em auth", {"m1+": "CREATE TABLE auth.x (id int);\n"}, 2),
        ("visão com dados", {"m1+": "CREATE MATERIALIZED VIEW public.v AS select 1 WITH DATA;\n"}, 2),
        ("ALTER DATABASE", {"m1+": "ALTER DATABASE postgres SET app.x = 'y';\n"}, 2),
        ("e-mail (revisão)", {"m1+": "COMMENT ON TABLE public.t IS 'admin: fulano@example.com';\n"}, 1),
        ("URL (revisão)", {"m1+": "CREATE FUNCTION public.h() RETURNS text LANGUAGE sql AS $$ select 'https://hook.example/x' $$;\n"}, 1),
        ("UUID fixo (revisão)", {"m1+": "CREATE POLICY p ON public.t USING (auth.uid() = '11111111-1111-1111-1111-111111111111');\n"}, 1),
        ("vault (revisão)", {"m1+": "CREATE FUNCTION public.k() RETURNS text LANGUAGE sql AS $$ select secret from vault.decrypted_secrets $$;\n"}, 1),
        ("revisão aceita", {"m1+": "COMMENT ON TABLE public.t IS 'admin: fulano@example.com';\n", "accept": True}, 0),
        ("M2 forma inesperada", {"m2": "CREATE TRIGGER x AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION f(); DROP TABLE y;\n"}, 2),
        ("M2 incompleto", {"m2": "CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.f();\n"}, 3),
        ("M3 inesperado", {"m3": "pgcrypto 1.3\n"}, 2),
        ("M4 não 17", {"m4": "160004\n"}, 2),
        ("arquivo extra", {"extra": True}, 2),
        ("arquivo ausente", {"drop_m3": True}, 3),
        ("dentro de repositório git", {"git": True}, 2),
    ]
    bad = 0
    for title, ch, want in cases:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            if ch.get("git"):
                (root / ".git").mkdir()
            d = root / "in"
            d.mkdir()
            files = dict(good)
            files["live_schema_public.sql"] += ch.get("m1+", "")
            if "m2" in ch:
                files["auth_users_triggers.sql"] = ch["m2"]
            if "m3" in ch:
                files["extensions.txt"] = ch["m3"]
            if "m4" in ch:
                files["server_version_num.txt"] = ch["m4"]
            if ch.get("drop_m3"):
                del files["extensions.txt"]
            for n, t in files.items():
                (d / n).write_text(t, encoding="utf-8")
            if ch.get("extra"):
                (d / "data.sql").write_text("x", encoding="utf-8")
            acc: set[str] = set()
            if ch.get("accept"):
                acc = {r["id"] for r in scan(d, set())["review"]}
            rep = scan(d, acc)
            got = verdict(rep)
            leaked = jwt in json.dumps(rep) or "u:segredo@" in json.dumps(rep) or "fulano@example.com" in json.dumps(rep)
            ok = got == want and not leaked
            bad += not ok
            print(f"  {'PASS' if ok else 'FAIL'} {title} (código {got}, esperado {want}{', VAZOU VALOR' if leaked else ''})")
    print(f"SELFTEST {'PASS' if not bad else 'FAIL'}: {len(cases) - bad}/{len(cases)}")
    return 1 if bad else 0


def main(argv: list[str]) -> int:
    if argv == ["--selftest"]:
        return selftest()
    args = dict(zip(argv[::2], argv[1::2]))
    if len(argv) % 2 or not {"--in", "--out"} <= set(args) or set(args) - {"--in", "--out", "--accept"}:
        print(__doc__)
        return 3
    out = Path(args["--out"])
    din = Path(args["--in"])
    if din.resolve() in [out.resolve(), *out.resolve().parents]:  # Python 3.8: sem Path.is_relative_to
        print("o relatório não pode ficar dentro da pasta do metadado")
        return 3
    rep = scan(din, load_accept(Path(args["--accept"]) if "--accept" in args else None))
    code = verdict(rep)
    rep["verdict"] = {0: "LIMPO", 1: "REVISAO_PENDENTE", 2: "BLOQUEIO", 3: "ESTRUTURA_INCOMPLETA"}[code]
    out.write_text(json.dumps(rep, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"L1 metadado: {rep['verdict']} · bloqueios {len(rep['block'])} · revisões {len(rep['review'])} "
          f"(pendentes {sum(1 for r in rep['review'] if not r['accepted'])}) · estrutura {len(rep['structure'])}")
    for b in rep["block"][:20]:
        print(f"  BLOQUEIO {b['cat']} {b['file']}:{b['line']} {b['value']}")
    for r in [r for r in rep["review"] if not r["accepted"]][:50]:
        print(f"  REVISÃO {r['id']} {r['cat']} {r['file']}:{r['line']} {r['value']}")
    for s in rep["structure"]:
        print(f"  ESTRUTURA {s}")
    return code


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
