"""CI-03a — gera PRE, POST (com o md5 dos corpos da 5424), ROLLBACK, a moldura do harness 5911, os manifestos e o
inventário do pacote. Determinístico. Nada é executado.

Moldura do harness 5911: a MESMA do 5905/5909/5910, lida da cópia fixada vendor/build_5905_run.py (sha256 conferido
antes de carregar) e adaptada só no precheck (5422, 5423 e 5424 presentes; descoberta fechada; WISHLIST_MATCHING não
publicado; tabelas da 5424 vazias), no nome da função de validação e na sentinela exclusiva C3ROK/C3RNO. O gerador
recusa se os md5 escritos no harness divergirem da migration 5424 ou das fundações homologadas.

Executar (de qualquer pasta; só a biblioteca padrão do Python >= 3.8):
    python -B build_ci03a.py
"""

from __future__ import annotations

import hashlib
import importlib.util
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
REL = r"database\proposals\2026-12-11-ci-03a-connection-requests"
MIG = HERE / "5424_create_connection_requests.sql"
PRE = HERE / "CI03A_PRE_readonly.sql"
POST = HERE / "CI03A_POST_readonly.sql"
RB = HERE / "ROLLBACK_5424.sql"
MANIFEST = HERE / "CI03A_MANIFEST.txt"
RB_MANIFEST = HERE / "CI03A_ROLLBACK_MANIFEST.txt"
HARNESS = HERE / "5911_validate_ci03a_requests_HARNESS.sql"
RUN = HERE / "5911_RUN_ci03a_harness_rollback_MGMTAPI.sql"
H_MANIFEST = HERE / "CI03A_HARNESS_MANIFEST.txt"
H_AFTER = HERE / "CI03A_HARNESS_AFTER_MANIFEST.txt"
SUMS = HERE / "PACKAGE_SHA256SUMS.txt"
FRAME_SRC = HERE / "vendor" / "build_5905_run.py"
FRAME_SHA256 = "f547f7bd510d3fa90d8cca69210dd2df60d8bb8af9327073b17c1afebd54d5b8"  # mesma cópia fixada da CI-04a
EXPECTED = 50
SENTINEL_OK, SENTINEL_NO = "C3ROK", "C3RNO"

TABLES = ["network_connection_request", "network_connection", "network_notification"]
PUBLICS = {
    "send_my_connection_request": "public.send_my_connection_request(uuid, uuid, uuid)",
    "accept_my_connection_request": "public.accept_my_connection_request(uuid)",
    "refuse_my_connection_request": "public.refuse_my_connection_request(uuid)",
    "cancel_my_connection_request": "public.cancel_my_connection_request(uuid)",
    "list_my_connection_requests": "public.list_my_connection_requests(text, integer, integer)",
    "list_my_connections": "public.list_my_connections(integer, integer)",
    "list_my_network_notifications": "public.list_my_network_notifications(integer)",
    "mark_my_network_notifications_read": "public.mark_my_network_notifications_read(uuid[])",
}
INTERNALS = {
    "network_connection_suspended": "public.network_connection_suspended()",
    "network_request_left": "public.network_request_left(uuid, timestamp with time zone)",
    "network_request_match": "public.network_request_match(uuid, uuid, uuid)",
    "network_request_status": "public.network_request_status(public.network_connection_request, uuid)",
    "network_request_card": "public.network_request_card(uuid, uuid, text)",
    "network_request_send_core": "public.network_request_send_core(uuid, uuid, uuid, uuid)",
    "network_request_accept_core": "public.network_request_accept_core(uuid, uuid)",
    "network_request_purge": "public.network_request_purge()",
}
CRON_JOB = "network-requests-daily-purge"
CRON_SCHEDULE = "25 3 * * *"
CRON_COMMAND = " set statement_timeout = '5min'; select public.network_request_purge(); "
FUNCS = {**INTERNALS, **PUBLICS}
# Assinaturas no formato do DROP (o tipo timestamptz como escrito na migration).
DROP_SIGS = [sig.replace("timestamp with time zone", "timestamptz") for sig in list(PUBLICS.values()) + list(INTERNALS.values())]

# Fundações que a 5424 lê e não pode alterar: 5409 (estado, descoberta), 5422 e 5423.
BASE_FUNCS = [
    "get_my_wishlist_opportunities", "hide_my_wishlist_opportunity", "unhide_my_wishlist_opportunity",
    "list_my_hidden_wishlist_opportunities", "network_reach_rank", "network_band_rank", "network_pair_in_reach",
    "network_opportunity_blocked", "network_eligible_participants", "network_opportunity_core",
    "network_opportunity_hide_core", "network_opportunity_unhide_core", "network_opportunity_hidden_core",
    "network_status_for", "network_discovery_open",
    "network_trade_record", "network_trade_cards_core", "search_my_wishlist_trade", "hide_my_wishlist_trade", "list_my_trade_cards",
]
BASE_TABLES = ["network_opportunity_query", "network_opportunity_reveal", "network_opportunity_hidden",
               "network_opportunity_view", "network_trade_match"]
# md5 homologados (5422 v1.1 e 5423 v1.1) — conferidos contra database/schema quando presentes.
M_BASE = {
    "network_reach_rank": "5bfd71121cc11aa8b6ff50f75c81a595", "network_band_rank": "a5e1178c6bcfa8e32271495f161c5e08",
    "network_pair_in_reach": "5510a0bb5163a9fff1aa27d3b3970870", "network_opportunity_blocked": "1c0b95fc17b9b3f6469e454482cb4a49",
    "network_eligible_participants": "e7aa8db3fb1ced70d5e19cd6a1d1d5a0", "network_opportunity_core": "54c8bbf63a54356687ecb6ef382ee1e3",
    "network_opportunity_hide_core": "5c45c9a093177070c360ad36e02090b2", "network_opportunity_unhide_core": "751d4b1ec710ac04bd1f57d34cdbb134",
    "network_opportunity_hidden_core": "8fc7e73513d5ab528986e77303899c9e", "get_my_wishlist_opportunities": "0129b60bcd8dc1111ca321344e6dd119",
    "hide_my_wishlist_opportunity": "cd6643fdad5e9eeb6c01ff4c262c1cea", "unhide_my_wishlist_opportunity": "79ff0deffb75988ef677253531a9ed42",
    "list_my_hidden_wishlist_opportunities": "693e57d984c37564f168077d515d17a9",
    "network_trade_record": "6fb81d95b22424d8631b1029ac07a748", "network_trade_cards_core": "f8e708fbae040863bd5417bba278dd14",
    "search_my_wishlist_trade": "574810035599defb994fecbb45450f5f", "hide_my_wishlist_trade": "1fc606457df48d861184999d4c1a3b53",
    "list_my_trade_cards": "5d7fa2bca27c4f8468c743b3c31f6cdf",
}
SCHEMA = HERE.parents[1] / "schema"
CANON = {
    "5422_create_wishlist_opportunity_foundation.sql": "fce2800fc478d7ffeb219dbf76efe43a90e2e16c2694f87f480e21417cb50c5e",
    "5423_create_list_my_trade_cards.sql": "87de43e6661c6eca219833b531da498f9cda8cacc876cba6b5930851c30bdb9b",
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
    absent_f = "\n    and ".join(f"to_regprocedure('{sig}') is null" for sig in FUNCS.values() if "network_connection_request" not in sig)
    return f"""/*
5424 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03a.py (não editar).
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o POST (5409/5422/5423 não mudam).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', {absent}
    and {absent_f},
  'fundacao', to_regclass('public.network_trade_match') is not null
    and to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)') is not null
    and to_regclass('public.network_opportunity_reveal') is not null
    and to_regprocedure('public.network_eligible_participants()') is not null
    and to_regprocedure('public.network_opportunity_blocked(uuid, uuid)') is not null
    and to_regprocedure('public.network_status_for(uuid)') is not null
    and to_regclass('public.card_wishlist_entry') is not null
    and to_regclass('public.trade_availability') is not null,
  'pg_cron_presente', to_regclass('cron.job') is not null,
  'sem_agendamento', not exists (select 1 from cron.job j where j.jobname = '{CRON_JOB}'),
{COMMON}
{MD5_KEYS}
) as ci03a_pre;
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
5424 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03a.py (não editar).
Confere: três tabelas privadas e vazias; dezesseis funções com os corpos exatos da migration; oito públicas só para
authenticated; oito internas fechadas; retenção agendada (pg_cron); SECURITY DEFINER só nas públicas; search_path vazio; sem sobrecarga; descoberta
fechada; WISHLIST_MATCHING não publicado; *_md5 iguais aos do PRE (5409/5422/5423 intactas).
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
  'agendamento', (select count(*) from cron.job j where j.jobname = '{CRON_JOB}') = 1
    and exists (select 1 from cron.job j where j.jobname = '{CRON_JOB}' and j.schedule = '{CRON_SCHEDULE}' and j.active
                 and md5(j.command) = '{hashlib.md5(CRON_COMMAND.encode()).hexdigest()}'),
{COMMON}
{MD5_KEYS}
) as ci03a_post;
"""


def build_rollback() -> str:
    drops = "\n".join(f"drop function {sig};" for sig in DROP_SIGS)
    return f"""/*
ROLLBACK da 5424 — remove SÓ o que a 5424 criou: o agendamento da retenção, dezesseis funções e as três tabelas
privadas (solicitações, conexões e notificações, com os dados delas). Nada da 5409, 5422 ou 5423 muda.
Gerado por build_ci03a.py (não editar). Só com autorização expressa, pelo executor (CI03A_ROLLBACK_MANIFEST.txt).
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if {" or ".join(f"to_regclass('public.{t}') is null" for t in TABLES)}
     or to_regprocedure('public.send_my_connection_request(uuid, uuid, uuid)') is null then
    raise exception 'ROLLBACK 5424: 5424 ausente ou incompleta — nada a desfazer';
  end if;
end
$pre$;

select cron.unschedule('{CRON_JOB}');

{drops}
drop table public.network_notification;
drop table public.network_connection;
drop table public.network_connection_request;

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
    """md5 escritos no harness = migration 5424 (0.1) e fundações homologadas (G1.1); total de verificações."""
    for name, md in md5s(mig).items():
        if harness.count(f"('{name}', '{md}')") != 1:
            raise SystemExit(f"harness: md5 do corpo de {name} ausente ou divergente da migration")
    for fname, want in CANON.items():
        p = SCHEMA / fname
        if p.is_file():
            if sha256(p) != want:
                raise SystemExit(f"{fname} canônica com sha256 divergente do homologado")
            for k, v in md5s(p.read_text(encoding="utf-8")).items():
                if M_BASE.get(k) != v:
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
     or to_regclass('public.network_trade_match') is null
     or to_regclass('public.network_connection_request') is null
     or to_regprocedure('public.network_request_send_core(uuid, uuid, uuid, uuid)') is null
     or to_regprocedure('public.network_request_accept_core(uuid, uuid)') is null then
    raise exception 'C2 T6: 5422, 5423 ou 5424 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta aberta ou WISHLIST_MATCHING publicado — RECUSAR';
  end if;
  if exists (select 1 from public.network_connection_request) or exists (select 1 from public.network_connection)
     or exists (select 1 from public.network_notification) then
    raise exception 'C2 T6: tabelas da 5424 não vazias — RECUSAR';"""),
        ("-- @@T8 harness 5905 v1.2 (texto integral, byte a byte)", "-- @@T8 harness 5911 v1.0 (texto integral, byte a byte)"),
    ]
    swaps_bottom = [
        ("pg_temp.wh_5905_validate()", "pg_temp.wh_5911_validate()"),
        ("v_total = 36 and v_passes = 36", f"v_total = {EXPECTED} and v_passes = {EXPECTED}"),
        ("'C2AOK'", f"'{SENTINEL_OK}'"),
        ("'C2ANO'", f"'{SENTINEL_NO}'"),
        ("'MS_C2A '", "'MS_C3R '"),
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
Arquivo.....: 5911_RUN_ci03a_harness_rollback_MGMTAPI.sql — validação funcional da 5424 (harness 5911 v1.0)
Status......: GERADO por build_ci03a.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI03A_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5424 implantada.
Canal.......: mesma moldura do 5905/5909/5910: transação implícita única, trava de COMMIT, precheck (5422, 5423 e
              5424 presentes, descoberta fechada, WISHLIST_MATCHING não publicado, tabelas da 5424 vazias), harness
              integral e sentinela que SEMPRE aborta — SQLSTATE {SENTINEL_OK} (aprovado) ou {SENTINEL_NO} (reprovado). O
              executor registra "STOP: erro no passo 2" — comportamento PREVISTO; o resultado está no stderr.
Aprovação...: {EXPECTED} verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms + SQLSTATE {SENTINEL_OK}.
Fonte.......: 5911 v1.0 sha256 {sha256(HARNESS)}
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
        raise SystemExit(f"migration deve criar exatamente as {len(FUNCS)} funções da 5424")
    check_harness_literals(harness, mig)
    PRE.write_text(build_pre(), encoding="utf-8", newline="\n")
    POST.write_text(build_post(mig), encoding="utf-8", newline="\n")
    RB.write_text(build_rollback(), encoding="utf-8", newline="\n")
    RUN.write_text(build_run(harness), encoding="utf-8", newline="\n")
    manifest(MANIFEST, "CI-03a / 5424 — solicitações de conexão (STD-005 §3, executor v1.4).", [(PRE, "gate"), (MIG, "write"), (POST, "gate")])
    manifest(RB_MANIFEST, "CI-03a / rollback da 5424 (só com autorização).", [(POST, "gate"), (RB, "write"), (PRE, "gate")])
    manifest(H_MANIFEST, f"CI-03a / harness 5911 — validação funcional (depois da 5424). Passo 2 termina SEMPRE em erro "
             f"(sentinela): PASS = SQLSTATE {SENTINEL_OK}.", [(POST, "gate"), (RUN, "write")])
    manifest(H_AFTER, "CI-03a / harness 5911 — conferência posterior (POST de novo: tabelas vazias, fundações intactas).", [(POST, "gate")])
    SUMS.write_text(sums_text(), encoding="utf-8", newline="\n")
    for p in (MIG, PRE, POST, RB, HARNESS, RUN, MANIFEST, RB_MANIFEST, H_MANIFEST, H_AFTER):
        print(f"{sha256(p)}  {p.name}")


if __name__ == "__main__":
    main()
