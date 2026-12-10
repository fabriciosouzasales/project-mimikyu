"""CI-04a-A01 — verificação estática da 5422, do harness 5909, dos gates, do rollback e dos manifestos, com testes de
mutação dos controles críticos (cada mutação PRECISA ser detectada). Não conecta a banco algum.

Executar de qualquer pasta, sem dependência externa (só a biblioteca padrão do Python >= 3.8):
    python -B static_check_ci04a.py
Funciona no repositório e numa extração isolada do pacote (OPS-01): a moldura do 5905 vem de vendor/, com sha256
fixado. Se o original do repositório estiver presente, ele também precisa ter o mesmo sha256.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_ci04a as B  # noqa: E402

FAILS: list[str] = []
WRAPPERS = ["get_my_wishlist_opportunities", "hide_my_wishlist_opportunity", "unhide_my_wishlist_opportunity",
            "list_my_hidden_wishlist_opportunities"]
CORE_CALLS = {"get_my_wishlist_opportunities": "network_opportunity_core(",
              "hide_my_wishlist_opportunity": "network_opportunity_hide_core(",
              "unhide_my_wishlist_opportunity": "network_opportunity_unhide_core(",
              "list_my_hidden_wishlist_opportunities": "network_opportunity_hidden_core("}
EXPECTED_IDS = ["0.1", "0.2", "F.1", "S.1", "M.10", "A.1", "S.3", "S.5", "S.6", "M.1", "M.2", "M.3", "M.4", "M.5", "M.6",
                "M.7", "G.1", "G.3", "G.4", "A.2", "H.3", "R.1", "R.2", "R.3", "R.4", "H.5", "L.1", "L.2", "L.3", "L.4",
                "L.5", "L.6", "L.7", "H.1", "H.2", "H.4", "T.1", "T.2", "T.3", "T.4", "T.5", "L.8", "G.2", "99.1"]


def strip_comments(s: str) -> str:
    s = re.sub(r"/\*.*?\*/", " ", s, flags=re.S)
    return re.sub(r"--[^\n]*", " ", s)


def func_body(sql: str, name: str) -> str:
    m = re.search(rf"create function public\.{name}\((.*?)\nas \$fn\$(.*?)\$fn\$;", sql, re.S)
    return (m.group(1) + "\n@@BODY@@\n" + m.group(2)) if m else ""


# ---------------------------------------------------------------- gates (port do executor v1.4)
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
    m = re.search(r"(?i)\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|lock|comment|copy|call|do|"
                  r"execute|vacuum|analyze|refresh|reindex|cluster|set_config|nextval|setval|pg_terminate_backend|"
                  r"pg_cancel_backend|dblink)\b", s)
    if m:
        e.append(f"palavra de escrita: {m.group(0)}")
    return e


def gate_checks(pre: str, post: str) -> list[str]:
    e = [f"PRE: {x}" for x in gate_errors(pre)] + [f"POST: {x}" for x in gate_errors(post)] \
        + [f"DIAG: {x}" for x in gate_errors(B.DIAG.read_text(encoding="utf-8"))]
    kp = sorted(re.findall(r"'([a-z_]+_md5)'", pre))
    kq = sorted(re.findall(r"'([a-z_]+_md5)'", post))
    if kp != kq or len(kp) != 5:
        e.append("PRE/POST sem as mesmas 5 chaves *_md5")
    if B.MD5_KEYS not in pre or B.MD5_KEYS not in post:
        e.append("expressões *_md5 divergentes entre PRE e POST")
    for k in ("'nao_aplicada'", "'descoberta_fechada'", "'wishlist_matching_nao_publicado'", "'dependencias'"):
        if k not in pre:
            e.append(f"PRE sem {k}")
    for k in ("'aplicada'", "'corpos_conferem'", "'publicas_so_authenticated'", "'internas_fechadas'", "'tabelas_fechadas'",
              "'descoberta_fechada'", "'wishlist_matching_nao_publicado'", "'vazias'"):
        if k not in post:
            e.append(f"POST sem {k}")
    return e


# ---------------------------------------------------------------- migration 5422
def migration_checks(mig: str) -> list[str]:
    e = []
    body = strip_comments(mig)
    if not re.search(r"(?m)^begin;", body) or not re.search(r"(?m)^commit;", body):
        e.append("migration sem begin/commit")
    # Descoberta fechada: cada pública retorna DISCOVERY_CLOSED antes de chamar o núcleo.
    for w in WRAPPERS:
        fb = func_body(mig, w)
        i_closed = fb.find("if not public.network_discovery_open() then\n    return jsonb_build_object('status', 'DISCOVERY_CLOSED');")
        i_core = fb.find(CORE_CALLS[w])
        i_auth = fb.find("raise exception 'NOT_AUTHENTICATED' using errcode = '28000';")
        if not fb or i_closed < 0 or i_core < 0 or not (0 <= i_auth < i_closed < i_core):
            e.append(f"{w}: autenticação/descoberta fechada não precede o núcleo")
        head = fb.split("@@BODY@@")[0]
        if "security definer" not in mig[mig.find(f"create function public.{w}("):mig.find(f"create function public.{w}(") + 400]:
            e.append(f"{w}: sem security definer")
    if body.count("security definer") != 4:
        e.append("security definer fora das 4 públicas")
    if body.count("set search_path = ''") != 13:
        e.append("search_path vazio ausente em alguma função")
    grants = re.findall(r"grant execute on function public\.([a-z_]+)\([^)]*\) to ([a-z_]+);", body)
    if sorted(grants) != sorted((w, "authenticated") for w in WRAPPERS):
        e.append(f"grants inesperados: {grants}")
    if re.search(r"(?i)\bgrant\b[^;]*\bto\s+(anon|public)\b", body) or "create policy" in body.lower():
        e.append("grant a anon/public ou política criada")
    for s in B.PUBLIC_SIGS + B.INTERNAL_SIGS:
        sig = s.replace("public.", "")
        for role in ("public", "anon"):
            if f"revoke all on function public.{sig} from {role};" not in body:
                e.append(f"sem revoke de {role} em {sig}")
    for s in B.INTERNAL_SIGS:
        if f"revoke all on function {s} from authenticated;" not in body:
            e.append(f"interna aberta a authenticated: {s}")
    for t in B.TABLES:
        for need in (f"alter table public.{t} enable row level security;", f"revoke all on table public.{t} from authenticated;",
                     f"revoke all on table public.{t} from anon;", f"revoke all on table public.{t} from public;"):
            if need not in body:
                e.append(f"tabela {t}: falta '{need}'")
    if "create or replace function public.network_discovery_open" in body or "network_discovery_open() returns" in body:
        e.append("migration redefine network_discovery_open")
    if re.search(r"insert\s+into\s+public\.network_consent(_document)?\b", body):
        e.append("migration grava consentimento/documento")
    core = func_body(mig, "network_opportunity_core")
    anchors = {
        "k=5": "c_k      constant integer := 5;",
        "5 por carta": "c_slots  constant integer := 5;",
        "10/60s": "c_minute constant integer := 10;",
        "100/24h": "c_day    constant integer := 100;",
        "25 identidades": "c_ident  constant integer := 25;",
        "trava": "pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci04a-opportunities:' || p_viewer::text, 0));",
        "janela 60s": "q.queried_at > v_now - interval '60 seconds'",
        "janela 24h": "q.queried_at > v_now - interval '24 hours'",
        "janela identidades": "x.last_revealed_at > v_now - interval '24 hours'",
        "filtro antes do limite": "and pc.condition_code = any (v_conds)",
        "disponível 5419": "ta.state = 'AVAILABLE'",
        "variante exata": "where pc.card_variant_id = v_entry.card_variant_id",
        "idioma": "(v_entry.language_id is null or pc.language_id = v_entry.language_id)",
        "próprio fora": "and i.owner_user_id <> p_viewer",
        "ocultados fora": "where not exists (select 1 from public.network_opportunity_hidden h",
        "gancho bloqueio": "and not public.network_opportunity_blocked(p_viewer, b.owner_id)",
        "alcance do par": "and public.network_pair_in_reach(\n               me.reach_effective, me.neighborhood_capable, o.reach_effective, o.neighborhood_capable,\n               o.neighborhood_key = me.neighborhood_key,\n               o.municipality_code = me.municipality_code,\n               o.immediate_region_code = me.immediate_region_code,\n               o.federative_unit_code = me.federative_unit_code)",
        "k município": "when coalesce(nm.n, 0) >= c_k then 1",
        "k região no alcance": "when greatest(c.pair_rank, 1) >= 2 and coalesce(nr.n, 0) >= c_k then 2",
        "k UF no alcance": "when greatest(c.pair_rank, 1) >= 3 and coalesce(nu.n, 0) >= c_k then 3",
        "k país só Brasil": "when greatest(c.pair_rank, 1) >= 4 and nb.n >= c_k then 4",
        "faixa só com município": "case when lv.display_level = 1 then\n               public.network_distance_band(",
        "ordem D-29": "order by z.proximity_rank, z.condition_order, z.tie",
        "desempate md5": "pg_catalog.md5(p_viewer::text || ':' || s.owner_id::text || ':' || v_entry.card_variant_id::text) as tie",
        "limite de 5": "exit when cardinality(v_refs) >= c_slots;",
        "saldo": "if v_used >= c_ident then",
        "reposição com filtro guardado": "v_conds := v_view.conditions;",
        "reposição só novidades": "where not ((o.value ->> 'ref')::uuid = any (v_view.last_refs))",
        "autorização": "c.purpose = 'WISHLIST_MATCHING'",
        "elegível ACTIVE": "if v_status ->> 'status' is distinct from 'ACTIVE' then",
        "elegível adulto": "and public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date)) = 'ADULT') then\n    return jsonb_build_object('status', 'NOT_ELIGIBLE');",
        "desejo próprio": "where w.id = p_entry_id and w.user_id = p_viewer",
    }
    for k, v in anchors.items():
        if v not in core:
            e.append(f"núcleo sem controle: {k}")
    # nenhuma gravação antes da autorização e dos limites
    i_first_write = min(x for x in (core.find("insert into public.network_opportunity_query"),
                                    core.find("insert into public.network_opportunity_view"),
                                    core.find("delete from public.network_opportunity_query")) if x >= 0) if core else -1
    for marker in ("'NO_AUTHORIZATION'", "'ENTRY_NOT_FOUND'", "'RATE_LIMITED'", "'DAILY_LIMIT'"):
        if not (0 <= core.find(marker) < i_first_write):
            e.append(f"gravação antes de {marker}")
    # saída: só as chaves de D-28
    m = re.search(r"v_sel := v_sel \|\| jsonb_build_array\(jsonb_build_object\((.*?)\n\s*'area',", core, re.S)
    keys = re.findall(r"'([a-z_]+)',", m.group(1)) if m else []
    if keys != ["ref", "nickname", "language", "best_condition", "proximity_band"]:
        e.append(f"campos da oportunidade fora de D-28: {keys}")
    if re.search(r"'(owner_id|user_id|inventory_id|physical_card_id|postal_code|neighborhood|distance_km|latitude|email)'", core):
        e.append("núcleo expõe chave proibida na saída")
    if "distance_km" in core:
        e.append("núcleo usa distância exata")
    hide = func_body(mig, "network_opportunity_hide_core")
    if "return public.network_opportunity_core" in hide or "network_opportunity_core(p_viewer, p_entry_id, null, 'REFILL')" not in hide:
        e.append("ocultar não usa a reposição com filtro guardado")
    if "network_opportunity_query" in hide or "network_opportunity_query" in func_body(mig, "network_opportunity_unhide_core"):
        e.append("ocultar/reexibir mexe nas consultas")
    pair = func_body(mig, "network_pair_in_reach")
    for need in ("case least(public.network_reach_rank(p_reach_a), public.network_reach_rank(p_reach_b))",
                 "when 0 then coalesce(p_capable_a, false) and coalesce(p_capable_b, false)\n                       and coalesce(p_same_municipality, false) and coalesce(p_same_neighborhood, false)",
                 "when 1 then coalesce(p_same_municipality, false)", "when 2 then coalesce(p_same_region, false)",
                 "when 3 then coalesce(p_same_uf, false)", "when 4 then true", "else false"):
        if need not in pair:
            e.append(f"regra de alcance do par sem: {need[:50]}")
    elig = func_body(mig, "network_eligible_participants")
    for need in ("p.status = 'ACTIVE'", "u.email_confirmed_at is not null", "= 'ADULT'",
                 "c.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3", "d.status = 'PUBLISHED'"):
        if need not in elig:
            e.append(f"elegibilidade sem: {need}")
    if "select false" not in func_body(mig, "network_opportunity_blocked"):
        e.append("gancho de bloqueio alterado (CI-03c só na própria rodada)")
    return e


# ---------------------------------------------------------------- harness e moldura
def harness_checks(h: str) -> list[str]:
    e = []
    ids = re.findall(r"jsonb_build_object\('id','([0-9A-Z]+\.[0-9]+)'", h)
    ids = [i for i in ids if i != "X.1"]
    if ids != EXPECTED_IDS:
        e.append(f"verificações do harness divergem: {ids}")
    if f"v_expected integer := {len(EXPECTED_IDS)};" not in h or B.EXPECTED != len(EXPECTED_IDS):
        e.append("total esperado incoerente")
    if h.count("raise exception 'MS909' using errcode = 'P0001';\n  exception when others then") != 1 \
            or h.count("if sqlerrm <> 'MS909' then") != 1:
        e.append("subbloco do fixture sem desfazer")
    body = strip_comments(h)
    if re.search(r"(?im)^\s*(begin|commit|rollback)\s*;", body):
        e.append("harness com controle de transação")
    if re.search(r"(?i)create\s+(or\s+replace\s+)?function\s+public\.", body) or re.search(r"(?i)\bgrant\b|\brevoke\b", body):
        e.append("harness cria função pública ou mexe em privilégio")
    if "network_discovery_open" in body and re.search(r"(?i)function\s+public\.network_discovery_open", body):
        e.append("harness redefine a descoberta")
    for need in ("n = 500 and n2 = 0 and n3 = 193",
                 "(case when a.rk = 0 then cap.ca and cap.cb and rel.lv = 0 else rel.lv <= a.rk end)\n                  and (case when b.rk = 0 then cap.ca and cap.cb and rel.lv = 0 else rel.lv <= b.rk end) as want",
                 "j2 = '{\"status\": \"NO_AUTHORIZATION\"}'::jsonb\n      and v_txt::jsonb = '{\"status\": \"OK\", \"hidden\": true, \"replacements\": [], \"more_later\": false}'::jsonb"):
        if need not in h:
            e.append(f"harness sem prova: {need[:50]}")
    for need in ("'H5909'", "S.1", "DISCOVERY_CLOSED", "RATE_LIMITED", "DAILY_LIMIT", "more_later"):
        if need not in h:
            e.append(f"harness sem {need}")
    return e


def run_checks(run: str, h: str) -> list[str]:
    e = []
    if h not in run:
        e.append("5909 não embutido byte a byte no RUN")
    stripped = re.sub(r"/\*.*?\*/", "", run, flags=re.S)
    for forbidden in (r"(?im)^\s*begin\s*;", r"(?im)^\s*commit\s*;", r"(?im)^\s*rollback\s*;", r"(?im)^\s*set\s+session\b"):
        if re.search(forbidden, stripped):
            e.append(f"moldura com {forbidden}")
    if run.count("raise exception using") != 1 or "'C4MOK'" not in run or "'C4MNO'" not in run:
        e.append("sentinela ausente/duplicada")
    if f"v_total = {B.EXPECTED} and v_passes = {B.EXPECTED}" not in run:
        e.append("contagem da sentinela diferente do harness")
    if "descoberta aberta ou WISHLIST_MATCHING publicado — RECUSAR" not in run:
        e.append("T6 sem recusa de descoberta aberta / WISHLIST_MATCHING publicado")
    return e


def rollback_checks(rb: str) -> list[str]:
    e = []
    body = strip_comments(rb)
    drops = re.findall(r"drop (function|table|index) ([^;]+);", body)
    expected = [("function", s) for s in B.PUBLIC_SIGS + B.INTERNAL_SIGS] + \
               [("table", f"public.{t}") for t in reversed(B.TABLES)] + [("index", "public.ix_physical_card_card_variant")]
    if drops != expected:
        e.append(f"rollback remove algo além dos objetos da 5422: {drops}")
    if "ROLLBACK 5422: descoberta aberta — RECUSAR" not in rb:
        e.append("rollback sem recusa com descoberta aberta")
    if re.search(r"(?i)\b(insert|update|delete|truncate|alter)\b", re.sub(r"'(?:[^']|'')*'", "''", body)):
        e.append("rollback com escrita de dado")
    return e


def frame_checks(vendor: bytes, repo: bytes | None) -> list[str]:
    """OPS-01: a cópia fixada da moldura é a fonte; o original do repositório, quando existe, tem de ser idêntico."""
    import hashlib
    e = []
    if hashlib.sha256(vendor).hexdigest() != B.FRAME_SHA256:
        e.append("moldura vendor/build_5905_run.py com sha256 divergente do fixado")
    if repo is not None and hashlib.sha256(repo).hexdigest() != B.FRAME_SHA256:
        e.append("original do repositório (build_5905_run.py) divergiu da cópia fixada")
    return e


LAB_GUARD_SQL = "current_database() <> 'mmkyu_lab_ci04a'"


def lab_checks(runner: str, c1: str, c9: str, seed: str, l2: str) -> list[str]:
    """OPS-02 e laboratório: isolamento ao banco fixo, sessões esperadas individualmente, completude S0–S4, gate L2."""
    e = []
    for name, t in (("C1", c1), ("C9", c9), ("L2 seed", seed)):
        if LAB_GUARD_SQL not in t:
            e.append(f"{name} sem guarda do banco de laboratório")
    if "exists (select 1 from auth.users)" not in seed:
        e.append("L2 seed sem recusa de banco com usuários")
    e += [f"L2 check: {x}" for x in gate_errors(l2)]
    for k in ("'banco_laboratorio'", "'postgres_17'", "'sem_usuarios'", "'gatilhos_auth_users'", "'5422_ausente'",
              "'escala_condicao'", "'geografia_f1'", "'sem_dados_de_colecionador'", "'wishlist_matching_nao_publicado'"):
        if k not in l2:
            e.append(f"L2 check sem {k}")
    need = ['readonly LAB_DB="mmkyu_lab_ci04a"', 'dbname=$LAB_DB', "LAB_DSN não é aceito", "raise exception 'LAB_GUARD:",
            'printf -- \'-- @q %s\\n%s\\n%s\\n\' "$name" "$GUARD" "$sql"', 'wait "${PIDS[$n]}"', "require_ok \"$n\"",
            "unset PGHOSTADDR PGSERVICE", "  127.0.0.1|::1|/*) ;;", "pg_catalog.pg_control_system() c) is distinct from '$LAB_EXPECT_SYSTEM_IDENTIFIER'",
            "pg_postmaster_start_time())::text is distinct from '$LAB_EXPECT_POSTMASTER_START'",
            "'pg_database') is distinct from '$LAB_EXPECT_DB_MARKER' then", "not l.granted and a.application_name = 'ci04a-lab-S0_B'",
            "a.wait_event = 'advisory'", 'finish 3 "processos locais ainda ativos"', "ainda ativas no servidor"]
    for n in need:
        if n not in runner:
            e.append(f"roteiro de concorrência sem: {n[:50]}")
    if re.search(r"(?m)^\s*psql\b(?!.*CONN_BASE)", runner):
        e.append("roteiro de concorrência chama psql sem CONN_BASE")
    exp = dict(re.findall(r"\[(S[0-4])\]=(\d+)", runner))
    tot = re.search(r"readonly TOTAL_CHECKS=(\d+)", runner)
    if sorted(exp) != ["S0", "S1", "S2", "S3", "S4"] or not tot or sum(map(int, exp.values())) != int(tot.group(1)):
        e.append("roteiro de concorrência: EXPECTED_CHECKS/TOTAL_CHECKS inconsistentes")
    for sc, n in exp.items():
        m = re.search(rf"scen_begin {sc} (.*?)\nscen_end\n", runner, re.S)
        got = len(re.findall(r'(?m)(?:^|; )check "', m.group(1))) if m else -1
        if got != int(n):
            e.append(f"roteiro de concorrência: {sc} tem {got} verificações no código, esperado {n}")
    return e


DRIVER_STEPS = [("L0_sha256sum", 0), ("L0_sums_hash", 0), ("L0_static_check", 0), ("L0_gate_selftest", 0),
                ("L0_scan_selftest", 0), ("L0_versao", 0), ("L1_varredura", 0), ("L2_banco_ausente", 0),
                ("L2_createdb", 0), ("L2_banco_conferido", 0), ("L2_esquema", 0), ("L2_gatilhos_auth", 0),
                ("L2_referencia", 0), ("L2_check", 0), ("L2_gate", 0), ("L3_pre", 0), ("L3_5422", 0), ("L3_post", 0),
                ("L3_gate", 0), ("L4_harness", 1), ("L4_gate", 0), ("L5_post", 0), ("L5_gate", 0),
                ("L6_concorrencia", 0), ("L6_post", 0), ("L6_gate", 0), ("L7_post", 0), ("L7_rollback", 0),
                ("L7_pre", 0), ("L7_gate", 0), ("L7_gate_inicio", 0)]
SCAN_BLOCK_CATS = ["dado_copy", "dado_insert", "dado_setval", "meta_comando_psql", "papel", "senha", "conexao_externa",
                   "config_global", "objeto_fora_de_public", "jwt", "chave_conhecida", "chave_privada",
                   "url_com_credencial", "bearer"]


def gate_top_keys(sql: str) -> list[str]:
    return re.findall(r"(?m)^  '([a-z0-9_]+)',", sql)


def run_sentinel_keys(run: str) -> list[str]:
    m = re.search(r"message = 'MS_C4M '.*?jsonb_build_object\((.*?)\)::text;", run, re.S)
    return re.findall(r"'([a-z0-9_]+)', ", m.group(1)) if m else []


def lab02_checks(G, pre: str, post: str, l2: str, run: str) -> list[str]:
    """LAB-02: o esquema exigido pelo verificador é exatamente o que os gates e a sentinela produzem."""
    e = []
    for kind, sql in (("pre", pre), ("post", post), ("l2", l2)):
        keys = gate_top_keys(sql)
        if sorted(keys) != sorted(G.SCHEMAS[kind]):
            e.append(f"LAB-02: esquema {kind} do verificador ≠ chaves do gate "
                     f"(faltam {sorted(set(keys) - set(G.SCHEMAS[kind]))}, sobram {sorted(set(G.SCHEMAS[kind]) - set(keys))})")
        for k, t in G.SCHEMAS[kind].items():
            want = "executor" if k == "executor" else "md5" if k.endswith("_md5") else "bool"
            if t != want:
                e.append(f"LAB-02: tipo de {kind}.{k} = {t}, esperado {want}")
    if sorted(run_sentinel_keys(run)) != sorted(G.HARNESS_KEYS):
        e.append("LAB-02: chaves da sentinela do RUN ≠ HARNESS_KEYS do verificador")
    if G.HARNESS_EXPECTED != B.EXPECTED:
        e.append("LAB-02: total esperado do harness diverge do build")
    return e


def lab0405_checks(driver: str) -> list[str]:
    """LAB-04 (propriedade) e LAB-05 (identidade da instância) no condutor."""
    e = []
    # LAB-04: CREATED=1 só DEPOIS do create + leitura do marcador; drop único, só com marcador (e OID) desta execução.
    sets = [m.start() for m in re.finditer(r"(?m)^CREATED=1$", driver)]
    i_create = driver.find("step L2_createdb")
    i_proof = driver.find('${BASH_REMATCH[2]} == "$MARKER"')
    if len(sets) != 1 or i_create < 0 or i_proof < i_create or sets[0] < i_proof:
        e.append("LAB-04: CREATED=1 precisa vir uma vez, depois do CREATE e da prova do marcador")
    for n in ["-c \"comment on database mmkyu_lab_ci04a is '$MARKER';\" -c \"$OWNER_SQL\"",
              'if [[ $mark == "$MARKER" && ( -z $OWN_OID || $oid == "$OWN_OID" ) ]]; then',
              "PRESERVADO, não removido", "RUN_ID=$(od -An -N16 -tx1 /dev/urandom", "CREATE_TRIED=1",
              '[[ $CREATE_TRIED == 1 ]] && { L8_MSG+="Houve tentativa de criação']:
        if n not in driver:
            e.append(f"LAB-04: condutor sem: {n[:60]}")
    drops = [m.start() for m in re.finditer(r'"drop database', driver)]
    i_mark = driver.find('if [[ $mark == "$MARKER"')
    if len(drops) != 1 or i_mark < 0 or not (i_mark < drops[0] < driver.find("PRESERVADO, não removido")):
        e.append("LAB-04: o único DROP precisa estar dentro do ramo de marcador conferido")
    # LAB-05: identidade conferida antes de qualquer banco; guarda em toda sessão que não seja a identificação.
    for n in ['[[ $GOT_IDENT == "$EXPECT_IDENT" ]]', "IDENT_OK=1", '[[ $IDENT_OK == 1 ]] || { L8_MSG+=',
              'ADMINQ=(psql "$CONN_ADMIN" -X -q -t -A -v ON_ERROR_STOP=1 -c "$GUARD_ADMIN")',
              'PQ=(psql "$CONN_LAB" -X -v ON_ERROR_STOP=1 -c "$GUARD_LAB")',
              'GQ=(psql "$CONN_LAB" -X -q -t -A -v ON_ERROR_STOP=1 -c "$GUARD_LAB")',
              "pg_catalog.pg_control_system()", "pg_catalog.pg_postmaster_start_time()",
              "'pg_database') is distinct from '$MARKER' then", "  127.0.0.1|::1|/*) ;;",
              'LAB_EXPECT_DB_MARKER="$MARKER"']:
        if n not in driver:
            e.append(f"LAB-05: condutor sem: {n[:60]}")
    for m in re.finditer(r'psql "\$CONN_(ADMIN|LAB)"[^\n]*(?:\\\n[^\n]*)*', driver):
        t = m.group(0)
        if "$GUARD_" not in t and '-c "$IDENT_SQL"' not in t:
            e.append(f"LAB-05: sessão sem guarda de instância: {t[:70]}")
    if driver.find("IDENT_OK=1") > driver.find("step L2_banco_ausente"):
        e.append("LAB-05: identidade precisa ser confirmada antes de qualquer operação de banco")
    return e


def lab03_checks(driver: str, scanner: str) -> list[str]:
    """LAB-03: ordem e códigos dos passos, parada obrigatória, limpeza sempre, só os bancos permitidos."""
    e = []
    got = [(m.group(1), int(m.group(2))) for m in re.finditer(r"(?m)^step (L[0-7]_[a-z0-9_]+) (\d) ", driver)]
    if got != DRIVER_STEPS:
        e.append(f"LAB-03: sequência de passos do condutor diverge ({len(got)} passos)")
    for db in set(re.findall(r"dbname=(\S+?)[\"\s]", driver)):
        if db not in ("postgres", "mmkyu_lab_ci04a"):
            e.append(f"LAB-03: condutor conecta em banco não permitido: {db}")
    for stmt in re.findall(r'"(?:create|drop|comment on) database ([a-z0-9_]+)', driver):
        if stmt != "mmkyu_lab_ci04a":
            e.append(f"LAB-03: create/drop de banco não permitido: {stmt}")
    need = ["trap 'finish 3 \"interrompido (sinal)\"' INT TERM", "l8_cleanup",
            'finish 3 "$id: $why', "já existe: não é desta execução", 'wait "$CHILD"', "kill_tree \"$CHILD\"",
            "rm -f -- \"$LAB_METADATA_DIR/$f\"", "--strict PACKAGE_SHA256SUMS.txt", "expect_out L0_versao '^17[0-9]{4}$'"]
    for n in need:
        if n not in driver:
            e.append(f"LAB-03: condutor sem: {n[:50]}")
    e += lab0405_checks(driver)
    if re.search(r"(?m)^(psql|python3|bash) ", driver):
        e.append("LAB-03: comando fora de step/run_raw no condutor")
    for c in SCAN_BLOCK_CATS:
        if f'("{c}", re.compile(' not in scanner:
            e.append(f"LAB-01: varredura sem a categoria de bloqueio {c}")
    return e


SUMS = "PACKAGE_SHA256SUMS.txt"


def sums_checks(listing: str, files: dict[str, str]) -> list[str]:
    """Inventário do pacote: cada arquivo listado confere e nenhum arquivo do pacote fica de fora (exceto o próprio)."""
    e, seen = [], set()
    for line in listing.splitlines():
        if not line.strip():
            continue
        m = re.fullmatch(r"([0-9a-f]{64})  (\S.*)", line)
        if not m:
            e.append(f"{SUMS}: linha ilegível: {line[:60]}")
            continue
        sha, rel = m.groups()
        seen.add(rel)
        if rel not in files:
            e.append(f"{SUMS}: arquivo ausente: {rel}")
        elif files[rel] != sha:
            e.append(f"{SUMS}: hash divergente: {rel}")
    e += [f"{SUMS}: arquivo fora do inventário: {r}" for r in sorted(set(files) - seen)]
    return e


def package_files() -> dict[str, str]:
    out = {}
    for p in sorted(HERE.rglob("*")):
        rel = p.relative_to(HERE).as_posix()
        if p.is_file() and rel != SUMS and "__pycache__" not in p.parts:
            out[rel] = B.sha256(p)
    return out


def manifest_checks() -> list[str]:
    e = []
    for mf in (B.MANIFEST, B.H_MANIFEST, B.H_AFTER, B.RB_MANIFEST, B.DIAG_MANIFEST):
        modes = []
        for line in mf.read_text(encoding="utf-8").splitlines():
            if not line or line.startswith("#"):
                continue
            _, arq, sha, modo = line.split("|")
            p = HERE / arq.split("\\")[-1]
            if B.sha256(p) != sha:
                e.append(f"{mf.name}: hash divergente de {p.name}")
            modes.append(modo)
        if "write" in modes and modes[0] != "gate":
            e.append(f"{mf.name}: escrita sem gate antes")
    return e


RANKS = ["NEIGHBORHOOD", "CITY", "REGION", "STATE", "COUNTRY"]


def pair_rule(ka: int, ca: bool, kb: int, cb: bool, lv: int) -> bool:
    """Porte literal de network_pair_in_reach (lv: 0 bairro, 1 município, 2 região, 3 UF, 4 nada)."""
    k = min(ka, kb)
    if k == 0:
        return ca and cb and lv <= 1 and lv <= 0
    return {1: lv <= 1, 2: lv <= 2, 3: lv <= 3, 4: True}[k]


def pair_oracle(ka: int, ca: bool, kb: int, cb: bool, lv: int) -> bool:
    """Interseção: a área do alcance de cada um contém o outro; área de bairro só com os dois capazes."""
    def contains(k: int) -> bool:
        return (ca and cb and lv == 0) if k == 0 else lv <= k
    return contains(ka) and contains(kb)


def matrix_checks() -> list[str]:
    e, n_in = [], 0
    for ka in range(5):
        for kb in range(5):
            for lv in range(5):
                for ca in (False, True):
                    for cb in (False, True):
                        g, w = pair_rule(ka, ca, kb, cb, lv), pair_oracle(ka, ca, kb, cb, lv)
                        n_in += g
                        if g != w:
                            e.append(f"matriz: {RANKS[ka]}/{ca} × {RANKS[kb]}/{cb} rel {lv}: regra {g} ≠ oráculo {w}")
    if n_in != 193:
        e.append(f"matriz: {n_in} casos no alcance (esperado 193, igual ao A.1)")
    return e


def main() -> int:
    mig = B.MIG.read_text(encoding="utf-8")
    pre = B.PRE.read_text(encoding="utf-8")
    post = B.POST.read_text(encoding="utf-8")
    rb = B.RB.read_text(encoding="utf-8")
    h = B.HARNESS.read_text(encoding="utf-8")
    run = B.RUN.read_text(encoding="utf-8")
    if pre != B.build_pre():
        FAILS.append("PRE difere do gerador")
    if post != B.build_post(mig):
        FAILS.append("POST difere do gerador")
    if rb != B.build_rollback():
        FAILS.append("ROLLBACK difere do gerador")
    if run != B.build_run(h):
        FAILS.append("RUN difere do gerador")
    for name, t in (("5422", mig), ("PRE", pre), ("POST", post), ("ROLLBACK", rb), ("5909", h), ("RUN", run)):
        if "\r" in t:
            FAILS.append(f"{name} com CRLF")
    frame_v = B.FRAME_SRC.read_bytes() if B.FRAME_SRC.is_file() else b""
    frame_r = B.FRAME_REPO.read_bytes() if B.FRAME_REPO.is_file() else None
    print("moldura 5905: cópia fixada em vendor/; original do repositório "
          + ("presente e conferido" if frame_r is not None else "ausente (extração isolada) — conferida só a cópia fixada"))
    conc, labd = HERE / "concurrency", HERE / "lab"
    runner = (conc / "run_concurrency_lab.sh").read_text(encoding="utf-8")
    c1 = (conc / "C1_lab_fixture.sql").read_text(encoding="utf-8")
    c9 = (conc / "C9_lab_cleanup.sql").read_text(encoding="utf-8")
    seed = (labd / "L2_synthetic_reference.sql").read_text(encoding="utf-8")
    l2 = (labd / "L2_reference_check.sql").read_text(encoding="utf-8")
    FAILS.extend(lab_checks(runner, c1, c9, seed, l2))
    import importlib.util
    spec = importlib.util.spec_from_file_location("lab_gate_check", labd / "lab_gate_check.py")
    G = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(G)
    driver = (labd / "run_lab.sh").read_text(encoding="utf-8")
    scanner = (labd / "l1_metadata_scan.py").read_text(encoding="utf-8")
    FAILS.extend(lab02_checks(G, pre, post, l2, run) + lab03_checks(driver, scanner))
    pfiles = package_files()
    sums_txt = (HERE / SUMS).read_text(encoding="utf-8") if (HERE / SUMS).is_file() else None
    if sums_txt is None:
        FAILS.append(f"{SUMS} ausente")
        sums_txt = ""
    else:
        FAILS.extend(sums_checks(sums_txt, pfiles))
    print(f"inventário do pacote: {len(pfiles)} arquivos conferidos contra {SUMS}")
    FAILS.extend(frame_checks(frame_v, frame_r) +
                 matrix_checks() + gate_checks(pre, post) + migration_checks(mig) + harness_checks(h) + run_checks(run, h)
                 + rollback_checks(rb) + manifest_checks())

    def sub(t: str, a: str, b: str) -> str:
        if a not in t:
            raise SystemExit(f"mutação sem alvo: {a[:60]}")
        return t.replace(a, b, 1)

    muts = [
        ("descoberta aberta numa pública", lambda: migration_checks(sub(mig,
            "  if not public.network_discovery_open() then\n    return jsonb_build_object('status', 'DISCOVERY_CLOSED');\n  end if;\n  return public.network_opportunity_core(",
            "  return public.network_opportunity_core("))),
        ("grant a anon", lambda: migration_checks(sub(mig, "grant execute on function public.get_my_wishlist_opportunities(uuid, text[]) to authenticated;",
            "grant execute on function public.get_my_wishlist_opportunities(uuid, text[]) to anon;"))),
        ("interna aberta", lambda: migration_checks(sub(mig, "revoke all on function public.network_opportunity_core(uuid, uuid, text[], text) from authenticated;", ""))),
        ("tabela sem RLS", lambda: migration_checks(sub(mig, "alter table public.network_opportunity_reveal enable row level security;", ""))),
        ("10/60s → 11", lambda: migration_checks(sub(mig, "c_minute constant integer := 10;", "c_minute constant integer := 11;"))),
        ("25 → 30", lambda: migration_checks(sub(mig, "c_ident  constant integer := 25;", "c_ident  constant integer := 30;"))),
        ("k = 3", lambda: migration_checks(sub(mig, "c_k      constant integer := 5;", "c_k      constant integer := 3;"))),
        ("sem trava", lambda: migration_checks(mig.replace("perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci04a-opportunities:' || p_viewer::text, 0));", "", 1))),
        ("grava antes do limite", lambda: migration_checks(sub(mig, "    -- D-27: janelas móveis; recusa não grava nada.\n",
            "    insert into public.network_opportunity_query (viewer_id, card_variant_id) values (p_viewer, v_entry.card_variant_id);\n"))),
        ("filtro depois do limite", lambda: migration_checks(sub(mig, "         and pc.condition_code = any (v_conds)\n", "\n"))),
        ("expõe owner_id", lambda: migration_checks(sub(mig, "      'ref', v_ref,\n", "      'ref', v_ref,\n      'owner_id', r.owner_id,\n"))),
        ("faixa sem k", lambda: migration_checks(sub(mig, "case when lv.display_level = 1 then\n               public.network_distance_band(",
            "case when true then\n               public.network_distance_band("))),
        ("ocultados voltam", lambda: migration_checks(sub(mig, "       where not exists (select 1 from public.network_opportunity_hidden h", "       where exists (select 1 from public.network_opportunity_hidden h"))),
        ("sem gancho de bloqueio", lambda: migration_checks(sub(mig, "         and not public.network_opportunity_blocked(p_viewer, b.owner_id)\n", "\n"))),
        ("reposição com filtro do chamador", lambda: migration_checks(sub(mig, "    v_conds := v_view.conditions;", "    v_conds := p_conditions;"))),
        ("bairro com capacidade de um lado só", lambda: migration_checks(sub(mig, "when 0 then coalesce(p_capable_a, false) and coalesce(p_capable_b, false)", "when 0 then coalesce(p_capable_a, false) and true"))),
        ("alcance pelo maior (greatest)", lambda: migration_checks(sub(mig, "case least(public.network_reach_rank(p_reach_a), public.network_reach_rank(p_reach_b))", "case greatest(public.network_reach_rank(p_reach_a), public.network_reach_rank(p_reach_b))"))),
        ("par sem regra de alcance", lambda: migration_checks(sub(mig, "         and public.network_pair_in_reach(", "         and true or public.network_pair_in_reach("))),
        ("matriz A.1 com contagem trocada", lambda: harness_checks(sub(h, "n = 500 and n2 = 0 and n3 = 193", "n = 500 and n2 >= 0 and n3 = 193"))),
        ("país sem alcance Brasil", lambda: migration_checks(sub(mig, "when greatest(c.pair_rank, 1) >= 4 and nb.n >= c_k then 4", "when nb.n >= c_k then 4"))),
        ("ordem por distância", lambda: migration_checks(sub(mig, "order by z.proximity_rank, z.condition_order, z.tie", "order by z.proximity_rank, z.condition_order, z.municipality_code"))),
        ("elegibilidade sem adulto", lambda: migration_checks(sub(mig, "= 'ADULT'\n", "is not null\n"))),
        ("publica WISHLIST_MATCHING", lambda: migration_checks(sub(mig, "commit;\n", "insert into public.network_consent_document (purpose, version, status, published_at) values ('WISHLIST_MATCHING', 'x', 'PUBLISHED', now());\ncommit;\n"))),
        ("harness sem L.5", lambda: harness_checks(sub(h, "jsonb_build_object('id','L.5'", "jsonb_build_object('id','L.9'"))),
        ("harness sem desfazer", lambda: harness_checks(sub(h, "raise exception 'MS909' using errcode = 'P0001';\n  exception", "null;\n  exception"))),
        ("RUN com COMMIT", lambda: run_checks(run.replace("-- @@T8 harness 5909", "commit;\n-- @@T8 harness 5909", 1), h)),
        ("RUN sem recusa de descoberta aberta", lambda: run_checks(run.replace("descoberta aberta ou WISHLIST_MATCHING publicado — RECUSAR", "x"), h)),
        ("rollback apaga dado", lambda: rollback_checks(sub(rb, "drop index public.ix_physical_card_card_variant;", "drop index public.ix_physical_card_card_variant;\ndelete from public.card_wishlist_entry;"))),
        ("rollback derruba objeto alheio", lambda: rollback_checks(sub(rb, "drop index public.ix_physical_card_card_variant;", "drop index public.ix_physical_card_card_variant;\ndrop function public.network_status_for(uuid);"))),
        ("PRE com escrita", lambda: gate_checks(sub(pre, "'executor', current_user,", "'executor', current_user, 'x', (select nextval('s')),"), post)),
        ("POST sem chave md5", lambda: gate_checks(pre, sub(post, "'exemplares_md5', ", "'exemplares_x', "))),
        ("moldura fixada adulterada", lambda: frame_checks(frame_v + b"\n", frame_r)),
        ("original do repositório divergente", lambda: frame_checks(frame_v, frame_v + b"#")),
        ("C9 sem guarda do laboratório", lambda: lab_checks(runner, c1, c9.replace(LAB_GUARD_SQL, "false"), seed, l2)),
        ("roteiro aceita DSN livre", lambda: lab_checks(runner.replace("LAB_DSN não é aceito", "LAB_DSN aceito"), c1, c9, seed, l2)),
        ("roteiro sem banco fixo na conexão", lambda: lab_checks(runner.replace("dbname=$LAB_DB", "dbname=postgres"), c1, c9, seed, l2)),
        ("roteiro sem esperar cada sessão", lambda: lab_checks(runner.replace('wait "${PIDS[$n]}"', "wait"), c1, c9, seed, l2)),
        ("S0 sem observar o bloqueio", lambda: lab_checks(runner.replace("a.wait_event = 'advisory'", "true"), c1, c9, seed, l2)),
        ("cenário com verificação a menos", lambda: lab_checks(runner.replace('check "recusadas" "$(( $(count_tok S2_a', 'echo "$(( $(count_tok S2_a', 1), c1, c9, seed, l2)),
        ("L2 check com escrita", lambda: lab_checks(runner, c1, c9, seed, l2.replace("select jsonb_build_object(", "select nextval('x'), jsonb_build_object(", 1))),
        ("inventário com hash trocado", lambda: sums_checks(("0" if sums_txt[:1] != "0" else "1") + sums_txt[1:], pfiles)),
        ("arquivo novo fora do inventário", lambda: sums_checks(sums_txt, {**pfiles, "extra.sql": "0" * 64})),
        ("LAB-02 esquema post sem 'vazias'", lambda: lab02_checks(type("G", (), {**{k: getattr(G, k) for k in ("HARNESS_KEYS", "HARNESS_EXPECTED")},
            "SCHEMAS": {**G.SCHEMAS, "post": {k: v for k, v in G.SCHEMAS["post"].items() if k != "vazias"}}}), pre, post, l2, run)),
        ("LAB-02 sentinela sem trap_intact", lambda: lab02_checks(type("G", (), {"SCHEMAS": G.SCHEMAS, "HARNESS_EXPECTED": G.HARNESS_EXPECTED,
            "HARNESS_KEYS": [k for k in G.HARNESS_KEYS if k != "trap_intact"]}), pre, post, l2, run)),
        ("LAB-02 md5 tratado como booleano", lambda: lab02_checks(type("G", (), {"HARNESS_KEYS": G.HARNESS_KEYS, "HARNESS_EXPECTED": G.HARNESS_EXPECTED,
            "SCHEMAS": {**G.SCHEMAS, "pre": {**G.SCHEMAS["pre"], "exemplares_md5": "bool"}}}), pre, post, l2, run)),
        ("LAB-03 condutor sem o gate L3", lambda: lab03_checks(driver.replace('step L3_gate 0 60', 'run_raw L3_gate 0 60', 1), scanner)),
        ("LAB-03 harness esperado com rc 0", lambda: lab03_checks(driver.replace("step L4_harness 1 ", "step L4_harness 0 ", 1), scanner)),
        ("LAB-03 drop de outro banco", lambda: lab03_checks(driver.replace("drop database mmkyu_lab_ci04a", "drop database postgres", 1), scanner)),
        ("LAB-04 drop sem conferir marcador", lambda: lab03_checks(driver.replace('if [[ $mark == "$MARKER" && ( -z $OWN_OID || $oid == "$OWN_OID" ) ]]; then', "if true; then", 1), scanner)),
        ("LAB-04 CREATED=1 antes do create", lambda: lab03_checks(driver.replace("CREATE_TRIED=1   #", "CREATED=1\nCREATE_TRIED=1   #", 1), scanner)),
        ("LAB-04 create sem marcador", lambda: lab03_checks(driver.replace("-c \"comment on database mmkyu_lab_ci04a is '$MARKER';\" ", "", 1), scanner)),
        ("LAB-05 sessão de teste sem guarda", lambda: lab03_checks(driver.replace('GQ=(psql "$CONN_LAB" -X -q -t -A -v ON_ERROR_STOP=1 -c "$GUARD_LAB")', 'GQ=(psql "$CONN_LAB" -X -q -t -A -v ON_ERROR_STOP=1)', 1), scanner)),
        ("LAB-05 harness sem guarda", lambda: lab03_checks(driver.replace('-v VERBOSITY=verbose -c "$GUARD_LAB" \\', "-v VERBOSITY=verbose \\", 1), scanner)),
        ("LAB-05 localhost aceito", lambda: lab03_checks(driver.replace("  127.0.0.1|::1|/*) ;;", "  127.0.0.1|::1|localhost|/*) ;;", 1), scanner)),
        ("LAB-05 identidade não comparada", lambda: lab03_checks(driver.replace('[[ $GOT_IDENT == "$EXPECT_IDENT" ]]', "true", 1), scanner)),
        ("LAB-05 L8 sem exigir identidade", lambda: lab03_checks(driver.replace("[[ $IDENT_OK == 1 ]] || { L8_MSG+=", "[[ 1 == 1 ]] || { L8_MSG+=", 1), scanner)),
        ("LAB-05 concorrência sem conferir marcador", lambda: lab_checks(runner.replace("'pg_database') is distinct from '$LAB_EXPECT_DB_MARKER' then", "'pg_database') is not null then", 1), c1, c9, seed, l2)),
        ("LAB-03 comando solto", lambda: lab03_checks(driver.replace('step L5_post 0 120 "${GQ[@]}"', 'psql "${GQ[@]}"', 1), scanner)),
        ("LAB-01 varredura sem bloqueio de COPY", lambda: lab03_checks(driver, scanner.replace('("dado_copy", re.compile(', '("x", re.compile(', 1))),
        ("POST sem chave estrutural", lambda: gate_checks(pre, sub(post, "'estrutura_existente_md5', ", "'estrutura_x', "))),
    ]
    detected = 0
    for name, fn in muts:
        if fn():
            detected += 1
        else:
            FAILS.append(f"mutação NÃO detectada: {name}")
    print(f"verificações do harness: {len(EXPECTED_IDS)} · mutações detectadas: {detected}/{len(muts)}")
    if FAILS:
        print("STATIC CHECK: FAIL")
        for f in FAILS:
            print("  -", f)
        return 1
    print("STATIC CHECK: PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
