#!/usr/bin/env python3
"""F1-A1 — verificação estática do pacote (STD-005 V03/V05/V09–V14), com testes de mutação.

Executar nesta pasta: `python static_check_f1a1.py`. Saída 0 = todas as verificações e mutações PASS.
Não conecta a banco nenhum.
"""
import re
import sys
from pathlib import Path

import build_f1a1 as B

HERE = Path(__file__).resolve().parent
MIG, SCH, VAL = B.MIG, B.SCH, B.VAL
WRITE_FILES = [B.MIG, B.SCH, B.VAL, B.ETAPA2, B.DRY, B.ACT, B.DEACT, B.PURGE, B.RB5, B.RB6, B.CONTAIN, B.RESUME, B.TREG, B.TCLEAN, B.TUNREG]
GATE_FILES = [B.PRE, B.POST, B.POST_S, B.GSTATE, B.TSTATE, B.G3CH]
READ_HARNESS = [B.H1, B.H2, B.H4]
F1_TABLES = ["f1_settings", "f1_capture_run", "f1_competence", "f1_variant_reference", "f1_physical_card_exit",
             "f1_inventory_check", "f1_history_floor"]
WRITE_WORDS = r"\b(insert|update|delete|truncate|create|drop|alter|grant|revoke|merge|copy|call|do)\b"


def strip_literals(sql):
    sql = re.sub(r"/\*[\s\S]*?\*/", " ", sql)
    sql = re.sub(r"--[^\n]*", " ", sql)
    sql = re.sub(r"\$(\w*)\$[\s\S]*?\$\1\$", " ", sql)
    return re.sub(r"'(?:[^']|'')*'", "''", sql)


def header_ok(sql):
    m = re.match(r"\s*/\*([\s\S]*?)\*/", sql)
    return bool(m) and "/*" not in m.group(1)


def balanced(sql):
    s = strip_literals(sql)
    return s.count("(") == s.count(")") and len(re.findall(r"\$(\w*)\$", sql)) % 2 == 0 and sql.count("'") % 2 == 0


def tx_ok(sql):
    if "*/" not in sql:
        return False
    body = sql[sql.index("*/") + 2:].strip()
    return body.startswith("begin") and (body.endswith("commit;") or body.endswith("rollback;"))


def gate_ok(sql):
    if "*/" not in sql:
        return False
    s = strip_literals(sql[sql.index("*/") + 2:])
    return s.strip().lower().startswith("select") and s.count(";") == 1 and not re.search(WRITE_WORDS, s, re.I)


def norm(s):
    return re.sub(r"\s+", " ", s).strip()


def checks(f):
    R = []
    add = lambda i, ok, d: R.append((i, bool(ok), d))
    mig, sch = f[MIG], f[SCH]
    c = B.constants()
    for n in WRITE_FILES:
        add(f"V11:{n}", header_ok(f[n]) and balanced(f[n]) and tx_ok(f[n]), "cabeçalho único, balanceado, begin…commit/rollback")
    for n in GATE_FILES:
        add(f"V12:{n}", header_ok(f[n]) and gate_ok(f[n]), "um SELECT, sem escrita")
    for n in READ_HARNESS:
        add(f"V12:{n}", f[n].split("*/", 1)[1].lstrip().startswith("begin read only;") and not re.search(WRITE_WORDS, strip_literals(f[n].split("begin read only;", 1)[1]).replace("commit;", ""), re.I),
            "transação somente leitura, sem escrita")
    allt = "\n".join(f.values())
    add("V13", not re.search(r"https?://|supabase\.co|sb_secret|eyJ[A-Za-z0-9]{10,}|qjfutqujxrbzgrtkpgkg", allt), "sem URL, projeto, chave ou token")
    add("V03:md5", all(("__MD5_" not in t and "__F1_" not in t) for t in f.values())
        and all(c[k] in f[MIG] for k in c if k.startswith("MD5_FN_")) and c["MD5_3989"] in f[B.PRE], "marcadores resolvidos; corpos e canônicos fixados")
    fns = re.findall(r"create function (internal\.f1_\w+)\(([\s\S]*?)\nas \$fn\$", mig)
    add("S1", len(fns) == 10 and all("security definer" in h and "set search_path = ''" in h for _, h in fns), "10 funções SECURITY DEFINER com search_path vazio")
    add("S2", all(re.search(r"revoke all on function " + re.escape(n) + r"\([^)]*\) from public, anon, authenticated, service_role;", mig) for n, _ in fns),
        "toda função revogada de PUBLIC, anon, authenticated, service_role")
    add("S3", not re.search(r"\bgrant\b", strip_literals(mig), re.I) and "create policy" not in mig.lower(), "nenhum GRANT e nenhuma política na 5405")
    add("S4", all(re.search(r"revoke all on table internal\." + t + r"\s+from public, anon, authenticated, service_role;", mig) and re.search(r"alter table internal\." + t + r"\s+enable row level security;", mig) for t in F1_TABLES),
        "7 tabelas com RLS e sem privilégio de cliente")
    add("S5", "revoke truncate on table public.physical_card from service_role;" in mig, "TRUNCATE retirado de service_role")
    add("S6", "after delete on public.physical_card\n  referencing old table as f1_old\n  for each statement execute function internal.f1_record_physical_card_exit();" in mig
        and "before update of id, card_variant_id, language_id, inventory_id, created_at on public.physical_card" in mig
        and "before truncate on public.physical_card" in mig, "gatilhos de saída, identidade e TRUNCATE")
    add("S7", "active := false" in sch and "md5(j.command) = '" + c["MD5_JOB"] + "'" in sch and "not j.active" in sch, "job nasce desativado e conferido")
    add("S8", "lock table public.physical_card in share row exclusive mode nowait;" in mig
        and 0 <= mig.find("lock table public.physical_card") < mig.find("insert into internal.f1_settings"), "trava antes do instante de ativação")
    body = B.function_selection()
    add("T1", norm(body) in norm(mig), "corpo de f1_reference_at = modelo renderizado")
    tpl = B.read(B.SRC / B.TPL)
    add("T2", "<= {AT}" not in tpl and tpl.count("< {AT}") == 6, "filtro de conhecimento estrito (created_at < instante) nos 6 pontos")
    h2_core = norm(B.render_template(lambda t: "w1_" + t, "w1_card_variant", "timestamptz '2026-11-24 03:00Z'", "r1C_"))
    add("T3", h2_core in norm(f[B.H2]) and norm(B.render_template(lambda t: "public." + t, "(SELECT x.id FROM public.card_variant x)", "'infinity'::timestamptz")) in norm(f[B.H1]),
        "H1 e H2 usam o mesmo modelo da função")
    cap = B.body_of(mig, "f1_capture")
    a, b = cap.find("v_open := internal.f1_open_transactions(v_cutoff);"), cap.find("values (v_day, v_cutoff, 'RUNNING', 0)")
    add("T4", 0 <= a < b, "barreira antes de qualquer gravação de captura")
    add("T5", all(k in cap for k in ["'F1_PARITY_DIVERGENCE'", "'F1_UNEXPLAINED_CHANGE'", "'F1_CATALOG_MISMATCH'", "'F1_CAPTURE_UNSTABLE'"]), "falhas impedem publicação")
    add("T6", "    when others then" in cap and cap.count("set_config('request.jwt.claims', '', true)") >= 2, "subtransação e identidade limpa")
    add("T7", "time '00:15'" in cap and "time '03:00'" in cap and "'America/Sao_Paulo'" in cap and "pg_try_advisory_xact_lock" in cap, "janela, fuso e trava")
    add("T8", "'GAP'" in cap and "'ALREADY_CAPTURED'" in cap and "'BLOCKED_OPEN_TX'" in cap, "lacuna, idempotência e bloqueio explícitos")
    blocks = {t: (re.search(r"create table internal\." + t + r" \(([\s\S]*?)\n\);", mig) or re.search("(x)", "x")).group(1) for t in ["f1_physical_card_exit", "f1_inventory_check", "f1_history_floor"]}
    add("P1", all("references public.inventory(id) on update restrict on delete cascade" in b for b in blocks.values()), "dados pessoais eliminados com o inventário")
    ref = re.search(r"create table internal\.f1_variant_reference \(([\s\S]*?)\n\);", mig).group(1)
    add("P2", not re.search(r"\b(inventory_id|owner_user_id|user_id|physical_card_id)\b", ref), "referência compartilhada sem vínculo pessoal")
    add("P3", "'F1_PURGE_INCOMPLETE'" in B.body_of(mig, "f1_purge_inventory_history") and "f1_history_floor" in B.body_of(mig, "f1_purge_inventory_history"), "eliminação com marco e conferência")
    add("R1", "há histórico gravado — reversão recusada" in f[B.RB5] and "grant truncate on table public.physical_card to service_role;" in f[B.RB5], "reversão proporcional e restauração do TRUNCATE")
    add("H1", "rollback;" in f[VAL] and "errcode = 'F1OK0'" in f[VAL] and "F1 5901 BLOCKED" in f[VAL], "5901 sempre desfeita e bloqueada sem TEST")
    add("S9", "v1_13" not in strip_literals(mig) and "v1_13" not in mig.split("*/", 1)[1] and "v1_13" not in sch, "5405/5406 não dependem da barreira 5389")
    add("S10", not any(re.search(r"'(barreira|identidades_teste)'\s*,", f[n]) for n in GATE_FILES), "gates sem chaves reservadas da barreira (V02 não aplicável, declarado)")
    add("T9", "when query_canceled then" in cap and "'F1_CANCELED'" in cap, "cancelamento por tempo registrado")
    add("T10", "'F1_GUARDS_DISABLED'" in cap and "t.tgenabled = 'O') <> 3" in cap, "captura recusa com guardas desligadas")
    add("T11", "((k2.competence_day + 1)::timestamp) at time zone 'America/Sao_Paulo') >= v_act" in cap, "reconferência não atravessa reinício do histórico")
    add("G1", "  where b.note = 'F1-A1 G-TEST';" in f[VAL] and "<<TEST_USER_ID>>" in f[B.TREG] and "'F1-A1 G-TEST'" in f[B.TCLEAN] and "update internal.f1_settings set activated_at = clock_timestamp()" in f[B.RESUME],
        "TEST restrito à identidade do pacote; retomada reinicia o histórico")
    dry = f[B.DRY].split("*/", 1)[1]
    add("G3", "begin transaction isolation level read committed read only;" in dry and "set local statement_timeout = '8min';" in dry
        and "pg_stat_xact_user_tables" in dry and "and ms < 360000\n" in dry and "errcode = 'F1G3K'" in dry and dry.rstrip().endswith("rollback;")
        and not re.search(r"\b(insert|update|delete|create|drop|alter|grant|revoke|truncate|cron)\b", strip_literals(dry), re.I)
        and "set local statement_timeout = '10min';" in f[B.ETAPA2] and "'competencia_apos_ativacao'" in f[B.G3CH],
        "Gate 3: DRY_RUN em transação READ ONLY, limite local, 6 min, sentinela; Gate 4 com limite local de 10 min")
    add("M1", all(len(re.findall(r"\|", l)) == 3 for n in f if n.endswith("MANIFEST.txt") for l in f[n].splitlines()[1:]), "manifestos passo|arquivo|sha256|modo")
    return R


MUTATIONS = [
    ("S1", MIG, "returns jsonb\nlanguage plpgsql\nsecurity definer\nset search_path = ''\nas $fn$\ndeclare\n  v_start", "returns jsonb\nlanguage plpgsql\nsecurity invoker\nset search_path = ''\nas $fn$\ndeclare\n  v_start"),
    ("S2", MIG, "revoke all on function internal.f1_capture(text) from public, anon, authenticated, service_role;", "revoke all on function internal.f1_capture(text) from public, anon;"),
    ("S3", MIG, "-- 6. Eliminação", "grant select on internal.f1_variant_reference to authenticated;\n-- 6. Eliminação"),
    ("S4", MIG, "revoke all on table internal.f1_physical_card_exit from public, anon, authenticated, service_role;", "revoke all on table internal.f1_physical_card_exit from public;"),
    ("S5", MIG, "revoke truncate on table public.physical_card from service_role;", ""),
    ("S6", MIG, "  for each statement execute function internal.f1_record_physical_card_exit();", "  for each statement execute function internal.f1_refuse_truncate();\n-- for each statement"),
    ("S7", SCH, "active := false", "active := true"),
    ("S8", MIG, "lock table public.physical_card in share row exclusive mode nowait;\n", ""),
    ("T4", MIG, "  v_open := internal.f1_open_transactions(v_cutoff);", "  v_open := 0;"),
    ("T5", MIG, "      raise exception using errcode = 'P0001', message = 'F1_PARITY_DIVERGENCE';", "      null;"),
    ("T7", MIG, "    if v_local::time < time '00:15' then", "    if v_local::time < time '00:00' then"),
    ("P1", MIG, "  inventory_id     uuid        not null references public.inventory(id) on update restrict on delete cascade,\n  card_variant_id  uuid        not null,\n  language_id      uuid        not null,\n  entered_at",
     "  inventory_id     uuid        not null references public.inventory(id) on update restrict on delete restrict,\n  card_variant_id  uuid        not null,\n  language_id      uuid        not null,\n  entered_at"),
    ("P2", MIG, "  card_id                    uuid          not null,\n  has_pricing", "  card_id                    uuid          not null,\n  inventory_id               uuid          null,\n  has_pricing"),
    ("R1", B.RB5, "grant truncate on table public.physical_card to service_role;", ""),
    ("H1", VAL, "\nrollback;", "\ncommit;"),
    ("V11:" + MIG, MIG, "\ncommit;\n", "\n"),
    ("V12:" + B.PRE, B.PRE, "'executor',                 current_user,", "'executor',                 current_user, 'x', (select count(*) from (delete from public.physical_card returning 1) d),"),
    ("V12:" + B.H2, B.H2, "begin read only;", "begin;"),
    ("V13", B.PRE, "'executor',", "'https://x.supabase.co', 'executor',"),
    ("G3", B.DRY, "begin transaction isolation level read committed read only;", "begin;"),
    ("G3", B.DRY, "        and ms < 360000\n", "        and ms < 3600000\n"),
    ("G3", B.ETAPA2, "set local statement_timeout = '10min';\n", ""),
    ("S10", B.PRE, "'barreira_5389_modo',", "'barreira',"),
    ("T9", MIG, "    when query_canceled then", "    when division_by_zero then"),
    ("T10", MIG, "        and t.tgenabled = 'O') <> 3 then", "        and t.tgenabled = 'O') < 0 then"),
    ("T11", MIG, "                        and (((k2.competence_day + 1)::timestamp) at time zone 'America/Sao_Paulo') >= v_act\n", ""),
    ("G1", VAL, "  where b.note = 'F1-A1 G-TEST';", "  ;"),
]


def run_mutations(base):
    out = []
    for cid, name, old, new in MUTATIONS:
        f = dict(base)
        if old not in f[name]:
            out.append((cid, False, f"mutação inaplicável em {name}"))
            continue
        f[name] = f[name].replace(old, new, 1)
        r = {i: ok for i, ok, _ in checks(f)}
        out.append((cid, r.get(cid) is False, f"{name}: {old[:50]!r}"))
    return out


def main():
    out, _ = B.build()
    disk = {n: (HERE / n).read_text(encoding="utf-8") for n in out}
    expected_files = set(out) | {"build_f1a1.py", "static_check_f1a1.py", "README.md", "F1A1_H3_CONCURRENCY.md", "F1A1_RELEASE_PROTOCOL.md", "src", "__pycache__"}
    present = {p.name for p in HERE.iterdir()}
    R = [("D1", present == expected_files, f"arquivos do pacote = esperado ({sorted(present ^ expected_files)})"),
         ("D2", disk == out, "arquivos em disco = saída do gerador (determinístico)")] + checks(out)
    M = run_mutations(out)
    fails = 0
    for i, ok, d in R:
        print(f"{'PASS' if ok else 'FAIL'}  {i:<44} {d}")
        fails += not ok
    print()
    for i, ok, d in M:
        print(f"{'MUT-PASS' if ok else 'MUT-FAIL'}  {i:<40} {d}")
        fails += not ok
    print(f"\n{len(R)} verificações, {len(M)} mutações, {fails} falha(s)")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
