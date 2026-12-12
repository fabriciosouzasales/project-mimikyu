"""CI-03c-2a — verificação estática proporcional da 5427, dos gates, da guarda e do rollback protegido, dos manifestos, do
harness 5914 e da moldura, com testes de mutação dos controles críticos (cada mutação PRECISA ser detectada) e um modelo
executável da seleção de evidências e da política antiabuso. Sem parser PostgreSQL: regras textuais. Não conecta a banco.

Executar (só a biblioteca padrão do Python >= 3.9):  python -B static_check_ci03c2a.py
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_ci03c2a as B  # noqa: E402

FAILS: list[str] = []
OWN = set(B.TABLES)
FOREIGN_NEVER_WRITTEN = ["network_message", "network_conversation", "network_conversation_member", "network_block",
                         "network_conversation_block", "network_connection", "network_connection_request",
                         "network_notification", "network_participation", "network_consent", "admin_user"]
MOD_FUNCS = [n for n in B.PUBLICS if n.startswith("moderation_") and n != "moderation_whoami"]
CONTENT_FUNCS = ["moderation_get_case", "moderation_get_evidence", "moderation_reveal_reporter"]


def strip_comments(s: str) -> str:
    s = re.sub(r"/\*.*?\*/", " ", s, flags=re.S)
    return re.sub(r"--[^\n]*", " ", s)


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


def header(mig: str, name: str) -> str:
    m = re.search(rf"create function public\.{name}\(.*?\nas \$fn\$", mig, re.S)
    return m.group(0) if m else ""


def table(code: str, name: str) -> str:
    return code.split(f"create table public.{name} (")[1].split("\n);")[0]


# ---------------------------------------------------------------- migration
def migration_checks(mig: str) -> list[str]:
    e = []
    code = strip_comments(mig)
    bodies = B.bodies(mig)
    if set(bodies) != set(B.NEW_FUNCS):
        e.append(f"funções ≠ esperadas: {sorted(set(bodies) ^ set(B.NEW_FUNCS))}")
    if re.search(r"(?i)create\s+or\s+replace", code):
        e.append("create or replace (a 5427 não substitui nada)")
    for m in re.finditer(r"(?i)\b(alter|drop)\s+(table|function|index|view|policy)\s+(?:if\s+exists\s+)?([\w.]+)", code):
        tgt = m.group(3).split(".")[-1]
        if not (m.group(1).lower() == "alter" and m.group(2).lower() == "table" and tgt in OWN):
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
        if "security definer" not in h or "set search_path = ''" not in h:
            e.append(f"{name}: sem security definer/search_path vazio")
        if not re.search(r"v_uid\s+uuid := auth\.uid\(\);", b) or "raise exception 'NOT_AUTHENTICATED'" not in b:
            e.append(f"{name}: identidade não vem de auth.uid()")
        if f"grant execute on function {sig} to authenticated;" not in code:
            e.append(f"{name}: sem grant a authenticated")
        for role in ("public", "anon"):
            if f"revoke all on function {sig} from {role};" not in code:
                e.append(f"{name}: falta revoke de {role}")
        # Nenhuma saída leva id de usuário (D5).
        for o in re.findall(r"jsonb_build_object\((.*?)\)", b, re.S):
            if re.search(r"'(reporter_id|reported_id|user_id|moderator_id|author_id|owner_id|subject_id|actor_id)'", o):
                e.append(f"{name}: expõe id de usuário")
    for name, sig in B.INTERNALS.items():
        h = header(mig, name)
        if "security definer" in h or "set search_path = ''" not in h:
            e.append(f"{name}: interna com definer ou sem search_path vazio")
        for role in ("public", "anon", "authenticated"):
            if f"revoke all on function {sig} from {role};" not in code:
                e.append(f"{name}: falta revoke de {role}")
        if f"grant execute on function {sig}" in code:
            e.append(f"{name}: interna com grant")
    # D7: papel separado; só administrador concede; nunca a si mesmo; nenhuma concessão automática; auditado.
    for name in MOD_FUNCS:
        b = bodies.get(name, "")
        if "public.network_is_moderator(v_uid)" not in b and "m.user_id = v_uid and m.can_identify_reporters" not in b:
            e.append(f"{name}: sem exigir o papel de moderador")
        if re.search(r"\b(admin_user|is_admin)\b", b):
            e.append(f"{name}: administrador como autorização suficiente")
    for name in ("admin_grant_network_moderator", "admin_revoke_network_moderator"):
        b = bodies.get(name, "")
        if "exists (select 1 from public.admin_user a where a.id = v_uid)" not in b:
            e.append(f"{name}: sem exigir administrador")
        if "insert into public.network_moderator_event" not in b:
            e.append(f"{name}: concessão/revogação sem auditoria")
    if "if p_user = v_uid then\n    return jsonb_build_object('status', 'SELF_GRANT_FORBIDDEN');" not in bodies.get("admin_grant_network_moderator", ""):
        e.append("autoconcessão permitida")
    if re.search(r"(?i)insert\s+into\s+public\.network_moderator\s*\(", code.split("create function public.admin_grant_network_moderator")[0]):
        e.append("concessão automática de moderador")
    if "if exists (select 1 from public.network_moderator) then" not in code:
        e.append("pós-checagem sem garantir nenhum moderador concedido")
    # D8: justificativa e registro ANTES do retorno de conteúdo; evidência só do caso em apuração e da denúncia pedida.
    for name in CONTENT_FUNCS:
        b = bodies.get(name, "")
        i_j = b.find("char_length(btrim(p_justification)) not between 10 and 500")
        i_l = b.find("perform public.network_moderation_log(")
        i_r = b.rfind("return jsonb_build_object(\n    'status', 'OK'")
        if not (0 <= i_j < i_l < i_r):
            e.append(f"{name}: conteúdo sem justificativa e registro antes do retorno")
    ev = bodies.get("moderation_get_evidence", "")
    if "where r.id = p_report and r.case_id = p_case and c.status = 'IN_REVIEW'" not in ev:
        e.append("evidência sem amarrar denúncia, caso e apuração (acesso cruzado)")
    if "from public.network_report_evidence e where e.report_id = p_report" not in ev:
        e.append("evidência de mais de uma denúncia")
    rv = bodies.get("moderation_reveal_reporter", "")
    if "m.user_id = v_uid and m.can_identify_reporters" not in rv or "'REPORTER_IDENTITY'" not in rv:
        e.append("identificação do denunciante sem autorização adicional ou sem registro")
    for name in MOD_FUNCS:
        if re.search(r"network_message\b|network_conversation\b|list_my_messages", bodies.get(name, "")):
            e.append(f"{name}: consulta conversas (acesso irrestrito)")
    lc = bodies.get("moderation_list_cases", "")
    if re.search(r"'(details|body|nickname|reporter_alias|context)'", lc):
        e.append("fila com texto ou identidade")
    gc = bodies.get("moderation_get_case", "")
    if "'reporter_alias', 'Denunciante ' || x.alias" not in gc or "'messages'" in gc:
        e.append("detalhe do caso sem pseudônimo ou com mensagens")
    # D3: evidência no servidor, mesma transação, só legível, sem posteriores, até 5 anteriores, por papel.
    rm = bodies.get("report_message", "")
    for need, why in (("public.network_conversation_view(p_connection_id, null, v_uid)", "permissões vigentes de leitura"),
                      ("if not found or not r.readable", "exigir leitura"),
                      ("x.created_at > coalesce(v_hidden, '-infinity'::timestamptz)", "excluir apagadas para si"),
                      ("m.author_side = r.viewer_side then\n    return jsonb_build_object('status', 'NOT_FOUND');", "recusar a própria mensagem"),
                      ("and (x.created_at, x.id) <= (m.created_at, m.id)", "sem posteriores"),
                      ("where ev.ord <= 5;", "até 5 anteriores"),
                      ("x.conversation_id = r.conversation_id", "só a mesma conversa"),
                      ("case when ev.author_side = r.viewer_side then 'REPORTER' else 'REPORTED' end", "papel, não identidade")):
        if need not in rm:
            e.append(f"evidência sem {why}")
    # Os dois filtros valem para a mensagem denunciada E para a cópia das anteriores.
    if rm.count("x.created_at > coalesce(v_hidden, '-infinity'::timestamptz)") != 2:
        e.append("evidência sem excluir apagadas para si na cópia")
    if rm.count("x.conversation_id = r.conversation_id") != 2:
        e.append("evidência sem limitar a cópia à mesma conversa")
    rc = bodies.get("report_collector", "")
    if "network_message" in rc or "network_report_evidence" in rc:
        e.append("denúncia de colecionador captura mensagens")
    for need in ("where n.id = p_ref and v_uid in (n.user_low, n.user_high)", "where r.id = p_ref and v_uid in (r.requester_id, r.recipient_id)",
                 "where x.viewer_id = v_uid and x.ref = p_ref", "where x.connection_key = p_ref and v_uid in (x.user_low, x.user_high)"):
        if need not in rc:
            e.append("denúncia de colecionador sem vínculo legítimo verificado")
    # D4: nada destrói a evidência por cascata de conta, mensagem ou conversa.
    evt = table(code, "network_report_evidence")
    if re.search(r"references (auth\.users|public\.network_message|public\.network_conversation)\b", evt):
        e.append("evidência com FK para conta, mensagem ou conversa")
    rep = table(code, "network_report")
    for fk in ("fk_network_report_reporter", "fk_network_report_reported"):
        if not re.search(rf"constraint {fk} foreign key \(\w+\)\n    references auth\.users \(id\) on update restrict on delete set null", rep):
            e.append(f"{fk}: exclusão de conta destrói ou bloqueia a denúncia")
    if re.search(r"references public\.network_(message|conversation)\b", rep):
        e.append("denúncia com FK para mensagem ou conversa")
    if "on delete set null" not in table(code, "network_case").split("fk_network_case_reported")[1].split(",")[0]:
        e.append("caso apagado com a conta do denunciado")
    acc = table(code, "network_moderation_access")
    if "references public.network_case" in acc:
        e.append("auditoria apagada junto com o caso")
    for name, b in bodies.items():
        if name != "network_report_purge" and re.search(r"(?i)(update|delete\s+from)\s+public\.network_moderation_access", b):
            e.append(f"{name}: altera ou apaga auditoria")
    # D9: retenção.
    pu = bodies.get("network_report_purge", "")
    for need, why in (("c.closed_at < v_now - interval '180 days'", "180 dias após o encerramento"),
                      ("c.last_report_at < v_now - interval '365 days'", "expiração transitória de 365 dias"),
                      ("set status = 'CLOSED', closed_at = v_now, close_reason = 'EXPIRED'", "expirar sem efeito"),
                      ("a.created_at < v_now - interval '24 months'", "auditoria por no máximo 24 meses")):
        if need not in pu:
            e.append(f"purga sem {why}")
    if (f"select cron.schedule(\n  '{B.CRON_JOB}',\n  '{B.CRON_SCHEDULE}',\n  $cron${B.CRON_COMMAND}$cron$\n)" not in code):
        e.append("retenção sem o agendamento diário")
    # D10: antiabuso proporcional.
    cr = bodies.get("network_report_create", "")
    for need, why in (("r.reporter_id = p_reporter and r.report_key = p_key", "idempotência"),
                      ("r.reporter_id = p_reporter and r.message_id = p_message_id", "duplicada da mesma mensagem"),
                      ("r.target_kind = 'COLLECTOR' and r.status <> 'CONCLUDED'", "duplicada do mesmo colecionador em aberto"),
                      ("c_common constant integer := 10;", "limite comum"),
                      ("c_flood  constant integer := 30;", "teto geral"),
                      ("c_hard   constant integer := 50;", "teto absoluto"),
                      ("  if v_total >= c_hard then\n    return jsonb_build_object('status', 'LIMIT');", "teto absoluto para todas"),
                      ("  if v_prio = 'NORMAL' then\n    if v_common >= c_common or v_total >= c_flood then", "comum sob limite comum e teto geral"),
                      ("  elsif v_total >= c_flood\n        and exists (select 1 from public.network_report r\n                     where r.reporter_id = p_reporter and r.reported_id = p_reported\n                       and r.created_at > v_now - interval '24 hours'\n                       and public.network_report_priority(r.category) = 'HIGH') then", "exceção grave só para situação nova"),
                      ("   where r.reporter_id = p_reporter and r.created_at > v_now - interval '24 hours';", "contagem só do próprio denunciante")):
        if need not in cr:
            e.append(f"antiabuso sem {why}")
    if not (0 <= cr.find("r.reporter_id = p_reporter and r.report_key = p_key") < cr.find("if v_total >= c_hard then")):
        e.append("limite avaliado antes da idempotência (reenvio vira LIMIT)")
    if cr.count("return jsonb_build_object('status', 'LIMIT');") != 3:
        e.append("antiabuso: recusa diferente de LIMIT uniforme")
    # Nenhuma sanção (D12, 2b): nada da 5427 escreve fora das próprias tabelas.
    for t in FOREIGN_NEVER_WRITTEN:
        if re.search(rf"(?i)\b(insert\s+into|update|delete\s+from)\s+public\.{t}\b", code):
            e.append(f"escreve em {t} (sanção/efeito proibido nesta etapa)")
    if re.search(r"(?i)\b(SUSPEND|BAN|WARNING|SANCTION)\w*\b", code.split("create function public.network_report_priority")[1]):
        e.append("vocabulário de sanção em funções da 2a")
    if "network_connection_suspended" in code:
        e.append("usa a suspensão global")
    return e


def gate_checks(pre: str, post: str) -> list[str]:
    e = [f"PRE: {x}" for x in gate_errors(pre)] + [f"POST: {x}" for x in gate_errors(post)]
    keys = lambda s: set(re.findall(r"^\s*'([a-z0-9_]+)',", s, re.M))  # noqa: E731
    kp, kq = keys(pre), keys(post)
    for k in ("nao_aplicada", "fundacao", "pg_cron_presente", "sem_agendamento", "descoberta_fechada", "conversas_fechadas",
              "wishlist_matching_nao_publicado"):
        if k not in kp:
            e.append(f"PRE sem {k}")
    for k in ("aplicada", "tabelas_privadas", "tabelas_vazias", "corpos_conferem", "publicas_so_authenticated", "internas_fechadas",
              "definer_so_publicas", "search_path_vazio", "sem_sobrecarga", "evidencias_sem_cascata_de_conta", "agendamento",
              "descoberta_fechada", "conversas_fechadas", "wishlist_matching_nao_publicado"):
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
    if sorted(d[1].strip() for d in drops if d[0].lower() == "function") != sorted(B.DROP_SIGS):
        e.append("rollback não derruba exatamente as vinte funções")
    if sorted(d[1].strip() for d in drops if d[0].lower() == "table") != sorted(f"public.{t}" for t in B.TABLES):
        e.append("rollback não derruba exatamente as sete tabelas")
    if f"select cron.unschedule('{B.CRON_JOB}');" not in code:
        e.append("rollback não remove o agendamento")
    if re.search(r"(?i)\b(insert|update|delete|alter|grant|revoke|truncate|create)\b", code):
        e.append("rollback escreve além de derrubar")
    lock = f"lock table {', '.join(f'public.{t}' for t in B.TABLES)} in share row exclusive mode;"
    cond = "if not (" + " and ".join(B.ROLLBACK_SAFE.values()) + ") then\n    raise exception 'ROLLBACK 5427 RECUSADO:"
    i_lock, i_cond = code.find(lock), code.find(cond)
    first = min(x for x in (code.find("select cron.unschedule("), code.find("drop function"), code.find("drop table")) if x >= 0)
    if not (0 <= i_lock < i_cond < first):
        e.append("rollback sem a recusa com dados (travada e antes de qualquer efeito)")
    if set(B.ROLLBACK_SAFE) != {f"sem_{t.removeprefix('network_')}" for t in B.TABLES}:
        e.append("guarda não cobre as sete tabelas")
    return e


def guard_checks(guard: str) -> list[str]:
    e = [f"GUARDA: {x}" for x in gate_errors(guard)]
    for k, v in B.ROLLBACK_SAFE.items():
        if f"  '{k}', {v}" not in guard:
            e.append(f"guarda do rollback sem {k}")
    return e


def manifest_checks() -> list[str]:
    e = []
    if not B.SUMS.is_file() or B.SUMS.read_text(encoding="utf-8") != B.sums_text():
        e.append("PACKAGE_SHA256SUMS.txt desatualizado (rodar build_ci03c2a.py)")
    want = {B.MANIFEST: [(B.PRE.name, "gate"), (B.MIG.name, "write"), (B.POST.name, "gate")],
            B.RB_MANIFEST: [(B.POST.name, "gate"), (B.RB_GUARD.name, "gate"), (B.RB.name, "write"), (B.PRE.name, "gate")],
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


# Matriz dos 25 critérios mínimos do pedido (§5) → verificações do harness 5914.
REQUIREMENTS = {
    "1 denúncia de mensagem recebida": ["R1.1"],
    "2 rejeição da própria mensagem": ["R1.2"],
    "3 denúncia de colecionador": ["R1.4"],
    "4 mensagem e até 5 anteriores": ["R1.1"],
    "5 exclusão de mensagens ocultas": ["R1.3"],
    "6 sem mensagens posteriores": ["R1.1", "O1.4"],
    "7 denúncia após bloqueio": ["B1.1"],
    "8 bloqueio mútuo e restrições": ["B1.2"],
    "9 evidência após encerramento": ["E1.1"],
    "10 evidência independente da purga": ["E1.1"],
    "11 exclusão e anonimização de conta": ["E1.2"],
    "12 duplicada e idempotência": ["R1.5"],
    "13 limites antiabuso (comum, teto geral, exceção grave, teto absoluto)": ["R1.6", "R1.7"],
    "14 isolamento entre contas": ["R1.7", "R1.8", "0.2"],
    "15 identidade do denunciante protegida": ["O1.3", "U1.1"],
    "16 papel de moderador segregado": ["O1.1"],
    "17 acesso a evidência registrado": ["O1.4"],
    "18 registros inalteráveis": ["O1.6"],
    "19 identificação excepcional": ["O1.7"],
    "20 só casos autorizados": ["O1.4", "O1.5"],
    "21 sem consulta geral às conversas": ["O1.5", "O1.2"],
    "22 retenção e purga": ["P1.1"],
    "23 nenhuma sanção automática (denunciado e denunciante)": ["O1.9", "R1.7"],
    "24 regressão das homologadas": ["G1.1"],
    "25 sem resíduo": ["99.1"],
    "estrutura, fixture, anotações e indicadores": ["0.1", "F.1", "O1.8"],
}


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
    # D10 (AUDIT-CORRECTION-01): R1.7 prova cada ramo da política, inclusive o teto absoluto e a ausência de sanção.
    for need, why in (("      j = '{\"status\": \"LIMIT\"}'::jsonb\n      and j2 ->> 'status' = 'RECEIVED' and r_gc is not null", "comum recusada e grave nova recebida no teto geral"),
                      ("      and (j3 ->> 'report_id')::uuid = r_gc\n", "repetida devolvida acima do teto geral"),
                      ("      and j4 = '{\"status\": \"LIMIT\"}'::jsonb\n", "mesma pessoa recusada acima do teto geral"),
                      ("      and j5 ->> 'status' = 'RECEIVED'\n", "grave nova recebida em 49"),
                      ("      and j6 = '{\"status\": \"LIMIT\"}'::jsonb\n", "teto absoluto"),
                      ("where r0.reporter_id = u_g and r0.created_at > clock_timestamp() - interval '24 hours') = 50", "nada aceito além do teto absoluto"),
                      ("      and j7 ->> 'status' = 'RECEIVED'\n", "volume de um não limita outro"),
                      ("      and (select p.status from public.network_participation p where p.user_id = u_g) is not distinct from s_pg\n", "participação do denunciante intacta"),
                      ("      and not exists (select 1 from public.network_block bk where bk.blocker_id = u_g or bk.blocked_id = u_g),", "nenhum bloqueio automático")):
        if need not in h:
            e.append(f"harness R1.7 sem {why}")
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
    v = body_[body_.find("create or replace function pg_temp.wh_5914_validate()"):]
    i0 = v.find("\n  begin\n")
    i1 = v.find("\n  exception when others then\n    if sqlerrm <> 'MS914' then")
    if i0 < 0 or i1 < 0:
        e.append("harness: subbloco desfeito ausente")
    else:
        outside = re.sub(r"'(?:[^']|'')*'", "''", v[:i0] + v[i1:])
        inside = v[i0:i1]
        if re.search(r"(?i)\b(insert\s+into|update\s+[\w.]+\s+\w*\s*set|delete\s+from)\b", outside):
            e.append("harness: escrita fora do subbloco desfeito")
        if set(re.findall(r"pg_temp\.(wh_5914_\w+)\(", outside)) - {"wh_5914_call", "wh_5914_validate"}:
            e.append("harness: helpers chamados fora do subbloco")
        if re.search(r"public\.network_(report_purge|message_purge|report_create)\(", outside):
            e.append("harness: núcleo chamado fora do subbloco")
        if not re.search(r"raise exception 'MS914' using errcode = 'P0001';\s*$", inside.rstrip()):
            e.append("harness: subbloco não termina no abortamento intencional MS914")
        if "res := res || jsonb_build_object('id','X.1','ok', false" not in v[i1:]:
            e.append("harness: erro inesperado não vira falha X.1")
    # Exclusões de conta: só de fixture, cada uma precedida da remoção do inventário (lição X.1 da CI-03b).
    dels = re.findall(r"delete from auth\.users u where u\.id = (u_[a-z]);", body_)
    if sorted(dels) != ["u_b", "u_e"] or len(re.findall(r"delete from auth\.users\b", body_)) != 2:
        e.append("harness: exclusões de conta diferentes das duas de fixture")
    for u in dels:
        if f"    delete from public.inventory i0\n    where i0.owner_user_id = {u};\n    delete from auth.users u where u.id = {u};" not in body_:
            e.append(f"harness: exclusão de {u} sem remover antes o inventário")
    # Nenhuma concessão de moderador fora das públicas (nada de insert direto).
    if re.search(r"(?i)insert\s+into\s+public\.network_moderator\b", body_):
        e.append("harness: concessão de moderador por insert direto")
    written = set(re.findall(r"(?i)(?:insert\s+into|update|delete\s+from)\s+((?:public|auth)\.\w+)", body_))
    counts = re.findall(r"select array\[(.*?)\]\s*into (b_counts|e_counts);", body_, re.S)
    if len(counts) != 2 or counts[0][0] != counts[1][0]:
        e.append("harness: contagens de resíduo antes/depois diferentes")
    else:
        counted = set(re.findall(r"from ((?:public|auth)\.\w+)\)", counts[0][0]))
        if written - counted:
            e.append(f"harness: tabelas escritas fora das contagens: {sorted(written - counted)}")
        for t in B.TABLES:
            if f"public.{t}" not in counted:
                e.append(f"harness: resíduo sem public.{t}")
    return e


def run_checks(h: str, run: str) -> list[str]:
    e = []
    try:
        if run != B.build_run(h):
            e.append("RUN 5914 difere do gerador (moldura + harness byte a byte)")
    except SystemExit as x:
        e.append(f"moldura: {x}")
    s = strip_comments(run)
    if re.search(r"(?im)^\s*(begin|commit|rollback)\s*;|^\s*set\s+session\b", s):
        e.append("RUN: controle de transação")
    if s.count("raise exception using") != 1 or f"'{B.SENTINEL_OK}'" not in s or f"'{B.SENTINEL_NO}'" not in s:
        e.append("RUN: sentinela única C3DOK/C3DNO ausente")
    if re.search(r"C2A(OK|NO)|C4M(OK|NO)|C4T(OK|NO)|C3R(OK|NO)|C3C(OK|NO)|C3K(OK|NO)|wh_5905|wh_591[0-3]|wh_5909", run):
        e.append("RUN: sentinela/nome de outro harness")
    for need in ("constraint c2_trap_fk references c2_trap_parent (id) deferrable initially deferred",
                 "'C2 T6: tabelas da 5427 não vazias — RECUSAR'", "'C2 T6: 5426 ou 5427 ausente — RECUSAR'",
                 "'C2 T6: descoberta ou conversas abertas, ou WISHLIST_MATCHING publicado — RECUSAR'",
                 f"v_total = {B.EXPECTED} and v_passes = {B.EXPECTED}", "SET TRANSACTION READ WRITE;"):
        if need not in run:
            e.append(f"RUN sem: {need[:50]}")
    return e


# ---------------------------------------------------------------- modelo executável (espelho da 5427)
def evidence(msgs: list[tuple[int, str]], target: int, hidden_before: int | None) -> list[int]:
    """msgs: (instante, lado) em ordem; devolve os instantes capturados (alvo + até 5 anteriores visíveis)."""
    vis = [t for t, _ in msgs if (hidden_before is None or t > hidden_before) and t <= target]
    return sorted(vis, reverse=True)[:6]


def allowed(common_24h: int, total_24h: int, grave: bool, grave_same_person_24h: bool = False) -> bool:
    """Espelho de network_report_create (AUDIT-CORRECTION-01)."""
    if total_24h >= 50:
        return False
    if not grave:
        return common_24h < 10 and total_24h < 30
    return total_24h < 30 or not grave_same_person_24h


def model_checks() -> list[str]:
    e = []
    msgs = [(i, "x") for i in range(1, 10)]
    if evidence(msgs, 7, None) != [7, 6, 5, 4, 3, 2]:
        e.append("modelo: alvo + 5 anteriores, sem posteriores")
    if evidence(msgs, 7, 5) != [7, 6]:
        e.append("modelo: apagadas para si ficam fora")
    if allowed(10, 10, False) or not allowed(10, 10, True):
        e.append("modelo: grave passa do limite comum")
    if allowed(9, 30, False) or not allowed(9, 30, True, False) or allowed(9, 30, True, True):
        e.append("modelo: teto geral (comum recusada; grave só para situação nova)")
    if not allowed(0, 49, True) or allowed(0, 50, True) or allowed(0, 50, False):
        e.append("modelo: teto absoluto vale para todas")
    # Nenhum usuário fica sem canal para situação grave nova antes do teto absoluto, nem ultrapassa o teto absoluto.
    if any(allowed(c, t, g, sp) for c in range(0, 11) for t in range(50, 60) for g in (True, False) for sp in (True, False)):
        e.append("modelo: recebimento acima do teto absoluto")
    if not all(allowed(min(c, 10), t, True, False) for c in range(0, 11) for t in range(0, 50)):
        e.append("modelo: grave nova barrada antes do teto absoluto")
    return e


def main() -> int:
    mig = B.MIG.read_text(encoding="utf-8")
    pre, post, rb = B.PRE.read_text(encoding="utf-8"), B.POST.read_text(encoding="utf-8"), B.RB.read_text(encoding="utf-8")
    guard = B.RB_GUARD.read_text(encoding="utf-8")
    hz, run = B.HARNESS.read_text(encoding="utf-8"), B.RUN.read_text(encoding="utf-8")
    if pre != B.build_pre():
        FAILS.append("PRE difere do gerador")
    if post != B.build_post(mig):
        FAILS.append("POST difere do gerador")
    if rb != B.build_rollback():
        FAILS.append("ROLLBACK difere do gerador")
    if guard != B.build_rollback_guard():
        FAILS.append("GUARDA difere do gerador")
    for name, t in (("5427", mig), ("PRE", pre), ("POST", post), ("ROLLBACK", rb), ("GUARDA", guard), ("harness", hz), ("RUN", run)):
        if "\r" in t:
            FAILS.append(f"{name} com CRLF")
    FAILS.extend(migration_checks(mig) + gate_checks(pre, post) + rollback_checks(rb) + guard_checks(guard) + manifest_checks()
                 + model_checks() + harness_checks(hz, run, mig) + run_checks(hz, run))

    def sub(t: str, a: str, b: str) -> str:
        if a not in t:
            raise SystemExit(f"mutação sem alvo: {a[:60]}")
        return t.replace(a, b, 1)

    M = migration_checks
    H = lambda t: harness_checks(t, run, mig)  # noqa: E731
    muts = [
        ("evidência inclui posteriores", lambda: M(sub(mig, "           and (x.created_at, x.id) <= (m.created_at, m.id)\n", "\n"))),
        ("evidência com 10 anteriores", lambda: M(sub(mig, "     where ev.ord <= 5;", "     where ev.ord <= 10;"))),
        ("evidência inclui apagadas para si", lambda: M(sub(mig, "         where x.conversation_id = r.conversation_id\n           and x.created_at > coalesce(v_hidden, '-infinity'::timestamptz)", "         where x.conversation_id = r.conversation_id\n           and true"))),
        ("evidência de outras conversas", lambda: M(sub(mig, "         where x.conversation_id = r.conversation_id\n", "         where true\n"))),
        ("própria mensagem denunciável", lambda: M(sub(mig, "  if not found or m.author_side = r.viewer_side then", "  if not found then"))),
        ("denúncia de mensagem sem leitura", lambda: M(sub(mig, "  if not found or not r.readable or r.conversation_id is null", "  if not found or r.conversation_id is null"))),
        ("evidência por identidade", lambda: M(sub(mig, "case when ev.author_side = r.viewer_side then 'REPORTER' else 'REPORTED' end", "ev.author_side"))),
        ("colecionador captura mensagens", lambda: M(sub(mig, "  if v_other is null or v_other = v_uid then\n    return jsonb_build_object('status', 'NOT_FOUND');\n  end if;\n  -- Metadados", "  if v_other is null or v_other = v_uid then\n    return jsonb_build_object('status', 'NOT_FOUND');\n  end if;\n  perform 1 from public.network_message;\n  -- Metadados"))),
        ("solicitação alheia", lambda: M(sub(mig, "where r.id = p_ref and v_uid in (r.requester_id, r.recipient_id)", "where r.id = p_ref"))),
        ("evidência com FK para mensagem", lambda: M(sub(mig, "  source_message_id uuid        not null,\n", "  source_message_id uuid        not null references public.network_message (id) on delete cascade,\n"))),
        ("denúncia apagada com a conta", lambda: M(sub(mig, "  constraint fk_network_report_reporter foreign key (reporter_id)\n    references auth.users (id) on update restrict on delete set null", "  constraint fk_network_report_reporter foreign key (reporter_id)\n    references auth.users (id) on update restrict on delete cascade"))),
        ("caso apagado com o denunciado", lambda: M(sub(mig, "  constraint fk_network_case_reported foreign key (reported_id)\n    references auth.users (id) on update restrict on delete set null", "  constraint fk_network_case_reported foreign key (reported_id)\n    references auth.users (id) on update restrict on delete cascade"))),
        ("auditoria apagada com o caso", lambda: M(sub(mig, "  report_id     uuid        null,\n  kind", "  report_id     uuid        null references public.network_case (id) on delete cascade,\n  kind"))),
        ("moderação por administrador", lambda: M(sub(mig, "  if not public.network_is_moderator(v_uid) then\n    return jsonb_build_object('status', 'NOT_MODERATOR');\n  end if;\n  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then\n    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');\n  end if;\n  if not exists (select 1 from public.network_report r join", "  if not public.network_is_moderator(v_uid) and not public.is_admin() then\n    return jsonb_build_object('status', 'NOT_MODERATOR');\n  end if;\n  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then\n    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');\n  end if;\n  if not exists (select 1 from public.network_report r join"))),
        ("autoconcessão", lambda: M(sub(mig, "  if p_user = v_uid then\n    return jsonb_build_object('status', 'SELF_GRANT_FORBIDDEN');\n  end if;\n", ""))),
        ("concessão sem auditoria", lambda: M(sub(mig, "  insert into public.network_moderator_event (subject_id, actor_id, action, reason) values (p_user, v_uid, 'GRANT', btrim(p_reason));\n", ""))),
        ("concessão automática", lambda: M(sub(mig, "-- ---------------------------------------------------------------- internas", "insert into public.network_moderator (user_id) select a.id from public.admin_user a;\n-- ---------------------------------------------------------------- internas"))),
        ("evidência sem justificativa", lambda: M(sub(mig, "  if not exists (select 1 from public.network_report r join public.network_case c on c.id = r.case_id\n                  where r.id = p_report and r.case_id = p_case and c.status = 'IN_REVIEW') then", "  if false then"))),
        ("evidência sem registro", lambda: M(sub(mig, "  perform public.network_moderation_log(v_uid, p_case, p_report, 'EVIDENCE', p_justification);\n", ""))),
        ("evidência de outro caso", lambda: M(sub(mig, "where r.id = p_report and r.case_id = p_case and c.status = 'IN_REVIEW') then", "where r.id = p_report and c.status = 'IN_REVIEW') then"))),
        ("evidência fora da apuração", lambda: M(sub(mig, "where r.id = p_report and r.case_id = p_case and c.status = 'IN_REVIEW') then", "where r.id = p_report and r.case_id = p_case) then"))),
        ("identificação sem autorização adicional", lambda: M(sub(mig, "  if not exists (select 1 from public.network_moderator m where m.user_id = v_uid and m.can_identify_reporters) then", "  if not public.network_is_moderator(v_uid) then"))),
        ("fila com texto", lambda: M(sub(mig, "           'case_id', pg.id, 'status', pg.status, 'priority', pg.priority,", "           'case_id', pg.id, 'status', pg.status, 'priority', pg.priority, 'details', (select max(r.details) from public.network_report r where r.case_id = pg.id),"))),
        ("detalhe expõe denunciante", lambda: M(sub(mig, "                  'report_id', x.id, 'reporter_alias', 'Denunciante ' || x.alias,", "                  'report_id', x.id, 'reporter_id', x.reporter_id, 'reporter_alias', 'Denunciante ' || x.alias,"))),
        ("moderador lê conversas", lambda: M(sub(mig, "  perform public.network_moderation_log(v_uid, c.id, null, 'CASE_VIEW', p_justification);", "  perform public.network_moderation_log(v_uid, c.id, null, 'CASE_VIEW', p_justification);\n  perform 1 from public.network_message;"))),
        ("auditoria alterável", lambda: M(sub(mig, "  insert into public.network_case_note (case_id, moderator_id, note) values (p_case, v_uid, btrim(p_note));", "  insert into public.network_case_note (case_id, moderator_id, note) values (p_case, v_uid, btrim(p_note));\n  delete from public.network_moderation_access a where a.case_id = p_case;"))),
        ("sanção ao encerrar", lambda: M(sub(mig, "  update public.network_report r set status = 'CONCLUDED', updated_at = v_now where r.case_id = p_case;\n  perform public.network_moderation_log(v_uid, p_case, null, 'CLOSE', p_justification);", "  update public.network_report r set status = 'CONCLUDED', updated_at = v_now where r.case_id = p_case;\n  update public.network_participation p set status = 'PAUSED' where p.user_id = (select c.reported_id from public.network_case c where c.id = p_case);\n  perform public.network_moderation_log(v_uid, p_case, null, 'CLOSE', p_justification);"))),
        ("retenção de 365 dias", lambda: M(sub(mig, "c.closed_at < v_now - interval '180 days'", "c.closed_at < v_now - interval '365 days'"))),
        ("retenção indefinida", lambda: M(sub(mig, "   where c.status <> 'CLOSED' and c.last_report_at < v_now - interval '365 days';", "   where false;"))),
        ("sem idempotência", lambda: M(sub(mig, "r.reporter_id = p_reporter and r.report_key = p_key", "false"))),
        ("grave barrada pelo limite comum", lambda: M(sub(mig, "  if v_prio = 'NORMAL' then\n    if v_common >= c_common", "  if true then\n    if v_common >= c_common"))),
        ("sem teto geral", lambda: M(sub(mig, "c_flood  constant integer := 30;", "c_flood  constant integer := 3000;"))),
        ("sem teto absoluto", lambda: M(sub(mig, "  if v_total >= c_hard then\n    return jsonb_build_object('status', 'LIMIT');\n  end if;\n", ""))),
        ("teto absoluto alto", lambda: M(sub(mig, "c_hard   constant integer := 50;", "c_hard   constant integer := 5000;"))),
        ("exceção grave ilimitada", lambda: M(sub(mig, "  elsif v_total >= c_flood\n        and exists", "  elsif false\n        and exists"))),
        ("grave barrada no teto geral", lambda: M(sub(mig, "  elsif v_total >= c_flood\n        and exists (", "  elsif v_total >= c_flood\n        and not exists ("))),
        ("contagem de outros denunciantes", lambda: M(sub(mig, "   where r.reporter_id = p_reporter and r.created_at > v_now - interval '24 hours';", "   where r.created_at > v_now - interval '24 hours';"))),
        ("sanção ao denunciante no limite", lambda: M(sub(mig, "  if v_total >= c_hard then\n    return", "  if v_total >= c_hard then\n    update public.network_participation p set status = 'PAUSED' where p.user_id = p_reporter;\n    return"))),
        ("harness sem teto absoluto", lambda: H(sub(hz, "      and j6 = '{\"status\": \"LIMIT\"}'::jsonb\n", ""))),
        ("harness sem exceção grave", lambda: H(sub(hz, "      and j5 ->> 'status' = 'RECEIVED'\n", ""))),
        ("harness sem ausência de sanção", lambda: H(sub(hz, "      and not exists (select 1 from public.network_block bk where bk.blocker_id = u_g or bk.blocked_id = u_g),", "      and true,"))),
        ("saída com id de usuário", lambda: M(sub(mig, "  return jsonb_build_object('is_moderator', found,", "  return jsonb_build_object('user_id', v_uid, 'is_moderator', found,"))),
        ("tabela sem RLS", lambda: M(sub(mig, "alter table public.network_report_evidence enable row level security;\n", ""))),
        ("pública aberta a anon", lambda: M(sub(mig, "revoke all on function public.moderation_get_evidence(uuid, uuid, text) from anon;\n", ""))),
        ("modelo: posteriores", lambda: (lambda f: (globals().__setitem__("evidence", lambda m, t, hb: [x for x, _ in m][:6]), model_checks(), globals().__setitem__("evidence", f))[1])(evidence)),
        ("POST sem evidência protegida", lambda: gate_checks(pre, sub(post, "'evidencias_sem_cascata_de_conta', ", "'x_', "))),
        ("rollback sem a recusa", lambda: rollback_checks(sub(rb, "  if not (not exists (select 1 from public.network_moderator)", "  if false and not (not exists (select 1 from public.network_moderator)"))),
        ("rollback sem trava", lambda: rollback_checks(re.sub(r"lock table [^;]+;\n", "", rb, count=1))),
        ("guarda incompleta", lambda: guard_checks(sub(guard, "  'sem_report_evidence', ", "  'x_', "))),
        ("harness sem abortamento final", lambda: H(sub(hz, "    execute 'reset role';\n    raise exception 'MS914' using errcode = 'P0001';\n  exception when others then", "    execute 'reset role';\n  exception when others then"))),
        ("harness exclui conta sem inventário", lambda: H(sub(hz, "    delete from public.inventory i0\n    where i0.owner_user_id = u_b;\n", ""))),
        ("harness concede moderador direto", lambda: H(sub(hz, "  -- G. Fundações", "  insert into public.network_moderator (user_id) values (gen_random_uuid());\n  -- G. Fundações"))),
        ("O1.4 removida", lambda: H(sub(hz, "'id','O1.4'", "'id','O9.4'"))),
        ("md5 de fundação trocado", lambda: H(hz.replace(B.base_md5s()["network_conversation_view"], "0" * 32, 1))),
        ("RUN com sentinela de outro harness", lambda: run_checks(hz, run.replace("'C3DOK'", "'C3KOK'"))),
    ]
    detected = 0
    for name, fn in muts:
        if fn():
            detected += 1
        else:
            FAILS.append(f"mutação NÃO detectada: {name}")
    print(f"modelo (evidência e antiabuso): {len(model_checks()) == 0 and 'PASS' or 'FAIL'} · harness 5914: "
          f"{len(harness_checks(hz, run, mig) + run_checks(hz, run)) == 0 and 'PASS' or 'FAIL'} "
          f"({B.EXPECTED} verificações, {len(REQUIREMENTS)} grupos de requisitos) · mutações detectadas: {detected}/{len(muts)}")
    if FAILS:
        print("STATIC CHECK CI-03c-2a: FAIL")
        for f in FAILS:
            print("  -", f)
        return 1
    print("STATIC CHECK CI-03c-2a: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
