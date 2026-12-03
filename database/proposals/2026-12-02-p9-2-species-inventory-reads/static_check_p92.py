#!/usr/bin/env python3
"""Pokédex P9-2 — verificação estática do pacote 5403/5404 (STD-005, V03–V14 aplicáveis). v1.2.

Prova FORMA e CONTROLES declarados nos arquivos: transação, identidade só por auth.uid(), dono do
acervo resolvido no servidor, nenhuma inferência por nome, livre/alocado pela allocation, limites
de página, SECURITY DEFINER + search_path vazio, EXECUTE só authenticated, gates somente leitura,
reversão proporcional, manifestos com hashes e ausência de credenciais. Cada controle crítico tem
um teste de MUTAÇÃO (V14): um controle que não falha com a mutação não conta.

v1.2: 5900 em modo write no manifesto (o executor v1.4 só aceita SELECT único em read/gate), com
transação somente leitura imposta e conferida pelo próprio bloco; contratos 5403/5404, PRE, POST e
reversão fixados nos hashes da v1.1; README, manifesto, script e verificador da sentinela coerentes.

O COMPORTAMENTO no banco é provado pela 5900 (rodada B). Executar nesta pasta:
`python static_check_p92.py` (nada é gravado).
"""
import hashlib
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
MIG = "5403_5404_create_p9_species_inventory_reads.sql"
RB = "ROLLBACK_5403_5404.sql"
PRE = "P92_PRE_readonly.sql"
POST = "P92_POST_readonly.sql"
H = "5900_validate_p9_species_inventory_reads.sql"
VER = "verify_p92_5900_result.py"
TST = "test_verify_p92_5900_result.py"
MANS = {"P92_MANIFEST.txt": [(PRE, "gate"), (MIG, "write"), (POST, "gate")],
        "P92_VALIDATION_MANIFEST.txt": [(POST, "gate"), (H, "write")]}
EXPECTED = {MIG, RB, PRE, POST, H, VER, TST, "README.md", "static_check_p92.py", *MANS}
# Contratos aprovados na v1.1 e NÃO alterados na v1.2 (5403/5404, gates e reversão).
PINNED_V11 = {
    MIG: "792d3c76e534ef8d05703b1c1b15b5e86d82d8635854f9c9bf30c80418411d0f",
    RB: "77df6e0932571f86710b7b502011fe9c2de26f36218de7fda41030eeeb4715b9",
    PRE: "364e50631c50cbb4921188cc040f426c7c3fc45f42316f99b77309696ca68799",
    POST: "9d1efabda15936755d05f145548c119bb4449192136faf808573c16507fbbea0",
}
NO_RW = re.compile(r"(?i)(\bcommit\b|\brollback\b|\bbegin\s*;|\bstart\s+transaction\b|read\s+write|transaction_read_only'\s*,|default_transaction_read_only|set\s+(local\s+|session\s+)?transaction_read_only|\bsavepoint\b|\bend\s*;\s*\$v\$)")
A = "public.get_my_species_inventory_items"
B = "public.get_card_variant_species"
SIG_A = A + "(integer, integer, integer, text)"
SIG_B = B + "(uuid)"
WRITE = re.compile(r"(?i)\b(insert|update|delete|merge|truncate|alter|drop|create|grant|revoke|copy|nextval|setval|set_config|lock|vacuum|call|do|execute|refresh|reindex|cluster|comment)\b")


def strip(sql):
    s = re.sub(r"/\*[\s\S]*?\*/", " ", sql)
    s = re.sub(r"--[^\r\n]*", " ", s)
    return re.sub(r"'(?:[^']|'')*'", "''", s)


def nocomment(sql):
    return re.sub(r"--[^\r\n]*", " ", re.sub(r"/\*[\s\S]*?\*/", " ", sql))


def body(mig, name):
    m = re.search(r"create function " + re.escape(name) + r"\(([\s\S]*?)\nas \$fn\$([\s\S]*?)\$fn\$;", mig)
    return (m.group(1), m.group(2)) if m else ("", "")


def dep_line(sql):
    for line in sql.splitlines():
        if line.strip().startswith("'dependencias_md5',"):
            return line.strip().rstrip(",")
    return None


def gate_ok(sql):
    s = strip(sql).strip()
    return bool(re.match(r"(?i)^select\b", s)) and s.count(";") == 1 and s.endswith(";") and "$" not in s and not WRITE.search(s)


def harness_body(h):
    m = re.search(r"\$v\$\s*declare[\s\S]*?\nbegin\n([\s\S]*)\nend\n\$v\$;\s*$", h)
    return m.group(1) if m else ""


def sentinel_format(h):
    m = re.search(r"raise exception '(5900 PASS [^']*)', [^\n]*\n\s*using errcode = 'P92OK';", h)
    return m.group(1) if m else None


def verifier_consts(src):
    fmt = re.search(r'^SENTINEL_FORMAT = "([^"]*)"$', src, re.M)
    sts = re.search(r'^STATES = \(("[^"]*"), ("[^"]*")\)$', src, re.M)
    ss = re.search(r'^SENTINEL_SQLSTATE = "([A-Z0-9]{5})"$', src, re.M)
    steps = re.search(r'^STEPS = \[\(1, POST, "gate"\), \(2, HARNESS, "write"\)\]$', src, re.M)
    return (fmt.group(1) if fmt else None, tuple(x.strip('"') for x in sts.groups()) if sts else (), ss.group(1) if ss else None, bool(steps))


def checks(f):
    mig, rb, h = f[MIG], f[RB], f[H]
    hbody = harness_body(h)
    hstmts = [l.strip() for l in strip(hbody).splitlines() if l.strip()]
    vsrc = f.get(VER, "")
    vfmt, vstates, vss, vsteps = verifier_consts(vsrc)
    readme = f.get("README.md", "")
    ha, ba = body(mig, A)
    hb, bb = body(mig, B)
    sm = strip(mig)
    out = {
        "V03 migration numa transação": re.search(r"(?m)^begin;\s*$", sm) is not None and sm.strip().endswith("commit;") and sm.count("commit;") == 1,
        "V03 pré-checagem antes de criar": 0 <= mig.find("PRECHECK P9-2: função já existe") < mig.find("create function " + A),
        "V04 só cria as duas funções (nada mais)": len(re.findall(r"(?i)\bcreate\s+(?:or\s+replace\s+)?(function|table|view|index|policy|trigger|type|schema)\b", sm)) == 2,
        "V04 não altera função existente": not re.search(r"(?i)\b(alter|drop)\s+function\b", sm) and "create or replace" not in sm.lower(),
        "V05 5403 definer+stable+search_path vazio": bool(re.search(r"security definer\s+stable\s+set search_path = ''", ha)),
        "V05 5404 definer+stable+search_path vazio": bool(re.search(r"security definer\s+stable\s+set search_path = ''", hb)),
        "V06 5403 exige auth.uid() antes de ler": "v_user      uuid := auth.uid();" in ba and 0 <= ba.find("if v_user is null then\n    raise exception 'not_authenticated' using errcode = '28000';") < ba.find("from public.inventory"),
        "V06 5404 exige auth.uid()": "if auth.uid() is null then" in bb and bb.find("auth.uid()") < bb.find("from public.card_variant"),
        "V07 5403 sem parâmetro de usuário": not re.search(r"(?i)p_\w*(user|owner|inventory)", ha),
        "V07 dono do acervo = auth.uid()": "where i.owner_user_id = v_user" in ba and "pc.inventory_id = v_inventory" in ba,
        "V08 espécie pela card_primary_species": "join public.card_variant cv          on cv.card_id = cps.card_id" in ba and "where cps.pokemon_species_id = v_species" in ba,
        "V08 nenhuma inferência por nome": not re.search(r"(?i)(ilike|like|similar to|~\*?\s*'|c\.name\s*=|canonical_name\s*=)", strip(ba) + strip(bb)),
        "V09 livre/alocado pela allocation": "count(*) filter (where ca.id is null)" in ba and "count(*) filter (where ca.id is not null)" in ba and "left join public.collection_allocation ca on ca.physical_card_id = pc.id" in ba,
        "V09 alocado não lê vínculo da Pokédex": "pokedex_position_assignment" not in ba,
        "V09 local físico fora da conta": "storage_container" not in ba,
        "V10 limite de página 1..60": "p_limit not between 1 and 60" in ba and "p_offset not between 0 and 10000" in ba,
        "V10 página aplicada": "where o.ord > p_offset and o.ord <= p_offset + p_limit" in ba,
        "V10 ordem só SET_NUMBER|RECENT": "if v_sort not in ('SET_NUMBER', 'RECENT') then\n    raise exception 'INVALID_SORT' using errcode = '22023';" in ba,
        "V10 ordem = chaves da 5261 + desempate total": all(x in ba for x in [
            "case when v_sort = 'RECENT' then g.last_added end desc nulls last",
            "case when v_sort = 'SET_NUMBER' then cs.release_date end desc nulls last",
            "case when v_sort = 'SET_NUMBER' then cs.release_order end desc nulls last",
            "case when v_sort = 'SET_NUMBER' then cs.code end asc",
            "g.variant_id asc, g.language_id asc) as ord"]),
        "V11 EXECUTE: revoga public/anon, concede authenticated": all(x in mig for x in [
            f"revoke all on function {SIG_A} from public;", f"revoke all on function {SIG_A} from anon;", f"grant execute on function {SIG_A} to authenticated;",
            f"revoke all on function {SIG_B} from public;", f"revoke all on function {SIG_B} from anon;", f"grant execute on function {SIG_B} to authenticated;"]),
        "V11 nenhum grant de tabela": not re.search(r"(?i)grant\s+(select|insert|update|delete|all)\s+on\s+(table\s+)?public\.", sm),
        "V11 pós-checagem de EXECUTE": "POSTCHECK P9-2: EXECUTE" in mig,
        "V12 PRE é um SELECT somente leitura": gate_ok(f[PRE]),
        "V12 POST é um SELECT somente leitura": gate_ok(f[POST]),
        "V12 dependencias_md5 igual em PRE e POST": dep_line(f[PRE]) is not None and dep_line(f[PRE]) == dep_line(f[POST]),
        "V12 harness sem escrita de dados": not re.search(r"(?i)\b(insert|update|delete|merge|truncate|alter|drop|create|grant|revoke)\b", strip(h)),
        "V12 harness: sentinela P92OK única e no fim": h.rstrip().endswith("$v$;") and strip(h).count("P92OK") == 0 and h.count("using errcode = 'P92OK'") == 1
            and h.find("using errcode = 'P92OK'") > h.rfind("5900 FAIL") and re.search(r"using errcode = 'P92OK';\s*end\s*\$v\$;\s*$", h) is not None,
        "V12 harness: isolamento nos dois sentidos": "5900 FAIL 1: item fora do acervo do titular" in h and "5900 FAIL 7: segundo titular viu item fora do acervo dele" in h,
        "V12 harness: limpa as duas configurações": "perform set_config('request.jwt.claims', '', true);" in h and "perform set_config('request.jwt.claim.sub', '', true);" in h,
        "V12 harness: confere auth.uid() a cada troca": h.count("auth.uid() is distinct from") == 3,
        "V13 sem projeto, URL, chave ou token": not any(re.search(p, t) for n, t in f.items() if n != "static_check_p92.py" for p in [r"qjfutq", r"supabase\.co\b", r"eyJ[A-Za-z0-9_-]{10,}", r"sb_(secret|publishable)_", r"service_role\s*="]),
        "V12 harness: primeira instrução = set transaction read only": hstmts[:4] == [
            "set transaction read only;", "if current_setting('') <> '' then", "raise exception '';", "end if;"]
            and "if current_setting('transaction_read_only') <> 'on' then\n    raise exception '5900 FAIL 0: transação não ficou somente leitura';" in hbody,
        "V12 harness: somente leitura conferido antes da sentinela": re.search(
            r"if current_setting\('transaction_read_only'\) <> 'on' then\n    raise exception '5900 FAIL 8: transação deixou de ser somente leitura';\n  end if;\n  raise exception '5900 PASS", hbody) is not None,
        "V12 harness: nada reabre escrita nem encerra a transação": not NO_RW.search(strip(h)) and len(re.findall(r"(?i)\bset\s+transaction\b", strip(h))) == 1
            and len(re.findall(r"(?i)transaction_read_only", nocomment(h))) == 2 == nocomment(h).count("current_setting('transaction_read_only') <> 'on'"),
        "V12 harness: um único comando DO": strip(h).strip().startswith("do $v$") and strip(h).strip().endswith("$v$;") and strip(h).count("$v$") == 2,
        "V12 5900 em modo write no manifesto de validação (executor v1.4)": [l.split("|")[3] for l in f["P92_VALIDATION_MANIFEST.txt"].splitlines() if l and not l.startswith("#")] == ["gate", "write"],
        "V14 contratos 5403/5404, PRE, POST e reversão = v1.1": all(hashlib.sha256(f[n].encode()).hexdigest() == s for n, s in PINNED_V11.items()),
        "sentinela: formato do script = formato do verificador": sentinel_format(h) is not None and sentinel_format(h) == vfmt and vss == "P92OK" and vsteps,
        "sentinela: estados do script = estados do verificador": len(vstates) == 2 and all(f"v_state := '{x}';" in h for x in vstates) and h.count("v_state := '") == 2,
        "sentinela: verificador exige SQLSTATE, resposta única e não aceita texto livre": all(x in vsrc for x in [
            "    if sqlstate != SENTINEL_SQLSTATE:", "    if len(api) != 1:", "    s = SENTINEL_RE.fullmatch(text)", "    if ex == 0:",
            "    if lines[-1] != \"\":", "    if itens < 1 or exemplares < itens or livres + alocados != exemplares:"]) and "5900 PASS\" in" not in vsrc,
        "README: modo write, verificador e sem o critério antigo": all(x in readme for x in [
            "| write |", VER, "P92OK", "INDETERMINADO", "set transaction read only"]) and "'^ERROR:'" not in readme and "Select-String" not in readme,
        "cabeçalho da 5900 coerente com o manifesto": "modo WRITE no manifesto" in h and VER in h and "modo read, --read-only" not in h,
        "V03 reversão só das duas funções": strip(rb).count("drop function if exists") == 2 and not re.search(r"(?i)\bdrop\s+(table|view|index|policy|schema)\b", strip(rb)) and strip(rb).strip().endswith("commit;"),
        "pacote: só os arquivos esperados": set(f) == EXPECTED,
    }
    for man, steps in MANS.items():
        if man in f:
            rows = [l.split("|") for l in f[man].splitlines() if l and not l.startswith("#")]
            out[f"manifesto {man}"] = [(r[1].split("\\")[-1], r[3]) for r in rows] == steps and all(
                r[2] == hashlib.sha256(f[r[1].split("\\")[-1]].encode()).hexdigest() for r in rows)
    return out


MUTATIONS = [
    ("sem auth.uid() na 5403", MIG, "  if v_user is null then\n    raise exception 'not_authenticated' using errcode = '28000';\n  end if;\n  if p_national", "  if p_national"),
    ("parâmetro de usuário", MIG, "  p_sort                text    default 'SET_NUMBER'\n)", "  p_sort                text    default 'SET_NUMBER',\n  p_user_id             uuid default null\n)"),
    ("ordem livre", MIG, "  if v_sort not in ('SET_NUMBER', 'RECENT') then\n    raise exception 'INVALID_SORT' using errcode = '22023';\n  end if;\n", ""),
    ("ordem sem desempate", MIG, "             g.variant_id asc, g.language_id asc) as ord", "             g.variant_id asc) as ord"),
    ("segunda sentinela", H, "  -- 4. Entradas inválidas", "  raise exception 'x' using errcode = 'P92OK';\n  -- 4. Entradas inválidas"),
    ("harness sem isolamento do titular", H, "    raise exception '5900 FAIL 1: item fora do acervo do titular';", "    null;"),
    ("dono por parâmetro", MIG, "where i.owner_user_id = v_user", "where i.owner_user_id = coalesce(v_user, v_user)"),
    ("inferência por nome", MIG, "    where cps.pokemon_species_id = v_species\n", "    where cps.pokemon_species_id = v_species or lower(cv.id::text) like '%x%'\n"),
    ("alocado = vínculo da Pokédex", MIG, "left join public.collection_allocation ca on ca.physical_card_id = pc.id", "left join public.collection_pokedex_position_assignment ca on ca.collection_allocation_id = pc.id"),
    ("limite 500", MIG, "p_limit not between 1 and 60", "p_limit not between 1 and 500"),
    ("sem search_path", MIG, "security definer\nstable\nset search_path = ''\nas $fn$\ndeclare", "security definer\nstable\nas $fn$\ndeclare"),
    ("EXECUTE para anon", MIG, f"revoke all on function {SIG_B} from anon;", f"grant execute on function {SIG_B} to anon;"),
    ("grant de tabela", MIG, "notify pgrst", "grant select on public.card_primary_species to authenticated;\nnotify pgrst"),
    ("PRE com escrita", PRE, ") as p92_pre;", ") as p92_pre;\ndelete from public.inventory;"),
    ("harness com escrita", H, "  -- 6. Identidade fictícia", "  delete from public.collection_allocation;\n  -- 6. Identidade fictícia"),
    ("harness sem limpar identidade", H, "  perform set_config('request.jwt.claim.sub', '', true);\n  if auth.uid() is not null", "  if auth.uid() is not null"),
    ("reversão derruba tabela", RB, "drop function if exists public.get_card_variant_species(uuid);", "drop function if exists public.get_card_variant_species(uuid);\ndrop table public.card_primary_species;"),
    ("altera função vizinha", MIG, "notify pgrst", "drop function public.get_my_inventory_items(text, text, text, uuid, boolean, text, integer, integer, uuid, boolean);\nnotify pgrst"),
    ("vazamento de projeto", MIG, "Autor.......:", "URL https://qjfutqujxrbzgrtkpgkg.supabase.co\nAutor.......:"),
    # v1.2
    ("URL de outro projeto *.supabase.co", "README.md", "## 4. Arquivos", "https://abcdefghijklmnopqrst.supabase.co/rest/v1\n## 4. Arquivos"),
    ("5900 sem set transaction read only", H, "  set transaction read only;\n", ""),
    ("5900 sem conferir o modo no início", H, "  if current_setting('transaction_read_only') <> 'on' then\n    raise exception '5900 FAIL 0: transação não ficou somente leitura';\n  end if;\n", ""),
    ("5900 sem conferir o modo antes da sentinela", H, "  if current_setting('transaction_read_only') <> 'on' then\n    raise exception '5900 FAIL 8: transação deixou de ser somente leitura';\n  end if;\n", ""),
    ("5900 desliga somente leitura", H, "  -- 6. Identidade fictícia", "  perform set_config('transaction_read_only', 'off', true);\n  -- 6. Identidade fictícia"),
    ("5900 reabre como read write", H, "  -- 6. Identidade fictícia", "  set transaction read write;\n  -- 6. Identidade fictícia"),
    ("5900 com commit no meio", H, "  -- 6. Identidade fictícia", "  commit;\n  -- 6. Identidade fictícia"),
    ("5900 de volta ao modo read", "P92_VALIDATION_MANIFEST.txt", "|write", "|read"),
    ("5403 alterada (só um espaço)", MIG, "Autor.......:", "Autor......:"),
    ("sentinela sem ms", H, " ms=% %', v_items", " %', v_items"),
    ("estado da sentinela renomeado", H, "v_state := 'sem segundo titular';", "v_state := 'sem segundo';"),
    ("verificador sem checar SQLSTATE", VER, "    if sqlstate != SENTINEL_SQLSTATE:", "    if False:"),
    ("verificador aceita várias respostas", VER, "    if len(api) != 1:", "    if not api:"),
    ("README volta ao critério antigo", "README.md", "## 4. Arquivos", "Select-String -Path passo02.stderr.txt -Pattern '^ERROR:'\n## 4. Arquivos"),
    ("cabeçalho da 5900 volta a read", H, "modo WRITE no manifesto", "modo read, --read-only"),
]


def main():
    files = {p.name: p.read_text(encoding="utf-8") for p in HERE.iterdir() if p.is_file() and p.suffix in (".sql", ".txt", ".md", ".py")}
    base = checks(files)
    fails = [k for k, v in base.items() if not v]
    for k, v in base.items():
        print(("PASS " if v else "FAIL ") + k)
    mut_fail = []
    for name, target, old, new in MUTATIONS:
        if old not in files[target]:
            mut_fail.append(name + " (trecho ausente)")
            continue
        mutated = dict(files)
        mutated[target] = files[target].replace(old, new, 1)
        res = checks(mutated)
        # Manifestos acusariam qualquer mutação pelo hash; a mutação só conta se um CONTROLE a pegar.
        caught = [k for k, v in res.items() if not v and base[k] and not k.startswith("manifesto")]
        print(("MUT-PASS " if caught else "MUT-FAIL ") + name + (" ← " + caught[0] if caught else ""))
        if not caught:
            mut_fail.append(name)
    print(f"\n{len(base)} verificações, {len(MUTATIONS)} mutações, {len(fails) + len(mut_fail)} falha(s)")
    sys.exit(1 if fails or mut_fail else 0)


if __name__ == "__main__":
    main()
