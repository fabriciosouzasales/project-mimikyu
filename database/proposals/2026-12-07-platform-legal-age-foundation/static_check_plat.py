"""Cadastro geral / 5413 — verificação estática proporcional + mutações (sem banco; não substitui a execução).
Executar nesta pasta: python -B static_check_plat.py
"""
import hashlib
import json
import os
import re
import sys

import build_5414 as b14
import build_plat as b

HERE = b.HERE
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


def fn_blocks(m):
    out = {}
    for mm in re.finditer(r"create function public\.(\w+)\(([^)]*)\)([\s\S]*?)\$fn\$;", m):
        out[mm.group(1)] = mm.group(0)
    return out


def checks(f):
    r = []
    add = lambda n, ok: r.append((n, bool(ok)))
    mig, pre, post, rb, ts = f["mig"], f["pre"], f["post"], f["rb"], f["ts"]
    m = strip(mig)
    stmts = [x.strip() for x in re.split(r";\s*\n", m) if x.strip()]
    add("5413: transação única com lock_timeout", stmts[0] == "begin" and stmts[1] == "set local lock_timeout = '5s'" and m.strip().endswith("commit;"))
    fns = fn_blocks(m)
    add("5413: 11 funções", len(fns) == 11)
    add("5413: toda função com search_path vazio", all("set search_path = ''" in v for v in fns.values()))
    secdef = {k for k, v in fns.items() if "security definer" in v}
    add("5413: security definer só nas funções do titular, admin e gatilho",
        secdef == {"get_published_platform_documents", "get_my_platform_status", "declare_my_birth_month", "accept_my_platform_documents", "admin_correct_user_birth_month", "platform_record_signup"})
    add("5413: funções do titular exigem auth.uid()", all("auth.uid()" in fns[k] and "NOT_AUTHENTICATED" in fns[k] for k in ("get_my_platform_status", "declare_my_birth_month", "accept_my_platform_documents", "admin_correct_user_birth_month")))
    add("5413: correção exige is_admin() e motivo", "public.is_admin()" in fns["admin_correct_user_birth_month"] and "INVALID_REASON" in fns["admin_correct_user_birth_month"])
    for t in b.TABLES:
        add(f"5413: {t} com RLS e revoke para public/anon/authenticated",
            f"alter table public.{t} enable row level security;" in m and all(f"revoke all on table public.{t} from {r};" in m for r in ("public", "anon", "authenticated")))
    add("5413: nenhuma política e nenhum grant em tabela", "create policy" not in m.lower() and not re.search(r"(?i)grant\s+\w+(\s*,\s*\w+)*\s+on\s+table", m))
    grants = re.findall(r"grant execute on function public\.(\w+)\([^)]*\) to (\w+);", m)
    add("5413: grants exatos (anon só em get_published_platform_documents)",
        sorted(grants) == sorted([("get_published_platform_documents", "anon"), ("get_published_platform_documents", "authenticated"), ("get_my_platform_status", "authenticated"),
                                  ("declare_my_birth_month", "authenticated"), ("accept_my_platform_documents", "authenticated"), ("admin_correct_user_birth_month", "authenticated")]))
    for name in fns:
        add(f"5413: revoke de public em {name}", re.search(rf"revoke all on function public\.{name}\([^)]*\) from public;", m))
    add("5413: cadastro de menores fechado (false)", re.search(r"platform_minor_signup_open\(\)[\s\S]*?select false\s*\$fn\$", fns["platform_minor_signup_open"]))
    add("5413: nenhuma publicação nem dado inserido fora das funções",
        not re.search(r"(?i)insert into public\.platform_legal_document", m) and not re.search(r"(?i)\bupdate public\.", re.sub(r"\$fn\$[\s\S]*?\$fn\$", "", m)))
    add("5413: gatilho AFTER INSERT em auth.users chamando platform_record_signup",
        "create trigger on_auth_user_created_platform\n  after insert on auth.users\n  for each row execute function public.platform_record_signup();" in m)
    sig = fns["platform_record_signup"]
    add("gatilho: recusa menores com cadastro fechado e exige aceite de documentos publicados",
        "MINOR_SIGNUP_CLOSED" in sig and "LEGAL_ACCEPTANCE_REQUIRED" in sig and "platform_birth_issue" in sig)
    add("5413: handle_new_user intocada", "handle_new_user" not in m)
    add("5413: só mês e ano (sem data de nascimento completa)", not re.search(r"(?i)birth_date|date_of_birth|birth_day", m))
    add("5413: regra do aniversário conferida no postcheck", "platform_age_years(2010, 3, date '2022-03-31') <> 11" in m)
    # vetores: a regra SQL é a mesma fórmula do TS
    add("regra: fórmula SQL = TS", "- (p_year * 12 + p_month) - 1) / 12.0" in m and "(on.year * 12 + on.month - (year * 12 + month) - 1) / 12" in ts)
    add("regra: limiares SQL = TS", "p_age < 12" in m and "p_age <= 16" in m and "p_age = 17" in m and "MINIMUM_AGE = 12" in ts and "GUARDIAN_MAX_AGE = 16" in ts)
    add("regra: cadastro de 12–16 fechado também no TS; 17 aberto nos dois lados",
        "export const MINOR_SIGNUP_OPEN = false;" in ts and '=== "TEEN_12_16" && !minorSignupOpen' in ts
        and "if v_band = 'TEEN_12_16' and not public.platform_minor_signup_open() then" in m)
    add("PRE somente leitura", readonly(pre))
    add("POST somente leitura", readonly(post))
    add("POST gerado com os vetores atuais", post == b.post_sql())
    add("gates sem chaves barreira/identidades_teste", not re.search(r"'(barreira|identidades_teste)'", pre + post))
    rba = strip(f["rba"])
    add("rollback A: só remove o gatilho, sem condição de dados",
        "drop trigger if exists on_auth_user_created_platform on auth.users;" in rba
        and not re.search(r"(?i)\b(drop\s+(table|function)|delete|raise|create|alter)\b", rba) and rba.strip().endswith("commit;"))
    m14 = strip(f["m14"])
    st14 = [x.strip() for x in re.split(r";\s*\n", m14) if x.strip()]
    add("5414: transação única com lock_timeout", st14[0] == "begin" and st14[1] == "set local lock_timeout = '5s'" and m14.strip().endswith("commit;"))
    add("5414: arquivo = gerado a partir dos textos canônicos", f["m14"] == b14.migration())
    ok = True
    for fn in b14.functions():
        new_block = fn["head"] + fn["new"] + fn["delim"] + ";"
        ok = ok and new_block in f["m14"] and fn["new"].replace(fn["guard"], "", 1) == fn["old"] and fn["new"].count("platform_require_adult") == 1
    add("5414: cinco funções = corpo canônico + exatamente uma guarda", ok and len(b14.functions()) == 5)
    add("5414: guarda da visibilidade só ao tornar PUBLIC", "IF v_target = 'PUBLIC' THEN\n        PERFORM public.platform_require_adult(v_user);" in f["m14"])
    add("5414: guarda da Rede só na transição para ACTIVE", "  if v_next = 'ACTIVE' then\n    perform public.platform_require_adult(p_uid);" in f["m14"])
    add("5414: exige adulto (faixa desconhecida também recusa)", "if v_band is distinct from 'ADULT' then" in m14)
    add("5414: sem bloqueio global da API (sem pre-request, sem alter role)",
        "platform_pre_request" not in m14 and "db_pre_request" not in m14 and not re.search(r"(?i)\balter\s+role\b", m14))
    add("5414: só duas peças novas (platform_require_adult) + cinco funções recriadas",
        len(re.findall(r"(?i)create function public\.", m14)) == 1 and len(re.findall(r"(?i)create or replace function public\.", m14)) == 5)
    add("5414: exige adulto sem EXECUTE para a API", all(f"revoke all on function public.platform_require_adult(uuid) from {r};" in m14 for r in ("public", "anon", "authenticated")))
    add("5414: nada além das funções e permissões", not re.search(r"(?i)\b(insert|delete|truncate|drop|alter\s+table|create\s+table|create\s+policy)\b", re.sub(r"\$(fn|\$)[\s\S]*?\$(fn|\$)", "", m14)))
    rbs = strip(rb)
    add("rollback: remove o gatilho e para se houver dados", "drop trigger if exists on_auth_user_created_platform on auth.users;" in rbs and "raise exception" in rbs and rbs.strip().endswith("commit;"))
    add("rollback B: remove todas as funções e tabelas", all(f"drop table public.{t};" in rbs for t in b.TABLES) and len(re.findall(r"drop function public\.", rbs)) == 12)
    add("rollback B: restaura os cinco corpos canônicos", all(fn["head"] + fn["old"] + fn["delim"] + ";" in rb for fn in b14.functions()))
    add("rollback A e B = gerados", f["rba_raw"] == b.ROLLBACK_A and rb == b.rollback_b())
    man = f["man"].strip().splitlines()[1:]
    ok = len(man) == 4
    for line, (n, mode) in zip(man, b.STEPS):
        parts = line.split("|")
        ok = ok and parts[1].endswith(n) and parts[3] == mode and parts[2] == hashlib.sha256(f["raw_" + n].encode("utf-8")).hexdigest()
    add("manifesto: quatro passos, hashes e modos corretos", ok)
    add("PRE gerado", pre == b.pre_sql())
    return r


def load():
    names = {"m14": "5414_enforce_platform_age_restrictions.sql", "mig": "5413_create_platform_legal_age_foundation.sql", "pre": "PLAT_PRE_readonly.sql", "post": "PLAT_POST_readonly.sql", "rb": "ROLLBACK_5413_B_objetos.sql", "rba": "ROLLBACK_5413_A_gatilho.sql", "man": "PLAT_MANIFEST.txt"}
    f = {k: read(v) for k, v in names.items()}
    for v in names.values():
        f["raw_" + v] = read(v)
    f["rba_raw"] = f["rba"]
    with open(os.path.join(b.REPO, "web", "lib", "platform", "platform-core.ts"), encoding="utf-8") as h:
        f["ts"] = h.read()
    return f


MUTATIONS = [
    ("RLS removida", "mig", "alter table public.user_age_profile enable row level security;", ""),
    ("menores abertos", "mig", "  select false\n$fn$;", "  select true\n$fn$;"),
    ("grant a anon", "mig", "revoke all on function public.get_my_platform_status() from anon;", "grant execute on function public.get_my_platform_status() to anon;"),
    ("sem search_path", "mig", "create function public.platform_status_for(p_uid uuid)\nreturns jsonb\nlanguage plpgsql\nstable\nset search_path = ''", "create function public.platform_status_for(p_uid uuid)\nreturns jsonb\nlanguage plpgsql\nstable"),
    ("interna com security definer", "mig", "create function public.platform_status_for(p_uid uuid)\nreturns jsonb\nlanguage plpgsql\nstable\n", "create function public.platform_status_for(p_uid uuid)\nreturns jsonb\nlanguage plpgsql\nstable\nsecurity definer\n"),
    ("admin sem is_admin", "mig", "if not public.is_admin() then", "if false then"),
    ("regra antecipa aniversário", "mig", "- (p_year * 12 + p_month) - 1) / 12.0", "- (p_year * 12 + p_month)) / 12.0"),
    ("publicação embutida", "mig", "notify pgrst", "insert into public.platform_legal_document (purpose, version) values ('GENERAL_TERMS', 'x');\nnotify pgrst"),
    ("POST com escrita", "post", "select jsonb_build_object(", "update public.user_profile set id = id; select jsonb_build_object("),
    ("rollback sem trava de dados", "rb", "raise exception", "raise notice"),
    ("rollback A apaga tabela", "rba", "drop trigger if exists", "drop table public.user_age_profile;\ndrop trigger if exists"),
    ("rollback A altera papel", "rba", "commit;", "alter role authenticator reset pgrst.db_pre_request;\ncommit;"),
    ("guarda removida da localização", "m14", "begin\n  if v_uid is null then\n    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';\n  end if;\n  perform public.platform_require_adult(v_uid);\n  if p_federative_unit_code", "begin\n  if v_uid is null then\n    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';\n  end if;\n  if p_federative_unit_code"),
    ("bloqueio global reintroduzido", "m14", "notify pgrst, 'reload schema';", "alter role authenticator set pgrst.db_pre_request to 'public.platform_pre_request';\nnotify pgrst, 'reload schema';"),
    ("cadastro recusa 17", "mig", "if v_band = 'TEEN_12_16' and not public.platform_minor_signup_open() then", "if v_band <> 'ADULT' and not public.platform_minor_signup_open() then"),
    ("cadastro aceita 12–16", "mig", "if v_band = 'TEEN_12_16' and not public.platform_minor_signup_open() then", "if false then"),
    ("exige adulto aceita desconhecido", "m14", "if v_band is distinct from 'ADULT' then", "if v_band <> 'ADULT' then"),
    ("guarda da Rede em qualquer transição", "m14", "  if v_next = 'ACTIVE' then\n    perform public.platform_require_adult(p_uid);\n", "    perform public.platform_require_adult(p_uid);\n  if v_next = 'ACTIVE' then\n"),
    ("TS abre menores", "ts", "export const MINOR_SIGNUP_OPEN = false;", "export const MINOR_SIGNUP_OPEN = true;"),
    ("gatilho sem exigir aceite", "mig", "raise exception 'LEGAL_ACCEPTANCE_REQUIRED'", "raise notice 'x'"),
]


def main():
    base = load()
    res = checks(base)
    fails = [n for n, ok in res if not ok]
    for n, ok in res:
        print(("PASS " if ok else "FAIL ") + n)
    killed = 0
    for name, key, old, new in MUTATIONS:
        f = dict(base)
        if old not in f[key]:
            print("MUTAÇÃO INAPLICÁVEL", name)
            fails.append("mutação " + name)
            continue
        f[key] = f[key].replace(old, new, 1)
        if key == "m14":
            f["raw_5414_enforce_platform_age_restrictions.sql"] = f[key]
        if key == "rba":
            f["rba_raw"] = f[key]
        if key == "mig":
            f["raw_5413_create_platform_legal_age_foundation.sql"] = f[key]
        if key == "post":
            f["raw_PLAT_POST_readonly.sql"] = f[key]
        if any(not ok for _, ok in checks(f)):
            killed += 1
        else:
            print("MUTAÇÃO SOBREVIVEU", name)
            fails.append("mutação " + name)
    print(f"{len(res)} verificações, {killed}/{len(MUTATIONS)} mutações detectadas, {len(fails)} falhas")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
