"""CI-03a — verificação estática da 5424, dos gates, do rollback, dos manifestos, do harness 5911 e da moldura, com
testes de mutação dos controles críticos (cada mutação PRECISA ser detectada) e um modelo executável da visão do
solicitante (recusa silenciosa e espera de 44 dias). Sem parser PostgreSQL: regras textuais. Não conecta a banco algum.

Executar de qualquer pasta (só a biblioteca padrão do Python >= 3.8):  python -B static_check_ci03a.py
"""

from __future__ import annotations

import re
import sys
from datetime import datetime, timedelta
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_ci03a as B  # noqa: E402

FAILS: list[str] = []
R3_SQL = HERE.parents[1] / "schema" / "5423_create_list_my_trade_cards.sql"
BASE_WRITE_TABLES = ["network_opportunity_query", "network_opportunity_reveal", "network_opportunity_hidden",
                     "network_opportunity_view", "network_trade_match", "network_participation", "network_consent",
                     "trade_availability", "card_wishlist_entry", "physical_card"]


def strip_comments(s: str) -> str:
    s = re.sub(r"/\*.*?\*/", " ", s, flags=re.S)
    return re.sub(r"--[^\n]*", " ", s)


def norm(s: str) -> str:
    return re.sub(r"\s+", " ", s).strip()


def gate_errors(sql: str) -> list[str]:
    """Regra de gate do executor v1.4: um único SELECT, sem $ e sem palavra de escrita fora de literais."""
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


def body(mig: str, name: str) -> str:
    return B.bodies(mig).get(name, "")


def header(mig: str, name: str) -> str:
    m = re.search(rf"create function public\.{name}\(.*?\nas \$fn\$", mig, re.S)
    return m.group(0) if m else ""


def block(text: str, start: str, end: str) -> str:
    i = text.find(start)
    j = text.find(end, i + 1) if i >= 0 else -1
    return text[i:j] if i >= 0 and j > i else ""


# ---------------------------------------------------------------- migration
def migration_checks(mig: str) -> list[str]:
    e = []
    code = strip_comments(mig)
    bodies = B.bodies(mig)
    if set(bodies) != set(B.FUNCS):
        e.append(f"funções criadas ≠ esperadas: {sorted(set(bodies) ^ set(B.FUNCS))}")
    if re.search(r"(?i)create\s+or\s+replace", code):
        e.append("create or replace (pode sobrescrever função existente)")
    for m in re.finditer(r"(?i)\b(alter|drop)\s+(table|function|index|view|policy)\s+(?:if\s+exists\s+)?([\w.]+)", code):
        tgt = m.group(3).split(".")[-1]
        if not (m.group(1).lower() == "alter" and m.group(2).lower() == "table" and tgt in B.TABLES):
            e.append(f"{m.group(1)} {m.group(2)} {tgt} fora dos objetos próprios")
    for t in B.TABLES:
        if f"alter table public.{t} enable row level security;" not in code:
            e.append(f"{t} sem RLS")
        for role in ("public", "anon", "authenticated"):
            if f"revoke all on table public.{t} from {role};" not in code:
                e.append(f"{t}: falta revoke de {role}")
    if re.search(r"(?i)create\s+policy", code) or re.search(r"(?i)grant\s+[^;]*\bon\s+table", code):
        e.append("política ou grant de tabela")
    # Públicas: definer, search_path vazio, auth.uid primeiro, suspensão; envio/aceite com porta da descoberta.
    for name, sig in B.PUBLICS.items():
        h, b = header(mig, name), bodies.get(name, "")
        if "security definer" not in h or "set search_path = ''" not in h:
            e.append(f"{name}: sem security definer/search_path vazio")
        if "v_uid uuid := auth.uid();" not in b.replace("v_uid  uuid", "v_uid uuid").replace("v_uid    uuid", "v_uid uuid"):
            e.append(f"{name}: identidade não vem de auth.uid()")
        i_auth = b.find("raise exception 'NOT_AUTHENTICATED'")
        i_susp = b.find("public.network_connection_suspended()")
        if not (0 <= i_auth < i_susp):
            e.append(f"{name}: ordem auth → suspensão ausente")
        if f"grant execute on function {sig} to authenticated;" not in code:
            e.append(f"{name}: sem grant a authenticated")
        for role in ("public", "anon"):
            if f"revoke all on function {sig} from {role};" not in code:
                e.append(f"{name}: falta revoke de {role}")
    for name, core in (("send_my_connection_request", "network_request_send_core"), ("accept_my_connection_request", "network_request_accept_core")):
        b = bodies.get(name, "")
        i_d, i_c = b.find("if not public.network_discovery_open() then"), b.find(f"public.{core}(")
        if not (0 <= i_d < i_c):
            e.append(f"{name}: núcleo chamado sem a porta da descoberta antes (CI03A-D04)")
    for name in ("refuse_my_connection_request", "cancel_my_connection_request", "list_my_connection_requests",
                 "list_my_connections", "list_my_network_notifications", "mark_my_network_notifications_read"):
        if "network_discovery_open() then" in bodies.get(name, ""):
            e.append(f"{name}: histórico/ação que reduz exposição bloqueada pela descoberta (contraria CI03A-D04)")
    for name, sig in B.INTERNALS.items():
        h = header(mig, name)
        if "security definer" in h or "set search_path = ''" not in h:
            e.append(f"{name}: interna com definer ou sem search_path vazio")
        dsig = sig.replace("timestamp with time zone", "timestamptz")
        for role in ("public", "anon", "authenticated"):
            if f"revoke all on function {dsig} from {role};" not in code:
                e.append(f"{name}: falta revoke de {role}")
        if f"grant execute on function {dsig}" in code:
            e.append(f"{name}: interna com grant")
    # D-10 e prazos.
    send = bodies.get("network_request_send_core", "")
    for need, why in (("c_daily    constant integer := 10;", "teto diário 10"), ("c_novice   constant integer := 5;", "teto inicial 5"),
                      ("c_pending  constant integer := 20;", "pendentes 20"), ("v_since > v_now - interval '7 days'", "7 dias de participação ativa"),
                      ("p.activated_at into v_since", "marco canônico activated_at"),
                      ("q.created_at > v_now - interval '24 hours') >= v_cap", "janela móvel de 24 h"),
                      ("public.network_request_status(q, v_uid) = 'AWAITING') >= c_pending", "pendentes = aguardando (inclui recusadas)"),
                      ("v_now < q.expires_at + interval '30 days'", "espera de 30 dias após o fim visível"),
                      ("'retry_at', r.expires_at + interval '30 days'", "data de reenvio pelo prazo, não pela recusa"),
                      ("v_now + interval '14 days'", "prazo de 14 dias"),
                      ("public.network_request_match(v_uid, p_entry_id, p_ref)", "correspondência validada pela 5423"),
                      ("pg_catalog.hashtextextended('ci03a-send:' || v_uid::text, 0)", "trava por solicitante"),
                      ("pg_catalog.hashtextextended('ci03a-pair:' || v_low::text || ':' || v_high::text, 0)", "trava por par"),
                      ("q.requester_id = v_uid and q.request_key = p_request_key", "idempotência pela chave"),
                      ("values (v_target, 'REQUEST_RECEIVED', v_id)", "N1 ao destinatário")):
        if need not in send:
            e.append(f"envio sem {why}")
    if "responded_at" in send.split("insert into public.network_connection_request")[0]:
        e.append("envio usa o instante da resposta (a espera não pode depender da recusa)")
    if re.search(r"\bdelete\s+from\b", send):
        e.append("envio apaga linhas (a retenção é da purga diária)")
    purge = bodies.get("network_request_purge", "")
    for need, why in (("greatest(q.expires_at, coalesce(q.closed_at, q.expires_at)) < v_now - interval '90 days'", "90 dias após o fim visível"),
                      ("q.status <> 'ACCEPTED'", "aceitas fora da purga comum"),
                      ("n.ended_at is not null and n.ended_at < v_now - interval '90 days'", "aceitas só 90 dias após o fim da conexão")):
        if need not in purge:
            e.append(f"purga sem {why}")
    if (f"select cron.schedule(\n  '{B.CRON_JOB}',\n  '{B.CRON_SCHEDULE}',\n  $cron${B.CRON_COMMAND}$cron$\n)" not in code
            or f"j.command = '{B.CRON_COMMAND.replace(chr(39), chr(39) * 2)}'" not in code):
        e.append("retenção sem o agendamento diário conferido")
    if "exists (select 1 from cron.job j where j.jobname = 'network-requests-daily-purge')" not in code:
        e.append("precheck sem conferir agendamento pré-existente")
    # Faixa de proximidade (§5.2, D-26): só Recebidas pendentes, só com k >= 5 no município do solicitante, primitivas canônicas.
    lst0 = bodies.get("list_my_connection_requests", "")
    for need, why in (("select e.user_id, e.municipality_code from public.network_eligible_participants() e where p_box = 'RECEIVED'", "conjunto canônico de elegíveis"),
                      ("join n_mun nm on nm.municipality_code = lo.municipality_code and nm.n >= 5", "k = 5 no município do solicitante"),
                      ("join elig eo on eo.user_id = pg.requester_id", "solicitante elegível"),
                      ("public.network_distance_band(public.network_distance_classify(", "faixa canônica (5410)"),
                      ("case when p_box = 'RECEIVED' and pg.shown = 'PENDING' then (", "faixa só antes do aceite, nas Recebidas")):
        if need not in lst0:
            e.append(f"faixa sem {why}")
    if re.search(r"geo_br_municipality\s+m\b|'municipality'|'uf'|distance_km", lst0):
        e.append("lista expõe município, UF ou distância")
    if "check (expires_at = created_at + interval '14 days')" not in code:
        e.append("prazo de 14 dias não fixado na tabela")
    if "constraint uq_network_connection_request_key unique (requester_id, request_key)" not in code:
        e.append("sem unicidade da chave de idempotência")
    if "on public.network_connection_request (least(requester_id, recipient_id), greatest(requester_id, recipient_id))\n  where status = 'PENDING'" not in code:
        e.append("sem unicidade de pendente por par")
    if "create unique index uq_network_connection_pair_active on public.network_connection (user_low, user_high) where ended_at is null;" not in code:
        e.append("sem unicidade de conexão ativa por par")
    # Aceite: validade, revalidação, idempotência, N2.
    acc = bodies.get("network_request_accept_core", "")
    for need, why in (("for update;", "trava da linha"), ("if r.status = 'ACCEPTED' then", "idempotência do aceite"),
                      ("public.network_request_status(r, v_uid) is distinct from 'PENDING'", "pendência efetiva (prazo/estado)"),
                      ("coalesce(v_status ->> 'status', '') not in ('ACTIVE', 'PAUSED')", "destinatário ativo ou pausado"),
                      ("public.network_status_for(r.requester_id) ->> 'status' is distinct from 'ACTIVE'", "solicitante ativo"),
                      ("ta.state = 'AVAILABLE'", "disponibilidade no aceite"),
                      ("and i.owner_user_id = r.recipient_id\n                    and pc.language_id = r.copy_language_id\n                    and pc.condition_code = r.copy_condition) then",
                       "carta em comum apresentada (titular, idioma e condição registrados)"),
                      ("values (r.requester_id, 'REQUEST_ACCEPTED', r.id)", "N2 ao solicitante")):
        if need not in acc:
            e.append(f"aceite sem {why}")
    if acc.find("is distinct from 'PENDING'") > acc.find("insert into public.network_connection "):
        e.append("conexão criada antes de conferir a pendência")
    # Recusa silenciosa: nenhuma notificação; o solicitante nunca vê REFUSED nem responded_at.
    for name in ("refuse_my_connection_request", "cancel_my_connection_request"):
        if "network_notification" in bodies.get(name, ""):
            e.append(f"{name}: gera notificação")
    st = bodies.get("network_request_status", "")
    req_branch = block(st, "when p_viewer = r.requester_id then", "when p_viewer = r.recipient_id then")
    if not req_branch or "'REFUSED'" in req_branch or "responded_at" in req_branch:
        e.append("visão do solicitante distingue a recusa")
    if "pg_catalog.clock_timestamp() < r.expires_at then 'AWAITING'" not in req_branch:
        e.append("solicitante não vê AWAITING até o prazo")
    lst = bodies.get("list_my_connection_requests", "")
    out = block(lst, "select coalesce(jsonb_agg(jsonb_build_object(", "into v_rows")
    if not out or "responded" in out or "requester_id'" in out or "'recipient_id'" in out or "'entry_id'" in out:
        e.append("lista expõe data de resposta, ids de usuário ou entrada")
    for name in ("list_my_connection_requests", "list_my_connections", "list_my_network_notifications"):
        b = bodies.get(name, "")
        if re.search(r"\b(insert|update|delete)\b", b):
            e.append(f"{name}: leitura escreve")
        if "p.status <> 'LEFT'" not in b:
            e.append(f"{name}: histórico sem a porta de participação")
    # Só dois eventos e só nos núcleos certos.
    inserts = re.findall(r"insert into public\.network_notification[^;]*;", code)
    if len(inserts) != 2 or "'REQUEST_RECEIVED'" not in inserts[0] + inserts[1] or "'REQUEST_ACCEPTED'" not in inserts[0] + inserts[1]:
        e.append("eventos da Central diferentes de N1/N2")
    if "check (kind in ('REQUEST_RECEIVED', 'REQUEST_ACCEPTED'))" not in code:
        e.append("tipos de notificação não restritos")
    # Nada da 5409/5422/5423 é escrito.
    for t in BASE_WRITE_TABLES:
        if re.search(rf"(?i)\b(insert\s+into|update|delete\s+from)\s+public\.{t}\b", code):
            e.append(f"escreve em {t}")
    if "network_discovery_open()\nreturns" in code or "function public.network_discovery_open" in code:
        e.append("altera network_discovery_open")
    if "select false" not in bodies.get("network_connection_suspended", ""):
        e.append("suspensão administrativa ativa")
    # Correspondência: mesmos predicados da 5423 (known + valid), restritos a um ref.
    if R3_SQL.is_file():
        core5423 = B.bodies(R3_SQL.read_text(encoding="utf-8")).get("network_trade_cards_core", "")
        known = block(core5423, "      from public.network_trade_match m", "  ),\n  e as materialized")
        valid = block(core5423, "      from known k", "  ),\n  page as (")
        match = norm(bodies.get("network_request_match", ""))
        if not known or not valid or norm(known) not in match or norm(valid) not in match:
            e.append("correspondência não usa os predicados exatos da 5423")
        for gate in ("v_status ->> 'status' is distinct from 'ACTIVE'", "= 'ADULT'", "c.purpose = 'WISHLIST_MATCHING'"):
            if gate not in bodies.get("network_request_match", ""):
                e.append(f"correspondência sem a porta {gate}")
    else:
        e.append("cópia canônica da 5423 ausente (database/schema)")
    if "and m.entry_id = p_entry_id and m.ref = p_ref" not in bodies.get("network_request_match", ""):
        e.append("correspondência não restrita à entrada e ao ref")
    return e


# ---------------------------------------------------------------- gates, rollback, manifestos
def gate_checks(pre: str, post: str) -> list[str]:
    e = [f"PRE: {x}" for x in gate_errors(pre)] + [f"POST: {x}" for x in gate_errors(post)]
    keys = lambda s: set(re.findall(r"^\s*'([a-z0-9_]+)',", s, re.M))  # noqa: E731
    kp, kq = keys(pre), keys(post)
    for k in ("nao_aplicada", "fundacao", "pg_cron_presente", "sem_agendamento", "descoberta_fechada", "wishlist_matching_nao_publicado"):
        if k not in kp:
            e.append(f"PRE sem {k}")
    for k in ("aplicada", "tabelas_privadas", "tabelas_vazias", "corpos_conferem", "publicas_so_authenticated",
              "internas_fechadas", "definer_so_publicas", "search_path_vazio", "sem_sobrecarga", "agendamento", "descoberta_fechada",
              "wishlist_matching_nao_publicado"):
        if k not in kq:
            e.append(f"POST sem {k}")
    md5k = {k for k in kp if k.endswith("_md5")}
    if md5k != {"funcoes_base_md5", "acl_base_md5", "tabelas_base_md5"} or md5k != {k for k in kq if k.endswith("_md5")}:
        e.append("chaves *_md5 do PRE e do POST diferentes")
    return e


def rollback_checks(rb: str) -> list[str]:
    e = []
    code = strip_comments(rb)
    drops = re.findall(r"(?i)drop\s+(function|table)\s+([^;]+);", code)
    funcs = [d[1].strip() for d in drops if d[0].lower() == "function"]
    tables = [d[1].strip() for d in drops if d[0].lower() == "table"]
    if sorted(funcs) != sorted(B.DROP_SIGS):
        e.append("rollback não derruba exatamente as 16 funções da 5424")
    if f"select cron.unschedule('{B.CRON_JOB}');" not in code:
        e.append("rollback não remove o agendamento")
    if tables != ["public.network_notification", "public.network_connection", "public.network_connection_request"]:
        e.append("rollback não derruba exatamente as 3 tabelas na ordem")
    if re.search(r"(?i)\b(insert|update|delete|alter|grant|revoke|truncate)\b", code) or code.count("cron.") != 1:
        e.append("rollback escreve além dos drops")
    return e


def manifest_checks() -> list[str]:
    e = []
    if not B.SUMS.is_file() or B.SUMS.read_text(encoding="utf-8") != B.sums_text():
        e.append("PACKAGE_SHA256SUMS.txt desatualizado (rodar build_ci03a.py)")
    want = {B.MANIFEST: [(B.PRE.name, "gate"), (B.MIG.name, "write"), (B.POST.name, "gate")],
            B.RB_MANIFEST: [(B.POST.name, "gate"), (B.RB.name, "write"), (B.PRE.name, "gate")],
            B.H_MANIFEST: [(B.POST.name, "gate"), (B.RUN.name, "write")],
            B.H_AFTER: [(B.POST.name, "gate")]}
    for mf, steps in want.items():
        if not mf.is_file():
            e.append(f"{mf.name} ausente")
            continue
        rows = [l.split("|") for l in mf.read_text(encoding="utf-8").splitlines() if l and not l.startswith("#")]
        if [(r[1].split("\\")[-1], r[3]) for r in rows] != steps:
            e.append(f"{mf.name}: passos diferentes")
        for r in rows:
            p = HERE / r[1].split("\\")[-1]
            if not p.is_file() or B.sha256(p) != r[2]:
                e.append(f"{mf.name}: hash divergente de {p.name}")
    return e


# ---------------------------------------------------------------- harness 5911
REQUIREMENTS = {
    "D-10 limites (10/24 h, 5 nos 7 dias, 20 pendentes, 1 por par)": ["L1.1", "L1.2", "L1.3", "S1.2"],
    "idempotência": ["S1.2", "A1.1", "R1.1", "X1.1"],
    "concorrência (garantias no banco)": ["S1.3", "A1.2"],
    "recusa silenciosa e não inferível": ["R1.1", "R1.2", "E1.1"],
    "expiração em 14 dias": ["E1.1", "E1.2"],
    "reenvio no 44º dia (inclusive o instante exato)": ["C1.1", "C1.2", "C1.3", "X1.1"],
    "revalidação no envio": ["S2.1", "S2.2", "S2.3", "S1.4"],
    "revalidação no aceite e pausa": ["V1.1", "P1.1", "P1.2"],
    "aceite exige a carta em comum apresentada": ["V2.1", "V2.2", "V2.3", "V2.4"],
    "WISHLIST_MATCHING revogada e desejo removido": ["W1.1", "W1.2"],
    "isolamento entre participantes": ["I1.1", "I1.2", "I1.3", "0.2"],
    "histórico privado com a descoberta fechada; aceite proibido": ["D1.1", "D1.2", "D1.3"],
    "D-10 independente de D-27": ["L1.4"],
    "faixa de proximidade (§5.2, D-26)": ["G2.1", "P2.1"],
    "retenção operacional": ["RT1.1"],
    "eventos N1 e N2; nada para recusa/expiração/cancelamento": ["N1.1", "N1.2", "N2.1", "N2.2"],
    "dados antes do aceite": ["P2.1", "P2.2"],
    "aceite e conexão": ["A1.1", "A1.2", "A1.3"],
    "regressão CI-04a": ["G1.1", "A1.2"],
    "estrutura, fixture e resíduo": ["0.1", "F.1", "S1.1", "99.1"],
}
HELPER_CALLS_OUTSIDE = {"wh_5911_call", "wh_5911_validate"}


def _calls(text: str, mapping: dict[str, str]) -> list[str]:
    out = []
    for fn, args in re.findall(r"public\.(network_request_send_core|network_request_accept_core)\(([^;]*)\);", text):
        out.append(fn + "(" + ",".join(mapping.get(a.strip(), a.strip()) for a in args.split(",")) + ")")
    return out


def harness_checks(h: str, run: str, mig: str) -> list[str]:
    e = []
    try:
        B.check_harness_literals(h, mig)
    except SystemExit as x:
        e.append(f"literais do harness: {x}")
    ids = re.findall(r"jsonb_build_object\('id','([^']+)'", h)
    real = [i for i in ids if i != "X.1"]
    if len(real) != B.EXPECTED or len(set(ids)) != len(ids) or "X.1" not in ids or f"v_expected integer := {B.EXPECTED};" not in h:
        e.append(f"harness: {len(real)} verificações (esperado {B.EXPECTED}) ou ids repetidos/sem X.1")
    covered = {i for v in REQUIREMENTS.values() for i in v}
    for req, cs in REQUIREMENTS.items():
        for c in cs:
            if c not in ids:
                e.append(f"matriz: {req} sem {c}")
    if set(real) - covered:
        e.append(f"matriz: verificações sem requisito: {sorted(set(real) - covered)}")
    body_ = strip_comments(h)
    for pat, why in ((r"(?im)^\s*(commit|rollback|begin|savepoint|start\s+transaction)\s*;", "controle de transação"),
                     (r"(?i)\bdblink\b|\bpg_notify\b|\bnotify\s", "efeito externo"),
                     (r"(?i)\b(alter|drop|grant|revoke|truncate)\s", "DDL/privilégio"),
                     (r"(?i)security\s+definer", "função privilegiada"),
                     (r"(?i)\bset\s+session\b|'set\s+role\b", "troca de papel de sessão"),
                     (r"(?m)^\\", "metacomando")):
        if re.search(pat, body_):
            e.append(f"harness: {why}")
    for m in re.finditer(r"(?i)create\s+(or\s+replace\s+)?(temp\s+)?(table|function)\s+([\w.]+)[^;]*", body_):
        if m.group(3).lower() == "function" and not m.group(4).startswith("pg_temp."):
            e.append(f"harness cria função fora de pg_temp: {m.group(4)}")
        if m.group(3).lower() == "table" and not (m.group(2) and "on commit drop" in m.group(0).lower()):
            e.append(f"harness cria tabela persistente: {m.group(4)}")
    if set(re.findall(r"execute '([^']*)'", body_)) - {"reset role", "set local role authenticated"}:
        e.append("harness: execute dinâmico além de reset role / set local role")
    v = body_[body_.find("create or replace function pg_temp.wh_5911_validate()"):]
    i0 = v.find("\n  begin\n")
    i1 = v.find("\n  exception when others then\n    if sqlerrm <> 'MS911' then")
    if i0 < 0 or i1 < 0:
        e.append("harness: subbloco desfeito ausente")
    else:
        outside = re.sub(r"'(?:[^']|'')*'", "''", v[:i0] + v[i1:])
        inside = v[i0:i1]
        if re.search(r"(?i)\b(insert\s+into|update\s+[\w.]+\s+\w*\s*set|delete\s+from)\b", outside):
            e.append("harness: escrita fora do subbloco desfeito")
        calls = set(re.findall(r"pg_temp\.(wh_5911_\w+)\(", outside)) - HELPER_CALLS_OUTSIDE
        if calls:
            e.append(f"harness: helpers chamados fora do subbloco: {sorted(calls)}")
        if re.search(r"public\.network_request_(send|accept)_core\(|public\.network_opportunity_core\(", outside):
            e.append("harness: núcleo chamado fora do subbloco")
        if not re.search(r"raise exception 'MS911' using errcode = 'P0001';\s*$", inside.rstrip()):
            e.append("harness: subbloco não termina no abortamento intencional MS911")
        if "res := res || jsonb_build_object('id','X.1','ok', false" not in v[i1:]:
            e.append("harness: erro inesperado não vira falha X.1")
        if "wh_5911_call(null," not in v[:i0]:
            e.append("harness: 0.2 sem chamada sem identidade")
    # Envio/aceite públicos só por wh_5911_call (com a descoberta fechada).
    for line in body_.splitlines():
        if re.search(r"public\.(send|accept)_my_connection_request\((?!uuid)", line) and "wh_5911_call(" not in line:
            e.append("harness: envio/aceite público fora de wh_5911_call")
    # Composição dos helpers = corpos das públicas depois das portas.
    def helper(name: str) -> str:
        m = re.search(rf"create or replace function pg_temp\.{name}\(.*?\$(\w)\$(.*?)\$\1\$;", body_, re.S)
        return m.group(2) if m else ""
    bodies = B.bodies(mig)
    pub_map = {"v_uid": "P", "p_entry_id": "E", "p_ref": "F", "p_request_key": "K", "p_request_id": "I"}
    hlp_map = {"p_viewer": "P", "p_entry": "E", "p_ref": "F", "p_key": "K", "p_id": "I"}
    pub_send = _calls(bodies.get("send_my_connection_request", "").replace("return public.", "x := public."), pub_map)
    pub_acc = _calls(bodies.get("accept_my_connection_request", "").replace("return public.", "x := public."), pub_map)
    if not pub_send or _calls(helper("wh_5911_send"), hlp_map) != pub_send:
        e.append("harness: wh_5911_send não repete a composição de send_my_connection_request")
    if not pub_acc or _calls(helper("wh_5911_accept"), hlp_map) != pub_acc:
        e.append("harness: wh_5911_accept não repete a composição de accept_my_connection_request")
    # Resíduo: toda tabela escrita entra nas contagens, antes e depois.
    written = set(re.findall(r"(?i)(?:insert\s+into|update|delete\s+from)\s+((?:public|auth)\.\w+)", body_))
    counts = re.findall(r"select array\[(.*?)\]\s*into (b_counts|e_counts);", body_, re.S)
    if len(counts) != 2 or counts[0][0] != counts[1][0]:
        e.append("harness: contagens de resíduo antes/depois diferentes")
    else:
        counted = set(re.findall(r"from ((?:public|auth)\.\w+)\)", counts[0][0]))
        if written - counted:
            e.append(f"harness: tabelas escritas fora das contagens: {sorted(written - counted)}")
    return e


def run_checks(h: str, run: str) -> list[str]:
    e = []
    try:
        if run != B.build_run(h):
            e.append("RUN 5911 difere do gerador (moldura + harness byte a byte)")
    except SystemExit as x:
        e.append(f"moldura: {x}")
    s = strip_comments(run)
    if re.search(r"(?im)^\s*(begin|commit|rollback)\s*;|^\s*set\s+session\b", s):
        e.append("RUN: controle de transação")
    if s.count("raise exception using") != 1 or f"'{B.SENTINEL_OK}'" not in s or f"'{B.SENTINEL_NO}'" not in s:
        e.append("RUN: sentinela única C3ROK/C3RNO ausente")
    if re.search(r"C2A(OK|NO)|C4M(OK|NO)|C4T(OK|NO)|wh_5905|wh_5909|wh_5910", run):
        e.append("RUN: sentinela/nome de outro harness")
    for need in ("constraint c2_trap_fk references c2_trap_parent (id) deferrable initially deferred",
                 "'C2 T6: tabelas da 5424 não vazias — RECUSAR'", "'C2 T6: 5422, 5423 ou 5424 ausente — RECUSAR'",
                 "'C2 T6: descoberta aberta ou WISHLIST_MATCHING publicado — RECUSAR'",
                 f"v_total = {B.EXPECTED} and v_passes = {B.EXPECTED}", "SET TRANSACTION READ WRITE;"):
        if need not in run:
            e.append(f"RUN sem: {need[:50]}")
    return e


# ---------------------------------------------------------------- modelo executável: visão do solicitante e espera
def requester_view(status: str, created: datetime, now: datetime) -> tuple:
    """Espelho de network_request_status (ramo do solicitante) + campos da lista: o que A recebe."""
    expires = created + timedelta(days=14)
    if status == "ACCEPTED":
        shown = "ACCEPTED"
    elif status == "CANCELLED":
        shown = "CANCELLED"
    elif status == "UNAVAILABLE":
        shown = "UNAVAILABLE"
    elif now < expires:
        shown = "AWAITING"
    else:
        shown = "NO_RESPONSE"
    return (shown, created, expires, shown == "AWAITING")


def next_send(status: str, created: datetime) -> datetime:
    """Espelho da regra de espera: recusa, expiração e cancelamento — fim visível (prazo) + 30 dias."""
    return created + timedelta(days=14) + timedelta(days=30)


def model_checks() -> list[str]:
    e = []
    t0 = datetime(2026, 1, 1)
    for day in (0, 1, 13, 14, 15, 30, 44, 60):
        now = t0 + timedelta(days=day)
        if requester_view("REFUSED", t0, now) != requester_view("PENDING", t0, now):
            e.append(f"modelo: recusa distinguível no dia {day}")
        if requester_view("REFUSED", t0, now) != requester_view("EXPIRED", t0, now) and day >= 14:
            e.append(f"modelo: recusa ≠ expiração depois do prazo (dia {day})")
    if next_send("REFUSED", t0) != t0 + timedelta(days=44) or next_send("EXPIRED", t0) != next_send("REFUSED", t0):
        e.append("modelo: reenvio fora do 44º dia")
    return e


def main() -> int:
    mig = B.MIG.read_text(encoding="utf-8")
    pre, post, rb = B.PRE.read_text(encoding="utf-8"), B.POST.read_text(encoding="utf-8"), B.RB.read_text(encoding="utf-8")
    hz, run = B.HARNESS.read_text(encoding="utf-8"), B.RUN.read_text(encoding="utf-8")
    if pre != B.build_pre():
        FAILS.append("PRE difere do gerador")
    if post != B.build_post(mig):
        FAILS.append("POST difere do gerador")
    if rb != B.build_rollback():
        FAILS.append("ROLLBACK difere do gerador")
    for name, t in (("5424", mig), ("PRE", pre), ("POST", post), ("ROLLBACK", rb), ("harness", hz), ("RUN", run)):
        if "\r" in t:
            FAILS.append(f"{name} com CRLF")
    FAILS.extend(migration_checks(mig) + gate_checks(pre, post) + rollback_checks(rb) + manifest_checks() + model_checks()
                 + harness_checks(hz, run, mig) + run_checks(hz, run))

    def sub(t: str, a: str, b: str) -> str:
        if a not in t:
            raise SystemExit(f"mutação sem alvo: {a[:60]}")
        return t.replace(a, b, 1)

    M = migration_checks
    muts = [
        ("teto diário 20", lambda: M(sub(mig, "c_daily    constant integer := 10;", "c_daily    constant integer := 20;"))),
        ("sem teto inicial", lambda: M(sub(mig, "c_novice   constant integer := 5;", "c_novice   constant integer := 10;"))),
        ("pendentes 50", lambda: M(sub(mig, "c_pending  constant integer := 20;", "c_pending  constant integer := 50;"))),
        ("início pelo updated_at", lambda: M(sub(mig, "p.activated_at into v_since", "p.updated_at into v_since"))),
        ("pendentes sem as recusadas", lambda: M(sub(mig, "public.network_request_status(q, v_uid) = 'AWAITING') >= c_pending", "q.status = 'PENDING') >= c_pending"))),
        ("espera pela data da recusa", lambda: M(sub(mig, "'retry_at', r.expires_at + interval '30 days'", "'retry_at', r.responded_at + interval '30 days'"))),
        ("espera de 7 dias", lambda: M(sub(mig, "v_now < q.expires_at + interval '30 days'", "v_now < q.expires_at + interval '7 days'"))),
        ("prazo de 30 dias", lambda: M(sub(mig, "v_now + interval '14 days'", "v_now + interval '30 days'"))),
        ("sem idempotência", lambda: M(sub(mig, "q.requester_id = v_uid and q.request_key = p_request_key", "false"))),
        ("sem trava do par", lambda: M(sub(mig, "  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03a-pair:' || v_low::text || ':' || v_high::text, 0));\n  v_now := pg_catalog.clock_timestamp();\n\n  -- Materialização", "  v_now := pg_catalog.clock_timestamp();\n\n  -- Materialização"))),
        ("sem índice de pendente por par", lambda: M(sub(mig, "  where status = 'PENDING';\ncreate index ix_network_connection_request_requester", ";\ncreate index ix_network_connection_request_requester"))),
        ("envio sem validar a correspondência", lambda: M(sub(mig, "public.network_request_match(v_uid, p_entry_id, p_ref)", "jsonb_build_object('owner_id', p_ref)"))),
        ("correspondência sem filtro de ref", lambda: M(sub(mig, "       and m.entry_id = p_entry_id and m.ref = p_ref\n", "       and m.entry_id = p_entry_id\n"))),
        ("correspondência sem ocultação (≠ 5423)", lambda: M(sub(mig, "     where not exists (select 1 from public.network_opportunity_hidden h\n                        where h.viewer_id = p_viewer and h.card_variant_id = k.card_variant_id\n                          and h.owner_id = k.owner_id)\n       and not public.network_opportunity_blocked(p_viewer, k.owner_id)\n       and public.network_pair_in_reach(\n             me.reach_effective, me.neighborhood_capable, o.reach_effective, o.neighborhood_capable,\n             o.neighborhood_key = me.neighborhood_key,\n             o.municipality_code = me.municipality_code,\n             o.immediate_region_code = me.immediate_region_code,\n             o.federative_unit_code = me.federative_unit_code)\n       and exists (select 1\n                     from public.physical_card pc\n                     join public.trade_availability ta on ta.physical_card_id = pc.id and ta.state = 'AVAILABLE'\n                     join public.inventory i on i.id = ta.inventory_id and i.id = pc.inventory_id\n                    where pc.card_variant_id = k.card_variant_id\n                      and i.owner_user_id = k.owner_id\n                      and (k.language_id is null or pc.language_id = k.language_id)\n                      and pc.condition_code = any (k.conditions))\n  )\n  select jsonb_build_object(", "     where true\n  )\n  select jsonb_build_object("))),
        ("correspondência sem WISHLIST_MATCHING", lambda: M(sub(mig, "where c.user_id = p_viewer and c.purpose = 'WISHLIST_MATCHING') then\n    return null;", "where c.user_id = p_viewer and c.purpose = 'SHOW_PHOTO') then\n    return null;"))),
        ("envio público sem porta da descoberta", lambda: M(sub(mig, "  -- Nova solicitação cria exposição nova: só com a descoberta aberta (CI03A-D04).\n  if not public.network_discovery_open() then\n    return jsonb_build_object('status', 'DISCOVERY_CLOSED');\n  end if;\n", ""))),
        ("aceite público sem porta da descoberta", lambda: M(sub(mig, "  -- Aceite cria exposição nova (conexão): só com a descoberta aberta (CI03A-D04). O prazo não congela.\n  if not public.network_discovery_open() then\n    return jsonb_build_object('status', 'DISCOVERY_CLOSED');\n  end if;\n", ""))),
        ("histórico fechado com a descoberta", lambda: M(sub(mig, "  if p_box is null or p_box not in", "  if not public.network_discovery_open() then\n    return jsonb_build_object('status', 'DISCOVERY_CLOSED');\n  end if;\n  if p_box is null or p_box not in"))),
        ("aceite sem pendência efetiva", lambda: M(sub(mig, "  if public.network_request_status(r, v_uid) is distinct from 'PENDING' then\n    return jsonb_build_object('status', 'NOT_PENDING');\n  end if;\n  -- Destinatário", "  -- Destinatário"))),
        ("aceite sem disponibilidade", lambda: M(sub(mig, "join public.trade_availability ta on ta.physical_card_id = pc.id and ta.state = 'AVAILABLE'\n                   join public.inventory i on i.id = ta.inventory_id and i.id = pc.inventory_id\n                  where pc.card_variant_id = r.card_variant_id", "join public.inventory i on i.id = pc.inventory_id\n                  where pc.card_variant_id = r.card_variant_id"))),
        ("aceite sem idempotência", lambda: M(sub(mig, "  if r.status = 'ACCEPTED' then\n    select n.id into v_conn", "  if false then\n    select n.id into v_conn"))),
        ("aceite sem a condição apresentada", lambda: M(sub(mig, "\n                    and pc.condition_code = r.copy_condition) then", ") then"))),
        ("aceite pelo idioma do desejo", lambda: M(sub(mig, "and pc.language_id = r.copy_language_id", "and (r.wish_language_id is null or pc.language_id = r.wish_language_id)"))),
        ("V2.2 removida", lambda: harness_checks(sub(hz, "'id','V2.2'", "'id','V9.2'"), run, mig)),
        ("aceite exige só ACTIVE do destinatário", lambda: M(sub(mig, "not in ('ACTIVE', 'PAUSED')", "not in ('ACTIVE')"))),
        ("solicitante vê a recusa", lambda: M(sub(mig, "        when r.status = 'ACCEPTED' then 'ACCEPTED'\n        when r.status = 'CANCELLED' or r.entry_id is null then 'CANCELLED'", "        when r.status = 'ACCEPTED' then 'ACCEPTED'\n        when r.status = 'REFUSED' then 'REFUSED'\n        when r.status = 'CANCELLED' or r.entry_id is null then 'CANCELLED'"))),
        ("lista com data de resposta", lambda: M(sub(mig, "           'expires_at', pg.expires_at,\n", "           'expires_at', pg.expires_at,\n           'responded_at', pg.responded_at,\n"))),
        ("notificação de recusa", lambda: M(sub(mig, "     set status = 'REFUSED', responded_at = pg_catalog.clock_timestamp()\n   where q.id = r.id;", "     set status = 'REFUSED', responded_at = pg_catalog.clock_timestamp()\n   where q.id = r.id;\n  insert into public.network_notification (recipient_id, kind, request_id) values (r.requester_id, 'REQUEST_REFUSED', r.id);"))),
        ("leitura escreve", lambda: M(sub(mig, "  return jsonb_build_object('status', 'OK', 'connections'", "  update public.network_notification nt set read_at = now() where nt.recipient_id = v_uid;\n  return jsonb_build_object('status', 'OK', 'connections'"))),
        ("tabela sem RLS", lambda: M(sub(mig, "alter table public.network_notification enable row level security;\n", ""))),
        ("tabela aberta", lambda: M(sub(mig, "revoke all on table public.network_connection from authenticated;", "grant select on table public.network_connection to authenticated;"))),
        ("núcleo aberto", lambda: M(sub(mig, "revoke all on function public.network_request_send_core(uuid, uuid, uuid, uuid) from authenticated;\n", ""))),
        ("grant a anon", lambda: M(sub(mig, "grant execute on function public.list_my_connections(integer, integer) to authenticated;", "grant execute on function public.list_my_connections(integer, integer) to anon;"))),
        ("pública sem definer", lambda: M(sub(mig, "returns jsonb\nlanguage plpgsql\nvolatile\nsecurity definer\nset search_path = ''\nas $fn$\ndeclare\n  v_uid uuid := auth.uid();\nbegin\n  if v_uid is null then\n    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';\n  end if;\n  if public.network_connection_suspended() then\n    return jsonb_build_object('status', 'SUSPENDED');\n  end if;\n  -- Nova", "returns jsonb\nlanguage plpgsql\nvolatile\nset search_path = ''\nas $fn$\ndeclare\n  v_uid uuid := auth.uid();\nbegin\n  if v_uid is null then\n    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';\n  end if;\n  if public.network_connection_suspended() then\n    return jsonb_build_object('status', 'SUSPENDED');\n  end if;\n  -- Nova"))),
        ("escreve na 5423", lambda: M(sub(mig, "  return jsonb_build_object('status', 'SENT', 'request_id', v_id);\nend", "  delete from public.network_trade_match m where m.viewer_id = v_uid;\n  return jsonb_build_object('status', 'SENT', 'request_id', v_id);\nend"))),
        ("faixa sem k = 5", lambda: M(sub(mig, "and nm.n >= 5", "and nm.n >= 1"))),
        ("faixa nas Enviadas", lambda: M(sub(mig, "case when p_box = 'RECEIVED' and pg.shown = 'PENDING' then (\n", "case when pg.shown in ('PENDING', 'AWAITING') then (\n"))),
        ("lista com município", lambda: M(sub(mig, "           'card', public.network_request_card(pg.card_variant_id, pg.copy_language_id, pg.copy_condition),\n           'connection_id', case when pg.shown = 'ACCEPTED'", "           'municipality', null,\n           'card', public.network_request_card(pg.card_variant_id, pg.copy_language_id, pg.copy_condition),\n           'connection_id', case when pg.shown = 'ACCEPTED'"))),
        ("purga de 9 dias", lambda: M(sub(mig, "coalesce(q.closed_at, q.expires_at)) < v_now - interval '90 days'", "coalesce(q.closed_at, q.expires_at)) < v_now - interval '9 days'"))),
        ("purga apaga aceita com conexão ativa", lambda: M(sub(mig, "n.ended_at is not null and n.ended_at < v_now - interval '90 days'", "true"))),
        ("sem agendamento", lambda: M(sub(mig, "select cron.schedule(", "select now() is null and cron.schedule("))),
        ("envio volta a apagar", lambda: M(sub(mig, "  return jsonb_build_object('status', 'SENT', 'request_id', v_id);\nend", "  delete from public.network_connection_request q where q.requester_id = v_uid and q.created_at < v_now - interval '90 days';\n  return jsonb_build_object('status', 'SENT', 'request_id', v_id);\nend"))),
        ("rollback mantém o agendamento", lambda: rollback_checks(sub(rb, "select cron.unschedule('network-requests-daily-purge');\n", ""))),
        ("POST sem agendamento", lambda: gate_checks(pre, sub(post, "'agendamento', ", "'agendamento_x', "))),
        ("C1.3 removida", lambda: harness_checks(sub(hz, "'id','C1.3'", "'id','C9.3'"), run, mig)),
        ("suspensão ligada", lambda: M(sub(mig, "as $fn$\n  select false\n$fn$;", "as $fn$\n  select true\n$fn$;"))),
        ("modelo: recusa distinguível", lambda: (lambda f: (globals().__setitem__("requester_view", lambda st, c, n: ("REFUSED",) if st == "REFUSED" else f(st, c, n)), model_checks(), globals().__setitem__("requester_view", f))[1])(requester_view)),
        ("PRE com escrita", lambda: gate_checks(sub(pre, "'executor', current_user,", "'executor', current_user, 'x', (select nextval('s')),"), post)),
        ("POST sem tabelas privadas", lambda: gate_checks(pre, sub(post, "'tabelas_privadas', ", "'tabelas_x', "))),
        ("POST sem chave md5", lambda: gate_checks(pre, sub(post, "'tabelas_base_md5', ", "'tabelas_x', "))),
        ("rollback derruba a 5423", lambda: rollback_checks(sub(rb, "drop table public.network_connection_request;", "drop table public.network_connection_request;\ndrop table public.network_trade_match;"))),
        ("rollback apaga dado", lambda: rollback_checks(sub(rb, "commit;", "delete from public.network_trade_match;\ncommit;"))),
        ("harness sem abortamento final", lambda: harness_checks(sub(hz, "    execute 'reset role';\n    raise exception 'MS911' using errcode = 'P0001';\n  exception when others then", "    execute 'reset role';\n  exception when others then"), run, mig)),
        ("harness com COMMIT", lambda: harness_checks(sub(hz, "create temp table wh5911_out", "commit;\ncreate temp table wh5911_out"), run, mig)),
        ("escrita fora do subbloco", lambda: harness_checks(sub(hz, "  -- G. Fundação da CI-04a intacta", "  delete from public.network_notification;\n  -- G. Fundação da CI-04a intacta"), run, mig)),
        ("núcleo fora do subbloco", lambda: harness_checks(sub(hz, "  -- G. Fundação da CI-04a intacta", "  perform pg_temp.wh_5911_send(gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), gen_random_uuid());\n  -- G. Fundação da CI-04a intacta"), run, mig)),
        ("helper de envio diferente da pública", lambda: harness_checks(sub(hz, "  v := public.network_request_send_core(p_viewer, p_entry, p_ref, p_key);", "  v := public.network_request_send_core(p_viewer, p_entry, p_ref, gen_random_uuid());"), run, mig)),
        ("helper de aceite diferente da pública", lambda: harness_checks(sub(hz, "  v := public.network_request_accept_core(p_viewer, p_id);", "  v := public.network_request_accept_core(p_id, p_viewer);"), run, mig)),
        ("R1.1 removida", lambda: harness_checks(sub(hz, "'id','R1.1'", "'id','R9.9'"), run, mig)),
        ("total esperado 49", lambda: harness_checks(sub(hz, "v_expected integer := 50;", "v_expected integer := 49;"), run, mig)),
        ("md5 de corpo 5424 trocado", lambda: harness_checks(hz.replace(B.md5s(mig)["network_request_send_core"], "0" * 32, 1), run, mig)),
        ("md5 da 5423 trocado", lambda: harness_checks(sub(hz, "'574810035599defb994fecbb45450f5f'", "'00000000000000000000000000000000'"), run, mig)),
        ("resíduo sem as notificações", lambda: harness_checks(hz.replace(", (select count(*) from public.network_notification)]", "]"), run, mig)),
        ("envio público direto", lambda: harness_checks(sub(hz, "  -- G. Fundação da CI-04a intacta", "  perform public.send_my_connection_request(gen_random_uuid(), gen_random_uuid(), gen_random_uuid());\n  -- G. Fundação da CI-04a intacta"), run, mig)),
        ("tabela persistente", lambda: harness_checks(sub(hz, "create temp table wh5911_out (kind text not null, j jsonb not null) on commit drop;", "create table wh5911_out (kind text not null, j jsonb not null);"), run, mig)),
        ("papel de sessão", lambda: harness_checks(sub(hz, "execute 'set local role authenticated';", "execute 'set role authenticated';"), run, mig)),
        ("RUN com sentinela de outro harness", lambda: run_checks(hz, run.replace("'C3ROK'", "'C4TOK'"))),
        ("RUN sem trava de COMMIT", lambda: run_checks(hz, run.replace("deferrable initially deferred", ""))),
        ("RUN sem recusa de tabelas não vazias", lambda: run_checks(hz, run.replace("'C2 T6: tabelas da 5424 não vazias — RECUSAR'", "'x'"))),
    ]
    detected = 0
    for name, fn in muts:
        if fn():
            detected += 1
        else:
            FAILS.append(f"mutação NÃO detectada: {name}")
    print(f"modelo (recusa silenciosa, 44º dia): {len(model_checks()) == 0 and 'PASS' or 'FAIL'} · harness 5911: "
          f"{len(harness_checks(hz, run, mig) + run_checks(hz, run)) == 0 and 'PASS' or 'FAIL'} "
          f"({B.EXPECTED} verificações, {len(REQUIREMENTS)} grupos de requisitos) · mutações detectadas: {detected}/{len(muts)}")
    if FAILS:
        print("STATIC CHECK CI-03a: FAIL")
        for f in FAILS:
            print("  -", f)
        return 1
    print("STATIC CHECK CI-03a: PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
