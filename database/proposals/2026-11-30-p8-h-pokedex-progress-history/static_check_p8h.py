#!/usr/bin/env python3
"""Pokédex P8-H — verificação estática do pacote (RISCO ALTO, STD-005 V03–V14).

Prova FORMA e CONTROLES declarados nos arquivos: integridade e hashes, manifestos, permissões,
isolamento da identidade, janela, trava, não retroatividade, preservação do R2-F, gates somente
leitura, ausência de credenciais. Cada controle crítico tem um teste de MUTAÇÃO (V14): um controle
que não falha com a mutação não conta.

O COMPORTAMENTO no banco NÃO é simulado aqui: é provado pela validação 5899 (rodada B). Executar
nesta pasta: `python static_check_p8h.py` (o gerador é chamado em memória; nada é gravado).
"""
import hashlib
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_p8h as B  # noqa: E402

MIG, SCH, H = B.MIGRATION, B.SCHEDULE, B.HARNESS
GATES = [B.PRE, B.POST, B.POST_S, B.N1, B.N2]
MANS = ["P8H_MANIFEST.txt", "P8H_VALIDATION_MANIFEST.txt", "P8H_SCHEDULE_MANIFEST.txt", "P8H_N1_MANIFEST.txt", "P8H_N2_MANIFEST.txt"]
EXPECTED_FILES = set(B.GENERATED) | set(MANS) | {"README.md", "build_p8h.py", "static_check_p8h.py"}
EXPECTED_SRC = set(B.GENERATED)

WRITE = re.compile(r"(?i)\b(insert|update|delete|merge|truncate|alter|drop|create|grant|revoke|copy|nextval|setval|set_config|lock|vacuum|call|do|execute|refresh|reindex|cluster|comment|dblink|pg_terminate_backend|pg_cancel_backend)\b")
TABLES = ["public.pokedex_progress_capture_run", "public.pokedex_progress_snapshot",
          "public.pokedex_progress_snapshot_generation", "public.pokedex_progress_coverage"]
INTERNAL = ["internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)", "internal.capture_pokedex_progress(boolean)"]
READ = "public.get_my_pokedex_progress_history(uuid)"


def strip(sql):
    s = re.sub(r"/\*[\s\S]*?\*/", " ", sql)
    s = re.sub(r"--[^\r\n]*", " ", s)
    return re.sub(r"'(?:[^']|'')*'", "''", s)


def fn_body(mig, name):
    m = re.search(r"create function " + re.escape(name) + r"\([\s\S]*?\nreturns[\s\S]*?as \$fn\$([\s\S]*?)\$fn\$;", mig)
    return m.group(1) if m else ""


def fn_header(mig, name):
    m = re.search(r"create function " + re.escape(name) + r"\(([\s\S]*?)as \$fn\$", mig)
    return m.group(1) if m else ""


def one_header(sql):
    blocks = re.findall(r"/\*[\s\S]*?\*/", sql)
    return len(blocks) == 1 and sql.lstrip().startswith("/*") and "*/" not in blocks[0][2:-2]


def balanced(sql):
    s = strip(sql)
    tags = re.findall(r"\$[A-Za-z_]*\$", s)
    return s.count("(") == s.count(")") and len(tags) % 2 == 0


def tx_form(sql):
    s = strip(sql).strip()
    return re.search(r"(?m)^begin;\s*$", s) is not None and s.endswith("commit;") and s.count("commit;") == 1


def gate_ok(sql):
    s = strip(sql).strip()
    return bool(re.match(r"(?i)^select\b", s)) and s.count(";") == 1 and s.endswith(";") and "$" not in s and not WRITE.search(s)


def pos(text, needle):
    i = text.find(needle)
    return i if i >= 0 else 10 ** 9


def manifest_ok(files, name, steps):
    rows = [l.split("|") for l in files[name].splitlines() if l and not l.startswith("#")]
    return [(r[1].split("\\")[-1], r[3]) for r in rows] == steps and all(
        r[1].split("\\")[-1] in files and r[2] == hashlib.sha256(files[r[1].split("\\")[-1]].encode()).hexdigest() for r in rows)


def checks(f):
    R = []
    ck = lambda i, ok, d: R.append((i, bool(ok), d))
    mig, sch, har = f[MIG], f[SCH], f[H]
    w, cap, rd = fn_body(mig, "internal.capture_pokedex_progress_collection"), fn_body(mig, "internal.capture_pokedex_progress"), fn_body(mig, "public.get_my_pokedex_progress_history")
    smig = strip(mig)
    c = B.constants()

    # V03 — hashes e integridade
    ck("H1", hashlib.md5(w.encode()).hexdigest() == c["MD5_WORKER"] and hashlib.md5(cap.encode()).hexdigest() == c["MD5_CAPTURE"]
       and hashlib.md5(rd.encode()).hexdigest() == c["MD5_READ"], "corpos das três funções = md5 do gerador")
    ck("H2", all(c[k] in mig and c[k] in f[B.POST] and c[k] in f[B.RB1] for k in ("MD5_WORKER", "MD5_CAPTURE", "MD5_READ"))
       and all(c[k] in f[B.POST_S] for k in ("MD5_WORKER", "MD5_CAPTURE", "MD5_READ")),
       "md5 novos conferidos no postcheck, no POST, no POST do agendamento e na reversão")
    ck("H3", all(c[k] in mig and c[k] in f[B.PRE] for k in ("MD5_5188", "MD5_5201", "MD5_R2F_CAPTURE", "MD5_R2F_READ", "MD5_R2F_JOB")),
       "5188, 5201 e R2-F (rotina, leitura, job) conferidos no precheck e no PRE")
    ck("H4", c["MD5_P8H_JOB"] in sch and c["MD5_P8H_JOB"] in f[B.POST_S] and c["MD5_P8H_JOB"] in f[B.RB2],
       "comando do job P8-H conferido no postcheck, no POST do agendamento e na pausa")
    dep = [x.rstrip(",") for x in re.findall(r"(?m)'dependencias_md5',\s*(md5\(.*)$", "\n".join(f[g] for g in (B.PRE, B.POST, B.POST_S)))]
    ck("H5", len(dep) == 3 and len(set(dep)) == 1, "dependencias_md5 com a mesma expressão em PRE, POST e POST do agendamento")
    ck("H6", all(f[n] == B.render(n, c) for n in B.GENERATED), "arquivos executáveis = modelos de src/ renderizados (sem edição manual)")
    ck("H7", not re.search(r"__MD5_[A-Z0-9_]+__", "".join(f[n] for n in B.GENERATED)), "nenhum marcador sem valor")

    # Manifestos (executor por arquivo)
    ck("M1", manifest_ok(f, "P8H_MANIFEST.txt", [(B.PRE, "gate"), (MIG, "write"), (B.POST, "gate")]), "manifesto 5401: PRE → migration → POST, sha256 corretos")
    ck("M2", manifest_ok(f, "P8H_VALIDATION_MANIFEST.txt", [(B.POST, "gate"), (H, "write")]), "manifesto 5899: POST → harness")
    ck("M3", manifest_ok(f, "P8H_SCHEDULE_MANIFEST.txt", [(B.POST, "gate"), (SCH, "write"), (B.POST_S, "gate")]), "manifesto 5402: POST → agendamento → POST")
    ck("M4", manifest_ok(f, "P8H_N1_MANIFEST.txt", [(B.N1, "gate")]) and manifest_ok(f, "P8H_N2_MANIFEST.txt", [(B.N2, "gate")]), "manifestos N1/N2 só leitura")

    # V11 — forma
    ck("F1", all(one_header(f[n]) and balanced(f[n]) and tx_form(f[n]) for n in (MIG, SCH, B.RB1, B.RB2)),
       "migrations e reversões: um cabeçalho, sem */ interno, begin; … commit;, $tags$ e parênteses balanceados")
    sh = strip(har).strip()
    ck("F2", one_header(har) and balanced(har) and sh.startswith("set transaction isolation level repeatable read;")
       and not re.search(r"(?im)^\s*(begin|commit|rollback|end)\s*;\s*$", re.sub(r"do \$\$[\s\S]*?\$\$;", "", sh)),
       "harness: transação implícita (sem BEGIN/COMMIT/ROLLBACK), repeatable read primeiro")
    last = re.findall(r"do \$\$([\s\S]*?)\$\$;", har)[-1]
    ck("F3", "errcode = 'P8HOK'" in last and "'5899 PASS '" in last and har.count("P8HOK") == 1 + har.count("P8HOK", 0, har.find("*/")),
       "harness termina na sentinela P8HOK (única saída PASS)")
    ck("F4", all(re.search(r"raise exception '5899 FAIL \d+[a-z]?:", b) or "P8HOK" in b for b in re.findall(r"do \$\$([\s\S]*?)\$\$;", har)),
       "cada bloco do harness falha com '5899 FAIL n' próprio")
    scen = {str(i) for i in range(1, 16)}
    ck("F5", scen <= set(re.findall(r"'5899 FAIL (\d+)", har)), "harness cobre os cenários 1–15")

    # V12 — gates somente leitura
    ck("G1", all(gate_ok(f[g]) for g in GATES), "PRE/POST/N1/N2: um SELECT, sem escrita nem $ fora de literais")
    ck("G2", all("'executor'" in f[g] for g in GATES), "todo gate devolve o executor")

    # V13 — sem destino, URL, chave ou token
    blob = "".join(f.values())
    ck("V13", not re.search(r"(?i)(https?://|supabase\.co|qjfutq|eyJ[A-Za-z0-9_-]{10,}|sk_(live|test)_|service_role_key|password\s*=)", blob),
       "sem referência a projeto, URL, chave ou token")

    # V05 — segurança das funções e tabelas
    for n in ("internal.capture_pokedex_progress_collection", "internal.capture_pokedex_progress", "public.get_my_pokedex_progress_history"):
        hd = fn_header(mig, n)
        ck("S1:" + n.split(".")[-1], "security definer" in hd and "set search_path = ''" in hd, f"{n}: SECURITY DEFINER e search_path vazio")
    ck("S2", "stable" in fn_header(mig, "public.get_my_pokedex_progress_history") and not WRITE.search(re.sub(r"(?i)\b(revoke|grant)\b", "", strip(rd)).replace("set_config", "")),
       "leitura STABLE e sem escrita")
    ck("S3", all(f"revoke all on function {x} from public, anon, authenticated, service_role;" in mig for x in INTERNAL),
       "rotinas internas sem EXECUTE para nenhum papel cliente")
    grants = re.findall(r"(?i)\bgrant\b[^;]*;", smig)
    ck("S4", grants == [f"grant execute on function {READ} to authenticated;"] and f"revoke all on function {READ} from public, anon, service_role;" in mig,
       "único GRANT: EXECUTE da leitura para authenticated (PUBLIC, anon e service_role revogados)")
    ck("S5", all(f"revoke all on table {t:<41}".rstrip() in re.sub(r"\s+", " ", mig).replace(f"revoke all on table {t} from", f"revoke all on table {t} from")
                 or f"revoke all on table {t}" in mig for t in TABLES)
       and all(re.search(r"revoke all on table " + re.escape(t) + r"\s+from public, anon, authenticated, service_role;", mig) for t in TABLES)
       and all(re.search(r"alter table " + re.escape(t) + r"\s+enable row level security;", mig) for t in TABLES),
       "quatro tabelas com RLS e todos os privilégios de cliente revogados")
    ck("S6", not re.search(r"(?i)\bcreate\s+policy\b", smig) and not re.search(r"(?i)\bcreate\s+(constraint\s+)?trigger\b", smig + strip(sch)),
       "nenhuma política e nenhum gatilho")
    ck("S7", not re.search(r"(?i)\b(alter|drop|insert\s+into|update|delete\s+from|truncate)\s+(table\s+)?(public\.)?collection_completion_", smig + strip(sch) + strip(f[B.RB1]) + strip(f[B.RB2]))
       and "unschedule('collection-completion-daily-capture')" not in blob.replace(" ", ""),
       "R2-F intocado: nenhum DDL/DML nas tabelas do R2-F nem remoção do job dele")
    ck("S8", "cron.schedule(" not in mig and re.search(r"cron\.schedule\(\s*'pokedex-progress-daily-capture',\s*'10 3 \* \* \*',", sch) is not None,
       "agendamento só na 5402, às 03h10 UTC, com nome próprio")

    # Identidade, janela, trava, não retroatividade, coerência
    sw = strip(w)
    i_guard, i_set = pos(sw, "message = ''"), pos(w, "set_config('request.jwt.claim.sub', v_owner::text, true)")
    i_check = pos(w, "if (select auth.uid()) is distinct from v_owner then")
    i_clear = pos(w, "perform set_config('request.jwt.claims', '', true);\n  perform set_config('request.jwt.claim.sub', '', true);")
    i_ins = min(pos(w, "insert into"), pos(w, "update public."))
    ck("I1", pos(w, "P8H_NOT_POKEDEX") < i_set < i_check < pos(w, "collection_completion_summary(") and i_guard < i_set,
       "identidade só depois das recusas e conferida (auth.uid() = titular) antes da 5188")
    ck("I2", pos(w, "get_my_pokedex_generation_options(") < i_clear < i_ins and w.count("set_config(") == 4,
       "identidade limpa logo depois das leituras canônicas e antes de qualquer escrita; nenhum outro set_config")
    ck("I3", re.search(r"begin\s+v_outcome := internal\.capture_pokedex_progress_collection\([\s\S]*?\);\s+exception when others then", cap) is not None,
       "rotina chama cada coleção dentro de bloco com EXCEPTION (subtransação desfaz identidade e escrita)")
    ck("I4", cap.count("time '03:00'") == 2 and "v_now_local::date <> v_day + 1" in cap, "janela até 03h00 conferida no início e por coleção")
    ck("I5", "pg_try_advisory_xact_lock(hashtext('mmkyu.p8h.pokedex_progress_capture'))" in cap and "mmkyu.r2f" not in cap,
       "trava consultiva própria (não compartilhada com o R2-F)")
    ck("I6", "P8H_FUTURE_DAY" in w and "p_day > v_today - 1" in w and "P8H_RETROACTIVE_DAY" in w and "k.covered_to >= p_day" in w
       and "l.reference_day >= p_day" in w and pos(w, "return 'skipped'") < pos(w, "P8H_RETROACTIVE_DAY"),
       "nunca futuro nem retroativo (nem em lacuna); idempotente no mesmo dia")
    ck("I7", "v_sel_total <> v_s_total" in w and "v_sel_conq <> v_s_sat" in w and "v_distinct <> v_n" in w and "P8H_GENERATION_MISMATCH" in w,
       "soma das gerações selecionadas = totais da 5188, senão falha (sem fotografia)")
    ck("I8", "v_last_gen                 is distinct from v_gen" in w and "v_last.rule_fingerprint    is distinct from v_fp" in w
       and "v_last.lifecycle_status    is distinct from v_life" in w and "v_opens or not v_has_last" in w,
       "fotografia nova ao abrir cobertura ou em qualquer mudança (totais, vetor, situação, versão da regra)")
    ck("I9", "md5(p.prosrc)" in w and "collection_completion_summary(uuid)" in w and "get_my_pokedex_generation_options(uuid)" in w,
       "versão da regra = md5 dos corpos de 5188 e 5201 lidos do catálogo")
    ck("I10", "c.owner_user_id = v_uid" in rd and "completion_policy = 'REFERENCE_POSITION'" in rd and "'COLLECTION_NOT_FOUND' using errcode = 'P0002'" in rd
       and "errcode = '28000'" in rd, "leitura só do titular e só de coleção Pokédex; resposta neutra P0002")
    ck("I11", "on delete cascade" in mig.split("create table public.pokedex_progress_snapshot (")[1].split(");")[0]
       and "on delete cascade" in mig.split("create table public.pokedex_progress_coverage (")[1].split(");")[0]
       and "on delete cascade" in mig.split("create table public.pokedex_progress_snapshot_generation (")[1].split(");")[0],
       "exclusão da coleção leva o histórico (nada órfão)")
    ck("I12", "constraint pk_pokedex_progress_snapshot primary key (collection_id, reference_day)" in mig,
       "uma fotografia por coleção e dia (chave)")

    # B1 (auditoria) — identidade simulada no harness: as DUAS configurações sempre juntas e conferidas
    hl = [l.strip() for l in har.splitlines() if l.strip()]
    claims_idx = [i for i, l in enumerate(hl) if "set_config('request.jwt.claims'" in l]
    ck("ID1", claims_idx and all("set_config('request.jwt.claim.sub'" in hl[i - 1] or "set_config('request.jwt.claim.sub'" in hl[i + 1] for i in claims_idx),
       "5899: toda gravação de request.jwt.claims vem junto da de request.jwt.claim.sub (gravar e limpar)")
    def asserted(i):
        m = re.search(r"json_build_object\('sub', (v_\w+)", hl[i])
        window = " ".join(hl[i + 1:i + 3])
        if m:
            return f"auth.uid()) is distinct from {m.group(1)} then" in window
        if "'', true)" in hl[i] or "'', true)" in hl[i + 1]:
            return "auth.uid()) is not null then" in " ".join(hl[i + 1:i + 4]) or "if e <> '42501'" in " ".join(hl[i + 1:i + 6])
        return "auth.uid()) is not null then" in window or "set local role anon" in window
    simulated = [i for i in claims_idx if "p8h-falha-simulada" not in " ".join(hl[i:i + 3])]
    ck("ID2", simulated and all(asserted(i) for i in simulated),
       "5899: cada identidade simulada é conferida por auth.uid() logo depois (titular/estranho/membro = esperado; limpa = nula)")

    # B2 (auditoria) — N1/N2 exigem execução bem-sucedida do job ligada à captura
    for n, keys in ((B.N1, ("cron_sucesso", "captura_ligada_ao_cron", "sem_captura_fora_do_job", "sem_tentativa_repetida", "job_conforme")),
                    (B.N2, ("job_sem_falha", "job_conforme_em_todas", "uma_execucao_job_por_dia", "cada_dia_ligado_ao_job", "cada_job_com_uma_captura", "sem_captura_fora_do_job", "dois_fechamentos_pelo_job"))):
        t = f[n]
        ck("CR:" + n.split("_")[1], all(f"'{k}'" in t for k in keys)
           and t.count("d.status = 'succeeded'") >= 2 and "r.started_at between d.start_time and d.end_time" in t
           and t.count("j.jobname = 'pokedex-progress-daily-capture'") >= 4 and c["MD5_P8H_JOB"] in t,
           f"{n}: fechamento ligado a execução bem-sucedida do job (comando, papel, janela) e nenhuma captura fora do job")
    def line(t, k):
        m = re.search(r"(?m)^\s*'" + k + r"',.*$", t)
        return m.group(0) if m else ""
    LINK = "r.started_at between d.start_time and d.end_time"
    ck("CR:link", all(x in line(f[B.N1], "cron_sucesso") for x in ("d.status = 'succeeded'", "md5(d.command)", "time '03:00'"))
       and all(x in line(f[B.N1], "captura_ligada_ao_cron") for x in ("d.status = 'succeeded'", LINK, "r.reference_day + 1"))
       and all(x in line(f[B.N2], "cada_dia_ligado_ao_job") for x in ("d.status = 'succeeded'", LINK, "r.reference_day + 1", "<> 1"))
       and all(x in line(f[B.N2], "cada_job_com_uma_captura") for x in ("d.status = 'succeeded'", LINK, "<> 1"))
       and "d.status = 'failed'" in line(f[B.N2], "job_sem_falha"),
       "N1/N2: cada controle de ligação tem sucesso do job, intervalo da execução e dia de referência no próprio critério")
    ck("CR:keep", all(f"'{k}'" in f[B.N1] for k in ("execucao_valida", "dentro_da_janela", "balanco", "sem_falha", "uma_fotografia_inicial", "cobertura_de_um_dia", "vetor_coerente", "r2f_job_intacto"))
       and all(f"'{k}'" in f[B.N2] for k in ("ultimo_dia_coberto", "um_fechamento_por_dia", "execucoes_validas", "sem_falha", "vetor_coerente", "nenhuma_fotografia_orfa", "r2f_job_intacto")),
       "N1/N2: verificações anteriores de cobertura, integridade e R2-F preservadas")

    # Reversões
    rb1 = f[B.RB1]
    ck("R1", re.search(r"raise exception 'PRECHECK R5401: há histórico gravado", rb1) is not None and "exists (select 1 from public.pokedex_progress_snapshot)" in rb1
       and "capture_pokedex_progress%" in rb1 and pos(rb1, "há histórico gravado") < pos(rb1, "drop table"),
       "reversão da 5401 recusa com histórico ou com agendamento ativo")
    ck("R2", "cron.unschedule('pokedex-progress-daily-capture')" in f[B.RB2] and "drop " not in strip(f[B.RB2]).lower(),
       "pausa (R5402) só remove o job; preserva o histórico")
    return R


def load():
    _, out = B.build()
    return out


def disk_matches(out):
    names = {p.name for p in HERE.iterdir() if p.is_file()}
    src = {p.name for p in (HERE / "src").iterdir() if p.is_file()}
    same = all((HERE / n).read_text(encoding="utf-8") == t for n, t in out.items())
    return names == EXPECTED_FILES, src == EXPECTED_SRC, same


MUTATIONS = [
    ("S1:capture_pokedex_progress_collection", MIG, "returns text\nlanguage plpgsql\nsecurity definer", "returns text\nlanguage plpgsql\nsecurity invoker"),
    ("S3", MIG, "revoke all on function internal.capture_pokedex_progress(boolean) from public, anon, authenticated, service_role;", "revoke all on function internal.capture_pokedex_progress(boolean) from public, anon;"),
    ("S4", MIG, "grant execute on function public.get_my_pokedex_progress_history(uuid) to authenticated;", "grant execute on function public.get_my_pokedex_progress_history(uuid) to authenticated, anon;"),
    ("S5", MIG, "revoke all on table public.pokedex_progress_snapshot            from public, anon, authenticated, service_role;", "revoke all on table public.pokedex_progress_snapshot            from public, anon;"),
    ("S6", MIG, "-- 2. Fechamento de UMA", "create policy p on public.pokedex_progress_snapshot for select using (true);\n-- 2. Fechamento de UMA"),
    ("S7", SCH, "select cron.schedule(", "select cron.unschedule('collection-completion-daily-capture');\nselect cron.schedule("),
    ("H2", B.POST, "<MD5_WORKER>", "00000000000000000000000000000000"),
    ("I1", MIG, "  if (select auth.uid()) is distinct from v_owner then\n    raise exception using errcode = 'P0001', message = 'P8H_IDENTITY_MISMATCH';\n  end if;\n", ""),
    ("I2", MIG, "  perform set_config('request.jwt.claims', '', true);\n  perform set_config('request.jwt.claim.sub', '', true);\n\n  if v_s_policy", "\n  if v_s_policy"),
    ("I3", MIG, "    begin\n      v_outcome := internal.capture_pokedex_progress_collection(c.id, v_day, v_run, not p_dry_run);\n    exception when others then", "    v_outcome := internal.capture_pokedex_progress_collection(c.id, v_day, v_run, not p_dry_run);\n    begin\n    exception when others then"),
    ("I4", MIG, "    if v_local::time >= time '03:00' then", "    if false then"),
    ("I5", MIG, "hashtext('mmkyu.p8h.pokedex_progress_capture')", "hashtext('mmkyu.r2f.collection_completion_capture')"),
    ("I6", MIG, "  if p_day > v_today - 1 then", "  if p_day > v_today + 1 then"),
    ("I6", MIG, "               where k.collection_id = p_collection_id and k.covered_to >= p_day)", "               where k.collection_id = p_collection_id and k.covered_to > p_day + 10)"),
    ("I7", MIG, "     or v_sel_total <> v_s_total or v_sel_conq <> v_s_sat then", "     then"),
    ("I8", MIG, "     or v_last_gen                 is distinct from v_gen then", "     then"),
    ("I10", MIG, "    and c.owner_user_id = v_uid\n", "\n"),
    ("I11", MIG, "  collection_id       uuid        not null references public.collection(id) on update restrict on delete cascade,\n  reference_day       date        not null,\n  captured_at", "  collection_id       uuid        not null references public.collection(id) on update restrict on delete restrict,\n  reference_day       date        not null,\n  captured_at"),
    ("G1", B.PRE, "'executor',                 current_user,", "'executor',                 current_user, 'x', (select count(*) from (delete from public.collection returning 1) d),"),
    ("V13", B.README if hasattr(B, "README") else MIG, "-- 2. Fechamento de UMA", "-- https://exemplo.invalido/chave\n-- 2. Fechamento de UMA"),
    ("F3", H, "raise exception using errcode = 'P8HOK'", "raise notice using errcode = 'P8HOK0'"),
    ("F2", H, "set transaction isolation level repeatable read;\n", "begin;\nset transaction isolation level repeatable read;\n"),
    ("R1", B.RB1, "    raise exception 'PRECHECK R5401: há histórico gravado", "    raise notice 'PRECHECK R5401: há histórico gravado"),
    ("S8", SCH, "'10 3 * * *'", "'*/5 * * * *'"),
    ("F1", MIG, "\ncommit;\n", "\n"),
    ("ID1", H, "  perform set_config('request.jwt.claim.sub', v_owner::text, true);\n  perform set_config('request.jwt.claims', json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);\n  if (select auth.uid()) is distinct from v_owner then\n    raise exception '5899 FAIL 8e", "  perform set_config('request.jwt.claims', json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);\n  if (select auth.uid()) is distinct from v_owner then\n    raise exception '5899 FAIL 8e"),
    ("ID1", H, "  perform set_config('request.jwt.claims', '', true);\n  perform set_config('request.jwt.claim.sub', '', true);\n  if (select auth.uid()) is not null then\n    raise exception '5899 FAIL 10g", "  perform set_config('request.jwt.claims', '', true);\n  if (select auth.uid()) is not null then\n    raise exception '5899 FAIL 10g"),
    ("ID2", H, "  if (select auth.uid()) is distinct from v_owner then\n    raise exception '5899 FAIL 3i: identidade simulada do titular não vale para auth.uid()';\n  end if;\n", ""),
    ("ID2", H, "  if (select auth.uid()) is distinct from v_stranger then\n    raise exception '5899 FAIL 14o: identidade simulada não vale para auth.uid()';\n  end if;\n", ""),
    ("CR:N1", B.N1, "d.status = 'succeeded' and d.username = current_user", "d.username = current_user"),
    ("CR:N1", B.N1, "  'sem_captura_fora_do_job',", "  'x_removido',"),
    ("CR:link", B.N2, "r.started_at between d.start_time and d.end_time and (d.start_time", "r.reference_day is not null and (d.start_time"),
    ("CR:link", B.N1, "where r.status = 'COMPLETED' and d.status = 'succeeded' and r.reference_day", "where r.status = 'COMPLETED' and r.reference_day"),
    ("CR:keep", B.N2, "  'nenhuma_fotografia_orfa',", "  'removida',"),
    ("H5", B.POST_S, "coalesce((select md5(j.command) || j.schedule", "coalesce((select md5(j.command) || j.jobname"),
    ("I12", MIG, "constraint pk_pokedex_progress_snapshot primary key (collection_id, reference_day)", "constraint pk_pokedex_progress_snapshot primary key (collection_id, reference_day, captured_at)"),
]


def run_mutations(base):
    results = []
    for cid, name, old, new in MUTATIONS:
        f = dict(base)
        if old.startswith("<MD5_"):
            old = B.constants()[old[1:-1]]
        if old not in f[name]:
            results.append((cid, False, f"mutação inaplicável ({name})"))
            continue
        f[name] = f[name].replace(old, new, 1)
        # Mutações em executáveis renderizados: o controle H6 (modelos = executáveis) também pegaria;
        # para provar o controle ESPECÍFICO, a mutação é aplicada como se viesse do modelo.
        orig_render = B.render
        B.render = lambda n, c, _f=f: _f[n] if n in B.GENERATED else orig_render(n, c)
        try:
            r = {i: ok for i, ok, _ in checks(f)}
        finally:
            B.render = orig_render
        results.append((cid, r.get(cid) is False, f"{name}: {old[:48]!r}…"))
    return results


def main():
    out = load()
    files_ok, src_ok, same = disk_matches(out)
    base = dict(out)
    R = checks(base)
    R = [("D1", files_ok, "conjunto de arquivos do pacote = o esperado"), ("D2", src_ok, "src/ contém só os modelos"),
         ("D3", same, "arquivos em disco = saída do gerador")] + R
    M = run_mutations(base)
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
