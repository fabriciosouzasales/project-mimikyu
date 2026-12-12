"""CI-03c-2a — gera PRE, POST (com o md5 dos corpos da 5427), a GUARDA e o ROLLBACK protegido, a moldura do harness 5914,
os manifestos e o inventário do pacote. Determinístico. Nada é executado.

Moldura do harness 5914: a MESMA do 5905/5909–5913 (vendor/build_5905_run.py, sha256 fixado), adaptada só no precheck
(5427 presente; descoberta e conversas fechadas; WISHLIST_MATCHING não publicado; tabelas da 5427 vazias), no nome da
função de validação e na sentinela exclusiva C3DOK/C3DNO.

Executar (de qualquer pasta; só a biblioteca padrão do Python >= 3.8):
    python -B build_ci03c2a.py
"""

from __future__ import annotations

import hashlib
import importlib.util
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
REL = r"database\proposals\2026-12-13-ci-03c-2a-reports"
MIG = HERE / "5427_create_reports_and_moderation.sql"
PRE = HERE / "CI03C2A_PRE_readonly.sql"
POST = HERE / "CI03C2A_POST_readonly.sql"
RB = HERE / "ROLLBACK_5427.sql"
MANIFEST = HERE / "CI03C2A_MANIFEST.txt"
RB_MANIFEST = HERE / "CI03C2A_ROLLBACK_MANIFEST.txt"
# Gate somente leitura: o rollback destrutivo só segue sem NENHUMA denúncia, caso, evidência, auditoria ou papel de moderação.
RB_GUARD = HERE / "CI03C2A_ROLLBACK_GUARD_readonly.sql"
HARNESS = HERE / "5914_validate_ci03c2a_reports_HARNESS.sql"
RUN = HERE / "5914_RUN_ci03c2a_harness_rollback_MGMTAPI.sql"
H_MANIFEST = HERE / "CI03C2A_HARNESS_MANIFEST.txt"
H_AFTER = HERE / "CI03C2A_HARNESS_AFTER_MANIFEST.txt"
SUMS = HERE / "PACKAGE_SHA256SUMS.txt"
FRAME_SRC = HERE / "vendor" / "build_5905_run.py"
FRAME_SHA256 = "f547f7bd510d3fa90d8cca69210dd2df60d8bb8af9327073b17c1afebd54d5b8"  # mesma cópia fixada da CI-04a/CI-03
EXPECTED = 28
SENTINEL_OK, SENTINEL_NO = "C3DOK", "C3DNO"

TABLES = ["network_moderator", "network_moderator_event", "network_case", "network_report", "network_report_evidence",
          "network_case_note", "network_moderation_access"]
PUBLICS = {
    "report_collector": "public.report_collector(text, uuid, text, text, uuid)",
    "report_message": "public.report_message(uuid, uuid, text, text, uuid)",
    "list_my_reports": "public.list_my_reports(integer, integer)",
    "moderation_whoami": "public.moderation_whoami()",
    "moderation_list_cases": "public.moderation_list_cases(text, integer, integer)",
    "moderation_get_case": "public.moderation_get_case(uuid, text)",
    "moderation_start_review": "public.moderation_start_review(uuid, text)",
    "moderation_set_priority": "public.moderation_set_priority(uuid, text, text)",
    "moderation_get_evidence": "public.moderation_get_evidence(uuid, uuid, text)",
    "moderation_reveal_reporter": "public.moderation_reveal_reporter(uuid, uuid, text)",
    "moderation_add_note": "public.moderation_add_note(uuid, text)",
    "moderation_close_case": "public.moderation_close_case(uuid, text)",
    "moderation_indicators": "public.moderation_indicators()",
    "admin_grant_network_moderator": "public.admin_grant_network_moderator(uuid, boolean, text)",
    "admin_revoke_network_moderator": "public.admin_revoke_network_moderator(uuid, text)",
}
INTERNALS = {
    "network_report_priority": "public.network_report_priority(text)",
    "network_is_moderator": "public.network_is_moderator(uuid)",
    "network_report_create": "public.network_report_create(uuid, uuid, text, text, text, text, uuid, uuid, uuid, jsonb)",
    "network_moderation_log": "public.network_moderation_log(uuid, uuid, uuid, text, text)",
    "network_report_purge": "public.network_report_purge()",
}
REPLACED: dict[str, tuple[str, str, str]] = {}  # a 5427 não substitui nenhuma função homologada
CRON_JOB = "network-reports-daily-purge"
CRON_SCHEDULE = "15 4 * * *"
CRON_COMMAND = " set statement_timeout = '5min'; select public.network_report_purge(); "
NEW_FUNCS = {**INTERNALS, **PUBLICS}
ALL_FUNCS = {**NEW_FUNCS, **{k: v[0] for k, v in REPLACED.items()}}
DROP_SIGS = list(PUBLICS.values()) + list(INTERNALS.values())

# Fundações que a 5426 lê e NÃO altera (as três substituídas ficam de fora: mudam de propósito e são conferidas à parte).
# Fundações que a 5427 lê e NÃO altera (conferidas pelo PRE e pelo POST: *_md5 iguais).
BASE_FUNCS = [
    "is_admin", "network_status_for", "network_discovery_open", "network_conversations_open", "network_conversation_view",
    "network_opportunity_blocked", "network_request_status", "network_message_send_core", "network_message_purge",
    "list_my_messages", "list_my_conversations", "block_my_collector", "unblock_my_collector", "network_block_core",
    "network_unblock_core", "network_block_purge",
]
BASE_TABLES = ["admin_user", "network_connection_request", "network_connection", "network_conversation",
               "network_conversation_member", "network_message", "network_block", "network_conversation_block"]
SCHEMA = HERE.parents[1] / "schema"
CANON = {
    "5422_create_wishlist_opportunity_foundation.sql": "fce2800fc478d7ffeb219dbf76efe43a90e2e16c2694f87f480e21417cb50c5e",
    "5423_create_list_my_trade_cards.sql": "87de43e6661c6eca219833b531da498f9cda8cacc876cba6b5930851c30bdb9b",
    "5424_create_connection_requests.sql": "f4d40ce80a74224df2c864060881ba20cabdcd63188d0c558e45d4ff2a2bb5fa",
    "5425_create_conversations.sql": "50f61b8e67fd6c0871c7f3da21d77b5b1819dc3a2f97c0aae0fa18afc4f1ede8",
    "5426_create_collector_blocking.sql": "5e2b796780c574537b8c74edd17896c1f67f64ffd6d1c5d540c6b0f033b4fe94",
}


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


def homologated_definitions() -> dict[str, str]:
    """Definição homologada de cada substituída (para o rollback), com md5 do corpo conferido."""
    out = {}
    for name, (_sig, fname, md) in REPLACED.items():
        d = definitions(canon_text(fname))[name]
        if md5s(d)[name] != md:
            raise SystemExit(f"corpo homologado de {name} diverge do md5 fixado")
        out[name] = d.replace("create function", "create or replace function", 1)
    return out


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
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),"""


def _body_md5(sig: str) -> str:
    return f"(select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))"




def build_pre() -> str:
    absent = " and ".join(f"to_regclass('public.{t}') is null" for t in TABLES)
    absent_f = "\n    and ".join(f"to_regprocedure('{sig}') is null" for sig in NEW_FUNCS.values())
    return f"""/*
5427 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c2a.py (não editar).
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o POST (a 5427 não altera
nenhuma função, tabela ou permissão existente).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', {absent}
    and {absent_f},
  'fundacao', to_regclass('public.admin_user') is not null
    and to_regclass('public.network_message') is not null
    and to_regclass('public.network_block') is not null
    and to_regclass('public.network_opportunity_reveal') is not null
    and to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)') is not null,
  'pg_cron_presente', to_regclass('cron.job') is not null,
  'sem_agendamento', not exists (select 1 from cron.job j where j.jobname = '{CRON_JOB}'),
{COMMON}
{MD5_KEYS}
) as ci03c2a_pre;
"""


def _closed(sig: str) -> str:
    return (f"(select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)\n"
            f"           from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))")


def build_post(mig: str) -> str:
    m = md5s(mig)
    corpos = "\n    and ".join(f"{_body_md5(sig)} = '{m[name]}'" for name, sig in NEW_FUNCS.items())
    publicas = "\n    and ".join(f"has_function_privilege('authenticated', '{sig}', 'EXECUTE') and not has_function_privilege('anon', '{sig}', 'EXECUTE')"
                                  f"\n    and {_closed(sig)}" for sig in PUBLICS.values())
    internas = "\n    and ".join(f"not has_function_privilege('authenticated', '{sig}', 'EXECUTE') and not has_function_privilege('anon', '{sig}', 'EXECUTE')"
                                  f"\n    and {_closed(sig)}" for sig in INTERNALS.values())
    definer = "\n    and ".join([f"(select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))" for sig in PUBLICS.values()]
                               + [f"not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))" for sig in INTERNALS.values()])
    oids = ", ".join(f"to_regprocedure('{sig}')" for sig in NEW_FUNCS.values())
    exists_all = "\n    and ".join(f"to_regprocedure('{sig}') is not null" for sig in NEW_FUNCS.values())
    privadas = "\n    and ".join(
        f"(select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.{t}'))"
        f"\n    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = '{t}')"
        f"\n    and not has_table_privilege('authenticated', 'public.{t}', 'SELECT') and not has_table_privilege('authenticated', 'public.{t}', 'INSERT')"
        f"\n    and not has_table_privilege('anon', 'public.{t}', 'SELECT')" for t in TABLES)
    vazias = " and ".join(f"not exists (select 1 from public.{t})" for t in TABLES)
    return f"""/*
5427 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c2a.py (não editar).
Confere: sete tabelas privadas e vazias (inclusive nenhum moderador concedido); vinte funções com os corpos exatos da
migration; quinze públicas só para authenticated; cinco internas fechadas; SECURITY DEFINER só nas públicas;
search_path vazio; sem sobrecarga; identidades com FK SET NULL (a exclusão de conta não destrói evidências); retenção
agendada; descoberta e conversas fechadas; WISHLIST_MATCHING não publicado; *_md5 iguais aos do PRE.
*/

select jsonb_build_object(
  'executor', current_user,
  'aplicada', {" and ".join(f"to_regclass('public.{t}') is not null" for t in TABLES)}
    and {exists_all},
  'tabelas_privadas', {privadas},
  'tabelas_vazias', {vazias},
  'corpos_conferem', {corpos},
  'publicas_so_authenticated', {publicas},
  'internas_fechadas', {internas},
  'definer_so_publicas', {definer},
  'search_path_vazio', (select count(*) from pg_catalog.pg_proc p
                          where p.oid in ({oids})
                            and p.proconfig = array['search_path=""']) = {len(NEW_FUNCS)},
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname in ({_names(NEW_FUNCS)})) = {len(NEW_FUNCS)},
  'evidencias_sem_cascata_de_conta', (select count(*) from pg_catalog.pg_constraint k
                                        where k.contype = 'f' and k.confdeltype = 'n'
                                          and k.conname in ('fk_network_report_reporter', 'fk_network_report_reported',
                                                            'fk_network_case_reported')) = 3
    and not exists (select 1 from pg_catalog.pg_constraint k
                     where k.contype = 'f' and k.conrelid = 'public.network_report_evidence'::regclass
                       and k.confrelid <> 'public.network_report'::regclass),
  'agendamento', (select count(*) from cron.job j where j.jobname = '{CRON_JOB}') = 1
    and exists (select 1 from cron.job j where j.jobname = '{CRON_JOB}' and j.schedule = '{CRON_SCHEDULE}' and j.active
                 and md5(j.command) = '{hashlib.md5(CRON_COMMAND.encode()).hexdigest()}'),
{COMMON}
{MD5_KEYS}
) as ci03c2a_post;
"""


# Recuperação segura: o rollback destrutivo só é admissível sem NENHUM dado (denúncia, caso, evidência, anotação,
# auditoria, papel ou evento de papel). Com qualquer um, a recuperação é por correção progressiva (nova migration).
ROLLBACK_SAFE = {f"sem_{t.removeprefix('network_')}": f"not exists (select 1 from public.{t})" for t in TABLES}


def build_rollback_guard() -> str:
    keys = ",\n".join(f"  '{k}', {v}" for k, v in ROLLBACK_SAFE.items())
    return f"""/*
5427 — GUARDA DO ROLLBACK, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c2a.py (não editar).
Passo 2 do CI03C2A_ROLLBACK_MANIFEST.txt: o executor para se qualquer booleano for false. Todos true = nenhuma denúncia,
caso, evidência, anotação, registro de auditoria, moderador ou evento de papel — só então o rollback destrutivo pode
seguir. Caso contrário: NÃO há rollback; a recuperação é por correção progressiva (nova migration).
A mesma condição é reconferida dentro da transação do rollback, com as tabelas travadas.
*/

select jsonb_build_object(
  'executor', current_user,
{keys}
) as ci03c2a_rollback_guard;
"""


def build_rollback() -> str:
    drops = "\n".join(f"drop function {sig};" for sig in DROP_SIGS)
    order = ["network_report_evidence", "network_case_note", "network_report", "network_case", "network_moderation_access",
             "network_moderator_event", "network_moderator"]
    tables = "\n".join(f"drop table public.{t};" for t in order)
    return f"""/*
ROLLBACK da 5427 — SÓ PARA A JANELA SEM DADOS: admissível apenas enquanto não existe nenhuma denúncia, caso, evidência,
anotação, registro de auditoria, moderador ou evento de papel. Com dados, RECUSA e nada muda: a recuperação passa a ser
por correção progressiva (nova migration), nunca por rollback, porque apagar as tabelas destruiria denúncias, evidências
e a trilha de auditoria. Na janela sem dados: remove o agendamento, as vinte funções e as sete tabelas (vazias).
A 5427 não substitui funções homologadas: nada a restaurar. Gerado por build_ci03c2a.py (não editar).
Só com autorização expressa (CI03C2A_ROLLBACK_MANIFEST.txt, depois da guarda).
*/
begin;

set local lock_timeout = '5s';

-- Trava antes de conferir: nenhuma denúncia ou concessão nova entra entre a conferência e as remoções.
lock table {", ".join(f"public.{t}" for t in TABLES)} in share row exclusive mode;

do $pre$
begin
  if {" or ".join(f"to_regclass('public.{t}') is null" for t in TABLES)}
     or to_regprocedure('public.report_message(uuid, uuid, text, text, uuid)') is null then
    raise exception 'ROLLBACK 5427: 5427 ausente ou incompleta — nada a desfazer';
  end if;
  -- Proteção de denúncias, evidências e auditoria: com qualquer dado, o rollback destrutivo é RECUSADO.
  if not ({" and ".join(ROLLBACK_SAFE.values())}) then
    raise exception 'ROLLBACK 5427 RECUSADO: existem denúncias, evidências, auditoria ou papéis de moderação — usar correção progressiva (nova migration)';
  end if;
end
$pre$;

select cron.unschedule('{CRON_JOB}');

{drops}
{tables}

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
    """md5 vigentes de TODAS as funções da 5422–5426 (a 5426 sobrepõe os três corpos que substituiu)."""
    out: dict[str, str] = {}
    for fname in CANON:
        out.update(md5s(canon_text(fname)))
    return out


def check_harness_literals(harness: str, mig: str) -> None:
    """md5 escritos no harness = migration 5427 (0.1) e fundações 5422–5426 vigentes (G1.1); total de verificações."""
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
    empties = " or ".join(f"exists (select 1 from public.{t})" for t in TABLES)
    swaps_top = [
        ("""  if to_regclass('public.trade_availability') is null
     or to_regprocedure('public.set_my_trade_classification(uuid[], text)') is null then
    raise exception 'C2 T6: 5419 ausente — RECUSAR';""",
         f"""  if to_regclass('public.network_block') is null
     or to_regclass('public.network_report') is null
     or to_regprocedure('public.report_message(uuid, uuid, text, text, uuid)') is null then
    raise exception 'C2 T6: 5426 ou 5427 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or public.network_conversations_open()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta ou conversas abertas, ou WISHLIST_MATCHING publicado — RECUSAR';
  end if;
  if {empties} then
    raise exception 'C2 T6: tabelas da 5427 não vazias — RECUSAR';"""),
        ("-- @@T8 harness 5905 v1.2 (texto integral, byte a byte)", "-- @@T8 harness 5914 (texto integral, byte a byte)"),
    ]
    swaps_bottom = [
        ("pg_temp.wh_5905_validate()", "pg_temp.wh_5914_validate()"),
        ("v_total = 36 and v_passes = 36", f"v_total = {EXPECTED} and v_passes = {EXPECTED}"),
        ("'C2AOK'", f"'{SENTINEL_OK}'"),
        ("'C2ANO'", f"'{SENTINEL_NO}'"),
        ("'MS_C2A '", "'MS_C3D '"),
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
Arquivo.....: 5914_RUN_ci03c2a_harness_rollback_MGMTAPI.sql — validação funcional da 5427 (harness 5914)
Status......: GERADO por build_ci03c2a.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI03C2A_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5427 implantada.
Canal.......: mesma moldura do 5905/5909–5913: transação implícita única, trava de COMMIT, precheck (5426 e 5427
              presentes, descoberta e conversas fechadas, WISHLIST_MATCHING não publicado, tabelas da 5427 vazias),
              harness integral e sentinela que SEMPRE aborta — SQLSTATE {SENTINEL_OK} (aprovado) ou {SENTINEL_NO}
              (reprovado). O executor registra "STOP: erro no passo 2" — comportamento PREVISTO.
Aprovação...: {EXPECTED} verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms + SQLSTATE {SENTINEL_OK}.
Fonte.......: 5914 v{version.group(1) if version else '?'} sha256 {sha256(HARNESS)}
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


def main() -> None:
    mig = MIG.read_text(encoding="utf-8")
    harness = HARNESS.read_text(encoding="utf-8")
    if "\r" in mig or "\r" in harness:
        raise SystemExit("CRLF em arquivo executável")
    if set(bodies(mig)) != set(NEW_FUNCS):
        raise SystemExit(f"migration deve criar exatamente as {len(NEW_FUNCS)} funções da 5427")
    if "create or replace" in mig:
        raise SystemExit("a 5427 não substitui funções existentes")
    for fname in CANON:
        canon_text(fname)
    check_harness_literals(harness, mig)
    PRE.write_text(build_pre(), encoding="utf-8", newline="\n")
    POST.write_text(build_post(mig), encoding="utf-8", newline="\n")
    RB_GUARD.write_text(build_rollback_guard(), encoding="utf-8", newline="\n")
    RB.write_text(build_rollback(), encoding="utf-8", newline="\n")
    RUN.write_text(build_run(harness), encoding="utf-8", newline="\n")
    manifest(MANIFEST, "CI-03c-2a / 5427 — denúncias, evidências e moderação (STD-005 §3, executor v1.4).", [(PRE, "gate"), (MIG, "write"), (POST, "gate")])
    manifest(RB_MANIFEST, "CI-03c-2a / rollback da 5427 — SÓ na janela sem dados (a guarda do passo 2 para o executor se houver "
             "qualquer denúncia, evidência, auditoria ou papel de moderação; nesse caso: correção progressiva).",
             [(POST, "gate"), (RB_GUARD, "gate"), (RB, "write"), (PRE, "gate")])
    manifest(H_MANIFEST, f"CI-03c-2a / harness 5914 — validação funcional (depois da 5427). Passo 2 termina SEMPRE em erro "
             f"(sentinela): PASS = SQLSTATE {SENTINEL_OK}.", [(POST, "gate"), (RUN, "write")])
    manifest(H_AFTER, "CI-03c-2a / harness 5914 — conferência posterior (POST de novo: tabelas vazias, fundações intactas).", [(POST, "gate")])
    SUMS.write_text(sums_text(), encoding="utf-8", newline="\n")
    for p in (MIG, PRE, POST, RB_GUARD, RB, HARNESS, RUN, MANIFEST, RB_MANIFEST, H_MANIFEST, H_AFTER):
        print(f"{sha256(p)}  {p.name}")


if __name__ == "__main__":
    main()
