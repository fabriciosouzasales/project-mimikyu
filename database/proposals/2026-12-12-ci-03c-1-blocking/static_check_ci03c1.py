"""CI-03c-1 — verificação estática proporcional da 5426, dos gates, do rollback, dos manifestos, do harness 5913 e da
moldura, com testes de mutação dos controles críticos (cada mutação PRECISA ser detectada) e um modelo executável da
decisão de leitura da conversa (D2, D3, D6). Sem parser PostgreSQL: regras textuais. Não conecta a banco algum.

Executar (só a biblioteca padrão do Python >= 3.8):  python -B static_check_ci03c1.py
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_ci03c1 as B  # noqa: E402

FAILS: list[str] = []
# Tabelas que a 5426 pode escrever (efeitos do bloqueio) e as que nunca toca.
ALLOWED_WRITES = {"network_block", "network_conversation_block", "network_connection_request", "network_connection",
                  "network_conversation", "network_conversation_member"}
FORBIDDEN_WRITES = ["network_message", "network_notification", "network_participation", "network_consent",
                    "network_opportunity_reveal", "network_opportunity_hidden", "network_opportunity_view",
                    "network_opportunity_query", "network_trade_match", "trade_availability", "physical_card",
                    "card_wishlist_entry", "collector_location", "inventory"]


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


# ---------------------------------------------------------------- migration
def migration_checks(mig: str) -> list[str]:
    e = []
    code = strip_comments(mig)
    bodies = B.bodies(mig)
    if set(bodies) != set(B.ALL_FUNCS):
        e.append(f"funções ≠ esperadas: {sorted(set(bodies) ^ set(B.ALL_FUNCS))}")
    # Substituição controlada: só as três previstas, com o cabeçalho homologado idêntico (assinatura, retorno, linguagem,
    # volatilidade, search_path) e o md5 homologado conferido no precheck.
    replaced = set(re.findall(r"create or replace function public\.([a-z_]+)\(", code))
    if replaced != set(B.REPLACED):
        e.append(f"create or replace fora das três substituições previstas: {sorted(replaced ^ set(B.REPLACED))}")
    for name, (_sig, fname, md) in B.REPLACED.items():
        canon_h = header(B.canon_text(fname), name).replace("create function", "create or replace function", 1)
        if header(mig, name) != canon_h:
            e.append(f"{name}: cabeçalho difere do homologado (assinatura/retorno/linguagem/volatilidade/search_path)")
        if f"<> '{md}'" not in code:
            e.append(f"precheck sem o md5 homologado de {name}")
    if "raise exception 'PRECHECK 5426: corpo homologado divergente — RECUSAR';" not in code:
        e.append("precheck não recusa corpo divergente")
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
        if "security definer" not in h or "set search_path = ''" not in h:
            e.append(f"{name}: sem security definer/search_path vazio")
        if not re.search(r"v_uid\s+uuid := auth\.uid\(\);", b) or "raise exception 'NOT_AUTHENTICATED'" not in b:
            e.append(f"{name}: identidade não vem de auth.uid()")
        if f"grant execute on function {sig} to authenticated;" not in code:
            e.append(f"{name}: sem grant a authenticated")
        for role in ("public", "anon"):
            if f"revoke all on function {sig} from {role};" not in code:
                e.append(f"{name}: falta revoke de {role}")
        if re.search(r"\b(admin|is_admin|service_role)\b", b):
            e.append(f"{name}: caminho administrativo")
        # Nenhum id de usuário sai: as saídas só têm status, block_id, blocked_at, nickname e a lista.
        outs = re.findall(r"jsonb_build_object\((.*?)\)", b, re.S)
        for o in outs:
            if re.search(r"'(blocker_id|blocked_id|user_id|other|owner_id|requester_id|recipient_id)'", o):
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
    # Suspensão global não representa bloqueio; bloquear é autoproteção (vale com a Rede fechada).
    for name in list(B.PUBLICS) + list(B.INTERNALS):
        if "network_connection_suspended" in bodies.get(name, "") or "network_discovery_open" in bodies.get(name, ""):
            e.append(f"{name}: bloqueio condicionado à suspensão global ou à descoberta")
    # Tabela: autobloqueio impedido, um ativo por sentido, mútuo possível, cascata na exclusão da conta.
    blk = code.split("create table public.network_block (")[1].split(");")[0]
    for need, why in (("check (blocker_id <> blocked_id)", "autobloqueio"),
                      ("references auth.users (id) on update restrict on delete cascade,\n  constraint fk_network_block_blocked",
                       "cascata do autor"),
                      ("constraint fk_network_block_blocked foreign key (blocked_id)\n    references auth.users (id) on update restrict on delete cascade",
                       "cascata do destinatário"),
                      ("constraint uq_network_block_key unique (blocker_id, block_key)", "idempotência pela chave")):
        if need not in blk:
            e.append(f"network_block sem {why}")
    if "create unique index uq_network_block_active on public.network_block (blocker_id, blocked_id) where ended_at is null;" not in code:
        e.append("sem unicidade do bloqueio ativo POR SENTIDO (mútuo independente)")
    mk = code.split("create table public.network_conversation_block (")[1].split(");")[0]
    if re.search(r"(?i)\b(user_id|blocker_id|blocked_id)\b", mk) or "on delete cascade" not in mk:
        e.append("marca da conversa com identidade ou sem cascata com a conversa")
    # (a) gancho: simétrico, só vigente.
    hook = bodies.get("network_opportunity_blocked", "")
    if ("b.pair_low = least(p_a, p_b) and b.pair_high = greatest(p_a, p_b) and b.ended_at is null" not in hook
            or "p_a <> p_b" not in hook):
        e.append("gancho não é o impedimento simétrico do bloqueio vigente")
    # (b) estado da solicitação: histórico do par nas DUAS caixas.
    st = bodies.get("network_request_status", "")
    if st.count("and b.created_at >= r.created_at)") != 2:
        e.append("solicitação anterior ao bloqueio pode voltar com o desbloqueio (D3)")
    # (c) conversa: leitura direcional pelas marcas, não pelo gancho em duas direções.
    vw = bodies.get("network_conversation_view", "")
    for need, why in (("if v_mark_oth or v_left_m or (v_blocked and not v_mark_me) then\n    conv_state := 'CLOSED'; readable := false;",
                       "bloqueado/mútuo/quem saiu não leem (D2, D6)"),
                      ("readable := not v_mark_oth and v_end > pg_catalog.clock_timestamp() - interval '30 days'",
                       "exclusão do autor do bloqueio não devolve a leitura (D3)"),
                      ("or v_left_o or v_blocked or v_mark_me then\n    conv_state := 'CLOSED'; readable := v_end > pg_catalog.clock_timestamp() - interval '30 days'; sendable := false;",
                       "quem bloqueou lê só 30 dias, sem envio (D2)"),
                      ("k.conversation_id = v.id and k.blocker_side = v_side)", "marca do próprio lado"),
                      ("k.conversation_id = v.id and k.blocker_side <> v_side)", "marca do outro lado")):
        if need not in vw:
            e.append(f"conversa sem: {why}")
    if vw.find("v_mark_oth :=") > vw.find("if v_other is null then"):
        e.append("marcas avaliadas depois do ramo da conta excluída")
    if re.search(r"network_opportunity_blocked\(v_other, p_viewer\)", vw):
        e.append("leitura decidida pelo gancho direcional (deve ser pelas marcas)")
    # Núcleo do bloqueio.
    core = bodies.get("network_block_core", "")
    locks = [m.start() for m in re.finditer(r"pg_advisory_xact_lock\(pg_catalog\.hashtextextended\('(ci03c-block:|ci03a-pair:|ci03b-send:)", core)]
    keys = re.findall(r"hashtextextended\('(ci03c-block:|ci03a-pair:|ci03b-send:)' \|\| ([a-z_]+)", core)
    if keys != [("ci03c-block:", "p_viewer"), ("ci03a-pair:", "v_low"), ("ci03b-send:", "v_low"), ("ci03b-send:", "v_high")] or len(locks) != 4:
        e.append("travas do bloqueio fora da ordem autor → par → envio(low) → envio(high)")
    for need, why in (("b.blocker_id = p_viewer and b.block_key = p_key", "idempotência pela chave"),
                      ("b.blocker_id = p_viewer and b.blocked_id = p_other and b.ended_at is null", "idempotência pelo sentido"),
                      ("set status = 'UNAVAILABLE', closed_at = v_now\n   where q.status = 'PENDING'\n     and ((q.requester_id = p_viewer and q.recipient_id = p_other) or (q.requester_id = p_other and q.recipient_id = p_viewer));",
                       "pendentes encerradas nos dois sentidos"),
                      ("set ended_at = v_now, end_reason = 'BLOCKED'\n   where n.user_low = v_low and n.user_high = v_high and n.ended_at is null;",
                       "conexão encerrada em definitivo"),
                      ("insert into public.network_conversation_block (conversation_id, blocker_side, marked_at)", "marca da conversa"),
                      ("set note_read_at = v_now\n   where mm.user_id = p_viewer", "N3 de quem bloqueou lida"),
                      ("c_day    constant integer := 200;", "limite diário proporcional"),
                      ("c_active constant integer := 5000;", "limite de ativos proporcional")):
        if need not in core:
            e.append(f"bloqueio sem {why}")
    # D7 e D3: nada é apagado; desbloquear não restaura nada.
    for name in ("network_block_core", "network_unblock_core", "block_my_collector", "unblock_my_collector"):
        b = bodies.get(name, "")
        if re.search(r"(?i)\bdelete\s+from\b", b):
            e.append(f"{name}: apaga registros (D7)")
    unb = bodies.get("network_unblock_core", "")
    if (re.findall(r"(?i)\b(?:update|insert\s+into)\s+public\.(\w+)", unb) != ["network_block"]
            or "   where x.id = p_block_id and x.blocker_id = p_viewer and x.ended_at is null;" not in unb):
        e.append("desbloqueio mexe além do próprio registro (D3) ou de outro autor")
    purge = bodies.get("network_block_purge", "")
    if "b.ended_at is not null and b.ended_at < pg_catalog.clock_timestamp() - interval '90 days'" not in purge:
        e.append("purga sem a regra dos 90 dias só para desfeitos (D4)")
    lst = bodies.get("list_my_blocked_collectors", "")
    if "where b.blocker_id = v_uid and b.ended_at is null" not in lst:
        e.append("lista mostra bloqueios além dos próprios ativos")
    pub = bodies.get("block_my_collector", "")
    for need, why in (("where n.id = p_ref and v_uid in (n.user_low, n.user_high)", "conexão do próprio"),
                      ("where x.connection_key = p_ref and v_uid in (x.user_low, x.user_high)", "conversa do próprio"),
                      ("where q.id = p_ref and v_uid in (q.requester_id, q.recipient_id)", "solicitação do próprio"),
                      ("where x.viewer_id = v_uid and x.ref = p_ref", "oportunidade revelada ao próprio")):
        if need not in pub:
            e.append(f"resolução do outro sem {why}")
    if (f"select cron.schedule(\n  '{B.CRON_JOB}',\n  '{B.CRON_SCHEDULE}',\n  $cron${B.CRON_COMMAND}$cron$\n)" not in code):
        e.append("retenção sem o agendamento diário")
    for t in FORBIDDEN_WRITES:
        if re.search(rf"(?i)\b(insert\s+into|update|delete\s+from)\s+public\.{t}\b", code):
            e.append(f"escreve em {t}")
    written = set(re.findall(r"(?i)\b(?:insert\s+into|update|delete\s+from)\s+public\.(\w+)", code))
    if written - ALLOWED_WRITES:
        e.append(f"escrita fora do previsto: {sorted(written - ALLOWED_WRITES)}")
    return e


def gate_checks(pre: str, post: str) -> list[str]:
    e = [f"PRE: {x}" for x in gate_errors(pre)] + [f"POST: {x}" for x in gate_errors(post)]
    keys = lambda s: set(re.findall(r"^\s*'([a-z0-9_]+)',", s, re.M))  # noqa: E731
    kp, kq = keys(pre), keys(post)
    for k in ("nao_aplicada", "corpos_homologados", "fundacao", "pg_cron_presente", "sem_agendamento", "descoberta_fechada",
              "conversas_fechadas", "wishlist_matching_nao_publicado"):
        if k not in kp:
            e.append(f"PRE sem {k}")
    for k in ("aplicada", "tabelas_privadas", "tabelas_vazias", "corpos_conferem", "publicas_so_authenticated",
              "internas_fechadas", "definer_so_publicas", "search_path_vazio", "sem_sobrecarga", "exclusao_em_cascata",
              "agendamento", "descoberta_fechada", "conversas_fechadas", "wishlist_matching_nao_publicado"):
        if k not in kq:
            e.append(f"POST sem {k}")
    md5k = {k for k in kp if k.endswith("_md5")}
    if md5k != {"funcoes_base_md5", "acl_base_md5", "tabelas_base_md5"} or md5k != {k for k in kq if k.endswith("_md5")}:
        e.append("chaves *_md5 do PRE e do POST diferentes")
    if any(n in B.BASE_FUNCS for n in B.REPLACED):
        e.append("substituídas dentro de funcoes_base_md5 (PRE ≠ POST por construção)")
    return e


def rollback_checks(rb: str) -> list[str]:
    e = []
    code = strip_comments(rb)
    drops = re.findall(r"(?i)drop\s+(function|table)\s+([^;]+);", code)
    if sorted(d[1].strip() for d in drops if d[0].lower() == "function") != sorted(B.DROP_SIGS):
        e.append("rollback não derruba exatamente as seis funções novas")
    if [d[1].strip() for d in drops if d[0].lower() == "table"] != ["public.network_conversation_block", "public.network_block"]:
        e.append("rollback não derruba exatamente as duas tabelas na ordem")
    for name, d in B.homologated_definitions().items():
        if rb.count(d) != 1:
            e.append(f"rollback não restaura o corpo homologado de {name} byte a byte")
    if f"select cron.unschedule('{B.CRON_JOB}');" not in code:
        e.append("rollback não remove o agendamento")
    if re.search(r"(?i)\b(insert|update|delete|alter|grant|revoke|truncate)\b", code):
        e.append("rollback escreve além de restaurar/derrubar")
    # CI-03c-1-AUDIT-CORRECTION-01: o rollback destrutivo só roda sem NENHUM dado de proteção dos usuários, conferido
    # com as tabelas travadas e ANTES de qualquer restauração, desagendamento ou remoção.
    lock = "lock table public.network_block, public.network_conversation_block, public.network_connection in share row exclusive mode;"
    cond = "if not (" + " and ".join(B.ROLLBACK_SAFE.values()) + ") then\n    raise exception 'ROLLBACK 5426 RECUSADO:"
    i_lock, i_cond = code.find(lock), code.find(cond)
    first_effect = min(x for x in (code.find("select cron.unschedule("), code.find("create or replace function"), code.find("drop function"),
                                   code.find("drop table")) if x >= 0)
    if not (0 <= i_lock < i_cond < first_effect):
        e.append("rollback sem a recusa com dados de bloqueio (travada e antes de qualquer efeito)")
    for k in ("sem_bloqueios", "sem_marcas", "sem_conexoes_bloqueadas"):
        if k not in B.ROLLBACK_SAFE:
            e.append(f"condição de segurança do rollback ausente: {k}")
    if B.ROLLBACK_SAFE.get("sem_bloqueios") != "not exists (select 1 from public.network_block)":
        e.append("guarda ignora bloqueios desfeitos ainda retidos")
    if B.ROLLBACK_SAFE.get("sem_conexoes_bloqueadas") != "not exists (select 1 from public.network_connection n where n.end_reason = 'BLOCKED')":
        e.append("guarda contornável pelo encerramento da conexão")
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
        e.append("PACKAGE_SHA256SUMS.txt desatualizado (rodar build_ci03c1.py)")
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


# Matriz dos 22 critérios de aceite do pedido (§6) → verificações do harness 5913.
REQUIREMENTS = {
    "1 bloqueio unilateral A→B": ["K1.2"],
    "2 bloqueio unilateral B→A (quem recebeu)": ["K2.1", "K4.1"],
    "3 bloqueio mútuo": ["K3.1"],
    "4 desbloqueio unilateral": ["K3.2"],
    "5 desbloqueio diante de bloqueio mútuo": ["K3.2", "K3.3"],
    "6 conexão não restaurada": ["K3.4"],
    "7 conversa não reaberta": ["K3.4", "K3.5"],
    "8 leitura temporária de quem bloqueou": ["K2.2"],
    "9 leitura negada ao bloqueado": ["K2.3"],
    "10 sem leitura privilegiada no mútuo": ["K3.1"],
    "11 retenção das mensagens": ["K2.5", "K5.2"],
    "12 pendentes encerradas nos dois sentidos": ["K1.2", "K4.1"],
    "13 sem novos pedidos e aceites": ["K1.5"],
    "14 sem novas mensagens": ["K2.4", "K3.2"],
    "15 oportunidades ocultas bilateralmente": ["K1.3"],
    "16 Buscar troca oculto bilateralmente": ["K1.4"],
    "17 N1/N2/N3 sem notificações indevidas": ["N1.1", "K2.1", "K2.5"],
    "18 bloqueio repetido e idempotência": ["K4.2"],
    "19 exclusão de conta e anonimização": ["K5.1", "K5.2"],
    "20 simultaneidade (travas)": ["C1.1"],
    "21 sem identificadores internos expostos": ["P1.1"],
    "22 permissões e isolamento": ["0.1", "0.2", "P1.2"],
    "linha de base, retenção dos bloqueios, fundações e resíduo": ["F.1", "K1.1", "R1.1", "G1.1", "99.1"],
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
    v = body_[body_.find("create or replace function pg_temp.wh_5913_validate()"):]
    i0 = v.find("\n  begin\n")
    i1 = v.find("\n  exception when others then\n    if sqlerrm <> 'MS913' then")
    if i0 < 0 or i1 < 0:
        e.append("harness: subbloco desfeito ausente")
    else:
        outside = re.sub(r"'(?:[^']|'')*'", "''", v[:i0] + v[i1:])
        inside = v[i0:i1]
        if re.search(r"(?i)\b(insert\s+into|update\s+[\w.]+\s+\w*\s*set|delete\s+from)\b", outside):
            e.append("harness: escrita fora do subbloco desfeito")
        if set(re.findall(r"pg_temp\.(wh_5913_\w+)\(", outside)) - {"wh_5913_call", "wh_5913_validate"}:
            e.append("harness: helpers chamados fora do subbloco")
        if re.search(r"public\.network_(block_core|unblock_core|block_purge|message_purge)\(", outside):
            e.append("harness: núcleo chamado fora do subbloco")
        if not re.search(r"raise exception 'MS913' using errcode = 'P0001';\s*$", inside.rstrip()):
            e.append("harness: subbloco não termina no abortamento intencional MS913")
        if "res := res || jsonb_build_object('id','X.1','ok', false" not in v[i1:]:
            e.append("harness: erro inesperado não vira falha X.1")
    # Exclusões de conta: só de fixture, cada uma precedida da remoção do inventário (FK RESTRICT — lição X.1 da CI-03b).
    dels = re.findall(r"delete from auth\.users u where u\.id = (u_[a-z]);", body_)
    if sorted(dels) != ["u_h", "u_i"] or len(re.findall(r"delete from auth\.users\b", body_)) != 2:
        e.append("harness: exclusões de conta diferentes das duas de fixture")
    for u in dels:
        if f"    delete from public.inventory i\n    where i.owner_user_id = {u};\n    delete from auth.users u where u.id = {u};" not in body_:
            e.append(f"harness: exclusão de {u} sem remover antes o inventário")
    if len(re.findall(r"delete from public\.inventory\b", body_)) != 2:
        e.append("harness: remoção de inventário fora das exclusões de fixture")
    # Bloquear/desbloquear/listar só pelas públicas (wh_5913_call).
    for line in body_.splitlines():
        if re.search(r"public\.(block_my_collector|unblock_my_collector|list_my_blocked_collectors)\(", line) and "wh_5913_call(" not in line \
                and "'select public." not in line and "to_regprocedure(" not in line:
            e.append("harness: pública chamada fora de wh_5913_call")
    # Resíduo: toda tabela escrita diretamente entra nas contagens, antes e depois.
    written = set(re.findall(r"(?i)(?:insert\s+into|update|delete\s+from)\s+((?:public|auth)\.\w+)", body_))
    counts = re.findall(r"select array\[(.*?)\]\s*into (b_counts|e_counts);", body_, re.S)
    if len(counts) != 2 or counts[0][0] != counts[1][0]:
        e.append("harness: contagens de resíduo antes/depois diferentes")
    else:
        counted = set(re.findall(r"from ((?:public|auth)\.\w+)\)", counts[0][0]))
        if written - counted:
            e.append(f"harness: tabelas escritas fora das contagens: {sorted(written - counted)}")
        for t in ("public.network_block", "public.network_conversation_block", "public.network_message"):
            if t not in counted:
                e.append(f"harness: resíduo sem {t}")
    return e


def run_checks(h: str, run: str) -> list[str]:
    e = []
    try:
        if run != B.build_run(h):
            e.append("RUN 5913 difere do gerador (moldura + harness byte a byte)")
    except SystemExit as x:
        e.append(f"moldura: {x}")
    s = strip_comments(run)
    if re.search(r"(?im)^\s*(begin|commit|rollback)\s*;|^\s*set\s+session\b", s):
        e.append("RUN: controle de transação")
    if s.count("raise exception using") != 1 or f"'{B.SENTINEL_OK}'" not in s or f"'{B.SENTINEL_NO}'" not in s:
        e.append("RUN: sentinela única C3KOK/C3KNO ausente")
    if re.search(r"C2A(OK|NO)|C4M(OK|NO)|C4T(OK|NO)|C3R(OK|NO)|C3C(OK|NO)|wh_5905|wh_5909|wh_5910|wh_5911|wh_5912", run):
        e.append("RUN: sentinela/nome de outro harness")
    for need in ("constraint c2_trap_fk references c2_trap_parent (id) deferrable initially deferred",
                 "'C2 T6: tabelas da 5426 não vazias — RECUSAR'", "'C2 T6: 5425 ou 5426 ausente — RECUSAR'",
                 "'C2 T6: descoberta ou conversas abertas, ou WISHLIST_MATCHING publicado — RECUSAR'",
                 f"v_total = {B.EXPECTED} and v_passes = {B.EXPECTED}", "SET TRANSACTION READ WRITE;"):
        if need not in run:
            e.append(f"RUN sem: {need[:50]}")
    return e


# ---------------------------------------------------------------- modelo executável da leitura (espelho da view 5426)
def can_read(mark_me: bool, mark_other: bool, blocked_now: bool, days_closed: float, other_deleted: bool = False) -> bool:
    if other_deleted:
        return (not mark_other) and days_closed < 30
    if mark_other or (blocked_now and not mark_me):
        return False
    return days_closed < 30


def model_checks() -> list[str]:
    e = []
    # A bloqueia B: A (mark_me) lê 30 dias; B (mark_other) nunca.
    if not can_read(True, False, True, 1) or can_read(True, False, True, 31):
        e.append("modelo: quem bloqueou lê só 30 dias (D2)")
    if can_read(False, True, True, 1):
        e.append("modelo: bloqueado lê (D2)")
    # Desbloqueio: o bloqueado continua sem leitura (D3).
    if can_read(False, True, False, 1):
        e.append("modelo: histórico reaparece ao bloqueado depois do desbloqueio (D3)")
    # Mútuo: ninguém (D6).
    if can_read(True, True, True, 1):
        e.append("modelo: leitura privilegiada no mútuo (D6)")
    # Exclusão da conta do autor: o bloqueado não volta a ler; exclusão do bloqueado: o autor segue 30 dias.
    if can_read(False, True, False, 1, other_deleted=True) or not can_read(True, False, False, 1, other_deleted=True):
        e.append("modelo: exclusão de conta muda a leitura direcional")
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
    guard = B.RB_GUARD.read_text(encoding="utf-8")
    if guard != B.build_rollback_guard():
        FAILS.append("GUARDA do rollback difere do gerador")
    for name, t in (("5426", mig), ("PRE", pre), ("POST", post), ("ROLLBACK", rb), ("harness", hz), ("RUN", run)):
        if "\r" in t:
            FAILS.append(f"{name} com CRLF")
    FAILS.extend(migration_checks(mig) + gate_checks(pre, post) + rollback_checks(rb) + guard_checks(guard) + manifest_checks() + model_checks()
                 + harness_checks(hz, run, mig) + run_checks(hz, run))

    def sub(t: str, a: str, b: str) -> str:
        if a not in t:
            raise SystemExit(f"mutação sem alvo: {a[:60]}")
        return t.replace(a, b, 1)

    M = migration_checks
    H = lambda t: harness_checks(t, run, mig)  # noqa: E731
    muts = [
        ("gancho direcional", lambda: M(sub(mig, "b.pair_low = least(p_a, p_b) and b.pair_high = greatest(p_a, p_b) and b.ended_at is null", "b.blocker_id = p_a and b.blocked_id = p_b and b.ended_at is null"))),
        ("gancho com bloqueio desfeito", lambda: M(sub(mig, "b.pair_low = least(p_a, p_b) and b.pair_high = greatest(p_a, p_b) and b.ended_at is null", "b.pair_low = least(p_a, p_b) and b.pair_high = greatest(p_a, p_b)"))),
        ("solicitação antiga volta (recebidas)", lambda: M(sub(mig, "                           and b.created_at >= r.created_at) then null", "                           and false) then null"))),
        ("bloqueado lê", lambda: M(sub(mig, "if v_mark_oth or v_left_m or (v_blocked and not v_mark_me) then", "if v_left_m or (v_blocked and not v_mark_me) then"))),
        ("histórico reaparece após exclusão do autor", lambda: M(sub(mig, "readable := not v_mark_oth and v_end", "readable := v_end"))),
        ("quem bloqueou lê 90 dias", lambda: M(sub(mig, "or v_left_o or v_blocked or v_mark_me then\n    conv_state := 'CLOSED'; readable := v_end > pg_catalog.clock_timestamp() - interval '30 days';", "or v_left_o or v_blocked or v_mark_me then\n    conv_state := 'CLOSED'; readable := v_end > pg_catalog.clock_timestamp() - interval '90 days';"))),
        ("leitura pelo gancho direcional", lambda: M(sub(mig, "  v_blocked := public.network_opportunity_blocked(p_viewer, v_other);", "  v_blocked := public.network_opportunity_blocked(v_other, p_viewer);"))),
        ("marca com identidade", lambda: M(sub(mig, "  blocker_side    text        not null,", "  blocker_side    text        not null,\n  user_id         uuid        null,"))),
        ("autobloqueio", lambda: M(sub(mig, "  constraint chk_network_block_self check (blocker_id <> blocked_id),\n", ""))),
        ("um ativo por par (mútuo impossível)", lambda: M(sub(mig, "on public.network_block (blocker_id, blocked_id) where ended_at is null;", "on public.network_block (pair_low, pair_high) where ended_at is null;"))),
        ("bloqueio sobrevive à conta", lambda: M(sub(mig, "  constraint fk_network_block_blocked foreign key (blocked_id)\n    references auth.users (id) on update restrict on delete cascade", "  constraint fk_network_block_blocked foreign key (blocked_id)\n    references auth.users (id) on update restrict on delete restrict"))),
        ("sem trava do par", lambda: M(sub(mig, "  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03a-pair:' || v_low::text || ':' || v_high::text, 0));\n  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03b-send:' || v_low::text, 0));", "  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03b-send:' || v_low::text, 0));"))),
        ("pendentes só num sentido", lambda: M(sub(mig, " or (q.requester_id = p_other and q.recipient_id = p_viewer));", ");"))),
        ("conexão não encerrada", lambda: M(sub(mig, "     set ended_at = v_now, end_reason = 'BLOCKED'\n", "     set end_reason = end_reason\n"))),
        ("sem marca da conversa", lambda: M(sub(mig, "  insert into public.network_conversation_block (conversation_id, blocker_side, marked_at)", "  perform 1; --"))),
        ("bloqueio apaga mensagens", lambda: M(sub(mig, "  -- Conexão ativa: encerrada em definitivo.", "  delete from public.network_message m where m.author_id = p_other;\n  -- Conexão ativa: encerrada em definitivo."))),
        ("desbloqueio reativa conexão", lambda: M(sub(mig, "  return jsonb_build_object('status', 'UNBLOCKED');", "  update public.network_connection n set ended_at = null, end_reason = null where n.user_low = b.pair_low;\n  return jsonb_build_object('status', 'UNBLOCKED');"))),
        ("desbloqueio de outro autor", lambda: M(sub(mig, "   where x.id = p_block_id and x.blocker_id = p_viewer and x.ended_at is null;", "   where x.id = p_block_id and x.ended_at is null;"))),
        ("sem idempotência pela chave", lambda: M(sub(mig, "b.blocker_id = p_viewer and b.block_key = p_key", "false"))),
        ("limite que impede a autoproteção", lambda: M(sub(mig, "c_day    constant integer := 200;", "c_day    constant integer := 30;"))),
        ("purga de ativos", lambda: M(sub(mig, "   where b.ended_at is not null and b.ended_at < pg_catalog.clock_timestamp() - interval '90 days';", "   where b.created_at < pg_catalog.clock_timestamp() - interval '90 days';"))),
        ("lista mostra bloqueios recebidos", lambda: M(sub(mig, "where b.blocker_id = v_uid and b.ended_at is null", "where (b.blocker_id = v_uid or b.blocked_id = v_uid) and b.ended_at is null"))),
        ("lista expõe id do bloqueado", lambda: M(sub(mig, "           'block_id', pg.id,", "           'block_id', pg.id, 'blocked_id', pg.blocked_id,"))),
        ("bloqueio depende da suspensão global", lambda: M(sub(mig, "  -- Autoproteção: vale com a descoberta", "  if public.network_connection_suspended() then\n    return jsonb_build_object('status', 'SUSPENDED');\n  end if;\n  -- Autoproteção: vale com a descoberta"))),
        ("referência de terceiros", lambda: M(sub(mig, "where q.id = p_ref and v_uid in (q.requester_id, q.recipient_id)", "where q.id = p_ref"))),
        ("pública aberta a anon", lambda: M(sub(mig, "revoke all on function public.unblock_my_collector(uuid) from anon;\n", ""))),
        ("tabela sem RLS", lambda: M(sub(mig, "alter table public.network_block enable row level security;\n", ""))),
        ("substituição extra", lambda: M(sub(mig, "create function public.network_block_purge()", "create or replace function public.network_block_purge()"))),
        ("cabeçalho da substituída alterado", lambda: M(sub(mig, "create or replace function public.network_conversation_view(p_connection_id uuid, p_conversation_id uuid, p_viewer uuid)\nreturns table", "create or replace function public.network_conversation_view(p_connection_id uuid, p_conversation_id uuid, p_viewer uuid)\nreturns setof record --\nreturns table"))),
        ("precheck sem md5 homologado", lambda: M(sub(mig, "<> '777caf8ba24b05e4e1e51097df06b32a'", "<> '00000000000000000000000000000000'"))),
        ("modelo: bloqueado volta a ler", lambda: (lambda f: (globals().__setitem__("can_read", lambda a, b, c, d, other_deleted=False: True), model_checks(), globals().__setitem__("can_read", f))[1])(can_read)),
        ("POST sem cascata", lambda: gate_checks(pre, sub(post, "'exclusao_em_cascata', ", "'exclusao_x', "))),
        ("PRE sem corpos homologados", lambda: gate_checks(sub(pre, "'corpos_homologados', ", "'corpos_x', "), post)),
        ("rollback sem restaurar a view", lambda: rollback_checks(sub(rb, "create or replace function public.network_conversation_view(", "create or replace function public.network_conversation_vw("))),
        ("rollback sem a recusa com dados", lambda: rollback_checks(sub(rb, "  if not (not exists (select 1 from public.network_block)", "  if false and not (not exists (select 1 from public.network_block)"))),
        ("rollback sem travar antes de conferir", lambda: rollback_checks(sub(rb, "lock table public.network_block, public.network_conversation_block, public.network_connection in share row exclusive mode;\n", ""))),
        ("rollback com efeito antes da recusa", lambda: rollback_checks(re.sub(r"(set local lock_timeout = '5s';\n)", r"\1\nselect cron.unschedule('network-blocks-daily-purge');\n", rb, count=1))),
        ("guarda ignora desfeitos", lambda: (lambda old: (B.ROLLBACK_SAFE.__setitem__("sem_bloqueios", "not exists (select 1 from public.network_block b where b.ended_at is null)"), rollback_checks(rb), B.ROLLBACK_SAFE.__setitem__("sem_bloqueios", old))[1])(B.ROLLBACK_SAFE["sem_bloqueios"])),
        ("guarda sem conexões bloqueadas", lambda: guard_checks(sub(guard, "  'sem_conexoes_bloqueadas', ", "  'sem_x', "))),
        ("manifesto de rollback sem a guarda", lambda: (lambda t: (B.RB_MANIFEST.write_text(t.replace(B.RB_GUARD.name, B.POST.name), encoding="utf-8", newline="\n"), manifest_checks(), B.RB_MANIFEST.write_text(t, encoding="utf-8", newline="\n"))[1])(B.RB_MANIFEST.read_text(encoding="utf-8"))),
        ("rollback mantém o agendamento", lambda: rollback_checks(sub(rb, f"select cron.unschedule('{B.CRON_JOB}');\n", ""))),
        ("harness sem abortamento final", lambda: H(sub(hz, "    execute 'reset role';\n    raise exception 'MS913' using errcode = 'P0001';\n  exception when others then", "    execute 'reset role';\n  exception when others then"))),
        ("harness sem limpar inventário de H", lambda: H(sub(hz, "    delete from public.inventory i\n    where i.owner_user_id = u_h;\n", ""))),
        ("harness exclui conta real", lambda: H(sub(hz, "  -- G. Fundações", "  delete from auth.users u where u.id = u_a;\n  -- G. Fundações"))),
        ("resíduo sem bloqueios", lambda: H(hz.replace("(select count(*) from public.network_message),\n               (select count(*) from public.network_block), (select count(*) from public.network_conversation_block)]", "(select count(*) from public.network_message)]"))),
        ("K2.3 removida", lambda: H(sub(hz, "'id','K2.3'", "'id','K9.3'"))),
        ("total esperado 28", lambda: H(sub(hz, f"v_expected integer := {B.EXPECTED};", "v_expected integer := 28;"))),
        ("md5 de corpo 5426 trocado", lambda: H(hz.replace(B.md5s(mig)["network_block_core"], "0" * 32, 1))),
        ("md5 de fundação trocado", lambda: H(hz.replace(B.base_md5s()["network_request_accept_core"], "0" * 32, 1))),
        ("RUN com sentinela de outro harness", lambda: run_checks(hz, run.replace("'C3KOK'", "'C3COK'"))),
        ("RUN sem trava de COMMIT", lambda: run_checks(hz, run.replace("deferrable initially deferred", ""))),
    ]
    detected = 0
    for name, fn in muts:
        if fn():
            detected += 1
        else:
            FAILS.append(f"mutação NÃO detectada: {name}")
    print(f"modelo (leitura direcional): {len(model_checks()) == 0 and 'PASS' or 'FAIL'} · harness 5913: "
          f"{len(harness_checks(hz, run, mig) + run_checks(hz, run)) == 0 and 'PASS' or 'FAIL'} "
          f"({B.EXPECTED} verificações, {len(REQUIREMENTS)} grupos de requisitos) · mutações detectadas: {detected}/{len(muts)}")
    if FAILS:
        print("STATIC CHECK CI-03c-1: FAIL")
        for f in FAILS:
            print("  -", f)
        return 1
    print("STATIC CHECK CI-03c-1: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
