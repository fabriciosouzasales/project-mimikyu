"""CI-01B-3a / 5412 — verificação estática proporcional + mutações (sem banco; não substitui a execução).
Executar nesta pasta: python -B static_check_ci01b3a.py
"""
import difflib
import hashlib
import json
import os
import re
import sys

import build_ci01b3a as b

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = b.REPO
FORBIDDEN_RO = r"(?i)\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|lock|comment|copy|call|do|execute|vacuum|analyze|refresh|reindex|cluster|set_config|nextval|setval|pg_terminate_backend|pg_cancel_backend|dblink)\b"


def read(n):
    with open(os.path.join(HERE, n), encoding="utf-8") as f:
        return f.read()


def strip(sql):
    sql = re.sub(r"/\*[\s\S]*?\*/", " ", sql)
    return re.sub(r"--[^\r\n]*", " ", sql)


def readonly(sql):
    s = re.sub(r"'(?:[^']|'')*'", "''", strip(sql)).strip()
    return bool(re.match(r"(?i)^select\b", s)) and s.count(";") == 1 and s.endswith(";") and "$" not in s and not re.search(FORBIDDEN_RO, s)


def fn_block(sql):
    i = sql.index("create or replace function public.save_my_network_profile(")
    return sql[i : sql.index("$fn$;", i) + 5]


def checks(f):
    r = []
    add = lambda n, ok: r.append((n, bool(ok)))
    mig, rb, pre, post = f["5412"], f["rb"], f["pre"], f["post"]
    m = strip(mig)
    stmts = [x.strip() for x in re.split(r";\s*\n", m) if x.strip()]
    add("5412: transação única com lock_timeout", stmts[0] == "begin" and stmts[1] == "set local lock_timeout = '5s'" and m.strip().endswith("commit;"))
    add("5412: só um ALTER TABLE e uma função", len(re.findall(r"(?i)\balter table\b", m)) == 1 and len(re.findall(r"(?i)\bcreate\b", m)) == 1)
    add("5412: restrição trocada num único ALTER (sem janela)",
        f"alter table public.network_participation\n  drop constraint {b.CONSTRAINT},\n  add constraint {b.CONSTRAINT} check (reach in {b.NEW_LIST});" in m)
    add("5412: nada além de restrição e função (sem grant, revoke, insert, update, delete, drop table)",
        not re.search(r"(?i)\b(grant|revoke|insert|update\s+public|delete|truncate|drop\s+table|drop\s+function)\b", re.sub(r"\$fn\$[\s\S]*?\$fn\$", "", m)))
    old = b.OLD_BLOCK.replace("create function", "create or replace function", 1)
    try:
        new = fn_block(mig)
    except ValueError:
        new = ""
    diff = [l for l in difflib.unified_diff(old.splitlines(), new.splitlines(), lineterm="", n=0) if l[:1] in "+-" and not l.startswith(("+++", "---"))]
    add("5412: função idêntica à 5409 exceto a lista de alcances (uma linha)",
        diff == [f"-  if p_reach is null or p_reach not in {b.OLD_LIST} then", f"+  if p_reach is null or p_reach not in {b.NEW_LIST} then"])
    add("5412: mesma assinatura, security definer e search_path vazio", new.startswith(f"create or replace function {b.SIG}") and "security definer" in new and "set search_path = ''" in new)
    rbs = strip(rb)
    add("rollback: para se houver COUNTRY antes de mudar algo",
        0 < rbs.find("raise exception 'ROLLBACK 5412 STOP: existem perfis com alcance COUNTRY'") < rbs.find("alter table"))
    add("rollback: restaura restrição e corpo da 5409",
        f"add constraint {b.CONSTRAINT} check (reach in {b.OLD_LIST});" in rbs and old in rb)
    for n, g in (("PRE", pre), ("POST", post)):
        add(f"{n}: SELECT único somente leitura (regra do executor)", readonly(g))
        add(f"{n}: sem chaves barreira/identidades_teste (barreira 5389 é OPEN)", not re.search(r"^\s*'(barreira|identidades_teste)',", g, flags=re.M))
        add(f"{n}: perfis_md5 (executor compara PRE × POST: perfis intactos)", f"'perfis_md5', {b.PERFIS_MD5}" in g)
        add(f"{n}: descoberta fechada, segurança e permissões da função", all(f"'{k}'," in g for k in ("descoberta_fechada", "seguranca_da_funcao", "permissoes_da_funcao")))
        add(f"{n}: nenhum dado pessoal na saída", not re.search(r"(?i)\b(email|nickname|postal_code)\b(?!_key)", strip(g).replace("p.nickname_key", "")))
    add("PRE: função da 5409 intacta (md5 do corpo)", f"= '{b.OLD_BODY_MD5}'" in pre)
    add("PRE: restrição ainda sem COUNTRY e nenhum perfil COUNTRY", "'restricao_5409'" in pre and "'sem_country', not exists" in pre)
    add("POST: função nova (md5), restrição com as 5 opções e validada", f"= '{b.NEW_BODY_MD5}'" in post and "'restricao_com_country'" in post and "'restricao_validada'" in post)
    add("POST: alcance efetivo de COUNTRY é COUNTRY", "network_effective_reach('COUNTRY', null::text, false) = 'COUNTRY'" in post)
    return r


def ts_checks():
    r = []
    core = open(os.path.join(REPO, "web", "lib", "network", "network-core.ts"), encoding="utf-8").read()
    ui = open(os.path.join(REPO, "web", "lib", "network", "network-ui.ts"), encoding="utf-8").read()
    vec = json.load(open(os.path.join(REPO, "web", "lib", "network", "network-vectors.json"), encoding="utf-8"))
    sql_list = re.findall(r"'([A-Z]+)'", b.NEW_LIST)
    ts_list = re.findall(r'"([A-Z]+)"', core.split("export const REACHES = [")[1].split("]")[0])
    r.append(("TS: REACHES igual à lista da 5412, na mesma ordem (menor → maior)", ts_list == sql_list))
    r.append(("TS: COUNTRY oferecido na interface", '"COUNTRY"' in ui.split("PREPARE_REACHES = [")[1].split("]")[0]))
    r.append(("vetores: COUNTRY em lista própria (vetores da 5903 executada intactos)",
              len(vec.get("reach", [])) == 7 and any(x["reach"] == "COUNTRY" and x["expected"] == "COUNTRY" for x in vec.get("reach_5412", []))))
    return r


MUTATIONS = [
    ("5412", "'STATE', 'COUNTRY'));", "'STATE'));", "restrição trocada num único ALTER"),
    ("5412", "not in ('NEIGHBORHOOD', 'CITY', 'REGION', 'STATE', 'COUNTRY') then", "not in ('NEIGHBORHOOD', 'CITY', 'REGION', 'STATE', 'COUNTRY', 'WORLD') then", "uma linha"),
    ("5412", "  v_issue := public.network_nickname_issue(p_nickname);", "  v_issue := null;", "uma linha"),
    ("5412", "security definer\nset search_path = ''", "security invoker\nset search_path = ''", "mesma assinatura"),
    ("5412", "set local lock_timeout = '5s';", "set local lock_timeout = '5s';\ngrant execute on function public.save_my_network_profile(text, text) to anon;", "nada além"),
    ("rb", "    raise exception 'ROLLBACK 5412 STOP: existem perfis com alcance COUNTRY';", "    raise notice 'x';", "rollback: para"),
    ("pre", "'sem_country', not exists", "'sem_country_x', not exists", "nenhum perfil COUNTRY"),
    ("post", "'perfis_md5',", "'perfis',", "perfis_md5"),
    ("post", "'restricao_validada'", "'restricao_x'", "validada"),
    ("pre", "'descoberta_fechada', coalesce(", "'barreira', 'CLOSED', 'descoberta_fechada', coalesce(", "sem chaves barreira"),
]


def main():
    f = {"5412": read("5412_add_country_network_reach.sql"), "rb": read("ROLLBACK_5412.sql"),
         "pre": read("CI01B3A_PRE_readonly.sql"), "post": read("CI01B3A_POST_readonly.sql")}
    res = [("arquivos idênticos ao gerador", f["5412"] == b.migration() and f["rb"] == b.rollback() and f["pre"] == b.pre() and f["post"] == b.post())]
    man = read("CI01B3A_MANIFEST.txt").splitlines()[1:]
    names = ["CI01B3A_PRE_readonly.sql", "5412_add_country_network_reach.sql", "CI01B3A_POST_readonly.sql"]
    res.append(("manifesto: PRE gate → 5412 write → POST gate, hashes corretos",
                [l.split("|")[3] for l in man] == ["gate", "write", "gate"]
                and all(l.split("|")[1] == b.REL + n and l.split("|")[2] == b.sha(n) for l, n in zip(man, names))))
    res += checks(f) + ts_checks()
    fails = [n for n, ok in res if not ok]
    for n in fails:
        print("FALHA:", n)
    mfail = 0
    for key, old, new, name in MUTATIONS:
        if old not in f[key]:
            print("MUTAÇÃO INVÁLIDA:", name)
            mfail += 1
            continue
        g = dict(f)
        g[key] = f[key].replace(old, new, 1)
        if not [n for n, ok in checks(g) if not ok and name in n]:
            print("MUTAÇÃO NÃO DETECTADA:", name)
            mfail += 1
    print("validação de sintaxe / compilação PostgreSQL: NÃO REALIZADA (sem parser nem banco local)")
    print(f"\n{len(res)} verificações, {len(MUTATIONS)} mutações, {len(fails) + mfail} falha(s)")
    return 1 if fails or mfail else 0


if __name__ == "__main__":
    sys.exit(main())
