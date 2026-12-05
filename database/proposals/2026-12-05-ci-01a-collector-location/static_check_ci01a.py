"""CI-01A — verificação estática do pacote (sem banco) + testes de mutação dos controles críticos.
Executar nesta pasta: python static_check_ci01a.py   (0 falhas = PASS; não substitui execução real).
"""
import hashlib
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def read(n):
    with open(os.path.join(HERE, n), encoding="utf-8") as f:
        return f.read()


def strip_comments(sql):
    sql = re.sub(r"/\*.*?\*/", "", sql, flags=re.S)
    return re.sub(r"--[^\n]*", "", sql)


FUNCS = {
    "get": "public.get_my_collector_location()",
    "set": "public.set_my_collector_location(integer, integer, text, text)",
    "clear": "public.clear_my_collector_location()",
}


def fn_bodies(sql):
    out = {}
    for m in re.finditer(r"create function (public\.\w+)\((.*?)\)\s*returns(.*?)\$fn\$(.*?)\$fn\$;", sql, flags=re.S):
        out[m.group(1)] = (m.group(3), m.group(4))
    return out


def checks_5408(sql):
    s = strip_comments(sql)
    r = []
    r.append(("L1 transação", s.strip().startswith("begin;") and s.strip().endswith("commit;")))
    r.append(("L2 RLS na localização", "alter table public.collector_location enable row level security;" in s))
    r.append(("L3 nenhuma política na localização", not re.search(r"create policy[^;]*on public\.collector_location", s)))
    r.append(("L4 sem grant de tabela na localização", not re.search(r"grant [^;]* on table public\.collector_location", s)))
    for role in ("public", "anon", "authenticated"):
        r.append((f"L5 revoke tabela {role}", f"revoke all on table public.collector_location from {role};" in s))
    bodies = fn_bodies(s)
    r.append(("L6 três funções", set(bodies) == {"public.get_my_collector_location", "public.set_my_collector_location", "public.clear_my_collector_location"}))
    for name, (head, body) in bodies.items():
        r.append((f"L7 {name} security definer", "security definer" in head))
        r.append((f"L8 {name} search_path vazio", "set search_path = ''" in head))
        r.append((f"L9 {name} exige identidade", re.search(r"if v_uid is null then\s+raise exception 'NOT_AUTHENTICATED' using errcode = '28000';", body) is not None))
        r.append((f"L10 {name} só a linha do titular", "user_id = v_uid" in body or "values (v_uid," in body))
    for key, sig in FUNCS.items():
        r.append((f"L11 revoke public {key}", f"revoke all on function {sig} from public;" in s))
        r.append((f"L12 revoke anon {key}", f"revoke all on function {sig} from anon;" in s))
        r.append((f"L13 grant authenticated {key}", f"grant execute on function {sig} to authenticated;" in s))
    r.append(("L14 sem service_role/admin", "service_role" not in s and "is_admin" not in s))
    r.append(("L15 Brasil apenas", "check (country_code = 'BR')" in s))
    r.append(("L16 CEP 8 dígitos", "postal_code ~ '^[0-9]{8}$' and postal_code <> '00000000'" in s))
    r.append(("L17 UF × município por FK composta", "foreign key (municipality_code, federative_unit_code)" in s))
    r.append(("L18 user_profile intocado", "user_profile" not in s))
    r.append(("L19 cascata da conta", "references auth.users (id) on update restrict on delete cascade" in s))
    set_body = bodies.get("public.set_my_collector_location", ("", ""))[1]
    for code in ("INVALID_STATE", "INVALID_MUNICIPALITY", "MUNICIPALITY_STATE_MISMATCH", "INVALID_NEIGHBORHOOD", "INVALID_POSTAL_CODE"):
        r.append((f"L20 erro {code}", f"raise exception '{code}' using errcode = '22023';" in set_body))
    r.append(("L21 updated_at só com mudança", "is distinct from" in set_body))
    r.append(("L22 gravação do titular nunca confirma", "values (v_uid, 'BR', p_federative_unit_code::smallint, p_municipality_code, v_nb, v_cep, 'UNVERIFIED', null)" in set_body
              and "'CONFIRMED'" not in "".join(b for _, b in bodies.values())))
    r.append(("L23 mudar CEP/município reinicia conferência", set_body.count("then 'UNVERIFIED' else l.postal_code_status end") == 1
              and set_body.count("then null else l.postal_code_confirmed_at end") == 1))
    r.append(("L24 status coerente com data", "(postal_code_status = 'CONFIRMED') = (postal_code_confirmed_at is not null)" in s))
    return r


def checks_5407(sql):
    s = strip_comments(sql)
    r = []
    r.append(("R1 transação", s.strip().startswith("begin;") and s.strip().endswith("commit;")))
    for t in ("geo_br_federative_unit", "geo_br_municipality"):
        r.append((f"R2 RLS {t}", f"alter table public.{t} enable row level security;" in s))
        r.append((f"R3 revoke anon {t}", f"revoke all on table public.{t} from anon;" in s))
        r.append((f"R4 só SELECT para authenticated {t}", f"grant select on table public.{t} to authenticated;" in s
                  and not re.search(rf"grant (insert|update|delete|all)[^;]*public\.{t}", s)))
        r.append((f"R5 política só SELECT {t}", re.search(rf"create policy \w+ on public\.{t}\s+for select to authenticated using \(true\);", s) is not None))
    r.append(("R6 contagem conferida", "<> 27" in s and "<> 5571" in s))
    r.append(("R7 conteúdo conferido por md5", re.search(r"<> '[0-9a-f]{32}' then\s+raise exception 'CI-01A 5407: conteúdo divergente", s) is not None))
    r.append(("R8 sem '¿'", "¿" not in sql))
    return r


def single_select(sql):
    s = strip_comments(sql).strip()
    body = re.sub(r"'(?:[^']|'')*'", "''", s)
    return (s.lower().startswith("select") and body.count(";") == 1 and body.endswith(";")
            and not re.search(r"\b(insert|update|delete|alter|create|drop|grant|revoke|truncate)\b", body.lower()))


def checks_gates():
    pre, post = read("CI01A_PRE_readonly.sql"), read("CI01A_POST_readonly.sql")
    r = [("G1 PRE um SELECT", single_select(pre)), ("G2 POST um SELECT", single_select(post))]
    r.append(("G3 POST confere funções seguras", "p.prosecdef and p.proconfig = array['search_path=\"\"']" in post))
    r.append(("G4 POST localização fechada", "'localizacao_fechada'" in post and "'funcoes_execucao'" in post))
    r.append(("G5 sem chaves reservadas", "barreira" not in post and "identidades_teste" not in post))
    return r


def checks_validation(sql):
    s = strip_comments(sql)
    r = []
    r.append(("V1 somente leitura primeiro", re.search(r"begin\s+set transaction read only;", s) is not None))
    r.append(("V2 sentinela única e final", s.count("C1AOK") == 1 and re.search(r"using errcode = 'C1AOK';\s*end\s*\$v\$;\s*$", s) is not None))
    r.append(("V3 sem escrita direta", not re.search(r"\b(insert|update|delete)\b\s+(into|from)?\s*public\.", s)))
    return r


def checks_manifest():
    r = []
    for man in ("CI01A_MANIFEST.txt", "CI01A_VALIDATION_MANIFEST.txt"):
        ok = True
        for line in read(man).splitlines():
            if line.startswith("#") or not line.strip():
                continue
            _, path, h, _ = line.split("|")
            p = os.path.join(HERE, path.split("\\")[-1])
            ok &= os.path.exists(p) and hashlib.sha256(open(p, "rb").read()).hexdigest() == h
        r.append((f"M1 hashes {man}", ok))
    return r


MUTATIONS = [
    ("5408", "alter table public.collector_location enable row level security;", "", "L2"),
    ("5408", "revoke all on table public.collector_location from authenticated;", "grant select on table public.collector_location to authenticated;", "L4"),
    ("5408", "security definer\nset search_path = ''\nas $fn$\ndeclare\n  v_uid uuid := auth.uid();\n  v_n", "set search_path = ''\nas $fn$\ndeclare\n  v_uid uuid := auth.uid();\n  v_n", "L7"),
    ("5408", "grant execute on function public.clear_my_collector_location() to authenticated;", "grant execute on function public.clear_my_collector_location() to anon;", "L13"),
    ("5408", "revoke all on function public.get_my_collector_location() from anon;", "", "L12"),
    ("5408", "check (country_code = 'BR')", "check (country_code ~ '^[A-Z]{2}$')", "L15"),
    ("5408", "raise exception 'MUNICIPALITY_STATE_MISMATCH' using errcode = '22023';", "null;", "L20"),
    ("5408", "v_nb, v_cep, 'UNVERIFIED', null)", "v_nb, v_cep, 'CONFIRMED', now())", "L22"),
    ("5408", "then 'UNVERIFIED' else l.postal_code_status end", "then l.postal_code_status else l.postal_code_status end", "L23"),
    ("5407", "revoke all on table public.geo_br_municipality from anon;", "grant select on table public.geo_br_municipality to anon;", "R3"),
    ("5407", "alter table public.geo_br_municipality enable row level security;", "", "R2"),
    ("5902", "set transaction read only;", "", "V1"),
]


def main():
    s5407, s5408, s5902 = read("5407_create_geo_br_reference.sql"), read("5408_create_collector_location.sql"), read("5902_validate_ci01a_collector_location.sql")
    results = checks_5407(s5407) + checks_5408(s5408) + checks_gates() + checks_validation(s5902) + checks_manifest()
    fails = [n for n, ok in results if not ok]
    for n, ok in results:
        print(("PASS " if ok else "FAIL ") + n)
    src = {"5407": s5407, "5408": s5408, "5902": s5902}
    fn = {"5407": checks_5407, "5408": checks_5408, "5902": checks_validation}
    mfail = 0
    for target, old, new, prefix in MUTATIONS:
        if old not in src[target]:
            print(f"MUT-ERRO {prefix}: trecho não encontrado")
            mfail += 1
            continue
        mutated = src[target].replace(old, new, 1)
        caught = any(not ok for n, ok in fn[target](mutated) if n.startswith(prefix))
        print(("MUT-PASS " if caught else "MUT-FAIL ") + f"{prefix} {old[:60]!r}")
        mfail += 0 if caught else 1
    print(f"\n{len(results)} verificações, {len(MUTATIONS)} mutações, {len(fails) + mfail} falha(s)")
    sys.exit(1 if fails or mfail else 0)


if __name__ == "__main__":
    main()
