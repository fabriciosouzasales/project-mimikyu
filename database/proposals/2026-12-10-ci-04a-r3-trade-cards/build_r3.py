"""CI-04a-R3 — gera PRE, POST (com o md5 dos corpos da 5423), ROLLBACK, a moldura do harness 5910 e os manifestos.
Determinístico. Nada é executado.

Moldura do harness 5910 (CI-04a-R3-HOMOLOGATION-01): a MESMA do 5905/5909, lida da cópia fixada
vendor/build_5905_run.py (byte a byte igual à de ../2026-12-09-ci-04a-opportunities/vendor/, sha256 conferido antes de
carregar) e adaptada só no precheck (5422 + 5423 presentes, descoberta fechada, WISHLIST_MATCHING não publicado,
registro vazio), no nome da função de validação e na sentinela exclusiva C4TOK/C4TNO. O harness confere md5 de
corpos; o gerador recusa se os literais do harness divergirem da migration 5423 ou da 5422 homologada.

Executar (de qualquer pasta; só a biblioteca padrão do Python >= 3.8):
    python -B build_r3.py
"""

from __future__ import annotations

import hashlib
import importlib.util
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
REL = r"database\proposals\2026-12-10-ci-04a-r3-trade-cards"
MIG = HERE / "5423_create_list_my_trade_cards.sql"
PRE = HERE / "R3_PRE_readonly.sql"
POST = HERE / "R3_POST_readonly.sql"
RB = HERE / "ROLLBACK_5423.sql"
MANIFEST = HERE / "R3_MANIFEST.txt"
RB_MANIFEST = HERE / "R3_ROLLBACK_MANIFEST.txt"
HARNESS = HERE / "5910_validate_r3_trade_cards_HARNESS.sql"
RUN = HERE / "5910_RUN_r3_harness_rollback_MGMTAPI.sql"
H_MANIFEST = HERE / "R3_HARNESS_MANIFEST.txt"
H_AFTER = HERE / "R3_HARNESS_AFTER_MANIFEST.txt"
FRAME_SRC = HERE / "vendor" / "build_5905_run.py"
FRAME_SHA256 = "f547f7bd510d3fa90d8cca69210dd2df60d8bb8af9327073b17c1afebd54d5b8"  # mesma cópia fixada da CI-04a
EXPECTED = 36
SENTINEL_OK, SENTINEL_NO = "C4TOK", "C4TNO"
# 5422 homologada (sha256 fce2800f…0c5e): md5 de cada corpo — os mesmos do CI04A_POST que passou no LIVE.
S5422 = HERE.parents[1] / "schema" / "5422_create_wishlist_opportunity_foundation.sql"
S5422_SHA256 = "fce2800fc478d7ffeb219dbf76efe43a90e2e16c2694f87f480e21417cb50c5e"
M5422 = {
    "network_reach_rank": "5bfd71121cc11aa8b6ff50f75c81a595", "network_band_rank": "a5e1178c6bcfa8e32271495f161c5e08",
    "network_pair_in_reach": "5510a0bb5163a9fff1aa27d3b3970870", "network_opportunity_blocked": "1c0b95fc17b9b3f6469e454482cb4a49",
    "network_eligible_participants": "e7aa8db3fb1ced70d5e19cd6a1d1d5a0", "network_opportunity_core": "54c8bbf63a54356687ecb6ef382ee1e3",
    "network_opportunity_hide_core": "5c45c9a093177070c360ad36e02090b2", "network_opportunity_unhide_core": "751d4b1ec710ac04bd1f57d34cdbb134",
    "network_opportunity_hidden_core": "8fc7e73513d5ab528986e77303899c9e", "get_my_wishlist_opportunities": "0129b60bcd8dc1111ca321344e6dd119",
    "hide_my_wishlist_opportunity": "cd6643fdad5e9eeb6c01ff4c262c1cea", "unhide_my_wishlist_opportunity": "79ff0deffb75988ef677253531a9ed42",
    "list_my_hidden_wishlist_opportunities": "693e57d984c37564f168077d515d17a9",
}

PUBLIC_SIG = "public.list_my_trade_cards(integer, integer)"
CORE_SIG = "public.network_trade_cards_core(uuid, integer, integer)"
SEARCH_SIG = "public.search_my_wishlist_trade(uuid, text[])"
HIDE_SIG = "public.hide_my_wishlist_trade(uuid, uuid)"
RECORD_SIG = "public.network_trade_record(uuid, uuid, jsonb, text, boolean)"
PUBLICS = [PUBLIC_SIG, SEARCH_SIG, HIDE_SIG]
INTERNALS = [CORE_SIG, RECORD_SIG]
FUNCS = {"list_my_trade_cards": PUBLIC_SIG, "network_trade_cards_core": CORE_SIG, "search_my_wishlist_trade": SEARCH_SIG,
         "hide_my_wishlist_trade": HIDE_SIG, "network_trade_record": RECORD_SIG}

# Funções da 5422 (e as duas da 5409 que ela usa) — nenhuma pode mudar com a 5423.
F5422 = [
    "get_my_wishlist_opportunities", "hide_my_wishlist_opportunity", "unhide_my_wishlist_opportunity",
    "list_my_hidden_wishlist_opportunities", "network_reach_rank", "network_band_rank", "network_pair_in_reach",
    "network_opportunity_blocked", "network_eligible_participants", "network_opportunity_core",
    "network_opportunity_hide_core", "network_opportunity_unhide_core", "network_opportunity_hidden_core",
    "network_status_for", "network_discovery_open",
]
T5422 = ["network_opportunity_query", "network_opportunity_reveal", "network_opportunity_hidden", "network_opportunity_view"]


def sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def bodies(mig: str) -> dict[str, str]:
    """Corpo exato (prosrc) de cada função criada na migration: o texto entre os delimitadores $fn$."""
    out = {}
    for m in re.finditer(r"create function public\.([a-z_]+)\(.*?\nas \$fn\$(.*?)\$fn\$;", mig, re.S):
        out[m.group(1)] = m.group(2)
    return out


def _names(items: list[str]) -> str:
    return ", ".join(f"'{n}'" for n in items)


MD5_KEYS = f"""  'funcoes_5422_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ({_names(F5422)})), '')),
  'acl_5422_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || coalesce(p.proacl::text, ''), ',' order by p.proname, p.proacl::text)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ({_names(F5422)})), '')
    || coalesce((select string_agg(c.relname::text || ':' || coalesce(c.relacl::text, '') || ':' || c.relrowsecurity::text, ',' order by c.relname)
      from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname in ({_names(T5422)})), '')),
  'tabelas_5422_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_query x), '')
    || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_reveal x), '')
    || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_hidden x), '')
    || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_view x), ''))"""

COMMON = """  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),"""


def build_pre() -> str:
    return f"""/*
5423 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_r3.py (não editar).
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o POST (a 5422 não muda).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', to_regclass('public.network_trade_match') is null
    and {" and ".join(f"to_regprocedure('{sig}') is null" for sig in FUNCS.values())},
  'fundacao_5422', to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)') is not null
    and to_regprocedure('public.network_opportunity_hide_core(uuid, uuid, uuid)') is not null
    and to_regprocedure('public.network_eligible_participants()') is not null
    and to_regprocedure('public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean)') is not null
    and to_regprocedure('public.network_opportunity_blocked(uuid, uuid)') is not null
    and to_regprocedure('public.network_status_for(uuid)') is not null
    and to_regclass('public.network_opportunity_view') is not null
    and to_regclass('public.network_opportunity_reveal') is not null
    and to_regclass('public.network_opportunity_hidden') is not null
    and to_regclass('public.card_wishlist_entry') is not null
    and to_regclass('public.trade_availability') is not null,
{COMMON}
{MD5_KEYS}
) as r3_pre;
"""


def _priv_closed(sig: str) -> str:
    return (f"(select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)\n"
            f"           from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))")


def build_post(mig: str) -> str:
    b = bodies(mig)
    md5s = {name: hashlib.md5(b[name].encode()).hexdigest() for name in FUNCS}
    corpos = "\n    and ".join(
        f"(select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}')) = '{md5s[name]}'" for name, sig in FUNCS.items())
    publicas = "\n    and ".join(
        f"has_function_privilege('authenticated', '{sig}', 'EXECUTE') and not has_function_privilege('anon', '{sig}', 'EXECUTE')\n    and {_priv_closed(sig)}"
        for sig in PUBLICS)
    internas = "\n    and ".join(
        f"not has_function_privilege('authenticated', '{sig}', 'EXECUTE') and not has_function_privilege('anon', '{sig}', 'EXECUTE')\n    and {_priv_closed(sig)}"
        for sig in INTERNALS)
    definer = "\n    and ".join(
        [f"(select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))" for sig in PUBLICS]
        + [f"not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}'))" for sig in INTERNALS])
    oids = ", ".join(f"to_regprocedure('{sig}')" for sig in FUNCS.values())
    names = ", ".join(f"'{n}'" for n in FUNCS)
    exists_all = " and ".join(f"to_regprocedure('{sig}') is not null" for sig in FUNCS.values())
    return f"""/*
5423 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_r3.py (não editar).
Confere: tabela privada vazia; cinco funções com os corpos exatos da migration; públicas só para authenticated;
internas fechadas; SECURITY DEFINER só nas públicas; search_path vazio; descoberta fechada; *_md5 iguais aos do PRE
(5422 intacta).
*/

select jsonb_build_object(
  'executor', current_user,
  'aplicada', to_regclass('public.network_trade_match') is not null
    and {exists_all},
  'tabela_privada', (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_trade_match'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_trade_match')
    and not has_table_privilege('authenticated', 'public.network_trade_match', 'SELECT')
    and not has_table_privilege('authenticated', 'public.network_trade_match', 'INSERT')
    and not has_table_privilege('anon', 'public.network_trade_match', 'SELECT'),
  'tabela_vazia', not exists (select 1 from public.network_trade_match),
  'corpos_conferem', {corpos},
  'publicas_so_authenticated', {publicas},
  'internas_fechadas', {internas},
  'definer_so_publicas', {definer},
  'search_path_vazio', (select count(*) from pg_catalog.pg_proc p
                          where p.oid in ({oids})
                            and p.proconfig = array['search_path=""']) = {len(FUNCS)},
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname in ({names})) = {len(FUNCS)},
{COMMON}
{MD5_KEYS}
) as r3_post;
"""


def build_rollback() -> str:
    return f"""/*
ROLLBACK da 5423 — remove SÓ o que a 5423 criou: cinco funções e a tabela privada network_trade_match (registro
por entrada, sem dado de outra fundação). Nada da 5422 muda.
Gerado por build_r3.py (não editar). Só com autorização expressa, pelo executor (R3_ROLLBACK_MANIFEST.txt).
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if to_regclass('public.network_trade_match') is null
     or {" or ".join(f"to_regprocedure('{sig}') is null" for sig in FUNCS.values())} then
    raise exception 'ROLLBACK 5423: 5423 ausente ou incompleta — nada a desfazer';
  end if;
end
$pre$;

drop function public.list_my_trade_cards(integer, integer);
drop function public.search_my_wishlist_trade(uuid, text[]);
drop function public.hide_my_wishlist_trade(uuid, uuid);
drop function public.network_trade_cards_core(uuid, integer, integer);
drop function public.network_trade_record(uuid, uuid, jsonb, text, boolean);
drop table public.network_trade_match;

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
    """Os md5 escritos no harness têm de ser os da migration 5423 (0.1) e os da 5422 homologada (H13.1)."""
    b = bodies(mig)
    for name, sig in FUNCS.items():
        lit = f"to_regprocedure('{sig}')) = '{hashlib.md5(b[name].encode()).hexdigest()}'"
        if harness.count(lit) != 1:
            raise SystemExit(f"harness: md5 do corpo de {name} ausente ou divergente da migration")
    if S5422.is_file():
        if sha256(S5422) != S5422_SHA256:
            raise SystemExit("5422 canônica com sha256 divergente do homologado")
        b22 = bodies(S5422.read_text(encoding="utf-8"))
        if {k: hashlib.md5(v.encode()).hexdigest() for k, v in b22.items()} != M5422:
            raise SystemExit("M5422 diverge dos corpos da 5422 canônica")
    for name, md in M5422.items():
        if harness.count(f"('{name}', '{md}')") != 1:
            raise SystemExit(f"harness: md5 da 5422 ausente ou divergente: {name}")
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
     or to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)') is null
     or to_regclass('public.network_trade_match') is null
     or to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)') is null
     or to_regprocedure('public.network_trade_record(uuid, uuid, jsonb, text, boolean)') is null then
    raise exception 'C2 T6: 5422 ou 5423 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta aberta ou WISHLIST_MATCHING publicado — RECUSAR';
  end if;
  if exists (select 1 from public.network_trade_match) then
    raise exception 'C2 T6: registro da 5423 não vazio — RECUSAR';"""),
        ("-- @@T8 harness 5905 v1.2 (texto integral, byte a byte)", "-- @@T8 harness 5910 v1.0 (texto integral, byte a byte)"),
    ]
    swaps_bottom = [
        ("pg_temp.wh_5905_validate()", "pg_temp.wh_5910_validate()"),
        ("v_total = 36 and v_passes = 36", f"v_total = {EXPECTED} and v_passes = {EXPECTED}"),
        ("'C2AOK'", f"'{SENTINEL_OK}'"),
        ("'C2ANO'", f"'{SENTINEL_NO}'"),
        ("'MS_C2A '", "'MS_C4T '"),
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
Arquivo.....: 5910_RUN_r3_harness_rollback_MGMTAPI.sql — validação funcional da 5423 v1.1 (harness 5910 v1.0)
Status......: GERADO por build_r3.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (R3_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5423 implantada.
Canal.......: mesma moldura do 5905/5909: transação implícita única, trava de COMMIT, precheck (5422 e 5423
              presentes, descoberta fechada, WISHLIST_MATCHING não publicado, registro vazio), harness integral e
              sentinela que SEMPRE aborta — SQLSTATE {SENTINEL_OK} (aprovado) ou {SENTINEL_NO} (reprovado). O executor
              registra "STOP: erro no passo 2" — comportamento PREVISTO; o resultado está no stderr.
Aprovação...: {EXPECTED} verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms + SQLSTATE {SENTINEL_OK}.
Fonte.......: 5910 v1.0 sha256 {sha256(HARNESS)}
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


SUMS = HERE / "PACKAGE_SHA256SUMS.txt"


def package_files() -> list[Path]:
    return sorted((p for p in HERE.rglob("*") if p.is_file() and p != SUMS and "__pycache__" not in p.parts),
                  key=lambda p: p.relative_to(HERE).as_posix())


def sums_text() -> str:
    return "".join(f"{sha256(p)}  {p.relative_to(HERE).as_posix()}\n" for p in package_files())


def write_sums() -> None:
    """Inventário do pacote (todos os arquivos, inclusive README). Regerar depois de editar qualquer arquivo."""
    SUMS.write_text(sums_text(), encoding="utf-8", newline="\n")


def manifest(path: Path, title: str, steps: list[tuple[Path, str]]) -> None:
    lines = [f"# {title} passo|arquivo|sha256|modo"]
    for i, (p, mode) in enumerate(steps, 1):
        lines.append(f"{i}|{REL}\\{p.name}|{sha256(p)}|{mode}")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


def main() -> None:
    mig = MIG.read_text(encoding="utf-8")
    harness = HARNESS.read_text(encoding="utf-8")
    if "\r" in mig or "\r" in harness:
        raise SystemExit("CRLF em arquivo executável")
    check_harness_literals(harness, mig)
    if set(bodies(mig)) != set(FUNCS):
        raise SystemExit("migration deve criar exatamente as cinco funções da 5423")
    PRE.write_text(build_pre(), encoding="utf-8", newline="\n")
    POST.write_text(build_post(mig), encoding="utf-8", newline="\n")
    RB.write_text(build_rollback(), encoding="utf-8", newline="\n")
    manifest(MANIFEST, "CI-04a-R3 / 5423 — Troca de Cartas (STD-005 §3, executor v1.4).", [(PRE, "gate"), (MIG, "write"), (POST, "gate")])
    manifest(RB_MANIFEST, "CI-04a-R3 / rollback da 5423 (só com autorização).", [(POST, "gate"), (RB, "write"), (PRE, "gate")])
    RUN.write_text(build_run(harness), encoding="utf-8", newline="\n")
    manifest(H_MANIFEST, f"CI-04a-R3 / harness 5910 — validação funcional (depois da 5423). Passo 2 termina SEMPRE em erro "
             f"(sentinela): PASS = SQLSTATE {SENTINEL_OK}.", [(POST, "gate"), (RUN, "write")])
    manifest(H_AFTER, "CI-04a-R3 / harness 5910 — conferência posterior (POST de novo: registro vazio, 5422 intacta).",
             [(POST, "gate")])
    write_sums()
    for p in (MIG, PRE, POST, RB, MANIFEST, RB_MANIFEST, HARNESS, RUN, H_MANIFEST, H_AFTER):
        print(f"{sha256(p)}  {p.name}")


if __name__ == "__main__":
    main()
