#!/usr/bin/env python3
"""F1-A1 — gerador do pacote (DASH-V1-F1-A1-BUILD-01).

Lê `src/`, confere os canônicos das funções de preço no repositório contra o retrato do LIVE,
renderiza o modelo único da regra de referência (`src/f1_reference_selection.tpl.sql`) em três usos —
corpo da função `internal.f1_reference_at`, harness H1 (paridade com a 3989) e harness H2 (casos de
borda em mundos sintéticos) — calcula os md5 dos corpos, substitui os marcadores `__MD5_*__` e grava os
executáveis e os manifestos (STD-005 §3: passo|arquivo|sha256|modo).

Determinístico: rodar duas vezes produz bytes idênticos. Executar nesta pasta: `python build_f1a1.py`.
"""
import hashlib
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
SRC = HERE / "src"
DB = HERE.parents[1]
REL = "database\\proposals\\2026-12-04-f1-a1-foundation\\"

MIG, SCH, VAL = "5405_create_f1_patrimonial_foundation.sql", "5406_schedule_f1_reference_capture.sql", "5901_validate_f1_foundation.sql"
PRE, POST, POST_S = "F1A1_PRE_readonly.sql", "F1A1_POST_readonly.sql", "F1A1_POST_SCHEDULE_readonly.sql"
DRY, ETAPA2, ACT, DEACT, PURGE = "F1A1_G3_DRYRUN.sql", "F1A1_ETAPA2_CAPTURE.sql", "F1A1_ACTIVATE_JOB.sql", "F1A1_DEACTIVATE_JOB.sql", "F1A1_PURGE_INVENTORY.sql"
RB5, RB6 = "ROLLBACK_5405.sql", "ROLLBACK_5406.sql"
CONTAIN, RESUME, GSTATE = "F1A1_CONTAIN_GUARDS.sql", "F1A1_RESUME_GUARDS.sql", "F1A1_GUARDS_STATE_readonly.sql"
G3CH = "F1A1_G3_PRE_readonly.sql"
TREG, TSTATE, TCLEAN, TUNREG = "F1A1_GTEST_REGISTER.sql", "F1A1_GTEST_STATE_readonly.sql", "F1A1_H3_CLEANUP.sql", "F1A1_GTEST_UNREGISTER.sql"
H1, H2, H4 = "F1A1_H1_parity_readonly.sql", "F1A1_H2_edge_cases_readonly.sql", "F1A1_H4_ptax_settlement_readonly.sql"
TEMPLATED = [MIG, SCH, VAL, PRE, POST, POST_S, DRY, ETAPA2, ACT, DEACT, PURGE, RB5, RB6,
             CONTAIN, RESUME, GSTATE, TREG, TSTATE, TCLEAN, TUNREG, G3CH]
GENERATED = TEMPLATED + [H1, H2, H4]
TPL = "f1_reference_selection.tpl.sql"

# Retrato conferido no LIVE (somente leitura, 2026-12-04/05) — V03.
EXPECTED_CANONICAL = {
    "MD5_3989": "e253fcc5613bbef1181c6564b56f5b8a",
    "MD5_CARDS": "7bc92ffacc3773ee92a25dba46e1fe39",
    "MD5_MANUAL": "c7611dc8e0bf8271f2358b3d67c6892f",
}
TABLES = ["card_condition", "card_variant", "pricing_product", "pricing_card_mapping", "pricing_source_card_identity",
          "pricing_source", "pricing_observation", "pricing_fx_rate", "pricing_manual_price"]
FUNCTIONS = ["f1_reference_at", "f1_rule_fingerprint", "f1_inventory_position", "f1_record_physical_card_exit",
             "f1_guard_physical_card_identity", "f1_refuse_truncate", "f1_refuse_mutation", "f1_open_transactions",
             "f1_capture", "f1_purge_inventory_history"]
JOB_COMMAND = " set statement_timeout = '10min'; select internal.f1_capture('RUN'); "


def md5(t):
    return hashlib.md5(t.encode("utf-8")).hexdigest()


def sha256(t):
    return hashlib.sha256(t.encode("utf-8")).hexdigest()


def read(p):
    return p.read_text(encoding="utf-8")


def body_of(sql, fname):
    m = re.search(r"FUNCTION\s+[\w.]*" + fname + r"\s*\([\s\S]*?AS\s+(\$[A-Za-z_]*\$)([\s\S]*?)\1", sql, re.I)
    assert m, fname
    return m.group(2)


def canonical():
    got = {
        "MD5_3989": md5(body_of(read(DB / "proposals/2026-11-06-r1b-pricing-performance/3989_optimize_get_card_variants_pricing_summary.sql"), "get_card_variants_pricing_summary")),
        "MD5_CARDS": md5(body_of(read(DB / "migrations/3972_harden_get_cards_pricing_summary_payload_cardinality.sql"), "get_cards_pricing_summary")),
        "MD5_MANUAL": md5(body_of(read(DB / "migrations/3967_preco_manual_pricing_manual_price.sql"), "pricing_latest_manual_price")),
    }
    if got != EXPECTED_CANONICAL:
        raise SystemExit(f"STOP: canônicos do repositório divergem do retrato do LIVE: {got}")
    return got


def render_template(tables, vs, at, prefix=""):
    s = read(SRC / TPL).rstrip("\n")
    for t in TABLES:
        s = s.replace("{" + t + "}", tables(t))
    s = s.replace("{VS}", vs).replace("{AT}", at)
    assert "{" not in re.sub(r"'[^']*'", "", s), "marcador não substituído"
    if prefix:
        for name in ["asof_nm", "asof_v", "asof_fbcards", "asof_cbp", "asof_cand", "asof_fb", "asof"]:
            s = re.sub(r"\b" + name + r"\b", prefix + name, s)
    return s


def function_selection():
    return render_template(lambda t: "public." + t,
                           "(SELECT x.id FROM public.card_variant x WHERE p_variant_ids IS NULL OR x.id = ANY (p_variant_ids))",
                           "p_at")


def new_bodies(mig):
    return {f: body_of(mig, f) for f in FUNCTIONS}


def constants():
    c = dict(canonical())
    mig = read(SRC / MIG).replace("__F1_REFERENCE_SELECTION__", function_selection())
    for f, b in new_bodies(mig).items():
        c["MD5_FN_" + f[3:].upper()] = md5(b)
    c["MD5_JOB"] = md5(JOB_COMMAND)
    return c


def render(name, c):
    s = read(SRC / name)
    if name == MIG:
        s = s.replace("__F1_REFERENCE_SELECTION__", function_selection())
    for k, v in c.items():
        s = s.replace("__" + k + "__", v)
    assert "__MD5_" not in s and "__F1_" not in s, f"marcador sobrando em {name}"
    return s


# ------------------------------------------------------------------------------ harnesses de leitura

def h1():
    sel = render_template(lambda t: "public." + t, "(SELECT x.id FROM public.card_variant x)", "'infinity'::timestamptz")
    return f"""/*
F1-A1 — H1: PARIDADE da regra de referência (mesmo modelo do corpo de internal.f1_reference_at, sem
filtro de conhecimento) com a 3989, no MESMO snapshot (uma instrução), campo a campo, catálogo inteiro.
SOMENTE LEITURA. A 3989 exige auth.uid(): sub fictício, local à transação. PASS = divergentes = 0.
*/

begin read only;
select pg_catalog.set_config('request.jwt.claims', '{{"sub":"00000000-0000-4000-8000-00000000f1a1","role":"authenticated"}}', true);
WITH
{sel},
off AS (SELECT s.* FROM (SELECT array_agg(x.id) AS ids FROM (SELECT v.id, (row_number() OVER (ORDER BY v.id) - 1) / 100 AS g FROM public.card_variant v) x GROUP BY x.g) c
        CROSS JOIN LATERAL public.get_card_variants_pricing_summary(c.ids) s),
cmp AS (
  SELECT (o.card_variant_id IS NULL OR a.card_variant_id IS NULL
          OR o.has_pricing IS DISTINCT FROM a.has_pricing OR o.brl_amount IS DISTINCT FROM a.brl_amount
          OR o.source_amount IS DISTINCT FROM a.source_amount OR o.source_currency IS DISTINCT FROM a.source_currency
          OR o.fx_status IS DISTINCT FROM a.fx_status OR o.printing_label IS DISTINCT FROM a.printing_label
          OR o.price_basis IS DISTINCT FROM a.price_basis OR o.price_origin IS DISTINCT FROM a.price_origin
          OR o.observed_at IS DISTINCT FROM a.observed_at) AS divergent,
         o.price_basis, o.price_origin, o.has_pricing, o.fx_status
  FROM off o FULL JOIN asof a ON a.card_variant_id = o.card_variant_id)
SELECT jsonb_build_object(
  'comparadas', count(*), 'divergentes', count(*) FILTER (WHERE divergent),
  'variante', count(*) FILTER (WHERE price_basis = 'VARIANT'),
  'geral_automatico', count(*) FILTER (WHERE price_basis = 'CARD_FALLBACK' AND price_origin = 'AUTOMATIC'),
  'manual', count(*) FILTER (WHERE price_origin = 'MANUAL'), 'sem_preco', count(*) FILTER (WHERE NOT has_pricing),
  'cambio_indisponivel', count(*) FILTER (WHERE fx_status = 'FX_RATE_UNAVAILABLE'),
  'ms', round(extract(epoch FROM clock_timestamp() - now()) * 1000)) AS f1a1_h1
FROM cmp;
commit;
"""


def h4():
    sel0 = render_template(lambda t: "public." + t, "(SELECT x.id FROM public.card_variant x)", "(SELECT p.antes FROM ptax p)", "a_")
    sel1 = render_template(lambda t: "public." + t, "(SELECT x.id FROM public.card_variant x)", "(SELECT p.depois FROM ptax p)", "d_")
    return f"""/*
F1-A1 — H4: LIQUIDAÇÃO da PTAX em dados reais. Avalia a regra (mesmo modelo da função) 1 minuto antes
e 1 minuto depois da gravação da PTAX mais recente; toda variante que mudou precisa ser explicada por
uma observação nova (gravada entre os dois instantes) ou pela própria PTAX (mesma observação, taxa
nova). SOMENTE LEITURA. PASS = inexplicadas = 0 e liquidadas > 0 quando houver PTAX nova.
*/

begin read only;
WITH
ptax AS (SELECT r.created_at - interval '1 minute' AS antes, r.created_at + interval '1 minute' AS depois, r.rate_date
         FROM public.pricing_fx_rate r WHERE r.rate_source_code = 'BCB_PTAX' ORDER BY r.created_at DESC LIMIT 1),
{sel0},
{sel1},
cmp AS (
  SELECT a.card_variant_id,
         a.observation_id IS NOT DISTINCT FROM d.observation_id AND a.manual_price_id IS NOT DISTINCT FROM d.manual_price_id AS mesma_fonte,
         a.fx_rate_date IS DISTINCT FROM d.fx_rate_date AS taxa_mudou,
         a.brl_amount IS DISTINCT FROM d.brl_amount OR a.price_basis IS DISTINCT FROM d.price_basis AS valor_mudou,
         d.observation_id, d.manual_price_id, d.fx_rate_date
  FROM a_asof a JOIN d_asof d ON d.card_variant_id = a.card_variant_id)
SELECT jsonb_build_object(
  'ptax', (SELECT p.rate_date FROM ptax p),
  'variantes', count(*),
  'liquidadas_mesma_observacao', count(*) FILTER (WHERE mesma_fonte AND taxa_mudou),
  'mudaram_de_fonte', count(*) FILTER (WHERE NOT mesma_fonte),
  'inexplicadas', count(*) FILTER (WHERE (valor_mudou OR taxa_mudou OR NOT mesma_fonte)
       AND NOT (mesma_fonte AND fx_rate_date = (SELECT p.rate_date FROM ptax p))
       AND NOT EXISTS (SELECT 1 FROM public.pricing_observation o WHERE o.id = cmp.observation_id
                       AND o.created_at >= (SELECT p.antes FROM ptax p))
       AND NOT EXISTS (SELECT 1 FROM public.pricing_manual_price m WHERE m.id = cmp.manual_price_id
                       AND m.created_at >= (SELECT p.antes FROM ptax p))),
  'ms', round(extract(epoch FROM clock_timestamp() - now()) * 1000)) AS f1a1_h4
FROM cmp;
commit;
"""


def h2():
    """Casos de borda: o mesmo modelo, sobre mundos sintéticos em CTEs (VALUES). Expectativas à mão."""
    def U(p, n): return f"md5('{p}{n}')::uuid"
    NM, LP, S, S2 = U("a", 1), U("a", 2), U("b", 1), U("b", 2)
    card = lambda n: U("c", n); var = lambda n: U("d", n); mp = lambda n: U("e", n); idn = lambda n: U("f", n)
    prod = lambda n: U("p", n); obs = lambda n: U("o", n); man = lambda n: U("m", n)
    T = lambda s: f"timestamptz '{s}'"
    variants, mappings, products, observations, manuals = [], {}, [], [], []
    def addcard(n, src=S): mappings[n] = (mp(n), card(n), src)
    def addvar(vn, cn): variants.append((var(vn), card(cn)))
    def addprod(pn, cn, vn, label): products.append((prod(pn), mp(cn), idn(cn), var(vn), label))
    def addobs(on, pn, price, cur, observed, created, cond=NM, ptype="MARKET", oid=None):
        observations.append((oid or obs(on), prod(pn), cond, ptype, price, cur, T(observed), T(created)))
    ties = sorted(["tieA", "tieB", "tieC", "tieD"], key=lambda x: md5(x))
    TIE_LO, TIE_HI = f"md5('{ties[0]}')::uuid", f"md5('{ties[-1]}')::uuid"
    addcard(1); addvar(1, 1); addprod(11, 1, 1, "Normal"); addprod(12, 1, 1, "Holofoil")
    addobs(11, 11, "10.00", "USD", "2026-11-19 15:00Z", "2026-11-19 16:00Z"); addobs(12, 12, "12.00", "USD", "2026-11-19 15:00Z", "2026-11-19 17:00Z")
    addcard(2); addvar(2, 2); addprod(21, 2, 2, "Normal"); addprod(22, 2, 2, "Holofoil")
    addobs(None, 21, "20.00", "USD", "2026-11-19 15:00Z", "2026-11-19 16:00Z", oid=TIE_LO)
    addobs(None, 22, "10.00", "USD", "2026-11-19 15:00Z", "2026-11-19 16:00Z", oid=TIE_HI)
    addcard(3); addvar(3, 3); addprod(31, 3, 3, "Normal"); addobs(31, 31, "8.00", "USD", "2026-11-18 10:00Z", "2026-11-18 11:00Z")
    addcard(4); addvar(4, 4); addprod(41, 4, 4, "Normal"); addobs(41, 41, "9.00", "USD", "2026-11-18 10:00Z", "2026-11-18 11:00Z")
    addcard(5); addvar(5, 5); addvar(105, 5); addprod(51, 5, 5, "Holofoil"); addprod(52, 5, 105, "Normal")
    addobs(51, 51, "0.00", "USD", "2026-11-18 10:00Z", "2026-11-18 11:00Z"); addobs(52, 52, "7.00", "USD", "2026-11-18 10:00Z", "2026-11-18 11:00Z")
    addvar(7, 7)
    addcard(8); addvar(8, 8); addprod(81, 8, 8, "Normal")
    addobs(81, 81, "10.00", "USD", "2026-11-22 12:00Z", "2026-11-22 12:30Z")
    addobs(82, 81, "99.00", "USD", "2026-11-23 10:00Z", "2026-11-23 10:30Z", cond=LP)
    addobs(83, 81, "77.00", "USD", "2026-11-23 10:00Z", "2026-11-23 10:30Z", ptype="LOW")
    addcard(9); addvar(9, 9); addprod(91, 9, 9, "Normal"); addobs(91, 91, "10.00", "USD", "2026-11-20 12:00Z", "2026-11-20 12:30Z")
    addcard(10); addvar(10, 10); addprod(101, 10, 10, "Normal"); addobs(101, 101, "10.00", "USD", "2026-11-24 01:30Z", "2026-11-24 01:40Z")
    addcard(11); addvar(11, 11); addprod(111, 11, 11, "Normal"); addobs(111, 111, "10.00", "USD", "2026-11-19 12:00Z", "2026-11-19 13:00Z")
    addcard(13); addvar(13, 13); addvar(113, 13); addprod(131, 13, 13, "Holofoil"); addprod(132, 13, 113, "Normal")
    addobs(131, 131, "9.00", "USD", "2026-11-19 23:00Z", "2026-11-19 23:30Z"); addobs(132, 132, "4.00", "USD", "2026-11-18 10:00Z", "2026-11-18 11:00Z")
    addcard(14); addvar(14, 14); addvar(114, 14); addprod(141, 14, 14, "Holofoil"); addprod(142, 14, 114, "Normal")
    addobs(141, 141, "6.00", "USD", "2026-11-18 10:00Z", "2026-11-18 11:00Z"); addobs(143, 141, "7.00", "EUR", "2026-11-23 10:00Z", "2026-11-23 11:00Z")
    addobs(142, 142, "3.00", "USD", "2026-11-18 10:00Z", "2026-11-18 11:00Z")
    addcard(15); addvar(15, 15); addprod(151, 15, 15, "Normal"); addobs(151, 151, "10.00", "USD", "2026-11-10 10:00Z", "2026-11-10 11:00Z")
    addvar(16, 16)
    manuals.append((man(1), card(16), NM, "25.00", "BRL", T("2026-11-18 10:00Z"), T("2026-11-18 10:00Z")))
    manuals.append((man(2), card(16), NM, "30.00", "BRL", T("2026-11-24 12:00Z"), T("2026-11-24 12:00Z")))
    addcard(17, src=S2); addvar(17, 17); addprod(171, 17, 17, "Normal"); addobs(171, 171, "10.00", "USD", "2026-11-18 10:00Z", "2026-11-18 11:00Z")
    # 18: manual em USD convertido pela PTAX da data da observação manual
    addvar(18, 18)
    manuals.append((man(3), card(18), NM, "4.00", "USD", T("2026-11-19 12:00Z"), T("2026-11-19 12:30Z")))
    # 19: observação gravada exatamente no instante consultado (filtro estrito: ainda desconhecida)
    addcard(19); addvar(19, 19); addprod(191, 19, 19, "Normal")
    addobs(191, 191, "5.00", "USD", "2026-11-18 10:00Z", "2026-11-18 11:00Z"); addobs(192, 191, "6.00", "USD", "2026-11-23 20:00Z", "2026-11-24 03:00Z")
    fx = [("5.00", "2026-11-18", "BCB_PTAX", "2026-11-18 22:00Z"), ("5.10", "2026-11-19", "BCB_PTAX", "2026-11-19 22:00Z"),
          ("9.99", "2026-11-19", "OTHER", "2026-11-19 10:00Z"), ("5.30", "2026-11-23", "BCB_PTAX", "2026-11-23 22:00Z"),
          ("5.40", "2026-11-24", "BCB_PTAX", "2026-11-24 22:00Z")]
    vals = lambda rows: ",\n  ".join("(" + ", ".join(r) + ")" for r in rows)
    w1 = f"""w1_card_condition(id, code) AS (VALUES ({NM}, 'NM'), ({LP}, 'LP')),
w1_pricing_source(id, is_active, updated_at) AS (VALUES ({S}, true, now()), ({S2}, false, now())),
w1_card_variant(id, card_id) AS (VALUES
  {vals(variants)}),
w1_pricing_card_mapping(id, card_id, pricing_source_id, match_status) AS (VALUES
  {vals([(i, c, s, "'CONFIRMED'") for (i, c, s) in mappings.values()])}),
w1_pricing_source_card_identity(id, identity_role, match_status) AS (VALUES
  {vals([(idn(n), "'PRIMARY'", "'CONFIRMED'") for n in mappings])}),
w1_pricing_product(id, pricing_card_mapping_id, pricing_source_card_identity_id, card_variant_id, source_printing_label, is_active) AS (VALUES
  {vals([(p[0], p[1], p[2], p[3], f"'{p[4]}'", "true") for p in products])}),
w1_pricing_observation(id, pricing_product_id, condition_id, price_type, price, currency_code, observed_at, created_at) AS (VALUES
  {vals([(o[0], o[1], o[2], f"'{o[3]}'", o[4] + '::numeric', f"'{o[5]}'", o[6], o[7]) for o in observations])}),
w1_pricing_fx_rate(rate, rate_date, from_currency, to_currency, rate_source_code, created_at) AS (VALUES
  {vals([(r[0] + '::numeric', f"date '{r[1]}'", "'USD'", "'BRL'", f"'{r[2]}'", T(r[3])) for r in fx])}),
w1_pricing_manual_price(id, card_id, condition_id, price, currency_code, observed_at, created_at) AS (VALUES
  {vals([(m[0], m[1], m[2], m[3] + '::numeric', f"'{m[4]}'", m[5], m[6]) for m in manuals])})"""
    w2 = f"""w2_card_condition AS (SELECT * FROM w1_card_condition), w2_pricing_source AS (SELECT * FROM w1_pricing_source),
w2_card_variant AS (SELECT * FROM w1_card_variant), w2_pricing_source_card_identity AS (SELECT * FROM w1_pricing_source_card_identity),
w2_pricing_observation AS (SELECT * FROM w1_pricing_observation), w2_pricing_fx_rate AS (SELECT * FROM w1_pricing_fx_rate),
w2_pricing_manual_price AS (SELECT * FROM w1_pricing_manual_price),
w2_pricing_card_mapping AS (SELECT id, card_id, pricing_source_id, CASE WHEN id = {mp(4)} THEN 'REJECTED' ELSE match_status END AS match_status FROM w1_pricing_card_mapping),
w2_pricing_product AS (SELECT id, pricing_card_mapping_id, pricing_source_card_identity_id, card_variant_id, source_printing_label, CASE WHEN id = {prod(31)} THEN false ELSE is_active END AS is_active FROM w1_pricing_product)"""
    runs = {"A": "2026-11-19 21:00Z", "B": "2026-11-19 23:00Z", "C": "2026-11-24 03:00Z", "D": "2026-11-25 12:00Z"}
    insts = [(1, "A"), (1, "B"), (1, "C"), (1, "D"), (2, "C")]
    blocks = [render_template(lambda t, w=w: f"w{w}_{t}", f"w{w}_card_variant", T(runs[k]), f"r{w}{k}_") for w, k in insts]
    E = []
    def e(run, case, vn, has, brl, basis, origin, fxs, pl, o=None, rd=None, mid=None, rate=None):
        q = lambda x: "NULL" if x is None else f"'{x}'"
        E.append((f"'{run}'", f"'{case}'", var(vn), "true" if has else "false", (brl + "::numeric") if brl else "NULL::numeric",
                  q(basis) + "::text", q(origin) + "::text", q(fxs) + "::text", q(pl) + "::text", o or "NULL::uuid",
                  f"date '{rd}'" if rd else "NULL::date", mid or "NULL::uuid", (rate + "::numeric") if rate else "NULL::numeric"))
    CV = "CONVERTED"
    e("1B", "01 empate observed_at: created_at decide", 1, True, "61.20", "VARIANT", "AUTOMATIC", CV, "Holofoil", obs(12), "2026-11-19", rate="5.10")
    e("1B", "01b empate observed_at+created_at: id decide", 2, True, "51.00", "VARIANT", "AUTOMATIC", CV, "Holofoil", TIE_HI, "2026-11-19")
    e("1C", "02a produto ativo no instante", 3, True, "40.00", "VARIANT", "AUTOMATIC", CV, "Normal", obs(31), "2026-11-18")
    e("2C", "02b produto inativado depois (estado sem historico)", 3, False, None, None, None, None, None)
    e("1C", "03a mapeamento confirmado no instante", 4, True, "45.00", "VARIANT", "AUTOMATIC", CV, "Normal", obs(41), "2026-11-18")
    e("2C", "03b mapeamento rejeitado depois (estado sem historico)", 4, False, None, None, None, None, None)
    e("1C", "04 preco zero: utilizavel, bloqueia o geral", 5, True, "0.00", "VARIANT", "AUTOMATIC", CV, "Holofoil", obs(51), "2026-11-18")
    e("1C", "06 sem preco", 7, False, None, None, None, None, None)
    e("1C", "07 fim de semana (LP e LOW ignorados)", 8, True, "51.00", "VARIANT", "AUTOMATIC", CV, "Normal", obs(81), "2026-11-19")
    e("1C", "08 feriado 20/11", 9, True, "51.00", "VARIANT", "AUTOMATIC", CV, "Normal", obs(91), "2026-11-19")
    e("1C", "09a 21h-24h Brasilia no corte", 10, True, "53.00", "VARIANT", "AUTOMATIC", CV, "Normal", obs(101), "2026-11-23", rate="5.30")
    e("1D", "09b mesma observacao apos a PTAX do dia", 10, True, "54.00", "VARIANT", "AUTOMATIC", CV, "Normal", obs(101), "2026-11-24", rate="5.40")
    e("1A", "10 PTAX antes da publicacao (OTHER ignorada)", 11, True, "50.00", "VARIANT", "AUTOMATIC", CV, "Normal", obs(111), "2026-11-18")
    e("1B", "11-12 PTAX publicada: regularizacao, mesma observacao", 11, True, "51.00", "VARIANT", "AUTOMATIC", CV, "Normal", obs(111), "2026-11-19")
    e("1B", "13a geral antes do especifico (fonte e taxa do geral gravadas)", 13, True, "20.00", "CARD_FALLBACK", "AUTOMATIC", CV, "Normal", obs(132), "2026-11-18", rate="5.00")
    e("1C", "13b especifico conhecido", 13, True, "45.90", "VARIANT", "AUTOMATIC", CV, "Holofoil", obs(131), "2026-11-19")
    e("1B", "14a especifico utilizavel (EUR ainda desconhecida)", 14, True, "30.00", "VARIANT", "AUTOMATIC", CV, "Holofoil", obs(141), "2026-11-18")
    e("1C", "14b especifico sem cambio: volta ao geral", 14, True, "15.00", "CARD_FALLBACK", "AUTOMATIC", CV, "Normal", obs(142), "2026-11-18")
    e("1C", "15 sem referencia cambial", 15, False, None, None, None, "FX_RATE_UNAVAILABLE", "Normal")
    e("1C", "16a manual BRL conhecido", 16, True, "25.00", "CARD_FALLBACK", "MANUAL", CV, None, mid=man(1))
    e("1D", "16b manual posterior passa a valer", 16, True, "30.00", "CARD_FALLBACK", "MANUAL", CV, None, mid=man(2))
    e("1C", "17 fonte inativa", 17, False, None, None, None, None, None)
    e("1C", "18 manual em USD convertido pela PTAX da observacao", 18, True, "20.40", "CARD_FALLBACK", "MANUAL", CV, None, mid=man(3), rd="2026-11-19", rate="5.10")
    e("1C", "19 gravada exatamente no instante: ainda desconhecida", 19, True, "25.00", "VARIANT", "AUTOMATIC", CV, "Normal", obs(191), "2026-11-18")
    expected = ("expected(run, caso, card_variant_id, has_pricing, brl_amount, basis, origin, fx_status, printing_label, obs_id, rate_date, manual_id, rate) AS (VALUES\n  "
                + vals(E) + ")")
    observed = "\n  UNION ALL ".join(
        f"SELECT '{w}{k}'::text AS run, card_variant_id, has_pricing, brl_amount, price_basis, price_origin, fx_status, printing_label, observation_id, fx_rate_date, manual_price_id, fx_rate FROM r{w}{k}_asof"
        for w, k in insts)
    blocks_sql = ",\n".join(blocks)
    return f"""/*
F1-A1 — H2: CASOS DE BORDA da regra de referência. O MESMO modelo do corpo de internal.f1_reference_at
(src/{TPL}), aplicado a mundos sintéticos em CTEs (VALUES): nenhuma tabela é lida ou escrita.
Expectativas escritas à mão a partir do contrato (05f / 3989 / get_cards_pricing_summary), não por
comparação entre implementações. Mundo 1 = estado no instante; mundo 2 = depois de inativar um produto
e rejeitar um mapeamento. Instantes: A 19/11 21h UTC · B 19/11 23h · C 24/11 03h (corte de 23/11) ·
D 25/11 12h. SOMENTE LEITURA. PASS = todas as linhas com pass = true.
*/

begin read only;
WITH
{w1},
{w2},
{blocks_sql},
observed AS (
  {observed}),
{expected}
SELECT e.caso, e.run,
  (o.card_variant_id IS NOT NULL
   AND o.has_pricing IS NOT DISTINCT FROM e.has_pricing AND o.brl_amount IS NOT DISTINCT FROM e.brl_amount
   AND o.price_basis IS NOT DISTINCT FROM e.basis AND o.price_origin IS NOT DISTINCT FROM e.origin
   AND o.fx_status IS NOT DISTINCT FROM e.fx_status AND o.printing_label IS NOT DISTINCT FROM e.printing_label
   AND (e.obs_id IS NULL OR o.observation_id = e.obs_id) AND (e.rate_date IS NULL OR o.fx_rate_date = e.rate_date)
   AND (e.manual_id IS NULL OR o.manual_price_id = e.manual_id) AND (e.rate IS NULL OR o.fx_rate = e.rate)
   AND (o.has_pricing OR (o.observation_id IS NULL AND o.manual_price_id IS NULL))) AS pass,
  e.brl_amount AS esperado, o.brl_amount AS observado, o.price_basis, o.price_origin, o.fx_status, o.fx_rate_date
FROM expected e LEFT JOIN observed o ON o.run = e.run AND o.card_variant_id = e.card_variant_id
ORDER BY e.caso, e.run;
commit;
"""


def build():
    c = constants()
    out = {n: render(n, c) for n in TEMPLATED}
    out[H1], out[H2], out[H4] = h1(), h2(), h4()
    sh = {n: sha256(t) for n, t in out.items()}
    man = lambda title, steps: "# " + title + " (STD-005 §3, v1.4). passo|arquivo|sha256|modo\n" + "".join(
        f"{i}|{REL}{n}|{sh[n]}|{m}\n" for i, (n, m) in enumerate(steps, 1))
    out["F1A1_MANIFEST.txt"] = man("F1-A1 / 5405 — estruturas e proteções (etapa 1)", [(PRE, "gate"), (MIG, "write"), (POST, "gate")])
    out["F1A1_SCHEDULE_MANIFEST.txt"] = man("F1-A1 / 5406 — agendamento desativado", [(SCH, "write"), (POST_S, "gate")])
    out["F1A1_VALIDATION_MANIFEST.txt"] = man("F1-A1 / 5901 — validação desfeita (exige identidade 'F1-A1 G-TEST')", [(TSTATE, "gate"), (VAL, "write")])
    out["F1A1_GTEST_CLOSE_MANIFEST.txt"] = man("F1-A1 — G-TEST: limpeza do H3 e remoção da identidade", [(TSTATE, "gate"), (TCLEAN, "write"), (TSTATE, "gate"), (TUNREG, "write")])
    out["F1A1_CONTAIN_MANIFEST.txt"] = man("F1-A1 — contenção das guardas (só com defeito concreto)", [(GSTATE, "gate"), (CONTAIN, "write"), (GSTATE, "gate")])
    out["F1A1_RESUME_MANIFEST.txt"] = man("F1-A1 — retomada das guardas (reinicia o histórico)", [(GSTATE, "gate"), (RESUME, "write"), (GSTATE, "gate")])
    out["F1A1_GATE3_MANIFEST.txt"] = man("F1-A1 — Gate 3 v2: pré-condições e DRY_RUN medido em transação READ ONLY (sentinela F1G3K)", [(G3CH, "gate"), (DRY, "write")])
    out["F1A1_GATE3_POST_MANIFEST.txt"] = man("F1-A1 — Gate 3 v2: estado depois do DRY_RUN", [(GSTATE, "gate")])
    out["F1A1_ETAPA2_MANIFEST.txt"] = man("F1-A1 — Gate 4: uma captura controlada (exige Gate 3 PASS)", [(GSTATE, "gate"), (ETAPA2, "write")])
    out["F1A1_ACTIVATE_MANIFEST.txt"] = man("F1-A1 — etapa 4: ativação do job", [(POST_S, "gate"), (ACT, "write")])
    out["F1A1_READONLY_HARNESS_MANIFEST.txt"] = man("F1-A1 — harnesses somente leitura (antes da 5405)", [(H1, "gate"), (H2, "read"), (H4, "gate")])
    return out, c


def main():
    out, c = build()
    for n, t in out.items():
        (HERE / n).write_text(t, encoding="utf-8", newline="\n")
    for k in sorted(c):
        print(f"{k:<42} {c[k]}")
    print(f"{len(out)} arquivos gerados")
    return 0


if __name__ == "__main__":
    sys.exit(main())
