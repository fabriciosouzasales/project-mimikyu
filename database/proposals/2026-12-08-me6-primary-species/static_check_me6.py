"""ME6-SPECIES-RECOVERY-02 — verificação estática do pacote e testes de mutação dos controles críticos.

Não conecta a banco algum. Confere: determinismo do gerador e hashes dos manifestos; regras de gate do executor
STD-005 (port do Test-ReadOnlySql); paridade das chaves *_md5 entre PRE e POST; plano embutido = TSV; controles
da migration 2278 (G0–G5, sem sobrescrita, escrita só pelo writer editorial, nada fora de Primary Species);
rollback restrito à operação 2278; moldura do ensaio (sem controle de transação, sentinela única, 5908 e 2278
embutidos byte a byte, contagem de verificações). Cada controle crítico tem mutação que PRECISA ser detectada.

Executar a partir desta pasta:  python static_check_me6.py
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_me6 as B  # noqa: E402

FAILS: list[str] = []


def ok(cond: bool, msg: str) -> None:
    if not cond:
        FAILS.append(msg)


def strip_comments(s: str) -> str:
    s = re.sub(r"/\*.*?\*/", " ", s, flags=re.S)
    return re.sub(r"--[^\n]*", " ", s)


# ---------------------------------------------------------------- regras de gate (port do executor v1.4)
GATE_FORBIDDEN = (r"(?i)\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|lock|comment|copy|call|do|"
                  r"execute|vacuum|analyze|refresh|reindex|cluster|set_config|nextval|setval|pg_terminate_backend|"
                  r"pg_cancel_backend|dblink)\b")


def gate_errors(sql: str) -> list[str]:
    s = strip_comments(sql)
    s = re.sub(r"'(?:[^']|'')*'", "''", s).strip()
    e = []
    if not re.match(r"(?i)^select\b", s):
        e.append("não começa com select")
    if s.count(";") != 1 or not s.endswith(";"):
        e.append("não é um único comando")
    if "$" in s:
        e.append("contém $")
    m = re.search(GATE_FORBIDDEN, s)
    if m:
        e.append(f"palavra de escrita: {m.group(0)}")
    if re.search(r"'escritores_", sql):
        e.append("chave escritores_ inesperada")
    return e


def md5_keys(sql: str) -> dict[str, str]:
    return {k: v for k, v in B.MD5_KEYS if f"'{k}', {v}" in sql}


def gate_checks(pre: str, post: str, diag: str) -> list[str]:
    e = []
    for name, sql in (("PRE", pre), ("POST", post), ("DIAG", diag), ("RBPRE", B.RBPRE.read_text(encoding="utf-8"))):
        e += [f"{name}: {x}" for x in gate_errors(sql)]
    if md5_keys(B.RBPRE.read_text(encoding="utf-8")) != md5_keys(pre):
        e.append("gate do rollback sem as chaves *_md5 do PRE")
    kp, kq = md5_keys(pre), md5_keys(post)
    if len(kp) != len(B.MD5_KEYS) or kp != kq:
        e.append("PRE/POST sem as mesmas chaves *_md5")
    if len(re.findall(r"'[a-z0-9_]+_md5'", pre)) != len(B.MD5_KEYS) or len(re.findall(r"'[a-z0-9_]+_md5'", post)) != len(B.MD5_KEYS):
        e.append("chave *_md5 extra ou faltando")
    eq_pre = B.EQ_MATCH.format(eq="p.eq", num="e->>0", cname="k.cname", sname="e->>2", dex="(e->>1)::int")
    if pre.count(f"and not {eq_pre})") != 1 or pre.count(f"and {eq_pre}) as equivalencias") != 1:
        e.append("PRE sem a equivalência exata no cálculo de divergências")
    if "'equivalencias_exatas', m.equivalencias = 2 and jsonb_array_length(p.eq) = 2," not in pre:
        e.append("PRE sem exigir as 2 equivalências usadas")
    if [tuple(x) for x in eq_from(pre, r"'(\[\[\"023\".*?)'::jsonb as eq")] != [tuple(x) for x in B.EQ]:
        e.append("PRE com equivalências diferentes do TSV")
    for key in ("'me6_sem_especie'", "'nomes_conferem'", "'sem_pokemon_fora_do_plano'", "'plano_cartas_unicas'"):
        if key not in pre:
            e.append(f"PRE sem {key}")
    for key in ("'aplicada_114'", "'cobertura_total'", "'sem_especie_fora_de_pokemon'", "'plano_confere'",
                "'evidencia_completa'", "'auditoria_114'", "'nidoqueen_057_31'", "'darkrai_063_491'"):
        if key not in post:
            e.append(f"POST sem {key}")
    if B.PLAN_MD5 not in pre or B.PLAN_MD5 not in post:
        e.append("md5 do plano ausente nos gates")
    return e


# ---------------------------------------------------------------- plano embutido
def plan_from(sql: str) -> list:
    m = re.search(r"c_plan\s+constant jsonb := '(.*?)';", sql, flags=re.S)
    return json.loads(m.group(1).replace("''", "'")) if m else []


def plan_checks(mig: str) -> list[str]:
    e = []
    plan = plan_from(mig)
    if [tuple(x) for x in plan] != [tuple(x) for x in B.PLAN]:
        e.append("plano da migration diferente do TSV")
    d = {n: dex for n, dex, _ in plan}
    for n, dex in (("057", 31), ("063", 491), ("023", 479), ("034", 479), ("084", 384), ("138", 384), ("141", 384), ("055", 29), ("119", 479)):
        if d.get(n) != dex:
            e.append(f"plano: {n} deveria ser {dex}")
    if f"c_plan_md5 constant text  := '{B.PLAN_MD5}'" not in mig:
        e.append("md5 do plano ausente na migration")
    return e


# ---------------------------------------------------------------- equivalências editoriais de nome
def eq_from(sql: str, pattern: str) -> list:
    m = re.search(pattern, sql, flags=re.S)
    return json.loads(m.group(1).replace("''", "'")) if m else []


def equivalence_checks(mig: str) -> list[str]:
    e = []
    eq = eq_from(mig, r"c_eq\s+constant jsonb := '(.*?)';")
    if [tuple(x) for x in eq] != [tuple(x) for x in B.EQ]:
        e.append("equivalências da migration diferentes do TSV de equivalências")
    if sorted(x[0] for x in eq) != ["023", "119"] or any(x[1:] != ["Rotom Calor ex", "Heat Rotom ex", 479] for x in eq):
        e.append("equivalências fora do aprovado (só 023 e 119, Rotom Calor ex = Heat Rotom ex, 479)")
    if f"c_eq_sha   constant text  := '{B.EQ_SHA}';" not in mig or B.sha256(B.EQ_TSV) != B.EQ_SHA:
        e.append("sha das equivalências divergente")
    if "raise exception 'G0_EQUIVALENCIAS_ADULTERADAS'" not in mig:
        e.append("G0 sem trava das equivalências")
    return e


def g2_model(num: str, cname: str, sname: str, dex: int, eq: list) -> bool:
    """Modelo de referência do G2 (mesma regra do SQL): passa se o nome normalizado confere, ou se existe
    equivalência com número, nome exato do catálogo, nome exato da fonte e espécie iguais."""
    if B.norm(cname) == B.norm(sname):
        return True
    return any(q[0] == num and q[1] == cname and q[2] == sname and q[3] == dex for q in eq)


def g2_model_checks() -> list[str]:
    e, eq = [], [list(x) for x in B.EQ]
    plan = {n: (d, s) for n, d, s in B.PLAN}
    casos = [  # (número, nome no catálogo, deve passar?)
        ("023", "Rotom Calor ex", True), ("119", "Rotom Calor ex", True),
        ("023", "Heat Rotom ex", True), ("055", "Nidoran♀", True), ("057", "Nidoqueen", True),
        ("057", "Rotom Calor ex", False), ("034", "Rotom Calor ex", False), ("063", "Rotom Calor ex", False),
        ("023", "Rotom Calor ex X", False), ("023", "rotom calor ex", False), ("023", "Rotom Calor", False),
        ("119", "Rotom  Calor ex", False), ("084", "Mega Rayquaza Calor ex", False), ("057", "Nidoqueen ex", False),
    ]
    for num, cname, esperado in casos:
        dex, sname = plan[num]
        if g2_model(num, cname, sname, dex, eq) != esperado:
            e.append(f"modelo G2: {num} '{cname}' deveria {'passar' if esperado else 'ser bloqueada'}")
    if g2_model("023", "Rotom Calor ex", "Heat Rotom ex", 480, eq):
        e.append("modelo G2: equivalência aceita com espécie diferente")
    # Com as equivalências, os nomes reais vistos no LIVE (run-20261209T000246Z) passam e nenhum outro número ganha exceção.
    if sum(1 for n, d, s in B.PLAN if not g2_model(n, s, s, d, eq)) != 0:
        e.append("modelo G2: nome igual à fonte reprovado")
    return e


# ---------------------------------------------------------------- migration 2278
def migration_checks(mig: str) -> list[str]:
    e = plan_checks(mig)
    body = strip_comments(mig)
    req = {
        "G0": "raise exception 'G0_PLANO_ADULTERADO'",
        "G0set": "raise exception 'G0_SET_ME6_NAO_UNICO'",
        "G1": "where p.n <> 1 or p.cat is distinct from 'POKEMON' or p.species_id is null;",
        "G1r": "raise exception 'G1_CARTA_CATEGORIA_OU_ESPECIE: %'",
        "G2r": "raise exception 'G2_NOME_DIVERGENTE: %'",
        "G3r": "raise exception 'G3_POKEMON_FORA_DO_PLANO: %'",
        "G4lock": "lock table public.card_primary_species in share row exclusive mode;",
        "G4": "where x.pokemon_species_id <> p.species_id;",
        "G4r": "raise exception 'G4_DIVERGENCIA: %'",
        "G5": "raise exception 'G5_COBERTURA_INCOMPLETA: %'",
        "G5b": "raise exception 'G5_ESPECIE_FORA_DE_POKEMON'",
        "sem sobrescrita": "if r.ja_existe then\n      v_same := v_same + 1;\n    else",
        "admin": "if auth.uid() is distinct from c_admin or not public.is_admin() then",
        "lock_timeout": "language plpgsql\nset search_path = ''\nset lock_timeout = '2s'\nas $f$",
        "contagem": "raise exception 'M2278_CONTAGEM: %'",
        "dryrun": "raise exception 'DRYRUN_OK %'",
        "op": "'operation', '2278'",
        "fonte": "'source', 'POKEMON_TCG_API'",
        "sha": f"'{B.TSV_SHA_FULL}'",
    }
    for k, v in req.items():
        if v not in body:
            e.append(f"migration sem controle {k}")
    if body.count("perform public.admin_resolve_card_primary_species(") != 1:
        e.append("migration: escrita fora do writer editorial ou duplicada")
    for pat in (r"(?i)\binsert\s+into\s+public\.", r"(?i)\bupdate\s+public\.", r"(?i)\bdelete\s+from\s+public\.",
                r"(?i)\btruncate\b", r"(?i)\balter\s+table\s+public\.", r"(?i)create\s+or\s+replace\s+function\s+public\.",
                r"(?i)\bgrant\b", r"(?i)\brevoke\b"):
        if re.search(pat, body):
            e.append(f"migration com escrita/DDL proibida: {pat}")
    for tok in ("physical_card", "collection_allocation", "collection_pokedex_position_assignment", "storage_container",
                "collection_layout_slot", "get_my_pokedex", "public.collection "):
        if tok in body:
            e.append(f"migration toca objeto fora do escopo: {tok}")
    g2 = mig[mig.find("-- G2"):mig.find("-- G3")]
    eq_g2 = B.EQ_MATCH.format(eq="c_eq", num="p.num", cname="p.cname", sname="p.sname", dex="p.dex")
    norm_g2 = f"{B.NORM_SQL.format(x='p.cname')} <> {B.NORM_SQL.format(x='p.sname')}"
    if re.search(r"(?i)not\s+in\s*\(|<>\s*'0", g2) or g2.count("<>") != 4:
        e.append("G2 com exceção ou comparação alterada")
    if g2.count(f"where {norm_g2}\n    and not {eq_g2};") != 1 or g2.count(f"where {norm_g2}\n    and {eq_g2};") != 1:
        e.append("G2/G2b sem a equivalência exata presa a número, nomes e espécie")
    if "raise exception 'G2_EQUIVALENCIA_NAO_APLICADA: % de %'" not in g2 or "if v_n <> jsonb_array_length(c_eq) then" not in g2:
        e.append("G2b (equivalências todas usadas) ausente")
    e += equivalence_checks(mig)
    if "v_apply constant boolean := true;" not in body:
        e.append("migration sem v_apply explícito")
    return e


# ---------------------------------------------------------------- rollback
def rollback_checks(rb: str) -> list[str]:
    e = []
    body = strip_comments(rb)
    dels = re.findall(r"delete from public\.[a-z_]+", body)
    if dels != ["delete from public.card_primary_species"]:
        e.append(f"rollback com remoção fora do escopo: {dels}")
    d = body[body.find("delete from"):]
    d = d[: d.find(";")]
    for need in ("s.code = 'ME6'", "x.source_evidence->>'operation' = '2278'"):
        if need not in d:
            e.append(f"rollback: delete sem filtro {need}")
    for need in ("RB_ESTADO_INESPERADO", "RB_VINCULOS_DEPENDENTES", "RB_REMOCAO_PARCIAL", "if v_dep > 0 then",
                 f"if v_ok <> {B.EXPECTED_POKEMON} or v_total <> {B.EXPECTED_POKEMON} then"):
        if need not in body:
            e.append(f"rollback sem trava {need}")
    if re.search(r"(?i)\b(insert\s+into|update\s+public\.|truncate|alter\s+table)\b", body):
        e.append("rollback com escrita extra")
    return e


# ---------------------------------------------------------------- harness e moldura
# Trecho crítico de cada verificação: enfraquecer o critério precisa quebrar a âncora.
ANCHORS = {
    "A.1": "v_n = 114 and (a->>'cps_me6')::int = 114",
    "A.2": "perform pg_temp.wh_5908_add('A.2', v_n = 0,",
    "A.3": "perform pg_temp.wh_5908_add('A.3', v_n = 0,",
    "A.4": "v_txt = '@@PLAN_MD5@@'",
    "A.5": "x.source_evidence->>'source_name' = (select p.sname from pg_temp.m2278_plan p where p.card_id = c.id)",
    "A.6": "where l.created_at = now()",
    "A.6b": "(a->>'audit_me6')::int - (b->>'audit_me6')::int = 114",
    "B.1": "a->>'cps_fora_me6_md5' = b->>'cps_fora_me6_md5'",
    "B.2": "a->>'exemplares_md5' = b->>'exemplares_md5'",
    "B.3": "a->>'alocacoes_md5' = b->>'alocacoes_md5'",
    "B.4": "a->>'vinculos_pokedex_md5' = b->>'vinculos_pokedex_md5'",
    "B.5": "a->>'locais_md5' = b->>'locais_md5'",
    "B.6": "a->>'catalogo_me6_md5' = b->>'catalogo_me6_md5'",
    "B.7": "a->>'gatilhos_md5' = b->>'gatilhos_md5'",
    "R.1": "pg_temp.wh_5908_eval(v_pb->'057', v_pa->'057', true)",
    "R.2": "pg_temp.wh_5908_eval(v_pb->'063', v_pa->'063', true)",
    "R.3": "v_txt = '023=479 034=479 055=29 084=384 119=479 138=384 141=384'",
    "R.6": "perform pg_temp.wh_5908_add('R.6', pg_temp.wh_5908_snap() = a,",
    "C.1": "and (v_res->>'inalteradas')::int = 114",
    "C.2": "perform pg_temp.wh_5908_add('C.2', v_err like 'G4_DIVERGENCIA%'",
    "C.3": "and v_n = 491 and v_m = (a->>'audit_me6')::int + 1",
    "C.4": "v_err like 'ADMIN_RESOLVE_CARD_PRIMARY_SPECIES_REQUIRES_POKEMON_CATEGORY%'",
    "C.5": "perform pg_temp.wh_5908_add('C.5', v_err like 'M2278_NOT_ADMIN%'",
    "C.6": "perform pg_temp.wh_5908_add('C.6', pg_temp.wh_5908_snap() = a,",
    "eval": "if p_strict and not v_avail_ok then",
    "gate": f"case when count(*) = {B.EXPECTED_CHECKS} and bool_and(e.status = 'PASS') then 'PASS' else 'FAIL' end",
    "A.7": "perform pg_temp.wh_5908_add('A.7', v_txt = '023=Rotom Calor ex/479/@@EQ_SHA@@/Heat Rotom ex 119=Rotom Calor ex/479/@@EQ_SHA@@/Heat Rotom ex',",
    "C.7": "perform pg_temp.wh_5908_add('C.7', v_e1 = '057:BLOQUEADA 034:BLOQUEADA 023:BLOQUEADA 119:BLOQUEADA 023:BLOQUEADA ', v_e1);",
    "C.7a": "('057', 'Rotom Calor ex', 'G2_NOME_DIVERGENTE: 057 %'),",
    "C.7c": "('119', 'Rotom Calor EX', 'G2_NOME_DIVERGENTE: 119 %'),",
    "C.7d": "('023', 'Heat Rotom ex', 'G2_EQUIVALENCIA_NAO_APLICADA: 1 de 2')) as t(num, nome, erro)",
    "C.7b": "|| case when v_n = 1 and v_err like split_part(v_txt, '|', 3) then 'BLOQUEADA'",
}


def harness_checks(h: str) -> list[str]:
    e = []
    for k, v in ANCHORS.items():
        if v.replace("@@PLAN_MD5@@", B.PLAN_MD5).replace("@@EQ_SHA@@", B.EQ_SHA) not in h:
            e.append(f"harness: critério {k} alterado")
    ids = re.findall(r"wh_5908_add\('([A-Z]\.\d)'", h)
    if sorted(ids) != sorted(B.CHECK_IDS) or len(ids) != len(set(ids)):
        e.append(f"harness: verificações {ids} diferentes de {B.CHECK_IDS}")
    if h.count("raise exception using errcode = 'C6RBK';") != 6:
        e.append("harness: sub-ensaio C.* sem desfazer (C6RBK)")
    body = strip_comments(h)
    for pat in (r"(?i)\binsert\s+into\s+public\.", r"(?i)create\s+(or\s+replace\s+)?function\s+public\.",
                r"(?i)create\s+table\s+public\."):
        if re.search(pat, body):
            e.append(f"harness escreve fora de pg_temp: {pat}")
    # update/delete reais só dentro dos sub-ensaios desfeitos
    for m in re.finditer(r"(?i)\b(update|delete from) public\.[a-z_]+", body):
        blk = body[m.start():m.start() + 600]
        if "C6RBK" not in blk:
            e.append("harness: escrita real fora de sub-ensaio desfeito")
    return e


def run_checks(run: str, harness: str, mig: str) -> list[str]:
    e = []
    body = strip_comments(run)
    for forbidden in (r"(?im)^\s*begin\s*;", r"(?im)^\s*commit\s*;", r"(?im)^\s*rollback\s*;", r"(?im)^\s*set\s+session\b", r"(?m)^\\"):
        if re.search(forbidden, body):
            e.append(f"moldura com instrução proibida {forbidden}")
    if run.count("raise exception using\n    errcode = case") != 1 or B.SENT_OK not in run or B.SENT_NO not in run:
        e.append("sentinela ausente ou duplicada")
    if f"v_total = {B.EXPECTED_CHECKS} and v_passes = {B.EXPECTED_CHECKS}" not in run:
        e.append("sentinela com contagem diferente do harness")
    i_h, i_snap, i_m, i_v = run.find(harness), run.find("-- @@T7b"), run.find(mig), run.find("-- @@T9 verificações")
    if i_h < 0 or i_m < 0:
        e.append("5908 ou 2278 não embutidos byte a byte")
    elif not (i_h < i_snap < i_m < i_v):
        e.append("ordem da moldura errada (definições → retrato → 2278 → verificações)")
    if "constraint c6_trap_fk references c6_trap_parent (id) deferrable initially deferred" not in run:
        e.append("trava de COMMIT ausente")
    if "ME6 já tem Primary Species — ensaio não se aplica" not in run:
        e.append("T6 sem recusa de reaplicação")
    return e


# Ensaio homologado (run-20261209T001324Z, C6EOK 28/28): sha do RUN e da 2278 ensaiados. O RUN atual só pode
# diferir do homologado pelas linhas do limite de espera por trava (rodada 05); qualquer outra diferença exige
# novo ensaio.
HOMOLOGATED_RUN_SHA = "ce9dab82042f02ca8c19f39d3a6654753209d7db2e9b35de0cc806009e08b3f8"
HOMOLOGATED_MIG_SHA = "687275cc2e7d36440676e2564c120353c27af823814c23769477e7cc53c784c7"
LOCK_LINES = [
    "set lock_timeout = '2s'\n",
    "  Espera por trava: a função fixa lock_timeout = 2s (o mesmo valor do ensaio 5908\n",
    "  homologado); trava não obtida → SQLSTATE 55P03, a transação inteira aborta, nada\n",
    "  é gravado. Não reexecutar sem nova autorização (ver README §17).\n",
]


def homologation_checks(run: str, mig: str) -> list[str]:
    import hashlib
    e = []
    for name, text, sha in (("RUN", run, HOMOLOGATED_RUN_SHA), ("2278", mig, HOMOLOGATED_MIG_SHA)):
        base = text
        for line in LOCK_LINES:
            if name == "2278" and base.count(line) != 1:
                e.append(f"{name}: linha do ajuste ausente ou duplicada: {line.strip()[:40]}")
            base = base.replace(line, "")
        if hashlib.sha256(base.encode("utf-8")).hexdigest() != sha:
            e.append(f"{name} difere do homologado além do limite de espera por trava")
    return e


def manifest_checks() -> list[str]:
    e = []
    for name in ("ME6_TRIAL_MANIFEST.txt", "ME6_TRIAL_AFTER_MANIFEST.txt", "ME6_APPLY_MANIFEST.txt",
                 "ME6_ROLLBACK_MANIFEST.txt", "ME6_DIAGNOSIS_MANIFEST.txt"):
        lines = [l for l in (HERE / name).read_text(encoding="utf-8").splitlines() if l and not l.startswith("#")]
        modes = []
        for l in lines:
            passo, arq, sha, modo = l.split("|")
            p = HERE / arq.split("\\")[-1]
            if B.sha256(p) != sha:
                e.append(f"{name}: hash divergente de {p.name}")
            modes.append(modo)
        if "write" in modes and modes[0] != "gate":
            e.append(f"{name}: escrita sem gate antes")
    trial = (HERE / "ME6_TRIAL_MANIFEST.txt").read_text(encoding="utf-8")
    if "2278_resolve_primary_species_me6.sql" in trial:
        e.append("manifesto do ensaio aponta a migration real (deve apontar só o RUN)")
    return e


def main() -> int:
    files = {p.name: p.read_text(encoding="utf-8") for p in (B.PRE, B.POST, B.MIG, B.RB, B.HARNESS, B.RUN, B.DIAG)}
    pre, post, mig, rb, h, run, diag = (files[p.name] for p in (B.PRE, B.POST, B.MIG, B.RB, B.HARNESS, B.RUN, B.DIAG))

    # determinismo: o que está em disco é exatamente o que o gerador produz
    for p, t in ((B.PRE, B.PRE_SQL), (B.POST, B.POST_SQL), (B.MIG, B.MIG_SQL), (B.RB, B.RB_SQL), (B.HARNESS, B.HARNESS_SQL), (B.DIAG, B.DIAG_SQL)):
        ok(files[p.name] == t, f"{p.name} difere do gerador (editado à mão?)")
    ok(run == B.RUN_HEADER + B.RUN_TOP + B.HARNESS_SQL + B.RUN_MID + B.MIG_SQL + B.RUN_BOTTOM, "RUN difere do gerador")
    for p in files:
        ok("\r" not in files[p], f"{p} com CRLF")

    for f in homologation_checks(run, mig) + g2_model_checks() + gate_checks(pre, post, diag) + migration_checks(mig) + rollback_checks(rb) + harness_checks(h) \
            + run_checks(run, h, mig) + manifest_checks():
        FAILS.append(f)

    # ------------------------------------------------------------ mutações (cada uma PRECISA ser detectada)
    muts = [
        ("trava concorrente removida", lambda: migration_checks(mig.replace("lock table public.card_primary_species in share row exclusive mode;", "null;"))),
        ("equivalência extra (057)", lambda: migration_checks(mig.replace('[["023",', '[["057","Rotom Calor ex","Nidoqueen",31],["023",'))),
        ("equivalência sem nome exato do catálogo", lambda: migration_checks(mig.replace("q->>1 = p.cname and", "lower(q->>1) = lower(p.cname) and"))),
        ("equivalência sem espécie", lambda: migration_checks(mig.replace(" and (q->>3)::int = p.dex)", ")"))),
        ("equivalência sem número", lambda: migration_checks(mig.replace("q->>0 = p.num and ", ""))),
        ("G2b removido", lambda: migration_checks(mig.replace("raise exception 'G2_EQUIVALENCIA_NAO_APLICADA: % de %'", "raise notice '%'"))),
        ("G2 sem nenhuma exceção vira global", lambda: migration_checks(mig.replace("\n    and not exists (select 1 from jsonb_array_elements(c_eq) q", "\n    and not exists (select 1 from jsonb_array_elements(c_eq) q where true) and not exists (select 1 from jsonb_array_elements(c_eq) q", 1))),
        ("PRE com equivalência frouxa", lambda: gate_checks(pre.replace("q->>1 = k.cname and", "true and"), post, diag)),
        ("C.7 caso trocado", lambda: harness_checks(h.replace("('057', 'Rotom Calor ex', 'G2_NOME_DIVERGENTE: 057 %'),", "('057', 'Nidoqueen', 'G2_NOME_DIVERGENTE: 057 %'),"))),
        ("C.7 aceita qualquer erro", lambda: harness_checks(h.replace("v_n = 1 and v_err like split_part(v_txt, '|', 3)", "v_err is not null"))),
        ("C.7 sem caso G2b", lambda: harness_checks(h.replace("('023', 'Heat Rotom ex', 'G2_EQUIVALENCIA_NAO_APLICADA: 1 de 2')", "('023', 'Rotom Calor ex', 'x')"))),
        ("A.7 frouxo", lambda: harness_checks(h.replace("perform pg_temp.wh_5908_add('A.7', v_txt = ", "perform pg_temp.wh_5908_add('A.7', v_txt is not null or v_txt = "))),
        ("limite de espera removido", lambda: migration_checks(mig.replace("set lock_timeout = '2s'\n", ""))),
        ("limite de espera trocado", lambda: migration_checks(mig.replace("set lock_timeout = '2s'", "set lock_timeout = '0'"))),
        ("RUN com mudança além do ajuste", lambda: homologation_checks(run.replace("'operation', '2278',", "'operation',  '2278',"), mig)),
        ("2278 com mudança além do ajuste", lambda: homologation_checks(run, mig.replace("G2_NOME_DIVERGENTE: %", "G2_NOME: %"))),
        ("G4 removido", lambda: migration_checks(mig.replace("raise exception 'G4_DIVERGENCIA: %'", "raise notice 'G4: %'"))),
        ("sobrescrita liberada", lambda: migration_checks(mig.replace("if r.ja_existe then", "if false then"))),
        ("escrita direta em Primary Species", lambda: migration_checks(mig.replace("-- G5: pós-condição",
            "update public.card_primary_species set updated_at = now();\n  -- G5: pós-condição"))),
        ("toca exemplares", lambda: migration_checks(mig.replace("-- G5: pós-condição", "perform 1 from public.physical_card;\n  -- G5: pós-condição"))),
        ("dex trocado no plano (Nidoqueen 31→30)", lambda: migration_checks(mig.replace('["057",31,', '["057",30,'))),
        ("checagem de admin removida", lambda: migration_checks(mig.replace(
            "if auth.uid() is distinct from c_admin or not public.is_admin() then", "if false then"))),
        ("G2 com exceção", lambda: migration_checks(mig.replace(
            "where regexp_replace(lower(p.cname)", "where p.num not in ('057') and regexp_replace(lower(p.cname)"))),
        ("G1 sem categoria", lambda: migration_checks(mig.replace(" or p.cat is distinct from 'POKEMON'", ""))),
        ("G3 removido", lambda: migration_checks(mig.replace("raise exception 'G3_POKEMON_FORA_DO_PLANO: %'", "raise notice '%'"))),
        ("G5 removido", lambda: migration_checks(mig.replace("raise exception 'G5_COBERTURA_INCOMPLETA: %'", "raise notice '%'"))),
        ("rollback sem filtro de operação", lambda: rollback_checks(rb.replace("\n    and x.source_evidence->>'operation' = '2278';", ";"))),
        ("rollback sem trava de vínculos", lambda: rollback_checks(rb.replace("if v_dep > 0 then", "if false then"))),
        ("rollback apaga exemplares", lambda: rollback_checks(rb.replace("get diagnostics", "delete from public.physical_card x where false;\n  get diagnostics"))),
        ("moldura com COMMIT", lambda: run_checks(run.replace("-- @@T9 verificações", "commit;\n-- @@T9 verificações"), h, mig)),
        ("2278 embutida alterada", lambda: run_checks(run.replace("'operation', '2278',", "'operation',  '2278',"), h, mig)),
        ("sentinela duplicada", lambda: run_checks(run + "\nraise exception using\n    errcode = case", h, mig)),
        ("contagem da sentinela errada", lambda: run_checks(run.replace(f"v_total = {B.EXPECTED_CHECKS} and", "v_total = 1 and"), h, mig)),
        ("T6 sem recusa de reaplicação", lambda: run_checks(run.replace("ME6 já tem Primary Species — ensaio não se aplica", "x"), h, mig)),
        ("sub-ensaio sem desfazer", lambda: harness_checks(h.replace("raise exception using errcode = 'C6RBK';", "null;", 1))),
        ("R.1 sem modo estrito", lambda: harness_checks(h.replace("v_pa->'057', true)", "v_pa->'057', false)"))),
        ("A.6 sem filtro da transação", lambda: harness_checks(h.replace("where l.created_at = now()", "where true"))),
        ("B.2 tautológico", lambda: harness_checks(h.replace("a->>'exemplares_md5' = b->>'exemplares_md5'", "a = a"))),
        ("C.2 aceita qualquer erro", lambda: harness_checks(h.replace("v_err like 'G4_DIVERGENCIA%'", "v_err is not null"))),
        ("5204 não exigida", lambda: harness_checks(h.replace("if p_strict and not v_avail_ok then", "if false then"))),
        ("verificação removida do harness", lambda: harness_checks(h.replace("perform pg_temp.wh_5908_add('R.1'", "perform pg_temp.wh_5908_note('R.1'"))),
        ("gate PRE com escrita", lambda: gate_checks(pre.replace("'executor', current_user,", "'executor', current_user, 'x', (select nextval('s')),"), post, diag)),
        ("gate POST com $", lambda: gate_checks(pre, post.replace("as me6_post", "as me6_post_$"), diag)),
        ("chave md5 removida do POST", lambda: gate_checks(pre, post.replace("'exemplares_md5', ", "'exemplares_x', "), diag)),
        ("PRE sem recusa de reaplicação", lambda: gate_checks(pre.replace("'me6_sem_especie'", "'me6_x'"), post, diag)),
    ]
    detected = 0
    for name, fn in muts:
        if fn():
            detected += 1
        else:
            FAILS.append(f"mutação NÃO detectada: {name}")

    print(f"plano {len(B.PLAN)} Pokémon · md5 {B.PLAN_MD5} · especiais {B.N_SPECIALS} · verificações {B.EXPECTED_CHECKS}")
    print(f"mutações detectadas: {detected}/{len(muts)}")
    if FAILS:
        print("STATIC CHECK: FAIL")
        for f in FAILS:
            print("  -", f)
        return 1
    print("STATIC CHECK: PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
