#!/usr/bin/env python3
"""Pokédex P9-2 — interpretação mecânica do registro run-… da validação 5900 (sentinela P92OK).

O executor oficial (scripts/v1-13/Invoke-ReviewedSql.ps1 v1.4) roda cada passo pela Supabase CLI
(`db query`, Management API) e NÃO reconhece sentinela: a 5900 termina por desenho em exceção com
SQLSTATE P92OK, então o executor sempre registra "STOP: erro no passo 2" (exit 2). Este verificador
é a etapa SEPARADA que lê o registro e decide PASS, FAIL ou INDETERMINADO. Só lê arquivos; não
conecta em nada e não altera o registro.

Uso (na pasta do pacote, com o sha256 AUDITADO do manifesto, como no executor):
    python -I verify_p92_5900_result.py --projeto <ref> --sha-manifesto <sha256> <pasta run-…>

Saída: relatório em JSON; exit 0 = PASS, 1 = FAIL, 2 = INDETERMINADO (e erro de uso).

Regra: PASS exige TODAS as condições; qualquer falha comprovada = FAIL; qualquer resposta
desconhecida, incompleta, truncada ou ambígua = INDETERMINADO. Nunca PASS por texto livre: a
expressão "5900 PASS" só conta dentro da ÚNICA resposta SQL da Management API, com SQLSTATE
exatamente P92OK no lugar do SQLSTATE.

Formato de referência (envelope ESTRUTURAL observado em execuções reais do mesmo executor — 5898
P8-B e 5899 P8-H; a 5900 ainda não foi executada): stderr do passo com linhas da CLI e uma linha
    unexpected status 400: {"message":"Failed to run sql query: ERROR:  <SQLSTATE>: <mensagem>\\n
    CONTEXT:  PL/pgSQL function inline_code_block line <n> at RAISE\\n"}
e stdout vazio. O número da linha do bloco e as mensagens informativas da CLI não são exigidos.
"""
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

PACKAGE_DIR = Path(__file__).resolve().parent
PKG_REL = "database\\proposals\\2026-12-02-p9-2-species-inventory-reads\\"
MANIFEST = "P92_VALIDATION_MANIFEST.txt"
POST = "P92_POST_readonly.sql"
HARNESS = "5900_validate_p9_species_inventory_reads.sql"
STEPS = [(1, POST, "gate"), (2, HARNESS, "write")]
ROLE = "postgres"
CLI = "supabase@3.2.0"

SENTINEL_SQLSTATE = "P92OK"
# Mesmo formato do RAISE final da 5900 (o static check confere a correspondência com o script).
SENTINEL_FORMAT = "5900 PASS itens=% exemplares=% livres=% alocados=% ms=% %"
STATES = ("segundo titular testado", "sem segundo titular")
INT = r"(0|[1-9][0-9]{0,8})"
SENTINEL_RE = re.compile(
    r"5900 PASS itens=" + INT + r" exemplares=" + INT + r" livres=" + INT + r" alocados=" + INT
    + r" ms=(0|[1-9][0-9]{0,8})(?:\.([0-9]{1,3}))? (" + "|".join(map(re.escape, STATES)) + r")")
API_PREFIX = "unexpected status "
API_RE = re.compile(r"unexpected status (\d{3}): (\{.*\})")
SQL_PREFIX = "Failed to run sql query: "
FIRST_RE = re.compile(r"ERROR:  ([0-9A-Z]{5}): (.*)")
CONTEXT_RAISE_RE = re.compile(r"CONTEXT:  PL/pgSQL function inline_code_block line [0-9]+ at RAISE")
RESULT_RE = re.compile(r"STOP: erro no passo 2 \(exit (-?[0-9]+)\)")
REF_RE = re.compile(r"[a-z0-9]{20}")
# Linhas informativas conhecidas da CLI: toleradas, nunca exigidas. Outra linha = INDETERMINADO.
TARGET_RE = re.compile(r"Target: project .* \(([a-z0-9]+)\) · [a-z]+")
CONFIRMED_RE = re.compile(r"Confirmed by --yes: Run a SQL statement on project .* \(([a-z0-9]+)\) · [a-z]+")
BENIGN = [re.compile(p) for p in (
    r"A new version of Supabase CLI is available: v[0-9.]+ \(currently installed v[0-9.]+\)",
    r"We recommend updating regularly for new features and bug fixes: https://supabase\.com/\S*",
    r"Try rerunning the command with --debug to troubleshoot the error\.",
)]
RUN_FILES = {"run.json", "passo01.stdout.json", "passo01.stderr.txt", "passo02.stdout.json", "passo02.stderr.txt"}


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class Verdict:
    def __init__(self):
        self.fail, self.indet, self.ok = [], [], []

    def F(self, msg):
        self.fail.append(msg)

    def I(self, msg):
        self.indet.append(msg)

    def P(self, msg):
        self.ok.append(msg)

    @property
    def status(self):
        return "FAIL" if self.fail else "INDETERMINADO" if self.indet else "PASS"


def check_package(v, sha_manifesto, pkg):
    """Critério 2: o pacote local é exatamente o auditado (manifesto e arquivos dos passos)."""
    man = pkg / MANIFEST
    if not man.is_file():
        v.I(f"manifesto {MANIFEST} ausente no pacote")
        return None
    if sha256(man) != sha_manifesto:
        v.F("sha256 do manifesto do pacote difere do sha auditado informado")
        return None
    rows = [l.split("|") for l in man.read_text(encoding="utf-8-sig").splitlines() if l.strip() and not l.startswith("#")]
    expected = [(str(n), PKG_REL + f, m) for n, f, m in STEPS]
    if [(r[0], r[1], r[3]) for r in rows if len(r) == 4] != expected or len(rows) != len(STEPS):
        v.F("manifesto com passos, arquivos ou modos diferentes de POST(gate) → 5900(write)")
        return None
    for r in rows:
        f = pkg / r[1].split("\\")[-1]
        if not f.is_file() or sha256(f) != r[2]:
            v.F(f"arquivo do pacote difere do hash do manifesto: {r[1].split(chr(92))[-1]}")
            return None
    v.P("pacote íntegro: manifesto = sha auditado; POST e 5900 = hashes do manifesto")
    return {int(r[0]): {"arquivo": r[1], "sha256": r[2], "modo": r[3]} for r in rows}


def check_run_json(v, run, projeto, sha_manifesto, steps):
    """Critérios 1, 3, 4 e 5: identidade, gate do passo 1, passo 2 executado com exit ≠ 0."""
    p = run / "run.json"
    try:
        d = json.loads(p.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError) as e:
        v.I(f"run.json ausente ou ilegível ({type(e).__name__})")
        return None
    if not isinstance(d, dict):
        v.I("run.json não é um objeto")
        return None
    if d.get("projeto") != projeto:
        v.F("run.json: projeto diferente do informado")
    if d.get("manifesto") != PKG_REL + MANIFEST:
        v.F("run.json: manifesto não é o de validação da P9-2")
    if d.get("manifesto_sha256") != sha_manifesto:
        v.F("run.json: sha256 do manifesto difere do sha auditado")
    if d.get("papel") != ROLE:
        v.F("run.json: papel diferente de postgres")
    if d.get("cli") != CLI:
        v.I(f"run.json: CLI diferente de {CLI} (formato de resposta não conferido para outra versão)")
    passos = d.get("passos")
    if not isinstance(passos, list) or not all(isinstance(x, dict) for x in passos):
        v.I("run.json: lista de passos ausente ou malformada")
        return None
    if len(passos) >= 1:
        p1 = passos[0]
        s1 = steps.get(1, {}) if steps else {}
        if (p1.get("passo"), p1.get("arquivo"), p1.get("sha256"), p1.get("modo")) != (1, s1.get("arquivo"), s1.get("sha256"), "gate"):
            v.F("passo 1 não é o POST auditado em modo gate")
        elif p1.get("exit") != 0 or p1.get("gate_ok") is not True or p1.get("gate_motivos") not in ([], None):
            v.F("passo 1 (POST) não passou no gate")
        else:
            v.P("passo 1: POST auditado, exit 0, gate aprovado")
    if len(passos) != 2:
        (v.F if len(passos) < 2 else v.I)(f"run.json com {len(passos)} passo(s); esperados 2")
        return None
    p2 = passos[1]
    s2 = steps.get(2, {}) if steps else {}
    if (p2.get("passo"), p2.get("arquivo"), p2.get("sha256"), p2.get("modo")) != (2, s2.get("arquivo"), s2.get("sha256"), "write"):
        v.F("passo 2 não é a 5900 auditada em modo write")
        return None
    ex = p2.get("exit")
    if not isinstance(ex, int) or isinstance(ex, bool):
        v.I("passo 2 sem código de saída")
        return None
    if ex == 0:
        v.F("passo 2 terminou com exit 0: a sentinela não foi levantada")
        return None
    m = RESULT_RE.match(str(d.get("resultado", "")))
    if not m or int(m.group(1)) != ex:
        v.I("resultado do executor incoerente com o exit do passo 2")
        return None
    v.P(f"passo 2: 5900 auditada, modo write, exit {ex} (esperado ≠ 0)")
    return d


def check_files(v, run):
    names = {p.name for p in run.iterdir()}
    extra = sorted(names - RUN_FILES)
    if extra:
        v.I(f"arquivos inesperados no registro: {', '.join(extra)}")
    try:
        p1 = json.loads((run / "passo01.stdout.json").read_text(encoding="utf-8-sig"))
        if not (isinstance(p1, list) and len(p1) == 1 and isinstance(p1[0], dict) and list(p1[0]) == ["p92_post"]):
            v.I("saída do passo 1 não é a linha única p92_post")
    except (OSError, ValueError):
        v.I("saída do passo 1 ausente ou ilegível")
    try:
        out2 = (run / "passo02.stdout.json").read_text(encoding="utf-8-sig")
    except OSError:
        v.I("stdout do passo 2 ausente")
        return
    if out2.strip():
        v.I("stdout do passo 2 não está vazio")


def check_stderr(v, run, projeto):
    """Critérios 6 a 10: uma resposta SQL da API, SQLSTATE P92OK, mensagem e contadores válidos."""
    try:
        raw = (run / "passo02.stderr.txt").read_text(encoding="utf-8-sig")
    except (OSError, UnicodeDecodeError):
        v.I("stderr do passo 2 ausente ou ilegível")
        return None
    api = []
    for line in raw.splitlines():
        s = line.rstrip("\r")
        if s.startswith(API_PREFIX):
            api.append(s)
            continue
        if not s.strip():
            continue
        t = TARGET_RE.fullmatch(s) or CONFIRMED_RE.fullmatch(s)
        if t:
            if t.group(1) != projeto:
                v.F("stderr: a CLI apontou outro projeto")
            continue
        if any(b.fullmatch(s) for b in BENIGN):
            continue
        v.I(f"stderr: linha desconhecida: {s[:120]}")
    if len(api) != 1:
        v.I(f"stderr: {len(api)} resposta(s) da Management API; esperada exatamente 1")
        return None
    m = API_RE.fullmatch(api[0])
    if not m:
        v.I("stderr: resposta da API sem JSON completo (truncada ou em outro formato)")
        return None
    if m.group(1) != "400":
        v.I(f"stderr: status HTTP {m.group(1)}; só 400 corresponde a erro SQL")
        return None
    try:
        body = json.loads(m.group(2))
    except ValueError:
        v.I("stderr: JSON da API inválido ou truncado")
        return None
    if not isinstance(body, dict) or list(body) != ["message"] or not isinstance(body["message"], str):
        v.I("stderr: JSON da API com estrutura inesperada (esperado só \"message\")")
        return None
    msg = body["message"]
    if not msg.startswith(SQL_PREFIX):
        v.I("stderr: a resposta 400 não é um erro de execução SQL")
        return None
    pg = msg[len(SQL_PREFIX):]
    lines = pg.split("\n")
    first = FIRST_RE.fullmatch(lines[0])
    if not first:
        v.I("erro SQL sem a forma 'ERROR:  <SQLSTATE>: <mensagem>'")
        return None
    sqlstate, text = first.group(1), first.group(2)
    if sqlstate != SENTINEL_SQLSTATE:
        v.F(f"SQLSTATE {sqlstate} (≠ {SENTINEL_SQLSTATE}): {text[:160]}")
        return None
    if lines[-1] != "":
        v.I("mensagem SQL sem a quebra final (truncada)")
        return None
    rest = lines[1:-1]
    if pg.count("ERROR:") != 1 or re.search(r"(FATAL|PANIC|WARNING):", pg):
        v.I("mensagem SQL com mais de um erro ou aviso")
        return None
    if not rest or not all(l.startswith("CONTEXT:  ") for l in rest) or sum(bool(CONTEXT_RAISE_RE.fullmatch(l)) for l in rest) != 1:
        v.I("mensagem SQL sem exatamente um CONTEXT de RAISE do bloco, ou com linhas de outro tipo")
        return None
    s = SENTINEL_RE.fullmatch(text)
    if not s:
        v.I("SQLSTATE P92OK com mensagem fora do formato da sentinela (incompleta ou alterada)")
        return None
    itens, exemplares, livres, alocados = (int(s.group(i)) for i in range(1, 5))
    data = {"itens": itens, "exemplares": exemplares, "livres": livres, "alocados": alocados,
            "ms": float(s.group(5) + ("." + s.group(6) if s.group(6) else "")), "estado": s.group(7)}
    if itens < 1 or exemplares < itens or livres + alocados != exemplares:
        v.F("contadores incoerentes (itens ≥ 1, exemplares ≥ itens, livres + alocados = exemplares)")
        return data
    v.P("resposta única da API: erro SQL com SQLSTATE P92OK, sentinela completa e contadores coerentes")
    return data


def verify(run_dir, projeto, sha_manifesto, pkg=PACKAGE_DIR):
    v = Verdict()
    run = Path(run_dir)
    data = None
    if not REF_RE.fullmatch(projeto or "") or not re.fullmatch(r"[0-9a-f]{64}", sha_manifesto or ""):
        v.I("uso: --projeto (ref de 20 caracteres) e --sha-manifesto (sha256 em minúsculas) obrigatórios")
    elif not run.is_dir():
        v.I("pasta do registro não encontrada")
    else:
        steps = check_package(v, sha_manifesto, Path(pkg))
        if steps is not None and check_run_json(v, run, projeto, sha_manifesto, steps) is not None:
            check_files(v, run)
            data = check_stderr(v, run, projeto)
    return {"resultado": v.status, "registro": run.name, "falhas": v.fail, "indeterminacoes": v.indet,
            "conferido": v.ok, "sentinela": data}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--projeto", required=True)
    ap.add_argument("--sha-manifesto", required=True)
    ap.add_argument("registro")
    a = ap.parse_args(argv)
    rep = verify(a.registro, a.projeto, a.sha_manifesto)
    print(json.dumps(rep, ensure_ascii=False, indent=2))
    return {"PASS": 0, "FAIL": 1}.get(rep["resultado"], 2)


if __name__ == "__main__":
    sys.exit(main())
