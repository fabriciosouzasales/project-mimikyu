"""CI-03c-2b — gera PRE, POST (com o md5 dos corpos da 5428), a GUARDA e o ROLLBACK protegido, a moldura do harness 5915,
os manifestos e o inventário do pacote. Determinístico. Nada é executado.

Substituições controladas: cada função homologada substituída pela 5428 é definida aqui como "definição canônica vigente
+ PATCHES". O gerador CONFERE que a definição escrita na migration é exatamente essa composição (identidade do corpo),
que o corpo canônico tem o md5 homologado fixado e que o rollback restaura a definição canônica byte a byte.

Moldura do harness 5915: a MESMA do 5905/5909–5914 (vendor/build_5905_run.py, sha256 fixado), adaptada só no precheck
(5428 presente; descoberta e conversas fechadas; WISHLIST_MATCHING não publicado; tabelas da 5428 sem dados operacionais),
no nome da função de validação e na sentinela exclusiva C3EOK/C3ENO.

Executar (de qualquer pasta; só a biblioteca padrão do Python >= 3.8):
    python -B build_ci03c2b.py
"""

from __future__ import annotations

import hashlib
import importlib.util
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
REL = r"database\proposals\2026-12-14-ci-03c-2b-sanctions"
MIG = HERE / "5428_create_sanctions_and_appeals.sql"
PRE = HERE / "CI03C2B_PRE_readonly.sql"
POST = HERE / "CI03C2B_POST_readonly.sql"
RB = HERE / "ROLLBACK_5428.sql"
MANIFEST = HERE / "CI03C2B_MANIFEST.txt"
RB_MANIFEST = HERE / "CI03C2B_ROLLBACK_MANIFEST.txt"
RB_GUARD = HERE / "CI03C2B_ROLLBACK_GUARD_readonly.sql"
HARNESS = HERE / "5915_validate_ci03c2b_sanctions_HARNESS.sql"
RUN = HERE / "5915_RUN_ci03c2b_harness_rollback_MGMTAPI.sql"
H_MANIFEST = HERE / "CI03C2B_HARNESS_MANIFEST.txt"
H_AFTER = HERE / "CI03C2B_HARNESS_AFTER_MANIFEST.txt"
SUMS = HERE / "PACKAGE_SHA256SUMS.txt"
FRAME_SRC = HERE / "vendor" / "build_5905_run.py"
FRAME_SHA256 = "f547f7bd510d3fa90d8cca69210dd2df60d8bb8af9327073b17c1afebd54d5b8"  # mesma cópia fixada da CI-04a/CI-03
EXPECTED = 45
SENTINEL_OK, SENTINEL_NO = "C3EOK", "C3ENO"

# Tabelas novas. network_rule nasce com o catálogo (RULE_SEED linhas); as demais nascem vazias.
TABLES = ["network_rule", "network_reviewer", "network_decision", "network_decision_event", "network_appeal",
          "network_return_request", "network_moderation_notice", "network_evidence_hold", "network_sanction_audit",
          "network_business_holiday"]
SEED_TABLES = ["network_rule", "network_business_holiday"]
DATA_TABLES = [t for t in TABLES if t not in SEED_TABLES]
RULE_SEED = 8
HOLIDAY_SEED = 39  # 2026–2028: 10 feriados nacionais fixos + Paixão de Cristo + Carnaval (2) + Corpus Christi, por ano
PUBLICS = {
    "moderation_decision_options": "public.moderation_decision_options(uuid)",
    "moderation_decide": "public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)",
    "moderation_list_reviews": "public.moderation_list_reviews()",
    "moderation_review_precaution": "public.moderation_review_precaution(uuid, text, text)",
    "moderation_review_appeal": "public.moderation_review_appeal(uuid, text, text, text, text)",
    "moderation_review_return": "public.moderation_review_return(uuid, text, text, text)",
    "moderation_hold_evidence": "public.moderation_hold_evidence(uuid, text, text, integer)",
    "moderation_release_evidence_hold": "public.moderation_release_evidence_hold(uuid, text)",
    "moderation_sanction_indicators": "public.moderation_sanction_indicators()",
    "admin_grant_appeal_reviewer": "public.admin_grant_appeal_reviewer(uuid, text)",
    "admin_revoke_appeal_reviewer": "public.admin_revoke_appeal_reviewer(uuid, text)",
    "list_my_moderation_decisions": "public.list_my_moderation_decisions()",
    "file_my_appeal": "public.file_my_appeal(uuid, text)",
    "request_my_return": "public.request_my_return(uuid, text)",
    "mark_my_moderation_notices_read": "public.mark_my_moderation_notices_read(uuid[])",
}
INTERNALS = {
    "network_append_only_guard": "public.network_append_only_guard()",
    "network_decision_end": "public.network_decision_end(uuid)",
    "network_decision_kind": "public.network_decision_kind(uuid)",
    "network_restriction_info": "public.network_restriction_info(uuid)",
    "network_restriction_active": "public.network_restriction_active(uuid)",
    "network_moderation_conflict": "public.network_moderation_conflict(uuid, uuid)",
    "network_reviewer_eligible": "public.network_reviewer_eligible(uuid, uuid, uuid)",
    "network_review_access": "public.network_review_access(uuid, uuid)",
    "network_case_preserved": "public.network_case_preserved(uuid, timestamptz)",
    "network_sanction_notify": "public.network_sanction_notify(uuid, uuid, text)",
    "network_sanction_log": "public.network_sanction_log(uuid, uuid, uuid, uuid, text, text)",
    "network_decision_lift_precautions": "public.network_decision_lift_precautions(uuid, uuid, text)",
    "network_sanction_purge": "public.network_sanction_purge()",
    "network_business_due": "public.network_business_due(timestamptz, integer)",
    "network_public_text_issue": "public.network_public_text_issue(uuid, text)",
    "network_text_norm": "public.network_text_norm(text)",
    "network_terminate_participation": "public.network_terminate_participation(uuid)",
}

SCHEMA = HERE.parents[1] / "schema"
CANON = {
    "5409_create_network_participation_foundation.sql": "1c06999729bde84ad7932590c6f36e395e48b44709daa6dc1c1519c3d9f4f555",
    "5414_enforce_platform_age_restrictions.sql": "107335d63af0d415719abc8e76983e32da330368dcdd7a2ed46cab7cd5de31a1",
    "5422_create_wishlist_opportunity_foundation.sql": "fce2800fc478d7ffeb219dbf76efe43a90e2e16c2694f87f480e21417cb50c5e",
    "5423_create_list_my_trade_cards.sql": "87de43e6661c6eca219833b531da498f9cda8cacc876cba6b5930851c30bdb9b",
    "5424_create_connection_requests.sql": "f4d40ce80a74224df2c864060881ba20cabdcd63188d0c558e45d4ff2a2bb5fa",
    "5425_create_conversations.sql": "50f61b8e67fd6c0871c7f3da21d77b5b1819dc3a2f97c0aae0fa18afc4f1ede8",
    "5426_create_collector_blocking.sql": "5e2b796780c574537b8c74edd17896c1f67f64ffd6d1c5d540c6b0f033b4fe94",
    "5427_create_reports_and_moderation.sql": "7c448763ac41e6ce9a3edb6f7c9b9cfe1f8768e2267409cb4e4d94339b414115",
}
# Cópias canônicas cujas funções compõem a regressão G1.1 (a vigente de cada nome; as substituídas pela 5428 ficam de fora).
REGRESSION_FILES = [f for f in CANON if f[:4] >= "5422"]

_CONFLICT = """  -- CI-03c-2b (5428, DR8): moderador que é parte do caso (denunciado ou denunciante) não o vê nem age nele.
  if public.network_moderation_conflict(v_uid, p_case) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
"""


def _before(anchor: str) -> tuple[str, str]:
    return anchor, _CONFLICT + anchor


# Substituídas por create or replace controlado:
#   nome → (assinatura, cópia canônica da definição VIGENTE, md5 homologado do corpo, pública?, patches (antes, depois)).
REPLACED: dict[str, tuple[str, str, str, bool, list[tuple[str, str]]]] = {
    "network_status_for": (
        "public.network_status_for(uuid)", "5409_create_network_participation_foundation.sql",
        "9cc82af806f368810421affe26d0c3c3", False, [
            ("  v_missing   text[];\nbegin", "  v_missing   text[];\n  v_restr     jsonb;\nbegin"),
            ("  v_missing := public.network_missing_requirements(coalesce(v_email, false), v_has_loc, r.nickname, r.reach, v_published, v_granted);\n",
             "  v_missing := public.network_missing_requirements(coalesce(v_email, false), v_has_loc, r.nickname, r.reach, v_published, v_granted);\n"
             "  -- CI-03c-2b (5428): restrição individual VIGENTE da Rede (suspensão, cautelar ou encerramento). Só a Rede: a conta,\n"
             "  -- o acervo e a Pokédex não passam por aqui. Enquanto vigente, ninguém ativa nem retoma (pendência NETWORK_RESTRICTED).\n"
             "  v_restr := public.network_restriction_info(p_uid);\n"
             "  if v_restr is not null then\n"
             "    v_missing := v_missing || 'NETWORK_RESTRICTED'::text;\n"
             "  end if;\n"),
            ("    'status',            public.network_derived_status(r.status, v_missing),\n",
             "    'status',            case when v_restr is not null and r.status in ('ACTIVE', 'PAUSED') then 'RESTRICTED'\n"
             "                              else public.network_derived_status(r.status, v_missing) end,\n"),
            ("    'discovery_open',    public.network_discovery_open()\n  );",
             "    'discovery_open',    public.network_discovery_open(),\n    'restriction',       v_restr,\n"
             "    -- A2: a última saída foi o encerramento compulsório (não a saída voluntária), mesmo depois de revertido.\n"
             "    'left_by_moderation', coalesce(r.status = 'LEFT' and exists (select 1 from public.network_decision d\n"
             "                                   where d.subject_id = p_uid and d.kind = 'TERMINATION'\n"
             "                                     and d.participation_left_at = r.left_at), false)\n  );"),
        ]),
    "network_eligible_participants": (
        "public.network_eligible_participants()", "5422_create_wishlist_opportunity_foundation.sql",
        "e7aa8db3fb1ced70d5e19cd6a1d1d5a0", False, [
            ("   where p.status = 'ACTIVE'\n",
             "   where p.status = 'ACTIVE'\n     and not public.network_restriction_active(p.user_id)\n"),
        ]),
    "network_request_status": (
        "public.network_request_status(public.network_connection_request, uuid)", "5426_create_collector_blocking.sql",
        "ab60975293b2e030c96b87c4409433e4", False, [
            ("                      where p.user_id = r.requester_id and p.status = 'PAUSED') then null\n",
             "                      where p.user_id = r.requester_id and p.status = 'PAUSED')\n"
             "             or public.network_restriction_active(r.requester_id) then null\n"),
        ]),
    "network_report_purge": (
        "public.network_report_purge()", "5427_create_reports_and_moderation.sql",
        "ba6c69d810bf790af321e59735c17b95", False, [
            ("  delete from public.network_case c where c.status = 'CLOSED' and c.closed_at < v_now - interval '180 days';\n",
             "  delete from public.network_case c where c.status = 'CLOSED' and c.closed_at < v_now - interval '180 days'\n"
             "     and not public.network_case_preserved(c.id, v_now);  -- CI-03c-2b (5428, A4): prazo de recurso, recurso pendente ou preservação excepcional\n"),
        ]),
    "moderation_whoami": (
        "public.moderation_whoami()", "5427_create_reports_and_moderation.sql",
        "2a47d7b9b1217b2d57995db4354daa5a", True, [
            ("  return jsonb_build_object('is_moderator', found, 'can_identify_reporters', coalesce(m.can_identify_reporters, false));",
             "  return jsonb_build_object('is_moderator', found, 'can_identify_reporters', coalesce(m.can_identify_reporters, false),\n"
             "                            'can_review_appeals', exists (select 1 from public.network_reviewer v where v.user_id = v_uid));"),
        ]),
    "moderation_list_cases": (
        "public.moderation_list_cases(text, integer, integer)", "5427_create_reports_and_moderation.sql",
        "9e589d17f7aec55eb2c0a2f0e19d14a6", True, [
            ("     where (p_status = 'ACTIVE' and c.status <> 'CLOSED') or (p_status = 'CLOSED' and c.status = 'CLOSED')\n",
             "     where ((p_status = 'ACTIVE' and c.status <> 'CLOSED') or (p_status = 'CLOSED' and c.status = 'CLOSED'))\n"
             "       and not public.network_moderation_conflict(v_uid, c.id)  -- CI-03c-2b (5428, DR8)\n"),
        ]),
    "moderation_get_case": (
        "public.moderation_get_case(uuid, text)", "5427_create_reports_and_moderation.sql",
        "bbdd3c543ad8c9f651e966038609d096", True, [
            _before("  select * into c from public.network_case x where x.id = p_case;\n"),
        ]),
    "moderation_start_review": (
        "public.moderation_start_review(uuid, text)", "5427_create_reports_and_moderation.sql",
        "ea0068000b2278ecabc1736810b3babf", True, [
            _before("  update public.network_case c set status = 'IN_REVIEW'"),
        ]),
    "moderation_set_priority": (
        "public.moderation_set_priority(uuid, text, text)", "5427_create_reports_and_moderation.sql",
        "eac4f2b56818f2cb4a1195c172e062aa", True, [
            _before("  update public.network_case c set priority = p_priority"),
        ]),
    "moderation_get_evidence": (
        "public.moderation_get_evidence(uuid, uuid, text)", "5427_create_reports_and_moderation.sql",
        "d687ea9876a83214f0f61954b2c77cc8", True, [
            _before("  if not exists (select 1 from public.network_report r join public.network_case c on c.id = r.case_id\n"),
            ("                  where r.id = p_report and r.case_id = p_case and c.status = 'IN_REVIEW') then\n",
             "                  where r.id = p_report and r.case_id = p_case\n"
             "                    and (c.status = 'IN_REVIEW' or public.network_review_access(p_case, v_uid))) then\n"),
        ]),
    "moderation_reveal_reporter": (
        "public.moderation_reveal_reporter(uuid, uuid, text)", "5427_create_reports_and_moderation.sql",
        "349ed4e3754aabe2e0aabf915fd6ad5e", True, [
            _before("  select r.reporter_id into v_rep"),
        ]),
    "moderation_add_note": (
        "public.moderation_add_note(uuid, text)", "5427_create_reports_and_moderation.sql",
        "4c70f1fe71a1656d91d81fc1a5f28412", True, [
            _before("  if not exists (select 1 from public.network_case c where c.id = p_case and c.status <> 'CLOSED') then\n"),
        ]),
    "moderation_close_case": (
        "public.moderation_close_case(uuid, text)", "5427_create_reports_and_moderation.sql",
        "e2ec958e5ef764a4c86af42ca6b3f53b", True, [
            _before("  update public.network_case c set status = 'CLOSED', closed_at = v_now, close_reason = 'NO_ACTION'"),
            ("  update public.network_report r set status = 'CONCLUDED', updated_at = v_now where r.case_id = p_case;\n",
             "  update public.network_report r set status = 'CONCLUDED', updated_at = v_now where r.case_id = p_case;\n"
             "  -- CI-03c-2b (5428): encerrar sem ação levanta a cautelar vigente do caso, com aviso ao afetado.\n"
             "  perform public.network_decision_lift_precautions(p_case, v_uid, p_justification);\n"),
        ]),
}

CRON_JOB = "network-sanctions-daily-purge"
CRON_SCHEDULE = "25 4 * * *"
CRON_COMMAND = " set statement_timeout = '5min'; select public.network_sanction_purge(); "
NEW_FUNCS = {**INTERNALS, **PUBLICS}
REPL_SIGS = {k: v[0] for k, v in REPLACED.items()}
ALL_FUNCS = {**NEW_FUNCS, **REPL_SIGS}
ALL_PUBLICS = {**PUBLICS, **{k: v[0] for k, v in REPLACED.items() if v[3]}}
ALL_CLOSED = {**INTERNALS, **{k: v[0] for k, v in REPLACED.items() if not v[3]}}
DROP_SIGS = list(PUBLICS.values()) + list(INTERNALS.values())

# Fundações que a 5428 lê e NÃO altera (PRE e POST: *_md5 iguais). As substituídas ficam de fora (conferidas à parte).
BASE_FUNCS = [
    "is_admin", "network_apply", "network_derived_status", "network_missing_requirements", "get_my_network_status",
    "network_discovery_open", "network_conversations_open", "network_connection_suspended", "network_conversation_view",
    "network_message_send_core", "network_opportunity_core", "network_trade_cards_core", "network_request_accept_core",
    "network_request_left", "list_my_messages", "list_my_connection_requests", "list_my_network_notifications",
    "block_my_collector", "network_is_moderator", "network_moderation_log", "network_report_create", "report_message",
    "report_collector", "list_my_reports", "moderation_indicators", "admin_grant_network_moderator",
    "admin_revoke_network_moderator",
]
BASE_TABLES = ["admin_user", "network_moderator", "network_moderator_event", "network_case", "network_report",
               "network_participation", "network_connection_request", "network_connection", "network_block"]


def sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def bodies(sql: str) -> dict[str, str]:
    """Corpo exato (prosrc) de cada função criada ou substituída: o texto entre os delimitadores $fn$."""
    return {m.group(1): m.group(2) for m in re.finditer(
        r"create (?:or replace )?function public\.([a-z_]+)\(.*?\nas \$fn\$(.*?)\$fn\$;", sql, re.S)}


def definitions(sql: str) -> dict[str, str]:
    return {m.group(1): m.group(0) for m in re.finditer(
        r"create (?:or replace )?function public\.([a-z_]+)\(.*?\nas \$fn\$.*?\$fn\$;", sql, re.S)}


def md5s(sql: str) -> dict[str, str]:
    return {k: hashlib.md5(v.encode()).hexdigest() for k, v in bodies(sql).items()}


def canon_text(fname: str) -> str:
    p = SCHEMA / fname
    if not p.is_file() or sha256(p) != CANON[fname]:
        raise SystemExit(f"{fname} canônica ausente ou com sha256 divergente do homologado — RECUSAR")
    return p.read_text(encoding="utf-8")


def homologated_definition(name: str) -> str:
    """Definição homologada VIGENTE (na cópia canônica indicada), com md5 do corpo conferido, como create or replace."""
    _sig, fname, md, _pub, _p = REPLACED[name]
    d = definitions(canon_text(fname))[name]
    if md5s(d)[name] != md:
        raise SystemExit(f"corpo homologado de {name} diverge do md5 fixado")
    return d.replace("create function", "create or replace function", 1)


def patched_definition(name: str) -> str:
    d = homologated_definition(name)
    for old, new in REPLACED[name][4]:
        if d.count(old) != 1:
            raise SystemExit(f"patch de {name}: âncora ausente ou repetida: {old[:60]!r}")
        d = d.replace(old, new)
    return d


def _names(items) -> str:
    return ", ".join(f"'{n}'" for n in items)


MD5_KEYS = f"""  'funcoes_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ({_names(BASE_FUNCS)})), '')),
  'acl_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || coalesce(p.proacl::text, ''), ',' order by p.proname, p.proacl::text)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ({_names(BASE_FUNCS + list(REPLACED))})), '')
    || coalesce((select string_agg(c.relname::text || ':' || coalesce(c.relacl::text, '') || ':' || c.relrowsecurity::text, ',' order by c.relname)
      from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname in ({_names(BASE_TABLES)})), '')),
  'tabelas_base_md5', md5({" || ".join(f"coalesce((select string_agg(x::text, ',' order by x::text) from public.{t} x), '')" for t in BASE_TABLES)})"""

COMMON = """  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'conversas_fechadas', not coalesce(public.network_conversations_open(), true),
  'suspensao_global_desligada', not coalesce(public.network_connection_suspended(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),"""


def _body_md5(sig: str) -> str:
    return f"(select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))"


def _case_constraint() -> str:
    return "(select pg_catalog.pg_get_constraintdef(k.oid) from pg_catalog.pg_constraint k where k.conname = 'chk_network_case_closed' and k.conrelid = 'public.network_case'::regclass)"


def _consent_constraint() -> str:
    return "(select pg_catalog.pg_get_constraintdef(k.oid) from pg_catalog.pg_constraint k where k.conname = 'chk_network_consent_event_reason' and k.conrelid = 'public.network_consent_event'::regclass)"


def build_pre() -> str:
    absent = " and ".join(f"to_regclass('public.{t}') is null" for t in TABLES)
    absent_f = "\n    and ".join(f"to_regprocedure('{sig}') is null" for sig in NEW_FUNCS.values())
    homolog = "\n    and ".join(f"{_body_md5(sig)} = '{md}'" for _n, (sig, _f, md, _p, _x) in REPLACED.items())
    return f"""/*
5428 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c2b.py (não editar).
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o POST (as fundações que a 5428
não substitui não mudam; as treze substituídas são conferidas em 'corpos_homologados' aqui e em 'corpos_conferem' no POST).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', {absent}
    and {absent_f},
  'corpos_homologados', {homolog},
  'restricao_do_caso_homologada', {_case_constraint()} like '%''NO_ACTION''::text, ''EXPIRED''::text]%',
  'restricao_de_consentimento_homologada', {_consent_constraint()} like '%''USER''::text, ''LEAVE''::text]%',
  'fundacao', to_regclass('public.network_case') is not null
    and to_regclass('public.network_report_evidence') is not null
    and to_regclass('public.network_block') is not null
    and to_regprocedure('public.network_apply(uuid, text)') is not null,
  'pg_cron_presente', to_regclass('cron.job') is not null,
  'sem_agendamento', not exists (select 1 from cron.job j where j.jobname = '{CRON_JOB}'),
{COMMON}
{MD5_KEYS}
) as ci03c2b_pre;
"""


def _closed(sig: str) -> str:
    return (f"(select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)\n"
            f"           from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))")


def build_post(mig: str) -> str:
    m = md5s(mig)
    corpos = "\n    and ".join(f"{_body_md5(sig)} = '{m[name]}'" for name, sig in ALL_FUNCS.items())
    publicas = "\n    and ".join(f"has_function_privilege('authenticated', '{sig}', 'EXECUTE') and not has_function_privilege('anon', '{sig}', 'EXECUTE')"
                                  f"\n    and {_closed(sig)}" for sig in ALL_PUBLICS.values())
    internas = "\n    and ".join(f"not has_function_privilege('authenticated', '{sig}', 'EXECUTE') and not has_function_privilege('anon', '{sig}', 'EXECUTE')"
                                  f"\n    and {_closed(sig)}" for sig in ALL_CLOSED.values())
    definer = "\n    and ".join([f"(select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))" for sig in ALL_PUBLICS.values()]
                               + [f"not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))" for sig in ALL_CLOSED.values()])
    oids = ", ".join(f"to_regprocedure('{sig}')" for sig in ALL_FUNCS.values())
    exists_all = "\n    and ".join(f"to_regprocedure('{sig}') is not null" for sig in NEW_FUNCS.values())
    privadas = "\n    and ".join(
        f"(select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.{t}'))"
        f"\n    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = '{t}')"
        f"\n    and not has_table_privilege('authenticated', 'public.{t}', 'SELECT') and not has_table_privilege('authenticated', 'public.{t}', 'INSERT')"
        f"\n    and not has_table_privilege('authenticated', 'public.{t}', 'UPDATE') and not has_table_privilege('authenticated', 'public.{t}', 'DELETE')"
        f"\n    and not has_table_privilege('anon', 'public.{t}', 'SELECT')" for t in TABLES)
    vazias = " and ".join(f"not exists (select 1 from public.{t})" for t in DATA_TABLES)
    return f"""/*
5428 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c2b.py (não editar).
Confere: dez tabelas privadas (catálogo de regras com {RULE_SEED} códigos e calendário com {HOLIDAY_SEED} dias não úteis; as outras
oito vazias — nenhum revisor, decisão, recurso, aviso ou preservação); {len(NEW_FUNCS)} funções novas e {len(REPLACED)} substituídas com os corpos exatos da migration;
públicas só para authenticated; internas e substituídas internas fechadas; SECURITY DEFINER só nas públicas; search_path
vazio; sem sobrecarga; gatilhos de imutabilidade; encerramento de caso com ACTION; identidades com SET NULL; retenção
agendada; suspensão global intacta; descoberta e conversas fechadas; WISHLIST_MATCHING não publicado; *_md5 iguais ao PRE.
*/

select jsonb_build_object(
  'executor', current_user,
  'aplicada', {" and ".join(f"to_regclass('public.{t}') is not null" for t in TABLES)}
    and {exists_all},
  'tabelas_privadas', {privadas},
  'tabelas_vazias', {vazias},
  'catalogo_de_regras', (select count(*) from public.network_rule r where r.active and r.version = '2026-12') = {RULE_SEED}
    and not exists (select 1 from public.network_rule r where cardinality(r.categories) = 0),
  'calendario_de_dias_nao_uteis', (select count(*) from public.network_business_holiday) = {HOLIDAY_SEED},
  'consentimento_com_moderacao', {_consent_constraint()} like '%''USER''::text, ''LEAVE''::text, ''MODERATION''::text]%',
  'corpos_conferem', {corpos},
  'publicas_so_authenticated', {publicas},
  'internas_fechadas', {internas},
  'definer_so_publicas', {definer},
  'search_path_vazio', (select count(*) from pg_catalog.pg_proc p
                          where p.oid in ({oids})
                            and p.proconfig = array['search_path=""']) = {len(ALL_FUNCS)},
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname in ({_names(ALL_FUNCS)})) = {len(ALL_FUNCS)},
  'imutabilidade', (select count(*) from pg_catalog.pg_trigger t
                      where not t.tgisinternal and t.tgfoid = to_regprocedure('public.network_append_only_guard()')
                        and t.tgrelid in ('public.network_decision'::regclass, 'public.network_decision_event'::regclass,
                                          'public.network_sanction_audit'::regclass)) = 3,
  'caso_com_acao', {_case_constraint()} like '%''NO_ACTION''::text, ''EXPIRED''::text, ''ACTION''::text]%',
  'identidades_sem_cascata', (select count(*) from pg_catalog.pg_constraint k
                                where k.contype = 'f' and k.confdeltype = 'n'
                                  and k.conname in ('fk_network_decision_subject', 'fk_network_decision_decided_by',
                                                    'fk_network_appeal_appellant', 'fk_network_appeal_reviewer')) = 4,
  'agendamento', (select count(*) from cron.job j where j.jobname = '{CRON_JOB}') = 1
    and exists (select 1 from cron.job j where j.jobname = '{CRON_JOB}' and j.schedule = '{CRON_SCHEDULE}' and j.active
                 and md5(j.command) = '{hashlib.md5(CRON_COMMAND.encode()).hexdigest()}'),
{COMMON}
{MD5_KEYS}
) as ci03c2b_post;
"""


# Recuperação segura: o rollback destrutivo só é admissível sem NENHUM dado administrativo da 5428 (revisor, decisão,
# evento, recurso, pedido de retorno, aviso, preservação, auditoria) nem caso encerrado com ação. Com qualquer um, a
# recuperação é por correção progressiva (nova migration).
ROLLBACK_SAFE = {**{f"sem_{t.removeprefix('network_')}": f"not exists (select 1 from public.{t})" for t in DATA_TABLES},
                 "sem_caso_com_acao": "not exists (select 1 from public.network_case c where c.close_reason = 'ACTION')",
                 "sem_revogacao_por_moderacao": "not exists (select 1 from public.network_consent_event e where e.reason = 'MODERATION')"}


def build_rollback_guard() -> str:
    keys = ",\n".join(f"  '{k}', {v}" for k, v in ROLLBACK_SAFE.items())
    return f"""/*
5428 — GUARDA DO ROLLBACK, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c2b.py (não editar).
Passo 2 do CI03C2B_ROLLBACK_MANIFEST.txt: o executor para se qualquer booleano for false. Todos true = nenhum revisor,
decisão, evento, recurso, pedido de retorno, aviso, preservação ou registro de auditoria da 5428, e nenhum caso encerrado
com ação — só então o rollback destrutivo pode seguir. Caso contrário: NÃO há rollback; correção progressiva.
A mesma condição é reconferida dentro da transação do rollback, com as tabelas travadas.
*/

select jsonb_build_object(
  'executor', current_user,
{keys}
) as ci03c2b_rollback_guard;
"""


def build_rollback() -> str:
    drops = "\n".join(f"drop function {sig};" for sig in DROP_SIGS)
    restores = "\n\n".join(homologated_definition(n) for n in REPLACED)
    order = ["network_sanction_audit", "network_evidence_hold", "network_moderation_notice", "network_return_request",
             "network_appeal", "network_decision_event", "network_decision", "network_reviewer", "network_rule",
             "network_business_holiday"]
    assert sorted(order) == sorted(TABLES)
    tables = "\n".join(f"drop table public.{t};" for t in order)
    return f"""/*
ROLLBACK da 5428 — SÓ PARA A JANELA SEM DADOS: admissível apenas enquanto não existe nenhum revisor, decisão, evento,
recurso, pedido de retorno, aviso, preservação ou auditoria da 5428, nem caso encerrado com ação. Com dados, RECUSA e
nada muda: a recuperação passa a ser por correção progressiva (nova migration), porque restaurar os corpos homologados
e apagar as tabelas desfaria sanções vigentes, recursos em andamento e a trilha administrativa.
Na janela sem dados: restaura os {len(REPLACED)} corpos HOMOLOGADOS substituídos (cópias canônicas 5409/5422/5426/5427, byte a
byte), as restrições originais do encerramento de caso e do motivo de consentimento, remove o agendamento, as {len(NEW_FUNCS)} funções novas e as nove tabelas.
Gerado por build_ci03c2b.py (não editar). Só com autorização expressa (CI03C2B_ROLLBACK_MANIFEST.txt, depois da guarda).
*/
begin;

set local lock_timeout = '5s';

-- Trava antes de conferir: nenhuma decisão, recurso ou concessão nova entra entre a conferência e as remoções.
lock table {", ".join(f"public.{t}" for t in DATA_TABLES)}, public.network_case, public.network_consent_event in share row exclusive mode;

do $pre$
begin
  if {" or ".join(f"to_regclass('public.{t}') is null" for t in TABLES)}
     or to_regprocedure('public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)') is null then
    raise exception 'ROLLBACK 5428: 5428 ausente ou incompleta — nada a desfazer';
  end if;
  -- Proteção das pessoas afetadas e da trilha: com qualquer dado, o rollback destrutivo é RECUSADO.
  if not ({" and ".join(ROLLBACK_SAFE.values())}) then
    raise exception 'ROLLBACK 5428 RECUSADO: existem decisões, recursos, avisos, revisores, preservações ou auditoria — usar correção progressiva (nova migration)';
  end if;
end
$pre$;

select cron.unschedule('{CRON_JOB}');

{restores}

alter table public.network_case drop constraint chk_network_case_closed;
alter table public.network_case add constraint chk_network_case_closed check ((status = 'CLOSED') = (closed_at is not null)
                                            and (status = 'CLOSED') = (close_reason is not null)
                                            and (close_reason is null or close_reason in ('NO_ACTION', 'EXPIRED')));
alter table public.network_consent_event drop constraint chk_network_consent_event_reason;
alter table public.network_consent_event add constraint chk_network_consent_event_reason check (reason in ('USER', 'LEAVE'));

{tables}
{drops}

commit;
"""


def load_frame():
    if not FRAME_SRC.is_file() or sha256(FRAME_SRC) != FRAME_SHA256:
        raise SystemExit("moldura vendor/build_5905_run.py ausente ou com sha256 divergente do fixado — RECUSAR")
    spec = importlib.util.spec_from_file_location("frame5905", FRAME_SRC)
    mod = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(mod)
    return mod


def base_md5s() -> dict[str, str]:
    """md5 vigentes de TODAS as funções da 5422–5427 que a 5428 NÃO substitui (as posteriores sobrepõem as anteriores)."""
    out: dict[str, str] = {}
    for fname in REGRESSION_FILES:
        out.update(md5s(canon_text(fname)))
    for name in REPLACED:
        out.pop(name, None)
    return out


def check_harness_literals(harness: str, mig: str) -> None:
    """md5 escritos no harness = migration 5428 (0.1) e fundações 5422–5427 vigentes (G1.1); total de verificações."""
    for name, md in md5s(mig).items():
        if harness.count(f"('{name}', '{md}')") != 1:
            raise SystemExit(f"harness: md5 do corpo de {name} ausente ou divergente da migration")
    base = base_md5s()
    for name, md in base.items():
        if harness.count(f"('{name}', '{md}')") != 1:
            raise SystemExit(f"harness: md5 da fundação ausente ou divergente: {name}")
    if f")) = {len(base)}\n" not in harness:
        raise SystemExit("harness: G1.1 sem a contagem das fundações")
    ids = re.findall(r"jsonb_build_object\('id','([^']+)'", harness)
    if len([i for i in ids if i != "X.1"]) != EXPECTED or len(set(ids)) != len(ids) or f"v_expected integer := {EXPECTED};" not in harness:
        raise SystemExit("harness: total de verificações diferente do esperado")


def build_run(harness: str) -> str:
    f = load_frame()
    top, bottom = f.FRAME_TOP, f.FRAME_BOTTOM
    busy = " or ".join(f"exists (select 1 from public.{t})" for t in DATA_TABLES)
    swaps_top = [
        ("""  if to_regclass('public.trade_availability') is null
     or to_regprocedure('public.set_my_trade_classification(uuid[], text)') is null then
    raise exception 'C2 T6: 5419 ausente — RECUSAR';""",
         f"""  if to_regclass('public.network_report') is null
     or to_regclass('public.network_decision') is null
     or to_regprocedure('public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)') is null then
    raise exception 'C2 T6: 5427 ou 5428 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or public.network_conversations_open()
     or public.network_connection_suspended()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta ou conversas abertas, suspensão global ligada ou WISHLIST_MATCHING publicado — RECUSAR';
  end if;
  if {busy} then
    raise exception 'C2 T6: tabelas da 5428 com dados — RECUSAR';"""),
        ("-- @@T8 harness 5905 v1.2 (texto integral, byte a byte)", "-- @@T8 harness 5915 (texto integral, byte a byte)"),
    ]
    swaps_bottom = [
        ("pg_temp.wh_5905_validate()", "pg_temp.wh_5915_validate()"),
        ("v_total = 36 and v_passes = 36", f"v_total = {EXPECTED} and v_passes = {EXPECTED}"),
        ("'C2AOK'", f"'{SENTINEL_OK}'"),
        ("'C2ANO'", f"'{SENTINEL_NO}'"),
        ("'MS_C2A '", "'MS_C3E '"),
    ]
    for a, b in swaps_top:
        if top.count(a) != 1:
            raise SystemExit(f"moldura 5905 mudou (topo): {a[:40]}")
        top = top.replace(a, b)
    for a, b in swaps_bottom:
        if bottom.count(a) != 1:
            raise SystemExit(f"moldura 5905 mudou (base): {a[:40]}")
        bottom = bottom.replace(a, b)
    version = re.search(r"Versão\.\.\.\.\.\.: (\S+)", harness)
    header = f"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5915_RUN_ci03c2b_harness_rollback_MGMTAPI.sql — validação funcional da 5428 (harness 5915)
Status......: GERADO por build_ci03c2b.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI03C2B_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5428 implantada.
Canal.......: mesma moldura do 5905/5909–5914: transação implícita única, trava de COMMIT, precheck (5427 e 5428
              presentes, descoberta e conversas fechadas, suspensão global desligada, WISHLIST_MATCHING não publicado,
              tabelas da 5428 sem dados), harness integral e sentinela que SEMPRE aborta — SQLSTATE {SENTINEL_OK} (aprovado)
              ou {SENTINEL_NO} (reprovado). O executor registra "STOP: erro no passo 2" — comportamento PREVISTO.
Aprovação...: {EXPECTED} verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms + SQLSTATE {SENTINEL_OK}.
Fonte.......: 5915 v{version.group(1) if version else '?'} sha256 {sha256(HARNESS)}
================================================================
*/
"""
    run = header + top + harness + bottom
    stripped = re.sub(r"/\*.*?\*/", "", run, flags=re.S)
    for forbidden in (r"(?im)^\s*begin\s*;", r"(?im)^\s*commit\s*;", r"(?im)^\s*rollback\s*;",
                      r"(?im)^\s*start\s+transaction\b", r"(?im)^\s*set\s+session\b", r"(?m)^\\"):
        if re.search(forbidden, stripped):
            raise SystemExit(f"instrução proibida na moldura: {forbidden}")
    if run.count("raise exception using") != 1 or "wh_5905" in run or "C2AOK" in run or "C2ANO" in run:
        raise SystemExit("sentinela/nomes inconsistentes")
    return run


def manifest(path: Path, title: str, steps: list[tuple[Path, str]]) -> None:
    lines = [f"# {title} passo|arquivo|sha256|modo"]
    for i, (p, mode) in enumerate(steps, 1):
        lines.append(f"{i}|{REL}\\{p.name}|{sha256(p)}|{mode}")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


def package_files() -> list[Path]:
    return sorted((p for p in HERE.rglob("*") if p.is_file() and p != SUMS and "__pycache__" not in p.parts),
                  key=lambda p: p.relative_to(HERE).as_posix())


def sums_text() -> str:
    return "".join(f"{sha256(p)}  {p.relative_to(HERE).as_posix()}\n" for p in package_files())


def check_migration(mig: str) -> None:
    if "\r" in mig:
        raise SystemExit("CRLF na migration")
    if set(bodies(mig)) != set(ALL_FUNCS):
        raise SystemExit(f"migration deve criar {len(NEW_FUNCS)} funções e substituir {len(REPLACED)}: "
                         f"faltam {sorted(set(ALL_FUNCS) - set(bodies(mig)))}, sobram {sorted(set(bodies(mig)) - set(ALL_FUNCS))}")
    defs = definitions(mig)
    for name in REPLACED:
        if defs[name] != patched_definition(name):
            raise SystemExit(f"substituição de {name} ≠ definição canônica + patches fixados — RECUSAR")
    for name in NEW_FUNCS:
        if not defs[name].startswith("create function"):
            raise SystemExit(f"{name}: função nova deve usar create function (sem replace)")
    if mig.count("create or replace function") != len(REPLACED):
        raise SystemExit("create or replace fora das substituições controladas")
    if mig.count("insert into public.network_rule ") != 1 or mig.count("', '2026-12', '§10.1 (") != RULE_SEED:
        raise SystemExit(f"catálogo de regras deve ter exatamente {RULE_SEED} códigos na versão 2026-12")
    hol = mig.split("insert into public.network_business_holiday (day, label) values\n")[1].split(";")[0]
    if len(re.findall(r"^  \('20\d\d-\d\d-\d\d', '", hol, re.M)) != HOLIDAY_SEED:
        raise SystemExit(f"calendário deve ter exatamente {HOLIDAY_SEED} dias não úteis")


def main() -> None:
    mig = MIG.read_text(encoding="utf-8")
    harness = HARNESS.read_text(encoding="utf-8")
    if "\r" in harness:
        raise SystemExit("CRLF no harness")
    for fname in CANON:
        canon_text(fname)
    check_migration(mig)
    check_harness_literals(harness, mig)
    PRE.write_text(build_pre(), encoding="utf-8", newline="\n")
    POST.write_text(build_post(mig), encoding="utf-8", newline="\n")
    RB_GUARD.write_text(build_rollback_guard(), encoding="utf-8", newline="\n")
    RB.write_text(build_rollback(), encoding="utf-8", newline="\n")
    RUN.write_text(build_run(harness), encoding="utf-8", newline="\n")
    manifest(MANIFEST, "CI-03c-2b / 5428 — sanções, suspensão individual e recursos (STD-005 §3, executor v1.4).",
             [(PRE, "gate"), (MIG, "write"), (POST, "gate")])
    manifest(RB_MANIFEST, "CI-03c-2b / rollback da 5428 — SÓ na janela sem dados (a guarda do passo 2 para o executor se houver "
             "qualquer decisão, recurso, aviso, revisor, preservação ou auditoria; nesse caso: correção progressiva).",
             [(POST, "gate"), (RB_GUARD, "gate"), (RB, "write"), (PRE, "gate")])
    manifest(H_MANIFEST, f"CI-03c-2b / harness 5915 — validação funcional (depois da 5428). Passo 2 termina SEMPRE em erro "
             f"(sentinela): PASS = SQLSTATE {SENTINEL_OK}.", [(POST, "gate"), (RUN, "write")])
    manifest(H_AFTER, "CI-03c-2b / harness 5915 — conferência posterior (POST de novo: tabelas vazias, fundações intactas).", [(POST, "gate")])
    SUMS.write_text(sums_text(), encoding="utf-8", newline="\n")
    for p in (MIG, PRE, POST, RB_GUARD, RB, HARNESS, RUN, MANIFEST, RB_MANIFEST, H_MANIFEST, H_AFTER):
        print(f"{sha256(p)}  {p.name}")


if __name__ == "__main__":
    main()
