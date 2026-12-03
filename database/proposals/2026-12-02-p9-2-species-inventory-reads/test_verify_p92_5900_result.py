#!/usr/bin/env python3
"""Testes OFFLINE do verify_p92_5900_result.py com registros SINTÉTICOS.

Nenhuma amostra aqui é saída real da 5900 (ela ainda não foi executada). Os registros são montados
com o ENVELOPE ESTRUTURAL observado em execuções reais do mesmo executor (5898/5899): run.json do
executor v1.4, linhas da CLI no stderr e a resposta "unexpected status 400" da Management API. O
projeto é fictício. Também há testes de MUTAÇÃO do próprio verificador: desligar um controle tem de
fazer algum caso negativo virar PASS (senão os testes não provariam o controle).

Executar nesta pasta: python -I test_verify_p92_5900_result.py
"""
import hashlib
import importlib.util
import json
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SRC = HERE / "verify_p92_5900_result.py"
REF = "abcdefghijklmnopqrst"  # fictício
PKG = "database\\proposals\\2026-12-02-p9-2-species-inventory-reads\\"


def load(source=None, name="vp"):
    spec = importlib.util.spec_from_loader(name, loader=None)
    mod = importlib.util.module_from_spec(spec)
    mod.__dict__["__file__"] = str(SRC)
    exec(compile(source if source is not None else SRC.read_text(encoding="utf-8"), str(SRC), "exec"), mod.__dict__)
    return mod


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


MAN_SHA = sha(HERE / "P92_VALIDATION_MANIFEST.txt")
ROWS = [l.split("|") for l in (HERE / "P92_VALIDATION_MANIFEST.txt").read_text(encoding="utf-8").splitlines() if l and not l.startswith("#")]
GOOD_MSG = ("Failed to run sql query: ERROR:  P92OK: 5900 PASS itens=39 exemplares=96 livres=58 alocados=38 "
            "ms=15.4 sem segundo titular\nCONTEXT:  PL/pgSQL function inline_code_block line 3 at RAISE\n")
TARGET = f"Target: project mimikyu-core ({REF}) · production"
CONFIRMED = f"Confirmed by --yes: Run a SQL statement on project mimikyu-core ({REF}) · production"
TRY = "Try rerunning the command with --debug to troubleshoot the error."


def api(msg, status=400, extra=None):
    body = {"message": msg}
    if extra:
        body.update(extra)
    return f"unexpected status {status}: " + json.dumps(body, ensure_ascii=False, separators=(",", ":"))


def build(root, *, stderr=None, msg=GOOD_MSG, exit2=1, run_patch=None, stdout2="", extra_files=(), p1_out=None, bom=True, run_text=None):
    run = Path(root) / "run-20990101T000000Z"
    run.mkdir()
    d = {
        "manifesto": PKG + "P92_VALIDATION_MANIFEST.txt", "manifesto_sha256": MAN_SHA, "projeto": REF,
        "papel": "postgres", "cli": "supabase@3.2.0", "expectativas": "", "expectativas_sha256": "",
        "inicio_utc": "2099-01-01T00:00:00.000Z",
        "passos": [
            {"passo": 1, "arquivo": ROWS[0][1], "sha256": ROWS[0][2], "modo": "gate", "inicio_utc": "x", "fim_utc": "x",
             "exit": 0, "gate_ok": True, "gate_motivos": []},
            {"passo": 2, "arquivo": ROWS[1][1], "sha256": ROWS[1][2], "modo": "write", "inicio_utc": "x", "fim_utc": "x",
             "exit": exit2},
        ],
        "resultado": f"STOP: erro no passo 2 (exit {exit2}) — conferir se a transação foi desfeita; sem rollback redundante",
        "fim_utc": "x",
    }
    if run_patch:
        run_patch(d)
    text = run_text if run_text is not None else json.dumps(d, ensure_ascii=False, indent=4)
    (run / "run.json").write_text(("\ufeff" if bom else "") + text, encoding="utf-8")
    (run / "passo01.stdout.json").write_text(p1_out if p1_out is not None else '[\n  {\n    "p92_post": {"executor": "postgres"}\n  }\n]\n', encoding="utf-8")
    (run / "passo01.stderr.txt").write_text(TARGET + "\n" + CONFIRMED + "\n", encoding="utf-8")
    (run / "passo02.stdout.json").write_text(stdout2, encoding="utf-8")
    lines = stderr if stderr is not None else [TARGET, CONFIRMED, api(msg), TRY]
    (run / "passo02.stderr.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    for f in extra_files:
        (run / f).write_text("", encoding="utf-8")
    return run


def M(old, new):
    return GOOD_MSG.replace(old, new, 1)


def patch(fn):
    return {"run_patch": fn}


def set_(path, value):
    def f(d):
        o = d
        for k in path[:-1]:
            o = o[k]
        o[path[-1]] = value
    return f


NOTICE = ["A new version of Supabase CLI is available: v3.4.0 (currently installed v3.2.0)",
          "We recommend updating regularly for new features and bug fixes: https://supabase.com/docs/guides/cli/getting-started#updating-the-supabase-cli"]

CASES = [
    # (nome, kwargs de build, esperado, kwargs de verify)
    ("positivo: envelope completo", {}, "PASS", {}),
    ("positivo: com aviso de atualização da CLI", {"stderr": [TARGET, CONFIRMED] + NOTICE + [api(GOOD_MSG), TRY]}, "PASS", {}),
    ("positivo: só a resposta da API (sem linhas informativas)", {"stderr": [api(GOOD_MSG)]}, "PASS", {}),
    ("positivo: segundo titular testado, outra linha do bloco", {"msg": M("sem segundo titular", "segundo titular testado").replace("line 3", "line 241")}, "PASS", {}),
    ("positivo: run.json sem BOM, CRLF no stderr", {"bom": False, "stderr": [TARGET + "\r", api(GOOD_MSG) + "\r"]}, "PASS", {}),
    # SQLSTATE diferente
    ("SQLSTATE P0001 (5900 FAIL)", {"msg": "Failed to run sql query: ERROR:  P0001: 5900 FAIL 1: totais divergem da contagem direta\nCONTEXT:  PL/pgSQL function inline_code_block line 80 at RAISE\n"}, "FAIL", {}),
    ("SQLSTATE 22023", {"msg": "Failed to run sql query: ERROR:  22023: INVALID_SORT\nCONTEXT:  PL/pgSQL function public.get_my_species_inventory_items(integer,integer,integer,text) line 12 at RAISE\n"}, "FAIL", {}),
    ("SQLSTATE 25006 (escrita bloqueada)", {"msg": "Failed to run sql query: ERROR:  25006: cannot execute INSERT in a read-only transaction\n"}, "FAIL", {}),
    ("SQLSTATE 42601 com LINE", {"msg": "Failed to run sql query: ERROR:  42601: syntax error at end of input\nLINE 197:     if x then\n                ^\n"}, "FAIL", {}),
    ("400 genérico (timeout 57014)", {"msg": "Failed to run sql query: ERROR:  57014: canceling statement due to statement timeout\n"}, "FAIL", {}),
    ("texto da sentinela sob outro SQLSTATE", {"msg": M("ERROR:  P92OK: 5900", "ERROR:  P0001: P92OK: 5900")}, "FAIL", {}),
    ("sentinela completa sob SQLSTATE P0001", {"msg": M("ERROR:  P92OK: ", "ERROR:  P0001: ")}, "FAIL", {}),
    ("'5900 PASS' em texto livre + erro P0001", {"stderr": [TARGET, "5900 PASS itens=1 exemplares=1 livres=1 alocados=0 ms=1.0 sem segundo titular",
                                                           api("Failed to run sql query: ERROR:  P0001: 5900 FAIL 2: paginação incoerente (RECENT)\n")]}, "FAIL", {}),
    ("'5900 PASS' só em texto livre, sem resposta da API", {"stderr": [TARGET, "ERROR:  P92OK: 5900 PASS itens=39 exemplares=96 livres=58 alocados=38 ms=15.4 sem segundo titular"]}, "INDETERMINADO", {}),
    # mensagem incompleta / alterada
    ("sentinela sem ms e estado", {"msg": M(" ms=15.4 sem segundo titular", "")}, "INDETERMINADO", {}),
    ("sentinela com estado desconhecido", {"msg": M("sem segundo titular", "titular parcial")}, "INDETERMINADO", {}),
    ("sentinela com sufixo extra", {"msg": M("sem segundo titular", "sem segundo titular ok")}, "INDETERMINADO", {}),
    ("sentinela de outro harness (5899)", {"msg": M("5900 PASS", "5899 PASS")}, "INDETERMINADO", {}),
    # contadores inválidos
    ("contador não numérico", {"msg": M("itens=39", "itens=x")}, "INDETERMINADO", {}),
    ("contador com zero à esquerda", {"msg": M("itens=39", "itens=039")}, "INDETERMINADO", {}),
    ("contador negativo", {"msg": M("livres=58", "livres=-58")}, "INDETERMINADO", {}),
    ("livres + alocados ≠ exemplares", {"msg": M("livres=58", "livres=57")}, "FAIL", {}),
    ("itens = 0", {"msg": M("itens=39 exemplares=96 livres=58 alocados=38", "itens=0 exemplares=0 livres=0 alocados=0")}, "FAIL", {}),
    ("exemplares < itens", {"msg": M("itens=39", "itens=97")}, "FAIL", {}),
    # erro adicional
    ("duas respostas da API", {"stderr": [TARGET, api(GOOD_MSG), api(GOOD_MSG)]}, "INDETERMINADO", {}),
    ("segundo ERROR dentro da mensagem", {"msg": GOOD_MSG + "ERROR:  P0001: outro\n"}, "INDETERMINADO", {}),
    ("WARNING dentro da mensagem", {"msg": GOOD_MSG.replace("\nCONTEXT", "\nWARNING:  algo\nCONTEXT")}, "INDETERMINADO", {}),
    ("linha DETAIL inesperada", {"msg": GOOD_MSG.replace("\nCONTEXT", "\nDETAIL:  x\nCONTEXT")}, "INDETERMINADO", {}),
    ("CONTEXT que não é RAISE do bloco", {"msg": M("PL/pgSQL function inline_code_block line 3 at RAISE", "SQL statement \"select 1\"")}, "INDETERMINADO", {}),
    ("linha de erro desconhecida no stderr", {"stderr": [TARGET, "Error: connection reset by peer", api(GOOD_MSG)]}, "INDETERMINADO", {}),
    ("CLI apontando outro projeto", {"stderr": [TARGET.replace(REF, "zzzzzzzzzzzzzzzzzzzz"), api(GOOD_MSG)]}, "FAIL", {}),
    # saída truncada
    ("JSON da API truncado", {"stderr": [TARGET, api(GOOD_MSG)[:-12]]}, "INDETERMINADO", {}),
    ("mensagem sem a quebra final", {"msg": GOOD_MSG.rstrip("\n")}, "INDETERMINADO", {}),
    ("mensagem cortada no CONTEXT", {"msg": GOOD_MSG.split("\nCONTEXT")[0] + "\n"}, "INDETERMINADO", {}),
    ("truncada no meio de uma segunda linha CONTEXT", {"msg": GOOD_MSG + "CONTEXT:  SQL sta"}, "INDETERMINADO", {}),
    ("stderr vazio", {"stderr": []}, "INDETERMINADO", {}),
    # estrutura inesperada
    ("JSON com chave extra", {"stderr": [api(GOOD_MSG, extra={"code": "P92OK"})]}, "INDETERMINADO", {}),
    ("status 500", {"stderr": [api(GOOD_MSG, status=500)]}, "INDETERMINADO", {}),
    ("400 que não é erro SQL", {"msg": "Invalid request\n"}, "INDETERMINADO", {}),
    ("SQLSTATE ausente no formato", {"msg": M("ERROR:  P92OK: ", "ERROR:  ")}, "INDETERMINADO", {}),
    ("stdout do passo 2 não vazio", {"stdout2": "[]\n"}, "INDETERMINADO", {}),
    ("arquivo de passo 3 no registro", {"extra_files": ["passo03.stderr.txt"]}, "INDETERMINADO", {}),
    ("saída do gate fora do formato", {"p1_out": "[]"}, "INDETERMINADO", {}),
    ("resultado incoerente com o exit", patch(set_(["resultado"], "PASS (todos os passos concluídos e gates aprovados)")), "INDETERMINADO", {}),
    ("CLI de outra versão", patch(set_(["cli"], "supabase@3.9.0")), "INDETERMINADO", {}),
    ("run.json ilegível (truncado)", {"run_text": '{"manifesto": "database'}, "INDETERMINADO", {}),
    # identidade e integridade
    ("exit 0 no passo 2", {"exit2": 0}, "FAIL", {}),
    ("projeto informado diferente", {}, "FAIL", {"projeto": "zzzzzzzzzzzzzzzzzzzz"}),
    ("run.json de outro projeto (stderr sem linha Target)", {"stderr": [api(GOOD_MSG)], **patch(set_(["projeto"], "zzzzzzzzzzzzzzzzzzzz"))}, "FAIL", {}),
    ("sha do manifesto informado diferente", {}, "FAIL", {"sha": "0" * 64}),
    ("run.json de outro manifesto", patch(set_(["manifesto"], PKG + "P92_MANIFEST.txt")), "FAIL", {}),
    ("passo 2 com sha diferente", patch(set_(["passos", 1, "sha256"], "f" * 64)), "FAIL", {}),
    ("passo 2 em modo read", patch(set_(["passos", 1, "modo"], "read")), "FAIL", {}),
    ("gate do passo 1 reprovado", patch(set_(["passos", 0, "gate_ok"], False)), "FAIL", {}),
    ("só o passo 1", patch(lambda d: d["passos"].pop()), "FAIL", {}),
    ("papel diferente", patch(set_(["papel"], "authenticated")), "FAIL", {}),
]

# Mutações do verificador: cada uma desliga um controle; algum caso negativo tem de virar PASS.
VMUTS = [
    ("sem checagem de SQLSTATE", "    if sqlstate != SENTINEL_SQLSTATE:", "    if False:"),
    ("sem aritmética dos contadores", "    if itens < 1 or exemplares < itens or livres + alocados != exemplares:", "    if False:"),
    ("aceita várias respostas da API", "    if len(api) != 1:", "    if not api:"),
    ("aceita linha desconhecida", "        v.I(f\"stderr: linha desconhecida: {s[:120]}\")", "        pass"),
    ("aceita exit 0", "    if ex == 0:", "    if False:"),
    ("aceita mensagem truncada", "    if lines[-1] != \"\":", "    if False:"),
    ("ignora o projeto", "    if d.get(\"projeto\") != projeto:", "    if False:"),
]


def run_cases(mod):
    results = []
    for name, bk, expected, vk in CASES:
        with tempfile.TemporaryDirectory() as td:
            run = build(td, **bk)
            rep = mod.verify(run, vk.get("projeto", REF), vk.get("sha", MAN_SHA), HERE)
            results.append((name, expected, rep["resultado"], rep))
    return results


def main():
    src = SRC.read_text(encoding="utf-8")
    mod = load(src)
    fails = 0
    res = run_cases(mod)
    for name, exp, got, rep in res:
        ok = exp == got
        fails += not ok
        print(("OK   " if ok else "FAIL ") + f"[{exp:<13}] {name}" + ("" if ok else f"  → veio {got}: {rep['falhas'] + rep['indeterminacoes']}"))
    print()
    for name, old, new in VMUTS:
        if src.count(old) != 1:
            print(f"MUT-FAIL {name} (trecho ausente ou repetido)")
            fails += 1
            continue
        m = load(src.replace(old, new, 1), "vp_mut")
        flipped = [n for (n, exp, got, _), (_, _, mgot, _) in zip(res, run_cases(m)) if exp != "PASS" and mgot == "PASS"]
        print(("MUT-PASS " if flipped else "MUT-FAIL ") + name + (f" ← {flipped[0]}" if flipped else ""))
        fails += not flipped
    print(f"\n{len(CASES)} casos ({sum(1 for c in CASES if c[2] == 'PASS')} positivos), {len(VMUTS)} mutações, {fails} falha(s)")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
