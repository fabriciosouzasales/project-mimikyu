"""CI-01B-1 — verificação estática do pacote (sem banco) + testes de mutação dos controles críticos.
Executar nesta pasta: python static_check_ci01b1.py   (0 falhas = PASS; não substitui execução real).

Além das verificações de forma e segurança, reexecuta os vetores compartilhados (web/lib/network/
network-vectors.json) contra uma emulação em Python das regras do apelido EXTRAÍDAS do texto da 5409
(regex, tabela de acentos, trocas visuais e termos reservados), e confere que o núcleo TypeScript usa as
mesmas constantes. Isso aproxima três implementações; a prova no banco é a 5903.
"""
import hashlib
import json
import os
import re
import sys
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
VECTORS = os.path.join(REPO, "web", "lib", "network", "network-vectors.json")
TS_CORE = os.path.join(REPO, "web", "lib", "network", "network-core.ts")

OWNER = ["get_my_network_status", "save_my_network_profile", "grant_my_network_consent", "revoke_my_network_consent",
         "activate_my_network_participation", "pause_my_network_participation", "resume_my_network_participation",
         "leave_my_network_participation"]
OWNER_SIGS = {
    "get_my_network_status": "public.get_my_network_status()",
    "save_my_network_profile": "public.save_my_network_profile(text, text)",
    "grant_my_network_consent": "public.grant_my_network_consent(text, text)",
    "revoke_my_network_consent": "public.revoke_my_network_consent(text)",
    "activate_my_network_participation": "public.activate_my_network_participation()",
    "pause_my_network_participation": "public.pause_my_network_participation()",
    "resume_my_network_participation": "public.resume_my_network_participation()",
    "leave_my_network_participation": "public.leave_my_network_participation()",
}
INTERNAL_SIGS = [
    "public.network_nickname_normalize(text)", "public.network_nickname_key(text)", "public.network_nickname_issue(text)",
    "public.network_missing_requirements(boolean, boolean, text, text, text[], text[])",
    "public.network_derived_status(text, text[])", "public.network_effective_reach(text, text, boolean)",
    "public.network_transition(text, text)", "public.network_discovery_open()", "public.network_status_for(uuid)",
    "public.network_apply(uuid, text)",
]
TABLES = ["network_consent_document", "network_participation", "network_consent", "network_consent_event"]


def read(n):
    with open(os.path.join(HERE, n), encoding="utf-8") as f:
        return f.read()


def strip_comments(sql):
    sql = re.sub(r"/\*.*?\*/", "", sql, flags=re.S)
    return re.sub(r"--[^\n]*", "", sql)


def fn_bodies(sql):
    out = {}
    for m in re.finditer(r"create function public\.(\w+)\((.*?)\)\s*returns(.*?)\$fn\$(.*?)\$fn\$;", sql, flags=re.S):
        out[m.group(1)] = (m.group(3), m.group(4))
    return out


# ---------------------------------------------------------------- emulação das regras do apelido

def sql_rules(s):
    """Extrai as constantes das funções de apelido do texto da 5409."""
    key = re.search(r"translate\(public\.network_nickname_normalize\(p_value\),\s*'([^']*)',\s*'([^']*)'\)", s)
    shape = re.search(r"if v_n !~ '(\^[^']*\$)' or v_n ~ '([^']*)' then\s+return 'NICKNAME_CHARACTERS';", s)
    letter = re.search(r"if v_n !~ '(\[[^']*\])' then\s+return 'NICKNAME_NO_LETTER';", s)
    digits = re.search(r"if v_n ~ '([^']*)' then\s+return 'NICKNAME_DIGITS';", s)
    reserved = re.search(r"if v_key = any \(array\[([^\]]*)\]::text\[\]\)", s)
    brand = re.search(r"or position\('([^']*)' in v_key\) > 0", s)
    camel = re.search(r"regexp_replace\(v_n, '([^']*)', '\\1 \\2', 'g'\), '([^']*)'\)\) t\(w\)\s+where public\.network_nickname_key\(t\.w\) = any \(array\[([^\]]*)\]", s)
    length = re.search(r"if char_length\(v_n\) < (\d+) or char_length\(v_n\) > (\d+) then\s+return 'NICKNAME_LENGTH';", s)
    confus = re.search(r"' \._-', ''\),\s*'([^']*)', '([^']*)'\)", s)
    if not all([key, shape, letter, digits, reserved, length, confus, brand, camel]):
        return None
    return {
        "acc_from": key.group(1), "acc_to": key.group(2),
        "shape": shape.group(1), "sep": shape.group(2), "letter": letter.group(1), "digits": digits.group(1),
        "reserved": re.findall(r"'([^']*)'", reserved.group(1)),
        "word_reserved": re.findall(r"'([^']*)'", camel.group(3)),
        "brand": brand.group(1), "camel": camel.group(1), "split": camel.group(2),
        "min": int(length.group(1)), "max": int(length.group(2)),
        "conf_from": confus.group(1), "conf_to": confus.group(2),
    }


def emulate(rules, raw):
    n = " ".join(unicodedata.normalize("NFC", raw).split()) if raw.strip() else ""
    n = re.sub(r"\s+", " ", unicodedata.normalize("NFC", raw)).strip()

    def key(v):
        t = v.translate(str.maketrans(rules["acc_from"], rules["acc_to"])).lower()
        t = re.sub(r"[ ._-]", "", t)
        return t.translate(str.maketrans(rules["conf_from"], rules["conf_to"]))

    k = key(n)
    if len(n) < rules["min"] or len(n) > rules["max"]:
        issue = "NICKNAME_LENGTH"
    elif not re.fullmatch(rules["shape"].strip("^$"), n) or re.search(rules["sep"], n):
        issue = "NICKNAME_CHARACTERS"
    elif not re.search(rules["letter"], n):
        issue = "NICKNAME_NO_LETTER"
    elif re.search(rules["digits"], n):
        issue = "NICKNAME_DIGITS"
    elif (k in rules["reserved"] or rules["brand"] in k
          or any(key(w) in rules["word_reserved"] for w in re.split(rules["split"], re.sub(rules["camel"], r"\1 \2", n)) if w)):
        issue = "NICKNAME_RESERVED"
    else:
        issue = None
    return n, k, issue


def checks_vectors(s5409):
    r = []
    rules = sql_rules(strip_comments(s5409))
    r.append(("E1 constantes do apelido extraídas da 5409", rules is not None))
    if rules is None:
        return r
    v = json.load(open(VECTORS, encoding="utf-8"))
    ok = True
    for x in v["nickname"]:
        got = emulate(rules, x["input"])
        if got != (x["normalized"], x["key"], x["issue"]):
            print("   divergência", x["input"], got)
            ok = False
    r.append(("E2 vetores do apelido conferem com a regra da 5409", ok))
    ts = open(TS_CORE, encoding="utf-8").read()
    r.append(("E3 TS usa a mesma tabela de acentos", f'"{rules["acc_from"]}"' in ts and f'"{rules["acc_to"]}"' in ts))
    r.append(("E4 TS usa as mesmas trocas visuais", f'"{rules["conf_from"]}", "{rules["conf_to"]}"' in ts))
    r.append(("E6 mesma lista para apelido inteiro e palavra", rules["reserved"] == rules["word_reserved"] and f'BRAND_NICKNAME_KEY = "{rules["brand"]}"' in ts))
    r.append(("E5 TS usa os mesmos termos reservados", all(f'"{k}"' in ts for k in rules["reserved"])
              and len(re.findall(r'^\s+"[a-z]+",?( //.*)?$', ts.split("RESERVED_NICKNAME_KEYS")[1].split("] as const")[0], flags=re.M)) == len(rules["reserved"])))
    return r


# ---------------------------------------------------------------- 5409

def checks_5409(sql):
    s = strip_comments(sql)
    r = []
    body_all = s.strip()
    r.append(("N1 transação", body_all.startswith("begin;") and body_all.endswith("commit;")))
    r.append(("N2 lock_timeout (V08)", "set local lock_timeout = '5s';" in s))
    for t in TABLES:
        r.append((f"N3 RLS {t}", f"alter table public.{t} enable row level security;" in s))
        r.append((f"N4 nenhuma política {t}", not re.search(rf"create policy[^;]*on public\.{t}\b", s)))
        r.append((f"N5 nenhum grant de tabela {t}", not re.search(rf"grant [^;]* on table public\.{t}\b", s)))
        for role in ("public", "anon", "authenticated"):
            r.append((f"N6 revoke {t} {role}", f"revoke all on table public.{t} from {role};" in s))
    for role in ("public", "anon", "authenticated"):
        r.append((f"N7 revoke sequência {role}", f"revoke all on sequence public.network_consent_event_id_seq from {role};" in s))
    bodies = fn_bodies(s)
    r.append(("N8 dezoito funções", len(bodies) == 18))
    for name in OWNER:
        head, body = bodies.get(name, ("", ""))
        r.append((f"N9 {name} security definer", "security definer" in head))
        r.append((f"N10 {name} search_path vazio", "set search_path = ''" in head))
        r.append((f"N11 {name} exige identidade", re.search(r"v_uid\s+uuid := auth\.uid\(\);.*?if v_uid is null then\s+raise exception 'NOT_AUTHENTICATED' using errcode = '28000';", body, re.S) is not None))
        r.append((f"N12 {name} sem uuid do cliente", not re.search(r"\(\s*p_\w+\s+uuid", head) and "p_uid" not in head))
        sig = OWNER_SIGS[name]
        r.append((f"N13 revoke public {name}", f"revoke all on function {sig} from public;" in s))
        r.append((f"N14 revoke anon {name}", f"revoke all on function {sig} from anon;" in s))
        r.append((f"N15 grant authenticated {name}", f"grant execute on function {sig} to authenticated;" in s))
        r.append((f"N16 {name} só o próprio titular", all(u in ("v_uid",) for u in re.findall(r"user_id = (\w+)", body))
                  and all(a == "v_uid" for a in re.findall(r"network_(?:status_for|apply)\((\w+)", body))))
    for sig in INTERNAL_SIGS:
        name = sig.split("(")[0].replace("public.", "")
        head = bodies.get(name, ("", ""))[0]
        r.append((f"N17 {name} sem security definer", "security definer" not in head and "set search_path = ''" in head))
        for role in ("public", "anon", "authenticated"):
            r.append((f"N18 revoke {role} {name}", f"revoke all on function {sig} from {role};" in s))
        r.append((f"N19 sem grant {name}", f"grant execute on function {sig}" not in s))
    r.append(("N20 descoberta fechada", re.search(r"create function public\.network_discovery_open\(\).*?\$fn\$\s*select false\s*\$fn\$;", s, re.S) is not None))
    others = re.findall(r"user_id\s*(?:<>|!=|in\s*\()", s)
    r.append(("N21 nenhuma leitura de terceiros (só existência do apelido)", len(others) == 1
              and re.search(r"if exists \(select 1 from public\.network_participation o\s+where o\.nickname_key = v_key and o\.status in \('ACTIVE', 'PAUSED'\) and o\.user_id <> v_uid\) then\s+raise exception 'NICKNAME_TAKEN'", s) is not None
              and "user_id = v_uid" in s))
    r.append(("N22 nenhuma participação ou texto semeado", not re.search(r"insert into public\.network_(participation|consent_document|consent)\b[^;]*\bvalues\b", s.split("create function")[0])
              and not re.search(r"insert into public\.network_consent_document", s)))
    r.append(("N23 sem service_role/admin", "service_role" not in s and "is_admin" not in s))
    r.append(("N24 localização e perfil intocados", not re.search(r"(alter|drop|insert into|update|delete from)\s+(table\s+)?public\.(collector_location|user_profile)\b", s)))
    r.append(("N25 cascata da conta", s.count("references auth.users (id) on update restrict on delete cascade") == 2))
    r.append(("N26 apelido único só entre ativas e pausadas", "on public.network_participation (nickname_key) where status in ('ACTIVE', 'PAUSED');" in s))
    r.append(("N27 uma versão publicada por finalidade", "on public.network_consent_document (purpose) where status = 'PUBLISHED';" in s))
    grant = bodies.get("grant_my_network_consent", ("", ""))[1]
    r.append(("N28 autorização só na versão publicada", "d.status = 'PUBLISHED'" in grant and "raise exception 'DOCUMENT_VERSION_MISMATCH'" in grant))
    apply_ = bodies.get("network_apply", ("", ""))[1]
    r.append(("N29 ativação recalcula elegibilidade no servidor", re.search(r"if v_next = 'ACTIVE' then\s+v_status := public\.network_status_for\(p_uid\);\s+if not \(v_status ->> 'eligible'\)::boolean then\s+raise exception 'NOT_ELIGIBLE'", apply_) is not None))
    r.append(("N30 saída revoga autorizações com histórico", re.search(r"elsif v_next = 'LEFT' then.*?delete from public\.network_consent c where c\.user_id = p_uid.*?'REVOKED', 'LEAVE'", apply_, re.S) is not None))
    r.append(("N31 saída não toca na localização", "collector_location" not in apply_))
    status = bodies.get("network_status_for", ("", ""))[1]
    r.append(("N32 elegibilidade usa e-mail confirmado do Auth", "u.email_confirmed_at is not null" in status and "from auth.users u where u.id = p_uid" in status))
    r.append(("N33 bairro efetivo exige CEP confirmado", "p_postal_status is distinct from 'CONFIRMED'" in s))
    r.append(("N34 apelido válido garantido pela tabela", "public.network_nickname_issue(nickname) is null" in s))
    save = bodies.get("save_my_network_profile", ("", ""))[1]
    r.append(("N35 troca de apelido limitada", "interval '30 days'" in save and "raise exception 'NICKNAME_CHANGE_TOO_SOON'" in save))
    r.append(("N36 conflito de apelido identificado pelo índice", "v_con = 'uq_network_participation_nickname_key'" in save))
    r.append(("N41 conflito de apelido decidido na ativação", re.search(r"exception when unique_violation then\s+get stacked diagnostics v_con = constraint_name;\s+if v_con = 'uq_network_participation_nickname_key' then\s+raise exception 'NICKNAME_TAKEN'", apply_) is not None))
    r.append(("N42 aviso antecipado ao salvar", "o.status in ('ACTIVE', 'PAUSED') and o.user_id <> v_uid" in save))
    r.append(("N37 postcheck interno (V09)", "do $chk$" in s and "network_discovery_open() then" in s))
    r.append(("N38 sem URL/chave (V13)", not re.search(r"https?://|supabase\.co|eyJ[A-Za-z0-9_-]{10,}|sk_(live|test)", sql)))
    r.append(("N39 um comentário de bloco, sem */ interno (V11)", sql.count("/*") == 1 and sql.count("*/") == 1 and sql.lstrip().startswith("/*")))
    r.append(("N40 $fn$ balanceado", sql.count("$fn$") % 2 == 0 and sql.count("$chk$") == 2))
    return r


def single_select(sql):
    s = strip_comments(sql).strip()
    body = re.sub(r"'(?:[^']|'')*'", "''", s)
    return (s.lower().startswith("select") and body.count(";") == 1 and body.endswith(";")
            and not re.search(r"\b(insert|update|delete|alter|create|drop|grant|revoke|truncate)\b", body.lower()))


def checks_gates():
    pre, post = read("CI01B1_PRE_readonly.sql"), read("CI01B1_POST_readonly.sql")
    r = [("G1 PRE um SELECT (V12)", single_select(pre)), ("G2 POST um SELECT (V12)", single_select(post))]
    r.append(("G3 PRE objetos ausentes e CI-01A presente", "'objetos_ausentes'" in pre and "'ci01a_presente'" in pre))
    r.append(("G4 POST tabelas fechadas e funções seguras", "'tabelas_fechadas'" in post and "'funcoes_titular_seguras'" in post and "'execucao_interna'" in post))
    r.append(("G5 POST sem participação e descoberta fechada", "'sem_participacao'" in post and "'descoberta_fechada'" in post and "'sem_texto_publicado'" in post))
    r.append(("G6 POST dependentes previstos (V07)", "p.prosrc like '%network_participation%') = 4" in post))
    r.append(("G7 sem dado de usuário nos gates", not re.search(r"select\s+\*|email\b(?!_confirmed)", strip_comments(pre + post))))
    return r


def checks_validation(sql):
    s = strip_comments(sql)
    v = json.load(open(VECTORS, encoding="utf-8"))
    n = sum(len(v[k]) for k in ("nickname", "missing", "derived", "reach", "transition"))
    r = []
    r.append(("V1 somente leitura primeiro", re.search(r"begin\s+set transaction read only;", s) is not None))
    r.append(("V2 sentinela única e final", s.count("C1BOK") == 1 and re.search(r"using errcode = 'C1BOK';\s*end\s*\$v\$;\s*$", s) is not None))
    r.append(("V3 sem escrita direta", not re.search(r"\b(insert\s+into|update|delete\s+from)\s+public\.", s)))
    r.append(("V4 todos os vetores no banco", len(re.findall(r"raise exception '5903 FAIL [1-5]:", s)) == n))
    r.append(("V5 oito funções sem identidade", len(re.findall(r"raise exception '5903 FAIL 6:", s)) == 8))
    r.append(("V6 descoberta conferida", "network_discovery_open()" in s and "'discovery_open'" in s))
    return r


def checks_rollback():
    s = strip_comments(read("ROLLBACK_5409.sql"))
    return [
        ("R1 rollback recusa com dados", "raise exception 'ROLLBACK CI-01B-1 recusado: existem dados da rede'" in s),
        ("R2 rollback não toca na 5408", not re.search(r"drop [^;]*(collector_location|geo_br_)", s)),
        ("R3 rollback em transação", s.strip().startswith("begin;") and s.strip().endswith("commit;")),
    ]


def checks_manifest():
    r = []
    for man in ("CI01B1_MANIFEST.txt", "CI01B1_VALIDATION_MANIFEST.txt"):
        ok = True
        lines = [ln for ln in read(man).splitlines() if ln.strip() and not ln.startswith("#")]
        for line in lines:
            _, path, h, mode = line.split("|")
            p = os.path.join(HERE, path.split("\\")[-1])
            ok &= os.path.exists(p) and hashlib.sha256(open(p, "rb").read()).hexdigest() == h and mode in ("gate", "write")
        ok &= lines[0].endswith("|gate") and lines[-1 if man == "CI01B1_MANIFEST.txt" else 0].endswith("|gate")
        r.append((f"M1 hashes e gates {man}", ok))
    return r


MUTATIONS = [
    ("5409", "alter table public.network_participation enable row level security;", "", "N3"),
    ("5409", "revoke all on table public.network_consent from authenticated;", "grant select on table public.network_consent to authenticated;", "N5"),
    ("5409", "grant execute on function public.leave_my_network_participation() to authenticated;", "grant execute on function public.leave_my_network_participation() to anon;", "N15"),
    ("5409", "revoke all on function public.network_status_for(uuid) from authenticated;", "grant execute on function public.network_status_for(uuid) to authenticated;", "N18"),
    ("5409", "  return public.network_apply(v_uid, 'PAUSE');", "  return public.network_apply(p_uid, 'PAUSE');", "N16"),
    ("5409", "as $fn$\n  select false\n$fn$;", "as $fn$\n  select true\n$fn$;", "N20"),
    ("5409", "    if not (v_status ->> 'eligible')::boolean then", "    if false then", "N29"),
    ("5409", "      delete from public.network_consent c where c.user_id = p_uid returning c.purpose, c.version", "      select c.purpose, c.version from public.network_consent c where c.user_id = p_uid", "N30"),
    ("5409", "p_postal_status is distinct from 'CONFIRMED'", "p_postal_status is null", "N33"),
    ("5409", "  on public.network_participation (nickname_key) where status in ('ACTIVE', 'PAUSED');", "  on public.network_participation (nickname_key) where status <> 'LEFT';", "N26"),
    ("5409", "    exception when unique_violation then\n      get stacked diagnostics v_con = constraint_name;\n      if v_con = 'uq_network_participation_nickname_key' then\n        raise exception 'NICKNAME_TAKEN' using errcode = '22023';\n      end if;\n      raise;\n    end;", "    exception when others then\n      raise;\n    end;", "N41"),
    ("5409", "o.status in ('ACTIVE', 'PAUSED') and o.user_id <> v_uid", "o.status in ('ACTIVE', 'PAUSED') and o.user_id = v_uid", "N42"),
    ("5409", "     or position('mmkyu' in v_key) > 0", "     or false", "E"),
    ("5409", "and d.status = 'PUBLISHED';\n  if v_cur is null", "and d.status in ('PUBLISHED', 'DRAFT');\n  if v_cur is null", "N28"),
    ("5409", "'oficiai', ", "", "E"),
    ("5409", "if v_key = any (array[", "if v_key = any (array['x', ", "E6"),
    ("5409", "'01l35', 'oiies'", "'0135', 'oies'", "E2"),
    ("5409", "set local lock_timeout = '5s';", "", "N2"),
    ("5903", "set transaction read only;", "", "V1"),
]


def main():
    s5409, s5903 = read("5409_create_network_participation_foundation.sql"), read("5903_validate_ci01b1_network_foundation.sql")
    results = (checks_5409(s5409) + checks_vectors(s5409) + checks_gates() + checks_validation(s5903)
               + checks_rollback() + checks_manifest())
    fails = [n for n, ok in results if not ok]
    for n, ok in results:
        print(("PASS " if ok else "FAIL ") + n)
    src = {"5409": s5409, "5903": s5903}
    fn = {"5409": lambda t: checks_5409(t) + checks_vectors(t), "5903": checks_validation}
    mfail = 0
    for target, old, new, prefix in MUTATIONS:
        if old not in src[target]:
            print(f"MUT-ERRO {prefix}: trecho não encontrado")
            mfail += 1
            continue
        mutated = src[target].replace(old, new, 1)
        caught = any(not ok for n, ok in fn[target](mutated) if n.startswith(prefix))
        print(("MUT-PASS " if caught else "MUT-FAIL ") + f"{prefix} {old.strip()[:60]!r}")
        mfail += 0 if caught else 1
    print(f"\n{len(results)} verificações, {len(MUTATIONS)} mutações, {len(fails) + mfail} falha(s)")
    sys.exit(1 if fails or mfail else 0)


if __name__ == "__main__":
    main()
