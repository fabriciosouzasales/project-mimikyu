"""CI-03b — gera PRE, POST (com o md5 dos corpos da 5425), ROLLBACK, a moldura do harness 5912, os manifestos e o
inventário do pacote. Determinístico. Nada é executado.

Moldura do harness 5912: a MESMA do 5905/5909/5910/5911, lida da cópia fixada vendor/build_5905_run.py (sha256
conferido antes de carregar) e adaptada só no precheck (5424 e 5425 presentes; descoberta e conversas fechadas;
WISHLIST_MATCHING não publicado; tabelas da 5425 vazias), no nome da função de validação e na sentinela exclusiva
C3COK/C3CNO. O gerador recusa se os md5 escritos no harness divergirem da migration 5425 ou das fundações homologadas.

Executar (de qualquer pasta; só a biblioteca padrão do Python >= 3.8):
    python -B build_ci03b.py
"""

from __future__ import annotations

import hashlib
import importlib.util
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
REL = r"database\proposals\2026-12-11-ci-03b-conversations"
MIG = HERE / "5425_create_conversations.sql"
PRE = HERE / "CI03B_PRE_readonly.sql"
POST = HERE / "CI03B_POST_readonly.sql"
RB = HERE / "ROLLBACK_5425.sql"
MANIFEST = HERE / "CI03B_MANIFEST.txt"
RB_MANIFEST = HERE / "CI03B_ROLLBACK_MANIFEST.txt"
HARNESS = HERE / "5912_validate_ci03b_conversations_HARNESS.sql"
RUN = HERE / "5912_RUN_ci03b_harness_rollback_MGMTAPI.sql"
H_MANIFEST = HERE / "CI03B_HARNESS_MANIFEST.txt"
H_AFTER = HERE / "CI03B_HARNESS_AFTER_MANIFEST.txt"
# Conferência final depois do harness 5912 v1.2 (run-20261211T210745Z, C3COK): o H_AFTER já foi usado depois da v1.1
# reprovada e está travado pelo executor; mesmo POST, identidade nova (só o comentário muda).
H_AFTER_V12 = HERE / "CI03B_HARNESS_AFTER_V12_MANIFEST.txt"
SUMS = HERE / "PACKAGE_SHA256SUMS.txt"
FRAME_SRC = HERE / "vendor" / "build_5905_run.py"
FRAME_SHA256 = "f547f7bd510d3fa90d8cca69210dd2df60d8bb8af9327073b17c1afebd54d5b8"  # mesma cópia fixada da CI-04a
EXPECTED = 29
SENTINEL_OK, SENTINEL_NO = "C3COK", "C3CNO"

TABLES = ["network_conversation", "network_conversation_member", "network_message"]
PUBLICS = {
    "send_my_message": "public.send_my_message(uuid, text, uuid)",
    "list_my_conversations": "public.list_my_conversations(integer, integer)",
    "list_my_messages": "public.list_my_messages(uuid, timestamp with time zone, integer)",
    "mark_my_conversation_read": "public.mark_my_conversation_read(uuid)",
    "hide_my_conversation": "public.hide_my_conversation(uuid)",
    "list_my_message_notifications": "public.list_my_message_notifications(integer)",
    "mark_my_message_notifications_read": "public.mark_my_message_notifications_read(uuid[])",
}
INTERNALS = {
    "network_conversations_open": "public.network_conversations_open()",
    "network_conversation_view": "public.network_conversation_view(uuid, uuid, uuid)",
    "network_message_send_core": "public.network_message_send_core(uuid, uuid, text, uuid)",
    "network_message_purge": "public.network_message_purge()",
}
CRON_JOB = "network-messages-daily-purge"
CRON_SCHEDULE = "35 3 * * *"
CRON_COMMAND = " set statement_timeout = '5min'; select public.network_message_purge(); "
FUNCS = {**INTERNALS, **PUBLICS}
# Assinaturas no formato do DROP (o tipo timestamptz como escrito na migration).
DROP_SIGS = [sig.replace("timestamp with time zone", "timestamptz") for sig in list(PUBLICS.values()) + list(INTERNALS.values())]

# Fundações que a 5425 lê e não pode alterar: 5409 (estado, descoberta), 5422/5423 (núcleos usados) e 5424 inteira.
BASE_FUNCS = [
    "network_status_for", "network_discovery_open", "network_opportunity_blocked", "network_opportunity_core",
    "network_eligible_participants", "network_trade_cards_core", "search_my_wishlist_trade",
    "network_connection_suspended", "network_request_left", "network_request_match", "network_request_purge",
    "network_request_status", "network_request_card", "network_request_send_core", "network_request_accept_core",
    "send_my_connection_request", "accept_my_connection_request", "refuse_my_connection_request",
    "cancel_my_connection_request", "list_my_connection_requests", "list_my_connections",
    "list_my_network_notifications", "mark_my_network_notifications_read",
]
BASE_TABLES = ["network_connection_request", "network_connection", "network_notification", "network_trade_match"]
# md5 homologados (5422/5423 usados; 5424 v1.1 inteira) — conferidos contra database/schema quando presentes.
M_BASE = {
    "network_opportunity_core": "54c8bbf63a54356687ecb6ef382ee1e3", "network_eligible_participants": "e7aa8db3fb1ced70d5e19cd6a1d1d5a0",
    "network_trade_cards_core": "f8e708fbae040863bd5417bba278dd14", "search_my_wishlist_trade": "574810035599defb994fecbb45450f5f",
    "network_connection_suspended": "1c0b95fc17b9b3f6469e454482cb4a49", "network_request_left": "7ee2393a6b81eba91303402deb31a0cc",
    "network_request_match": "5c6ab486015285ed908f6ee7024555d1", "network_request_purge": "f7e68cfbc0a74d1e02c41a8c9072a481",
    "network_request_status": "ab7ad82ac050ed4c64a4204280523133", "network_request_card": "01bf77635d2ed67943acbb235c6f54b3",
    "network_request_send_core": "2276c17725251e6d732d12f5c615430b", "network_request_accept_core": "d449ef8bb730c50540d415c6adc19177",
    "send_my_connection_request": "d07336830c6985404abb7cb544e6ac38", "accept_my_connection_request": "7e54a98b5f1c689e272519ff8217de2f",
    "refuse_my_connection_request": "5e94ca1930a36083b53b65e6b6518ffc", "cancel_my_connection_request": "fef5edf971af4dae6f06ccb453688b3c",
    "list_my_connection_requests": "2a355c942c8f18d3cb5c1289473d4953", "list_my_connections": "78acfe4fa03e9f54a0aab96271e2f57e",
    "list_my_network_notifications": "dd3876eb4216d96f4e70ce639f0139ed", "mark_my_network_notifications_read": "64d92408b4ac61a604d0d7409f460592",
}
SCHEMA = HERE.parents[1] / "schema"
CANON = {
    "5422_create_wishlist_opportunity_foundation.sql": "fce2800fc478d7ffeb219dbf76efe43a90e2e16c2694f87f480e21417cb50c5e",
    "5423_create_list_my_trade_cards.sql": "87de43e6661c6eca219833b531da498f9cda8cacc876cba6b5930851c30bdb9b",
    "5424_create_connection_requests.sql": "f4d40ce80a74224df2c864060881ba20cabdcd63188d0c558e45d4ff2a2bb5fa",
}


def sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def bodies(sql: str) -> dict[str, str]:
    """Corpo exato (prosrc) de cada função criada: o texto entre os delimitadores $fn$."""
    return {m.group(1): m.group(2) for m in re.finditer(r"create function public\.([a-z_]+)\(.*?\nas \$fn\$(.*?)\$fn\$;", sql, re.S)}


def md5s(sql: str) -> dict[str, str]:
    return {k: hashlib.md5(v.encode()).hexdigest() for k, v in bodies(sql).items()}


def _names(items) -> str:
    return ", ".join(f"'{n}'" for n in items)


MD5_KEYS = f"""  'funcoes_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ({_names(BASE_FUNCS)})), '')),
  'acl_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || coalesce(p.proacl::text, ''), ',' order by p.proname, p.proacl::text)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ({_names(BASE_FUNCS)})), '')
    || coalesce((select string_agg(c.relname::text || ':' || coalesce(c.relacl::text, '') || ':' || c.relrowsecurity::text, ',' order by c.relname)
      from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname in ({_names(BASE_TABLES)})), '')),
  'tabelas_base_md5', md5({" || ".join(f"coalesce((select string_agg(x::text, ',' order by x::text) from public.{t} x), '')" for t in BASE_TABLES)})"""

COMMON = """  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),"""


def build_pre() -> str:
    absent = " and ".join(f"to_regclass('public.{t}') is null" for t in TABLES)
    absent_f = "\n    and ".join(f"to_regprocedure('{sig}') is null" for sig in FUNCS.values())
    return f"""/*
5425 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03b.py (não editar).
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o POST (5409/5422/5423/5424 não mudam).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', {absent}
    and {absent_f},
  'fundacao', to_regclass('public.network_connection') is not null
    and to_regclass('public.network_connection_request') is not null
    and to_regprocedure('public.network_connection_suspended()') is not null
    and to_regprocedure('public.network_request_left(uuid, timestamp with time zone)') is not null
    and to_regprocedure('public.network_request_card(uuid, uuid, text)') is not null
    and to_regprocedure('public.network_opportunity_blocked(uuid, uuid)') is not null
    and to_regprocedure('public.network_status_for(uuid)') is not null,
  'pg_cron_presente', to_regclass('cron.job') is not null,
  'sem_agendamento', not exists (select 1 from cron.job j where j.jobname = '{CRON_JOB}'),
{COMMON}
{MD5_KEYS}
) as ci03b_pre;
"""


def _closed(sig: str) -> str:
    return (f"(select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)\n"
            f"           from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))")


def build_post(mig: str) -> str:
    m = md5s(mig)
    corpos = "\n    and ".join(f"(select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}')) = '{m[name]}'"
                                for name, sig in FUNCS.items())
    publicas = "\n    and ".join(f"has_function_privilege('authenticated', '{sig}', 'EXECUTE') and not has_function_privilege('anon', '{sig}', 'EXECUTE')"
                                  f"\n    and {_closed(sig)}" for sig in PUBLICS.values())
    internas = "\n    and ".join(f"not has_function_privilege('authenticated', '{sig}', 'EXECUTE') and not has_function_privilege('anon', '{sig}', 'EXECUTE')"
                                  f"\n    and {_closed(sig)}" for sig in INTERNALS.values())
    definer = "\n    and ".join([f"(select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))" for sig in PUBLICS.values()]
                               + [f"not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))" for sig in INTERNALS.values()])
    oids = ", ".join(f"to_regprocedure('{sig}')" for sig in FUNCS.values())
    exists_all = "\n    and ".join(f"to_regprocedure('{sig}') is not null" for sig in FUNCS.values())
    privadas = "\n    and ".join(
        f"(select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.{t}'))"
        f"\n    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = '{t}')"
        f"\n    and not has_table_privilege('authenticated', 'public.{t}', 'SELECT') and not has_table_privilege('authenticated', 'public.{t}', 'INSERT')"
        f"\n    and not has_table_privilege('anon', 'public.{t}', 'SELECT')" for t in TABLES)
    vazias = " and ".join(f"not exists (select 1 from public.{t})" for t in TABLES)
    return f"""/*
5425 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03b.py (não editar).
Confere: três tabelas privadas e vazias; onze funções com os corpos exatos da migration; sete públicas só para
authenticated; quatro internas fechadas; retenção agendada (pg_cron); SECURITY DEFINER só nas públicas; search_path vazio;
sem sobrecarga; exclusão da conta anonimiza (FKs set null) sem apagar o histórico do outro; descoberta e conversas
fechadas; WISHLIST_MATCHING não publicado; *_md5 iguais aos do PRE.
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
                            and p.proconfig = array['search_path=""']) = {len(FUNCS)},
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname in ({_names(FUNCS)})) = {len(FUNCS)},
  'conversas_fechadas', not public.network_conversations_open(),
  'exclusao_anonimiza', (select count(*) from pg_catalog.pg_constraint k
                           where k.contype = 'f' and k.confdeltype = 'n'
                             and k.conrelid in ('public.network_message'::regclass, 'public.network_conversation'::regclass)
                             and k.conname in ('fk_network_message_author', 'fk_network_conversation_user_low',
                                               'fk_network_conversation_user_high', 'fk_network_conversation_connection')) = 4
    and exists (select 1 from pg_catalog.pg_constraint k
                 where k.conname = 'fk_network_conversation_member_user' and k.confdeltype = 'c'),
  'agendamento', (select count(*) from cron.job j where j.jobname = '{CRON_JOB}') = 1
    and exists (select 1 from cron.job j where j.jobname = '{CRON_JOB}' and j.schedule = '{CRON_SCHEDULE}' and j.active
                 and md5(j.command) = '{hashlib.md5(CRON_COMMAND.encode()).hexdigest()}'),
{COMMON}
{MD5_KEYS}
) as ci03b_post;
"""


def build_rollback() -> str:
    drops = "\n".join(f"drop function {sig};" for sig in DROP_SIGS)
    return f"""/*
ROLLBACK da 5425 — remove SÓ o que a 5425 criou: o agendamento da retenção, onze funções e as três tabelas privadas
(conversas, estados e mensagens, com os dados delas). Nada da 5409, 5422, 5423 ou 5424 muda.
Gerado por build_ci03b.py (não editar). Só com autorização expressa, pelo executor (CI03B_ROLLBACK_MANIFEST.txt).
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if {" or ".join(f"to_regclass('public.{t}') is null" for t in TABLES)}
     or to_regprocedure('public.send_my_message(uuid, text, uuid)') is null then
    raise exception 'ROLLBACK 5425: 5425 ausente ou incompleta — nada a desfazer';
  end if;
end
$pre$;

select cron.unschedule('{CRON_JOB}');

{drops}
drop table public.network_message;
drop table public.network_conversation_member;
drop table public.network_conversation;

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


def check_harness_literals(harness: str, mig: str) -> None:
    """md5 escritos no harness = migration 5425 (0.1) e fundações homologadas (G1.1); total de verificações."""
    for name, md in md5s(mig).items():
        if harness.count(f"('{name}', '{md}')") != 1:
            raise SystemExit(f"harness: md5 do corpo de {name} ausente ou divergente da migration")
    for fname, want in CANON.items():
        p = SCHEMA / fname
        if p.is_file():
            if sha256(p) != want:
                raise SystemExit(f"{fname} canônica com sha256 divergente do homologado")
            for k, v in md5s(p.read_text(encoding="utf-8")).items():
                if k in M_BASE and M_BASE[k] != v:
                    raise SystemExit(f"M_BASE diverge da cópia canônica: {k}")
    for name, md in M_BASE.items():
        if harness.count(f"('{name}', '{md}')") != 1:
            raise SystemExit(f"harness: md5 da fundação ausente ou divergente: {name}")
    ids = re.findall(r"jsonb_build_object\('id','([^']+)'", harness)
    if len([i for i in ids if i != "X.1"]) != EXPECTED or len(set(ids)) != len(ids) or f"v_expected integer := {EXPECTED};" not in harness:
        raise SystemExit("harness: total de verificações diferente do esperado")


def build_run(harness: str) -> str:
    f = load_frame()
    top, bottom = f.FRAME_TOP, f.FRAME_BOTTOM
    swaps_top = [
        ("""  if to_regclass('public.trade_availability') is null
     or to_regprocedure('public.set_my_trade_classification(uuid[], text)') is null then
    raise exception 'C2 T6: 5419 ausente — RECUSAR';""",
         """  if to_regclass('public.trade_availability') is null
     or to_regclass('public.network_opportunity_reveal') is null
     or to_regclass('public.network_connection') is null
     or to_regclass('public.network_message') is null
     or to_regprocedure('public.network_message_send_core(uuid, uuid, text, uuid)') is null then
    raise exception 'C2 T6: 5424 ou 5425 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or public.network_conversations_open()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta ou conversas abertas, ou WISHLIST_MATCHING publicado — RECUSAR';
  end if;
  if exists (select 1 from public.network_conversation) or exists (select 1 from public.network_message)
     or exists (select 1 from public.network_conversation_member) then
    raise exception 'C2 T6: tabelas da 5425 não vazias — RECUSAR';"""),
        ("-- @@T8 harness 5905 v1.2 (texto integral, byte a byte)", "-- @@T8 harness 5912 v1.0 (texto integral, byte a byte)"),
    ]
    swaps_bottom = [
        ("pg_temp.wh_5905_validate()", "pg_temp.wh_5912_validate()"),
        ("v_total = 36 and v_passes = 36", f"v_total = {EXPECTED} and v_passes = {EXPECTED}"),
        ("'C2AOK'", f"'{SENTINEL_OK}'"),
        ("'C2ANO'", f"'{SENTINEL_NO}'"),
        ("'MS_C2A '", "'MS_C3C '"),
    ]
    for a, b in swaps_top:
        if top.count(a) != 1:
            raise SystemExit(f"moldura 5905 mudou (topo): {a[:40]}")
        top = top.replace(a, b)
    for a, b in swaps_bottom:
        if bottom.count(a) != 1:
            raise SystemExit(f"moldura 5905 mudou (base): {a[:40]}")
        bottom = bottom.replace(a, b)
    header = f"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5912_RUN_ci03b_harness_rollback_MGMTAPI.sql — validação funcional da 5425 (harness 5912 v1.0)
Status......: GERADO por build_ci03b.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI03B_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5425 implantada.
Canal.......: mesma moldura do 5905/5909/5910/5911: transação implícita única, trava de COMMIT, precheck (5424 e
              5425 presentes, descoberta e conversas fechadas, WISHLIST_MATCHING não publicado, tabelas vazias), harness
              integral e sentinela que SEMPRE aborta — SQLSTATE {SENTINEL_OK} (aprovado) ou {SENTINEL_NO} (reprovado). O
              executor registra "STOP: erro no passo 2" — comportamento PREVISTO; o resultado está no stderr.
Aprovação...: {EXPECTED} verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms + SQLSTATE {SENTINEL_OK}.
Fonte.......: 5912 v1.0 sha256 {sha256(HARNESS)}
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
    if set(bodies(mig)) != set(FUNCS):
        raise SystemExit(f"migration deve criar exatamente as {len(FUNCS)} funções da 5425")
    check_harness_literals(harness, mig)
    PRE.write_text(build_pre(), encoding="utf-8", newline="\n")
    POST.write_text(build_post(mig), encoding="utf-8", newline="\n")
    RB.write_text(build_rollback(), encoding="utf-8", newline="\n")
    RUN.write_text(build_run(harness), encoding="utf-8", newline="\n")
    manifest(MANIFEST, "CI-03b / 5425 — conversas entre colecionadores (STD-005 §3, executor v1.4).", [(PRE, "gate"), (MIG, "write"), (POST, "gate")])
    manifest(RB_MANIFEST, "CI-03b / rollback da 5425 (só com autorização).", [(POST, "gate"), (RB, "write"), (PRE, "gate")])
    manifest(H_MANIFEST, f"CI-03b / harness 5912 — validação funcional (depois da 5425). Passo 2 termina SEMPRE em erro "
             f"(sentinela): PASS = SQLSTATE {SENTINEL_OK}.", [(POST, "gate"), (RUN, "write")])
    manifest(H_AFTER, "CI-03b / harness 5912 — conferência posterior (POST de novo: tabelas vazias, fundações intactas).", [(POST, "gate")])
    manifest(H_AFTER_V12, "CI-03b / harness 5912 v1.2 — conferência final depois de run-20261211T210745Z (C3COK 29/29); POST de novo, "
             "o mesmo arquivo homologado; manifesto novo porque CI03B_HARNESS_AFTER_MANIFEST.txt já foi usado depois da v1.1.", [(POST, "gate")])
    SUMS.write_text(sums_text(), encoding="utf-8", newline="\n")
    for p in (MIG, PRE, POST, RB, HARNESS, RUN, MANIFEST, RB_MANIFEST, H_MANIFEST, H_AFTER, H_AFTER_V12):
        print(f"{sha256(p)}  {p.name}")


if __name__ == "__main__":
    main()
