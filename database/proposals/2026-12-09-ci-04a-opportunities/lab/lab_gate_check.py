"""CI-04a — avaliação dos gates no LABORATÓRIO (regras do executor STD-005 v1.4 + esquema obrigatório, LAB-02).

Uso:
    python -I -B lab_gate_check.py pre:L3_pre.json post:L3_post.json   # avalia em ordem; 0 = PASS, 1 = STOP, 2 = uso
    python -I -B lab_gate_check.py l2:L2_check.json
    python -I -B lab_gate_check.py --harness L4_harness.log           # veredito do harness 5909 (sentinela)
    python -I -B lab_gate_check.py --selftest                          # casos controlados (sem banco)

Tipos de gate: pre (CI04A_PRE_readonly.sql), post (CI04A_POST_readonly.sql), l2 (lab/L2_reference_check.sql).
Cada arquivo é a saída de `psql -X -q -t -A -f <gate>.sql`: exatamente uma linha com um objeto JSON.

Regras por gate (LAB-02: o esquema é exigido, não inferido do que veio):
  - arquivo existente, não vazio, uma linha, um objeto JSON;
  - EXATAMENTE as chaves do esquema do tipo: chave ausente = STOP, chave inesperada = STOP;
  - tipos: executor = "postgres"; critérios booleanos = true (bool, não texto); *_md5 = 32 hexadecimais;
  - entre gates consecutivos com *_md5: o CONJUNTO de chaves *_md5 precisa ser o mesmo e cada valor igual ao anterior.
Harness (--harness): uma única linha "ERROR:" com SQLSTATE C4MOK e o objeto MS_C4M com TODAS as chaves da sentinela,
nos tipos esperados: ok = true, total = passes = 44, gate = "PASS", failed_count = 0, failed = [], trap_intact = true,
duration_ms <= 60000 e server_version_num 17xxxx. C4MNO, outro erro, chave ausente ou tipo errado = STOP.
Não conecta a banco nenhum e não altera arquivo nenhum.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

MD5_KEYS = ["funcoes_existentes_md5", "dados_rede_md5", "dados_troca_desejos_md5", "exemplares_md5",
            "estrutura_existente_md5"]
SCHEMAS: dict[str, dict[str, str]] = {
    "pre": {"executor": "executor", **{k: "bool" for k in (
        "nao_aplicada", "dependencias", "escala_condicao", "descoberta_fechada", "wishlist_matching_nao_publicado",
        "documentos_rede_publicados")}, **{k: "md5" for k in MD5_KEYS}},
    "post": {"executor": "executor", **{k: "bool" for k in (
        "aplicada", "sem_sobrecarga", "corpos_conferem", "publicas_so_authenticated", "internas_fechadas",
        "tabelas_fechadas", "descoberta_fechada", "wishlist_matching_nao_publicado", "vazias")},
        **{k: "md5" for k in MD5_KEYS}},
    "l2": {"executor": "executor", **{k: "bool" for k in (
        "banco_laboratorio", "postgres_17", "sem_usuarios", "gatilhos_auth_users", "colunas_auth_users",
        "papeis_supabase", "dependencias_5422", "5422_ausente", "escala_condicao", "catalogo_minimo", "geografia_f1",
        "documentos_rede_publicados", "documentos_plataforma_publicados", "wishlist_matching_nao_publicado",
        "descoberta_fechada", "sem_dados_de_colecionador", "sem_fixture_residual")}},
}
HARNESS_EXPECTED = 44
HARNESS_KEYS = ["ok", "txid", "total", "passes", "gate", "failed_count", "failed", "failed_truncated", "x1",
                "trap_intact", "duration_ms", "server_version_num"]
MD5_RE = re.compile(r"^[0-9a-f]{32}$")


def load(path: str) -> dict:
    p = Path(path)
    if not p.is_file():
        raise ValueError("arquivo ausente")
    text = p.read_text(encoding="utf-8").strip()
    if not text:
        raise ValueError("saída vazia")
    if "\n" in text:
        raise ValueError("mais de uma linha (esperado um único objeto JSON)")
    obj = json.loads(text)
    if not isinstance(obj, dict):
        raise ValueError("não é um objeto JSON")
    return obj


def schema_reasons(kind: str, g: dict) -> list[str]:
    sch = SCHEMAS[kind]
    r = [f"chave obrigatória ausente: {k}" for k in sch if k not in g]
    r += [f"chave inesperada: {k}" for k in g if k not in sch]
    for k, t in sch.items():
        if k not in g:
            continue
        v = g[k]
        if t == "executor" and v != "postgres":
            r.append(f"executor = {v!r}")
        elif t == "bool":
            if not isinstance(v, bool):
                r.append(f"{k} não é booleano ({type(v).__name__})")
            elif not v:
                r.append(f"{k} = false")
        elif t == "md5" and not (isinstance(v, str) and MD5_RE.match(v)):
            r.append(f"{k} não é md5 hexadecimal")
    return r


def evaluate(gates: list[tuple[str, str, dict | Exception]]) -> list[tuple[str, list[str]]]:
    out, prev = [], None
    for name, kind, g in gates:
        if isinstance(g, Exception):
            out.append((name, [f"ilegível: {g}"]))
            prev = None  # nada é comparado com um gate ilegível; ele mesmo já é STOP
            continue
        reasons = schema_reasons(kind, g)
        if prev is not None:
            ka = {k for k in prev if k.endswith("_md5")}
            kb = {k for k in g if k.endswith("_md5")}
            if ka and kb:
                if ka != kb:
                    reasons.append("conjunto de chaves *_md5 diferente do gate anterior")
                reasons += [f"{k} diferente do gate anterior" for k in sorted(ka & kb) if prev[k] != g[k]]
        out.append((name, reasons))
        prev = g
    return out


def harness_reasons(log: str) -> list[str]:
    errs = [ln for ln in log.splitlines() if re.match(r"^(psql:[^:]*:\d+: )?ERROR:", ln)]
    if len(errs) != 1:
        return [f"{len(errs)} linha(s) ERROR (esperada exatamente 1, a sentinela)"]
    m = re.search(r"ERROR:\s+(C4MOK|C4MNO):\s+MS_C4M (APROVADO|REPROVADO) (\{.*\})\s*$", errs[0])
    if not m:
        return [f"erro que não é a sentinela: {errs[0][:160]}"]
    if m.group(1) != "C4MOK" or m.group(2) != "APROVADO":
        return [f"sentinela {m.group(1)} {m.group(2)}: {m.group(3)[:200]}"]
    try:
        j = json.loads(m.group(3))
    except json.JSONDecodeError as exc:
        return [f"objeto da sentinela ilegível: {exc}"]
    if not isinstance(j, dict):
        return ["objeto da sentinela não é um objeto JSON"]
    r = [f"chave obrigatória ausente: {k}" for k in HARNESS_KEYS if k not in j]
    r += [f"chave inesperada: {k}" for k in j if k not in HARNESS_KEYS]
    if r:
        return r

    def is_int(v: object) -> bool:
        return isinstance(v, int) and not isinstance(v, bool)
    want = {"ok": True, "total": HARNESS_EXPECTED, "passes": HARNESS_EXPECTED, "gate": "PASS", "failed_count": 0,
            "failed": [], "failed_truncated": False, "trap_intact": True}
    for k, v in want.items():
        if type(j[k]) is not type(v):
            r.append(f"{k} com tipo {type(j[k]).__name__} (esperado {type(v).__name__})")
        elif j[k] != v:
            r.append(f"{k} = {j[k]!r} (esperado {v!r})")
    if not (j["txid"] is None or is_int(j["txid"])):
        r.append("txid com tipo inesperado")
    if not isinstance(j["x1"], list):
        r.append("x1 não é lista")
    if not (is_int(j["duration_ms"]) or isinstance(j["duration_ms"], float)) or j["duration_ms"] > 60000:
        r.append(f"duration_ms = {j['duration_ms']!r} (número, máximo 60000)")
    if not re.fullmatch(r"17\d{4}", str(j["server_version_num"]).strip('"')):
        r.append(f"server_version_num = {j['server_version_num']!r} (esperado 17xxxx)")
    return r


def _valid(kind: str) -> dict:
    return {k: ("postgres" if t == "executor" else True if t == "bool" else "0" * 32) for k, t in SCHEMAS[kind].items()}


def selftest() -> int:
    cases: list[tuple[str, list[tuple[str, dict | Exception]], list[list[str]]]] = []
    pre, post, l2 = _valid("pre"), _valid("post"), _valid("l2")
    cases.append(("aprovado pre→post", [("pre", pre), ("post", post)], [[], []]))
    cases.append(("aprovado l2", [("l2", l2)], [[]]))
    for kind, g in (("pre", pre), ("post", post), ("l2", l2)):
        for k in SCHEMAS[kind]:  # LAB-02: cada chave obrigatória ausente é detectada
            cases.append((f"{kind} sem {k}", [(kind, {x: v for x, v in g.items() if x != k})],
                          [[f"chave obrigatória ausente: {k}"]]))
    cases += [
        ("chave inesperada", [("l2", {**l2, "extra": True})], [["chave inesperada: extra"]]),
        ("booleano como texto", [("l2", {**l2, "sem_usuarios": "true"})], [["sem_usuarios não é booleano (str)"]]),
        ("booleano falso", [("l2", {**l2, "sem_usuarios": False})], [["sem_usuarios = false"]]),
        ("executor errado", [("l2", {**l2, "executor": "authenticator"})], [["executor = 'authenticator'"]]),
        ("md5 malformado", [("pre", {**pre, "exemplares_md5": "xyz"})], [["exemplares_md5 não é md5 hexadecimal"]]),
        ("md5 divergente", [("pre", pre), ("post", {**post, "exemplares_md5": "1" * 32})],
         [[], ["exemplares_md5 diferente do gate anterior"]]),
        ("md5 ausente no segundo", [("pre", pre), ("post", {k: v for k, v in post.items() if k != "dados_rede_md5"})],
         [[], ["chave obrigatória ausente: dados_rede_md5", "conjunto de chaves *_md5 diferente do gate anterior"]]),
        ("ilegível", [("pre", ValueError("saída vazia"))], [["ilegível: saída vazia"]]),
        ("tipo errado de gate", [("l2", pre)], [[f"chave obrigatória ausente: {k}" for k in SCHEMAS["l2"] if k not in pre]
                                                + [f"chave inesperada: {k}" for k in pre if k not in SCHEMAS["l2"]]]),
    ]
    good_obj = {"ok": True, "txid": 1, "total": 44, "passes": 44, "gate": "PASS", "failed_count": 0, "failed": [],
                "failed_truncated": False, "x1": [], "trap_intact": True, "duration_ms": 900, "server_version_num": "170006"}

    def log(o: dict, code: str = "C4MOK", word: str = "APROVADO") -> str:
        return f"ERROR:  {code}: MS_C4M {word} {json.dumps(o)}\nLOCATION:  exec_stmt_raise, pl_exec.c:3911"
    hcases: list[tuple[str, str, list[str] | None]] = [
        ("harness aprovado", log(good_obj), []),
        ("harness reprovado", log(good_obj, "C4MNO", "REPROVADO"), None),
        ("harness 43/44", log({**good_obj, "passes": 43}), ["passes = 43 (esperado 44)"]),
        ("harness lento", log({**good_obj, "duration_ms": 61000}), ["duration_ms = 61000 (número, máximo 60000)"]),
        ("harness sem sentinela", "COMMIT", ["0 linha(s) ERROR (esperada exatamente 1, a sentinela)"]),
        ("harness com outro erro antes", "ERROR:  relation x does not exist\n" + log(good_obj),
         ["2 linha(s) ERROR (esperada exatamente 1, a sentinela)"]),
        ("harness trava violada", log({**good_obj, "trap_intact": False}), ["trap_intact = False (esperado True)"]),
        ("harness trava como texto", log({**good_obj, "trap_intact": "true"}), ["trap_intact com tipo str (esperado bool)"]),
        ("harness não PG17", log({**good_obj, "server_version_num": "160004"}),
         ["server_version_num = '160004' (esperado 17xxxx)"]),
        ("harness chave inesperada", log({**good_obj, "y": 1}), ["chave inesperada: y"]),
    ]
    for k in HARNESS_KEYS:
        hcases.append((f"harness sem {k}", log({x: v for x, v in good_obj.items() if x != k}),
                       [f"chave obrigatória ausente: {k}"]))
    bad = n = 0
    for title, hl, want in hcases:
        got = harness_reasons(hl)
        ok = (got == want) if want is not None else bool(got)
        bad += not ok
        n += 1
        if not ok:
            print(f"  FAIL {title}: {got}")
    for title, gates, want in cases:
        got = [r for _, r in evaluate([(f"g{i}", kind, g) for i, (kind, g) in enumerate(gates)])]
        bad += got != want
        n += 1
        if got != want:
            print(f"  FAIL {title}: {got}")
    print(f"SELFTEST {'PASS' if not bad else 'FAIL'}: {n - bad}/{n} casos (inclui ausência de cada chave obrigatória)")
    return 1 if bad else 0


def main(argv: list[str]) -> int:
    if argv == ["--selftest"]:
        return selftest()
    if len(argv) == 2 and argv[0] == "--harness":
        p = Path(argv[1])
        reasons = harness_reasons(p.read_text(encoding="utf-8", errors="replace")) if p.is_file() else ["log ausente"]
        print(f"{argv[1]}: {'PASS (C4MOK 44/44)' if not reasons else 'STOP: ' + '; '.join(reasons)}")
        return 1 if reasons else 0
    specs = []
    for a in argv:
        kind, sep, path = a.partition(":")
        if not sep or kind not in SCHEMAS or not path:
            print(__doc__)
            return 2
        specs.append((kind, path))
    if not specs:
        print(__doc__)
        return 2
    gates: list[tuple[str, str, dict | Exception]] = []
    for kind, path in specs:
        try:
            gates.append((path, kind, load(path)))
        except (ValueError, json.JSONDecodeError, UnicodeDecodeError) as exc:
            gates.append((path, kind, exc))
    stop = False
    for name, reasons in evaluate(gates):
        print(f"{name}: {'PASS' if not reasons else 'STOP: ' + '; '.join(reasons)}")
        stop = stop or bool(reasons)
    return 1 if stop else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
