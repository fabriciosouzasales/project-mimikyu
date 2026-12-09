"""ME6-SPECIES-RECOVERY-02 — gera, a partir do mapeamento editorial congelado (TSV), todos os artefatos SQL do
pacote de recuperação de Primary Species da ME6 (Reinado Delta) e os manifestos do executor STD-005 v1.4.

Nada aqui é executado contra banco algum. Execução só com autorização expressa e específica da rodada.

Saídas (nesta pasta):
  ME6_PRE_readonly.sql                       gate  — pré-verificação de cobertura e integridade
  2278_resolve_primary_species_me6.sql       write — migration candidata (procedimento canônico 2254)
  ME6_POST_readonly.sql                      gate  — pós-verificação de cobertura e invariantes
  ROLLBACK_2278.sql                          write — rollback proporcional (só linhas da operação 2278)
  5908_validate_me6_species_HARNESS.sql      definições do harness (pg_temp), sem escrita real
  5908_RUN_me6_trial_rollback_MGMTAPI.sql    write — ensaio transacional (moldura + 5908 + 2278 + sentinela)
  ME6_IMPORT_DIAGNOSIS_readonly.sql          read  — diagnóstico da importação e cobertura por Set
  ME6_TRIAL_MANIFEST.txt                     PRE → RUN (ensaio; termina SEMPRE na sentinela)
  ME6_TRIAL_AFTER_MANIFEST.txt               PRE de novo (prova de que nada persistiu)
  ME6_APPLY_MANIFEST.txt                     PRE → 2278 → POST (rodada B futura; NÃO autorizada)
  ME6_ROLLBACK_MANIFEST.txt                  POST → ROLLBACK → PRE
  ME6_DIAGNOSIS_MANIFEST.txt                 diagnóstico (read)

Executar a partir desta pasta:  python build_me6.py
"""

from __future__ import annotations

import csv
import hashlib
import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
REL = r"database\proposals\2026-12-08-me6-primary-species"
TSV = HERE / "me6_primary_species_mapping.tsv"
TSV_SHA = "4b9388e5"  # prefixo conferido; o sha completo é recalculado e gravado na evidência
ADMIN = "fe316458-49dd-44e1-aac0-f4b7604ef8f2"  # mesmo administrador da 2254/6130
EXPECTED_POKEMON = 114
EXPECTED_TOTAL = 141
SENT_OK, SENT_NO = "C6EOK", "C6ENO"

PRE = HERE / "ME6_PRE_readonly.sql"
POST = HERE / "ME6_POST_readonly.sql"
MIG = HERE / "2278_resolve_primary_species_me6.sql"
RB = HERE / "ROLLBACK_2278.sql"
HARNESS = HERE / "5908_validate_me6_species_HARNESS.sql"
RUN = HERE / "5908_RUN_me6_trial_rollback_MGMTAPI.sql"
DIAG = HERE / "ME6_IMPORT_DIAGNOSIS_readonly.sql"
RBPRE = HERE / "ME6_ROLLBACK_PRE_readonly.sql"


def sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def norm(s: str) -> str:
    """Mesma normalização do gate G2 em SQL: minúsculas, sem espaço, ponto, dois-pontos, apóstrofos e hífen."""
    return re.sub(r"[\s.:'’-]", "", s.lower())


def load_plan() -> list[tuple[str, int, str]]:
    rows = list(csv.DictReader(TSV.open(encoding="utf-8"), delimiter="\t"))
    if len(rows) != EXPECTED_TOTAL:
        raise SystemExit(f"TSV com {len(rows)} linhas (esperado {EXPECTED_TOTAL})")
    plan = []
    for r in rows:
        if r["supertype"] == "Pokémon":
            if r["classification"] != "INEQUÍVOCA" or not r["national_dex"].isdigit():
                raise SystemExit(f"linha Pokémon não inequívoca: {r}")
            if r["source_card_id"] != "me6-" + r["collector_number"].lstrip("0"):
                raise SystemExit(f"source_card_id inconsistente: {r}")
            plan.append((r["collector_number"], int(r["national_dex"]), r["source_name_en"]))
        elif r["national_dex"]:
            raise SystemExit(f"não-Pokémon com espécie: {r}")
    if len(plan) != EXPECTED_POKEMON or len({p[0] for p in plan}) != EXPECTED_POKEMON:
        raise SystemExit("plano sem 114 números únicos")
    return sorted(plan)


PLAN = load_plan()

EQ_TSV = HERE / "me6_name_equivalences.tsv"
EQ_ALLOWED = {"023", "119"}  # aprovadas pelo proprietário em ME6-SPECIES-RECOVERY-04 (run-20261209T000246Z)


def load_equivalences() -> list[tuple[str, str, str, int]]:
    """Equivalências editoriais EXATAS de nome (catálogo pt-BR × fonte), por número de carta da ME6.

    Cada linha vale só para aquele número, aquele nome exato do catálogo, aquele nome exato da fonte e aquela
    espécie. Nenhuma normalização extra, nenhuma regra global de idioma."""
    rows = list(csv.DictReader(EQ_TSV.open(encoding="utf-8"), delimiter="\t"))
    plan = {n: (d, s) for n, d, s in PLAN}
    out = []
    for r in rows:
        n, cat, src, dex = r["collector_number"], r["catalog_name"], r["source_name"], int(r["national_dex"])
        if r["set_code"] != "ME6" or n not in EQ_ALLOWED or not r["justification"].strip():
            raise SystemExit(f"equivalência fora do escopo aprovado: {r}")
        if plan.get(n) != (dex, src):
            raise SystemExit(f"equivalência não confere com o plano congelado: {r}")
        if norm(cat) == norm(src):
            raise SystemExit(f"equivalência desnecessária: {r}")
        out.append((n, cat, src, dex))
    if {e[0] for e in out} != EQ_ALLOWED or len(out) != len(EQ_ALLOWED):
        raise SystemExit("equivalências diferentes das aprovadas (023 e 119)")
    return sorted(out)


EQ = load_equivalences()
EQ_SHA = hashlib.sha256(EQ_TSV.read_bytes()).hexdigest()
EQ_JSON = json.dumps([list(e) for e in EQ], ensure_ascii=False, separators=(",", ":"))
EQ_LIT = "'" + EQ_JSON.replace("'", "''") + "'"
N_EQ = len(EQ)
TSV_SHA_FULL = sha256(TSV)
if not TSV_SHA_FULL.startswith(TSV_SHA):
    raise SystemExit("TSV diferente do congelado")
PLAN_STR = ",".join(f"{n}:{d}" for n, d, _ in PLAN)
PLAN_MD5 = hashlib.md5(PLAN_STR.encode()).hexdigest()
PLAN_JSON = json.dumps([[n, d, s] for n, d, s in PLAN], ensure_ascii=False, separators=(",", ":"))
PLAN_LIT = "'" + PLAN_JSON.replace("'", "''") + "'"
SPECIALS = [p for p in PLAN if p[0] >= "104"]
BASE_BY_NAME = {norm(s): d for n, d, s in PLAN if n < "104"}
for n, d, s in SPECIALS:  # toda especial 104–141 tem carta-base de mesmo nome e mesma espécie
    if BASE_BY_NAME.get(norm(s)) != d:
        raise SystemExit(f"especial {n} {s} sem base coerente")
N_SPECIALS = len(SPECIALS)


def subst(t: str) -> str:
    return (t.replace("@@PLAN@@", PLAN_LIT).replace("@@PLAN_MD5@@", PLAN_MD5).replace("@@ADMIN@@", ADMIN)
             .replace("@@TSV_SHA@@", TSV_SHA_FULL).replace("@@N_SPECIALS@@", str(N_SPECIALS))
             .replace("@@EQ@@", EQ_LIT).replace("@@EQ_SHA@@", EQ_SHA).replace("@@N_EQ@@", str(N_EQ)))


NORM_SQL = "regexp_replace(lower({x}), '[[:space:].:''’-]', '', 'g')"
# Equivalência editorial exata: número, nome do catálogo, nome da fonte e espécie, todos iguais à linha aprovada.
EQ_MATCH = ("exists (select 1 from jsonb_array_elements({eq}) q where q->>0 = {num} and q->>1 = {cname} "
            "and q->>2 = {sname} and (q->>3)::int = {dex})")
ME6 = ("public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' "
       "join public.card_category cc on cc.id = c.category_id")
FUNCS = ("'get_my_pokedex_positions', 'get_my_pokedex_link_candidates', 'admin_resolve_card_primary_species', "
         "'resolve_card_primary_species_bulk', 'resolve_card_primary_species_for_catalog_import_job', "
         "'auto_assign_pokedex_position_species_match'")


def tbl_md5(table: str) -> str:
    return f"(select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from {table} x)"


# Chaves *_md5 comuns a PRE, POST e ao retrato do harness: o que NUNCA pode mudar com a 2278.
MD5_KEYS = [
    ("catalogo_me6_md5",
     f"(select md5(coalesce(string_agg(c.id::text || '/' || c.collector_number || '/' || c.name || '/' || cc.code || '/' "
     f"|| c.is_active::text, ',' order by c.id::text), '')) from {ME6})"),
    ("cps_fora_me6_md5",
     "(select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.card_primary_species x "
     "where not exists (select 1 from public.card c join public.card_set s on s.id = c.card_set_id "
     "where c.id = x.card_id and s.code = 'ME6'))"),
    ("exemplares_md5", tbl_md5("public.physical_card")),
    ("alocacoes_md5", tbl_md5("public.collection_allocation")),
    ("vinculos_pokedex_md5", tbl_md5("public.collection_pokedex_position_assignment")),
    ("bolsos_md5", tbl_md5("public.collection_layout_slot_assignment")),
    ("colecoes_md5", tbl_md5("public.collection")),
    ("locais_md5", tbl_md5("public.storage_container")),
    ("funcoes_md5",
     "(select md5(coalesce(string_agg(p.oid::regprocedure::text || '/' || md5(p.prosrc) || '/' || p.prosecdef::text || '/' "
     "|| coalesce(array_to_string(p.proconfig, ';'), ''), ',' order by p.oid::regprocedure::text), '')) "
     "from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace "
     f"where n.nspname = 'public' and p.proname in ({FUNCS}))"),
    ("gatilhos_md5",
     "(select md5(coalesce(string_agg(t.tgrelid::regclass::text || '/' || t.tgname || '/' || t.tgenabled::text || '/' "
     "|| t.tgfoid::regproc::text, ',' order by t.tgrelid::regclass::text, t.tgname), '')) from pg_catalog.pg_trigger t "
     "where not t.tgisinternal and t.tgrelid in ('public.card_primary_species'::regclass, "
     "'public.collection_allocation'::regclass, 'public.collection_pokedex_position_assignment'::regclass))"),
]
MD5_SQL = ",\n".join(f"  '{k}', {v}" for k, v in MD5_KEYS)

# ------------------------------------------------------------------------------------------------ PRE
PRE_SQL = subst(f"""/*
ME6-SPECIES-RECOVERY-02 — PRE, SOMENTE LEITURA (um SELECT, modo gate). GERADO por build_me6.py.
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o gate seguinte
(POST na aplicação; PRE de novo após o rollback): catálogo ME6, Primary Species fora da ME6, exemplares,
alocações, vínculos da Pokédex, bolsos, coleções, locais, funções 5204/5208/6114–6116/6119 e gatilhos.
'nomes_divergentes' lista número, nome no catálogo e nome da fonte quando o gate G2 reprovaria; as equivalências
editoriais exatas (me6_name_equivalences.tsv: só 023 e 119) não contam como divergência e precisam ser todas usadas.
*/
select jsonb_build_object(
  'executor', current_user,
  'me6_unico', (select count(*) from public.card_set s where s.code = 'ME6') = 1,
  'me6_pokemon_114', (select count(*) from {ME6} where c.is_active and cc.code = 'POKEMON') = {EXPECTED_POKEMON},
  'me6_cartas_ativas', (select count(*) from {ME6} where c.is_active),
  'regressao_precondicoes', (
    select jsonb_object_agg(t.num, jsonb_build_object(
             'livres', (select count(*) from public.physical_card pc join public.card_variant cv on cv.id = pc.card_variant_id
                         join ({ME6}) on c.id = cv.card_id
                         where c.is_active and c.collector_number = t.num
                           and not exists (select 1 from public.collection_allocation ca where ca.physical_card_id = pc.id)),
             'em_outra_colecao', (select count(*) from public.physical_card pc join public.card_variant cv on cv.id = pc.card_variant_id
                         join ({ME6}) on c.id = cv.card_id
                         join public.collection_allocation ca on ca.physical_card_id = pc.id
                         where c.is_active and c.collector_number = t.num),
             'pokedex_com_posicao', (select count(distinct col.id) from public.collection col
                         join public.collection_reference cr on cr.collection_id = col.id and cr.reference_kind = 'POKEDEX'
                         join public.collection_pokedex_reference cpr on cpr.collection_reference_id = cr.id
                         join public.pokedex_position pp on pp.pokedex_id = cpr.pokedex_id
                         join public.pokemon_species ps on ps.id = pp.species_id and ps.national_dex_number = t.dex
                         where col.lifecycle_status = 'ACTIVE' and col.mode = 'REFERENCE_BASED'
                           and exists (select 1 from public.inventory i join public.physical_card pc on pc.inventory_id = i.id
                                        join public.card_variant cv on cv.id = pc.card_variant_id
                                        join ({ME6}) on c.id = cv.card_id
                                        where i.owner_user_id = col.owner_user_id and c.collector_number = t.num))))
    from (values ('057', 31), ('063', 491)) as t(num, dex)),
  'plano_integro', m.linhas = {EXPECTED_POKEMON} and m.nums = {EXPECTED_POKEMON} and m.plano_md5 = '@@PLAN_MD5@@',
  'plano_cartas_unicas', m.cartas_ok = {EXPECTED_POKEMON},
  'plano_especies_existem', m.especies_ok = {EXPECTED_POKEMON},
  'nomes_conferem', jsonb_array_length(m.divergentes) = 0,
  'equivalencias_exatas', m.equivalencias = @@N_EQ@@ and jsonb_array_length(p.eq) = @@N_EQ@@,
  'nomes_divergentes', m.divergentes,
  'sem_pokemon_fora_do_plano', not exists (select 1 from {ME6} where c.is_active and cc.code = 'POKEMON'
                                  and not exists (select 1 from jsonb_array_elements(p.plan) e where e->>0 = c.collector_number)),
  'me6_sem_especie', not exists (select 1 from public.card_primary_species x join public.card c on c.id = x.card_id
                                   join public.card_set s on s.id = c.card_set_id where s.code = 'ME6'),
  'writer_presente', to_regprocedure('public.admin_resolve_card_primary_species(uuid, uuid, jsonb)') is not null,
  'leituras_pokedex_presentes',
    to_regprocedure('public.get_my_pokedex_link_candidates(uuid, uuid, text, text, integer, integer)') is not null
    and to_regprocedure('public.get_my_pokedex_positions(uuid, text, text, integer, integer)') is not null,
  'admin_presente', exists (select 1 from public.admin_user a where a.id = '@@ADMIN@@'::uuid),
{MD5_SQL}
) as me6_pre
from (select @@PLAN@@::jsonb as plan, @@EQ@@::jsonb as eq) p
cross join lateral (
  select count(*) as linhas,
         count(distinct e->>0) as nums,
         count(*) filter (where k.n = 1) as cartas_ok,
         count(ps.id) as especies_ok,
         coalesce(jsonb_agg(jsonb_build_array(e->>0, k.cname, e->>2) order by e->>0)
                    filter (where k.n = 1 and {NORM_SQL.format(x='k.cname')} <> {NORM_SQL.format(x="e->>2")}
                              and not {EQ_MATCH.format(eq='p.eq', num="e->>0", cname='k.cname', sname="e->>2", dex="(e->>1)::int")}),
                  '[]'::jsonb) as divergentes,
         count(*) filter (where k.n = 1 and {NORM_SQL.format(x='k.cname')} <> {NORM_SQL.format(x="e->>2")}
                            and {EQ_MATCH.format(eq='p.eq', num="e->>0", cname='k.cname', sname="e->>2", dex="(e->>1)::int")}) as equivalencias,
         md5(string_agg((e->>0) || ':' || (e->>1), ',' order by (e->>0) collate "C")) as plano_md5
  from jsonb_array_elements(p.plan) e
  left join lateral (select count(*) as n, min(c.name) as cname from {ME6}
                      where c.is_active and cc.code = 'POKEMON' and c.collector_number = e->>0) k on true
  left join public.pokemon_species ps on ps.national_dex_number = (e->>1)::int
) m;
""")

# ------------------------------------------------------------------------------------------------ POST
POST_SQL = subst(f"""/*
ME6-SPECIES-RECOVERY-02 — POST, SOMENTE LEITURA (um SELECT, modo gate). GERADO por build_me6.py.
Cobertura 114/114, só Pokémon com espécie, plano conferido por md5 (número:Pokédex nacional), evidência e
auditoria completas, casos de regressão nomeados e as mesmas chaves *_md5 do PRE (nada colateral mudou).
*/
select jsonb_build_object(
  'executor', current_user,
  'aplicada_114', r.op2278 = {EXPECTED_POKEMON},
  'cobertura_total', r.pokemon = {EXPECTED_POKEMON} and r.com_especie = {EXPECTED_POKEMON},
  'sem_especie_fora_de_pokemon', r.nao_pokemon_com_especie = 0,
  'plano_confere', r.plano_md5 = '@@PLAN_MD5@@',
  'evidencia_completa', r.evid_ok = {EXPECTED_POKEMON},
  'auditoria_114', (select count(distinct l.entity_id) from public.catalog_admin_action_log l
                      join public.card c on c.id = l.entity_id join public.card_set s on s.id = c.card_set_id and s.code = 'ME6'
                     where l.action = 'CARD_PRIMARY_SPECIES_RESOLVED' and l.entity_type = 'CARD_PRIMARY_SPECIES'
                       and l.metadata->'new_source_evidence'->>'operation' = '2278') = {EXPECTED_POKEMON},
  'nidoqueen_057_31', r.d057 = 31,
  'darkrai_063_491', r.d063 = 491,
  'heat_rotom_023_479', r.d023 = 479,
  'rotom_034_479', r.d034 = 479,
  'mega_rayquaza_084_138_141_384', r.d084 = 384 and r.d138 = 384 and r.d141 = 384,
  'nidoran_f_055_29', r.d055 = 29,
  'especiais_104_141', r.esp_ok = @@N_SPECIALS@@,
  'cobertura_me6', r.com_especie,
{MD5_SQL}
) as me6_post
from (select @@PLAN@@::jsonb as plan) p
cross join lateral (
  select count(*) filter (where cc.code = 'POKEMON' and c.is_active) as pokemon,
         count(x.card_id) filter (where cc.code = 'POKEMON' and c.is_active) as com_especie,
         count(x.card_id) filter (where cc.code <> 'POKEMON') as nao_pokemon_com_especie,
         count(x.card_id) filter (where x.source_evidence->>'operation' = '2278') as op2278,
         md5(string_agg(c.collector_number || ':' || ps.national_dex_number, ',' order by c.collector_number collate "C")
               filter (where x.card_id is not null)) as plano_md5,
         count(*) filter (where x.resolution_basis = 'EDITORIAL_RECONCILIATION'
                            and x.resolved_by_user_id = '@@ADMIN@@'::uuid
                            and x.source_evidence->>'source' = 'POKEMON_TCG_API'
                            and x.source_evidence->>'operation' = '2278'
                            and x.source_evidence->>'external_card_id' = 'me6-' || ltrim(c.collector_number, '0')
                            and x.source_evidence->'national_dex_numbers' = jsonb_build_array(ps.national_dex_number)
                            and x.source_evidence->>'mapping_sha256' = '@@TSV_SHA@@'
                            and x.source_evidence->>'source_name' = (select e->>2 from jsonb_array_elements(p.plan) e
                                                                      where e->>0 = c.collector_number)) as evid_ok,
         max(ps.national_dex_number) filter (where c.collector_number = '057') as d057,
         max(ps.national_dex_number) filter (where c.collector_number = '063') as d063,
         max(ps.national_dex_number) filter (where c.collector_number = '023') as d023,
         max(ps.national_dex_number) filter (where c.collector_number = '034') as d034,
         max(ps.national_dex_number) filter (where c.collector_number = '084') as d084,
         max(ps.national_dex_number) filter (where c.collector_number = '138') as d138,
         max(ps.national_dex_number) filter (where c.collector_number = '141') as d141,
         max(ps.national_dex_number) filter (where c.collector_number = '055') as d055,
         count(*) filter (where c.collector_number collate "C" >= '104' and x.card_id is not null
                            and exists (select 1 from jsonb_array_elements(p.plan) e
                                         where e->>0 = c.collector_number and (e->>1)::int = ps.national_dex_number)) as esp_ok
  from {ME6}
  left join public.card_primary_species x on x.card_id = c.id
  left join public.pokemon_species ps on ps.id = x.pokemon_species_id
  where c.is_active or x.card_id is not null
) r;
""")

# ------------------------------------------------------------------------------------------------ MIGRATION 2278
MIG_SQL = subst(f"""/*
===============================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 2278 - Primary Species das cartas Pokémon da ME6 (Reinado Delta)
Status......: CANDIDATA — NÃO EXECUTADA. GERADA por build_me6.py (não editar à mão).
              Execução só com autorização expressa e específica, pelo executor STD-005
              (ME6_APPLY_MANIFEST.txt: PRE → 2278 → POST). Ensaio: 5908 (sempre aborta).
Origem......: database/proposals/2026-12-08-me6-primary-species/README.md

Problema
  Os arquivos da TCGdex para Delta Reign não publicam dexId, então
  resolve_card_primary_species_for_catalog_import_job (6116/6128) contou as 114
  cartas Pokémon da ME6 como "unresolved" sem erro, e o chamador da importação
  ignora esse resultado. Sem Primary Species, nenhuma carta ME6 é candidata a
  vínculo nem conta como disponível na Pokédex (5204/5208).

Procedimento (canônico, o mesmo da 2254 ME5.5/ME5.5CC)
  Mapeamento editorial congelado me6_primary_species_mapping.tsv
  (sha256 @@TSV_SHA@@), fonte pokemontcg.io v2 cards?q=set.id:me6
  (nationalPokedexNumbers, um número por carta Pokémon), embutido abaixo.
  Gates antes de qualquer escrita:
    G0 plano íntegro (114 números únicos, md5 número:dex congelado) e Set ME6 único
    G1 cada número acha exatamente 1 carta ativa ME6, de categoria POKEMON, e a espécie existe
    G2 nome do catálogo = nome da fonte (normalizado); única exceção: equivalências
       editoriais EXATAS de me6_name_equivalences.tsv (sha256 @@EQ_SHA@@) — ME6 023 e
       119, "Rotom Calor ex" (catálogo pt-BR) = "Heat Rotom ex" (fonte), espécie 479 —
       presas a número, nome exato do catálogo, nome exato da fonte e espécie; todas
       precisam ser usadas (G2b)
    G3 nenhuma carta Pokémon ativa da ME6 fora do plano
    G4 nunca sobrescreve: espécie já gravada diferente do plano → STOP (lista)
  Gravação só pelo writer editorial admin_resolve_card_primary_species()
  (EDITORIAL_RECONCILIATION + catalog_admin_action_log), só onde não há linha.
  G5 pós-condição: 114/114 iguais ao plano e nenhuma carta não-Pokémon com espécie.
  Reaplicação: idempotente (linhas iguais contam como inalteradas; nada é gravado).
  Espera por trava: a função fixa lock_timeout = 2s (o mesmo valor do ensaio 5908
  homologado); trava não obtida → SQLSTATE 55P03, a transação inteira aborta, nada
  é gravado. Não reexecutar sem nova autorização (ver README §17).

Fora do escopo: exemplares, alocações, locais, coleções, vínculos/capturas da
  Pokédex, funções 5204/5208, cartas Treinador e Energia (sem espécie).
===============================================================================
*/
drop function if exists pg_temp.m2278_resolve();
create function pg_temp.m2278_resolve()
returns jsonb
language plpgsql
set search_path = ''
set lock_timeout = '2s'
as $f$
#variable_conflict error
declare
  c_plan     constant jsonb := @@PLAN@@;
  c_admin    constant uuid  := '@@ADMIN@@';
  c_plan_md5 constant text  := '@@PLAN_MD5@@';
  c_tsv_sha  constant text  := '@@TSV_SHA@@';
  c_eq       constant jsonb := @@EQ@@;
  c_eq_sha   constant text  := '@@EQ_SHA@@';
  v_n        integer;
  v_list     text;
  v_written  integer := 0;
  v_same     integer := 0;
  r          record;
begin
  if auth.uid() is distinct from c_admin or not public.is_admin() then
    raise exception 'M2278_NOT_ADMIN';
  end if;

  -- G0: plano íntegro e Set único
  if (select count(*) from jsonb_array_elements(c_plan)) <> {EXPECTED_POKEMON}
     or (select count(distinct e->>0) from jsonb_array_elements(c_plan) e) <> {EXPECTED_POKEMON}
     or (select md5(string_agg((e->>0) || ':' || (e->>1), ',' order by (e->>0) collate "C"))
           from jsonb_array_elements(c_plan) e) <> c_plan_md5 then
    raise exception 'G0_PLANO_ADULTERADO';
  end if;
  if jsonb_array_length(c_eq) <> @@N_EQ@@ then
    raise exception 'G0_EQUIVALENCIAS_ADULTERADAS';
  end if;
  if (select count(*) from public.card_set s where s.code = 'ME6') <> 1 then
    raise exception 'G0_SET_ME6_NAO_UNICO';
  end if;

  drop table if exists pg_temp.m2278_plan;
  create temp table m2278_plan on commit drop as
  select e->>0 as num, (e->>1)::int as dex, e->>2 as sname, 'me6-' || ltrim(e->>0, '0') as ext,
         k.n, k.card_id, k.cat, k.cname, ps.id as species_id
  from jsonb_array_elements(c_plan) e
  left join lateral (
    select count(*)::int as n, (array_agg(c.id))[1] as card_id, min(cc.code) as cat, min(c.name) as cname
    from {ME6}
    where c.is_active and c.collector_number = e->>0
  ) k on true
  left join public.pokemon_species ps on ps.national_dex_number = (e->>1)::int;

  -- G1: carta única, categoria POKEMON, espécie existente
  select string_agg(p.num || ' (' || coalesce(p.n, 0) || ' cartas, ' || coalesce(p.cat, '-') || ', dex '
                    || p.dex || case when p.species_id is null then ' inexistente' else '' end || ')', '; ' order by p.num)
    into v_list
  from pg_temp.m2278_plan p
  where p.n <> 1 or p.cat is distinct from 'POKEMON' or p.species_id is null;
  if v_list is not null then
    raise exception 'G1_CARTA_CATEGORIA_OU_ESPECIE: %', v_list;
  end if;

  -- G2: nome do catálogo = nome da fonte (normalizado); exceção só por equivalência editorial exata
  select string_agg(p.num || ' ' || p.cname || ' <> ' || p.sname, '; ' order by p.num) into v_list
  from pg_temp.m2278_plan p
  where {NORM_SQL.format(x='p.cname')} <> {NORM_SQL.format(x='p.sname')}
    and not {EQ_MATCH.format(eq='c_eq', num='p.num', cname='p.cname', sname='p.sname', dex='p.dex')};
  if v_list is not null then
    raise exception 'G2_NOME_DIVERGENTE: %', v_list;
  end if;
  -- G2b: toda equivalência aprovada precisa ter sido usada (nenhuma sobra solta)
  select count(*) into v_n
  from pg_temp.m2278_plan p
  where {NORM_SQL.format(x='p.cname')} <> {NORM_SQL.format(x='p.sname')}
    and {EQ_MATCH.format(eq='c_eq', num='p.num', cname='p.cname', sname='p.sname', dex='p.dex')};
  if v_n <> jsonb_array_length(c_eq) then
    raise exception 'G2_EQUIVALENCIA_NAO_APLICADA: % de %', v_n, jsonb_array_length(c_eq);
  end if;

  -- G3: nenhuma carta Pokémon ativa da ME6 fora do plano
  select string_agg(c.collector_number, ', ' order by c.collector_number) into v_list
  from {ME6}
  where c.is_active and cc.code = 'POKEMON'
    and not exists (select 1 from pg_temp.m2278_plan p where p.card_id = c.id);
  if v_list is not null then
    raise exception 'G3_POKEMON_FORA_DO_PLANO: %', v_list;
  end if;

  -- G4: nunca sobrescrever. Trava a tabela contra inserção concorrente entre G4 e a escrita
  -- (o writer faria UPDATE/CORRECTED se outra sessão inserisse no meio); diferente do plano → STOP.
  lock table public.card_primary_species in share row exclusive mode;
  select string_agg(p.num || ' tem dex ' || ps.national_dex_number || ', plano ' || p.dex, '; ' order by p.num) into v_list
  from pg_temp.m2278_plan p
  join public.card_primary_species x on x.card_id = p.card_id
  join public.pokemon_species ps on ps.id = x.pokemon_species_id
  where x.pokemon_species_id <> p.species_id;
  if v_list is not null then
    raise exception 'G4_DIVERGENCIA: %', v_list;
  end if;

  for r in
    select p.*, (x.card_id is not null) as ja_existe
    from pg_temp.m2278_plan p
    left join public.card_primary_species x on x.card_id = p.card_id
    order by p.num
  loop
    if r.ja_existe then
      v_same := v_same + 1;
    else
      perform public.admin_resolve_card_primary_species(r.card_id, r.species_id, jsonb_build_object(
        'source', 'POKEMON_TCG_API',
        'external_card_id', r.ext,
        'national_dex_numbers', jsonb_build_array(r.dex),
        'source_name', r.sname,
        'evidence', 'pokemontcg.io v2 cards?q=set.id:me6 nationalPokedexNumbers; TCGdex Delta Reign sem dexId',
        'mapping_sha256', c_tsv_sha,
        'operation', '2278',
        'observed_at', '2026-12-08')
        || case when {NORM_SQL.format(x='r.cname')} <> {NORM_SQL.format(x='r.sname')}
                then jsonb_build_object('catalog_name', r.cname, 'name_equivalence_sha256', c_eq_sha)
                else '{{}}'::jsonb end);
      v_written := v_written + 1;
    end if;
  end loop;

  -- G5: pós-condição
  select count(*) into v_n
  from pg_temp.m2278_plan p
  join public.card_primary_species x on x.card_id = p.card_id and x.pokemon_species_id = p.species_id;
  if v_n <> {EXPECTED_POKEMON} then
    raise exception 'G5_COBERTURA_INCOMPLETA: %', v_n;
  end if;
  if exists (select 1 from public.card_primary_species x join ({ME6}) on c.id = x.card_id where cc.code <> 'POKEMON') then
    raise exception 'G5_ESPECIE_FORA_DE_POKEMON';
  end if;

  return jsonb_build_object('planejadas', {EXPECTED_POKEMON}, 'gravadas', v_written, 'inalteradas', v_same);
end;
$f$;

do $p$
declare
  v_apply constant boolean := true;
  v_res   jsonb;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', '@@ADMIN@@', 'role', 'authenticated')::text, true);
  if not public.is_admin() then
    raise exception 'NOT_ADMIN';
  end if;
  v_res := pg_temp.m2278_resolve();
  if (v_res->>'gravadas')::int + (v_res->>'inalteradas')::int <> {EXPECTED_POKEMON} then
    raise exception 'M2278_CONTAGEM: %', v_res;
  end if;
  if not v_apply then
    raise exception 'DRYRUN_OK %', v_res;
  end if;
  raise notice 'APPLY_OK %', v_res;
end;
$p$;
""")

# ------------------------------------------------------------------------------------------------ ROLLBACK PRE
RBPRE_SQL = subst(f"""/*
ME6-SPECIES-RECOVERY-02 — gate próprio do rollback, SOMENTE LEITURA (um SELECT, modo gate). GERADO por build_me6.py.
Independe do POST completo: só exige que a ME6 tenha exatamente as 114 linhas da operação 2278 e nenhuma outra.
As chaves *_md5 são as mesmas do PRE, que roda depois do rollback (nada colateral pode mudar).
*/
select jsonb_build_object(
  'executor', current_user,
  'me6_so_operacao_2278', (select count(*) filter (where x.source_evidence->>'operation' = '2278') = {EXPECTED_POKEMON}
                                   and count(*) = {EXPECTED_POKEMON}
                              from public.card_primary_species x join ({ME6}) on c.id = x.card_id),
{MD5_SQL}
) as me6_rollback_pre;
""")

# ------------------------------------------------------------------------------------------------ ROLLBACK
RB_SQL = subst(f"""/*
ROLLBACK_2278 — desfaz SOMENTE as Primary Species gravadas pela operação 2278 na ME6. GERADO por build_me6.py.
NÃO EXECUTADO. Execução só com autorização expressa, pelo executor (ME6_ROLLBACK_MANIFEST.txt: POST → ROLLBACK → PRE).
Recusa (STOP, nada removido) se:
  - a ME6 não tiver exatamente 114 linhas, todas da operação 2278 e ainda iguais à evidência gravada
    (correção editorial posterior exige decisão, não rollback cego);
  - existir vínculo da Pokédex em exemplar ME6 criado depois da 2278 (dependeria da espécie).
Não toca exemplares, alocações, coleções, locais, vínculos ou catálogo. O registro de auditoria da 2278 em
catalog_admin_action_log permanece (histórico; não há ação de remoção homologada) — a prova do rollback é o
registro do executor e o PRE posterior (me6_sem_especie = true, chaves *_md5 iguais às do POST).
*/
do $r$
declare
  v_ok    integer;
  v_total integer;
  v_t0    timestamptz;
  v_dep   integer;
  v_del   integer;
begin
  select count(*) filter (where x.source_evidence->>'operation' = '2278'
                            and x.resolution_basis = 'EDITORIAL_RECONCILIATION'
                            and x.source_evidence->'national_dex_numbers' = jsonb_build_array(ps.national_dex_number)),
         count(*),
         min(x.created_at)
    into v_ok, v_total, v_t0
  from public.card_primary_species x
  join ({ME6}) on c.id = x.card_id
  join public.pokemon_species ps on ps.id = x.pokemon_species_id;
  if v_ok <> {EXPECTED_POKEMON} or v_total <> {EXPECTED_POKEMON} then
    raise exception 'RB_ESTADO_INESPERADO: % linhas 2278 íntegras de % na ME6', v_ok, v_total;
  end if;

  select count(*) into v_dep
  from public.collection_pokedex_position_assignment a
  join public.collection_allocation ca on ca.id = a.collection_allocation_id
  join public.physical_card pc on pc.id = ca.physical_card_id
  join public.card_variant cv on cv.id = pc.card_variant_id
  join ({ME6}) on c.id = cv.card_id
  where a.assigned_at >= v_t0;
  if v_dep > 0 then
    raise exception 'RB_VINCULOS_DEPENDENTES: % vínculo(s) da Pokédex com cartas ME6 após a 2278', v_dep;
  end if;

  delete from public.card_primary_species x
  using public.card c, public.card_set s
  where c.id = x.card_id and s.id = c.card_set_id and s.code = 'ME6'
    and x.source_evidence->>'operation' = '2278';
  get diagnostics v_del = row_count;
  if v_del <> {EXPECTED_POKEMON} then
    raise exception 'RB_REMOCAO_PARCIAL: %', v_del;
  end if;
  raise notice 'ROLLBACK_2278_OK %', v_del;
end;
$r$;
""")

# ------------------------------------------------------------------------------------------------ HARNESS 5908
SNAP_KEYS = ",\n    ".join(f"'{k}', {v}" for k, v in MD5_KEYS)
CHECK_IDS = ["P.1", "A.1", "A.2", "A.3", "A.4", "A.5", "A.6", "A.7", "B.1", "B.2", "B.3", "B.4", "B.5", "B.6", "B.7",
             "R.1", "R.2", "R.3", "R.4", "R.5", "R.6", "C.1", "C.2", "C.3", "C.4", "C.5", "C.6", "C.7"]
EXPECTED_CHECKS = len(CHECK_IDS)

HARNESS_SQL = subst(f"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5908_validate_me6_species_HARNESS.sql — ensaio da 2278 (Primary Species ME6)
Status......: GERADO por build_me6.py. NÃO EXECUTADO. Só DEFINIÇÕES em pg_temp (tabela de evidência e
              funções); roda dentro da moldura 5908_RUN (transação única que SEMPRE aborta).
Verificações ({EXPECTED_CHECKS}):
  P.1  retrato anterior: ME6 com 0 Primary Species
  A.1  exatamente 114 associações da operação 2278          A.2  cobertura 100% das Pokémon ativas
  A.3  nenhuma Treinador/Energia com espécie                 A.4  plano conferido (md5 número:dex)
  A.5  evidência de fonte completa em cada linha             A.6  auditoria: 114 registros nesta transação
  A.7  equivalência de nome só em 023 e 119 (catalog_name = "Rotom Calor ex", espécie 479)
  B.1  Primary Species de outros Sets intactas               B.2  exemplares intactos
  B.3  alocações intactas                                    B.4  vínculos da Pokédex intactos
  B.5  bolsos, coleções e locais intactos                    B.6  catálogo ME6 intacto
  B.7  funções 5204/5208/6114–6116/6119 e gatilhos intactos
  R.1  Nidoqueen 057 → #0031: cópia livre vira candidata (5208) e disponível (5204); a da coleção ME6 não
  R.2  Darkrai 063 → #0491: idem
  R.3  Heat Rotom ex 023/119 e Rotom 034 → #0479; Mega Rayquaza ex 084/138/141 → #0384; Nidoran♀ 055 → #0029
  R.4  especiais 104–141: @@N_SPECIALS@@ cartas, mesma espécie da carta-base de mesmo nome
  R.5  formas (023, 034, 084, 055): nenhuma cópia fora da regra vira candidata
  R.6  as leituras não escreveram nada (retrato igual; gatilho 6119 não disparou)
  C.1  reaplicação idempotente (0 gravadas, 114 inalteradas, sem auditoria nova)
  C.2  divergência: espécie existente diferente do plano → G4_DIVERGENCIA, nada gravado
  C.3  estado parcial: falta 1 linha → grava só ela (com auditoria)
  C.4  carta não-Pokémon da ME6 recusa espécie
  C.5  não-administrador recusado (M2278_NOT_ADMIN)
  C.6  sub-ensaios C.* não deixaram resíduo
  C.7  gate de nomes continua bloqueando (renomeações só em sub-blocos desfeitos, 1 linha cada):
       057 e 034 como "Rotom Calor ex", 023 como "Rotom Calor ex X", 119 como "Rotom Calor EX"
       → G2_NOME_DIVERGENTE da própria carta; 023 de volta a "Heat Rotom ex" → G2_EQUIVALENCIA_NAO_APLICADA
Dados reais: só LIDOS (exemplares do dono descobertos dinamicamente); escrita apenas da própria 2278,
desfeita pela sentinela. Nenhum UUID de usuário sai na mensagem da sentinela.
================================================================
*/
create temp table wh5908_ev (seq integer, check_id text, status text, detail text) on commit drop;

create function pg_temp.wh_5908_add(p_id text, p_ok boolean, p_detail text)
returns void
language sql
as $a$
  insert into pg_temp.wh5908_ev (seq, check_id, status, detail)
  select coalesce(max(e.seq), 0) + 1, p_id, case when coalesce(p_ok, false) then 'PASS' else 'FAIL' end,
         left(coalesce(p_detail, ''), 400)
  from pg_temp.wh5908_ev e;
$a$;

create function pg_temp.wh_5908_snap()
returns jsonb
language sql
as $s$
  select jsonb_build_object(
    'cps_me6', (select count(*) from public.card_primary_species x join public.card c on c.id = x.card_id
                  join public.card_set s on s.id = c.card_set_id where s.code = 'ME6'),
    'cps_me6_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.card_primary_species x
                      join public.card c on c.id = x.card_id join public.card_set s on s.id = c.card_set_id where s.code = 'ME6'),
    'audit_me6', (select count(*) from public.catalog_admin_action_log l join public.card c on c.id = l.entity_id
                    join public.card_set s on s.id = c.card_set_id where s.code = 'ME6' and l.entity_type = 'CARD_PRIMARY_SPECIES'),
    {SNAP_KEYS});
$s$;

-- Exemplares de UMA carta ME6 no acervo de cada dono que tem Pokédex ativa: o que a 5208 devolve (só desta carta),
-- o que a regra manda devolver (livres ou nesta coleção sem vínculo), livres, em outra coleção, e a 5204 da posição.
create function pg_temp.wh_5908_probe(p_dex integer, p_num text)
returns jsonb
language plpgsql
as $q$
#variable_conflict use_column
declare
  v_species uuid;
  v_card    uuid;
  r         record;
  v_pos     record;
  v_out     jsonb := '[]'::jsonb;
  v_all     uuid[];
  v_exp     jsonb;
  v_free    jsonb;
  v_else    jsonb;
  v_ret     uuid[];
  v_page    uuid[];
  v_cnt     integer;
  v_off     integer;
  v_npos    integer;
  v_avail   integer;
  v_elsew   integer;
  v_state   text;
begin
  select ps.id into v_species from public.pokemon_species ps where ps.national_dex_number = p_dex;
  select c.id into v_card from public.card c join public.card_set s on s.id = c.card_set_id
   where s.code = 'ME6' and c.is_active and c.collector_number = p_num;
  if v_species is null or v_card is null then
    return jsonb_build_object('erro', 'carta ou espécie ausente');
  end if;

  for r in
    select distinct col.id as coll_id, i.owner_user_id as owner_id, i.id as inv_id, cpr.pokedex_id as dex_id
    from public.physical_card pc
    join public.card_variant cv on cv.id = pc.card_variant_id
    join public.inventory i on i.id = pc.inventory_id
    join public.collection col on col.owner_user_id = i.owner_user_id and col.lifecycle_status = 'ACTIVE'
                              and col.mode = 'REFERENCE_BASED' and col.completion_policy = 'REFERENCE_POSITION'
    join public.collection_reference cr on cr.collection_id = col.id and cr.reference_kind = 'POKEDEX'
    join public.collection_pokedex_reference cpr on cpr.collection_reference_id = cr.id
    where cv.card_id = v_card
    order by 1
  loop
    select coalesce(array_agg(pc.id), '{{}}'),
           coalesce(jsonb_agg(pc.id order by pc.id) filter (where ca.id is null
                      or (ca.collection_id = r.coll_id and a.collection_allocation_id is null)), '[]'::jsonb),
           coalesce(jsonb_agg(pc.id order by pc.id) filter (where ca.id is null), '[]'::jsonb),
           coalesce(jsonb_agg(pc.id order by pc.id) filter (where ca.id is not null
                      and not (ca.collection_id = r.coll_id and a.collection_allocation_id is null)), '[]'::jsonb)
      into v_all, v_exp, v_free, v_else
    from public.physical_card pc
    join public.card_variant cv on cv.id = pc.card_variant_id
    left join public.collection_allocation ca on ca.physical_card_id = pc.id
    left join public.collection_pokedex_position_assignment a on a.collection_allocation_id = ca.id
    where pc.inventory_id = r.inv_id and cv.card_id = v_card;

    perform set_config('request.jwt.claims',
      json_build_object('sub', r.owner_id, 'role', 'authenticated')::text, true);
    v_ret := '{{}}';
    v_npos := 0;
    v_avail := null; v_elsew := null; v_state := null;
    for v_pos in
      select pp.id from public.pokedex_position pp where pp.pokedex_id = r.dex_id and pp.species_id = v_species
    loop
      v_npos := v_npos + 1;
      v_off := 0;
      loop
        select coalesce(array_agg(x.physical_card_id), '{{}}'), count(*)
          into v_page, v_cnt
        from public.get_my_pokedex_link_candidates(r.coll_id, v_pos.id, 'SPECIES', null, 100, v_off) x;
        v_ret := v_ret || array(select u from unnest(v_page) u where u = any(v_all));
        exit when v_cnt < 100 or v_off >= 10000;
        v_off := v_off + 100;
      end loop;
    end loop;

    v_off := 0;
    loop
      select q.copies_available, q.copies_elsewhere, q.acervo_state
        into v_avail, v_elsew, v_state
      from public.get_my_pokedex_positions(r.coll_id, 'ALL', null, 500, v_off) q
      where q.species_id = v_species
      limit 1;
      exit when found or v_off >= 1000;
      v_off := v_off + 500;
    end loop;

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'c', r.coll_id,
      'npos', v_npos,
      'returned', coalesce((select jsonb_agg(distinct u order by u) from unnest(v_ret) u), '[]'::jsonb),
      'expected', v_exp, 'free', v_free, 'elsewhere', v_else,
      'available', v_avail, 'elsewhere_count', v_elsew, 'state', v_state));
  end loop;
  return v_out;
end;
$q$;

-- Avaliação de um caso: antes, nenhuma cópia ME6 candidata; depois, candidatas só dentro da regra; no modo
-- estrito, existe Pokédex que devolve exatamente as esperadas (com ≥ 1 livre), existe cópia em outra coleção
-- (que nunca aparece) e a 5204 subiu copies_available exatamente pelo número de cópias livres.
create function pg_temp.wh_5908_eval(p_before jsonb, p_after jsonb, p_strict boolean)
returns text
language plpgsql
as $e$
declare
  e          jsonb;
  b          jsonb;
  v_hit      boolean := false;
  v_else     boolean := false;
  v_avail_ok boolean := false;
begin
  if jsonb_typeof(p_before) is distinct from 'array' or jsonb_typeof(p_after) is distinct from 'array' then
    return 'FAIL probe inválido';
  end if;
  for e in select x.value from jsonb_array_elements(p_before) x loop
    if e->'returned' <> '[]'::jsonb then
      return 'FAIL antes: cópia ME6 já era candidata';
    end if;
  end loop;
  for e in select x.value from jsonb_array_elements(p_after) x loop
    if exists (select 1 from jsonb_array_elements(e->'returned') u where not (e->'expected') @> jsonb_build_array(u.value)) then
      return 'FAIL depois: candidata fora da regra';
    end if;
    if exists (select 1 from jsonb_array_elements(e->'returned') u where (e->'elsewhere') @> jsonb_build_array(u.value)) then
      return 'FAIL depois: cópia de outra coleção virou candidata';
    end if;
    if e->'returned' = e->'expected' and jsonb_array_length(e->'free') >= 1 then
      v_hit := true;
    end if;
    if jsonb_array_length(e->'elsewhere') >= 1 then
      v_else := true;
    end if;
    select x.value into b from jsonb_array_elements(p_before) x where x.value->>'c' = e->>'c';
    if jsonb_array_length(e->'free') >= 1
       and (e->>'available')::int - coalesce((b->>'available')::int, 0) = jsonb_array_length(e->'free') then
      v_avail_ok := true;
    end if;
  end loop;
  if p_strict and not v_hit then
    return 'FAIL nenhuma Pokédex devolve exatamente as cópias esperadas (com livre)';
  end if;
  if p_strict and not v_else then
    return 'FAIL pré-condição: nenhuma cópia em outra coleção para provar a exclusão';
  end if;
  if p_strict and not v_avail_ok then
    return 'FAIL 5204: copies_available não subiu exatamente pelas cópias livres';
  end if;
  return 'PASS ' || jsonb_array_length(p_after) || ' Pokédex conferida(s)';
end;
$e$;

create function pg_temp.wh_5908_validate()
returns table (seq integer, check_id text, status text, detail text)
language plpgsql
as $v$
#variable_conflict use_column
declare
  c_admin constant uuid := '@@ADMIN@@';
  b       jsonb;
  a       jsonb;
  v_pb    jsonb;
  v_pa    jsonb;
  v_res   jsonb;
  v_n     integer;
  v_m     integer;
  v_txt   text;
  v_err   text;
  v_e1    text;
  v_e2    text;
  v_card  uuid;
  v_tr    uuid;
  v_sp    uuid;
begin
  select m.v into b from pg_temp.c6_meta m where m.k = 'antes';
  select m.v into v_pb from pg_temp.c6_meta m where m.k = 'probe_antes';
  a := pg_temp.wh_5908_snap();

  perform pg_temp.wh_5908_add('P.1', (b->>'cps_me6')::int = 0 and v_pb is not null,
    'ME6 com Primary Species antes: ' || coalesce(b->>'cps_me6', 'nulo'));

  -- A: efeito exato
  select count(*) into v_n from public.card_primary_species x join ({ME6}) on c.id = x.card_id
   where x.source_evidence->>'operation' = '2278';
  perform pg_temp.wh_5908_add('A.1', v_n = {EXPECTED_POKEMON} and (a->>'cps_me6')::int = {EXPECTED_POKEMON},
    'operação 2278: ' || v_n || '; total ME6: ' || (a->>'cps_me6'));

  select count(*) into v_n from {ME6}
   where c.is_active and cc.code = 'POKEMON'
     and not exists (select 1 from public.card_primary_species x where x.card_id = c.id);
  perform pg_temp.wh_5908_add('A.2', v_n = 0, 'Pokémon ativas sem espécie: ' || v_n);

  select count(*) into v_n from public.card_primary_species x join ({ME6}) on c.id = x.card_id where cc.code <> 'POKEMON';
  perform pg_temp.wh_5908_add('A.3', v_n = 0, 'não-Pokémon com espécie: ' || v_n);

  select md5(string_agg(c.collector_number || ':' || ps.national_dex_number, ',' order by c.collector_number collate "C"))
    into v_txt
  from public.card_primary_species x join ({ME6}) on c.id = x.card_id
  join public.pokemon_species ps on ps.id = x.pokemon_species_id;
  perform pg_temp.wh_5908_add('A.4', v_txt = '@@PLAN_MD5@@', 'md5 número:dex ' || coalesce(v_txt, 'nulo'));

  select count(*) into v_n
  from public.card_primary_species x join ({ME6}) on c.id = x.card_id
  join public.pokemon_species ps on ps.id = x.pokemon_species_id
  where x.resolution_basis = 'EDITORIAL_RECONCILIATION'
    and x.resolved_by_user_id = c_admin
    and x.source_evidence->>'source' = 'POKEMON_TCG_API'
    and x.source_evidence->>'operation' = '2278'
    and x.source_evidence->>'external_card_id' = 'me6-' || ltrim(c.collector_number, '0')
    and x.source_evidence->'national_dex_numbers' = jsonb_build_array(ps.national_dex_number)
    and x.source_evidence->>'mapping_sha256' = '@@TSV_SHA@@'
    and x.source_evidence->>'source_name' = (select p.sname from pg_temp.m2278_plan p where p.card_id = c.id);
  perform pg_temp.wh_5908_add('A.5', v_n = {EXPECTED_POKEMON}, 'linhas com evidência completa: ' || v_n);

  select count(*) into v_n
  from public.catalog_admin_action_log l
  join public.card_primary_species x on x.card_id = l.entity_id
  join ({ME6}) on c.id = l.entity_id
  where l.created_at = now()
    and l.action = 'CARD_PRIMARY_SPECIES_RESOLVED' and l.entity_type = 'CARD_PRIMARY_SPECIES'
    and l.actor_id = c_admin
    and l.metadata->>'old_pokemon_species_id' is null
    and l.metadata->>'new_pokemon_species_id' = x.pokemon_species_id::text
    and l.metadata->'new_source_evidence'->>'operation' = '2278';
  perform pg_temp.wh_5908_add('A.6', v_n = {EXPECTED_POKEMON} and (a->>'audit_me6')::int - (b->>'audit_me6')::int = {EXPECTED_POKEMON},
    'auditoria nesta transação: ' || v_n || '; delta: ' || ((a->>'audit_me6')::int - (b->>'audit_me6')::int));

  select string_agg(c.collector_number || '=' || coalesce(x.source_evidence->>'catalog_name', '?') || '/' || ps.national_dex_number
                    || '/' || coalesce(x.source_evidence->>'name_equivalence_sha256', '?')
                    || '/' || coalesce(x.source_evidence->>'source_name', '?'), ' ' order by c.collector_number)
    into v_txt
  from public.card_primary_species x join ({ME6}) on c.id = x.card_id
  join public.pokemon_species ps on ps.id = x.pokemon_species_id
  where x.source_evidence ? 'catalog_name' or x.source_evidence ? 'name_equivalence_sha256';
  perform pg_temp.wh_5908_add('A.7', v_txt = '023=Rotom Calor ex/479/@@EQ_SHA@@/Heat Rotom ex 119=Rotom Calor ex/479/@@EQ_SHA@@/Heat Rotom ex',
    left(coalesce(v_txt, 'nulo'), 120));

  -- B: nada colateral
  perform pg_temp.wh_5908_add('B.1', a->>'cps_fora_me6_md5' = b->>'cps_fora_me6_md5', 'Primary Species de outros Sets');
  perform pg_temp.wh_5908_add('B.2', a->>'exemplares_md5' = b->>'exemplares_md5', 'physical_card');
  perform pg_temp.wh_5908_add('B.3', a->>'alocacoes_md5' = b->>'alocacoes_md5', 'collection_allocation');
  perform pg_temp.wh_5908_add('B.4', a->>'vinculos_pokedex_md5' = b->>'vinculos_pokedex_md5', 'collection_pokedex_position_assignment');
  perform pg_temp.wh_5908_add('B.5', a->>'bolsos_md5' = b->>'bolsos_md5' and a->>'colecoes_md5' = b->>'colecoes_md5'
                                     and a->>'locais_md5' = b->>'locais_md5', 'bolsos, coleções, locais');
  perform pg_temp.wh_5908_add('B.6', a->>'catalogo_me6_md5' = b->>'catalogo_me6_md5', 'catálogo ME6');
  perform pg_temp.wh_5908_add('B.7', a->>'funcoes_md5' = b->>'funcoes_md5' and a->>'gatilhos_md5' = b->>'gatilhos_md5',
                              'funções e gatilhos');

  -- R: regressão (leituras reais como o dono; nada é escrito)
  v_pa := jsonb_build_object(
    '057', pg_temp.wh_5908_probe(31, '057'), '063', pg_temp.wh_5908_probe(491, '063'),
    '023', pg_temp.wh_5908_probe(479, '023'), '034', pg_temp.wh_5908_probe(479, '034'),
    '084', pg_temp.wh_5908_probe(384, '084'), '055', pg_temp.wh_5908_probe(29, '055'));
  v_e1 := pg_temp.wh_5908_eval(v_pb->'057', v_pa->'057', true);
  perform pg_temp.wh_5908_add('R.1', v_e1 like 'PASS%', 'Nidoqueen 057: ' || v_e1);
  v_e2 := pg_temp.wh_5908_eval(v_pb->'063', v_pa->'063', true);
  perform pg_temp.wh_5908_add('R.2', v_e2 like 'PASS%', 'Darkrai 063: ' || v_e2);

  select string_agg(c.collector_number || '=' || coalesce(ps.national_dex_number::text, 'nulo'), ' ' order by c.collector_number)
    into v_txt
  from {ME6}
  left join public.card_primary_species x on x.card_id = c.id
  left join public.pokemon_species ps on ps.id = x.pokemon_species_id
  where c.is_active and c.collector_number in ('023', '034', '055', '084', '119', '138', '141');
  perform pg_temp.wh_5908_add('R.3', v_txt = '023=479 034=479 055=29 084=384 119=479 138=384 141=384', coalesce(v_txt, 'nulo'));

  select count(*) into v_n
  from public.card_primary_species x join ({ME6}) on c.id = x.card_id
  join public.pokemon_species ps on ps.id = x.pokemon_species_id
  where c.collector_number collate "C" >= '104'
    and exists (select 1 from public.card_primary_species x2
                join public.card c2 on c2.id = x2.card_id and c2.card_set_id = c.card_set_id and c2.is_active
                where c2.collector_number collate "C" < '104'
                  and {NORM_SQL.format(x='c2.name')} = {NORM_SQL.format(x='c.name')}
                  and x2.pokemon_species_id = x.pokemon_species_id);
  perform pg_temp.wh_5908_add('R.4', v_n = @@N_SPECIALS@@, 'especiais com a espécie da carta-base: ' || v_n || '/@@N_SPECIALS@@');

  v_txt := pg_temp.wh_5908_eval(v_pb->'023', v_pa->'023', false) || ' | ' || pg_temp.wh_5908_eval(v_pb->'034', v_pa->'034', false)
           || ' | ' || pg_temp.wh_5908_eval(v_pb->'084', v_pa->'084', false) || ' | ' || pg_temp.wh_5908_eval(v_pb->'055', v_pa->'055', false);
  perform pg_temp.wh_5908_add('R.5', v_txt not like '%FAIL%', v_txt);

  perform pg_temp.wh_5908_add('R.6', pg_temp.wh_5908_snap() = a, 'retrato após as leituras igual ao pós-2278');

  -- C: reaplicação, divergência, estado parcial, categoria e autorização (sub-blocos sempre desfeitos)
  perform set_config('request.jwt.claims', json_build_object('sub', c_admin, 'role', 'authenticated')::text, true);

  v_err := null; v_res := null; v_txt := null; v_n := null;
  begin
    v_res := pg_temp.m2278_resolve();
    v_txt := pg_temp.wh_5908_snap()->>'cps_me6_md5';
    v_n := (pg_temp.wh_5908_snap()->>'audit_me6')::int;
    raise exception using errcode = 'C6RBK';
  exception
    when sqlstate 'C6RBK' then null;
    when others then v_err := sqlerrm;
  end;
  perform pg_temp.wh_5908_add('C.1', v_err is null and (v_res->>'gravadas')::int = 0
                                     and (v_res->>'inalteradas')::int = {EXPECTED_POKEMON}
                                     and v_txt = a->>'cps_me6_md5' and v_n = (a->>'audit_me6')::int,
    coalesce(v_err, v_res::text, 'nulo'));

  select c.id into v_card from {ME6} where c.is_active and c.collector_number = '057';
  v_err := null;
  begin
    update public.card_primary_species x
       set pokemon_species_id = (select ps.id from public.pokemon_species ps where ps.national_dex_number = 30)
     where x.card_id = v_card;
    perform pg_temp.m2278_resolve();
    raise exception using errcode = 'C6RBK';
  exception
    when sqlstate 'C6RBK' then v_err := 'SEM_EXCECAO';
    when others then v_err := sqlerrm;
  end;
  perform pg_temp.wh_5908_add('C.2', v_err like 'G4_DIVERGENCIA%', coalesce(v_err, 'nulo'));

  select c.id into v_card from {ME6} where c.is_active and c.collector_number = '063';
  v_err := null; v_res := null; v_n := null; v_m := null;
  begin
    delete from public.card_primary_species x where x.card_id = v_card;
    v_res := pg_temp.m2278_resolve();
    select ps.national_dex_number into v_n from public.card_primary_species x
      join public.pokemon_species ps on ps.id = x.pokemon_species_id where x.card_id = v_card;
    v_m := (pg_temp.wh_5908_snap()->>'audit_me6')::int;
    raise exception using errcode = 'C6RBK';
  exception
    when sqlstate 'C6RBK' then null;
    when others then v_err := sqlerrm;
  end;
  perform pg_temp.wh_5908_add('C.3', v_err is null and (v_res->>'gravadas')::int = 1
                                     and (v_res->>'inalteradas')::int = {EXPECTED_POKEMON - 1}
                                     and v_n = 491 and v_m = (a->>'audit_me6')::int + 1,
    coalesce(v_err, v_res::text || ' dex ' || coalesce(v_n::text, 'nulo'), 'nulo'));

  select c.id into v_tr from {ME6} where c.is_active and cc.code <> 'POKEMON' order by c.collector_number limit 1;
  select ps.id into v_sp from public.pokemon_species ps where ps.national_dex_number = 31;
  v_err := null;
  begin
    perform public.admin_resolve_card_primary_species(v_tr, v_sp, jsonb_build_object('operation', '5908'));
    raise exception using errcode = 'C6RBK';
  exception
    when sqlstate 'C6RBK' then v_err := 'SEM_EXCECAO';
    when others then v_err := sqlerrm;
  end;
  perform pg_temp.wh_5908_add('C.4', v_tr is not null and v_err like 'ADMIN_RESOLVE_CARD_PRIMARY_SPECIES_REQUIRES_POKEMON_CATEGORY%',coalesce(v_err, 'nulo'));

  v_err := null;
  begin
    perform set_config('request.jwt.claims',
      json_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
    perform pg_temp.m2278_resolve();
    raise exception using errcode = 'C6RBK';
  exception
    when sqlstate 'C6RBK' then v_err := 'SEM_EXCECAO';
    when others then v_err := sqlerrm;
  end;
  perform set_config('request.jwt.claims', json_build_object('sub', c_admin, 'role', 'authenticated')::text, true);
  perform pg_temp.wh_5908_add('C.5', v_err like 'M2278_NOT_ADMIN%', coalesce(v_err, 'nulo'));

  v_e1 := '';
  for v_txt in
    select t.num || '|' || t.nome || '|' || t.erro
    from (values ('057', 'Rotom Calor ex', 'G2_NOME_DIVERGENTE: 057 %'),
                 ('034', 'Rotom Calor ex', 'G2_NOME_DIVERGENTE: 034 %'),
                 ('023', 'Rotom Calor ex X', 'G2_NOME_DIVERGENTE: 023 %'),
                 ('119', 'Rotom Calor EX', 'G2_NOME_DIVERGENTE: 119 %'),
                 ('023', 'Heat Rotom ex', 'G2_EQUIVALENCIA_NAO_APLICADA: 1 de 2')) as t(num, nome, erro)
  loop
    v_card := null;
    select c.id into v_card from {ME6} where c.is_active and c.collector_number = split_part(v_txt, '|', 1);
    v_err := null;
    v_n := null;
    begin
      update public.card c set name = split_part(v_txt, '|', 2) where c.id = v_card;
      get diagnostics v_n = row_count;
      perform pg_temp.m2278_resolve();
      raise exception using errcode = 'C6RBK';
    exception
      when sqlstate 'C6RBK' then v_err := 'SEM_EXCECAO';
      when others then v_err := sqlerrm;
    end;
    v_e1 := v_e1 || split_part(v_txt, '|', 1) || ':'
            || case when v_n = 1 and v_err like split_part(v_txt, '|', 3) then 'BLOQUEADA'
                    else coalesce(left(v_err, 30), 'nulo') end || ' ';
  end loop;
  perform pg_temp.wh_5908_add('C.7', v_e1 = '057:BLOQUEADA 034:BLOQUEADA 023:BLOQUEADA 119:BLOQUEADA 023:BLOQUEADA ', v_e1);

  perform pg_temp.wh_5908_add('C.6', pg_temp.wh_5908_snap() = a, 'retrato após os sub-ensaios igual ao pós-2278');

  insert into pg_temp.wh5908_ev (seq, check_id, status, detail)
  select coalesce(max(e.seq), 0) + 1, 'GATE',
         case when count(*) = {EXPECTED_CHECKS} and bool_and(e.status = 'PASS') then 'PASS' else 'FAIL' end,
         count(*) filter (where e.status = 'PASS') || '/' || count(*)
  from pg_temp.wh5908_ev e;

  return query select e.seq, e.check_id, e.status, e.detail from pg_temp.wh5908_ev e order by e.seq;
end;
$v$;
""")

# ------------------------------------------------------------------------------------------------ RUN (moldura)
RUN_HEADER = f"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5908_RUN_me6_trial_rollback_MGMTAPI.sql — ensaio transacional da 2278 (Primary Species ME6)
Status......: GERADO por build_me6.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Execução só com autorização
              expressa e específica, pelo executor STD-005 (ME6_TRIAL_MANIFEST.txt, passo 2, modo write).
Canal.......: `supabase db query --file` (Management API): o texto inteiro é UMA transação IMPLÍCITA. Sem
              BEGIN/COMMIT/ROLLBACK/SET SESSION. A trava de COMMIT (T4) faz falhar qualquer confirmação; a
              sentinela (T9) SEMPRE aborta com SQLSTATE {SENT_OK} (aprovado) ou {SENT_NO} (reprovado): nada persiste.
              O executor registra "STOP: erro no passo 2" — comportamento PREVISTO; o resultado está no stderr.
Ordem.......: T2–T6 moldura → T7a definições 5908 → T7b retrato e leituras anteriores → T8 migration 2278
              (texto integral, byte a byte) → T9 verificações e sentinela.
Rollback....: verificável — ME6_TRIAL_AFTER_MANIFEST.txt roda o PRE de novo: me6_sem_especie = true.
Aprovação...: {EXPECTED_CHECKS} verificações PASS + GATE PASS + trava intacta + duração <= 120000 ms.
================================================================
*/
"""

RUN_TOP = """
-- @@T2 esta transação escreve (só a própria 2278 e objetos pg_temp, desfeitos pela sentinela)
SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ WRITE;

-- @@T3 limites
SET LOCAL lock_timeout = '2s';
SET LOCAL statement_timeout = '110s';
SET LOCAL idle_in_transaction_session_timeout = '15s';

-- @@T4 trava de COMMIT
create temp table c6_trap_parent (id integer primary key) on commit drop;
create temp table c6_trap_child (
  parent_id integer not null
    constraint c6_trap_fk references c6_trap_parent (id) deferrable initially deferred
) on commit drop;
insert into c6_trap_child (parent_id) values (1);

-- @@T5 evidência
create temp table c6_evidence (seq integer, check_id text, status text, detail text) on commit drop;
create temp table c6_meta (k text primary key, v jsonb not null) on commit drop;

-- @@T6 precheck
do $t6$
declare
  v_ext  jsonb;
  v_long integer;
begin
  if pg_catalog.current_setting('transaction_read_only') <> 'off' then
    raise exception 'C6 T6: transação não está READ WRITE';
  end if;
  if pg_catalog.current_setting('session_replication_role') <> 'origin' then
    raise exception 'C6 T6: session_replication_role <> origin (gatilhos estariam desligados)';
  end if;
  if pg_catalog.pg_is_in_recovery() then
    raise exception 'C6 T6: servidor em recuperação';
  end if;
  if current_user <> 'postgres' or session_user <> 'postgres' then
    raise exception 'C6 T6: executor deve ser postgres, sem SET ROLE';
  end if;
  if (select count(*) from pg_temp.c6_trap_child) <> 1
     or not exists (select 1 from pg_catalog.pg_constraint k
                    where k.conname = 'c6_trap_fk' and k.contype = 'f' and k.condeferrable and k.condeferred
                      and k.conrelid = 'pg_temp.c6_trap_child'::regclass) then
    raise exception 'C6 T6: trava de COMMIT ausente ou não adiada';
  end if;
  if to_regprocedure('public.admin_resolve_card_primary_species(uuid, uuid, jsonb)') is null
     or to_regprocedure('public.get_my_pokedex_link_candidates(uuid, uuid, text, text, integer, integer)') is null
     or to_regprocedure('public.get_my_pokedex_positions(uuid, text, text, integer, integer)') is null then
    raise exception 'C6 T6: dependência ausente — RECUSAR';
  end if;
  if exists (select 1 from public.card_primary_species x join public.card c on c.id = x.card_id
             join public.card_set s on s.id = c.card_set_id where s.code = 'ME6') then
    raise exception 'C6 T6: ME6 já tem Primary Species — ensaio não se aplica, RECUSAR';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('tabela', n.nspname || '.' || c.relname, 'gatilho', t.tgname)), '[]'::jsonb)
    into v_ext
  from pg_catalog.pg_trigger t
  join pg_catalog.pg_class c on c.oid = t.tgrelid
  join pg_catalog.pg_namespace n on n.oid = c.relnamespace
  join pg_catalog.pg_proc p on p.oid = t.tgfoid
  where not t.tgisinternal
    and n.nspname in ('public', 'auth', 'storage')
    and p.prosrc ~* '(net\\.|http_|pg_net|dblink|pg_notify|notify\\s)';
  if jsonb_array_length(v_ext) > 0 then
    raise exception 'C6 T6: gatilho com possível efeito externo: % — RECUSAR', v_ext;
  end if;
  select count(*) into v_long
  from pg_catalog.pg_locks l
  join pg_catalog.pg_stat_activity a on a.pid = l.pid
  where l.relation in (to_regclass('public.card_primary_species'), to_regclass('public.catalog_admin_action_log'),
                       to_regclass('public.collection_allocation'), to_regclass('public.collection_pokedex_position_assignment'))
    and l.pid <> pg_catalog.pg_backend_pid()
    and (a.xact_start is null or a.xact_start < pg_catalog.clock_timestamp() - interval '1 second');
  if v_long > 0 then
    raise exception 'C6 T6: % sessão(ões) com lock antigo nas tabelas do ensaio — RECUSAR', v_long;
  end if;
  insert into pg_temp.c6_meta (k, v) values
    ('t_start', to_jsonb(pg_catalog.clock_timestamp())),
    ('server_version_num', to_jsonb(pg_catalog.current_setting('server_version_num')::int));
end;
$t6$;

-- @@T7a harness 5908 (definições, texto integral)
"""

RUN_MID = """
-- @@T7b retrato e leituras anteriores (antes da 2278)
insert into pg_temp.c6_meta (k, v) values ('antes', pg_temp.wh_5908_snap());
insert into pg_temp.c6_meta (k, v)
select 'probe_antes', jsonb_build_object(
  '057', pg_temp.wh_5908_probe(31, '057'), '063', pg_temp.wh_5908_probe(491, '063'),
  '023', pg_temp.wh_5908_probe(479, '023'), '034', pg_temp.wh_5908_probe(479, '034'),
  '084', pg_temp.wh_5908_probe(384, '084'), '055', pg_temp.wh_5908_probe(29, '055'));

-- @@T8 migration 2278 (texto integral, byte a byte)
"""

RUN_BOTTOM = f"""
-- @@T9 verificações
insert into pg_temp.c6_evidence (seq, check_id, status, detail)
  select seq, check_id, status, detail from pg_temp.wh_5908_validate();

-- @@T9 sentinela: SEMPRE aborta (nada persiste)
do $t9sentinel$
declare
  v_total integer; v_passes integer; v_gate text; v_failed jsonb; v_trap boolean; v_ms numeric; v_ok boolean;
begin
  select count(*) filter (where check_id <> 'GATE'),
         count(*) filter (where check_id <> 'GATE' and status = 'PASS'),
         max(status) filter (where check_id = 'GATE'),
         coalesce(jsonb_agg(check_id || ': ' || translate(left(regexp_replace(detail, '[0-9a-f]{{8}}-[0-9a-f-]{{27}}', '<uuid>', 'gi'), 60), '"\\', '') order by seq)
                    filter (where check_id <> 'GATE' and status <> 'PASS'), '[]'::jsonb)
    into v_total, v_passes, v_gate, v_failed
  from pg_temp.c6_evidence;
  v_trap := (select count(*) from pg_temp.c6_trap_child) = 1;
  v_ms := round(extract(epoch from (pg_catalog.clock_timestamp()
           - (select (v #>> '{{}}')::timestamptz from pg_temp.c6_meta where k = 't_start'))) * 1000);
  v_ok := coalesce(v_total = {EXPECTED_CHECKS} and v_passes = {EXPECTED_CHECKS} and v_gate = 'PASS' and v_trap and v_ms <= 120000, false);
  raise exception using
    errcode = case when v_ok then '{SENT_OK}' else '{SENT_NO}' end,
    message = 'MS_C6E ' || case when v_ok then 'APROVADO ' else 'REPROVADO ' end || jsonb_build_object(
      'ok', v_ok, 'txid', pg_catalog.txid_current_if_assigned(), 'total', v_total, 'passes', v_passes, 'gate', v_gate,
      'failed_count', jsonb_array_length(v_failed),
      'failed', coalesce((select jsonb_agg(e.value order by e.ordinality) from jsonb_array_elements(v_failed) with ordinality e
                           where e.ordinality <= 6), '[]'::jsonb),
      'failed_truncated', jsonb_array_length(v_failed) > 6,
      'trap_intact', v_trap, 'duration_ms', v_ms,
      'server_version_num', (select v from pg_temp.c6_meta where k = 'server_version_num'))::text;
end;
$t9sentinel$;

-- T10/T11 omitidos: a sentinela aborta a transação implícita; nada é executado depois dela.
"""

# ------------------------------------------------------------------------------------------------ DIAGNÓSTICO
DIAG_SQL = """/*
ME6-SPECIES-RECOVERY-02 — DIAGNÓSTICO DA IMPORTAÇÃO, SOMENTE LEITURA (um SELECT, modo read). GERADO por build_me6.py.
Finalidade: (1) provar, pelos dados do job, se a ME6 chegou sem dexId e quantas cartas Pokémon o job gerou;
(2) listar todos os Sets com cobertura de Primary Species incompleta (mesma vulnerabilidade), com a fonte e o
número de linhas com dexId do job mais recente. Devolve só contagens, códigos e datas — nenhum dado de usuário.
*/
select jsonb_build_object(
  'executor', current_user,
  'somente_leitura', true,
  'leitura_enxerga_catalogo', (select count(*) from public.card c join public.card_set s on s.id = c.card_set_id where s.code = 'ME6') > 0,
  'me6_jobs', (
    select coalesce(jsonb_agg(jsonb_build_object(
             'job', j.id, 'source', j.source, 'status', j.status, 'external_set_id', j.external_set_id,
             'criado_em', j.created_at, 'total_rows', j.total_rows, 'inserted_rows', j.inserted_rows,
             'linhas', (select count(*) from public.catalog_import_row r where r.job_id = j.id),
             'linhas_com_chave_dexid', (select count(*) from public.catalog_import_row r where r.job_id = j.id and r.raw_data ? 'dexId'),
             'linhas_dexid_preenchido', (select count(*) from public.catalog_import_row r where r.job_id = j.id
                                           and jsonb_typeof(r.raw_data->'dexId') = 'array' and jsonb_array_length(r.raw_data->'dexId') > 0),
             'cartas_pokemon_resultantes', (select count(distinct r.resulting_card_id) from public.catalog_import_row r
                                              join public.card c on c.id = r.resulting_card_id
                                              join public.card_category cc on cc.id = c.category_id
                                             where r.job_id = j.id and cc.code = 'POKEMON'))
           order by j.created_at), '[]'::jsonb)
    from public.catalog_import_job j join public.card_set s on s.id = j.card_set_id where s.code = 'ME6'),
  'sets_incompletos', (
    select coalesce(jsonb_agg(jsonb_build_object(
             'set', q.code, 'pokemon', q.pokemon, 'com_especie', q.com_especie,
             'ultimo_job_source', (select j.source from public.catalog_import_job j where j.card_set_id = q.id order by j.created_at desc limit 1),
             'ultimo_job_dexid', (select count(*) from public.catalog_import_row r where r.job_id =
                                   (select j.id from public.catalog_import_job j where j.card_set_id = q.id order by j.created_at desc limit 1)
                                   and jsonb_typeof(r.raw_data->'dexId') = 'array' and jsonb_array_length(r.raw_data->'dexId') > 0))
           order by q.code), '[]'::jsonb)
    from (select s.id, s.code,
                 count(*) filter (where cc.code = 'POKEMON') as pokemon,
                 count(x.card_id) filter (where cc.code = 'POKEMON') as com_especie
            from public.card c join public.card_set s on s.id = c.card_set_id
            join public.card_category cc on cc.id = c.category_id
            left join public.card_primary_species x on x.card_id = c.id
           where c.is_active
           group by s.id, s.code) q
    where q.pokemon > q.com_especie),
  'sets_completos', (
    select count(*) from (select s.id from public.card c join public.card_set s on s.id = c.card_set_id
                            join public.card_category cc on cc.id = c.category_id
                            left join public.card_primary_species x on x.card_id = c.id
                           where c.is_active and cc.code = 'POKEMON'
                           group by s.id having count(*) = count(x.card_id)) z)
) as me6_diagnostico;
"""


def manifest(path: Path, title: str, steps: list[tuple[Path, str]]) -> None:
    lines = [f"# {title} passo|arquivo|sha256|modo"]
    for i, (p, mode) in enumerate(steps, 1):
        lines.append(f"{i}|{REL}\\{p.name}|{sha256(p)}|{mode}")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


def main() -> None:
    for p, t in ((RBPRE, RBPRE_SQL), (PRE, PRE_SQL), (POST, POST_SQL), (MIG, MIG_SQL), (RB, RB_SQL), (HARNESS, HARNESS_SQL), (DIAG, DIAG_SQL)):
        if "@@" in t:
            raise SystemExit(f"marcador não substituído em {p.name}")
        p.write_text(t, encoding="utf-8", newline="\n")
    run = RUN_HEADER + RUN_TOP + HARNESS_SQL + RUN_MID + MIG_SQL + RUN_BOTTOM
    body = re.sub(r"/\*.*?\*/", "", run, flags=re.S)
    for forbidden in (r"(?im)^\s*begin\s*;", r"(?im)^\s*commit\s*;", r"(?im)^\s*rollback\s*;", r"(?im)^\s*set\s+session\b", r"(?m)^\\"):
        if re.search(forbidden, body):
            raise SystemExit(f"moldura com instrução proibida: {forbidden}")
    if run.count("raise exception using\n    errcode = case") != 1:
        raise SystemExit("sentinela ausente ou duplicada")
    RUN.write_text(run, encoding="utf-8", newline="\n")
    manifest(HERE / "ME6_TRIAL_MANIFEST.txt",
             f"ME6 / ensaio 5908 da 2278 (STD-005 §3, executor v1.4). Passo 2 termina SEMPRE em erro (sentinela): "
             f"PASS = SQLSTATE {SENT_OK}.", [(PRE, "gate"), (RUN, "write")])
    manifest(HERE / "ME6_TRIAL_AFTER_MANIFEST.txt",
             "ME6 / ensaio 5908 — prova de rollback (PRE de novo, somente leitura: me6_sem_especie = true).",
             [(PRE, "gate")])
    manifest(HERE / "ME6_APPLY_MANIFEST.txt",
             "ME6 / 2278 — aplicação (rodada B; NÃO AUTORIZADA nesta rodada).", [(PRE, "gate"), (MIG, "write"), (POST, "gate")])
    manifest(HERE / "ME6_ROLLBACK_MANIFEST.txt",
             "ME6 / rollback da 2278 (só com autorização).", [(RBPRE, "gate"), (RB, "write"), (PRE, "gate")])
    manifest(HERE / "ME6_POST_ONLY_MANIFEST.txt",
             "ME6 / conferência de estado após a aplicação (POST sozinho, somente leitura).", [(POST, "gate")])
    manifest(HERE / "ME6_DIAGNOSIS_MANIFEST.txt",
             "ME6 / diagnóstico da importação e cobertura por Set (somente leitura).", [(DIAG, "read")])
    print(f"plano: {len(PLAN)} Pokémon, md5 {PLAN_MD5}, especiais 104–141: {N_SPECIALS}, verificações: {EXPECTED_CHECKS}")
    for p in (PRE, POST, RBPRE, MIG, RB, HARNESS, RUN, DIAG):
        print(f"{sha256(p)}  {p.name}")


if __name__ == "__main__":
    main()
