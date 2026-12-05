# F1-A1 GATES-02 — harness A1 (somente leitura): a mesma réplica temporal da 3989 (asof.sql),
# executada sobre mundos sintéticos em CTEs (VALUES), sem tocar em tabelas. Expectativas
# derivadas do contrato (05f / 3989 / get_cards_pricing_summary), escritas à mão abaixo.
import re, sys
base = sys.argv[1]
tpl = open(base + '/asof.sql').read()
tpl = tpl[tpl.index('asof_nm AS'):].rstrip()
tpl = re.sub(r'--[^\n]*', '', tpl)
tpl = re.sub(r'\s+', ' ', tpl)
tables = ['card_condition', 'card_variant', 'pricing_product', 'pricing_card_mapping',
          'pricing_source_card_identity', 'pricing_source', 'pricing_observation',
          'pricing_fx_rate', 'pricing_manual_price']
def U(prefix, n): return f"md5('{prefix[0]}{n}')::uuid"
NM = U('aaaaaaaa', 1); LP = U('aaaaaaaa', 2); S = U('bbbbbbbb', 1); S2 = U('bbbbbbbb', 2)
card = lambda n: U('cccccccc', n); var = lambda n: U('dddddddd', n); mp = lambda n: U('eeeeeeee', n)
idn = lambda n: U('ffffffff', n); prod = lambda n: U('10000000', n); obs = lambda n: U('11000000', n)
man = lambda n: U('12000000', n)
T = lambda s: f"timestamptz '{s}'"
variants = []; mappings = {}; products = []; observations = []; manuals = []
def addcard(n, src=S, status='CONFIRMED'): mappings[n] = (mp(n), card(n), src, status)
def addvar(vn, cn): variants.append((var(vn), card(cn)))
def addprod(pn, cn, vn, label, active=True): products.append((prod(pn), mp(cn), idn(cn), var(vn), label, active))
def addobs(on, pn, price, cur, observed, created, cond=NM, ptype='MARKET', oid=None):
    observations.append((oid or obs(on), prod(pn), cond, ptype, price, cur, T(observed), T(created)))
# 01 empate de observed_at, created_at diferente (dois produtos)
addcard(1); addvar(1, 1); addprod(11, 1, 1, 'Normal'); addprod(12, 1, 1, 'Holofoil')
addobs(11, 11, '10.00', 'USD', '2026-11-19 15:00Z', '2026-11-19 16:00Z')
addobs(12, 12, '12.00', 'USD', '2026-11-19 15:00Z', '2026-11-19 17:00Z')
# 01b empate de observed_at e created_at: decide o id (o vencedor tem o MENOR preço)
addcard(2); addvar(2, 2); addprod(21, 2, 2, 'Normal'); addprod(22, 2, 2, 'Holofoil')
import hashlib
_t = sorted(['tieA', 'tieB', 'tieC', 'tieD'], key=lambda x: hashlib.md5(x.encode()).hexdigest())
TIE_LO, TIE_HI = f"md5('{_t[0]}')::uuid", f"md5('{_t[-1]}')::uuid"
addobs(None, 21, '20.00', 'USD', '2026-11-19 15:00Z', '2026-11-19 16:00Z', oid=TIE_LO)
addobs(None, 22, '10.00', 'USD', '2026-11-19 15:00Z', '2026-11-19 16:00Z', oid=TIE_HI)
# 02 produto inativado depois (mundo 2)
addcard(3); addvar(3, 3); addprod(31, 3, 3, 'Normal'); addobs(31, 31, '8.00', 'USD', '2026-11-18 10:00Z', '2026-11-18 11:00Z')
# 03 mapeamento rejeitado depois (mundo 2)
addcard(4); addvar(4, 4); addprod(41, 4, 4, 'Normal'); addobs(41, 41, '9.00', 'USD', '2026-11-18 10:00Z', '2026-11-18 11:00Z')
# 04 preço zero (a carta tem preço geral 7,00 em outra variante)
addcard(5); addvar(5, 5); addvar(105, 5); addprod(51, 5, 5, 'Holofoil'); addprod(52, 5, 105, 'Normal')
addobs(51, 51, '0.00', 'USD', '2026-11-18 10:00Z', '2026-11-18 11:00Z')
addobs(52, 52, '7.00', 'USD', '2026-11-18 10:00Z', '2026-11-18 11:00Z')
# 06 sem preço
addvar(7, 7)
# 07 fim de semana (+ observações LP e LOW mais novas, que devem ser ignoradas)
addcard(8); addvar(8, 8); addprod(81, 8, 8, 'Normal')
addobs(81, 81, '10.00', 'USD', '2026-11-22 12:00Z', '2026-11-22 12:30Z')
addobs(82, 81, '99.00', 'USD', '2026-11-23 10:00Z', '2026-11-23 10:30Z', cond=LP)
addobs(83, 81, '77.00', 'USD', '2026-11-23 10:00Z', '2026-11-23 10:30Z', ptype='LOW')
# 08 feriado (20/11, sem PTAX)
addcard(9); addvar(9, 9); addprod(91, 9, 9, 'Normal'); addobs(91, 91, '10.00', 'USD', '2026-11-20 12:00Z', '2026-11-20 12:30Z')
# 09 observação entre 21h e 24h de Brasília (data UTC já é D+1)
addcard(10); addvar(10, 10); addprod(101, 10, 10, 'Normal'); addobs(101, 101, '10.00', 'USD', '2026-11-24 01:30Z', '2026-11-24 01:40Z')
# 10/11/12 PTAX antes e depois da publicação, mesma observação
addcard(11); addvar(11, 11); addprod(111, 11, 11, 'Normal'); addobs(111, 111, '10.00', 'USD', '2026-11-19 12:00Z', '2026-11-19 13:00Z')
# 13 geral → específico
addcard(13); addvar(13, 13); addvar(113, 13); addprod(131, 13, 13, 'Holofoil'); addprod(132, 13, 113, 'Normal')
addobs(131, 131, '9.00', 'USD', '2026-11-19 23:00Z', '2026-11-19 23:30Z')
addobs(132, 132, '4.00', 'USD', '2026-11-18 10:00Z', '2026-11-18 11:00Z')
# 14 específico → geral (nova observação específica em EUR, sem câmbio)
addcard(14); addvar(14, 14); addvar(114, 14); addprod(141, 14, 14, 'Holofoil'); addprod(142, 14, 114, 'Normal')
addobs(141, 141, '6.00', 'USD', '2026-11-18 10:00Z', '2026-11-18 11:00Z')
addobs(143, 141, '7.00', 'EUR', '2026-11-23 10:00Z', '2026-11-23 11:00Z')
addobs(142, 142, '3.00', 'USD', '2026-11-18 10:00Z', '2026-11-18 11:00Z')
# 15 sem referência cambial (observação anterior à primeira PTAX)
addcard(15); addvar(15, 15); addprod(151, 15, 15, 'Normal'); addobs(151, 151, '10.00', 'USD', '2026-11-10 10:00Z', '2026-11-10 11:00Z')
# 16 preço manual em BRL; um segundo manual gravado depois
addvar(16, 16)
manuals.append((man(1), card(16), NM, '25.00', 'BRL', T('2026-11-18 10:00Z'), T('2026-11-18 10:00Z')))
manuals.append((man(2), card(16), NM, '30.00', 'BRL', T('2026-11-24 12:00Z'), T('2026-11-24 12:00Z')))
# 17 fonte inativa
addcard(17, src=S2); addvar(17, 17); addprod(171, 17, 17, 'Normal'); addobs(171, 171, '10.00', 'USD', '2026-11-18 10:00Z', '2026-11-18 11:00Z')
fx = [('5.00', '2026-11-18', 'BCB_PTAX', '2026-11-18 22:00Z'), ('5.10', '2026-11-19', 'BCB_PTAX', '2026-11-19 22:00Z'),
      ('9.99', '2026-11-19', 'OTHER', '2026-11-19 10:00Z'), ('5.30', '2026-11-23', 'BCB_PTAX', '2026-11-23 22:00Z'),
      ('5.40', '2026-11-24', 'BCB_PTAX', '2026-11-24 22:00Z')]
def values(rows): return ',\n  '.join('(' + ', '.join(r) + ')' for r in rows)
def world2():
    return f"""w2_card_condition AS (SELECT * FROM w1_card_condition), w2_pricing_source AS (SELECT * FROM w1_pricing_source),
w2_card_variant AS (SELECT * FROM w1_card_variant), w2_pricing_source_card_identity AS (SELECT * FROM w1_pricing_source_card_identity),
w2_pricing_observation AS (SELECT * FROM w1_pricing_observation), w2_pricing_fx_rate AS (SELECT * FROM w1_pricing_fx_rate),
w2_pricing_manual_price AS (SELECT * FROM w1_pricing_manual_price),
w2_pricing_card_mapping AS (SELECT id, card_id, pricing_source_id, CASE WHEN id = {mp(4)} THEN 'REJECTED' ELSE match_status END AS match_status FROM w1_pricing_card_mapping),
w2_pricing_product AS (SELECT id, pricing_card_mapping_id, pricing_source_card_identity_id, card_variant_id, source_printing_label, CASE WHEN id = {prod(31)} THEN false ELSE is_active END AS is_active FROM w1_pricing_product)"""
def world(w):
    mrows = [(i, c, src, f"'{'REJECTED' if (w == 2 and n == 4) else st}'") for n, (i, c, src, st) in mappings.items()]
    prows = [(i, m, ide, v, f"'{l}'", 'false' if (w == 2 and i == prod(31)) or not a else 'true') for (i, m, ide, v, l, a) in products]
    irows = [(idn(n), "'PRIMARY'", "'CONFIRMED'") for n in mappings]
    p = f"w{w}_"
    orows = [(o[0], o[1], o[2], f"'{o[3]}'", o[4] + '::numeric', f"'{o[5]}'", o[6], o[7]) for o in observations]
    frows = [(r[0] + '::numeric', f"date '{r[1]}'", "'USD'", "'BRL'", f"'{r[2]}'", T(r[3])) for r in fx]
    mprows = [(m[0], m[1], m[2], m[3] + '::numeric', f"'{m[4]}'", m[5], m[6]) for m in manuals]
    return f"""{p}card_condition(id, code) AS (VALUES ({NM}, 'NM'), ({LP}, 'LP')),
{p}pricing_source(id, is_active) AS (VALUES ({S}, true), ({S2}, false)),
{p}card_variant(id, card_id) AS (VALUES
  {values(variants)}),
{p}pricing_card_mapping(id, card_id, pricing_source_id, match_status) AS (VALUES
  {values(mrows)}),
{p}pricing_source_card_identity(id, identity_role, match_status) AS (VALUES
  {values(irows)}),
{p}pricing_product(id, pricing_card_mapping_id, pricing_source_card_identity_id, card_variant_id, source_printing_label, is_active) AS (VALUES
  {values(prows)}),
{p}pricing_observation(id, pricing_product_id, condition_id, price_type, price, currency_code, observed_at, created_at) AS (VALUES
  {values(orows)}),
{p}pricing_fx_rate(rate, rate_date, from_currency, to_currency, rate_source_code, created_at) AS (VALUES
  {values(frows)}),
{p}pricing_manual_price(id, card_id, condition_id, price, currency_code, observed_at, created_at) AS (VALUES
  {values(mprows)})"""
runs = {'A': '2026-11-19 21:00Z', 'B': '2026-11-19 23:00Z', 'C': '2026-11-24 03:00Z', 'D': '2026-11-25 12:00Z'}
def instance(w, k):
    s = tpl
    for t in sorted(tables, key=len, reverse=True):
        s = re.sub(r'public\.' + t + r'\b', f'w{w}_{t}', s)
    assert 'public.' not in s
    s = s.replace('(SELECT t FROM tt)', T(runs[k]))
    s = s.replace('FROM vs JOIN', f'FROM w{w}_card_variant vs JOIN')
    for name in ['asof_nm', 'asof_v', 'asof_fbcards', 'asof_cbp', 'asof_cand', 'asof_fb', 'asof']:
        s = re.sub(r'\b' + name + r'\b', f'r{w}{k}_' + name, s)
    return s
insts = [(1, 'A'), (1, 'B'), (1, 'C'), (1, 'D'), (2, 'C')]
E = []
def e(run, case, vn, has, brl, basis, origin, fxs, pl, o=None, rd=None):
    q = lambda x: 'NULL' if x is None else f"'{x}'"
    E.append((f"'{run}'", f"'{case}'", var(vn), 'true' if has else 'false', (brl + '::numeric') if brl else 'NULL::numeric',
              q(basis) + '::text', q(origin) + '::text', q(fxs) + '::text', q(pl) + '::text', o or 'NULL::uuid',
              f"date '{rd}'" if rd else 'NULL::date'))
CV = 'CONVERTED'
e('1B', '01 empate observed_at: created_at decide', 1, True, '61.20', 'VARIANT', 'AUTOMATIC', CV, 'Holofoil', obs(12), '2026-11-19')
e('1B', '01b empate observed_at+created_at: id decide', 2, True, '51.00', 'VARIANT', 'AUTOMATIC', CV, 'Holofoil', TIE_HI, '2026-11-19')
e('1C', '02a produto ativo no instante', 3, True, '40.00', 'VARIANT', 'AUTOMATIC', CV, 'Normal', obs(31), '2026-11-18')
e('2C', '02b produto inativado depois (estado sem historico)', 3, False, None, None, None, None, None)
e('1C', '03a mapeamento confirmado no instante', 4, True, '45.00', 'VARIANT', 'AUTOMATIC', CV, 'Normal', obs(41), '2026-11-18')
e('2C', '03b mapeamento rejeitado depois (estado sem historico)', 4, False, None, None, None, None, None)
e('1C', '04 preco zero: utilizavel, bloqueia o geral', 5, True, '0.00', 'VARIANT', 'AUTOMATIC', CV, 'Holofoil', obs(51), '2026-11-18')
e('1C', '06 sem preco', 7, False, None, None, None, None, None)
e('1C', '07 fim de semana (LP e LOW ignorados)', 8, True, '51.00', 'VARIANT', 'AUTOMATIC', CV, 'Normal', obs(81), '2026-11-19')
e('1C', '08 feriado 20/11', 9, True, '51.00', 'VARIANT', 'AUTOMATIC', CV, 'Normal', obs(91), '2026-11-19')
e('1C', '09a 21h-24h Brasilia no corte', 10, True, '53.00', 'VARIANT', 'AUTOMATIC', CV, 'Normal', obs(101), '2026-11-23')
e('1D', '09b mesma observacao apos a PTAX do dia', 10, True, '54.00', 'VARIANT', 'AUTOMATIC', CV, 'Normal', obs(101), '2026-11-24')
e('1A', '10 PTAX antes da publicacao (OTHER ignorada)', 11, True, '50.00', 'VARIANT', 'AUTOMATIC', CV, 'Normal', obs(111), '2026-11-18')
e('1B', '11-12 PTAX publicada: regularizacao, mesma observacao', 11, True, '51.00', 'VARIANT', 'AUTOMATIC', CV, 'Normal', obs(111), '2026-11-19')
e('1B', '13a geral antes do especifico', 13, True, '20.00', 'CARD_FALLBACK', 'AUTOMATIC', CV, 'Normal')
e('1C', '13b especifico conhecido', 13, True, '45.90', 'VARIANT', 'AUTOMATIC', CV, 'Holofoil', obs(131), '2026-11-19')
e('1B', '14a especifico utilizavel (EUR ainda desconhecida)', 14, True, '30.00', 'VARIANT', 'AUTOMATIC', CV, 'Holofoil', obs(141), '2026-11-18')
e('1C', '14b especifico sem cambio: volta ao geral', 14, True, '15.00', 'CARD_FALLBACK', 'AUTOMATIC', CV, 'Normal')
e('1C', '15 sem referencia cambial', 15, False, None, None, None, 'FX_RATE_UNAVAILABLE', 'Normal')
e('1C', '16a manual BRL conhecido', 16, True, '25.00', 'CARD_FALLBACK', 'MANUAL', CV, None)
e('1D', '16b manual posterior passa a valer', 16, True, '30.00', 'CARD_FALLBACK', 'MANUAL', CV, None)
e('1C', '17 fonte inativa', 17, False, None, None, None, None, None)
exp_cte = "expected(run, caso, card_variant_id, has_pricing, brl_amount, basis, origin, fx_status, printing_label, obs_id, rate_date) AS (VALUES\n  " + values(E) + ")"
all_runs = '\n  UNION ALL '.join(
    f"SELECT '{w}{k}'::text AS run, card_variant_id, has_pricing, brl_amount, basis, origin, fx_status, printing_label, obs_id, rate_date FROM r{w}{k}_asof"
    for w, k in insts)
q = "begin read only;\nWITH\n" + world(1) + ",\n" + world2() + ",\n" + ",\n".join(instance(w, k) for w, k in insts) + \
    ",\nobserved AS (\n  " + all_runs + "),\n" + exp_cte + """
SELECT e.caso, e.run,
  (o.card_variant_id IS NOT NULL
   AND o.has_pricing IS NOT DISTINCT FROM e.has_pricing AND o.brl_amount IS NOT DISTINCT FROM e.brl_amount
   AND o.basis IS NOT DISTINCT FROM e.basis AND o.origin IS NOT DISTINCT FROM e.origin
   AND o.fx_status IS NOT DISTINCT FROM e.fx_status AND o.printing_label IS NOT DISTINCT FROM e.printing_label
   AND (e.obs_id IS NULL OR o.obs_id = e.obs_id) AND (e.rate_date IS NULL OR o.rate_date = e.rate_date)) AS pass,
  e.brl_amount AS esperado, o.brl_amount AS observado, o.basis, o.origin, o.fx_status, o.printing_label, o.rate_date
FROM expected e LEFT JOIN observed o ON o.run = e.run AND o.card_variant_id = e.card_variant_id
ORDER BY e.caso, e.run;
commit;"""
open(base + '/harness_a1.sql', 'w').write(q)
print(len(q))
