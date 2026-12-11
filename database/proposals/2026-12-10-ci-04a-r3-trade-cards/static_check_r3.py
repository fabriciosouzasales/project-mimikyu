"""CI-04a-R3 — verificação estática da 5423 (v1.1), dos gates, do rollback e dos manifestos, com testes de mutação dos
controles críticos (cada mutação PRECISA ser detectada) e um MODELO executável da associação por entrada
(CI-04a-R3-CORRECTION-01) e, desde a HOMOLOGATION-01, a verificação ESTRUTURAL do harness 5910 e da sua moldura
(sem parser PostgreSQL disponível: regras textuais + mutações; nada é executado). Não conecta a banco algum.

Executar de qualquer pasta (só a biblioteca padrão do Python >= 3.8):  python -B static_check_r3.py
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_r3 as B  # noqa: E402

FAILS: list[str] = []
OUTPUT_KEYS = ["entry_id", "card_variant_id", "card_name", "collector_number", "collector_total", "card_set_code",
               "card_set_name", "variant_label", "variant_available", "language_code", "image_path_pt", "image_path_en"]
FORBIDDEN_OUT = ["owner_id", "nickname", "ref", "area", "proximity_band", "best_condition", "municipality", "uf",
                 "quantity", "count", "distance", "email", "postal_code", "neighborhood"]
WRITE_WORDS = r"\b(insert|update|delete|merge|truncate|alter\s+table|create\s+table|drop\s+table|nextval|setval|pg_advisory)\b"


def strip_comments(s: str) -> str:
    s = re.sub(r"/\*.*?\*/", " ", s, flags=re.S)
    return re.sub(r"--[^\n]*", " ", s)


def gate_errors(sql: str) -> list[str]:
    """Port da regra de gate do executor v1.4: um único SELECT, sem $ e sem palavra de escrita fora de literais."""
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


def fn_body(mig: str, name: str) -> str:
    return B.bodies(mig).get(name, "")


def fn_header(mig: str, name: str) -> str:
    m = re.search(rf"create function public\.{name}\(.*?\nas \$fn\$", mig, re.S)
    return m.group(0) if m else ""


def migration_checks(mig: str) -> list[str]:
    e = []
    body = strip_comments(mig)
    if not re.search(r"(?m)^begin;", body) or not re.search(r"(?m)^commit;", body):
        e.append("migration sem begin/commit")
    if set(B.bodies(mig)) != set(B.FUNCS):
        e.append("migration deve criar exatamente as cinco funções da 5423")
    # Nada da 5422 (nem de outra fundação) é recriado ou alterado; só a tabela própria e seus índices.
    if re.search(r"(?i)create\s+or\s+replace|drop\s+function|alter\s+function|drop\s+table", body):
        e.append("migration altera ou remove objeto existente")
    for t in re.findall(r"(?i)create\s+table\s+(\S+)", body) + re.findall(r"(?i)alter\s+table\s+(\S+)", body):
        if t != "public.network_trade_match":
            e.append(f"migration toca tabela alheia: {t}")
    for t in re.findall(r"(?i)create\s+index\s+\S+\s+on\s+(\S+)", body):
        if t != "public.network_trade_match":
            e.append(f"índice em tabela alheia: {t}")
    # Tabela privada.
    for need in ("alter table public.network_trade_match enable row level security;",
                 "revoke all on table public.network_trade_match from public;",
                 "revoke all on table public.network_trade_match from anon;",
                 "revoke all on table public.network_trade_match from authenticated;",
                 "references public.card_wishlist_entry (id) on update restrict on delete cascade",
                 "constraint pk_network_trade_match primary key (viewer_id, entry_id, ref)"):
        if need not in mig:
            e.append(f"tabela sem: {need[:60]}")
    if re.search(r"(?i)grant\s+[a-z ,]+\s+on\s+table\s+public\.network_trade_match|create\s+policy", body):
        e.append("tabela com privilégio ou política")
    # Públicas: auth → descoberta fechada → núcleo; SECURITY DEFINER; search_path vazio.
    for name, call in (("list_my_trade_cards", "return public.network_trade_cards_core(v_uid, p_limit, p_offset);"),
                       ("search_my_wishlist_trade", "v_res := public.network_opportunity_core(v_uid, p_entry_id, p_conditions, 'QUERY');"),
                       ("hide_my_wishlist_trade", "v_res := public.network_opportunity_hide_core(v_uid, p_entry_id, p_ref);")):
        b = fn_body(mig, name)
        i_auth = b.find("raise exception 'NOT_AUTHENTICATED' using errcode = '28000';")
        i_closed = b.find("if not public.network_discovery_open() then\n    return jsonb_build_object('status', 'DISCOVERY_CLOSED');")
        i_call = b.find(call)
        if not (0 <= i_auth < i_closed < i_call):
            e.append(f"{name}: auth → descoberta fechada → núcleo fora de ordem ou ausente")
        h = fn_header(mig, name)
        if "security definer" not in h or "set search_path = ''" not in h:
            e.append(f"{name}: sem security definer ou search_path vazio")
    for name in ("network_trade_cards_core", "network_trade_record"):
        h = fn_header(mig, name)
        if not h or "security definer" in h or "set search_path = ''" not in h:
            e.append(f"{name}: deve ser invoker e com search_path vazio")
    # Busca e ocultar: devolvem a resposta do núcleo homologado SEM mudança e só acrescentam o registro por entrada.
    sb, hb = fn_body(mig, "search_my_wishlist_trade"), fn_body(mig, "hide_my_wishlist_trade")
    if "perform public.network_trade_record(v_uid, p_entry_id, v_res, 'opportunities', true);\n  return v_res;" not in sb:
        e.append("busca sem registro por entrada (substituição) ou resposta alterada")
    if "perform public.network_trade_record(v_uid, p_entry_id, v_res, 'replacements', false);\n  return v_res;" not in hb:
        e.append("ocultar sem registro da reposição ou resposta alterada")
    # Registro: só a tabela própria; só refs do próprio interessado E da variante da entrada; só resposta OK.
    rb = strip_comments(fn_body(mig, "network_trade_record"))
    for verb, table in re.findall(r"(?i)(?<!do )\b(insert\s+into|delete\s+from|update)\s+(\S+)", rb):
        if table != "public.network_trade_match":
            e.append(f"registro escreve fora da tabela própria: {verb} {table}")
    for need in ("if p_result ->> 'status' is distinct from 'OK' then\n    return;",
                 "from public.card_wishlist_entry w where w.id = p_entry_id and w.user_id = p_viewer;",
                 "on x.ref = (o.value ->> 'ref')::uuid and x.viewer_id = p_viewer and x.card_variant_id = v_variant",
                 "from public.network_opportunity_view v where v.viewer_id = p_viewer and v.card_variant_id = v_variant;",
                 "delete from public.network_trade_match m where m.viewer_id = p_viewer and m.entry_id = p_entry_id;"):
        if need not in fn_body(mig, "network_trade_record"):
            e.append(f"registro sem: {need[:60]}")
    # Leitura: somente leitura, não consome D-27.
    core, pub = fn_body(mig, "network_trade_cards_core"), fn_body(mig, "list_my_trade_cards")
    if re.search(WRITE_WORDS, strip_comments(core + pub), re.I):
        e.append("leitura escreve ou trava (não pode consumir D-27 nem gravar)")
    for need in ("v_status := public.network_status_for(p_viewer);",
                 "if v_status ->> 'status' is distinct from 'ACTIVE' then",
                 "public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date)) = 'ADULT'",
                 "where c.user_id = p_viewer and c.purpose = 'WISHLIST_MATCHING') then\n    return jsonb_build_object('status', 'NO_AUTHORIZATION');"):
        if need not in core:
            e.append(f"leitura sem porta do interessado: {need[:50]}")
    # CORREÇÃO: associação por ENTRADA (registro da própria busca), nunca pela variante (network_opportunity_view).
    for need in ("from public.network_trade_match m",
                 "on w.id = m.entry_id and w.user_id = p_viewer",
                 "on x.ref = m.ref and x.viewer_id = p_viewer and x.card_variant_id = w.card_variant_id",
                 "where m.viewer_id = p_viewer\n       and m.revealed_at > now() - c_window",
                 "c_window constant interval := interval '24 hours';",
                 "pc.condition_code = any (k.conditions))"):
        if need not in core:
            e.append(f"leitura sem associação por entrada: {need[:60]}")
    if "network_opportunity_view" in strip_comments(core):
        e.append("leitura associa pela variante (network_opportunity_view) — defeito da v1.0")
    for need in ("join e o on o.user_id = k.owner_id",
                 "where not exists (select 1 from public.network_opportunity_hidden h",
                 "and not public.network_opportunity_blocked(p_viewer, k.owner_id)",
                 "and public.network_pair_in_reach(",
                 "join public.trade_availability ta on ta.physical_card_id = pc.id and ta.state = 'AVAILABLE'",
                 "and i.owner_user_id = k.owner_id",
                 "and (k.language_id is null or pc.language_id = k.language_id)"):
        if need not in core:
            e.append(f"leitura sem revalidação: {need[:50]}")
    if "p_limit not between 1 and 60 or p_offset not between 0 and 10000" not in core:
        e.append("paginação sem limites 1..60 / 0..10000")
    m = re.search(r"jsonb_build_object\(\s*'entry_id'.*?\) as item", core, re.S)
    keys = re.findall(r"'([a-z_]+)', ", m.group(0)) if m else []
    if keys != OUTPUT_KEYS:
        e.append(f"saída fora do contrato: {keys}")
    if (not m) or any(re.search(rf"'{k}'", m.group(0)) for k in FORBIDDEN_OUT):
        e.append("saída com campo de terceiros")
    if "return jsonb_build_object('status', 'OK', 'entries', v_rows, 'has_more', v_n > p_limit);" not in core:
        e.append("envelope de saída fora do contrato")
    # Privilégios.
    for sig in B.INTERNALS:
        for who in ("public", "anon", "authenticated"):
            if f"revoke all on function {sig} from {who};" not in mig:
                e.append(f"interna sem revoke ({who}): {sig}")
    for sig in B.PUBLICS:
        for who in ("public", "anon"):
            if f"revoke all on function {sig} from {who};" not in mig:
                e.append(f"pública sem revoke ({who}): {sig}")
        if f"grant execute on function {sig} to authenticated;" not in mig:
            e.append(f"pública sem grant a authenticated: {sig}")
    if re.search(r"grant [a-z ,]+ to (anon|public)\b", body, re.I) or any(
            re.search(rf"grant execute on function {re.escape(sig)}", body) for sig in B.INTERNALS):
        e.append("privilégio indevido")
    if "if public.network_discovery_open() then\n    raise exception 'PRECHECK 5423: descoberta aberta" not in mig:
        e.append("precheck sem recusa de descoberta aberta")
    return e


def gate_checks(pre: str, post: str) -> list[str]:
    e = [f"PRE: {x}" for x in gate_errors(pre)] + [f"POST: {x}" for x in gate_errors(post)]
    kp = sorted(re.findall(r"'([a-z_0-9]+_md5)'", pre))
    kq = sorted(re.findall(r"'([a-z_0-9]+_md5)'", post))
    if kp != kq or len(kp) != 3:
        e.append("PRE/POST sem as mesmas 3 chaves *_md5")
    if B.MD5_KEYS not in pre or B.MD5_KEYS not in post:
        e.append("expressões *_md5 divergentes entre PRE e POST")
    for k in ("'nao_aplicada'", "'fundacao_5422'", "'descoberta_fechada'", "'wishlist_matching_nao_publicado'"):
        if k not in pre:
            e.append(f"PRE sem {k}")
    for k in ("'aplicada'", "'tabela_privada'", "'tabela_vazia'", "'corpos_conferem'", "'publicas_so_authenticated'",
              "'internas_fechadas'", "'definer_so_publicas'", "'search_path_vazio'", "'sem_sobrecarga'",
              "'descoberta_fechada'", "'wishlist_matching_nao_publicado'"):
        if k not in post:
            e.append(f"POST sem {k}")
    return e


def rollback_checks(rb: str) -> list[str]:
    e = []
    body = strip_comments(rb)
    drops = sorted(re.findall(r"(?i)drop\s+\w+\s+[^;]+;", body))
    want = sorted([f"drop function {sig};" for sig in B.FUNCS.values()] + ["drop table public.network_trade_match;"])
    if drops != want:
        e.append(f"rollback derruba algo além do que a 5423 criou: {drops}")
    if re.search(r"(?i)\b(delete|update|insert|truncate)\b", body):
        e.append("rollback mexe em dado")
    return e


def manifest_checks() -> list[str]:
    e = []
    if not B.H_MANIFEST.is_file() or not B.H_AFTER.is_file():
        return ["manifesto do harness 5910 ausente"]
    for mf, want in ((B.H_MANIFEST, [(B.POST.name, "gate"), (B.RUN.name, "write")]), (B.H_AFTER, [(B.POST.name, "gate")])):
        got = [(l.split("|")[1].split("\\")[-1], l.split("|")[3]) for l in mf.read_text(encoding="utf-8").splitlines()
               if l and not l.startswith("#")]
        if got != want:
            e.append(f"{mf.name}: passos {got} ≠ {want}")
    if not B.SUMS.is_file() or B.SUMS.read_text(encoding="utf-8") != B.sums_text():
        e.append("PACKAGE_SHA256SUMS.txt desatualizado (rodar build_r3.py)")
    for mf in (B.MANIFEST, B.RB_MANIFEST, B.H_MANIFEST, B.H_AFTER):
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


# ---------------------------------------------------------------- harness 5910 (HOMOLOGATION-01): verificação estrutural
REQUIREMENTS = {
    "H01 associação por entrada": ["H01.1", "H01.2"],
    "H02 duas entradas consultadas": ["H02.1", "H02.2"],
    "H03 idioma incompatível": ["H03.1", "H03.2", "H03.3"],
    "H04 disponibilidade atual": ["H04.1", "H04.2"],
    "H05 ocultação": ["H05.1", "H05.2", "H05.3"],
    "H06 participação e elegibilidade": ["H06.1", "H06.2"],
    "H07 consentimentos": ["H07.1", "H07.2"],
    "H08 alcance geográfico": ["H08.1", "H08.2", "H08.3"],
    "H09 janela de validade": ["H09.1", "H09.2"],
    "H10 limites D-27": ["H10.1", "H10.2", "H10.3", "H10.4"],
    "H11 rede fechada": ["H11.1", "0.2"],
    "H12 isolamento entre usuários": ["H12.1", "H12.2", "H12.3", "H12.4"],
    "H13 integridade da fundação": ["H13.1", "H13.2", "0.1"],
    "estrutura, fixture e resíduo": ["F.1", "99.1"],
}
HELPER_CALLS_OUTSIDE = {"wh_5910_as", "wh_5910_try", "wh_5910_validate"}  # únicas chamadas permitidas fora do subbloco desfeito


def _norm_calls(body: str, mapping: dict[str, str]) -> list[str]:
    calls = re.findall(r"public\.(network_opportunity_core|network_opportunity_hide_core|network_trade_record|"
                       r"network_trade_cards_core)\(([^;]*)\);", body)
    out = []
    for fn, args in calls:
        parts = [a.strip() for a in args.split(",")]
        out.append(fn + "(" + ",".join(mapping.get(a, a) for a in parts) + ")")
    return out


def harness_checks(h: str, run: str, mig: str) -> list[str]:
    e = []
    try:
        B.check_harness_literals(h, mig)
    except SystemExit as x:
        e.append(f"literais do harness: {x}")
    ids = re.findall(r"jsonb_build_object\('id','([^']+)'", h)
    real = [i for i in ids if i != "X.1"]
    if len(real) != B.EXPECTED or len(set(ids)) != len(ids) or "X.1" not in ids:
        e.append(f"harness: {len(real)} verificações (esperado {B.EXPECTED}) ou ids repetidos/sem X.1")
    if f"v_expected integer := {B.EXPECTED};" not in h:
        e.append("harness: v_expected diferente do esperado")
    covered = {i for v in REQUIREMENTS.values() for i in v}
    for req, cs in REQUIREMENTS.items():
        for c in cs:
            if c not in ids:
                e.append(f"matriz: {req} sem a verificação {c}")
    if set(real) - covered:
        e.append(f"matriz: verificações sem requisito: {sorted(set(real) - covered)}")

    body = strip_comments(h)
    # Comandos proibidos em qualquer lugar do harness.
    for pat, why in ((r"(?im)^\s*(commit|rollback|begin|savepoint|start\s+transaction)\s*;", "controle de transação"),
                     (r"(?i)\bdblink\b|\bpg_notify\b|\bnotify\s", "efeito externo"),
                     (r"(?i)\b(alter|drop|grant|revoke|truncate)\s", "DDL/privilégio"),
                     (r"(?i)security\s+definer", "função privilegiada"),
                     (r"(?i)\bset\s+session\b|'set\s+role\b", "troca de papel de sessão"),
                     (r"(?m)^\\", "metacomando")):
        if re.search(pat, body):
            e.append(f"harness: {why}")
    for m in re.finditer(r"(?i)create\s+(or\s+replace\s+)?(temp\s+)?(table|function)\s+([\w.]+)[^;]*", body):
        kind, name, whole = m.group(3).lower(), m.group(4), m.group(0)
        if kind == "function" and not name.startswith("pg_temp."):
            e.append(f"harness cria função fora de pg_temp: {name}")
        if kind == "table" and not (m.group(2) and "on commit drop" in whole.lower()):
            e.append(f"harness cria tabela persistente: {name}")
    if re.findall(r"execute '([^']*)'", body) and set(re.findall(r"execute '([^']*)'", body)) - {"reset role", "set local role authenticated"}:
        e.append("harness: execute dinâmico além de reset role / set local role")

    # Escritas reais só dentro do subbloco que termina SEMPRE em 'MS910' (desfeito por savepoint).
    v = body[body.find("create or replace function pg_temp.wh_5910_validate()"):]
    i0 = v.find("\n  begin\n")
    i1 = v.find("\n  exception when others then\n    if sqlerrm <> 'MS910' then")
    if i0 < 0 or i1 < 0:
        e.append("harness: subbloco desfeito ausente")
    else:
        outside = re.sub(r"'(?:[^']|'')*'", "''", v[:i0] + v[i1:])  # literais: só texto de wh_5910_try ou assinaturas
        inside = v[i0:i1]
        if re.search(r"(?i)\b(insert\s+into|update\s+[\w.]+\s+\w*\s*set|delete\s+from)\b", outside):
            e.append("harness: escrita fora do subbloco desfeito")
        calls = set(re.findall(r"pg_temp\.(wh_5910_\w+)\(", outside)) - HELPER_CALLS_OUTSIDE
        if calls:
            e.append(f"harness: helpers chamados fora do subbloco: {sorted(calls)}")
        if re.search(r"public\.network_trade_record\(|public\.network_opportunity_(core|hide_core)\(", outside):
            e.append("harness: núcleo/registro chamado fora do subbloco")
        if not re.search(r"raise exception 'MS910' using errcode = 'P0001';\s*$", inside.rstrip()):
            e.append("harness: subbloco não termina no abortamento intencional MS910")
        if "res := res || jsonb_build_object('id','X.1','ok', false" not in v[i1:]:
            e.append("harness: erro inesperado não vira falha X.1")
    # Públicas da 5423 só via wh_5910_try (como authenticated; descoberta fechada).
    for line in body.splitlines():
        if re.search(r"public\.(search_my_wishlist_trade|hide_my_wishlist_trade|list_my_trade_cards)\((?!uuid|integer)", line) and "wh_5910_try(" not in line:
            e.append("harness: pública da 5423 chamada fora de wh_5910_try")
    # Composição dos helpers = corpos das públicas (depois das portas).
    def helper(name: str) -> str:
        m = re.search(rf"create or replace function pg_temp\.{name}\(.*?\$(\w)\$(.*?)\$\1\$;", body, re.S)
        return m.group(2) if m else ""
    pub_map = {"v_uid": "P", "p_entry_id": "E", "p_conditions": "C", "v_res": "R", "p_ref": "F"}
    hlp_map = {"p_viewer": "P", "p_entry": "E", "p_conds": "C", "v": "R", "p_ref": "F"}
    for pub, hlp in (("search_my_wishlist_trade", "wh_5910_search"), ("hide_my_wishlist_trade", "wh_5910_hide"),
                     ("list_my_trade_cards", "wh_5910_read")):
        want = _norm_calls(fn_body(mig, pub), pub_map)
        got = _norm_calls(helper(hlp), hlp_map)
        if pub == "list_my_trade_cards":
            want = [w.replace("network_trade_cards_core(P,p_limit,p_offset)", "network_trade_cards_core(P,p_limit,p_offset)") for w in want]
        if not want or want != got:
            e.append(f"harness: {hlp} não repete a composição de {pub}: {got} ≠ {want}")
    # Resíduo: toda tabela escrita diretamente entra nas contagens de 99.1, antes e depois.
    written = set(re.findall(r"(?i)(?:insert\s+into|update|delete\s+from)\s+((?:public|auth)\.\w+)", body))
    counts = re.findall(r"select array\[(.*?)\]\s*into (b_counts|e_counts);", body, re.S)
    if len(counts) != 2 or counts[0][0] != counts[1][0]:
        e.append("harness: contagens de resíduo antes/depois diferentes")
    else:
        counted = set(re.findall(r"from ((?:public|auth)\.\w+)\)", counts[0][0]))
        if written - counted:
            e.append(f"harness: tabelas escritas fora das contagens de resíduo: {sorted(written - counted)}")
    return e


def run_checks(h: str, run: str) -> list[str]:
    e = []
    try:
        if run != B.build_run(h):
            e.append("RUN 5910 difere do gerador (moldura + harness byte a byte)")
    except SystemExit as x:
        e.append(f"moldura: {x}")
    s = strip_comments(run)
    if re.search(r"(?im)^\s*(begin|commit|rollback)\s*;|^\s*set\s+session\b", s):
        e.append("RUN: controle de transação")
    if s.count("raise exception using") != 1 or f"'{B.SENTINEL_OK}'" not in s or f"'{B.SENTINEL_NO}'" not in s:
        e.append("RUN: sentinela única C4TOK/C4TNO ausente")
    if re.search(r"C2A(OK|NO)|C4M(OK|NO)|wh_5905|wh_5909", run):
        e.append("RUN: sentinela/nome de outro harness")
    for need in ("constraint c2_trap_fk references c2_trap_parent (id) deferrable initially deferred",
                 "'C2 T6: registro da 5423 não vazio — RECUSAR'", "'C2 T6: 5422 ou 5423 ausente — RECUSAR'",
                 "'C2 T6: descoberta aberta ou WISHLIST_MATCHING publicado — RECUSAR'",
                 f"v_total = {B.EXPECTED} and v_passes = {B.EXPECTED}", "SET TRANSACTION READ WRITE;",
                 "SET LOCAL statement_timeout = '60s';"):
        if need not in run:
            e.append(f"RUN sem: {need[:50]}")
    return e


# ---------------------------------------------------------------- modelo executável (CORRECTION-01)
class Model:
    """Espelho mínimo das tabelas e regras usadas: reveal/view/hidden (5422, por VARIANTE) e trade_match (5423, por
    ENTRADA). `search` reproduz o núcleo QUERY (idioma da entrada, condições) + network_trade_record."""

    def __init__(self) -> None:
        self.entries: dict[str, tuple[str, str | None]] = {}     # entry → (variant, language|None)
        self.copies: list[tuple[str, str, str, str]] = []         # (owner, variant, language, condition) AVAILABLE
        self.reveal: dict[tuple[str, str], str] = {}              # (variant, owner) → ref
        self.view: dict[str, tuple[list[str], list[str]]] = {}    # variant → (conditions, last_refs)
        self.match: dict[tuple[str, str], list[str]] = {}         # (entry, ref) → conditions
        self.hidden: set[tuple[str, str]] = set()                 # (variant, owner)

    def _owners(self, entry: str, conds: list[str]) -> list[str]:
        variant, lang = self.entries[entry]
        return sorted({o for (o, v, lg, c) in self.copies
                       if v == variant and (lang is None or lg == lang) and c in conds and (v, o) not in self.hidden})[:5]

    def search(self, entry: str, conds: list[str] | None = None) -> None:
        conds = conds or ["M", "NM", "LP", "MP", "HP", "DMG"]
        variant = self.entries[entry][0]
        refs = []
        for o in self._owners(entry, conds):
            refs.append(self.reveal.setdefault((variant, o), f"ref-{variant}-{o}"))
        self.view[variant] = (conds, refs)                                       # 5422: por variante
        self.match = {k: v for k, v in self.match.items() if k[0] != entry}      # 5423: substitui a entrada
        for r in refs:
            self.match[(entry, r)] = conds

    def _valid(self, entry: str, owner: str, conds: list[str]) -> bool:
        variant, lang = self.entries[entry]
        return (variant, owner) not in self.hidden and any(
            o == owner and v == variant and (lang is None or lg == lang) and c in conds for (o, v, lg, c) in self.copies)

    def list_by_entry(self) -> set[str]:
        """5423 v1.1 (corrigida): refs do registro DA PRÓPRIA ENTRADA."""
        owner_of = {ref: o for (v, o), ref in self.reveal.items()}
        return {e for (e, ref), conds in self.match.items() if self._valid(e, owner_of[ref], conds)}

    def list_by_variant(self) -> set[str]:
        """5423 v1.0 (defeito): last_refs da VARIANTE, para qualquer entrada da variante."""
        owner_of = {ref: o for (v, o), ref in self.reveal.items()}
        out = set()
        for e, (variant, _) in self.entries.items():
            if variant in self.view:
                conds, refs = self.view[variant]
                if any(self._valid(e, owner_of[r], conds) for r in refs):
                    out.add(e)
        return out


def model_checks() -> list[str]:
    e = []

    def world() -> Model:
        m = Model()
        m.entries = {"E_en": ("V1", "en"), "E_pt": ("V1", "pt-BR")}
        m.copies = [("O1", "V1", "en", "NM"), ("O1", "V1", "pt-BR", "NM")]   # participante com os dois idiomas
        return m

    # Caso do defeito: só a entrada em inglês foi buscada.
    m = world()
    m.search("E_en")
    if m.list_by_entry() != {"E_en"}:
        e.append(f"modelo: só E_en buscada → esperado {{E_en}}, obtido {m.list_by_entry()}")
    if m.list_by_variant() != {"E_en", "E_pt"}:
        e.append("modelo: a v1.0 deveria reproduzir o defeito (E_pt indevida)")
    # Controle: as duas entradas buscadas legitimamente.
    m = world()
    m.search("E_en")
    m.search("E_pt")
    if m.list_by_entry() != {"E_en", "E_pt"}:
        e.append(f"modelo: as duas buscadas → esperado {{E_en, E_pt}}, obtido {m.list_by_entry()}")
    # Busca de uma entrada sem resultado não herda o de outra; nova busca vazia tira a entrada.
    m = world()
    m.copies = [("O1", "V1", "en", "NM")]
    m.search("E_en")
    m.search("E_pt")
    if m.list_by_entry() != {"E_en"}:
        e.append(f"modelo: E_pt sem cópia em pt-BR não pode aparecer, obtido {m.list_by_entry()}")
    m.copies = []
    if m.list_by_entry() != set():
        e.append("modelo: sem disponibilidade, a entrada sai da grade")
    # Ocultação vale por variante (5422) e tira a entrada se era o único.
    m = world()
    m.search("E_en")
    m.hidden.add(("V1", "O1"))
    if m.list_by_entry() != set():
        e.append("modelo: ocultado não mantém a entrada na grade")
    return e


def model_with(listing) -> list[str]:
    """Mutação do modelo: troca a regra da grade pela da v1.0 — o caso do defeito PRECISA reprovar."""
    original = Model.list_by_entry
    Model.list_by_entry = listing
    try:
        return model_checks()
    finally:
        Model.list_by_entry = original


def main() -> int:
    mig = B.MIG.read_text(encoding="utf-8")
    pre, post, rb = B.PRE.read_text(encoding="utf-8"), B.POST.read_text(encoding="utf-8"), B.RB.read_text(encoding="utf-8")
    if pre != B.build_pre():
        FAILS.append("PRE difere do gerador")
    if post != B.build_post(mig):
        FAILS.append("POST difere do gerador")
    if rb != B.build_rollback():
        FAILS.append("ROLLBACK difere do gerador")
    for name, t in (("5423", mig), ("PRE", pre), ("POST", post), ("ROLLBACK", rb)):
        if "\r" in t:
            FAILS.append(f"{name} com CRLF")
    hz, run = B.HARNESS.read_text(encoding="utf-8"), B.RUN.read_text(encoding="utf-8")
    if "\r" in hz or "\r" in run:
        FAILS.append("harness/RUN com CRLF")
    FAILS.extend(migration_checks(mig) + gate_checks(pre, post) + rollback_checks(rb) + manifest_checks() + model_checks()
                 + harness_checks(hz, run, mig) + run_checks(hz, run))

    def sub(t: str, a: str, b: str) -> str:
        if a not in t:
            raise SystemExit(f"mutação sem alvo: {a[:60]}")
        return t.replace(a, b, 1)

    v10_known = """      from public.card_wishlist_entry w
      join public.network_opportunity_view v
        on v.viewer_id = p_viewer and v.card_variant_id = w.card_variant_id
      join public.network_opportunity_reveal x
        on x.viewer_id = p_viewer and x.card_variant_id = w.card_variant_id and x.ref = any (v.last_refs)
     where w.user_id = p_viewer
       and x.last_revealed_at > now() - c_window"""
    v11_known = """      from public.network_trade_match m
      join public.card_wishlist_entry w
        on w.id = m.entry_id and w.user_id = p_viewer
      join public.network_opportunity_reveal x
        on x.ref = m.ref and x.viewer_id = p_viewer and x.card_variant_id = w.card_variant_id
     where m.viewer_id = p_viewer
       and m.revealed_at > now() - c_window"""
    muts = [
        ("DEFEITO v1.0: associação pela variante", lambda: migration_checks(sub(mig, v11_known, v10_known))),
        ("associação sem a entrada", lambda: migration_checks(sub(mig, "on w.id = m.entry_id and w.user_id = p_viewer", "on w.user_id = p_viewer"))),
        ("modelo pela variante (v1.0)", lambda: model_with(Model.list_by_variant)),
        ("busca sem registro", lambda: migration_checks(sub(mig, "  perform public.network_trade_record(v_uid, p_entry_id, v_res, 'opportunities', true);\n", ""))),
        ("busca sem substituir o registro", lambda: migration_checks(sub(mig, "v_res, 'opportunities', true);", "v_res, 'opportunities', false);"))),
        ("busca altera a resposta", lambda: migration_checks(sub(mig, "'opportunities', true);\n  return v_res;", "'opportunities', true);\n  return v_res || jsonb_build_object('x', 1);"))),
        ("ocultar sem registro", lambda: migration_checks(sub(mig, "  perform public.network_trade_record(v_uid, p_entry_id, v_res, 'replacements', false);\n", ""))),
        ("registro sem filtro de variante", lambda: migration_checks(sub(mig, " and x.viewer_id = p_viewer and x.card_variant_id = v_variant", " and x.viewer_id = p_viewer"))),
        ("registro aceita resposta não OK", lambda: migration_checks(sub(mig, "  if p_result ->> 'status' is distinct from 'OK' then\n    return;\n  end if;\n", ""))),
        ("registro escreve na 5422", lambda: migration_checks(sub(mig, "  if p_replace then", "  delete from public.network_opportunity_view v where v.viewer_id = p_viewer;\n  if p_replace then"))),
        ("tabela sem RLS", lambda: migration_checks(sub(mig, "alter table public.network_trade_match enable row level security;\n", ""))),
        ("tabela aberta", lambda: migration_checks(sub(mig, "revoke all on table public.network_trade_match from authenticated;", "grant select on table public.network_trade_match to authenticated;"))),
        ("descoberta aberta na leitura", lambda: migration_checks(sub(mig,
            "  if not public.network_discovery_open() then\n    return jsonb_build_object('status', 'DISCOVERY_CLOSED');\n  end if;\n  return public.network_trade_cards_core(",
            "  return public.network_trade_cards_core("))),
        ("descoberta aberta na busca", lambda: migration_checks(sub(mig,
            "  if not public.network_discovery_open() then\n    return jsonb_build_object('status', 'DISCOVERY_CLOSED');\n  end if;\n  v_res := public.network_opportunity_core(",
            "  v_res := public.network_opportunity_core("))),
        ("pública sem security definer", lambda: migration_checks(sub(mig, "stable\nsecurity definer\nset search_path = ''", "stable\nset search_path = ''"))),
        ("grant a anon", lambda: migration_checks(sub(mig, f"grant execute on function {B.PUBLIC_SIG} to authenticated;",
                                                      f"grant execute on function {B.PUBLIC_SIG} to anon;"))),
        ("núcleo aberto", lambda: migration_checks(sub(mig, f"revoke all on function {B.CORE_SIG} from authenticated;\n", ""))),
        ("registro aberto", lambda: migration_checks(sub(mig, f"revoke all on function {B.RECORD_SIG} from authenticated;\n", ""))),
        ("saída com apelido", lambda: migration_checks(sub(mig, "'entry_id', pg.entry_id,", "'entry_id', pg.entry_id,\n             'nickname', 'x',"))),
        ("saída com dono", lambda: migration_checks(sub(mig, "'image_path_en', fa.image_path_en::text)", "'image_path_en', fa.image_path_en::text, 'owner_id', null)"))),
        ("janela de 7 dias", lambda: migration_checks(sub(mig, "interval '24 hours'; -- mesma", "interval '7 days'; -- mesma"))),
        ("sem janela temporal", lambda: migration_checks(sub(mig, "\n       and m.revealed_at > now() - c_window", ""))),
        ("sem ocultação", lambda: migration_checks(sub(mig, "     where not exists (select 1 from public.network_opportunity_hidden h", "     where exists (select 1 from public.network_opportunity_hidden h"))),
        ("sem bloqueio", lambda: migration_checks(sub(mig, "       and not public.network_opportunity_blocked(p_viewer, k.owner_id)\n", ""))),
        ("sem alcance", lambda: migration_checks(sub(mig, "       and public.network_pair_in_reach(", "       and true or public.network_pair_in_reach("))),
        ("sem disponibilidade", lambda: migration_checks(sub(mig, " and ta.state = 'AVAILABLE'", ""))),
        ("sem idioma da entrada", lambda: migration_checks(sub(mig, "                      and (k.language_id is null or pc.language_id = k.language_id)\n", ""))),
        ("sem condição da busca", lambda: migration_checks(sub(mig, "                      and pc.condition_code = any (k.conditions))", ")"))),
        ("sem elegibilidade do dono", lambda: migration_checks(sub(mig, "      join e o on o.user_id = k.owner_id\n", "      join e o on true\n"))),
        ("sem autorização WISHLIST_MATCHING", lambda: migration_checks(sub(mig, "c.purpose = 'WISHLIST_MATCHING') then", "c.purpose = 'SHOW_PHOTO') then"))),
        ("página de 500", lambda: migration_checks(sub(mig, "p_limit not between 1 and 60", "p_limit not between 1 and 500"))),
        ("leitura consome D-27", lambda: migration_checks(sub(mig, "  return jsonb_build_object('status', 'OK', 'entries'",
                                                             "  insert into public.network_opportunity_query (viewer_id, card_variant_id) values (p_viewer, null);\n  return jsonb_build_object('status', 'OK', 'entries'"))),
        ("altera a 5422", lambda: migration_checks(sub(mig, "-- ---------------------------------------------------------------- públicas",
                                                       "create or replace function public.network_opportunity_blocked(p_a uuid, p_b uuid) returns boolean language sql as 'select false';\n-- ---------------------------------------------------------------- públicas"))),
        ("PRE com escrita", lambda: gate_checks(sub(pre, "'executor', current_user,", "'executor', current_user, 'x', (select nextval('s')),"), post)),
        ("POST sem chave md5", lambda: gate_checks(pre, sub(post, "'tabelas_5422_md5', ", "'tabelas_x', "))),
        ("POST sem tabela privada", lambda: gate_checks(pre, sub(post, "'tabela_privada', ", "'tabela_x', "))),
        ("rollback derruba a 5422", lambda: rollback_checks(sub(rb, "drop table public.network_trade_match;",
                                                               "drop table public.network_trade_match;\ndrop function public.network_opportunity_core(uuid, uuid, text[], text);"))),
        ("rollback apaga dado", lambda: rollback_checks(sub(rb, "commit;", "delete from public.network_opportunity_view;\ncommit;"))),
    ]
    end_abort = "    execute 'reset role';\n    raise exception 'MS910' using errcode = 'P0001';\n  exception when others then"
    hmuts = [
        ("harness sem abortamento final", lambda: harness_checks(sub(hz, end_abort, "    execute 'reset role';\n  exception when others then"), run, mig)),
        ("harness com COMMIT", lambda: harness_checks(sub(hz, "create temp table wh5910_out", "commit;\ncreate temp table wh5910_out"), run, mig)),
        ("escrita fora do subbloco", lambda: harness_checks(sub(hz, "  -- H13.1 5422 intacta", "  delete from public.network_trade_match;\n  -- H13.1 5422 intacta"), run, mig)),
        ("helper fora do subbloco", lambda: harness_checks(sub(hz, "  -- H13.1 5422 intacta", "  perform pg_temp.wh_5910_search(gen_random_uuid(), gen_random_uuid(), null);\n  -- H13.1 5422 intacta"), run, mig)),
        ("busca do harness sem substituir", lambda: harness_checks(sub(hz, "v, 'opportunities', true);", "v, 'opportunities', false);"), run, mig)),
        ("busca do harness sem registro", lambda: harness_checks(sub(hz, "  perform public.network_trade_record(p_viewer, p_entry, v, 'opportunities', true);\n", ""), run, mig)),
        ("ocultar do harness sem registro", lambda: harness_checks(sub(hz, "  perform public.network_trade_record(p_viewer, p_entry, v, 'replacements', false);\n", ""), run, mig)),
        ("H01.2 removida", lambda: harness_checks(sub(hz, "'id','H01.2'", "'id','H01.9'"), run, mig)),
        ("total esperado 35", lambda: harness_checks(sub(hz, "v_expected integer := 36;", "v_expected integer := 35;"), run, mig)),
        ("md5 de corpo 5423 trocado", lambda: harness_checks(sub(hz, "'574810035599defb994fecbb45450f5f'", "'00000000000000000000000000000000'"), run, mig)),
        ("md5 da 5422 trocado", lambda: harness_checks(sub(hz, "'54c8bbf63a54356687ecb6ef382ee1e3'", "'00000000000000000000000000000000'"), run, mig)),
        ("resíduo sem o registro", lambda: harness_checks(hz.replace(", (select count(*) from public.network_trade_match)]", "]"), run, mig)),
        ("função pública criada", lambda: harness_checks(sub(hz, "create or replace function pg_temp.wh_5910_sorted", "create or replace function public.wh_x() returns int language sql as $q$ select 1 $q$;\ncreate or replace function pg_temp.wh_5910_sorted"), run, mig)),
        ("papel de sessão", lambda: harness_checks(sub(hz, "execute 'set local role authenticated';", "execute 'set role authenticated';"), run, mig)),
        ("pública chamada direto", lambda: harness_checks(sub(hz, "  -- H13.1 5422 intacta", "  perform public.list_my_trade_cards();\n  -- H13.1 5422 intacta"), run, mig)),
        ("tabela persistente", lambda: harness_checks(sub(hz, "create temp table wh5910_out (kind text not null, j jsonb not null) on commit drop;", "create table wh5910_out (kind text not null, j jsonb not null);"), run, mig)),
        ("RUN com sentinela de outro harness", lambda: run_checks(hz, run.replace("'C4TOK'", "'C2AOK'"))),
        ("RUN sem trava de COMMIT", lambda: run_checks(hz, run.replace("deferrable initially deferred", ""))),
        ("RUN com COMMIT", lambda: run_checks(hz, run + "\ncommit;\n")),
        ("RUN sem recusa de registro não vazio", lambda: run_checks(hz, run.replace("'C2 T6: registro da 5423 não vazio — RECUSAR'", "'x'"))),
    ]
    muts = muts + hmuts
    detected = 0
    for name, fn in muts:
        if fn():
            detected += 1
        else:
            FAILS.append(f"mutação NÃO detectada: {name}")
    print(f"modelo (associação por entrada): {len(model_checks()) == 0 and 'PASS' or 'FAIL'} · harness 5910: "
          f"{len(harness_checks(hz, run, mig) + run_checks(hz, run)) == 0 and 'PASS' or 'FAIL'} "
          f"({B.EXPECTED} verificações, {len(REQUIREMENTS)} requisitos) · mutações detectadas: {detected}/{len(muts)}")
    if FAILS:
        print("STATIC CHECK R3: FAIL")
        for f in FAILS:
            print("  -", f)
        return 1
    print("STATIC CHECK R3: PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
