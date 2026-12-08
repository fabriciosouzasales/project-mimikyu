"""CI-02B-4a — gera o POST da 5421 (md5 dos dois corpos), a moldura de execução do harness 5907 e os manifestos.

Moldura do harness: a MESMA do 5905 (CI-02A, executada no LIVE em run-20261208T021410Z) e do 5906 (CI-02B-1,
run-20261208T032114Z), lida de ../2026-12-07-ci-02a-trade-availability/build_5905_run.py e adaptada só nos nomes
(função de validação, total esperado, SQLSTATE C4AOK/C4ANO, 5420 e 5421 no precheck). Determinístico.
Executar a partir desta pasta:
    python build_ci02b4a.py
"""

from __future__ import annotations

import hashlib
import importlib.util
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
REL = r"database\proposals\2026-12-08-ci-02b4a-trade-groups"
MIG = HERE / "5421_create_trade_group_reads.sql"
PRE = HERE / "CI02B4A_PRE_readonly.sql"
POST = HERE / "CI02B4A_POST_readonly.sql"
HARNESS = HERE / "5907_validate_ci02b4a_trade_groups_HARNESS.sql"
RUN = HERE / "5907_RUN_ci02b4a_harness_rollback_MGMTAPI.sql"
MANIFEST = HERE / "CI02B4A_MANIFEST.txt"
H_MANIFEST = HERE / "CI02B4A_HARNESS_MANIFEST.txt"
H_AFTER = HERE / "CI02B4A_HARNESS_AFTER_MANIFEST.txt"
AFTER_GATE = HERE / "CI02B4A_HARNESS_AFTER_readonly.sql"
FRAME_SRC = HERE.parent / "2026-12-07-ci-02a-trade-availability" / "build_5905_run.py"
EXPECTED = 18
SIG_GROUPS = "public.get_my_trade_groups(text, text, uuid, text, text, text[], integer, integer)"
SIG_FACETS = "public.get_my_trade_group_facets(text)"
MD5_5420 = "770805c82bdb7a98e7a3e167e7266026"  # corpo da 5420 no LIVE (POST do CI-02B-1)

MD5_KEYS = """  'trade_5419_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and (p.proname like '%my\\_trade\\_%' or p.proname like 'trade\\_%')
       and p.proname not in ('get_my_trade_copy_details', 'get_my_trade_groups', 'get_my_trade_group_facets')), '')),
  'trade_5420_md5', md5(coalesce((
    select string_agg(md5(p.prosrc), ',' order by p.oid)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'get_my_trade_copy_details'), ''))"""


INTACT_5419 = """  'ci02a_intacta', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and (p.proname like '%my\\_trade\\_%' or p.proname like 'trade\\_%')
       and p.proname not in ('get_my_trade_copy_details', 'get_my_trade_groups', 'get_my_trade_group_facets')), ''))
    = 'b747e019192aed9fc9fe35e191afe142',
"""  # impressão da 5419 registrada no LIVE (todos os gates do CI-02B-1)


def sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def body_md5(sql: str, name: str) -> str:
    m = re.search(rf"create function public\.{name}\(.*?\nas \$fn\$(.*?)\$fn\$;", sql, re.S)
    if not m:
        raise SystemExit(f"corpo de {name} não encontrado")
    return hashlib.md5(m.group(1).encode("utf-8")).hexdigest()


def build_post(sql: str) -> str:
    return f"""/*
5421 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci02b4a.py (não editar).
Todo booleano do topo precisa ser true; trade_5419_md5 e trade_5420_md5 precisam ser iguais aos do PRE
(5419 e 5420 intactas).
*/

select jsonb_build_object(
  'executor', current_user,
  'funcoes', (select count(*) from pg_catalog.pg_proc q
               where q.oid in (to_regprocedure('{SIG_GROUPS}'), to_regprocedure('{SIG_FACETS}'))
                 and q.prosecdef and q.provolatile = 's' and q.proconfig @> array['search_path=""']
                 and has_function_privilege('authenticated', q.oid, 'EXECUTE')
                 and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 2,
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                      where n.nspname = 'public' and p.proname in ('get_my_trade_groups', 'get_my_trade_group_facets')) = 2,
  'corpo_grupos_confere', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('{SIG_GROUPS}')) = '{body_md5(sql, "get_my_trade_groups")}',
  'corpo_opcoes_confere', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('{SIG_FACETS}')) = '{body_md5(sql, "get_my_trade_group_facets")}',
  'ci02b1_intacta', (select md5(p.prosrc) from pg_catalog.pg_proc p
                      where p.oid = to_regprocedure('public.get_my_trade_copy_details(uuid[])')) = '{MD5_5420}',
{INTACT_5419}  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
{MD5_KEYS}
) as ci02b4a_post;
"""


def load_frame():
    spec = importlib.util.spec_from_file_location("frame5905", FRAME_SRC)
    mod = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(mod)
    return mod


def build_run(harness: str) -> str:
    f = load_frame()
    top, bottom = f.FRAME_TOP, f.FRAME_BOTTOM
    swaps_top = [
        ("""  if to_regclass('public.trade_availability') is null
     or to_regprocedure('public.set_my_trade_classification(uuid[], text)') is null then
    raise exception 'C2 T6: 5419 ausente — RECUSAR';""",
         f"""  if to_regclass('public.trade_availability') is null
     or to_regprocedure('public.set_my_trade_classification(uuid[], text)') is null
     or to_regprocedure('public.get_my_trade_copy_details(uuid[])') is null
     or to_regprocedure('{SIG_GROUPS}') is null
     or to_regprocedure('{SIG_FACETS}') is null then
    raise exception 'C2 T6: 5419, 5420 ou 5421 ausente — RECUSAR';"""),
        ("-- @@T8 harness 5905 v1.2 (texto integral, byte a byte)", "-- @@T8 harness 5907 v1.1 (texto integral, byte a byte)"),
    ]
    swaps_bottom = [
        ("pg_temp.wh_5905_validate()", "pg_temp.wh_5907_validate()"),
        ("v_total = 36 and v_passes = 36", f"v_total = {EXPECTED} and v_passes = {EXPECTED}"),
        ("'C2AOK'", "'C4AOK'"),
        ("'C2ANO'", "'C4ANO'"),
        ("'MS_C2A '", "'MS_C4A '"),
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
Arquivo.....: 5907_RUN_ci02b4a_harness_rollback_MGMTAPI.sql — validação funcional da 5421 (harness 5907 v1.1)
Status......: GERADO por build_ci02b4a.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI02B4A_HARNESS_MANIFEST.txt, passo 2, modo write).
Canal.......: mesma moldura do 5905/5906: transação implícita única, trava de COMMIT, precheck, harness integral e
              sentinela que SEMPRE aborta — SQLSTATE C4AOK (aprovado) ou C4ANO (reprovado). O executor registra
              "STOP: erro no passo 2" — comportamento PREVISTO; o resultado está no stderr.
Aprovação...: {EXPECTED} verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms.
Fonte.......: 5907 v1.1 sha256 {sha256(HARNESS)}
================================================================
*/
"""
    run = header + top + harness + bottom
    stripped = re.sub(r"/\*.*?\*/", "", run, flags=re.S)
    for forbidden in (r"(?im)^\s*begin\s*;", r"(?im)^\s*commit\s*;", r"(?im)^\s*rollback\s*;", r"(?im)^\s*set\s+session\b"):
        if re.search(forbidden, stripped):
            raise SystemExit(f"instrução proibida na moldura: {forbidden}")
    if run.count("raise exception using") != 1 or "wh_5905" in run:
        raise SystemExit("sentinela/nomes inconsistentes")
    return run


def main() -> None:
    sql = MIG.read_text(encoding="utf-8")
    harness = HARNESS.read_text(encoding="utf-8")
    if "\r" in sql or "\r" in harness:
        raise SystemExit("CRLF em arquivo executável")
    POST.write_text(build_post(sql), encoding="utf-8", newline="\n")
    RUN.write_text(build_run(harness), encoding="utf-8", newline="\n")
    MANIFEST.write_text("\n".join([
        "# CI-02B-4a / 5421 — leitura paginada dos exemplares classificados (STD-005 §3, executor v1.4). passo|arquivo|sha256|modo",
        f"1|{REL}\\{PRE.name}|{sha256(PRE)}|gate",
        f"2|{REL}\\{MIG.name}|{sha256(MIG)}|write",
        f"3|{REL}\\{POST.name}|{sha256(POST)}|gate",
    ]) + "\n", encoding="utf-8", newline="\n")
    H_MANIFEST.write_text("\n".join([
        "# CI-02B-4a / harness 5907 — validação funcional. Passo 2 termina SEMPRE em erro (sentinela): PASS = SQLSTATE "
        "C4AOK. passo|arquivo|sha256|modo",
        f"1|{REL}\\{POST.name}|{sha256(POST)}|gate",
        f"2|{REL}\\{RUN.name}|{sha256(RUN)}|write",
    ]) + "\n", encoding="utf-8", newline="\n")
    H_AFTER.write_text("\n".join([
        "# CI-02B-4a / harness 5907 — conferência posterior, somente leitura: POST (5421 intacta) → ausência de "
        "resíduo do ensaio (trade_5419_md5 e trade_5420_md5 comparados entre os dois). passo|arquivo|sha256|modo",
        f"1|{REL}\\{POST.name}|{sha256(POST)}|gate",
        f"2|{REL}\\{AFTER_GATE.name}|{sha256(AFTER_GATE)}|gate",
    ]) + "\n", encoding="utf-8", newline="\n")
    for p in (MIG, PRE, POST, AFTER_GATE, RUN, MANIFEST, H_MANIFEST, H_AFTER):
        print(f"{sha256(p)}  {p.name}")
    print(f"moldura de origem: {sha256(FRAME_SRC)}  {FRAME_SRC.name}")


if __name__ == "__main__":
    main()
