"""CI-03c-2b — verificação estática proporcional da 5428, das 13 substituições controladas, dos gates, da guarda e do
rollback protegido, dos manifestos, do harness 5915 e da moldura, com testes de mutação dos controles críticos (cada
mutação PRECISA ser detectada) e um modelo executável da vigência, dos recursos, do retorno e da preservação.
Sem parser PostgreSQL: regras textuais. Não conecta a banco.

Executar (só a biblioteca padrão do Python >= 3.9):  python -B static_check_ci03c2b.py
"""

from __future__ import annotations

import re
import sys
from datetime import datetime, timedelta
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_ci03c2b as B  # noqa: E402

FAILS: list[str] = []
OWN = set(B.TABLES)
# Nada da 5428 escreve diretamente nestas tabelas (o encerramento usa a saída homologada network_apply).
# network_participation e network_consent só pelo encerramento administrativo (espelho conferido do ramo LEFT de network_apply).
ADMIN_LEAVE = "network_terminate_participation"
FOREIGN_NEVER_WRITTEN = ["network_connection", "network_connection_request",
                         "network_notification", "network_message", "network_conversation", "network_conversation_member",
                         "network_block", "network_conversation_block", "network_report_evidence", "network_moderator",
                         "admin_user", "inventory", "physical_card", "collection", "user_profile"]
REVIEW_FUNCS = ["moderation_review_precaution", "moderation_review_appeal", "moderation_review_return"]
CASE_FUNCS = ["moderation_decision_options", "moderation_decide", "moderation_hold_evidence"]
REPLACED_MOD = [n for n in B.REPLACED if n.startswith("moderation_") and n != "moderation_whoami"]
ID_KEYS = r"'(subject_id|decided_by|reporter_id|reported_id|user_id|moderator_id|actor_id|appellant_id|reviewer_id|requester_id|recipient_id|created_by)'"


# Palavras reservadas do SQL do PostgreSQL (reservadas e "reservadas, podem ser função ou tipo") e do PL/pgSQL. Uma
# variável declarada com um desses nomes não compila (ex.: 'by', SQLSTATE 42601 no run-20261212T021351Z do harness 5915).
# Conferência textual: NÃO substitui a compilação real pelo PostgreSQL.
RESERVED_IDENTIFIERS = {
    "all", "analyse", "analyze", "and", "any", "array", "as", "asc", "asymmetric", "both", "case", "cast", "check",
    "collate", "column", "constraint", "create", "current_catalog", "current_date", "current_role", "current_time",
    "current_timestamp", "current_user", "default", "deferrable", "desc", "distinct", "do", "else", "end", "except",
    "false", "fetch", "for", "foreign", "from", "grant", "group", "having", "in", "initially", "intersect", "into",
    "lateral", "leading", "limit", "localtime", "localtimestamp", "not", "null", "offset", "on", "only", "or", "order",
    "placing", "primary", "references", "returning", "select", "session_user", "some", "symmetric", "system_user",
    "table", "then", "to", "trailing", "true", "union", "unique", "user", "using", "variadic", "when", "where", "window",
    "with", "authorization", "binary", "collation", "concurrently", "cross", "current_schema", "freeze", "full",
    "ilike", "inner", "is", "isnull", "join", "left", "like", "natural", "notnull", "outer", "overlaps", "right",
    "similar", "tablesample", "verbose",
    # PL/pgSQL (reservadas do analisador da linguagem)
    "begin", "by", "declare", "execute", "foreach", "if", "loop", "strict", "while",
}


def declared_identifiers(sql: str) -> list[str]:
    """Nomes declarados nas seções DECLARE de blocos PL/pgSQL (funções e blocos DO)."""
    out: list[str] = []
    for m in re.finditer(r"(?is)\bdeclare\b(.*?)\n\s*begin\b", sql):
        block = "\n".join(l for l in m.group(1).splitlines() if not l.strip().startswith("#"))
        block = re.sub(r"--[^\n]*", " ", block)
        block = re.sub(r"'(?:[^']|'')*'", "''", block)
        for stmt in block.split(";"):
            tok = stmt.strip().split()
            if tok:
                out.append(tok[0].lower())
    return out


def reserved_identifier_errors(sql: str, label: str) -> list[str]:
    bad = sorted({n for n in declared_identifiers(sql) if n in RESERVED_IDENTIFIERS})
    return [f"{label}: variável com nome reservado do SQL/PL-pgSQL: {', '.join(bad)}"] if bad else []


# Contrato das funções auxiliares do harness (CI-03c-2b-HARNESS-5915-HELPER-FIX-01, run-20261212T022352Z, 42883):
# toda função pg_temp.wh_5915_* chamada precisa ter exatamente uma definição no próprio script, com a assinatura
# fixada aqui, e cada chamada precisa casar com ela em quantidade e (quando determinável) tipo dos argumentos.
HELPER_SIGNATURES = {
    "wh_5915_as": (("uuid",), 0),
    "wh_5915_call": (("uuid", "text"), 0),
    "wh_5915_try": (("text",), 0),
    "wh_5915_user": (("uuid", "text", "text", "text"), 0),
    "wh_5915_join": (("uuid", "text", "integer"), 0),
    "wh_5915_conn": (("uuid", "uuid", "uuid", "uuid"), 0),
    "wh_5915_pending": (("uuid", "uuid", "uuid", "uuid"), 0),
    "wh_5915_msg": (("uuid", "uuid", "text"), 0),
    "wh_5915_repmsg": (("uuid", "uuid", "uuid", "text"), 0),
    "wh_5915_decide2": (("uuid", "uuid", "text", "text", "text", "integer", "text", "text"), 0),
    "wh_5915_decide": (("uuid", "uuid", "text", "text", "text", "integer", "uuid"), 0),
    "wh_5915_dec": (("uuid", "text", "timestamptz", "uuid", "timestamptz", "uuid"), 2),
    "wh_5915_item": (("jsonb", "text", "text", "uuid"), 0),
    "wh_5915_counts": ((), 0),
    "wh_5915_validate": ((), 0),
}
ITEM_DEF = "create or replace function pg_temp.wh_5915_item(p_list jsonb, p_key text, p_field text, p_id uuid)"
IMPLICIT = {("smallint", "integer"), ("smallint", "bigint"), ("integer", "bigint")}


def _balanced(s: str, i: int) -> int:
    """Índice do ')' que fecha o '(' em s[i], respeitando literais '...'."""
    depth, k = 0, i
    while k < len(s):
        ch = s[k]
        if ch == "'":
            k += 1
            while k < len(s) and not (s[k] == "'" and s[k + 1:k + 2] != "'"):
                k += 2 if s[k] == "'" else 1
        elif ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
            if depth == 0:
                return k
        k += 1
    raise ValueError("parêntese sem fechamento")


def _split_top(s: str) -> list[str]:
    out, depth, cur, k = [], 0, "", 0
    while k < len(s):
        ch = s[k]
        if ch == "'":
            j = k + 1
            while j < len(s) and not (s[j] == "'" and s[j + 1:j + 2] != "'"):
                j += 2 if s[j] == "'" else 1
            cur += s[k:j + 1]
            k = j + 1
            continue
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        if ch == "," and depth == 0:
            out.append(cur.strip())
            cur = ""
        else:
            cur += ch
        k += 1
    if cur.strip():
        out.append(cur.strip())
    return out


def _norm_type(t: str) -> str:
    t = t.strip().lower()
    return {"int": "integer", "int4": "integer", "int8": "bigint", "int2": "smallint",
            "timestamp with time zone": "timestamptz"}.get(t, t)


def helper_contract_errors(sql: str, label: str) -> list[str]:
    e: list[str] = []
    code = strip_comments(sql)
    defs: dict[str, list[tuple[str, str, bool]]] = {}
    spans: list[tuple[int, int, str]] = []
    for m in re.finditer(r"(?i)create\s+or\s+replace\s+function\s+pg_temp\.(wh_5915_\w+)\s*\(", code):
        name, close = m.group(1), _balanced(code, m.end() - 1)
        params = []
        for p in _split_top(code[m.end():close]):
            pm = re.fullmatch(r"(?is)(p_\w+)\s+([a-z ]+?)(\s+default\s+.+)?", p)
            if not pm:
                e.append(f"{label}: {name} com parâmetro sem nome/tipo explícito: {p[:40]}")
                continue
            params.append((pm.group(1).lower(), _norm_type(pm.group(2)), bool(pm.group(3))))
        if name in defs:
            e.append(f"{label}: {name} definida mais de uma vez")
        defs[name] = params
        spans.append((m.start(), close, name))
    for name, params in defs.items():
        types = tuple(t for _, t, _ in params)
        ndef = sum(1 for _, _, d in params if d)
        if name not in HELPER_SIGNATURES:
            e.append(f"{label}: {name} sem assinatura fixada no static check")
        elif HELPER_SIGNATURES[name] != (types, ndef):
            e.append(f"{label}: {name} com assinatura {types}/{ndef} padrão (esperado {HELPER_SIGNATURES[name]})")
    # Tipos de variáveis e parâmetros por função (escopo de cada corpo pg_temp).
    bounds = sorted(spans) + [(len(code), len(code), "")]
    scopes = []
    for (a, _, name), (b, _, _) in zip(bounds, bounds[1:]):
        types = {pn: pt for pn, pt, _ in defs.get(name, [])}
        for dm in re.finditer(r"(?is)\bdeclare\b(.*?)\n\s*begin\b", code[a:b]):
            blk = re.sub(r"'(?:[^']|'')*'", "''", dm.group(1))
            for st in blk.split(";"):
                vm = re.match(r"\s*([a-z_]\w*)\s+([a-z]+(?:\s+with\s+time\s+zone)?(?:\[\])?)", st, re.I)
                if vm:
                    types[vm.group(1).lower()] = _norm_type(vm.group(2))
        scopes.append((a, b, types))
    called = set()
    def_starts = {a for a, _, _ in spans}
    for m in re.finditer(r"pg_temp\.(wh_5915_\w+)\s*\(", code):
        name = m.group(1)
        line_start = code.rfind("\n", 0, m.start()) + 1
        if re.search(r"(?i)function\s+$", code[line_start:m.start()]) or m.start() - len("create or replace function ") in def_starts:
            continue
        called.add(name)
        try:
            args = _split_top(code[m.end():_balanced(code, m.end() - 1)])
        except ValueError:
            e.append(f"{label}: chamada de {name} sem parêntese de fechamento")
            continue
        if name not in defs:
            continue
        params = defs[name]
        need = sum(1 for _, _, d in params if not d)
        if not need <= len(args) <= len(params):
            e.append(f"{label}: {name} chamada com {len(args)} argumentos (aceita {need}..{len(params)})")
            continue
        scope = next((t for a, b, t in scopes if a <= m.start() < b), {})
        for arg, (pn, pt, _) in zip(args, params):
            a = arg.strip()
            cm = re.fullmatch(r"(?is)'(?:[^']|'')*'::([a-z]+)|([a-z_]\w*)::([a-z]+)", a)
            if cm:
                at = _norm_type(cm.group(1) or cm.group(3))
            elif re.fullmatch(r"[a-z_]\w*", a, re.I) and a.lower() in scope:
                at = scope[a.lower()]
            else:
                continue  # literal sem tipo, null ou expressão: resolvido pelo PostgreSQL
            if at != pt and (at, pt) not in IMPLICIT:
                e.append(f"{label}: {name}({pn} {pt}) recebe {a} do tipo {at}")
    for name in sorted(called - set(defs)):
        e.append(f"{label}: função auxiliar chamada sem definição: pg_temp.{name}")
    return e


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
    m = re.search(rf"create (?:or replace )?function public\.{name}\(.*?\nas \$fn\$", mig, re.S)
    return m.group(0) if m else ""


def table(code: str, name: str) -> str:
    return code.split(f"create table public.{name} (")[1].split("\n);")[0]


# ---------------------------------------------------------------- migration
def migration_checks(mig: str) -> list[str]:
    e = reserved_identifier_errors(mig, "migration")
    try:
        B.check_migration(mig)
    except SystemExit as x:
        e.append(f"identidade: {x}")
    code = strip_comments(mig)
    bodies = B.bodies(mig)
    # DDL só sobre objetos próprios, mais a ampliação controlada da restrição de encerramento de caso.
    allowed_alter = {"alter table public.network_case drop constraint chk_network_case_closed",
                     "alter table public.network_case add constraint chk_network_case_closed",
                     "alter table public.network_consent_event drop constraint chk_network_consent_event_reason",
                     "alter table public.network_consent_event add constraint chk_network_consent_event_reason"}
    for m in re.finditer(r"(?i)\b(alter|drop)\s+(table|function|index|view|policy|trigger)\s+(?:if\s+exists\s+)?([\w.]+)[^;\n]*", code):
        tgt = m.group(3).split(".")[-1]
        stmt = " ".join(m.group(0).split()[:6])
        if m.group(1).lower() == "alter" and m.group(2).lower() == "table" and tgt in OWN and "enable row level security" in m.group(0):
            continue
        if stmt not in allowed_alter:
            e.append(f"{m.group(1)} {m.group(2)} {tgt} fora dos objetos próprios: {stmt}")
    if "close_reason in ('NO_ACTION', 'EXPIRED', 'ACTION')" not in code:
        e.append("encerramento de caso sem 'ACTION' preservando os valores anteriores")
    if "check (reason in ('USER', 'LEAVE', 'MODERATION'))" not in code:
        e.append("motivo de consentimento sem 'MODERATION' preservando os valores anteriores (A2)")
    for t in B.TABLES:
        if f"alter table public.{t} enable row level security;" not in code:
            e.append(f"{t} sem RLS")
        if f"revoke all on table public.{t} from public, anon, authenticated;" not in code:
            e.append(f"{t}: sem revoke de public/anon/authenticated")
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
        if re.search(ID_KEYS, b):
            e.append(f"{name}: expõe id de usuário")
    for name, sig in B.INTERNALS.items():
        h = header(mig, name)
        if "security definer" in h or "set search_path = ''" not in h:
            e.append(f"{name}: interna com definer ou sem search_path vazio")
        for role in ("public", "anon", "authenticated"):
            if f"revoke all on function {sig} from {role};" not in code:
                e.append(f"{name}: falta revoke de {role}")
    for sig in list(B.INTERNALS.values()) + list(B.REPL_SIGS.values()):
        if f"grant execute on function {sig}" in code:
            e.append(f"{sig}: grant numa interna ou substituída (a ACL homologada é preservada)")
    # Suspensão global intocada; nada escreve fora das próprias tabelas.
    if re.search(r"(?i)create\s+(or\s+replace\s+)?function\s+public\.network_connection_suspended", code):
        e.append("redefine a suspensão global")
    for name, b in bodies.items():
        if name in B.REPLACED:
            continue
        if "network_connection_suspended" in b:
            e.append(f"{name}: usa a suspensão global para sanção individual")
    for t in FOREIGN_NEVER_WRITTEN:
        if re.search(rf"(?i)\b(insert\s+into|update|delete\s+from)\s+public\.{t}\b", code):
            e.append(f"escreve em {t} (efeito fora da Rede ou fora do caminho homologado)")
    for name, b in bodies.items():
        if name != ADMIN_LEAVE and re.search(r"(?i)\b(insert\s+into|update|delete\s+from)\s+public\.(network_participation|network_consent|network_consent_event)\b", b):
            e.append(f"{name}: escreve em participação/consentimento fora do encerramento administrativo")
    # A2: o encerramento administrativo espelha o ramo LEFT homologado de network_apply (5414), com revogação 'MODERATION'.
    apply_canon = B.definitions(B.canon_text("5414_enforce_platform_age_restrictions.sql"))["network_apply"]
    tp = bodies.get(ADMIN_LEAVE, "")
    for frag in ("set status = 'LEFT', left_at = now(), paused_at = null, updated_at = now()",
                 "delete from public.network_consent c where c.user_id = p_uid returning c.purpose, c.version",
                 "insert into public.network_consent_event (user_id, purpose, version, action, reason)"):
        if frag not in apply_canon or frag not in tp:
            e.append(f"encerramento administrativo diverge do ramo LEFT homologado: {frag[:50]}")
    if "select p_uid, g.purpose, g.version, 'REVOKED', 'MODERATION' from gone g;" not in tp or "'LEAVE'" in tp:
        e.append("encerramento compulsório registrado como saída voluntária (A2)")
    if "if not found or v_current = 'LEFT' then\n    return null;" not in tp:
        e.append("encerramento marca como compulsória uma saída voluntária anterior")
    if re.search(r"(?i)\b(insert\s+into|update|delete\s+from)\s+auth\.", code):
        e.append("escreve em auth (sanção afetaria a conta)")
    # Mecanismo canônico de restrição: data e estado, cada decisão por si.
    ri = bodies.get("network_restriction_info", "")
    for need, why in (("d.kind <> 'WARNING'", "advertência não restringe"),
                      ("d.starts_at <= pg_catalog.clock_timestamp()", "início pela data"),
                      ("where x.eff_end > pg_catalog.clock_timestamp()", "fim efetivo pela data"),
                      ("public.network_decision_end(d.id)", "fim efetivo com eventos"),
                      ("d.subject_id = p_uid", "só a própria pessoa")):
        if need not in ri:
            e.append(f"restrição sem {why}")
    de = bodies.get("network_decision_end", "")
    if "least(coalesce(d.ends_at, 'infinity'::timestamptz)" not in de or "min(e.effect_ends_at)" not in de:
        e.append("fim efetivo não é o menor entre o registrado e os eventos")
    if "select public.network_restriction_info(p_uid) is not null" not in bodies.get("network_restriction_active", ""):
        e.append("restrição ativa fora do mecanismo canônico")
    sf = bodies.get("network_status_for", "")
    for need, why in (("v_restr := public.network_restriction_info(p_uid);", "restrição no estado"),
                      ("v_missing := v_missing || 'NETWORK_RESTRICTED'::text;", "bloqueio de ativação/retomada"),
                      ("case when v_restr is not null and r.status in ('ACTIVE', 'PAUSED') then 'RESTRICTED'", "estado RESTRICTED só para ativo/pausado"),
                      ("and d.participation_left_at = r.left_at), false)", "saída compulsória distinguível (A2)")):
        if need not in sf:
            e.append(f"network_status_for sem {why}")
    if "and not public.network_restriction_active(p.user_id)" not in bodies.get("network_eligible_participants", ""):
        e.append("restrito continua candidato")
    if "or public.network_restriction_active(r.requester_id) then null" not in bodies.get("network_request_status", ""):
        e.append("pendência de quem está restrito visível ao destinatário")
    if any(re.search(r"(?i)network_connection_request|'CANCELLED'", bodies.get(n, "")) for n in B.NEW_FUNCS):
        e.append("pendências canceladas ou tocadas pela restrição (DR10)")
    # Decisão (DR1–DR5, A1, DR8).
    dc = bodies.get("moderation_decide", "")
    for need, why in (("if p_case is null or p_decision_key is null or public.network_moderation_conflict(v_uid, p_case) then", "conflito de interesses"),
                      ("if c.status <> 'IN_REVIEW' then", "caso em apuração"),
                      ("if p_kind <> 'WARNING'\n     and not exists (select 1 from public.network_reviewer v where public.network_reviewer_eligible(v.user_id, p_case, v_uid)) then\n    return jsonb_build_object('status', 'NO_REVIEWER');", "revisor elegível para medida restritiva (DR3, A1)"),
                      ("if p_category not in ('HARASSMENT', 'FRAUD', 'PERSONAL_DATA')", "cautelar só grave"),
                      ("    if not exists (select 1 from public.network_moderation_access a\n                    where a.case_id = p_case and a.kind = 'EVIDENCE' and a.moderator_id = v_uid) then\n      return jsonb_build_object('status', 'EVIDENCE_NOT_CONSULTED');", "evidência consultada por quem decide"),
                      ("d.case_id = p_case and d.kind = 'PRECAUTION') then\n      return jsonb_build_object('status', 'PRECAUTION_EXISTS');", "uma cautelar por caso"),
                      ("and d.starts_at > pg_catalog.clock_timestamp() - interval '30 days') then\n      return jsonb_build_object('status', 'PRECAUTION_RECENT');", "sem cadeia de cautelares"),
                      ("v_left := public.network_terminate_participation(c.reported_id);", "encerramento administrativo (A2)"),
                      ("if not (p_category = any (v_rcats)) then\n    return jsonb_build_object('status', 'RULE_CATEGORY_MISMATCH');", "regra coerente com a categoria (A1)"),
                      ("v_ccats := array(select distinct r.category from public.network_report r where r.case_id = p_case order by 1);", "categorias das denúncias do caso (A1)"),
                      ("  if p_category = any (v_ccats) then\n    if p_reclassification is not null then\n      return jsonb_build_object('status', 'INVALID');", "reenquadramento só quando necessário (A1)"),
                      ("    if p_reclassification is null or char_length(btrim(p_reclassification)) not between 30 and 1000 then\n      return jsonb_build_object('status', 'CATEGORY_NOT_IN_CASE');\n    end if;\n    if not exists (select 1 from public.network_moderation_access a\n                    where a.case_id = p_case and a.kind = 'EVIDENCE' and a.moderator_id = v_uid) then\n      return jsonb_build_object('status', 'EVIDENCE_NOT_CONSULTED');", "reenquadramento com evidência consultada por quem decide (A1)"),
                      ("  v_issue := public.network_public_text_issue(p_case, p_public_rationale);\n  if v_issue is not null then\n    return jsonb_build_object('status', 'PUBLIC_TEXT_REJECTED', 'reason', v_issue);", "texto comunicado validado (A3)"),
                      ("btrim(p_public_rationale), v_ccats, nullif(btrim(coalesce(p_reclassification, '')), ''), v_left,", "registro do vínculo, do reenquadramento e da saída"),
                      ("perform public.network_sanction_notify(c.reported_id, v_id, 'DECISION');", "aviso privado"),
                      ("perform public.network_sanction_log(v_uid, c.reported_id, p_case, v_id, 'DECISION',", "auditoria"),
                      ("d.case_id = p_case and d.decision_key = p_decision_key", "idempotência"),
                      ("char_length(btrim(p_rationale)) not between 30 and 1000", "fundamentação"),
                      ("   where r.code = p_rule_code and r.active order by r.version desc limit 1;", "regra do catálogo vigente")):
        if need not in dc:
            e.append(f"decisão sem {why}")
    if dc.find("NO_REVIEWER") > dc.find("insert into public.network_decision"):
        e.append("revisor conferido depois da gravação")
    if not (0 <= dc.find("PUBLIC_TEXT_REJECTED") < dc.find("network_terminate_participation") < dc.find("insert into public.network_decision")):
        e.append("texto comunicado ou encerramento fora de ordem (validar antes de qualquer efeito)")
    if "network_apply" in dc:
        e.append("decisão usa a saída voluntária para encerrar (A2)")
    # A1: vínculo também na tabela (defesa em profundidade).
    if "constraint chk_network_decision_reclassification check ((reclassification is null) = (category = any (case_categories))" not in code:
        e.append("decisão sem vínculo categoria × denúncias na tabela (A1)")
    if "categories <@ array['HARASSMENT', 'FRAUD', 'OFFENSIVE', 'SPAM', 'PERSONAL_DATA', 'OTHER']::text[]" not in code:
        e.append("catálogo de regras sem categorias (A1)")
    # A3: separação e proteção da fundamentação.
    ti = bodies.get("network_public_text_issue", "")
    for need, why in (("[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}", "ids"),
                      ("[a-z0-9._%+-]+@[a-z0-9.-]+", "e-mails"),
                      ("p_text ~ '[0-9][0-9 .()/-]{7,}[0-9]'", "telefones e documentos"),
                      ("and position(public.network_text_norm(p.nickname) in v_text) > 0) then\n    return 'REPORTER_IDENTITY';", "apelidos de denunciantes"),
                      ("      select public.network_text_norm(e.body) as t\n        from public.network_report r join public.network_report_evidence e on e.report_id = r.id\n       where r.case_id = p_case", "mensagens da evidência"),
                      ("      select public.network_text_norm(r.details) from public.network_report r\n       where r.case_id = p_case and r.details is not null", "relatos")):
        if need not in ti:
            e.append(f"texto comunicado sem barrar {why} (A3)")
    # A3 (AUDIT-CORRECTION-02): reprodução PARCIAL por n-gramas de 12 caracteres normalizados.
    for need, why in (("c_gram  constant integer := 12;", "limite de 12 caracteres"),
                      ("select distinct substr(pr.t, k, c_gram) as g\n        from prot pr, generate_series(1, char_length(pr.t) - c_gram + 1) k", "todas as sequências do conteúdo protegido"),
                      ("select distinct substr(v_text, k, c_gram) as g from generate_series(1, char_length(v_text) - c_gram + 1) k", "todas as sequências do texto comunicado"),
                      ("select 1 from pg join tg on tg.g = pg.g", "comparação parcial (não do texto inteiro)"),
                      ("v_text := public.network_text_norm(p_text);", "normalização do texto comunicado"),
                      ("c_limit constant bigint  := 2000000;", "limite explícito de custo"),
                      ("if v_total > c_limit then\n    return 'VERIFICATION_LIMIT';", "falha fechada acima do limite")):
        if need not in ti:
            e.append(f"texto comunicado sem {why} (A3)")
    if "position(lower(btrim(e.body)) in" in ti or "position(public.network_text_norm(e.body) in" in ti:
        e.append("texto comunicado volta a comparar a mensagem inteira (A3)")
    nm = bodies.get("network_text_norm", "")
    if "translate(lower(coalesce(p, '')), 'áàâãäéèêëíìîïóòôõöúùûüçñ', 'aaaaaeeeeiiiiooooouuuucn')" not in nm or "'\\s+', ' ', 'g'" not in nm or "btrim(" not in nm:
        e.append("normalização sem caixa, acentos ou espaços (A3)")
    # Exceção de linguagem padronizada: só vocabulário público fixo (catálogo ativo e rótulos), só sequências contidas nele.
    std = ti[ti.find("    std as ("):ti.find("    select 1 from pg join tg")]
    if re.search(r"network_report|evidence|details|body|nickname|network_participation", std):
        e.append("exceção de linguagem padronizada usa conteúdo protegido (A3)")
    if "where not exists (select 1 from std where position(btrim(pg.g) in std.s) > 0)" not in ti:
        e.append("exceção de linguagem padronizada não é restrita a sequências contidas no vocabulário (A3)")
    for name, b in bodies.items():
        if re.search(r"coalesce\(\s*\w+\.public_rationale\s*,|coalesce\(\s*p_public_rationale\s*,", b):
            e.append(f"{name}: fundamentação interna como fallback da comunicada (A3)")
    for name in ("moderation_review_appeal", "moderation_review_return"):
        b = bodies.get(name, "")
        if "v_issue := public.network_public_text_issue(d.case_id, p_public_rationale);" not in b or "public_rationale = btrim(p_public_rationale)" not in b:
            e.append(f"{name}: resultado comunicado sem validação ou sem separação (A3)")
    mine = bodies.get("list_my_moderation_decisions", "")
    if re.search(r"'rationale'|'review_rationale'|'reclassification'|d\.rationale|a\.review_rationale|q\.review_rationale|d\.reclassification", mine):
        e.append("fundamentação interna exposta à pessoa afetada (A3)")
    if "'public_rationale', d.public_rationale" not in mine or "'public_rationale', a.public_rationale" not in mine:
        e.append("pessoa afetada sem a fundamentação comunicada (A3)")
    lr = bodies.get("moderation_list_reviews", "")
    if "'rationale', d.rationale, 'public_rationale', d.public_rationale" not in lr:
        e.append("revisor sem as duas fundamentações (acesso administrativo autorizado)")
    # A4: dias úteis.
    bd = bodies.get("network_business_due", "")
    for need in ("(p_from at time zone 'America/Sao_Paulo')::date", "extract(isodow from v_day) < 6",
                 "not exists (select 1 from public.network_business_holiday h where h.day = v_day)"):
        if need not in bd:
            e.append(f"dias úteis sem {need[:40]} (A4)")
    for need in ("public.network_business_due(a.filed_at, 5)", "public.network_business_due(d.decided_at, 2)"):
        if need not in lr:
            e.append(f"fila sem meta em dias úteis: {need} (A4)")
    if "interval '7 days'" in lr or "interval '2 days'" in lr:
        e.append("fila ainda com prazo corrido (A4)")
    if "public.network_business_due(a.filed_at, 5) < v_now" not in bodies.get("moderation_sanction_indicators", ""):
        e.append("indicadores sem atraso em dias úteis (A4)")
    for name, b in bodies.items():
        if "network_business_due" in b and re.search(r"(?i)\b(insert\s+into|update|delete\s+from)\s+public\.network_(appeal|decision|decision_event|return_request)\b", b):
            e.append(f"{name}: meta administrativa produz efeito automático (A4)")
    dt = table(code, "network_decision")
    for need in ("(kind = 'PRECAUTION' and ends_at > starts_at and ends_at <= starts_at + interval '7 days')",
                 "(kind = 'SUSPENSION_7' and ends_at = starts_at + interval '7 days')",
                 "(kind = 'SUSPENSION_30' and ends_at = starts_at + interval '30 days')",
                 "(kind = 'TERMINATION' and ends_at is null)", "(kind = 'WARNING' and ends_at = starts_at)"):
        if need not in dt:
            e.append(f"vigência por tipo sem {need[:40]}")
    if "create unique index uq_network_decision_precaution_case on public.network_decision (case_id) where kind = 'PRECAUTION';" not in code:
        e.append("mais de uma cautelar por caso")
    if "references public.network_rule (code, version)" not in dt or "rule_version" not in dt:
        e.append("decisão sem código e versão da regra")
    for fk in ("fk_network_decision_subject", "fk_network_decision_decided_by"):
        if not re.search(rf"constraint {fk} foreign key \(\w+\)\n    references auth\.users \(id\) on update restrict on delete set null", dt):
            e.append(f"{fk}: exclusão de conta destrói a decisão")
    if "references public.network_case" in dt:
        e.append("decisão apagada com o caso")
    # Revisão (DR3, DR4, DR8).
    rv = bodies.get("network_reviewer_eligible", "")
    for need in ("exists (select 1 from public.network_reviewer v where v.user_id = p_reviewer)",
                 "p_reviewer is distinct from p_decider", "not public.network_moderation_conflict(p_reviewer, p_case)"):
        if need not in rv:
            e.append(f"revisor elegível sem: {need}")
    cf = bodies.get("network_moderation_conflict", "")
    for need in ("c.reported_id = p_uid", "r.reporter_id = p_uid", "d.subject_id = p_uid"):
        if need not in cf:
            e.append(f"conflito de interesses sem {need}")
    for name in REVIEW_FUNCS:
        b = bodies.get(name, "")
        if "if not public.network_reviewer_eligible(v_uid, d.case_id, d.decided_by) then\n    return jsonb_build_object('status', 'SAME_PERSON');" not in b:
            e.append(f"{name}: revisor não independente")
        if "public.network_moderation_conflict(v_uid, d.case_id)" not in b:
            e.append(f"{name}: parte do caso revê")
    for name in REPLACED_MOD + CASE_FUNCS:
        if "network_moderation_conflict(v_uid" not in bodies.get(name, ""):
            e.append(f"{name}: sem proteção de conflito de interesses (DR8)")
    if "and (c.status = 'IN_REVIEW' or public.network_review_access(p_case, v_uid))) then" not in bodies.get("moderation_get_evidence", ""):
        e.append("revisor sem acesso controlado à evidência do caso em revisão")
    if "perform public.network_decision_lift_precautions(p_case, v_uid, p_justification);" not in bodies.get("moderation_close_case", ""):
        e.append("encerrar sem ação não levanta a cautelar")
    if "'can_review_appeals', exists (select 1 from public.network_reviewer v where v.user_id = v_uid)" not in bodies.get("moderation_whoami", ""):
        e.append("whoami sem o papel de revisor")
    # Recursos (DR4, A2, A3).
    fa = bodies.get("file_my_appeal", "")
    for need, why in (("x.id = p_decision and x.subject_id = v_uid", "só a própria decisão"),
                      ("if pg_catalog.clock_timestamp() > d.decided_at + interval '15 days' then", "prazo de 15 dias"),
                      ("return jsonb_build_object('status', 'ALREADY_FILED'", "um por decisão")):
        if need not in fa:
            e.append(f"recurso sem {why}")
    if "constraint uq_network_appeal_decision unique (decision_id)" not in code:
        e.append("recurso sem unicidade por decisão")
    for name in ("file_my_appeal", "request_my_return", "list_my_moderation_decisions", "mark_my_moderation_notices_read"):
        if re.search(r"network_status_for|network_participation|network_restriction", bodies.get(name, "")):
            e.append(f"{name}: depende do estado na Rede (A2)")
    ra = bodies.get("moderation_review_appeal", "")
    for need, why in (("v_end := least(public.network_decision_end(d.id),", "redução sem prolongar"),
                      ("values (d.id, 'ANNULLED', v_now, v_uid, btrim(p_rationale));", "anulação imediata"),
                      ("(v_kind = 'PRECAUTION' or p_reduce_to not in ('WARNING', 'SUSPENSION_7', 'SUSPENSION_30')", "redução só para medida mais leve"),
                      (">= array_position(array['WARNING', 'SUSPENSION_7', 'SUSPENSION_30', 'TERMINATION'], v_kind)", "ordem das medidas"),
                      ("if a.status <> 'PENDING' then\n    return jsonb_build_object('status', 'ALREADY_REVIEWED');", "uma revisão por recurso")):
        if need not in ra:
            e.append(f"revisão do recurso sem {why}")
    if re.search(r"(?i)\binsert\s+into\s+public\.network_(connection|connection_request|conversation)", code):
        e.append("reversão restaura relacionamento (A3)")
    # Retorno (DR2).
    rr = bodies.get("request_my_return", "")
    for need, why in (("if d.kind <> 'TERMINATION' or public.network_decision_end(d.id) <> 'infinity'::timestamptz then", "só encerramento vigente"),
                      ("if v_now < d.decided_at + interval '12 months'", "12 meses da decisão"),
                      ("q.reviewed_at > v_now - interval '12 months'", "12 meses da última análise")):
        if need not in rr:
            e.append(f"retorno sem {why}")
    if "values (d.id, 'RETURN_GRANTED', v_now, v_uid, btrim(p_rationale));" not in bodies.get("moderation_review_return", ""):
        e.append("retorno concedido sem encerrar a restrição")
    # Concessão (DR3).
    ga = bodies.get("admin_grant_appeal_reviewer", "")
    for need, why in (("exists (select 1 from public.admin_user a where a.id = v_uid)", "administrador"),
                      ("if p_user = v_uid then\n    return jsonb_build_object('status', 'SELF_GRANT_FORBIDDEN');", "nunca a si mesmo"),
                      ("not exists (select 1 from public.network_moderator m where m.user_id = p_user)", "só moderador"),
                      ("'REVIEWER_GRANT'", "auditoria")):
        if need not in ga:
            e.append(f"concessão de revisão sem {why}")
    if code.count("insert into public.network_reviewer") != 1 or "insert into public.network_reviewer" not in bodies.get("admin_grant_appeal_reviewer", ""):
        e.append("concessão de revisão fora da função do administrador (concessão automática)")
    if "constraint fk_network_reviewer_moderator foreign key (user_id)\n    references public.network_moderator (user_id) on update restrict on delete cascade" not in code:
        e.append("revisor sem ser moderador")
    if "exists (select 1 from public.network_reviewer) or exists (select 1 from public.network_decision)" not in code:
        e.append("pós-checagem sem garantir nenhuma concessão nem decisão automática")
    # Imutabilidade e retenção (DR6, A4).
    for t, cols in (("network_decision", "'subject_id', 'decided_by'"), ("network_decision_event", "'actor_id'"),
                    ("network_sanction_audit", "'actor_id', 'subject_id'")):
        if f"before update on public.{t}\n  for each row execute function public.network_append_only_guard({cols});" not in code:
            e.append(f"{t} sem guarda de só inclusão")
    pr = bodies.get("network_report_purge", "")
    if "and not public.network_case_preserved(c.id, v_now);" not in pr:
        e.append("purga de evidências sem preservação durante recurso (A4)")
    cp = bodies.get("network_case_preserved", "")
    for need in ("p_at < d.decided_at + interval '15 days'", "a.status = 'PENDING'", "h.released_at is null and h.review_at > p_at"):
        if need not in cp:
            e.append(f"preservação sem {need}")
    if "check (review_at > created_at and review_at <= created_at + interval '90 days')" not in code:
        e.append("preservação excepcional sem prazo máximo")
    hd = bodies.get("moderation_hold_evidence", "")
    if "from public.network_evidence_hold h where h.case_id = p_case) >= 2 then" not in hd or "'HOLD_ACTIVE'" not in hd:
        e.append("preservação excepcional sem limite por caso")
    sp = bodies.get("network_sanction_purge", "")
    for need in ("public.network_decision_end(d.id) < v_now - interval '24 months'",
                 "(d.subject_id is null and d.decided_at < v_now - interval '24 months')",
                 "a.created_at < v_now - interval '24 months'"):
        if need not in sp:
            e.append(f"retenção administrativa sem {need}")
    if (f"select cron.schedule(\n  '{B.CRON_JOB}',\n  '{B.CRON_SCHEDULE}',\n  $cron${B.CRON_COMMAND}$cron$\n)" not in code):
        e.append("retenção sem o agendamento diário")
    # Nenhuma sanção automática.
    if re.search(r"(?i)create\s+trigger\s+\w+\s+(before|after)\s+(insert|update|delete)[^;]*on\s+public\.network_(report|case)\b", code):
        e.append("gatilho em denúncias/casos (sanção automática)")
    for name, b in bodies.items():
        if "insert into public.network_decision " in b and name != "moderation_decide":
            e.append(f"{name}: cria decisão fora da decisão do moderador")
    return e


def gate_checks(pre: str, post: str) -> list[str]:
    e = [f"PRE: {x}" for x in gate_errors(pre)] + [f"POST: {x}" for x in gate_errors(post)]
    keys = lambda s: set(re.findall(r"^\s*'([a-z0-9_]+)',", s, re.M))  # noqa: E731
    kp, kq = keys(pre), keys(post)
    for k in ("nao_aplicada", "corpos_homologados", "restricao_do_caso_homologada", "restricao_de_consentimento_homologada",
              "fundacao", "pg_cron_presente",
              "sem_agendamento", "descoberta_fechada", "conversas_fechadas", "suspensao_global_desligada",
              "wishlist_matching_nao_publicado"):
        if k not in kp:
            e.append(f"PRE sem {k}")
    for k in ("aplicada", "tabelas_privadas", "tabelas_vazias", "catalogo_de_regras", "calendario_de_dias_nao_uteis",
              "consentimento_com_moderacao", "corpos_conferem",
              "publicas_so_authenticated", "internas_fechadas", "definer_so_publicas", "search_path_vazio", "sem_sobrecarga",
              "imutabilidade", "caso_com_acao", "identidades_sem_cascata", "agendamento", "descoberta_fechada",
              "conversas_fechadas", "suspensao_global_desligada", "wishlist_matching_nao_publicado"):
        if k not in kq:
            e.append(f"POST sem {k}")
    md5k = {k for k in kp if k.endswith("_md5")}
    if md5k != {"funcoes_base_md5", "acl_base_md5", "tabelas_base_md5"} or md5k != {k for k in kq if k.endswith("_md5")}:
        e.append("chaves *_md5 do PRE e do POST diferentes")
    for name, (sig, _f, md, _p, _x) in B.REPLACED.items():
        if f"to_regprocedure('{sig}'))= '{md}'" not in pre.replace(" = '", "= '"):
            e.append(f"PRE não confere o corpo homologado de {name}")
    return e


def rollback_checks(rb: str) -> list[str]:
    e = []
    code = strip_comments(rb)
    drops = re.findall(r"(?i)drop\s+(function|table)\s+([^;]+);", code)
    if sorted(d[1].strip() for d in drops if d[0].lower() == "function") != sorted(B.DROP_SIGS):
        e.append("rollback não derruba exatamente as funções novas")
    if sorted(d[1].strip() for d in drops if d[0].lower() == "table") != sorted(f"public.{t}" for t in B.TABLES):
        e.append("rollback não derruba exatamente as dez tabelas")
    if f"select cron.unschedule('{B.CRON_JOB}');" not in code:
        e.append("rollback não remove o agendamento")
    for name in B.REPLACED:
        if B.homologated_definition(name) not in rb:
            e.append(f"rollback não restaura byte a byte {name}")
    if "close_reason in ('NO_ACTION', 'EXPIRED')));" not in code:
        e.append("rollback não restaura a restrição original do encerramento de caso")
    lock = f"lock table {', '.join(f'public.{t}' for t in B.DATA_TABLES)}, public.network_case, public.network_consent_event in share row exclusive mode;"
    cond = "if not (" + " and ".join(B.ROLLBACK_SAFE.values()) + ") then\n    raise exception 'ROLLBACK 5428 RECUSADO:"
    i_lock, i_cond = code.find(lock), code.find(cond)
    first = min(x for x in (code.find("select cron.unschedule("), code.find("create or replace function"),
                            code.find("drop function"), code.find("drop table"), code.find("alter table")) if x >= 0)
    if not (0 <= i_lock < i_cond < first):
        e.append("rollback sem a recusa com dados (travada e antes de qualquer efeito)")
    if "check (reason in ('USER', 'LEAVE'));" not in code:
        e.append("rollback não restaura a restrição original do motivo de consentimento")
    if set(B.ROLLBACK_SAFE) != {f"sem_{t.removeprefix('network_')}" for t in B.DATA_TABLES} | {"sem_caso_com_acao", "sem_revogacao_por_moderacao"}:
        e.append("guarda não cobre as tabelas de dados e os casos com ação")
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
        e.append("PACKAGE_SHA256SUMS.txt desatualizado (rodar build_ci03c2b.py)")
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


# Matriz dos 33 critérios mínimos do pedido (§9) + DR/A → verificações do harness 5915.
REQUIREMENTS = {
    "1 advertência sem restrição": ["D1.1"],
    "2 suspensão de sete dias": ["S2.1"],
    "3 suspensão de trinta dias": ["S3.1"],
    "4 expiração automática por data": ["X1.1"],
    "5 cautelar até sete dias (e sem cadeia)": ["C1.1", "C1.2", "L1.1"],
    "6 cautelar sem revisor elegível": ["S1.1"],
    "7 suspensão sem revisor elegível": ["S1.1"],
    "8 encerramento sem revisor elegível": ["S1.1"],
    "9 revisor diferente do decisor": ["R1.1"],
    "10 revisor fora das partes": ["S3.1", "R1.1"],
    "11 moderador fora do próprio caso": ["K1.1"],
    "12 evidência com conflito recusada": ["K1.1"],
    "13 leitura na suspensão respeitando bloqueios": ["E1.3"],
    "14 envio impedido": ["E1.3"],
    "15 pendências ocultas sem cancelamento": ["E1.2", "A1.3"],
    "16 Oportunidades e Buscar troca indisponíveis": ["E1.1"],
    "17 conexões preservadas": ["E1.4"],
    "18 encerramento sem ação do sancionado": ["T1.1"],
    "19 sem reativação depois do encerramento": ["T1.2"],
    "20 retorno só depois de 12 meses": ["T1.3"],
    "21 retorno sem restauração": ["T1.4"],
    "22 recurso único em 15 dias": ["A1.1"],
    "23 recurso fora do prazo recusado": ["A1.2"],
    "24 anulação com efeito imediato": ["A1.3"],
    "25 redução sem prolongar": ["A1.4"],
    "26 sanções simultâneas independentes": ["A1.5"],
    "27 avisos privados sem denunciante (DR7)": ["N1.1"],
    "28 evidências protegidas durante recursos (A4)": ["P1.1"],
    "29 exclusão e anonimização de conta": ["E2.1"],
    "30 nenhuma sanção automática": ["N2.1"],
    "31 isolamento entre contas": ["I2.1", "0.2"],
    "32 integridade e regressão": ["G1.1", "I1.1", "0.1"],
    "33 sem resíduo": ["99.1"],
    "DR3 papéis e concessão": ["G0.1"],
    "DR6 retenção administrativa": ["P1.2"],
    "fixture": ["F.1"],
    "AUDIT A1 vínculo categoria/regra com o caso; reenquadramento fundamentado": ["V1.1", "V1.2"],
    "AUDIT A2 saída voluntária × encerramento compulsório": ["T1.5", "T1.1"],
    "AUDIT A2 anulação, redução e retorno sem restauração; reativação voluntária": ["R2.1", "R2.2", "T1.4"],
    "AUDIT A3 fundamentação comunicada protegida e separada": ["F1.1", "F1.2", "F1.3", "N1.1", "C1.2"],
    "AUDIT A4 meta em dias úteis sem efeito automático": ["B1.1"],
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
    # Provas que não podem sumir (cada uma sustenta um requisito aprovado).
    for need, why in (("and j2 = '{\"status\": \"NO_REVIEWER\"}'::jsonb and j3 = j2 and j4 = j2", "recusa sem revisor (S1.1)"),
                      ("and j5 ->> 'status' = 'RECEIVED' and j6 ->> 'status' = 'BLOCKED'", "denúncia e bloqueio sem revisor (A1)"),
                      ("and j = '{\"status\": \"SAME_PERSON\"}'::jsonb", "revisor ≠ decisor"),
                      ("and j3 = '{\"status\": \"NOT_FOUND\"}'::jsonb\n      and position(ap_b::text in j4::text) > 0", "revisor fora das partes"),
                      ("and j5 = '{\"status\": \"CLOSED\"}'::jsonb,", "bloqueio prevalece na leitura"),
                      ("and (select count(*) from public.network_message) = n", "nenhum envio na restrição"),
                      ("and (select q.status from public.network_connection_request q where q.id = q_bc) = 'PENDING'", "pendência não cancelada"),
                      ("and public.network_decision_end(d_s30) <= v_end", "redução não prolonga"),
                      ("j ->> 'error' = 'NOT_ELIGIBLE'", "sem reativação"),
                      ("j = '{\"status\": \"TOO_EARLY\"}'::jsonb", "retorno antes de 12 meses"),
                      ("v_err = 'NOT_FOUND;NOT_FOUND;NOT_FOUND;NOT_FOUND;IN_REVIEW;NOT_FOUND;NOT_FOUND;NOT_FOUND;NOT_FOUND;NOT_FOUND;NOT_FOUND'", "conflito em todas as ações"),
                      ("v_err = 'APPEND_ONLY;APPEND_ONLY;APPEND_ONLY;APPEND_ONLY;APPEND_ONLY'", "imutabilidade"),
                      ("and v_txt = 'true;true;true;true;false;true'", "preservação durante recurso"),
                      ("and j5 = '{\"status\": \"PRECAUTION_RECENT\"}'::jsonb", "sem cadeia de cautelares"),
                      ("v_err = 'PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;REPORTER_IDENTITY;IDENTIFIER;IDENTIFIER;IDENTIFIER;LENGTH'", "reproduções parciais recusadas (A3)"),
                      ("'Fundamentação comunicada sem citações; trecho enviou infor apenas'", "reprodução de exatamente 12 caracteres (A3)"),
                      ("public.network_public_text_issue(v_c2, 'Fundamentação comunicada: houve xenviou infox sem mais') is null", "11 caracteres não bastam (A3)"),
                      ("public.network_public_text_issue(v_c2, 'Fundamentação comunicada: Assédio, ameaça ou discriminação contra o Zé') = 'PROTECTED_CONTENT'", "exceção padronizada não abre passagem (A3)"),
                      ("v_rel = 'PROTECTED_CONTENT'", "relato reproduzido recusado (A3)"),
                      ("v_f3 = 'PUBLIC_TEXT_REJECTED;PROTECTED_CONTENT;PENDING;0;true;reason,status'", "revisão de recurso validada sem gravação (A3)"),
                      ("and j = '{\"status\": \"PUBLIC_TEXT_REJECTED\", \"reason\": \"PROTECTED_CONTENT\"}'::jsonb\n      and (select q.status from public.network_return_request q where q.id = q_t) = 'PENDING'", "revisão de retorno validada sem gravação (A3)")):
        if need not in h:
            e.append(f"harness sem {why}")
    e.extend(reserved_identifier_errors(h, "harness"))
    e.extend(helper_contract_errors(h, "harness"))
    if "v_msg_a3_second uuid;" not in h or "    v_msg_a3_second := pg_temp.wh_5915_msg(u_b, c_ab, 'Isso é assédio, ameaça ou discriminação contra o Zé Fulano.');" not in h:
        e.append("harness: correção do identificador reservado 'by' ausente (run-20261212T021351Z, 42601)")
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
    v = body_[body_.find("create or replace function pg_temp.wh_5915_validate()"):]
    i0 = v.find("\n  begin\n")
    i1 = v.find("\n  exception when others then\n    if sqlerrm <> 'MS915' then")
    if i0 < 0 or i1 < 0:
        e.append("harness: subbloco desfeito ausente")
    else:
        outside = re.sub(r"'(?:[^']|'')*'", "''", v[:i0] + v[i1:])
        inside = v[i0:i1]
        if re.search(r"(?i)\b(insert\s+into|update\s+[\w.]+\s+\w*\s*set|delete\s+from)\b", outside):
            e.append("harness: escrita fora do subbloco desfeito")
        if set(re.findall(r"pg_temp\.(wh_5915_\w+)\(", outside)) - {"wh_5915_call", "wh_5915_validate", "wh_5915_counts"}:
            e.append("harness: helpers chamados fora do subbloco")
        if re.search(r"public\.network_(report_purge|sanction_purge|message_purge|report_create|apply)\(", outside):
            e.append("harness: núcleo chamado fora do subbloco")
        if not re.search(r"raise exception 'MS915' using errcode = 'P0001';\s*$", inside.rstrip()):
            e.append("harness: subbloco não termina no abortamento intencional MS915")
        if "res := res || jsonb_build_object('id','X.1','ok', false" not in v[i1:]:
            e.append("harness: erro inesperado não vira falha X.1")
    dels = re.findall(r"delete from auth\.users u where u\.id = (u_[a-z]);", body_)
    if dels != ["u_c"] or len(re.findall(r"delete from auth\.users\b", body_)) != 1:
        e.append("harness: exclusões de conta diferentes da única de fixture")
    for u in dels:
        if f"    delete from public.inventory i0 where i0.owner_user_id = {u};\n    delete from auth.users u where u.id = {u};" not in body_:
            e.append(f"harness: exclusão de {u} sem remover antes o inventário")
    if re.search(r"(?i)insert\s+into\s+public\.network_(moderator|reviewer)\b", body_):
        e.append("harness: concessão de papel por insert direto")
    written = set(re.findall(r"(?i)(?:insert\s+into|update|delete\s+from)\s+((?:public|auth)\.\w+)", body_))
    cnt = body_[body_.find("create or replace function pg_temp.wh_5915_counts()"):body_.find("create or replace function pg_temp.wh_5915_validate()")]
    counted = set(re.findall(r"from ((?:public|auth)\.\w+)\)", cnt))
    if written - counted:
        e.append(f"harness: tabelas escritas fora das contagens: {sorted(written - counted)}")
    for t in B.TABLES:
        if f"public.{t}" not in counted:
            e.append(f"harness: resíduo sem public.{t}")
    if "b_counts := pg_temp.wh_5915_counts();" not in body_ or "e_counts := pg_temp.wh_5915_counts();" not in body_:
        e.append("harness: contagens de resíduo antes/depois ausentes")
    return e


def run_checks(h: str, run: str) -> list[str]:
    e = reserved_identifier_errors(run, "RUN")
    e.extend(helper_contract_errors(run, "RUN"))
    try:
        if run != B.build_run(h):
            e.append("RUN 5915 difere do gerador (moldura + harness byte a byte)")
    except SystemExit as x:
        e.append(f"moldura: {x}")
    s = strip_comments(run)
    if re.search(r"(?im)^\s*(begin|commit|rollback)\s*;|^\s*set\s+session\b", s):
        e.append("RUN: controle de transação")
    if s.count("raise exception using") != 1 or f"'{B.SENTINEL_OK}'" not in s or f"'{B.SENTINEL_NO}'" not in s:
        e.append("RUN: sentinela única C3EOK/C3ENO ausente")
    if re.search(r"C2A(OK|NO)|C4M(OK|NO)|C4T(OK|NO)|C3R(OK|NO)|C3C(OK|NO)|C3K(OK|NO)|C3D(OK|NO)|wh_5905|wh_591[0-4]|wh_5909", run):
        e.append("RUN: sentinela/nome de outro harness")
    for need in ("constraint c2_trap_fk references c2_trap_parent (id) deferrable initially deferred",
                 "'C2 T6: tabelas da 5428 com dados — RECUSAR'", "'C2 T6: 5427 ou 5428 ausente — RECUSAR'",
                 f"v_total = {B.EXPECTED} and v_passes = {B.EXPECTED}", "SET TRANSACTION READ WRITE;"):
        if need not in run:
            e.append(f"RUN sem: {need[:50]}")
    return e


# ---------------------------------------------------------------- modelo executável (espelho da 5428)
INF = datetime.max
ORDER = ["WARNING", "SUSPENSION_7", "SUSPENSION_30", "TERMINATION"]
DUR = {"WARNING": timedelta(0), "SUSPENSION_7": timedelta(days=7), "SUSPENSION_30": timedelta(days=30)}


def dec_end(d: dict) -> datetime:
    ends = d["ends"] if d["ends"] is not None else INF
    return min([ends] + [ev["effect"] for ev in d["events"]])


def restriction(decs: list[dict], now: datetime) -> dict | None:
    act = [d for d in decs if d["kind"] != "WARNING" and d["starts"] <= now and dec_end(d) > now]
    if not act:
        return None
    if any(dec_end(d) == INF for d in act):
        return {"kind": "TERMINATION", "ends": None}
    return {"kind": "SUSPENSION" if any(d.get("eff", d["kind"]) != "PRECAUTION" for d in act) else "PRECAUTION",
            "ends": max(dec_end(d) for d in act)}


def reduce(d: dict, to: str, now: datetime) -> bool:
    cur = d.get("eff", d["kind"])
    if cur == "PRECAUTION" or to not in DUR or ORDER.index(to) >= ORDER.index(cur):
        return False
    d["events"].append({"kind": "REDUCED", "effect": min(dec_end(d), d["starts"] + DUR[to])})
    d["eff"] = to
    return True


def can_appeal(decided: datetime, now: datetime, filed: bool) -> bool:
    return not filed and now <= decided + timedelta(days=15)


def can_return(d: dict, now: datetime, last_review: datetime | None) -> bool:
    return (d["kind"] == "TERMINATION" and dec_end(d) == INF and now >= d["starts"] + timedelta(days=365)
            and (last_review is None or last_review <= now - timedelta(days=365)))


def preserved(decided: datetime | None, appeal: str | None, hold_until: datetime | None, now: datetime) -> bool:
    window = decided is not None and now < decided + timedelta(days=15) and appeal is None
    return window or appeal == "PENDING" or (hold_until is not None and hold_until > now)


def easter(y: int) -> datetime:
    a, b, c = y % 19, y // 100, y % 100
    d, e_, f = b // 4, b % 4, (b + 8) // 25
    g = (b - f + 1) // 3
    h = (19 * a + b - d - g + 15) % 30
    i, k = c // 4, c % 4
    l_ = (32 + 2 * e_ + 2 * i - h - k) % 7
    m = (a + 11 * h + 22 * l_) // 451
    return datetime(y, (h + l_ - 7 * m + 114) // 31, ((h + l_ - 7 * m + 114) % 31) + 1)


def expected_holidays() -> set[str]:
    """Calendário operacional (A4): feriados nacionais fixos, Paixão de Cristo e os pontos facultativos de Carnaval e
    Corpus Christi adotados pela operação, 2026–2028 — calculado de forma independente da migration."""
    out: set[str] = set()
    for y in (2026, 2027, 2028):
        e = easter(y)
        out |= {f"{y}-{md}" for md in ("01-01", "04-21", "05-01", "09-07", "10-12", "11-02", "11-15", "11-20", "12-25")}
        out |= {(e + timedelta(days=n)).strftime("%Y-%m-%d") for n in (-48, -47, -2, 60)}
    return out


def business_due(start: datetime, days: int, holidays: set[str]) -> datetime:
    """Espelho de network_business_due (datas locais de São Paulo)."""
    d = start.date()
    left = days
    while left > 0:
        d = d + timedelta(days=1)
        if d.isoweekday() < 6 and d.isoformat() not in holidays:
            left -= 1
    return datetime(d.year, d.month, d.day) + timedelta(days=1)


def norm(t: str) -> str:
    """Espelho de network_text_norm."""
    t = t.lower().translate(str.maketrans("áàâãäéèêëíìîïóòôõöúùûüçñ", "aaaaaeeeeiiiiooooouuuucn"))
    return re.sub(r"\s+", " ", t).strip()


def reproduces(protected: str, text: str, std: list[str]) -> bool:
    """Espelho da verificação de reprodução parcial (A3): n-gramas de 12 normalizados, exceto os contidos (sem as
    pontas em branco) no vocabulário padronizado."""
    p, t, s = norm(protected), norm(text), [norm(x) for x in std]
    pg = {p[i:i + 12] for i in range(len(p) - 11)}
    tg = {t[i:i + 12] for i in range(len(t) - 11)}
    return any(not any(g.strip() in x for x in s) for g in pg & tg)


def a3_model() -> list[str]:
    e = []
    msg = "O comprador enviou informações pessoais durante a conversa."
    msg2 = "Isso é assédio, ameaça ou discriminação contra o Zé Fulano."
    std = ["Assédio, ameaça ou discriminação", "Compartilhamento indevido de dados pessoais"]
    must = ["enviou infor", "a pessoa enviou informações pessoais na troca", "O comprador enviou algo", "houve informações pessoais",
            "tudo ocorreu durante a conversa.", "O COMPRADOR ENVIOU", "houve   informações \n  pessoais", "houve informacoes pessoais"]
    for t in must:
        if not reproduces(msg, t, std):
            e.append(f"modelo A3: reprodução não detectada: {t!r}")
    if reproduces(msg, "houve xenviou infox sem mais", std):
        e.append("modelo A3: 11 caracteres não devem bastar")
    if reproduces(msg2, "conduta enquadrada em Assédio, ameaça ou discriminação", std):
        e.append("modelo A3: linguagem padronizada recusada (falso positivo)")
    if not reproduces(msg2, "Assédio, ameaça ou discriminação contra o Zé", std) or not reproduces(msg2, "contra o Zé Fulano houve", std):
        e.append("modelo A3: exceção padronizada abriu passagem para conteúdo protegido")
    return e


def model_checks(mig: str | None = None) -> list[str]:
    e = a3_model()
    text = mig if mig is not None else B.MIG.read_text(encoding="utf-8")
    seeded = set(re.findall(r"^  \('(20\d\d-\d\d-\d\d)', '", text.split("insert into public.network_business_holiday (day, label) values\n")[1].split(";")[0], re.M))
    if seeded != expected_holidays():
        e.append(f"modelo: calendário de dias não úteis diverge do cálculo independente: {sorted(seeded ^ expected_holidays())}")
    hol = seeded
    if business_due(datetime(2026, 12, 24, 15), 5, hol) != datetime(2027, 1, 5) \
            or business_due(datetime(2027, 2, 5, 10), 2, hol) != datetime(2027, 2, 12) \
            or business_due(datetime(2026, 12, 26, 10), 1, hol) != datetime(2026, 12, 29):
        e.append("modelo: dias úteis (fins de semana e feriados fora; conta a partir do dia seguinte)")
    t0 = datetime(2027, 1, 1)
    s7 = {"kind": "SUSPENSION_7", "starts": t0, "ends": t0 + timedelta(days=7), "events": []}
    if restriction([s7], t0 + timedelta(days=6, hours=23)) is None or restriction([s7], t0 + timedelta(days=7)) is not None:
        e.append("modelo: suspensão termina exatamente pela data")
    w = {"kind": "WARNING", "starts": t0, "ends": t0, "events": []}
    if restriction([w], t0) is not None:
        e.append("modelo: advertência não restringe")
    s30 = {"kind": "SUSPENSION_30", "starts": t0, "ends": t0 + timedelta(days=30), "events": []}
    if reduce(dict(s30, events=[]), "TERMINATION", t0) or reduce(dict(s30, events=[]), "SUSPENSION_30", t0):
        e.append("modelo: redução só para medida mais leve")
    r = dict(s30, events=[])
    reduce(r, "SUSPENSION_7", t0 + timedelta(days=1))
    if dec_end(r) != t0 + timedelta(days=7) or dec_end(r) > dec_end(s30):
        e.append("modelo: redução nunca prolonga")
    late = dict(s30, events=[])
    reduce(late, "SUSPENSION_7", t0 + timedelta(days=10))
    if restriction([late], t0 + timedelta(days=10)) is not None:
        e.append("modelo: redução para prazo já vencido encerra a restrição")
    term = {"kind": "TERMINATION", "starts": t0, "ends": None, "events": []}
    if restriction([term], t0 + timedelta(days=5000)) != {"kind": "TERMINATION", "ends": None}:
        e.append("modelo: encerramento sem fim")
    ann = dict(s7, events=[{"kind": "ANNULLED", "effect": t0 + timedelta(days=1)}])
    if restriction([ann], t0 + timedelta(days=1)) is not None:
        e.append("modelo: anulação cessa o efeito na hora")
    if restriction([ann, s30], t0 + timedelta(days=1)) != {"kind": "SUSPENSION", "ends": t0 + timedelta(days=30)}:
        e.append("modelo: sanções simultâneas independentes")
    if not can_appeal(t0, t0 + timedelta(days=15), False) or can_appeal(t0, t0 + timedelta(days=15, seconds=1), False) \
            or can_appeal(t0, t0, True):
        e.append("modelo: recurso único em até 15 dias")
    if can_return(term, t0 + timedelta(days=364), None) or not can_return(term, t0 + timedelta(days=365), None) \
            or can_return(term, t0 + timedelta(days=400), t0 + timedelta(days=380)):
        e.append("modelo: retorno a partir de 12 meses e de 12 meses da última análise")
    if not preserved(t0, None, None, t0 + timedelta(days=14)) or preserved(t0, None, None, t0 + timedelta(days=15)) \
            or not preserved(t0, "PENDING", None, t0 + timedelta(days=200)) or preserved(t0, "UPHELD", None, t0 + timedelta(days=200)) \
            or not preserved(None, None, t0 + timedelta(days=1), t0):
        e.append("modelo: preservação (prazo de recurso, recurso pendente, preservação excepcional)")
    return e


def main() -> int:
    mig = B.MIG.read_text(encoding="utf-8")
    pre, post, rb, guard = (p.read_text(encoding="utf-8") for p in (B.PRE, B.POST, B.RB, B.RB_GUARD))
    hz, run = B.HARNESS.read_text(encoding="utf-8"), B.RUN.read_text(encoding="utf-8")
    if pre != B.build_pre():
        FAILS.append("PRE difere do gerador")
    if post != B.build_post(mig):
        FAILS.append("POST difere do gerador")
    if rb != B.build_rollback():
        FAILS.append("ROLLBACK difere do gerador")
    if guard != B.build_rollback_guard():
        FAILS.append("GUARDA difere do gerador")
    for name, t in (("5428", mig), ("PRE", pre), ("POST", post), ("ROLLBACK", rb), ("GUARDA", guard), ("harness", hz), ("RUN", run)):
        if "\r" in t:
            FAILS.append(f"{name}: CRLF")
    FAILS.extend(migration_checks(mig) + gate_checks(pre, post) + rollback_checks(rb) + guard_checks(guard) + manifest_checks()
                 + model_checks() + harness_checks(hz, run, mig) + run_checks(hz, run))

    def sub(t: str, a: str, b: str) -> str:
        if t.count(a) < 1:
            raise LookupError(f"mutação sem alvo: {a[:60]}")
        return t.replace(a, b, 1)

    M = migration_checks
    H = lambda t: harness_checks(t, run, mig)  # noqa: E731
    muts = [
        ("sem exigir revisor", lambda: M(sub(mig, "  if p_kind <> 'WARNING'\n     and not exists", "  if false\n     and not exists"))),
        ("cautelar dispensada de revisor", lambda: M(sub(mig, "  if p_kind <> 'WARNING'\n     and not exists", "  if p_kind not in ('WARNING', 'PRECAUTION')\n     and not exists"))),
        ("revisor pode ser o decisor", lambda: M(sub(mig, "     and p_reviewer is distinct from p_decider\n", "\n"))),
        ("revisor parte do caso", lambda: M(sub(mig, "     and not public.network_moderation_conflict(p_reviewer, p_case)\n", "\n"))),
        ("conflito sem denunciante", lambda: M(sub(mig, "           or exists (select 1 from public.network_report r where r.case_id = p_case and r.reporter_id = p_uid)\n", "\n"))),
        ("decisão sem conflito", lambda: M(sub(mig, "  if p_case is null or p_decision_key is null or public.network_moderation_conflict(v_uid, p_case) then", "  if p_case is null or p_decision_key is null then"))),
        ("evidência da 2a sem conflito", lambda: M(sub(mig, "  if public.network_moderation_conflict(v_uid, p_case) then\n    return jsonb_build_object('status', 'NOT_FOUND');\n  end if;\n  if not exists (select 1 from public.network_report r join", "  if not exists (select 1 from public.network_report r join"))),
        ("cautelar de 14 dias", lambda: M(sub(mig, "ends_at <= starts_at + interval '7 days')", "ends_at <= starts_at + interval '14 days')"))),
        ("cautelar sem evidência consultada", lambda: M(sub(mig, "                    where a.case_id = p_case and a.kind = 'EVIDENCE' and a.moderator_id = v_uid) then", "                    where a.case_id = p_case and a.kind = 'EVIDENCE') then"))),
        ("cadeia de cautelares", lambda: M(sub(mig, "and d.starts_at > pg_catalog.clock_timestamp() - interval '30 days') then\n      return jsonb_build_object('status', 'PRECAUTION_RECENT');", "and false) then\n      return jsonb_build_object('status', 'PRECAUTION_RECENT');"))),
        ("cautelar em categoria comum", lambda: M(sub(mig, "    if p_category not in ('HARASSMENT', 'FRAUD', 'PERSONAL_DATA')\n", "    if p_category not in ('HARASSMENT', 'FRAUD', 'PERSONAL_DATA', 'SPAM')\n"))),
        ("prazo de recurso de 30 dias", lambda: M(sub(mig, "if pg_catalog.clock_timestamp() > d.decided_at + interval '15 days' then", "if pg_catalog.clock_timestamp() > d.decided_at + interval '30 days' then"))),
        ("recurso de decisão alheia", lambda: M(sub(mig, "x.id = p_decision and x.subject_id = v_uid;\n  if not found then\n    return jsonb_build_object('status', 'NOT_FOUND');\n  end if;\n  if p_statement is null or char_length(btrim(p_statement)) not between 20 and 1000 then\n    return jsonb_build_object('status', 'INVALID');\n  end if;\n  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2b-decision:' || d.id::text, 0));\n  select a.id", "x.id = p_decision;\n  if not found then\n    return jsonb_build_object('status', 'NOT_FOUND');\n  end if;\n  if p_statement is null or char_length(btrim(p_statement)) not between 20 and 1000 then\n    return jsonb_build_object('status', 'INVALID');\n  end if;\n  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2b-decision:' || d.id::text, 0));\n  select a.id"))),
        ("recurso condicionado à participação (A2)", lambda: M(sub(mig, "  select a.id into v_id from public.network_appeal a where a.decision_id = d.id;", "  if public.network_status_for(v_uid) ->> 'status' <> 'ACTIVE' then return jsonb_build_object('status', 'NOT_PARTICIPANT'); end if;\n  select a.id into v_id from public.network_appeal a where a.decision_id = d.id;"))),
        ("redução prolonga", lambda: M(sub(mig, "    v_end := least(public.network_decision_end(d.id),\n                   d.starts_at", "    v_end := (\n                   d.starts_at"))),
        ("redução para mais grave", lambda: M(sub(mig, "                                   or array_position(array['WARNING', 'SUSPENSION_7', 'SUSPENSION_30', 'TERMINATION'], p_reduce_to)\n                                      >= array_position(array['WARNING', 'SUSPENSION_7', 'SUSPENSION_30', 'TERMINATION'], v_kind))) then", "                                   )) then"))),
        ("anulação sem efeito imediato", lambda: M(sub(mig, "values (d.id, 'ANNULLED', v_now, v_uid, btrim(p_rationale));", "values (d.id, 'ANNULLED', coalesce(d.ends_at, v_now), v_uid, btrim(p_rationale));"))),
        ("revisão sem independência", lambda: M(sub(mig, "  if not public.network_reviewer_eligible(v_uid, d.case_id, d.decided_by) then\n    return jsonb_build_object('status', 'SAME_PERSON');\n  end if;\n  v_kind", "  v_kind"))),
        ("restrito continua candidato", lambda: M(sub(mig, "     and not public.network_restriction_active(p.user_id)\n", "\n"))),
        ("restrição ignora o fim efetivo", lambda: M(sub(mig, "   where x.eff_end > pg_catalog.clock_timestamp()\n", "\n"))),
        ("advertência restringe", lambda: M(sub(mig, "           where p_uid is not null and d.subject_id = p_uid and d.kind <> 'WARNING'\n", "           where p_uid is not null and d.subject_id = p_uid\n"))),
        ("encerramento por update direto", lambda: M(sub(mig, "    v_left := public.network_terminate_participation(c.reported_id);", "    update public.network_participation p set status = 'LEFT' where p.user_id = c.reported_id;"))),
        ("sanção suspende a conta", lambda: M(sub(mig, "    v_left := public.network_terminate_participation(c.reported_id);", "    v_left := public.network_terminate_participation(c.reported_id);\n    update auth.users u set banned_until = 'infinity' where u.id = c.reported_id;"))),
        # ---- AUDIT-CORRECTION-01
        ("A1 regra não enquadra a categoria", lambda: M(sub(mig, "  if not (p_category = any (v_rcats)) then", "  if false then"))),
        ("A1 categoria fora das denúncias aceita", lambda: M(sub(mig, "    if p_reclassification is null or char_length(btrim(p_reclassification)) not between 30 and 1000 then\n      return jsonb_build_object('status', 'CATEGORY_NOT_IN_CASE');", "    if false then\n      return jsonb_build_object('status', 'CATEGORY_NOT_IN_CASE');"))),
        ("A1 reenquadramento sem evidência", lambda: M(sub(mig, "  else\n    if p_reclassification is null or char_length(btrim(p_reclassification)) not between 30 and 1000 then\n      return jsonb_build_object('status', 'CATEGORY_NOT_IN_CASE');\n    end if;\n    if not exists (select 1 from public.network_moderation_access a\n                    where a.case_id = p_case and a.kind = 'EVIDENCE' and a.moderator_id = v_uid) then", "  else\n    if p_reclassification is null or char_length(btrim(p_reclassification)) not between 30 and 1000 then\n      return jsonb_build_object('status', 'CATEGORY_NOT_IN_CASE');\n    end if;\n    if false then"))),
        ("A1 reenquadramento gratuito", lambda: M(sub(mig, "  if p_category = any (v_ccats) then\n    if p_reclassification is not null then\n      return jsonb_build_object('status', 'INVALID');", "  if p_category = any (v_ccats) then\n    if false then\n      return jsonb_build_object('status', 'INVALID');"))),
        ("A1 tabela sem vínculo", lambda: M(sub(mig, "  constraint chk_network_decision_reclassification check ((reclassification is null) = (category = any (case_categories))", "  constraint chk_network_decision_reclassification check (true"))),
        ("A2 compulsório registrado como LEAVE", lambda: M(sub(mig, "select p_uid, g.purpose, g.version, 'REVOKED', 'MODERATION' from gone g;", "select p_uid, g.purpose, g.version, 'REVOKED', 'LEAVE' from gone g;"))),
        ("A2 encerramento pela saída voluntária", lambda: M(sub(mig, "    v_left := public.network_terminate_participation(c.reported_id);", "    perform public.network_apply(c.reported_id, 'LEAVE');"))),
        ("A2 saída voluntária anterior marcada", lambda: M(sub(mig, "  if not found or v_current = 'LEFT' then\n    return null;", "  if not found then\n    return null;"))),
        ("A2 estado sem distinção", lambda: M(sub(mig, "and d.participation_left_at = r.left_at), false)", "), false)"))),
        ("A2 encerramento diverge da saída homologada", lambda: M(sub(mig, "     set status = 'LEFT', left_at = now(), paused_at = null, updated_at = now()\n   where p.user_id = p_uid\n  returning", "     set status = 'LEFT', left_at = now(), updated_at = now()\n   where p.user_id = p_uid\n  returning"))),
        ("A3 interna exposta ao afetado", lambda: M(sub(mig, "'public_rationale', d.public_rationale, 'decided_at', d.decided_at, 'starts_at', d.starts_at,\n                    'ends_at', nullif(public.network_decision_end(d.id), 'infinity'::timestamptz),\n                    'state',", "'public_rationale', d.rationale, 'decided_at', d.decided_at, 'starts_at', d.starts_at,\n                    'ends_at', nullif(public.network_decision_end(d.id), 'infinity'::timestamptz),\n                    'state',"))),
        ("A3 decisão sem validar texto comunicado", lambda: M(sub(mig, "  v_issue := public.network_public_text_issue(p_case, p_public_rationale);\n  if v_issue is not null then", "  v_issue := null;\n  if v_issue is not null then"))),
        ("A3 apelido do denunciante aceito", lambda: M(sub(mig, "and position(public.network_text_norm(p.nickname) in v_text) > 0) then", "and false) then"))),
        ("A3 comparação só do texto inteiro", lambda: M(sub(mig, "    select 1 from pg join tg on tg.g = pg.g\n     where not exists (select 1 from std where position(btrim(pg.g) in std.s) > 0)", "    select 1 from prot pr where position(pr.t in v_text) > 0"))),
        ("A3 limite de 13 caracteres", lambda: M(sub(mig, "c_gram  constant integer := 12;", "c_gram  constant integer := 13;"))),
        ("A3 limite de 11 caracteres", lambda: M(sub(mig, "c_gram  constant integer := 12;", "c_gram  constant integer := 11;"))),
        ("A3 sem normalização", lambda: M(sub(mig, "  select btrim(regexp_replace(translate(lower(coalesce(p, '')), 'áàâãäéèêëíìîïóòôõöúùûüçñ', 'aaaaaeeeeiiiiooooouuuucn'),\n                              '\\s+', ' ', 'g'))", "  select coalesce(p, '')"))),
        ("A3 sem acentos na normalização", lambda: M(sub(mig, "translate(lower(coalesce(p, '')), 'áàâãäéèêëíìîïóòôõöúùûüçñ', 'aaaaaeeeeiiiiooooouuuucn')", "lower(coalesce(p, ''))"))),
        ("A3 mensagens fora da validação", lambda: M(sub(mig, "       where r.case_id = p_case\n      union\n", "       where false\n      union\n"))),
        ("A3 relatos fora da validação", lambda: M(sub(mig, "      select public.network_text_norm(r.details) from public.network_report r\n       where r.case_id = p_case and r.details is not null", "      select public.network_text_norm(r.details) from public.network_report r\n       where false"))),
        ("A3 exceção abrange conteúdo protegido", lambda: M(sub(mig, "      select public.network_text_norm(ru.title) as s from public.network_rule ru where ru.active", "      select public.network_text_norm(e2.body) as s from public.network_report_evidence e2"))),
        ("A3 exceção por sobreposição parcial", lambda: M(sub(mig, "where not exists (select 1 from std where position(btrim(pg.g) in std.s) > 0)", "where not exists (select 1 from std where std.s like '%' || left(btrim(pg.g), 4) || '%')"))),
        ("A3 sem limite de custo", lambda: M(sub(mig, "  if v_total > c_limit then\n    return 'VERIFICATION_LIMIT';\n  end if;\n", ""))),
        ("A3 fallback para a interna", lambda: M(sub(mig, "'public_rationale', d.public_rationale, 'decided_at', d.decided_at, 'starts_at', d.starts_at,\n                    'ends_at', nullif(public.network_decision_end(d.id), 'infinity'::timestamptz),\n                    'state',", "'public_rationale', coalesce(d.public_rationale, d.rationale), 'decided_at', d.decided_at, 'starts_at', d.starts_at,\n                    'ends_at', nullif(public.network_decision_end(d.id), 'infinity'::timestamptz),\n                    'state',"))),
        ("A3 retorno sem validar texto", lambda: M(sub(mig, "create function public.moderation_review_return", "create function public.moderation_review_return") .replace("  v_issue := public.network_public_text_issue(d.case_id, p_public_rationale);\n  if v_issue is not null then\n    return jsonb_build_object('status', 'PUBLIC_TEXT_REJECTED', 'reason', v_issue);\n  end if;\n  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2b-decision:' || d.id::text, 0));\n  select * into q", "  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2b-decision:' || d.id::text, 0));\n  select * into q"))),
        ("A3 modelo: comparação inteira", lambda: (lambda f: (globals().__setitem__("reproduces", lambda p, t, std: norm(p) in norm(t)), model_checks(), globals().__setitem__("reproduces", f))[1])(reproduces)),
        ("A3 revisão sem validar texto", lambda: M(sub(mig, "  v_issue := public.network_public_text_issue(d.case_id, p_public_rationale);", "  v_issue := null;"))),
        ("A4 meta em dias corridos", lambda: M(sub(mig, "      select public.network_business_due(a.filed_at, 5), jsonb_build_object(", "      select a.filed_at + interval '7 days', jsonb_build_object("))),
        ("A4 fim de semana útil", lambda: M(sub(mig, "extract(isodow from v_day) < 6", "extract(isodow from v_day) < 8"))),
        ("A4 meta anula recurso", lambda: M(sub(mig, "    'appeals_overdue', (select count(*) from public.network_appeal a", "    'x', (select 1 from public.network_business_due(now(), 1) z), 'appeals_overdue', (select count(*) from public.network_appeal a")) + M(sub(mig, "  update public.network_evidence_hold h set released_at", "  update public.network_appeal a set status = 'ANNULLED' where public.network_business_due(a.filed_at, 5) < now();\n  update public.network_evidence_hold h set released_at"))),
        ("A4 feriado faltando no calendário", lambda: model_checks(sub(mig, "  ('2027-02-09', 'Carnaval (ponto facultativo)'),\n", ""))),
        ("sanção pela suspensão global", lambda: M(sub(mig, "  perform public.network_sanction_notify(c.reported_id, v_id, 'DECISION');", "  perform public.network_connection_suspended();\n  perform public.network_sanction_notify(c.reported_id, v_id, 'DECISION');"))),
        ("retorno antes de 12 meses", lambda: M(sub(mig, "if v_now < d.decided_at + interval '12 months'", "if v_now < d.decided_at + interval '1 month'"))),
        ("retorno restaura conexões", lambda: M(sub(mig, "    values (d.id, 'RETURN_GRANTED', v_now, v_uid, btrim(p_rationale));", "    values (d.id, 'RETURN_GRANTED', v_now, v_uid, btrim(p_rationale));\n    insert into public.network_connection (user_low, user_high, request_id) select 1, 2, 3 where false;"))),
        ("autoconcessão de revisão", lambda: M(sub(mig, "  if p_user = v_uid then\n    return jsonb_build_object('status', 'SELF_GRANT_FORBIDDEN');\n  end if;\n  if p_user is null or not exists (select 1 from public.network_moderator m", "  if p_user is null or not exists (select 1 from public.network_moderator m"))),
        ("revisor sem ser moderador", lambda: M(sub(mig, "not exists (select 1 from public.network_moderator m where m.user_id = p_user)", "false"))),
        ("concessão automática", lambda: M(sub(mig, "-- ---------------------------------------------------------------- internas", "insert into public.network_reviewer (user_id) select m.user_id from public.network_moderator m;\n-- ---------------------------------------------------------------- internas"))),
        ("decisão automática por gatilho", lambda: M(sub(mig, "-- ---------------------------------------------------------------- internas", "create trigger trg_x after insert on public.network_report for each row execute function public.network_append_only_guard();\n-- ---------------------------------------------------------------- internas"))),
        ("purga sem preservar recurso", lambda: M(sub(mig, "     and not public.network_case_preserved(c.id, v_now);", "     ;"))),
        ("preservação de 365 dias", lambda: M(sub(mig, "review_at <= created_at + interval '90 days'", "review_at <= created_at + interval '365 days'"))),
        ("preservação ilimitada por caso", lambda: M(sub(mig, "from public.network_evidence_hold h where h.case_id = p_case) >= 2", "from public.network_evidence_hold h where h.case_id = p_case) >= 2000"))),
        ("retenção administrativa indefinida", lambda: M(sub(mig, "   where public.network_decision_end(d.id) < v_now - interval '24 months'\n", "   where false\n"))),
        ("decisão mutável", lambda: M(sub(mig, "create trigger trg_network_decision_append_only before update on public.network_decision\n  for each row execute function public.network_append_only_guard('subject_id', 'decided_by');\n", ""))),
        ("decisão apagada com a conta", lambda: M(sub(mig, "  constraint fk_network_decision_subject foreign key (subject_id)\n    references auth.users (id) on update restrict on delete set null", "  constraint fk_network_decision_subject foreign key (subject_id)\n    references auth.users (id) on update restrict on delete cascade"))),
        ("tabela sem RLS", lambda: M(sub(mig, "alter table public.network_appeal enable row level security;\n", ""))),
        ("pública aberta a anon", lambda: M(sub(mig, "revoke all on function public.list_my_moderation_decisions() from anon;\n", ""))),
        ("saída com id de moderador", lambda: M(sub(mig, "                    'mine', d.decided_by = v_uid,", "                    'mine', d.decided_by = v_uid, 'decided_by', d.decided_by,"))),
        ("substituição divergente", lambda: M(sub(mig, "             or public.network_restriction_active(r.requester_id) then null\n", "             or false then null\n"))),
        ("modelo: redução prolonga", lambda: (lambda f: (globals().__setitem__("reduce", lambda d, to, now: (d["events"].append({"kind": "REDUCED", "effect": d["starts"] + DUR.get(to, timedelta(0)) + timedelta(days=1)}), True)[1] if to in DUR and to != d["kind"] and ORDER.index(to) < ORDER.index(d["kind"]) else False), model_checks(), globals().__setitem__("reduce", f))[1])(reduce)),
        ("POST sem imutabilidade", lambda: gate_checks(pre, sub(post, "'imutabilidade', ", "'x_', "))),
        ("PRE sem corpos homologados", lambda: gate_checks(sub(pre, "'corpos_homologados', ", "'x_', "), post)),
        ("rollback sem a recusa", lambda: rollback_checks(sub(rb, "  if not (not exists (select 1 from public.network_reviewer)", "  if false and not (not exists (select 1 from public.network_reviewer)"))),
        ("rollback sem trava", lambda: rollback_checks(re.sub(r"lock table [^;]+;\n", "", rb, count=1))),
        ("rollback sem restaurar status_for", lambda: rollback_checks(rb.replace(B.homologated_definition("network_status_for"), "-- removido", 1))),
        ("guarda incompleta", lambda: guard_checks(sub(guard, "  'sem_appeal', ", "  'x_', "))),
        ("harness sem abortamento final", lambda: H(sub(hz, "    execute 'reset role';\n    raise exception 'MS915' using errcode = 'P0001';\n  exception when others then", "    execute 'reset role';\n  exception when others then"))),
        ("harness exclui conta sem inventário", lambda: H(sub(hz, "    delete from public.inventory i0 where i0.owner_user_id = u_c;\n", ""))),
        ("harness concede revisão direto", lambda: H(sub(hz, "  -- G. Fundações", "  insert into public.network_reviewer (user_id) values (gen_random_uuid());\n  -- G. Fundações"))),
        ("harness sem prova de conflito", lambda: H(sub(hz, "'id','K1.1'", "'id','K9.1'"))),
        ("harness sem prova de bloqueio na leitura", lambda: H(sub(hz, "      and j5 = '{\"status\": \"CLOSED\"}'::jsonb,", "      and true,"))),
        ("md5 de fundação trocado", lambda: H(hz.replace(B.base_md5s()["network_conversation_view"], "0" * 32, 1))),
        ("identificador reservado 'by' (42601)", lambda: H(sub(hz, "bx uuid; v_msg_a3_second uuid;", "bx uuid; by uuid;"))),
        ("identificador reservado em helper do harness", lambda: H(sub(hz, "declare v text;", "declare v text; order integer;"))),
        ("identificador reservado na migration", lambda: M(sub(mig, "  v_rcats text[];", "  v_rcats text[];\n  limit integer;"))),
        ("identificador reservado no RUN", lambda: run_checks(hz, run.replace("bx uuid; v_msg_a3_second uuid;", "bx uuid; by uuid;", 1))),
        ("RUN com sentinela de outro harness", lambda: run_checks(hz, run.replace("'C3EOK'", "'C3DOK'"))),
        # HELPER-FIX-01 (run-20261212T022352Z, C3ENO, 42883): contrato das funções auxiliares.
        ("definição de wh_5915_item removida (42883)", lambda: H(sub(hz, hz[hz.index(ITEM_DEF):hz.index("create or replace function pg_temp.wh_5915_counts()")], ""))),
        ("definição de wh_5915_item removida do RUN", lambda: run_checks(hz, sub(run, run[run.index(ITEM_DEF):run.index("create or replace function pg_temp.wh_5915_counts()")], ""))),
        ("helper só citado em comentário", lambda: H(sub(hz, ITEM_DEF, "-- " + ITEM_DEF))),
        ("wh_5915_item com 3 parâmetros", lambda: H(sub(hz, "wh_5915_item(p_list jsonb, p_key text, p_field text, p_id uuid)", "wh_5915_item(p_list jsonb, p_key text, p_id uuid)"))),
        ("wh_5915_item com id em texto", lambda: H(sub(hz, "p_field text, p_id uuid)\nreturns jsonb language sql immutable", "p_field text, p_id text)\nreturns jsonb language sql immutable"))),
        ("chamada de wh_5915_item com 3 argumentos", lambda: H(sub(hz, "pg_temp.wh_5915_item(j, 'items', 'appeal_id', ap_b)", "pg_temp.wh_5915_item(j, 'appeal_id', ap_b)"))),
        ("chamada de wh_5915_item com tipo incompatível", lambda: H(sub(hz, "pg_temp.wh_5915_item(j, 'items', 'appeal_id', ap_b)", "pg_temp.wh_5915_item(j, 'items', 'appeal_id', v_txt)"))),
        ("chamada de wh_5915_dec com 7 argumentos", lambda: H(sub(hz, "pg_temp.wh_5915_dec(u_x, 'SUSPENSION_7', clock_timestamp() - interval '8 days', u_m);", "pg_temp.wh_5915_dec(u_x, 'SUSPENSION_7', clock_timestamp() - interval '8 days', u_m, null, null, null);"))),
        ("chamada de wh_5915_dec com 3 argumentos", lambda: H(sub(hz, "pg_temp.wh_5915_dec(u_x, 'SUSPENSION_7', clock_timestamp() - interval '8 days', u_m);", "pg_temp.wh_5915_dec(u_x, 'SUSPENSION_7', clock_timestamp() - interval '8 days');"))),
        ("helper duplicado", lambda: H(sub(hz, "create or replace function pg_temp.wh_5915_counts()", hz[hz.index(ITEM_DEF):hz.index("create or replace function pg_temp.wh_5915_counts()")] + "create or replace function pg_temp.wh_5915_counts()"))),
        ("helper sem assinatura fixada", lambda: H(sub(hz, "pg_temp.wh_5915_item(", "pg_temp.wh_5915_itemx(").replace("pg_temp.wh_5915_item(", "pg_temp.wh_5915_itemx("))),
    ]
    detected = 0
    for name, fn in muts:
        try:
            r = fn()
        except LookupError as x:
            FAILS.append(f"{name}: {x}")
            continue
        except SystemExit:
            r = True  # a identidade das substituições recusou a mutação
        if r:
            detected += 1
        else:
            FAILS.append(f"mutação NÃO detectada: {name}")
    print(f"modelo (vigência, recursos, retorno, preservação): {len(model_checks()) == 0 and 'PASS' or 'FAIL'} · harness 5915: "
          f"{len(harness_checks(hz, run, mig) + run_checks(hz, run)) == 0 and 'PASS' or 'FAIL'} "
          f"({B.EXPECTED} verificações, {len(REQUIREMENTS)} grupos de requisitos) · mutações detectadas: {detected}/{len(muts)}")
    if FAILS:
        print("STATIC CHECK CI-03c-2b: FAIL")
        for f in FAILS:
            print("  -", f)
        return 1
    print("STATIC CHECK CI-03c-2b: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
