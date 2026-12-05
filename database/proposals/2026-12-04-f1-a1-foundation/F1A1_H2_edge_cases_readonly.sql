/*
F1-A1 — H2: CASOS DE BORDA da regra de referência. O MESMO modelo do corpo de internal.f1_reference_at
(src/f1_reference_selection.tpl.sql), aplicado a mundos sintéticos em CTEs (VALUES): nenhuma tabela é lida ou escrita.
Expectativas escritas à mão a partir do contrato (05f / 3989 / get_cards_pricing_summary), não por
comparação entre implementações. Mundo 1 = estado no instante; mundo 2 = depois de inativar um produto
e rejeitar um mapeamento. Instantes: A 19/11 21h UTC · B 19/11 23h · C 24/11 03h (corte de 23/11) ·
D 25/11 12h. SOMENTE LEITURA. PASS = todas as linhas com pass = true.
*/

begin read only;
WITH
w1_card_condition(id, code) AS (VALUES (md5('a1')::uuid, 'NM'), (md5('a2')::uuid, 'LP')),
w1_pricing_source(id, is_active, updated_at) AS (VALUES (md5('b1')::uuid, true, now()), (md5('b2')::uuid, false, now())),
w1_card_variant(id, card_id) AS (VALUES
  (md5('d1')::uuid, md5('c1')::uuid),
  (md5('d2')::uuid, md5('c2')::uuid),
  (md5('d3')::uuid, md5('c3')::uuid),
  (md5('d4')::uuid, md5('c4')::uuid),
  (md5('d5')::uuid, md5('c5')::uuid),
  (md5('d105')::uuid, md5('c5')::uuid),
  (md5('d7')::uuid, md5('c7')::uuid),
  (md5('d8')::uuid, md5('c8')::uuid),
  (md5('d9')::uuid, md5('c9')::uuid),
  (md5('d10')::uuid, md5('c10')::uuid),
  (md5('d11')::uuid, md5('c11')::uuid),
  (md5('d13')::uuid, md5('c13')::uuid),
  (md5('d113')::uuid, md5('c13')::uuid),
  (md5('d14')::uuid, md5('c14')::uuid),
  (md5('d114')::uuid, md5('c14')::uuid),
  (md5('d15')::uuid, md5('c15')::uuid),
  (md5('d16')::uuid, md5('c16')::uuid),
  (md5('d17')::uuid, md5('c17')::uuid),
  (md5('d18')::uuid, md5('c18')::uuid),
  (md5('d19')::uuid, md5('c19')::uuid)),
w1_pricing_card_mapping(id, card_id, pricing_source_id, match_status) AS (VALUES
  (md5('e1')::uuid, md5('c1')::uuid, md5('b1')::uuid, 'CONFIRMED'),
  (md5('e2')::uuid, md5('c2')::uuid, md5('b1')::uuid, 'CONFIRMED'),
  (md5('e3')::uuid, md5('c3')::uuid, md5('b1')::uuid, 'CONFIRMED'),
  (md5('e4')::uuid, md5('c4')::uuid, md5('b1')::uuid, 'CONFIRMED'),
  (md5('e5')::uuid, md5('c5')::uuid, md5('b1')::uuid, 'CONFIRMED'),
  (md5('e8')::uuid, md5('c8')::uuid, md5('b1')::uuid, 'CONFIRMED'),
  (md5('e9')::uuid, md5('c9')::uuid, md5('b1')::uuid, 'CONFIRMED'),
  (md5('e10')::uuid, md5('c10')::uuid, md5('b1')::uuid, 'CONFIRMED'),
  (md5('e11')::uuid, md5('c11')::uuid, md5('b1')::uuid, 'CONFIRMED'),
  (md5('e13')::uuid, md5('c13')::uuid, md5('b1')::uuid, 'CONFIRMED'),
  (md5('e14')::uuid, md5('c14')::uuid, md5('b1')::uuid, 'CONFIRMED'),
  (md5('e15')::uuid, md5('c15')::uuid, md5('b1')::uuid, 'CONFIRMED'),
  (md5('e17')::uuid, md5('c17')::uuid, md5('b2')::uuid, 'CONFIRMED'),
  (md5('e19')::uuid, md5('c19')::uuid, md5('b1')::uuid, 'CONFIRMED')),
w1_pricing_source_card_identity(id, identity_role, match_status) AS (VALUES
  (md5('f1')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f2')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f3')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f4')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f5')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f8')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f9')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f10')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f11')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f13')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f14')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f15')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f17')::uuid, 'PRIMARY', 'CONFIRMED'),
  (md5('f19')::uuid, 'PRIMARY', 'CONFIRMED')),
w1_pricing_product(id, pricing_card_mapping_id, pricing_source_card_identity_id, card_variant_id, source_printing_label, is_active) AS (VALUES
  (md5('p11')::uuid, md5('e1')::uuid, md5('f1')::uuid, md5('d1')::uuid, 'Normal', true),
  (md5('p12')::uuid, md5('e1')::uuid, md5('f1')::uuid, md5('d1')::uuid, 'Holofoil', true),
  (md5('p21')::uuid, md5('e2')::uuid, md5('f2')::uuid, md5('d2')::uuid, 'Normal', true),
  (md5('p22')::uuid, md5('e2')::uuid, md5('f2')::uuid, md5('d2')::uuid, 'Holofoil', true),
  (md5('p31')::uuid, md5('e3')::uuid, md5('f3')::uuid, md5('d3')::uuid, 'Normal', true),
  (md5('p41')::uuid, md5('e4')::uuid, md5('f4')::uuid, md5('d4')::uuid, 'Normal', true),
  (md5('p51')::uuid, md5('e5')::uuid, md5('f5')::uuid, md5('d5')::uuid, 'Holofoil', true),
  (md5('p52')::uuid, md5('e5')::uuid, md5('f5')::uuid, md5('d105')::uuid, 'Normal', true),
  (md5('p81')::uuid, md5('e8')::uuid, md5('f8')::uuid, md5('d8')::uuid, 'Normal', true),
  (md5('p91')::uuid, md5('e9')::uuid, md5('f9')::uuid, md5('d9')::uuid, 'Normal', true),
  (md5('p101')::uuid, md5('e10')::uuid, md5('f10')::uuid, md5('d10')::uuid, 'Normal', true),
  (md5('p111')::uuid, md5('e11')::uuid, md5('f11')::uuid, md5('d11')::uuid, 'Normal', true),
  (md5('p131')::uuid, md5('e13')::uuid, md5('f13')::uuid, md5('d13')::uuid, 'Holofoil', true),
  (md5('p132')::uuid, md5('e13')::uuid, md5('f13')::uuid, md5('d113')::uuid, 'Normal', true),
  (md5('p141')::uuid, md5('e14')::uuid, md5('f14')::uuid, md5('d14')::uuid, 'Holofoil', true),
  (md5('p142')::uuid, md5('e14')::uuid, md5('f14')::uuid, md5('d114')::uuid, 'Normal', true),
  (md5('p151')::uuid, md5('e15')::uuid, md5('f15')::uuid, md5('d15')::uuid, 'Normal', true),
  (md5('p171')::uuid, md5('e17')::uuid, md5('f17')::uuid, md5('d17')::uuid, 'Normal', true),
  (md5('p191')::uuid, md5('e19')::uuid, md5('f19')::uuid, md5('d19')::uuid, 'Normal', true)),
w1_pricing_observation(id, pricing_product_id, condition_id, price_type, price, currency_code, observed_at, created_at) AS (VALUES
  (md5('o11')::uuid, md5('p11')::uuid, md5('a1')::uuid, 'MARKET', 10.00::numeric, 'USD', timestamptz '2026-11-19 15:00Z', timestamptz '2026-11-19 16:00Z'),
  (md5('o12')::uuid, md5('p12')::uuid, md5('a1')::uuid, 'MARKET', 12.00::numeric, 'USD', timestamptz '2026-11-19 15:00Z', timestamptz '2026-11-19 17:00Z'),
  (md5('tieB')::uuid, md5('p21')::uuid, md5('a1')::uuid, 'MARKET', 20.00::numeric, 'USD', timestamptz '2026-11-19 15:00Z', timestamptz '2026-11-19 16:00Z'),
  (md5('tieD')::uuid, md5('p22')::uuid, md5('a1')::uuid, 'MARKET', 10.00::numeric, 'USD', timestamptz '2026-11-19 15:00Z', timestamptz '2026-11-19 16:00Z'),
  (md5('o31')::uuid, md5('p31')::uuid, md5('a1')::uuid, 'MARKET', 8.00::numeric, 'USD', timestamptz '2026-11-18 10:00Z', timestamptz '2026-11-18 11:00Z'),
  (md5('o41')::uuid, md5('p41')::uuid, md5('a1')::uuid, 'MARKET', 9.00::numeric, 'USD', timestamptz '2026-11-18 10:00Z', timestamptz '2026-11-18 11:00Z'),
  (md5('o51')::uuid, md5('p51')::uuid, md5('a1')::uuid, 'MARKET', 0.00::numeric, 'USD', timestamptz '2026-11-18 10:00Z', timestamptz '2026-11-18 11:00Z'),
  (md5('o52')::uuid, md5('p52')::uuid, md5('a1')::uuid, 'MARKET', 7.00::numeric, 'USD', timestamptz '2026-11-18 10:00Z', timestamptz '2026-11-18 11:00Z'),
  (md5('o81')::uuid, md5('p81')::uuid, md5('a1')::uuid, 'MARKET', 10.00::numeric, 'USD', timestamptz '2026-11-22 12:00Z', timestamptz '2026-11-22 12:30Z'),
  (md5('o82')::uuid, md5('p81')::uuid, md5('a2')::uuid, 'MARKET', 99.00::numeric, 'USD', timestamptz '2026-11-23 10:00Z', timestamptz '2026-11-23 10:30Z'),
  (md5('o83')::uuid, md5('p81')::uuid, md5('a1')::uuid, 'LOW', 77.00::numeric, 'USD', timestamptz '2026-11-23 10:00Z', timestamptz '2026-11-23 10:30Z'),
  (md5('o91')::uuid, md5('p91')::uuid, md5('a1')::uuid, 'MARKET', 10.00::numeric, 'USD', timestamptz '2026-11-20 12:00Z', timestamptz '2026-11-20 12:30Z'),
  (md5('o101')::uuid, md5('p101')::uuid, md5('a1')::uuid, 'MARKET', 10.00::numeric, 'USD', timestamptz '2026-11-24 01:30Z', timestamptz '2026-11-24 01:40Z'),
  (md5('o111')::uuid, md5('p111')::uuid, md5('a1')::uuid, 'MARKET', 10.00::numeric, 'USD', timestamptz '2026-11-19 12:00Z', timestamptz '2026-11-19 13:00Z'),
  (md5('o131')::uuid, md5('p131')::uuid, md5('a1')::uuid, 'MARKET', 9.00::numeric, 'USD', timestamptz '2026-11-19 23:00Z', timestamptz '2026-11-19 23:30Z'),
  (md5('o132')::uuid, md5('p132')::uuid, md5('a1')::uuid, 'MARKET', 4.00::numeric, 'USD', timestamptz '2026-11-18 10:00Z', timestamptz '2026-11-18 11:00Z'),
  (md5('o141')::uuid, md5('p141')::uuid, md5('a1')::uuid, 'MARKET', 6.00::numeric, 'USD', timestamptz '2026-11-18 10:00Z', timestamptz '2026-11-18 11:00Z'),
  (md5('o143')::uuid, md5('p141')::uuid, md5('a1')::uuid, 'MARKET', 7.00::numeric, 'EUR', timestamptz '2026-11-23 10:00Z', timestamptz '2026-11-23 11:00Z'),
  (md5('o142')::uuid, md5('p142')::uuid, md5('a1')::uuid, 'MARKET', 3.00::numeric, 'USD', timestamptz '2026-11-18 10:00Z', timestamptz '2026-11-18 11:00Z'),
  (md5('o151')::uuid, md5('p151')::uuid, md5('a1')::uuid, 'MARKET', 10.00::numeric, 'USD', timestamptz '2026-11-10 10:00Z', timestamptz '2026-11-10 11:00Z'),
  (md5('o171')::uuid, md5('p171')::uuid, md5('a1')::uuid, 'MARKET', 10.00::numeric, 'USD', timestamptz '2026-11-18 10:00Z', timestamptz '2026-11-18 11:00Z'),
  (md5('o191')::uuid, md5('p191')::uuid, md5('a1')::uuid, 'MARKET', 5.00::numeric, 'USD', timestamptz '2026-11-18 10:00Z', timestamptz '2026-11-18 11:00Z'),
  (md5('o192')::uuid, md5('p191')::uuid, md5('a1')::uuid, 'MARKET', 6.00::numeric, 'USD', timestamptz '2026-11-23 20:00Z', timestamptz '2026-11-24 03:00Z')),
w1_pricing_fx_rate(rate, rate_date, from_currency, to_currency, rate_source_code, created_at) AS (VALUES
  (5.00::numeric, date '2026-11-18', 'USD', 'BRL', 'BCB_PTAX', timestamptz '2026-11-18 22:00Z'),
  (5.10::numeric, date '2026-11-19', 'USD', 'BRL', 'BCB_PTAX', timestamptz '2026-11-19 22:00Z'),
  (9.99::numeric, date '2026-11-19', 'USD', 'BRL', 'OTHER', timestamptz '2026-11-19 10:00Z'),
  (5.30::numeric, date '2026-11-23', 'USD', 'BRL', 'BCB_PTAX', timestamptz '2026-11-23 22:00Z'),
  (5.40::numeric, date '2026-11-24', 'USD', 'BRL', 'BCB_PTAX', timestamptz '2026-11-24 22:00Z')),
w1_pricing_manual_price(id, card_id, condition_id, price, currency_code, observed_at, created_at) AS (VALUES
  (md5('m1')::uuid, md5('c16')::uuid, md5('a1')::uuid, 25.00::numeric, 'BRL', timestamptz '2026-11-18 10:00Z', timestamptz '2026-11-18 10:00Z'),
  (md5('m2')::uuid, md5('c16')::uuid, md5('a1')::uuid, 30.00::numeric, 'BRL', timestamptz '2026-11-24 12:00Z', timestamptz '2026-11-24 12:00Z'),
  (md5('m3')::uuid, md5('c18')::uuid, md5('a1')::uuid, 4.00::numeric, 'USD', timestamptz '2026-11-19 12:00Z', timestamptz '2026-11-19 12:30Z')),
w2_card_condition AS (SELECT * FROM w1_card_condition), w2_pricing_source AS (SELECT * FROM w1_pricing_source),
w2_card_variant AS (SELECT * FROM w1_card_variant), w2_pricing_source_card_identity AS (SELECT * FROM w1_pricing_source_card_identity),
w2_pricing_observation AS (SELECT * FROM w1_pricing_observation), w2_pricing_fx_rate AS (SELECT * FROM w1_pricing_fx_rate),
w2_pricing_manual_price AS (SELECT * FROM w1_pricing_manual_price),
w2_pricing_card_mapping AS (SELECT id, card_id, pricing_source_id, CASE WHEN id = md5('e4')::uuid THEN 'REJECTED' ELSE match_status END AS match_status FROM w1_pricing_card_mapping),
w2_pricing_product AS (SELECT id, pricing_card_mapping_id, pricing_source_card_identity_id, card_variant_id, source_printing_label, CASE WHEN id = md5('p31')::uuid THEN false ELSE is_active END AS is_active FROM w1_pricing_product),
r1A_asof_nm AS (SELECT id FROM w1_card_condition WHERE code = 'NM'),
r1A_asof_v AS (
  SELECT cv.id AS card_variant_id, cv.card_id, c.price, c.currency_code, c.source_printing_label, c.observed_at, c.obs_id, c.product_id,
         (c.price IS NOT NULL AND (c.currency_code = 'BRL' OR fx.rate IS NOT NULL)) AS usable,
         CASE WHEN c.currency_code = 'BRL' THEN c.price WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS brl,
         fx.rate, fx.rate_date
    FROM w1_card_variant vs JOIN w1_card_variant cv ON cv.id = vs.id
    LEFT JOIN LATERAL (
      SELECT o.price, o.currency_code, o.observed_at, pp.source_printing_label, o.id AS obs_id, pp.id AS product_id
        FROM w1_pricing_product pp
        JOIN w1_pricing_card_mapping pcm ON pcm.id = pp.pricing_card_mapping_id AND pcm.match_status = 'CONFIRMED' AND pcm.card_id = cv.card_id
        JOIN w1_pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
        JOIN w1_pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
        CROSS JOIN LATERAL (
          SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM w1_pricing_observation po
           WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM r1A_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < timestamptz '2026-11-19 21:00Z'
           ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
       WHERE pp.card_variant_id = cv.id AND pp.is_active
       ORDER BY o.observed_at DESC, o.created_at DESC, o.id DESC LIMIT 1) c ON TRUE
    LEFT JOIN LATERAL (
      SELECT r.rate, r.rate_date FROM w1_pricing_fx_rate r
       WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-19 21:00Z'
       ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
),
r1A_asof_fbcards AS (SELECT DISTINCT card_id FROM r1A_asof_v WHERE NOT usable),
r1A_asof_cbp AS (
  SELECT DISTINCT ON (pcm.card_id, pp.source_printing_label) pcm.card_id, pp.source_printing_label, o.price, o.currency_code, o.observed_at,
         o.id AS obs_id, pp.id AS product_id
    FROM r1A_asof_fbcards f
    JOIN w1_pricing_card_mapping pcm ON pcm.card_id = f.card_id AND pcm.match_status = 'CONFIRMED'
    JOIN w1_pricing_product pp ON pp.pricing_card_mapping_id = pcm.id AND pp.is_active
         AND pp.source_printing_label IN ('Normal','Holofoil','Reverse Holofoil','Unlimited','Unlimited Holofoil','1st Edition','1st Edition Holofoil')
    JOIN w1_pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
    JOIN w1_pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
    CROSS JOIN LATERAL (
      SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM w1_pricing_observation po
       WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM r1A_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < timestamptz '2026-11-19 21:00Z'
       ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
   ORDER BY pcm.card_id, pp.source_printing_label, o.observed_at DESC, o.created_at DESC, o.id DESC
),
r1A_asof_cand AS (
  SELECT DISTINCT ON (card_id) * FROM r1A_asof_cbp
   ORDER BY card_id, CASE source_printing_label WHEN 'Normal' THEN 1 WHEN 'Holofoil' THEN 2 WHEN 'Reverse Holofoil' THEN 3 WHEN 'Unlimited' THEN 4
            WHEN 'Unlimited Holofoil' THEN 5 WHEN '1st Edition' THEN 6 WHEN '1st Edition Holofoil' THEN 7 ELSE 8 END
),
r1A_asof_fb AS (
  SELECT f.card_id,
         (c.price IS NOT NULL) AS a_has, (fx.rate IS NOT NULL) AS a_usable,
         CASE WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS a_brl, c.source_printing_label AS a_label,
         c.obs_id AS a_obs_id, c.product_id AS a_product_id, fx.rate AS a_rate, fx.rate_date AS a_rate_date,
         (mp.price IS NOT NULL) AS m_has,
         (mp.price IS NOT NULL AND (mp.currency_code = 'BRL' OR mfx.rate IS NOT NULL)) AS m_usable,
         CASE WHEN mp.price IS NULL THEN NULL WHEN mp.currency_code = 'BRL' THEN mp.price WHEN mfx.rate IS NOT NULL THEN round(mp.price * mfx.rate, 2) END AS m_brl,
         mp.id AS m_id, mfx.rate AS m_rate, mfx.rate_date AS m_rate_date
    FROM r1A_asof_fbcards f
    LEFT JOIN r1A_asof_cand c ON c.card_id = f.card_id
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM w1_pricing_fx_rate r WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL'
         AND r.rate_source_code = 'BCB_PTAX' AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-19 21:00Z'
         ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
    LEFT JOIN LATERAL (SELECT m.id, m.price, m.currency_code, m.observed_at FROM w1_pricing_manual_price m
         WHERE m.card_id = f.card_id AND m.condition_id = (SELECT id FROM r1A_asof_nm) AND m.created_at < timestamptz '2026-11-19 21:00Z'
         ORDER BY m.observed_at DESC, m.created_at DESC, m.id DESC LIMIT 1) mp ON TRUE
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM w1_pricing_fx_rate r WHERE mp.currency_code IS NOT NULL AND mp.currency_code <> 'BRL'
         AND r.from_currency = mp.currency_code AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (mp.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-19 21:00Z'
         ORDER BY r.rate_date DESC LIMIT 1) mfx ON TRUE
),
r1A_asof AS (
  SELECT v.card_variant_id, v.card_id,
    CASE WHEN v.usable THEN TRUE ELSE COALESCE(fb.a_usable OR fb.m_usable, FALSE) END AS has_pricing,
    CASE WHEN v.usable THEN v.brl WHEN fb.a_usable THEN fb.a_brl WHEN fb.m_usable THEN fb.m_brl END AS brl_amount,
    CASE WHEN v.usable THEN v.price END AS source_amount,
    CASE WHEN v.usable THEN v.currency_code END AS source_currency,
    CASE WHEN v.usable THEN 'CONVERTED'
         WHEN fb.a_usable OR fb.m_usable THEN 'CONVERTED'
         WHEN COALESCE(fb.a_has,FALSE) OR COALESCE(fb.m_has,FALSE) THEN 'FX_RATE_UNAVAILABLE'
         WHEN v.price IS NOT NULL THEN 'FX_RATE_UNAVAILABLE' END AS fx_status,
    CASE WHEN v.usable THEN v.source_printing_label ELSE fb.a_label END AS printing_label,
    CASE WHEN v.usable THEN 'VARIANT' WHEN fb.a_usable OR fb.m_usable THEN 'CARD_FALLBACK' END AS price_basis,
    CASE WHEN v.usable THEN 'AUTOMATIC' WHEN fb.a_usable THEN 'AUTOMATIC' WHEN fb.m_usable THEN 'MANUAL' END AS price_origin,
    CASE WHEN v.usable THEN v.observed_at END AS observed_at,
    CASE WHEN v.usable THEN v.obs_id WHEN fb.a_usable THEN fb.a_obs_id END AS observation_id,
    CASE WHEN v.usable THEN NULL WHEN fb.a_usable THEN NULL WHEN fb.m_usable THEN fb.m_id END AS manual_price_id,
    CASE WHEN v.usable THEN v.product_id WHEN fb.a_usable THEN fb.a_product_id END AS pricing_product_id,
    CASE WHEN v.usable THEN v.rate WHEN fb.a_usable THEN fb.a_rate WHEN fb.m_usable THEN fb.m_rate END AS fx_rate,
    CASE WHEN v.usable THEN v.rate_date WHEN fb.a_usable THEN fb.a_rate_date WHEN fb.m_usable THEN fb.m_rate_date END AS fx_rate_date
  FROM r1A_asof_v v LEFT JOIN r1A_asof_fb fb ON fb.card_id = v.card_id
),
r1B_asof_nm AS (SELECT id FROM w1_card_condition WHERE code = 'NM'),
r1B_asof_v AS (
  SELECT cv.id AS card_variant_id, cv.card_id, c.price, c.currency_code, c.source_printing_label, c.observed_at, c.obs_id, c.product_id,
         (c.price IS NOT NULL AND (c.currency_code = 'BRL' OR fx.rate IS NOT NULL)) AS usable,
         CASE WHEN c.currency_code = 'BRL' THEN c.price WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS brl,
         fx.rate, fx.rate_date
    FROM w1_card_variant vs JOIN w1_card_variant cv ON cv.id = vs.id
    LEFT JOIN LATERAL (
      SELECT o.price, o.currency_code, o.observed_at, pp.source_printing_label, o.id AS obs_id, pp.id AS product_id
        FROM w1_pricing_product pp
        JOIN w1_pricing_card_mapping pcm ON pcm.id = pp.pricing_card_mapping_id AND pcm.match_status = 'CONFIRMED' AND pcm.card_id = cv.card_id
        JOIN w1_pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
        JOIN w1_pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
        CROSS JOIN LATERAL (
          SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM w1_pricing_observation po
           WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM r1B_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < timestamptz '2026-11-19 23:00Z'
           ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
       WHERE pp.card_variant_id = cv.id AND pp.is_active
       ORDER BY o.observed_at DESC, o.created_at DESC, o.id DESC LIMIT 1) c ON TRUE
    LEFT JOIN LATERAL (
      SELECT r.rate, r.rate_date FROM w1_pricing_fx_rate r
       WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-19 23:00Z'
       ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
),
r1B_asof_fbcards AS (SELECT DISTINCT card_id FROM r1B_asof_v WHERE NOT usable),
r1B_asof_cbp AS (
  SELECT DISTINCT ON (pcm.card_id, pp.source_printing_label) pcm.card_id, pp.source_printing_label, o.price, o.currency_code, o.observed_at,
         o.id AS obs_id, pp.id AS product_id
    FROM r1B_asof_fbcards f
    JOIN w1_pricing_card_mapping pcm ON pcm.card_id = f.card_id AND pcm.match_status = 'CONFIRMED'
    JOIN w1_pricing_product pp ON pp.pricing_card_mapping_id = pcm.id AND pp.is_active
         AND pp.source_printing_label IN ('Normal','Holofoil','Reverse Holofoil','Unlimited','Unlimited Holofoil','1st Edition','1st Edition Holofoil')
    JOIN w1_pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
    JOIN w1_pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
    CROSS JOIN LATERAL (
      SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM w1_pricing_observation po
       WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM r1B_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < timestamptz '2026-11-19 23:00Z'
       ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
   ORDER BY pcm.card_id, pp.source_printing_label, o.observed_at DESC, o.created_at DESC, o.id DESC
),
r1B_asof_cand AS (
  SELECT DISTINCT ON (card_id) * FROM r1B_asof_cbp
   ORDER BY card_id, CASE source_printing_label WHEN 'Normal' THEN 1 WHEN 'Holofoil' THEN 2 WHEN 'Reverse Holofoil' THEN 3 WHEN 'Unlimited' THEN 4
            WHEN 'Unlimited Holofoil' THEN 5 WHEN '1st Edition' THEN 6 WHEN '1st Edition Holofoil' THEN 7 ELSE 8 END
),
r1B_asof_fb AS (
  SELECT f.card_id,
         (c.price IS NOT NULL) AS a_has, (fx.rate IS NOT NULL) AS a_usable,
         CASE WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS a_brl, c.source_printing_label AS a_label,
         c.obs_id AS a_obs_id, c.product_id AS a_product_id, fx.rate AS a_rate, fx.rate_date AS a_rate_date,
         (mp.price IS NOT NULL) AS m_has,
         (mp.price IS NOT NULL AND (mp.currency_code = 'BRL' OR mfx.rate IS NOT NULL)) AS m_usable,
         CASE WHEN mp.price IS NULL THEN NULL WHEN mp.currency_code = 'BRL' THEN mp.price WHEN mfx.rate IS NOT NULL THEN round(mp.price * mfx.rate, 2) END AS m_brl,
         mp.id AS m_id, mfx.rate AS m_rate, mfx.rate_date AS m_rate_date
    FROM r1B_asof_fbcards f
    LEFT JOIN r1B_asof_cand c ON c.card_id = f.card_id
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM w1_pricing_fx_rate r WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL'
         AND r.rate_source_code = 'BCB_PTAX' AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-19 23:00Z'
         ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
    LEFT JOIN LATERAL (SELECT m.id, m.price, m.currency_code, m.observed_at FROM w1_pricing_manual_price m
         WHERE m.card_id = f.card_id AND m.condition_id = (SELECT id FROM r1B_asof_nm) AND m.created_at < timestamptz '2026-11-19 23:00Z'
         ORDER BY m.observed_at DESC, m.created_at DESC, m.id DESC LIMIT 1) mp ON TRUE
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM w1_pricing_fx_rate r WHERE mp.currency_code IS NOT NULL AND mp.currency_code <> 'BRL'
         AND r.from_currency = mp.currency_code AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (mp.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-19 23:00Z'
         ORDER BY r.rate_date DESC LIMIT 1) mfx ON TRUE
),
r1B_asof AS (
  SELECT v.card_variant_id, v.card_id,
    CASE WHEN v.usable THEN TRUE ELSE COALESCE(fb.a_usable OR fb.m_usable, FALSE) END AS has_pricing,
    CASE WHEN v.usable THEN v.brl WHEN fb.a_usable THEN fb.a_brl WHEN fb.m_usable THEN fb.m_brl END AS brl_amount,
    CASE WHEN v.usable THEN v.price END AS source_amount,
    CASE WHEN v.usable THEN v.currency_code END AS source_currency,
    CASE WHEN v.usable THEN 'CONVERTED'
         WHEN fb.a_usable OR fb.m_usable THEN 'CONVERTED'
         WHEN COALESCE(fb.a_has,FALSE) OR COALESCE(fb.m_has,FALSE) THEN 'FX_RATE_UNAVAILABLE'
         WHEN v.price IS NOT NULL THEN 'FX_RATE_UNAVAILABLE' END AS fx_status,
    CASE WHEN v.usable THEN v.source_printing_label ELSE fb.a_label END AS printing_label,
    CASE WHEN v.usable THEN 'VARIANT' WHEN fb.a_usable OR fb.m_usable THEN 'CARD_FALLBACK' END AS price_basis,
    CASE WHEN v.usable THEN 'AUTOMATIC' WHEN fb.a_usable THEN 'AUTOMATIC' WHEN fb.m_usable THEN 'MANUAL' END AS price_origin,
    CASE WHEN v.usable THEN v.observed_at END AS observed_at,
    CASE WHEN v.usable THEN v.obs_id WHEN fb.a_usable THEN fb.a_obs_id END AS observation_id,
    CASE WHEN v.usable THEN NULL WHEN fb.a_usable THEN NULL WHEN fb.m_usable THEN fb.m_id END AS manual_price_id,
    CASE WHEN v.usable THEN v.product_id WHEN fb.a_usable THEN fb.a_product_id END AS pricing_product_id,
    CASE WHEN v.usable THEN v.rate WHEN fb.a_usable THEN fb.a_rate WHEN fb.m_usable THEN fb.m_rate END AS fx_rate,
    CASE WHEN v.usable THEN v.rate_date WHEN fb.a_usable THEN fb.a_rate_date WHEN fb.m_usable THEN fb.m_rate_date END AS fx_rate_date
  FROM r1B_asof_v v LEFT JOIN r1B_asof_fb fb ON fb.card_id = v.card_id
),
r1C_asof_nm AS (SELECT id FROM w1_card_condition WHERE code = 'NM'),
r1C_asof_v AS (
  SELECT cv.id AS card_variant_id, cv.card_id, c.price, c.currency_code, c.source_printing_label, c.observed_at, c.obs_id, c.product_id,
         (c.price IS NOT NULL AND (c.currency_code = 'BRL' OR fx.rate IS NOT NULL)) AS usable,
         CASE WHEN c.currency_code = 'BRL' THEN c.price WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS brl,
         fx.rate, fx.rate_date
    FROM w1_card_variant vs JOIN w1_card_variant cv ON cv.id = vs.id
    LEFT JOIN LATERAL (
      SELECT o.price, o.currency_code, o.observed_at, pp.source_printing_label, o.id AS obs_id, pp.id AS product_id
        FROM w1_pricing_product pp
        JOIN w1_pricing_card_mapping pcm ON pcm.id = pp.pricing_card_mapping_id AND pcm.match_status = 'CONFIRMED' AND pcm.card_id = cv.card_id
        JOIN w1_pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
        JOIN w1_pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
        CROSS JOIN LATERAL (
          SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM w1_pricing_observation po
           WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM r1C_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < timestamptz '2026-11-24 03:00Z'
           ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
       WHERE pp.card_variant_id = cv.id AND pp.is_active
       ORDER BY o.observed_at DESC, o.created_at DESC, o.id DESC LIMIT 1) c ON TRUE
    LEFT JOIN LATERAL (
      SELECT r.rate, r.rate_date FROM w1_pricing_fx_rate r
       WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-24 03:00Z'
       ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
),
r1C_asof_fbcards AS (SELECT DISTINCT card_id FROM r1C_asof_v WHERE NOT usable),
r1C_asof_cbp AS (
  SELECT DISTINCT ON (pcm.card_id, pp.source_printing_label) pcm.card_id, pp.source_printing_label, o.price, o.currency_code, o.observed_at,
         o.id AS obs_id, pp.id AS product_id
    FROM r1C_asof_fbcards f
    JOIN w1_pricing_card_mapping pcm ON pcm.card_id = f.card_id AND pcm.match_status = 'CONFIRMED'
    JOIN w1_pricing_product pp ON pp.pricing_card_mapping_id = pcm.id AND pp.is_active
         AND pp.source_printing_label IN ('Normal','Holofoil','Reverse Holofoil','Unlimited','Unlimited Holofoil','1st Edition','1st Edition Holofoil')
    JOIN w1_pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
    JOIN w1_pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
    CROSS JOIN LATERAL (
      SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM w1_pricing_observation po
       WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM r1C_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < timestamptz '2026-11-24 03:00Z'
       ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
   ORDER BY pcm.card_id, pp.source_printing_label, o.observed_at DESC, o.created_at DESC, o.id DESC
),
r1C_asof_cand AS (
  SELECT DISTINCT ON (card_id) * FROM r1C_asof_cbp
   ORDER BY card_id, CASE source_printing_label WHEN 'Normal' THEN 1 WHEN 'Holofoil' THEN 2 WHEN 'Reverse Holofoil' THEN 3 WHEN 'Unlimited' THEN 4
            WHEN 'Unlimited Holofoil' THEN 5 WHEN '1st Edition' THEN 6 WHEN '1st Edition Holofoil' THEN 7 ELSE 8 END
),
r1C_asof_fb AS (
  SELECT f.card_id,
         (c.price IS NOT NULL) AS a_has, (fx.rate IS NOT NULL) AS a_usable,
         CASE WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS a_brl, c.source_printing_label AS a_label,
         c.obs_id AS a_obs_id, c.product_id AS a_product_id, fx.rate AS a_rate, fx.rate_date AS a_rate_date,
         (mp.price IS NOT NULL) AS m_has,
         (mp.price IS NOT NULL AND (mp.currency_code = 'BRL' OR mfx.rate IS NOT NULL)) AS m_usable,
         CASE WHEN mp.price IS NULL THEN NULL WHEN mp.currency_code = 'BRL' THEN mp.price WHEN mfx.rate IS NOT NULL THEN round(mp.price * mfx.rate, 2) END AS m_brl,
         mp.id AS m_id, mfx.rate AS m_rate, mfx.rate_date AS m_rate_date
    FROM r1C_asof_fbcards f
    LEFT JOIN r1C_asof_cand c ON c.card_id = f.card_id
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM w1_pricing_fx_rate r WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL'
         AND r.rate_source_code = 'BCB_PTAX' AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-24 03:00Z'
         ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
    LEFT JOIN LATERAL (SELECT m.id, m.price, m.currency_code, m.observed_at FROM w1_pricing_manual_price m
         WHERE m.card_id = f.card_id AND m.condition_id = (SELECT id FROM r1C_asof_nm) AND m.created_at < timestamptz '2026-11-24 03:00Z'
         ORDER BY m.observed_at DESC, m.created_at DESC, m.id DESC LIMIT 1) mp ON TRUE
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM w1_pricing_fx_rate r WHERE mp.currency_code IS NOT NULL AND mp.currency_code <> 'BRL'
         AND r.from_currency = mp.currency_code AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (mp.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-24 03:00Z'
         ORDER BY r.rate_date DESC LIMIT 1) mfx ON TRUE
),
r1C_asof AS (
  SELECT v.card_variant_id, v.card_id,
    CASE WHEN v.usable THEN TRUE ELSE COALESCE(fb.a_usable OR fb.m_usable, FALSE) END AS has_pricing,
    CASE WHEN v.usable THEN v.brl WHEN fb.a_usable THEN fb.a_brl WHEN fb.m_usable THEN fb.m_brl END AS brl_amount,
    CASE WHEN v.usable THEN v.price END AS source_amount,
    CASE WHEN v.usable THEN v.currency_code END AS source_currency,
    CASE WHEN v.usable THEN 'CONVERTED'
         WHEN fb.a_usable OR fb.m_usable THEN 'CONVERTED'
         WHEN COALESCE(fb.a_has,FALSE) OR COALESCE(fb.m_has,FALSE) THEN 'FX_RATE_UNAVAILABLE'
         WHEN v.price IS NOT NULL THEN 'FX_RATE_UNAVAILABLE' END AS fx_status,
    CASE WHEN v.usable THEN v.source_printing_label ELSE fb.a_label END AS printing_label,
    CASE WHEN v.usable THEN 'VARIANT' WHEN fb.a_usable OR fb.m_usable THEN 'CARD_FALLBACK' END AS price_basis,
    CASE WHEN v.usable THEN 'AUTOMATIC' WHEN fb.a_usable THEN 'AUTOMATIC' WHEN fb.m_usable THEN 'MANUAL' END AS price_origin,
    CASE WHEN v.usable THEN v.observed_at END AS observed_at,
    CASE WHEN v.usable THEN v.obs_id WHEN fb.a_usable THEN fb.a_obs_id END AS observation_id,
    CASE WHEN v.usable THEN NULL WHEN fb.a_usable THEN NULL WHEN fb.m_usable THEN fb.m_id END AS manual_price_id,
    CASE WHEN v.usable THEN v.product_id WHEN fb.a_usable THEN fb.a_product_id END AS pricing_product_id,
    CASE WHEN v.usable THEN v.rate WHEN fb.a_usable THEN fb.a_rate WHEN fb.m_usable THEN fb.m_rate END AS fx_rate,
    CASE WHEN v.usable THEN v.rate_date WHEN fb.a_usable THEN fb.a_rate_date WHEN fb.m_usable THEN fb.m_rate_date END AS fx_rate_date
  FROM r1C_asof_v v LEFT JOIN r1C_asof_fb fb ON fb.card_id = v.card_id
),
r1D_asof_nm AS (SELECT id FROM w1_card_condition WHERE code = 'NM'),
r1D_asof_v AS (
  SELECT cv.id AS card_variant_id, cv.card_id, c.price, c.currency_code, c.source_printing_label, c.observed_at, c.obs_id, c.product_id,
         (c.price IS NOT NULL AND (c.currency_code = 'BRL' OR fx.rate IS NOT NULL)) AS usable,
         CASE WHEN c.currency_code = 'BRL' THEN c.price WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS brl,
         fx.rate, fx.rate_date
    FROM w1_card_variant vs JOIN w1_card_variant cv ON cv.id = vs.id
    LEFT JOIN LATERAL (
      SELECT o.price, o.currency_code, o.observed_at, pp.source_printing_label, o.id AS obs_id, pp.id AS product_id
        FROM w1_pricing_product pp
        JOIN w1_pricing_card_mapping pcm ON pcm.id = pp.pricing_card_mapping_id AND pcm.match_status = 'CONFIRMED' AND pcm.card_id = cv.card_id
        JOIN w1_pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
        JOIN w1_pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
        CROSS JOIN LATERAL (
          SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM w1_pricing_observation po
           WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM r1D_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < timestamptz '2026-11-25 12:00Z'
           ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
       WHERE pp.card_variant_id = cv.id AND pp.is_active
       ORDER BY o.observed_at DESC, o.created_at DESC, o.id DESC LIMIT 1) c ON TRUE
    LEFT JOIN LATERAL (
      SELECT r.rate, r.rate_date FROM w1_pricing_fx_rate r
       WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-25 12:00Z'
       ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
),
r1D_asof_fbcards AS (SELECT DISTINCT card_id FROM r1D_asof_v WHERE NOT usable),
r1D_asof_cbp AS (
  SELECT DISTINCT ON (pcm.card_id, pp.source_printing_label) pcm.card_id, pp.source_printing_label, o.price, o.currency_code, o.observed_at,
         o.id AS obs_id, pp.id AS product_id
    FROM r1D_asof_fbcards f
    JOIN w1_pricing_card_mapping pcm ON pcm.card_id = f.card_id AND pcm.match_status = 'CONFIRMED'
    JOIN w1_pricing_product pp ON pp.pricing_card_mapping_id = pcm.id AND pp.is_active
         AND pp.source_printing_label IN ('Normal','Holofoil','Reverse Holofoil','Unlimited','Unlimited Holofoil','1st Edition','1st Edition Holofoil')
    JOIN w1_pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
    JOIN w1_pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
    CROSS JOIN LATERAL (
      SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM w1_pricing_observation po
       WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM r1D_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < timestamptz '2026-11-25 12:00Z'
       ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
   ORDER BY pcm.card_id, pp.source_printing_label, o.observed_at DESC, o.created_at DESC, o.id DESC
),
r1D_asof_cand AS (
  SELECT DISTINCT ON (card_id) * FROM r1D_asof_cbp
   ORDER BY card_id, CASE source_printing_label WHEN 'Normal' THEN 1 WHEN 'Holofoil' THEN 2 WHEN 'Reverse Holofoil' THEN 3 WHEN 'Unlimited' THEN 4
            WHEN 'Unlimited Holofoil' THEN 5 WHEN '1st Edition' THEN 6 WHEN '1st Edition Holofoil' THEN 7 ELSE 8 END
),
r1D_asof_fb AS (
  SELECT f.card_id,
         (c.price IS NOT NULL) AS a_has, (fx.rate IS NOT NULL) AS a_usable,
         CASE WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS a_brl, c.source_printing_label AS a_label,
         c.obs_id AS a_obs_id, c.product_id AS a_product_id, fx.rate AS a_rate, fx.rate_date AS a_rate_date,
         (mp.price IS NOT NULL) AS m_has,
         (mp.price IS NOT NULL AND (mp.currency_code = 'BRL' OR mfx.rate IS NOT NULL)) AS m_usable,
         CASE WHEN mp.price IS NULL THEN NULL WHEN mp.currency_code = 'BRL' THEN mp.price WHEN mfx.rate IS NOT NULL THEN round(mp.price * mfx.rate, 2) END AS m_brl,
         mp.id AS m_id, mfx.rate AS m_rate, mfx.rate_date AS m_rate_date
    FROM r1D_asof_fbcards f
    LEFT JOIN r1D_asof_cand c ON c.card_id = f.card_id
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM w1_pricing_fx_rate r WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL'
         AND r.rate_source_code = 'BCB_PTAX' AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-25 12:00Z'
         ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
    LEFT JOIN LATERAL (SELECT m.id, m.price, m.currency_code, m.observed_at FROM w1_pricing_manual_price m
         WHERE m.card_id = f.card_id AND m.condition_id = (SELECT id FROM r1D_asof_nm) AND m.created_at < timestamptz '2026-11-25 12:00Z'
         ORDER BY m.observed_at DESC, m.created_at DESC, m.id DESC LIMIT 1) mp ON TRUE
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM w1_pricing_fx_rate r WHERE mp.currency_code IS NOT NULL AND mp.currency_code <> 'BRL'
         AND r.from_currency = mp.currency_code AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (mp.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-25 12:00Z'
         ORDER BY r.rate_date DESC LIMIT 1) mfx ON TRUE
),
r1D_asof AS (
  SELECT v.card_variant_id, v.card_id,
    CASE WHEN v.usable THEN TRUE ELSE COALESCE(fb.a_usable OR fb.m_usable, FALSE) END AS has_pricing,
    CASE WHEN v.usable THEN v.brl WHEN fb.a_usable THEN fb.a_brl WHEN fb.m_usable THEN fb.m_brl END AS brl_amount,
    CASE WHEN v.usable THEN v.price END AS source_amount,
    CASE WHEN v.usable THEN v.currency_code END AS source_currency,
    CASE WHEN v.usable THEN 'CONVERTED'
         WHEN fb.a_usable OR fb.m_usable THEN 'CONVERTED'
         WHEN COALESCE(fb.a_has,FALSE) OR COALESCE(fb.m_has,FALSE) THEN 'FX_RATE_UNAVAILABLE'
         WHEN v.price IS NOT NULL THEN 'FX_RATE_UNAVAILABLE' END AS fx_status,
    CASE WHEN v.usable THEN v.source_printing_label ELSE fb.a_label END AS printing_label,
    CASE WHEN v.usable THEN 'VARIANT' WHEN fb.a_usable OR fb.m_usable THEN 'CARD_FALLBACK' END AS price_basis,
    CASE WHEN v.usable THEN 'AUTOMATIC' WHEN fb.a_usable THEN 'AUTOMATIC' WHEN fb.m_usable THEN 'MANUAL' END AS price_origin,
    CASE WHEN v.usable THEN v.observed_at END AS observed_at,
    CASE WHEN v.usable THEN v.obs_id WHEN fb.a_usable THEN fb.a_obs_id END AS observation_id,
    CASE WHEN v.usable THEN NULL WHEN fb.a_usable THEN NULL WHEN fb.m_usable THEN fb.m_id END AS manual_price_id,
    CASE WHEN v.usable THEN v.product_id WHEN fb.a_usable THEN fb.a_product_id END AS pricing_product_id,
    CASE WHEN v.usable THEN v.rate WHEN fb.a_usable THEN fb.a_rate WHEN fb.m_usable THEN fb.m_rate END AS fx_rate,
    CASE WHEN v.usable THEN v.rate_date WHEN fb.a_usable THEN fb.a_rate_date WHEN fb.m_usable THEN fb.m_rate_date END AS fx_rate_date
  FROM r1D_asof_v v LEFT JOIN r1D_asof_fb fb ON fb.card_id = v.card_id
),
r2C_asof_nm AS (SELECT id FROM w2_card_condition WHERE code = 'NM'),
r2C_asof_v AS (
  SELECT cv.id AS card_variant_id, cv.card_id, c.price, c.currency_code, c.source_printing_label, c.observed_at, c.obs_id, c.product_id,
         (c.price IS NOT NULL AND (c.currency_code = 'BRL' OR fx.rate IS NOT NULL)) AS usable,
         CASE WHEN c.currency_code = 'BRL' THEN c.price WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS brl,
         fx.rate, fx.rate_date
    FROM w2_card_variant vs JOIN w2_card_variant cv ON cv.id = vs.id
    LEFT JOIN LATERAL (
      SELECT o.price, o.currency_code, o.observed_at, pp.source_printing_label, o.id AS obs_id, pp.id AS product_id
        FROM w2_pricing_product pp
        JOIN w2_pricing_card_mapping pcm ON pcm.id = pp.pricing_card_mapping_id AND pcm.match_status = 'CONFIRMED' AND pcm.card_id = cv.card_id
        JOIN w2_pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
        JOIN w2_pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
        CROSS JOIN LATERAL (
          SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM w2_pricing_observation po
           WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM r2C_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < timestamptz '2026-11-24 03:00Z'
           ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
       WHERE pp.card_variant_id = cv.id AND pp.is_active
       ORDER BY o.observed_at DESC, o.created_at DESC, o.id DESC LIMIT 1) c ON TRUE
    LEFT JOIN LATERAL (
      SELECT r.rate, r.rate_date FROM w2_pricing_fx_rate r
       WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-24 03:00Z'
       ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
),
r2C_asof_fbcards AS (SELECT DISTINCT card_id FROM r2C_asof_v WHERE NOT usable),
r2C_asof_cbp AS (
  SELECT DISTINCT ON (pcm.card_id, pp.source_printing_label) pcm.card_id, pp.source_printing_label, o.price, o.currency_code, o.observed_at,
         o.id AS obs_id, pp.id AS product_id
    FROM r2C_asof_fbcards f
    JOIN w2_pricing_card_mapping pcm ON pcm.card_id = f.card_id AND pcm.match_status = 'CONFIRMED'
    JOIN w2_pricing_product pp ON pp.pricing_card_mapping_id = pcm.id AND pp.is_active
         AND pp.source_printing_label IN ('Normal','Holofoil','Reverse Holofoil','Unlimited','Unlimited Holofoil','1st Edition','1st Edition Holofoil')
    JOIN w2_pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
    JOIN w2_pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
    CROSS JOIN LATERAL (
      SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM w2_pricing_observation po
       WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM r2C_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < timestamptz '2026-11-24 03:00Z'
       ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
   ORDER BY pcm.card_id, pp.source_printing_label, o.observed_at DESC, o.created_at DESC, o.id DESC
),
r2C_asof_cand AS (
  SELECT DISTINCT ON (card_id) * FROM r2C_asof_cbp
   ORDER BY card_id, CASE source_printing_label WHEN 'Normal' THEN 1 WHEN 'Holofoil' THEN 2 WHEN 'Reverse Holofoil' THEN 3 WHEN 'Unlimited' THEN 4
            WHEN 'Unlimited Holofoil' THEN 5 WHEN '1st Edition' THEN 6 WHEN '1st Edition Holofoil' THEN 7 ELSE 8 END
),
r2C_asof_fb AS (
  SELECT f.card_id,
         (c.price IS NOT NULL) AS a_has, (fx.rate IS NOT NULL) AS a_usable,
         CASE WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS a_brl, c.source_printing_label AS a_label,
         c.obs_id AS a_obs_id, c.product_id AS a_product_id, fx.rate AS a_rate, fx.rate_date AS a_rate_date,
         (mp.price IS NOT NULL) AS m_has,
         (mp.price IS NOT NULL AND (mp.currency_code = 'BRL' OR mfx.rate IS NOT NULL)) AS m_usable,
         CASE WHEN mp.price IS NULL THEN NULL WHEN mp.currency_code = 'BRL' THEN mp.price WHEN mfx.rate IS NOT NULL THEN round(mp.price * mfx.rate, 2) END AS m_brl,
         mp.id AS m_id, mfx.rate AS m_rate, mfx.rate_date AS m_rate_date
    FROM r2C_asof_fbcards f
    LEFT JOIN r2C_asof_cand c ON c.card_id = f.card_id
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM w2_pricing_fx_rate r WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL'
         AND r.rate_source_code = 'BCB_PTAX' AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-24 03:00Z'
         ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
    LEFT JOIN LATERAL (SELECT m.id, m.price, m.currency_code, m.observed_at FROM w2_pricing_manual_price m
         WHERE m.card_id = f.card_id AND m.condition_id = (SELECT id FROM r2C_asof_nm) AND m.created_at < timestamptz '2026-11-24 03:00Z'
         ORDER BY m.observed_at DESC, m.created_at DESC, m.id DESC LIMIT 1) mp ON TRUE
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM w2_pricing_fx_rate r WHERE mp.currency_code IS NOT NULL AND mp.currency_code <> 'BRL'
         AND r.from_currency = mp.currency_code AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (mp.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < timestamptz '2026-11-24 03:00Z'
         ORDER BY r.rate_date DESC LIMIT 1) mfx ON TRUE
),
r2C_asof AS (
  SELECT v.card_variant_id, v.card_id,
    CASE WHEN v.usable THEN TRUE ELSE COALESCE(fb.a_usable OR fb.m_usable, FALSE) END AS has_pricing,
    CASE WHEN v.usable THEN v.brl WHEN fb.a_usable THEN fb.a_brl WHEN fb.m_usable THEN fb.m_brl END AS brl_amount,
    CASE WHEN v.usable THEN v.price END AS source_amount,
    CASE WHEN v.usable THEN v.currency_code END AS source_currency,
    CASE WHEN v.usable THEN 'CONVERTED'
         WHEN fb.a_usable OR fb.m_usable THEN 'CONVERTED'
         WHEN COALESCE(fb.a_has,FALSE) OR COALESCE(fb.m_has,FALSE) THEN 'FX_RATE_UNAVAILABLE'
         WHEN v.price IS NOT NULL THEN 'FX_RATE_UNAVAILABLE' END AS fx_status,
    CASE WHEN v.usable THEN v.source_printing_label ELSE fb.a_label END AS printing_label,
    CASE WHEN v.usable THEN 'VARIANT' WHEN fb.a_usable OR fb.m_usable THEN 'CARD_FALLBACK' END AS price_basis,
    CASE WHEN v.usable THEN 'AUTOMATIC' WHEN fb.a_usable THEN 'AUTOMATIC' WHEN fb.m_usable THEN 'MANUAL' END AS price_origin,
    CASE WHEN v.usable THEN v.observed_at END AS observed_at,
    CASE WHEN v.usable THEN v.obs_id WHEN fb.a_usable THEN fb.a_obs_id END AS observation_id,
    CASE WHEN v.usable THEN NULL WHEN fb.a_usable THEN NULL WHEN fb.m_usable THEN fb.m_id END AS manual_price_id,
    CASE WHEN v.usable THEN v.product_id WHEN fb.a_usable THEN fb.a_product_id END AS pricing_product_id,
    CASE WHEN v.usable THEN v.rate WHEN fb.a_usable THEN fb.a_rate WHEN fb.m_usable THEN fb.m_rate END AS fx_rate,
    CASE WHEN v.usable THEN v.rate_date WHEN fb.a_usable THEN fb.a_rate_date WHEN fb.m_usable THEN fb.m_rate_date END AS fx_rate_date
  FROM r2C_asof_v v LEFT JOIN r2C_asof_fb fb ON fb.card_id = v.card_id
),
observed AS (
  SELECT '1A'::text AS run, card_variant_id, has_pricing, brl_amount, price_basis, price_origin, fx_status, printing_label, observation_id, fx_rate_date, manual_price_id, fx_rate FROM r1A_asof
  UNION ALL SELECT '1B'::text AS run, card_variant_id, has_pricing, brl_amount, price_basis, price_origin, fx_status, printing_label, observation_id, fx_rate_date, manual_price_id, fx_rate FROM r1B_asof
  UNION ALL SELECT '1C'::text AS run, card_variant_id, has_pricing, brl_amount, price_basis, price_origin, fx_status, printing_label, observation_id, fx_rate_date, manual_price_id, fx_rate FROM r1C_asof
  UNION ALL SELECT '1D'::text AS run, card_variant_id, has_pricing, brl_amount, price_basis, price_origin, fx_status, printing_label, observation_id, fx_rate_date, manual_price_id, fx_rate FROM r1D_asof
  UNION ALL SELECT '2C'::text AS run, card_variant_id, has_pricing, brl_amount, price_basis, price_origin, fx_status, printing_label, observation_id, fx_rate_date, manual_price_id, fx_rate FROM r2C_asof),
expected(run, caso, card_variant_id, has_pricing, brl_amount, basis, origin, fx_status, printing_label, obs_id, rate_date, manual_id, rate) AS (VALUES
  ('1B', '01 empate observed_at: created_at decide', md5('d1')::uuid, true, 61.20::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Holofoil'::text, md5('o12')::uuid, date '2026-11-19', NULL::uuid, 5.10::numeric),
  ('1B', '01b empate observed_at+created_at: id decide', md5('d2')::uuid, true, 51.00::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Holofoil'::text, md5('tieD')::uuid, date '2026-11-19', NULL::uuid, NULL::numeric),
  ('1C', '02a produto ativo no instante', md5('d3')::uuid, true, 40.00::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Normal'::text, md5('o31')::uuid, date '2026-11-18', NULL::uuid, NULL::numeric),
  ('2C', '02b produto inativado depois (estado sem historico)', md5('d3')::uuid, false, NULL::numeric, NULL::text, NULL::text, NULL::text, NULL::text, NULL::uuid, NULL::date, NULL::uuid, NULL::numeric),
  ('1C', '03a mapeamento confirmado no instante', md5('d4')::uuid, true, 45.00::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Normal'::text, md5('o41')::uuid, date '2026-11-18', NULL::uuid, NULL::numeric),
  ('2C', '03b mapeamento rejeitado depois (estado sem historico)', md5('d4')::uuid, false, NULL::numeric, NULL::text, NULL::text, NULL::text, NULL::text, NULL::uuid, NULL::date, NULL::uuid, NULL::numeric),
  ('1C', '04 preco zero: utilizavel, bloqueia o geral', md5('d5')::uuid, true, 0.00::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Holofoil'::text, md5('o51')::uuid, date '2026-11-18', NULL::uuid, NULL::numeric),
  ('1C', '06 sem preco', md5('d7')::uuid, false, NULL::numeric, NULL::text, NULL::text, NULL::text, NULL::text, NULL::uuid, NULL::date, NULL::uuid, NULL::numeric),
  ('1C', '07 fim de semana (LP e LOW ignorados)', md5('d8')::uuid, true, 51.00::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Normal'::text, md5('o81')::uuid, date '2026-11-19', NULL::uuid, NULL::numeric),
  ('1C', '08 feriado 20/11', md5('d9')::uuid, true, 51.00::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Normal'::text, md5('o91')::uuid, date '2026-11-19', NULL::uuid, NULL::numeric),
  ('1C', '09a 21h-24h Brasilia no corte', md5('d10')::uuid, true, 53.00::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Normal'::text, md5('o101')::uuid, date '2026-11-23', NULL::uuid, 5.30::numeric),
  ('1D', '09b mesma observacao apos a PTAX do dia', md5('d10')::uuid, true, 54.00::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Normal'::text, md5('o101')::uuid, date '2026-11-24', NULL::uuid, 5.40::numeric),
  ('1A', '10 PTAX antes da publicacao (OTHER ignorada)', md5('d11')::uuid, true, 50.00::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Normal'::text, md5('o111')::uuid, date '2026-11-18', NULL::uuid, NULL::numeric),
  ('1B', '11-12 PTAX publicada: regularizacao, mesma observacao', md5('d11')::uuid, true, 51.00::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Normal'::text, md5('o111')::uuid, date '2026-11-19', NULL::uuid, NULL::numeric),
  ('1B', '13a geral antes do especifico (fonte e taxa do geral gravadas)', md5('d13')::uuid, true, 20.00::numeric, 'CARD_FALLBACK'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Normal'::text, md5('o132')::uuid, date '2026-11-18', NULL::uuid, 5.00::numeric),
  ('1C', '13b especifico conhecido', md5('d13')::uuid, true, 45.90::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Holofoil'::text, md5('o131')::uuid, date '2026-11-19', NULL::uuid, NULL::numeric),
  ('1B', '14a especifico utilizavel (EUR ainda desconhecida)', md5('d14')::uuid, true, 30.00::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Holofoil'::text, md5('o141')::uuid, date '2026-11-18', NULL::uuid, NULL::numeric),
  ('1C', '14b especifico sem cambio: volta ao geral', md5('d14')::uuid, true, 15.00::numeric, 'CARD_FALLBACK'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Normal'::text, md5('o142')::uuid, date '2026-11-18', NULL::uuid, NULL::numeric),
  ('1C', '15 sem referencia cambial', md5('d15')::uuid, false, NULL::numeric, NULL::text, NULL::text, 'FX_RATE_UNAVAILABLE'::text, 'Normal'::text, NULL::uuid, NULL::date, NULL::uuid, NULL::numeric),
  ('1C', '16a manual BRL conhecido', md5('d16')::uuid, true, 25.00::numeric, 'CARD_FALLBACK'::text, 'MANUAL'::text, 'CONVERTED'::text, NULL::text, NULL::uuid, NULL::date, md5('m1')::uuid, NULL::numeric),
  ('1D', '16b manual posterior passa a valer', md5('d16')::uuid, true, 30.00::numeric, 'CARD_FALLBACK'::text, 'MANUAL'::text, 'CONVERTED'::text, NULL::text, NULL::uuid, NULL::date, md5('m2')::uuid, NULL::numeric),
  ('1C', '17 fonte inativa', md5('d17')::uuid, false, NULL::numeric, NULL::text, NULL::text, NULL::text, NULL::text, NULL::uuid, NULL::date, NULL::uuid, NULL::numeric),
  ('1C', '18 manual em USD convertido pela PTAX da observacao', md5('d18')::uuid, true, 20.40::numeric, 'CARD_FALLBACK'::text, 'MANUAL'::text, 'CONVERTED'::text, NULL::text, NULL::uuid, date '2026-11-19', md5('m3')::uuid, 5.10::numeric),
  ('1C', '19 gravada exatamente no instante: ainda desconhecida', md5('d19')::uuid, true, 25.00::numeric, 'VARIANT'::text, 'AUTOMATIC'::text, 'CONVERTED'::text, 'Normal'::text, md5('o191')::uuid, date '2026-11-18', NULL::uuid, NULL::numeric))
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
