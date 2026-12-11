"""CI-03b — verificação estática da 5425, dos gates, do rollback, dos manifestos, do harness 5912 e da moldura, com
testes de mutação dos controles críticos (cada mutação PRECISA ser detectada) e um modelo executável da retenção e dos
estados da conversa. Sem parser PostgreSQL: regras textuais. Não conecta a banco algum.

Executar de qualquer pasta (só a biblioteca padrão do Python >= 3.8):  python -B static_check_ci03b.py
"""

from __future__ import annotations

import re
import sys
from datetime import datetime, timedelta
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_ci03b as B  # noqa: E402

FAILS: list[str] = []
BASE_WRITE_TABLES = ["network_opportunity_query", "network_opportunity_reveal", "network_opportunity_hidden",
                     "network_opportunity_view", "network_trade_match", "network_participation", "network_consent",
                     "trade_availability", "card_wishlist_entry", "physical_card", "network_connection_request",
                     "network_connection", "network_notification"]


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
    for name, sig in B.PUBLICS.items():
        h, b = header(mig, name), bodies.get(name, "")
        dsig = sig.replace("timestamp with time zone", "timestamptz")
        if "security definer" not in h or "set search_path = ''" not in h:
            e.append(f"{name}: sem security definer/search_path vazio")
        if not re.search(r"v_uid\s+uuid := auth\.uid\(\);", b):
            e.append(f"{name}: identidade não vem de auth.uid()")
        i_auth, i_susp = b.find("raise exception 'NOT_AUTHENTICATED'"), b.find("public.network_connection_suspended()")
        if not (0 <= i_auth < i_susp):
            e.append(f"{name}: ordem auth → suspensão ausente")
        if f"grant execute on function {dsig} to authenticated;" not in code:
            e.append(f"{name}: sem grant a authenticated")
        for role in ("public", "anon"):
            if f"revoke all on function {dsig} from {role};" not in code:
                e.append(f"{name}: falta revoke de {role}")
        if re.search(r"\b(admin|is_admin|service_role)\b", b):
            e.append(f"{name}: caminho administrativo")
    snd = bodies.get("send_my_message", "")
    i_d, i_c, i_core = snd.find("if not public.network_discovery_open() then"), snd.find("if not public.network_conversations_open() then"), snd.find("public.network_message_send_core(")
    if not (0 <= i_d < i_c < i_core):
        e.append("envio: núcleo sem as portas da descoberta e das conversas antes (CI03B-D03/§4)")
    for name in ("list_my_conversations", "list_my_messages", "mark_my_conversation_read", "hide_my_conversation",
                 "list_my_message_notifications", "mark_my_message_notifications_read"):
        b = bodies.get(name, "")
        if "network_discovery_open() then" in b or "network_conversations_open() then" in b:
            e.append(f"{name}: histórico próprio bloqueado pelo fechamento (contraria CI03B-D03)")
    for name in ("list_my_conversations", "list_my_messages", "list_my_message_notifications"):
        b = bodies.get(name, "")
        if re.search(r"\b(insert|update|delete)\b", b):
            e.append(f"{name}: leitura escreve")
        if ("if not exists (select 1 from public.network_participation p where p.user_id = v_uid and p.status <> 'LEFT') then\n"
                "    return jsonb_build_object('status', 'NOT_PARTICIPANT');") not in b:
            e.append(f"{name}: sem a porta de participação (quem saiu não lê)")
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
    if "select false" not in bodies.get("network_conversations_open", ""):
        e.append("conversas abertas antes dos novos Termos e Política")
    # D04: parâmetros.
    core = bodies.get("network_message_send_core", "")
    for need, why in (("c_hour   constant integer := 60;", "60 por hora"), ("c_minute constant integer := 20;", "20 por minuto"),
                      ("m.author_id = p_viewer and m.created_at > v_now - interval '1 hour') >= c_hour", "janela móvel de 1 h por conta"),
                      ("m.conversation_id = r.conversation_id and m.author_id = p_viewer\n             and m.created_at > v_now - interval '1 minute') >= c_minute", "janela de 1 min por conversa"),
                      ("char_length(p_body) not between 1 and 1000", "1..1000 caracteres"),
                      ("btrim(p_body) = ''", "não vazia"),
                      ("~ '[[:cntrl:]]'", "sem caracteres de controle"),
                      ("m.author_id = p_viewer and m.client_key = p_client_key", "idempotência pela chave"),
                      ("pg_catalog.hashtextextended('ci03b-send:' || p_viewer::text, 0)", "trava por autor"),
                      ("public.network_conversation_view(p_connection_id, null, p_viewer)", "estado canônico da conversa"),
                      ("if r.conv_state = 'PAUSED' then", "pausa"), ("if not r.sendable then", "envio só em ACTIVE")):
        if need not in core:
            e.append(f"envio sem {why}")
    if "check (char_length(body) between 1 and 1000 and btrim(body) <> '')" not in code:
        e.append("corpo não restrito na tabela")
    if "constraint uq_network_message_client_key unique (author_id, client_key)" not in code:
        e.append("sem unicidade da chave de idempotência")
    if re.search(r"(?i)\b(attachment|image|audio|location|latitude|url)\b", code.split("create table public.network_message")[1].split(");")[0]):
        e.append("mensagem com campo além de texto")
    # D03: estados.
    view = bodies.get("network_conversation_view", "")
    for need, why in (("if v_by_oth or v_left_m then\n    conv_state := 'CLOSED'; readable := false;", "bloqueado/quem saiu não lê"),
                      ("readable := v_end > pg_catalog.clock_timestamp() - interval '30 days'; sendable := false;", "encerrada: leitura 30 dias, sem envio"),
                      ("p.status = 'PAUSED') then\n    conv_state := 'PAUSED'; readable := true; sendable := false;", "pausa: só leitura para os dois"),
                      ("public.network_status_for(p_viewer) ->> 'status' is distinct from 'ACTIVE'\n        or public.network_status_for(v_other) ->> 'status' is distinct from 'ACTIVE'", "envio só com os dois ACTIVE"),
                      ("public.network_opportunity_blocked(v_other, p_viewer)", "gancho do bloqueio (5422)"),
                      ("public.network_request_left(v_other, v_since)", "saída (5424)")):
        if need not in view:
            e.append(f"estados sem {why}")
    # D01: retenção.
    purge = bodies.get("network_message_purge", "")
    for need, why in (("x.closed_at < v_now - interval '90 days'", "encerrada: 90 dias"),
                      ("m.created_at < v_now - interval '12 months'", "12 meses por mensagem"),
                      ("having count(mm.hidden_before) = 2", "apagada pelos dois")):
        if need not in purge:
            e.append(f"purga sem {why}")
    for name in ("list_my_conversations", "list_my_messages", "list_my_message_notifications"):
        if "m.created_at > pg_catalog.clock_timestamp() - interval '12 months'" not in bodies.get(name, ""):
            e.append(f"{name}: lê mensagens além de 12 meses")
        if "coalesce(mi.hidden_before" not in bodies.get(name, "") and "coalesce(v_hidden" not in bodies.get(name, ""):
            e.append(f"{name}: ignora 'apagar para mim'")
    if (f"select cron.schedule(\n  '{B.CRON_JOB}',\n  '{B.CRON_SCHEDULE}',\n  $cron${B.CRON_COMMAND}$cron$\n)" not in code
            or f"j.command = '{B.CRON_COMMAND.replace(chr(39), chr(39) * 2)}'" not in code):
        e.append("retenção sem o agendamento diário conferido")
    # Exclusão da conta (achado A, v1.1): anonimiza sem destruir o histórico legítimo do outro participante.
    msg_t = code.split("create table public.network_message")[1].split(");")[0]
    conv_t = code.split("create table public.network_conversation (")[1].split(");")[0]
    mem_t = code.split("create table public.network_conversation_member")[1].split(");")[0]
    if ("constraint fk_network_message_author foreign key (author_id)\n    references auth.users (id) on update restrict on delete set null," not in msg_t
            or "author_id       uuid        null," not in msg_t):
        e.append("exclusão da conta apaga as mensagens do titular (autor deve virar null)")
    if "author_side     text        not null," not in msg_t or "check (author_side in ('LOW', 'HIGH'))" not in msg_t:
        e.append("sem autoria funcional pelo lado")
    for side in ("low", "high"):
        if (f"constraint fk_network_conversation_user_{side} foreign key (user_{side})\n    references auth.users (id) on update restrict on delete set null," not in conv_t
                or not re.search(rf"\buser_{side}\s+uuid\s+null,", conv_t)):
            e.append(f"lado {side} da conversa não é anonimizado na exclusão da conta")
    if "connection_key  uuid        not null," not in conv_t or "unique (connection_key)" not in conv_t:
        e.append("sem chave pública estável (connection_key)")
    if "on delete cascade" in conv_t or "references public.network_connection (id) on update restrict on delete set null" not in conv_t:
        e.append("conversa apagada junto com a conexão ou a conta")
    if "references auth.users (id) on update restrict on delete cascade" not in mem_t:
        e.append("estado do titular excluído permanece")
    for need, why in (("x.connection_key = p_connection_id", "chave pública pela connection_key"),
                      ("if p_viewer is distinct from v_low and p_viewer is distinct from v_high then\n    return;", "participante pelos lados (com lado anonimizado)"),
                      ("  if v_other is null then\n    -- Conta do outro participante excluída: encerrada, sem envio; leitura por 30 dias para quem fica.\n"
                       "    v_end := coalesce(v.closed_at, c.ended_at, pg_catalog.clock_timestamp());\n"
                       "    conv_state := 'CLOSED'; readable := v_end > pg_catalog.clock_timestamp() - interval '30 days'; sendable := false;",
                       "conta do outro excluída: CLOSED, 30 dias, sem envio")):
        if need not in view:
            e.append(f"estados sem {why}")
    if view.find("if v_other is null then") > view.find("public.network_opportunity_blocked(v_other"):
        e.append("ganchos chamados com o outro anonimizado")
    if "values (v_conv, p_viewer, r.viewer_side, p_client_key, p_body, v_now)" not in core:
        e.append("mensagem sem o lado do autor")
    if ("x.user_low is null or x.user_high is null" not in purge
            or "delete from public.network_conversation x where x.user_low is null and x.user_high is null;" not in purge):
        e.append("purga sem encerramento/exclusão por conta excluída")
    for name in ("list_my_conversations", "list_my_messages", "list_my_message_notifications", "mark_my_message_notifications_read"):
        b = bodies.get(name, "")
        if re.search(r"author_id\s*(<>|=)\s*v_uid|x\.connection_id\s*(=|is not null)", b):
            e.append(f"{name}: autoria/chave pela identidade ou pela conexão (some com a exclusão da conta)")
    if "'mine', pg.author_side = r.viewer_side" not in bodies.get("list_my_messages", ""):
        e.append("'mine' não é pelo lado")
    for name in ("list_my_conversations", "list_my_message_notifications"):
        if "m.author_side <> mi.viewer_side" not in bodies.get(name, ""):
            e.append(f"{name}: não lidas não são pelo lado")
    # D05: N3 sem conteúdo e com contadores separados; leitura da notificação não lê mensagens.
    notes = bodies.get("list_my_message_notifications", "")
    out = block(notes, "select (select coalesce(jsonb_agg(jsonb_build_object(", "into v_items")
    if not out or "body" in out:
        e.append("N3 expõe conteúdo")
    if "'unread_notifications', v_notes, 'unread_messages', v_msgs" not in notes:
        e.append("N3 sem contadores separados")
    if "last_read_at" in bodies.get("mark_my_message_notifications_read", "").split("set", 1)[-1].split("where", 1)[0]:
        e.append("marcar notificação lê as mensagens")
    conv = bodies.get("list_my_conversations", "")
    if "'body'" in conv or "m.body" in conv:
        e.append("lista de conversas com prévia de conteúdo")
    if "note_read_at = pg_catalog.clock_timestamp()" not in bodies.get("mark_my_conversation_read", ""):
        e.append("ler a conversa não encerra a N3")
    # Nada da 5409/5422/5423/5424 é escrito.
    for t in BASE_WRITE_TABLES:
        if re.search(rf"(?i)\b(insert\s+into|update|delete\s+from)\s+public\.{t}\b", code):
            e.append(f"escreve em {t}")
    return e

def gate_checks(pre: str, post: str) -> list[str]:
    e = [f"PRE: {x}" for x in gate_errors(pre)] + [f"POST: {x}" for x in gate_errors(post)]
    keys = lambda s: set(re.findall(r"^\s*'([a-z0-9_]+)',", s, re.M))  # noqa: E731
    kp, kq = keys(pre), keys(post)
    for k in ("nao_aplicada", "fundacao", "pg_cron_presente", "sem_agendamento", "descoberta_fechada", "wishlist_matching_nao_publicado"):
        if k not in kp:
            e.append(f"PRE sem {k}")
    for k in ("aplicada", "tabelas_privadas", "tabelas_vazias", "corpos_conferem", "publicas_so_authenticated", "exclusao_anonimiza",
              "internas_fechadas", "definer_so_publicas", "search_path_vazio", "sem_sobrecarga", "agendamento", "descoberta_fechada",
              "conversas_fechadas", "wishlist_matching_nao_publicado"):
        if k not in kq:
            e.append(f"POST sem {k}")
    if "network_conversations_open" in re.sub(r"'(?:[^']|'')*'", "''", strip_comments(pre)):
        e.append("PRE chama função que ainda não existe")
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
        e.append("rollback não derruba exatamente as 11 funções da 5425")
    if f"select cron.unschedule('{B.CRON_JOB}');" not in code:
        e.append("rollback não remove o agendamento")
    if tables != ["public.network_message", "public.network_conversation_member", "public.network_conversation"]:
        e.append("rollback não derruba exatamente as 3 tabelas na ordem")
    if re.search(r"(?i)\b(insert|update|delete|alter|grant|revoke|truncate)\b", code) or code.count("cron.") != 1:
        e.append("rollback escreve além dos drops")
    return e


def manifest_checks() -> list[str]:
    e = []
    if not B.SUMS.is_file() or B.SUMS.read_text(encoding="utf-8") != B.sums_text():
        e.append("PACKAGE_SHA256SUMS.txt desatualizado (rodar build_ci03b.py)")
    want = {B.MANIFEST: [(B.PRE.name, "gate"), (B.MIG.name, "write"), (B.POST.name, "gate")],
            B.RB_MANIFEST: [(B.POST.name, "gate"), (B.RB.name, "write"), (B.PRE.name, "gate")],
            B.H_MANIFEST: [(B.POST.name, "gate"), (B.RUN.name, "write")],
            B.H_AFTER: [(B.POST.name, "gate")],
            B.H_AFTER_V12: [(B.POST.name, "gate")]}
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

REQUIREMENTS = {
    "conexão inexistente/não aceita e estranho": ["M1.4", "P1.1"],
    "envio e conversa criada na primeira mensagem": ["M1.1"],
    "idempotência": ["M1.2"],
    "comprimento e só texto": ["M1.3"],
    "limites (60/h por conta, 20/min por conversa)": ["L1.1", "L1.2"],
    "não lidas": ["U1.1"],
    "N3: uma por conversa, rearmável, contadores separados, sem conteúdo": ["N3.1", "N3.2", "N3.3"],
    "privacidade e isolamento": ["P1.1", "P1.2", "0.2"],
    "pausa": ["S1.1"],
    "saída": ["S2.1"],
    "conexão encerrada / bloqueio (30 dias)": ["S3.1"],
    "descoberta fechada": ["D1.1"],
    "apagar para mim": ["H1.1"],
    "retenção (12 meses, 90 dias, apagada pelos dois)": ["R1.1", "R1.2", "R1.3"],
    "regressão N1/N2 e CI-03a": ["G1.1", "N3.2"],
    "estrutura, fixture e resíduo": ["0.1", "F.1", "99.1"],
    "exclusão da conta: contexto legítimo do outro preservado": ["A1.1"],
    "exclusão da conta: anonimização dos dados do titular": ["A1.2"],
    "exclusão da conta: retenção e purga após o encerramento": ["A1.3"],
    "exclusão da conta: compatível com a preservação de evidências (CI-03c)": ["A1.4"],
}
HELPER_CALLS_OUTSIDE = {"wh_5912_call", "wh_5912_validate"}

def _calls(text: str, mapping: dict[str, str]) -> list[str]:
    out = []
    for fn, args in re.findall(r"public\.(network_message_send_core)\(([^;]*)\);", text):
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
    v = body_[body_.find("create or replace function pg_temp.wh_5912_validate()"):]
    i0 = v.find("\n  begin\n")
    i1 = v.find("\n  exception when others then\n    if sqlerrm <> 'MS912' then")
    if i0 < 0 or i1 < 0:
        e.append("harness: subbloco desfeito ausente")
    else:
        outside = re.sub(r"'(?:[^']|'')*'", "''", v[:i0] + v[i1:])
        inside = v[i0:i1]
        if re.search(r"(?i)\b(insert\s+into|update\s+[\w.]+\s+\w*\s*set|delete\s+from)\b", outside):
            e.append("harness: escrita fora do subbloco desfeito")
        calls = set(re.findall(r"pg_temp\.(wh_5912_\w+)\(", outside)) - HELPER_CALLS_OUTSIDE
        if calls:
            e.append(f"harness: helpers chamados fora do subbloco: {sorted(calls)}")
        if re.search(r"public\.network_message_send_core\(|public\.network_message_purge\(", outside):
            e.append("harness: núcleo chamado fora do subbloco")
        if not re.search(r"raise exception 'MS912' using errcode = 'P0001';\s*$", inside.rstrip()):
            e.append("harness: subbloco não termina no abortamento intencional MS912")
        if "res := res || jsonb_build_object('id','X.1','ok', false" not in v[i1:]:
            e.append("harness: erro inesperado não vira falha X.1")
        if "wh_5912_call(null," not in v[:i0]:
            e.append("harness: 0.2 sem chamada sem identidade")
    if "    delete from auth.users u where u.id = u_f;" not in body_ or "    delete from auth.users u where u.id in (u_a, u_b);" not in body_:
        e.append("harness: exclusão da conta não exercitada")
    # X1-HARNESS-FIX-01: toda exclusão de conta de fixture é precedida da remoção do inventário provisionado pelo trigger
    # 5002 (FK RESTRICT inventory.owner_user_id), como na P1/5417 — e só dos usuários de fixture excluídos logo a seguir.
    dels = re.findall(r"delete from auth\.users u where u\.id (= u_f|in \(u_a, u_b\));", body_)
    for d in dels:
        who = "= u_f" if d == "= u_f" else "in (u_a, u_b)"
        if f"    delete from public.inventory i\n    where i.owner_user_id {who};\n    delete from auth.users u where u.id {who};" not in body_:
            e.append(f"harness: exclusão de conta ({who}) sem remover antes o inventário (FK RESTRICT, 23503)")
    if len(re.findall(r"delete from public\.inventory\b", body_)) != len(dels) or len(dels) != 2:
        e.append("harness: remoção de inventário fora das duas exclusões de conta de fixture")
    if len(re.findall(r"delete from auth\.users\b", body_)) != 2:
        e.append("harness: exclusão em auth.users além das duas de fixture")
    # Envio público só por wh_5912_call (com a descoberta fechada).
    for line in body_.splitlines():
        if re.search(r"public\.send_my_message\((?!uuid)", line) and "wh_5912_call(" not in line:
            e.append("harness: envio público fora de wh_5912_call")
    # Composição dos helpers = corpos das públicas depois das portas.
    def helper(name: str) -> str:
        m = re.search(rf"create or replace function pg_temp\.{name}\(.*?\$(\w)\$(.*?)\$\1\$;", body_, re.S)
        return m.group(2) if m else ""
    bodies = B.bodies(mig)
    pub_map = {"v_uid": "P", "p_connection_id": "C", "p_body": "B", "p_client_key": "K"}
    hlp_map = {"p_viewer": "P", "p_conn": "C", "p_body": "B", "p_key": "K"}
    pub_send = _calls(bodies.get("send_my_message", "").replace("return public.", "x := public."), pub_map)
    if not pub_send or _calls(helper("wh_5912_send"), hlp_map) != pub_send:
        e.append("harness: wh_5912_send não repete a composição de send_my_message")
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
            e.append("RUN 5912 difere do gerador (moldura + harness byte a byte)")
    except SystemExit as x:
        e.append(f"moldura: {x}")
    s = strip_comments(run)
    if re.search(r"(?im)^\s*(begin|commit|rollback)\s*;|^\s*set\s+session\b", s):
        e.append("RUN: controle de transação")
    if s.count("raise exception using") != 1 or f"'{B.SENTINEL_OK}'" not in s or f"'{B.SENTINEL_NO}'" not in s:
        e.append("RUN: sentinela única C3COK/C3CNO ausente")
    if re.search(r"C2A(OK|NO)|C4M(OK|NO)|C4T(OK|NO)|C3R(OK|NO)|wh_5905|wh_5909|wh_5910|wh_5911", run):
        e.append("RUN: sentinela/nome de outro harness")
    for need in ("constraint c2_trap_fk references c2_trap_parent (id) deferrable initially deferred",
                 "'C2 T6: tabelas da 5425 não vazias — RECUSAR'", "'C2 T6: 5424 ou 5425 ausente — RECUSAR'",
                 "'C2 T6: descoberta ou conversas abertas, ou WISHLIST_MATCHING publicado — RECUSAR'",
                 f"v_total = {B.EXPECTED} and v_passes = {B.EXPECTED}", "SET TRANSACTION READ WRITE;"):
        if need not in run:
            e.append(f"RUN sem: {need[:50]}")
    return e


# ---------------------------------------------------------------- modelo executável: visão do solicitante e espera

# ---------------------------------------------------------------- modelo executável: retenção e estados
def visible(created_days_ago: float, hidden_days_ago: float | None, ended_days_ago: float | None) -> bool:
    """Espelho de list_my_messages: 12 meses por mensagem, 'apagar para mim', 30 dias de leitura após o encerramento."""
    if created_days_ago >= 365:
        return False
    if hidden_days_ago is not None and created_days_ago >= hidden_days_ago:
        return False
    if ended_days_ago is not None and ended_days_ago >= 30:
        return False
    return True


def purged(created_days_ago: float, hidden_a: float | None, hidden_b: float | None, closed_days_ago: float | None) -> bool:
    """Espelho de network_message_purge."""
    if closed_days_ago is not None and closed_days_ago > 90:
        return True
    if created_days_ago > 365:
        return True
    if hidden_a is not None and hidden_b is not None and created_days_ago >= max(hidden_a, hidden_b):
        return True
    return False


def after_deletion(days_since_closed: float, both_deleted: bool) -> tuple[bool, bool]:
    """Espelho da v1.1: conta do outro excluída → (quem fica lê?, excluída fisicamente?)."""
    if both_deleted:
        return False, True
    return days_since_closed < 30, days_since_closed > 90


def model_checks() -> list[str]:
    e = []
    if after_deletion(0, False) != (True, False) or after_deletion(31, False) != (False, False) or after_deletion(91, False) != (False, True):
        e.append("modelo: exclusão da conta (30 dias de leitura, 90 de base)")
    if after_deletion(0, True) != (False, True):
        e.append("modelo: sem participantes, exclusão imediata")
    if not visible(364, None, None) or visible(366, None, None):
        e.append("modelo: janela de 12 meses")
    if visible(10, 5, None) or not visible(2, 5, None):
        e.append("modelo: apagar para mim")
    if not visible(1, None, 29) or visible(1, None, 31):
        e.append("modelo: 30 dias de leitura")
    if not purged(1, None, None, 91) or purged(1, None, None, 89):
        e.append("modelo: 90 dias após o encerramento")
    if purged(10, 5, None, None) or not purged(10, 5, 3, None) or purged(4, 5, 3, None):
        e.append("modelo: apagada pelos dois")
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
    for name, t in (("5425", mig), ("PRE", pre), ("POST", post), ("ROLLBACK", rb), ("harness", hz), ("RUN", run)):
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
        ("120 por hora", lambda: M(sub(mig, "c_hour   constant integer := 60;", "c_hour   constant integer := 120;"))),
        ("40 por minuto", lambda: M(sub(mig, "c_minute constant integer := 20;", "c_minute constant integer := 40;"))),
        ("limite por minuto global", lambda: M(sub(mig, "m.conversation_id = r.conversation_id and m.author_id = p_viewer\n             and m.created_at > v_now - interval '1 minute') >= c_minute", "m.author_id = p_viewer\n             and m.created_at > v_now - interval '1 minute') >= c_minute"))),
        ("2.000 caracteres", lambda: M(sub(mig, "char_length(p_body) not between 1 and 1000", "char_length(p_body) not between 1 and 2000"))),
        ("aceita só espaços", lambda: M(sub(mig, " or btrim(p_body) = ''\n", "\n"))),
        ("aceita controle", lambda: M(sub(mig, " ~ '[[:cntrl:]]' then", " ~ '[^[:print:][:space:]]' and false then"))),
        ("sem idempotência", lambda: M(sub(mig, "m.author_id = p_viewer and m.client_key = p_client_key", "false"))),
        ("envio sem estado canônico", lambda: M(sub(mig, "  if not r.sendable then\n    return jsonb_build_object('status', 'UNAVAILABLE');\n  end if;\n\n  v_now", "\n  v_now"))),
        ("pausa permite envio", lambda: M(sub(mig, "conv_state := 'PAUSED'; readable := true; sendable := false;", "conv_state := 'PAUSED'; readable := true; sendable := true;"))),
        ("encerrada lê 90 dias", lambda: M(sub(mig, "readable := v_end > pg_catalog.clock_timestamp() - interval '30 days'; sendable := false;", "readable := v_end > pg_catalog.clock_timestamp() - interval '90 days'; sendable := false;"))),
        ("bloqueado lê", lambda: M(sub(mig, "if v_by_oth or v_left_m then\n    conv_state := 'CLOSED'; readable := false;", "if v_by_oth or v_left_m then\n    conv_state := 'CLOSED'; readable := true;"))),
        ("envio com o outro em atenção", lambda: M(sub(mig, "\n        or public.network_status_for(v_other) ->> 'status' is distinct from 'ACTIVE'", ""))),
        ("envio sem porta das conversas", lambda: M(sub(mig, "  if not public.network_conversations_open() then\n    return jsonb_build_object('status', 'CONVERSATIONS_CLOSED');\n  end if;\n", ""))),
        ("envio sem porta da descoberta", lambda: M(sub(mig, "  -- Nova mensagem cria exposição nova: só com a descoberta aberta e as conversas liberadas (Termos e Política).\n  if not public.network_discovery_open() then\n    return jsonb_build_object('status', 'DISCOVERY_CLOSED');\n  end if;\n", ""))),
        ("conversas abertas", lambda: M(sub(mig, "create function public.network_conversations_open()\nreturns boolean\nlanguage sql\nimmutable\nset search_path = ''\nas $fn$\n  select false", "create function public.network_conversations_open()\nreturns boolean\nlanguage sql\nimmutable\nset search_path = ''\nas $fn$\n  select true"))),
        ("histórico bloqueado pelo fechamento", lambda: M(sub(mig, "  if p_limit is null or p_limit not between 1 and 100 then", "  if not public.network_discovery_open() then\n    return jsonb_build_object('status', 'DISCOVERY_CLOSED');\n  end if;\n  if p_limit is null or p_limit not between 1 and 100 then"))),
        ("quem saiu lê", lambda: M(sub(mig, "  if p_limit is null or p_limit not between 1 and 100 then\n    raise exception 'INVALID_PAGE' using errcode = '22023';\n  end if;\n  if not exists (select 1 from public.network_participation p where p.user_id = v_uid and p.status <> 'LEFT') then\n    return jsonb_build_object('status', 'NOT_PARTICIPANT');\n  end if;", "  if p_limit is null or p_limit not between 1 and 100 then\n    raise exception 'INVALID_PAGE' using errcode = '22023';\n  end if;"))),
        ("retenção de 24 meses", lambda: M(sub(mig, "m.created_at < v_now - interval '12 months'", "m.created_at < v_now - interval '24 months'"))),
        ("leitura além de 12 meses", lambda: M(sub(mig, "       and m.created_at > pg_catalog.clock_timestamp() - interval '12 months'\n       and (p_before", "       and (p_before"))),
        ("encerrada 180 dias", lambda: M(sub(mig, "x.closed_at < v_now - interval '90 days'", "x.closed_at < v_now - interval '180 days'"))),
        ("apagar para mim apaga do outro", lambda: M(sub(mig, "having count(mm.hidden_before) = 2", "having count(mm.hidden_before) >= 1"))),
        ("sem agendamento", lambda: M(sub(mig, "select cron.schedule(", "select now() is null and cron.schedule("))),
        ("N3 com conteúdo", lambda: M(sub(mig, "                   'kind', 'MESSAGE_RECEIVED',", "                   'kind', 'MESSAGE_RECEIVED',\n                   'body', (select max(m.body) from public.network_message m where m.conversation_id = u.id),"))),
        ("marcar N3 lê mensagens", lambda: M(sub(mig, "     set note_read_at = pg_catalog.clock_timestamp()\n   where mm.user_id = v_uid", "     set note_read_at = pg_catalog.clock_timestamp(), last_read_at = pg_catalog.clock_timestamp()\n   where mm.user_id = v_uid"))),
        ("lista com prévia", lambda: M(sub(mig, "           'last_message_at', pg.last_at,", "           'last_message_at', pg.last_at,\n           'preview', (select max(m.body) from public.network_message m where m.conversation_id = pg.id),"))),
        ("caminho administrativo", lambda: M(sub(mig, "  v_open := public.network_discovery_open() and public.network_conversations_open();", "  v_open := public.network_discovery_open() and public.network_conversations_open() or public.is_admin();"))),
        ("tabela sem RLS", lambda: M(sub(mig, "alter table public.network_message enable row level security;\n", ""))),
        ("tabela aberta", lambda: M(sub(mig, "revoke all on table public.network_message from authenticated;", "grant select on table public.network_message to authenticated;"))),
        ("núcleo aberto", lambda: M(sub(mig, "revoke all on function public.network_message_send_core(uuid, uuid, text, uuid) from authenticated;\n", ""))),
        ("grant a anon", lambda: M(sub(mig, "grant execute on function public.list_my_messages(uuid, timestamptz, integer) to authenticated;", "grant execute on function public.list_my_messages(uuid, timestamptz, integer) to anon;"))),
        ("conta excluída apaga as mensagens", lambda: M(sub(mig, "  constraint fk_network_message_author foreign key (author_id)\n    references auth.users (id) on update restrict on delete set null,", "  constraint fk_network_message_author foreign key (author_id)\n    references auth.users (id) on update restrict on delete cascade,"))),
        ("conta excluída bloqueada (restrict)", lambda: M(sub(mig, "  constraint fk_network_conversation_user_low foreign key (user_low)\n    references auth.users (id) on update restrict on delete set null,", "  constraint fk_network_conversation_user_low foreign key (user_low)\n    references auth.users (id) on update restrict on delete restrict,"))),
        ("lado do titular obrigatório", lambda: M(sub(mig, "  user_low        uuid        null,", "  user_low        uuid        not null,"))),
        ("lado do titular sem FK", lambda: M(sub(mig, "  constraint fk_network_conversation_user_high foreign key (user_high)\n    references auth.users (id) on update restrict on delete set null,\n", ""))),
        ("estado do titular permanece", lambda: M(sub(mig, "    references auth.users (id) on update restrict on delete cascade\n);", "    references auth.users (id) on update restrict on delete set null\n);"))),
        ("sem lado do autor", lambda: M(sub(mig, "  constraint chk_network_message_side check (author_side in ('LOW', 'HIGH')),", ""))),
        ("'mine' pela identidade", lambda: M(sub(mig, "'mine', pg.author_side = r.viewer_side,", "'mine', pg.author_id = v_uid,"))),
        ("não lidas pela identidade", lambda: M(sub(mig, "             where m.conversation_id = mi.id and m.author_side <> mi.viewer_side", "             where m.conversation_id = mi.id and m.author_id <> v_uid"))),
        ("chave pela conexão apagável", lambda: M(sub(mig, "    select * into v from public.network_conversation x where x.connection_key = p_connection_id;", "    select * into v from public.network_conversation x where x.connection_id = p_connection_id;"))),
        ("lista some sem conexão", lambda: M(sub(mig, "     where mm.user_id = v_uid and w.readable\n  ),\n  visible", "     where mm.user_id = v_uid and w.readable and x.connection_id is not null\n  ),\n  visible"))),
        ("outro excluído: leitura sem prazo", lambda: M(sub(mig, "    conv_state := 'CLOSED'; readable := v_end > pg_catalog.clock_timestamp() - interval '30 days'; sendable := false;\n    o_ended_at := v_end;\n    return next;", "    conv_state := 'CLOSED'; readable := true; sendable := false;\n    o_ended_at := v_end;\n    return next;"))),
        ("outro excluído: quem fica perde tudo", lambda: M(sub(mig, "  if p_viewer is distinct from v_low and p_viewer is distinct from v_high then\n    return;", "  if v_low is null or v_high is null or (p_viewer is distinct from v_low and p_viewer is distinct from v_high) then\n    return;"))),
        ("purga sem participantes mantém", lambda: M(sub(mig, "  delete from public.network_conversation x where x.user_low is null and x.user_high is null;\n", ""))),
        ("purga não data o encerramento por exclusão", lambda: M(sub(mig, "x.connection_id is null or x.user_low is null or x.user_high is null", "x.connection_id is null"))),
        ("POST sem anonimização", lambda: gate_checks(pre, sub(post, "'exclusao_anonimiza', ", "'exclusao_x', "))),
        ("harness sem exclusão da conta", lambda: harness_checks(sub(hz, "    delete from auth.users u where u.id = u_f;\n", ""), run, mig)),
        ("sem limpeza do inventário antes de excluir F", lambda: harness_checks(sub(hz, "    delete from public.inventory i\n    where i.owner_user_id = u_f;\n", ""), run, mig)),
        ("sem limpeza do inventário antes de excluir A e B", lambda: harness_checks(sub(hz, "    delete from public.inventory i\n    where i.owner_user_id in (u_a, u_b);\n", ""), run, mig)),
        ("limpeza de inventário de todos", lambda: harness_checks(sub(hz, "    delete from public.inventory i\n    where i.owner_user_id = u_f;\n", "    delete from public.inventory i;\n"), run, mig)),
        ("resíduo sem o inventário", lambda: harness_checks(hz.replace(", (select count(*) from public.inventory)]", "]"), run, mig)),
        ("A1.2 removida", lambda: harness_checks(sub(hz, "'id','A1.2'", "'id','A9.2'"), run, mig)),
        ("modelo: exclusão sem prazo", lambda: (lambda f: (globals().__setitem__("after_deletion", lambda d, b: (True, False)), model_checks(), globals().__setitem__("after_deletion", f))[1])(after_deletion)),
        ("escreve na 5424", lambda: M(sub(mig, "  return jsonb_build_object('status', 'SENT', 'message_id', v_id, 'created_at', v_now);\nend", "  update public.network_connection n set ended_at = null where n.id = p_connection_id;\n  return jsonb_build_object('status', 'SENT', 'message_id', v_id, 'created_at', v_now);\nend"))),
        ("modelo: 30 dias viram 31", lambda: (lambda f: (globals().__setitem__("visible", lambda c, h, e_: True if e_ is not None else f(c, h, e_)), model_checks(), globals().__setitem__("visible", f))[1])(visible)),
        ("PRE com escrita", lambda: gate_checks(sub(pre, "'executor', current_user,", "'executor', current_user, 'x', (select nextval('s')),"), post)),
        ("POST sem conversas fechadas", lambda: gate_checks(pre, sub(post, "'conversas_fechadas', ", "'conversas_x', "))),
        ("POST sem chave md5", lambda: gate_checks(pre, sub(post, "'tabelas_base_md5', ", "'tabelas_x', "))),
        ("rollback derruba a 5424", lambda: rollback_checks(sub(rb, "drop table public.network_conversation;", "drop table public.network_conversation;\ndrop table public.network_connection;"))),
        ("rollback mantém o agendamento", lambda: rollback_checks(sub(rb, f"select cron.unschedule('{B.CRON_JOB}');\n", ""))),
        ("harness sem abortamento final", lambda: harness_checks(sub(hz, "    execute 'reset role';\n    raise exception 'MS912' using errcode = 'P0001';\n  exception when others then", "    execute 'reset role';\n  exception when others then"), run, mig)),
        ("harness com COMMIT", lambda: harness_checks(sub(hz, "create temp table wh5912_out", "commit;\ncreate temp table wh5912_out"), run, mig)),
        ("escrita fora do subbloco", lambda: harness_checks(sub(hz, "  -- G. Fundações intactas", "  delete from public.network_message;\n  -- G. Fundações intactas"), run, mig)),
        ("núcleo fora do subbloco", lambda: harness_checks(sub(hz, "  -- G. Fundações intactas", "  perform pg_temp.wh_5912_send(gen_random_uuid(), gen_random_uuid(), 'x', gen_random_uuid());\n  -- G. Fundações intactas"), run, mig)),
        ("helper de envio diferente da pública", lambda: harness_checks(sub(hz, "  v := public.network_message_send_core(p_viewer, p_conn, p_body, p_key);", "  v := public.network_message_send_core(p_viewer, p_conn, p_body, gen_random_uuid());"), run, mig)),
        ("N3.2 removida", lambda: harness_checks(sub(hz, "'id','N3.2'", "'id','N9.2'"), run, mig)),
        ("total esperado 28", lambda: harness_checks(sub(hz, "v_expected integer := 29;", "v_expected integer := 28;"), run, mig)),
        ("md5 de corpo 5425 trocado", lambda: harness_checks(hz.replace(B.md5s(mig)["network_message_send_core"], "0" * 32, 1), run, mig)),
        ("md5 da 5424 trocado", lambda: harness_checks(sub(hz, "'d449ef8bb730c50540d415c6adc19177'", "'00000000000000000000000000000000'"), run, mig)),
        ("resíduo sem as mensagens", lambda: harness_checks(sub(hz, "(select count(*) from public.network_message), (select count(*) from public.inventory)]", "(select count(*) from public.inventory)]"), run, mig)),
        ("envio público direto", lambda: harness_checks(sub(hz, "  -- G. Fundações intactas", "  perform public.send_my_message(gen_random_uuid(), 'x', gen_random_uuid());\n  -- G. Fundações intactas"), run, mig)),
        ("tabela persistente", lambda: harness_checks(sub(hz, "create temp table wh5912_out (kind text not null, j jsonb not null) on commit drop;", "create table wh5912_out (kind text not null, j jsonb not null);"), run, mig)),
        ("RUN com sentinela de outro harness", lambda: run_checks(hz, run.replace("'C3COK'", "'C3ROK'"))),
        ("RUN sem trava de COMMIT", lambda: run_checks(hz, run.replace("deferrable initially deferred", ""))),
        ("RUN sem recusa de tabelas não vazias", lambda: run_checks(hz, run.replace("'C2 T6: tabelas da 5425 não vazias — RECUSAR'", "'x'"))),
    ]
    detected = 0
    for name, fn in muts:
        if fn():
            detected += 1
        else:
            FAILS.append(f"mutação NÃO detectada: {name}")
    print(f"modelo (retenção e leitura): {len(model_checks()) == 0 and 'PASS' or 'FAIL'} · harness 5912: "
          f"{len(harness_checks(hz, run, mig) + run_checks(hz, run)) == 0 and 'PASS' or 'FAIL'} "
          f"({B.EXPECTED} verificações, {len(REQUIREMENTS)} grupos de requisitos) · mutações detectadas: {detected}/{len(muts)}")
    if FAILS:
        print("STATIC CHECK CI-03b: FAIL")
        for f in FAILS:
            print("  -", f)
        return 1
    print("STATIC CHECK CI-03b: PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
