"""CI-04a-A01 — gera PRE, POST (com o md5 dos corpos da 5422), a moldura de execução do harness 5909 e os manifestos.

Moldura do harness: a MESMA do 5905 (CI-02A, executada no LIVE em run-20261208T021410Z), lida da cópia fixada
vendor/build_5905_run.py (byte a byte igual a ../2026-12-07-ci-02a-trade-availability/build_5905_run.py, sha256
conferido antes de carregar; OPS-01: o pacote funciona extraído sozinho) e adaptada só nos nomes (função de validação, total
esperado, SQLSTATE C4MOK/C4MNO, precheck da 5422). Determinístico. Nada é executado.

Executar (de qualquer pasta; só a biblioteca padrão do Python >= 3.8):
    python -B build_ci04a.py
"""

from __future__ import annotations

import hashlib
import importlib.util
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
REL = r"database\proposals\2026-12-09-ci-04a-opportunities"
MIG = HERE / "5422_create_wishlist_opportunity_foundation.sql"
PRE = HERE / "CI04A_PRE_readonly.sql"
POST = HERE / "CI04A_POST_readonly.sql"
RB = HERE / "ROLLBACK_5422.sql"
HARNESS = HERE / "5909_validate_ci04a_opportunities_HARNESS.sql"
RUN = HERE / "5909_RUN_ci04a_harness_rollback_MGMTAPI.sql"
MANIFEST = HERE / "CI04A_MANIFEST.txt"
H_MANIFEST = HERE / "CI04A_HARNESS_MANIFEST.txt"
H_AFTER = HERE / "CI04A_HARNESS_AFTER_MANIFEST.txt"
RB_MANIFEST = HERE / "CI04A_ROLLBACK_MANIFEST.txt"
DIAG = HERE / "CI04A_DIVERGENCE_DIAG_readonly.sql"
DIAG_MANIFEST = HERE / "CI04A_DIVERGENCE_DIAG_MANIFEST.txt"
FRAME_SRC = HERE / "vendor" / "build_5905_run.py"  # cópia fixada (OPS-01)
FRAME_SHA256 = "f547f7bd510d3fa90d8cca69210dd2df60d8bb8af9327073b17c1afebd54d5b8"  # build_5905_run.py no HEAD 08b5f95
FRAME_REPO = HERE.parent / "2026-12-07-ci-02a-trade-availability" / "build_5905_run.py"  # original, opcional
EXPECTED = 44

PUBLIC_SIGS = [
    "public.get_my_wishlist_opportunities(uuid, text[])",
    "public.hide_my_wishlist_opportunity(uuid, uuid)",
    "public.unhide_my_wishlist_opportunity(uuid, uuid)",
    "public.list_my_hidden_wishlist_opportunities(uuid)",
]
INTERNAL_SIGS = [
    "public.network_reach_rank(text)",
    "public.network_band_rank(text)",
    "public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean)",
    "public.network_opportunity_blocked(uuid, uuid)",
    "public.network_eligible_participants()",
    "public.network_opportunity_core(uuid, uuid, text[], text)",
    "public.network_opportunity_hide_core(uuid, uuid, uuid)",
    "public.network_opportunity_unhide_core(uuid, uuid, uuid)",
    "public.network_opportunity_hidden_core(uuid, uuid)",
]
NEW_NAMES = [s.split("(")[0].split(".")[1] for s in PUBLIC_SIGS + INTERNAL_SIGS]
TABLES = ["network_opportunity_query", "network_opportunity_reveal", "network_opportunity_hidden", "network_opportunity_view"]

DEPENDENCIES = """    to_regclass('public.trade_availability') is not null
    and to_regclass('public.card_wishlist_entry') is not null
    and to_regclass('public.collector_location') is not null
    and to_regclass('public.geo_br_municipality_point') is not null
    and to_regclass('public.user_age_profile') is not null
    and to_regprocedure('public.network_status_for(uuid)') is not null
    and to_regprocedure('public.network_effective_reach(text, text, boolean)') is not null
    and to_regprocedure('public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision)') is not null
    and to_regprocedure('public.network_distance_band(jsonb)') is not null
    and to_regprocedure('public.platform_age_band(integer)') is not null
    and to_regprocedure('public.platform_age_years(integer, integer, date)') is not null"""

NEW_LIST = ", ".join(f"'{n}'" for n in NEW_NAMES)
# LOW-01: tabelas existentes lidas ou indexadas pela 5422 — a estrutura (colunas, padrões, restrições, gatilhos, índices
# e políticas, exceto o índice novo) não pode mudar; diferente dos md5 de dados, não depende de atividade de usuários.
STRUCT_LIST = ["physical_card", "trade_availability", "card_wishlist_entry", "inventory", "card_condition", "language",
               "network_participation", "network_consent", "network_consent_document", "collector_location",
               "user_age_profile", "geo_br_municipality", "geo_br_municipality_point", "geo_br_federative_unit"]
STRUCT_TABLES = "array[" + ", ".join(f"'public.{t}'::regclass" for t in STRUCT_LIST) + "]"
STRUCT_NAMES = ", ".join(f"'{t}'" for t in STRUCT_LIST)

# Invariantes: iguais no PRE e no POST (e no PRE depois do rollback). Nada existente muda com a 5422.
MD5_KEYS = f"""  'funcoes_existentes_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and (p.proname like 'network\\_%' or p.proname like '%trade%' or p.proname like '%wishlist%'
            or p.proname like 'platform\\_age%')
       and p.proname not in ({NEW_LIST})), '')),
  'dados_rede_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_participation x), '')
                     || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_consent x), '')
                     || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_consent_document x), '')
                     || coalesce((select string_agg(x::text, ',' order by x::text) from public.collector_location x), '')),
  'dados_troca_desejos_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.trade_availability x), '')
                     || coalesce((select string_agg(x::text, ',' order by x::text) from public.card_wishlist_entry x), '')),
  'exemplares_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.physical_card x), '')),
  'estrutura_existente_md5', md5(coalesce((
    select string_agg(t.k, ',' order by t.k) from (
      select 'col:' || a.attrelid::regclass::text || '.' || a.attname || ':' || format_type(a.atttypid, a.atttypmod)
             || ':' || a.attnotnull::text || ':' || coalesce(pg_catalog.pg_get_expr(ad.adbin, ad.adrelid), '') as k
        from pg_catalog.pg_attribute a
        left join pg_catalog.pg_attrdef ad on ad.adrelid = a.attrelid and ad.adnum = a.attnum
       where a.attrelid = any ({STRUCT_TABLES}) and a.attnum > 0 and not a.attisdropped
      union all
      select 'con:' || k.conrelid::regclass::text || '.' || k.conname || ':' || pg_catalog.pg_get_constraintdef(k.oid)
        from pg_catalog.pg_constraint k where k.conrelid = any ({STRUCT_TABLES})
      union all
      select 'trg:' || g.tgrelid::regclass::text || '.' || g.tgname || ':' || g.tgenabled::text || ':' || g.tgfoid::regproc::text
        from pg_catalog.pg_trigger g where g.tgrelid = any ({STRUCT_TABLES}) and not g.tgisinternal
      union all
      select 'idx:' || ix.indrelid::regclass::text || '.' || ix.indexrelid::regclass::text || ':' || pg_catalog.pg_get_indexdef(ix.indexrelid)
        from pg_catalog.pg_index ix
       where ix.indrelid = any ({STRUCT_TABLES}) and ix.indexrelid::regclass::text <> 'ix_physical_card_card_variant'
      union all
      select 'pol:' || po.tablename || '.' || po.policyname || ':' || po.cmd || ':' || coalesce(po.qual, '')
        from pg_catalog.pg_policies po
       where po.schemaname = 'public' and po.tablename in ({STRUCT_NAMES})) t), ''))"""


def sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def body_md5(sql: str, name: str) -> str:
    m = re.search(rf"create function public\.{name}\(.*?\nas \$fn\$(.*?)\$fn\$;", sql, re.S)
    if not m:
        raise SystemExit(f"corpo de {name} não encontrado")
    return hashlib.md5(m.group(1).encode("utf-8")).hexdigest()


def build_pre() -> str:
    regs = " and ".join(f"to_regprocedure('{s}') is null" for s in PUBLIC_SIGS + INTERNAL_SIGS)
    tabs = " and ".join(f"to_regclass('public.{t}') is null" for t in TABLES)
    return f"""/*
5422 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci04a.py (não editar).
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o POST (nada existente muda).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada', {tabs}
    and to_regclass('public.ix_physical_card_card_variant') is null
    and {regs},
  'dependencias',
{DEPENDENCIES},
  'escala_condicao', (select string_agg(c.code || ':' || c.condition_order, ',' order by c.condition_order) from public.card_condition c)
    = 'M:1,NM:2,LP:3,MP:4,HP:5,DMG:6',
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'documentos_rede_publicados', (select count(*) from public.network_consent_document d where d.status = 'PUBLISHED'
                                   and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3,
{MD5_KEYS}
) as ci04a_pre;
"""


def build_post(sql: str) -> str:
    pub = ", ".join(f"to_regprocedure('{s}')" for s in PUBLIC_SIGS)
    internal = ", ".join(f"to_regprocedure('{s}')" for s in INTERNAL_SIGS)
    tabs = ", ".join(f"'public.{t}'::regclass" for t in TABLES)
    bodies = "\n    and ".join(
        f"(select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('{s}')) = '{body_md5(sql, s.split('(')[0].split('.')[1])}'"
        for s in PUBLIC_SIGS + ["public.network_opportunity_core(uuid, uuid, text[], text)",
                                "public.network_opportunity_hide_core(uuid, uuid, uuid)",
                                "public.network_eligible_participants()",
                                "public.network_opportunity_blocked(uuid, uuid)",
                                "public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean)"])
    return f"""/*
5422 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci04a.py (não editar).
Todo booleano do topo precisa ser true; as chaves *_md5 precisam ser iguais às do PRE (nada existente mudou).
'vazias': as quatro tabelas novas sem linhas (descoberta fechada; o harness desfaz tudo).
*/

select jsonb_build_object(
  'executor', current_user,
  'aplicada', (select count(*) from pg_catalog.pg_class c where c.oid in ({tabs})) = 4
    and to_regclass('public.ix_physical_card_card_variant') is not null
    and (select count(*) from pg_catalog.pg_proc q where q.oid in ({pub}, {internal})) = 13,
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                      where n.nspname = 'public' and p.proname in ({NEW_LIST})) = 13,
  'corpos_conferem', {bodies},
  'publicas_so_authenticated', (select count(*) from pg_catalog.pg_proc q
                                 where q.oid in ({pub})
                                   and q.prosecdef and q.proconfig @> array['search_path=""']
                                   and has_function_privilege('authenticated', q.oid, 'EXECUTE')
                                   and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 4,
  'internas_fechadas', (select count(*) from pg_catalog.pg_proc q
                         where q.oid in ({internal})
                           and not q.prosecdef and q.proconfig @> array['search_path=""']
                           and not has_function_privilege('authenticated', q.oid, 'EXECUTE')
                           and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 9,
  'tabelas_fechadas', (select count(*) from pg_catalog.pg_class c
                        where c.oid in ({tabs}) and c.relrowsecurity
                          and not has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
                          and not has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')) = 4
    and not exists (select 1 from pg_catalog.pg_policies p where p.schemaname = 'public' and p.tablename like 'network\\_opportunity\\_%'),
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'vazias', (select count(*) from public.network_opportunity_query) = 0
    and (select count(*) from public.network_opportunity_reveal) = 0
    and (select count(*) from public.network_opportunity_hidden) = 0
    and (select count(*) from public.network_opportunity_view) = 0,
{MD5_KEYS}
) as ci04a_post;
"""


def build_rollback() -> str:
    drops = "\n".join(f"drop function {s};" for s in PUBLIC_SIGS + INTERNAL_SIGS)
    tabs = "\n".join(f"drop table public.{t};" for t in reversed(TABLES))
    return f"""/*
ROLLBACK_5422 — desfaz a 5422 por inteiro. Gerado por build_ci04a.py (não editar). NÃO EXECUTADO.
Execução só com autorização, pelo executor (CI04A_ROLLBACK_MANIFEST.txt: POST → ROLLBACK → PRE).
Recusa se a descoberta estiver aberta. Com a descoberta fechada as quatro tabelas estão vazias (o POST exige);
nada existente é tocado: só os objetos criados pela 5422 (13 funções, 4 tabelas, 1 índice).
*/
begin;

set local lock_timeout = '5s';

do $rb$
begin
  if public.network_discovery_open() then
    raise exception 'ROLLBACK 5422: descoberta aberta — RECUSAR';
  end if;
  if to_regclass('public.network_opportunity_reveal') is null then
    raise exception 'ROLLBACK 5422: não aplicada';
  end if;
end
$rb$;

{drops}
{tabs}
drop index public.ix_physical_card_card_variant;

commit;
"""


def load_frame():
    if not FRAME_SRC.is_file():
        raise SystemExit(f"moldura ausente: {FRAME_SRC.name} (esperada em vendor/)")
    if sha256(FRAME_SRC) != FRAME_SHA256:
        raise SystemExit("moldura vendor/build_5905_run.py com sha256 divergente do fixado — RECUSAR")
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
         """  if to_regclass('public.trade_availability') is null
     or to_regclass('public.network_opportunity_reveal') is null
     or to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)') is null
     or to_regprocedure('public.get_my_wishlist_opportunities(uuid, text[])') is null then
    raise exception 'C2 T6: 5419 ou 5422 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta aberta ou WISHLIST_MATCHING publicado — RECUSAR';"""),
        ("-- @@T8 harness 5905 v1.2 (texto integral, byte a byte)", "-- @@T8 harness 5909 v1.0 (texto integral, byte a byte)"),
    ]
    swaps_bottom = [
        ("pg_temp.wh_5905_validate()", "pg_temp.wh_5909_validate()"),
        ("v_total = 36 and v_passes = 36", f"v_total = {EXPECTED} and v_passes = {EXPECTED}"),
        ("'C2AOK'", "'C4MOK'"),
        ("'C2ANO'", "'C4MNO'"),
        ("'MS_C2A '", "'MS_C4M '"),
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
Arquivo.....: 5909_RUN_ci04a_harness_rollback_MGMTAPI.sql — validação funcional da 5422 (harness 5909 v1.0)
Status......: GERADO por build_ci04a.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI04A_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5422 implantada.
Canal.......: mesma moldura do 5905/5906/5907: transação implícita única, trava de COMMIT, precheck (5422 presente,
              descoberta fechada, WISHLIST_MATCHING não publicado), harness integral e sentinela que SEMPRE aborta —
              SQLSTATE C4MOK (aprovado) ou C4MNO (reprovado). O executor registra "STOP: erro no passo 2" —
              comportamento PREVISTO; o resultado está no stderr.
Aprovação...: {EXPECTED} verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms.
Fonte.......: 5909 v1.0 sha256 {sha256(HARNESS)}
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


def manifest(path: Path, title: str, steps: list[tuple[Path, str]]) -> None:
    lines = [f"# {title} passo|arquivo|sha256|modo"]
    for i, (p, mode) in enumerate(steps, 1):
        lines.append(f"{i}|{REL}\\{p.name}|{sha256(p)}|{mode}")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


def main() -> None:
    sql = MIG.read_text(encoding="utf-8")
    harness = HARNESS.read_text(encoding="utf-8")
    if "\r" in sql or "\r" in harness:
        raise SystemExit("CRLF em arquivo executável")
    PRE.write_text(build_pre(), encoding="utf-8", newline="\n")
    POST.write_text(build_post(sql), encoding="utf-8", newline="\n")
    RB.write_text(build_rollback(), encoding="utf-8", newline="\n")
    RUN.write_text(build_run(harness), encoding="utf-8", newline="\n")
    manifest(MANIFEST, "CI-04a / 5422 — fundação das oportunidades (STD-005 §3, executor v1.4).",
             [(PRE, "gate"), (MIG, "write"), (POST, "gate")])
    manifest(H_MANIFEST, "CI-04a / harness 5909 — validação funcional (depois da 5422). Passo 2 termina SEMPRE em erro "
             "(sentinela): PASS = SQLSTATE C4MOK.", [(POST, "gate"), (RUN, "write")])
    manifest(H_AFTER, "CI-04a / harness 5909 — conferência posterior (POST de novo: tabelas vazias, invariantes).",
             [(POST, "gate")])
    manifest(RB_MANIFEST, "CI-04a / rollback da 5422 (só com autorização).", [(POST, "gate"), (RB, "write"), (PRE, "gate")])
    manifest(DIAG_MANIFEST, "CI-04a / diagnóstico de divergência dos gates (LOW-01), somente leitura, só após STOP por md5 de dados.",
             [(DIAG, "read")])
    for p in (MIG, PRE, POST, RB, HARNESS, RUN, DIAG, MANIFEST, H_MANIFEST, H_AFTER, RB_MANIFEST, DIAG_MANIFEST):
        print(f"{sha256(p)}  {p.name}")
    print(f"moldura de origem: {sha256(FRAME_SRC)}  {FRAME_SRC.name}")


if __name__ == "__main__":
    main()
