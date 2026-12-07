"""5416 — verificação estática proporcional + mutações. Executar nesta pasta: python -B static_check_5416.py"""
import hashlib
import os
import re
import sys

import build_5416 as b

FORBIDDEN_RO = r"(?i)\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|lock|comment|copy|call|do|execute|vacuum|analyze|refresh|reindex|cluster|set_config|nextval|setval|pg_terminate_backend|pg_cancel_backend|dblink)\b"


def read(n):
    with open(os.path.join(b.HERE, n), encoding="utf-8") as f:
        return f.read()


def strip(s):
    return re.sub(r"--[^\r\n]*", " ", re.sub(r"/\*[\s\S]*?\*/", " ", s))


def readonly(sql):
    s = re.sub(r"'(?:[^']|'')*'", "''", strip(sql)).strip()
    return bool(re.match(r"(?i)^select\b", s)) and s.count(";") == 1 and s.endswith(";") and "$" not in s and not re.search(FORBIDDEN_RO, s)


def checks(f):
    r = []
    add = lambda n, ok: r.append((n, bool(ok)))
    m = strip(f["mig"])
    add("5416: transação única e só a função de abertura", m.split()[0] == "begin;" and m.strip().endswith("commit;")
        and len(re.findall(r"(?i)create or replace function", m)) == 1 and "public.platform_guardian_regularization_open()" in m
        and not re.search(r"(?i)\b(insert|update|delete|drop|alter|grant|revoke|create\s+table)\b", re.sub(r"\$fn\$[\s\S]*?\$fn\$", "", m)))
    add("5416: abre (true) com mesma assinatura, imutável e search_path vazio",
        "returns boolean\nlanguage sql\nimmutable\nset search_path = ''\nas $fn$\n  select true\n$fn$;" in f["mig"])
    add("5416: cadastro de novos usuários intocado", "signup" not in m)
    add("arquivos = gerados", f["mig"] == b.migration() and f["pre"] == b.pre_sql() and f["post"] == b.post_sql() and f["rb"] == b.rollback_sql())
    add("PRE/POST somente leitura", readonly(f["pre"]) and readonly(f["post"]))
    add("PRE exige fechada e corpo 5415; POST exige aberta e corpo 5416",
        "'regularizacao_fechada'" in f["pre"] and b.OLD_MD5 in f["pre"] and "'regularizacao_aberta'" in f["post"] and b.NEW_MD5 in f["post"])
    keys = re.findall(r"'(\w+_md5)'", b.MD5_KEYS)
    add("impressões comparadas: cadastro, restrições, vínculos e perfis etários", keys == ["cadastro_md5", "restricoes_md5", "vinculos_md5", "perfis_etarios_md5"]
        and all(f"'{k}'" in f["pre"] and f"'{k}'" in f["post"] for k in keys))
    add("rollback fecha sem apagar", "  select false\n" in f["rb"] and not re.search(r"(?i)\b(delete|drop|truncate|update)\b", strip(f["rb"])))
    man = f["man"].strip().splitlines()[1:]
    ok = len(man) == 3
    for line, (n, mode) in zip(man, b.STEPS):
        p = line.split("|")
        ok = ok and p[1].endswith(n) and p[3] == mode and p[2] == hashlib.sha256(f["raw_" + n].encode()).hexdigest()
    add("manifesto: três passos, hashes e modos", ok)
    return r


NAMES = {"mig": "5416_open_guardian_regularization.sql", "pre": "OPEN_PRE_readonly.sql", "post": "OPEN_POST_readonly.sql", "rb": "ROLLBACK_5416.sql", "man": "OPEN_MANIFEST.txt"}
MUT = [
    ("abre o cadastro", "mig", "notify pgrst", "create or replace function public.platform_minor_signup_open() returns boolean language sql as $x$ select true $x$;\nnotify pgrst"),
    ("não abre", "mig", "  select true\n", "  select false\n"),
    ("POST sem comparar restrições", "post", "  'restricoes_md5'", "  'restricoes_x'"),
    ("POST com escrita", "post", "select jsonb_build_object(", "update public.user_age_profile set source = source; select jsonb_build_object("),
    ("rollback apaga vínculos", "rb", "notify pgrst", "delete from public.platform_guardian_consent;\nnotify pgrst"),
]


def main():
    f = {k: read(v) for k, v in NAMES.items()}
    for k, v in NAMES.items():
        f["raw_" + v] = f[k]
    res = checks(f)
    fails = [n for n, ok in res if not ok]
    for n, ok in res:
        print(("PASS " if ok else "FAIL ") + n)
    killed = 0
    for name, key, old, new in MUT:
        g = dict(f)
        assert old in g[key], name
        g[key] = g[key].replace(old, new, 1)
        g["raw_" + NAMES[key]] = g[key]
        if any(not ok for _, ok in checks(g)):
            killed += 1
        else:
            fails.append("mutação " + name)
    print(f"{len(res)} verificações, {killed}/{len(MUT)} mutações detectadas, {len(fails)} falhas")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
