/*
F1-A1 — H4: LIQUIDAÇÃO da PTAX em dados reais. Avalia a regra (mesmo modelo da função) 1 minuto antes
e 1 minuto depois da gravação da PTAX mais recente; toda variante que mudou precisa ser explicada por
uma observação nova (gravada entre os dois instantes) ou pela própria PTAX (mesma observação, taxa
nova). SOMENTE LEITURA. PASS = inexplicadas = 0 e liquidadas > 0 quando houver PTAX nova.
*/

begin read only;
WITH
ptax AS (SELECT r.created_at - interval '1 minute' AS antes, r.created_at + interval '1 minute' AS depois, r.rate_date
         FROM public.pricing_fx_rate r WHERE r.rate_source_code = 'BCB_PTAX' ORDER BY r.created_at DESC LIMIT 1),
a_asof_nm AS (SELECT id FROM public.card_condition WHERE code = 'NM'),
a_asof_v AS (
  SELECT cv.id AS card_variant_id, cv.card_id, c.price, c.currency_code, c.source_printing_label, c.observed_at, c.obs_id, c.product_id,
         (c.price IS NOT NULL AND (c.currency_code = 'BRL' OR fx.rate IS NOT NULL)) AS usable,
         CASE WHEN c.currency_code = 'BRL' THEN c.price WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS brl,
         fx.rate, fx.rate_date
    FROM (SELECT x.id FROM public.card_variant x) vs JOIN public.card_variant cv ON cv.id = vs.id
    LEFT JOIN LATERAL (
      SELECT o.price, o.currency_code, o.observed_at, pp.source_printing_label, o.id AS obs_id, pp.id AS product_id
        FROM public.pricing_product pp
        JOIN public.pricing_card_mapping pcm ON pcm.id = pp.pricing_card_mapping_id AND pcm.match_status = 'CONFIRMED' AND pcm.card_id = cv.card_id
        JOIN public.pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
        JOIN public.pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
        CROSS JOIN LATERAL (
          SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM public.pricing_observation po
           WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM a_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < (SELECT p.antes FROM ptax p)
           ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
       WHERE pp.card_variant_id = cv.id AND pp.is_active
       ORDER BY o.observed_at DESC, o.created_at DESC, o.id DESC LIMIT 1) c ON TRUE
    LEFT JOIN LATERAL (
      SELECT r.rate, r.rate_date FROM public.pricing_fx_rate r
       WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < (SELECT p.antes FROM ptax p)
       ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
),
a_asof_fbcards AS (SELECT DISTINCT card_id FROM a_asof_v WHERE NOT usable),
a_asof_cbp AS (
  SELECT DISTINCT ON (pcm.card_id, pp.source_printing_label) pcm.card_id, pp.source_printing_label, o.price, o.currency_code, o.observed_at,
         o.id AS obs_id, pp.id AS product_id
    FROM a_asof_fbcards f
    JOIN public.pricing_card_mapping pcm ON pcm.card_id = f.card_id AND pcm.match_status = 'CONFIRMED'
    JOIN public.pricing_product pp ON pp.pricing_card_mapping_id = pcm.id AND pp.is_active
         AND pp.source_printing_label IN ('Normal','Holofoil','Reverse Holofoil','Unlimited','Unlimited Holofoil','1st Edition','1st Edition Holofoil')
    JOIN public.pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
    JOIN public.pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
    CROSS JOIN LATERAL (
      SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM public.pricing_observation po
       WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM a_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < (SELECT p.antes FROM ptax p)
       ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
   ORDER BY pcm.card_id, pp.source_printing_label, o.observed_at DESC, o.created_at DESC, o.id DESC
),
a_asof_cand AS (
  SELECT DISTINCT ON (card_id) * FROM a_asof_cbp
   ORDER BY card_id, CASE source_printing_label WHEN 'Normal' THEN 1 WHEN 'Holofoil' THEN 2 WHEN 'Reverse Holofoil' THEN 3 WHEN 'Unlimited' THEN 4
            WHEN 'Unlimited Holofoil' THEN 5 WHEN '1st Edition' THEN 6 WHEN '1st Edition Holofoil' THEN 7 ELSE 8 END
),
a_asof_fb AS (
  SELECT f.card_id,
         (c.price IS NOT NULL) AS a_has, (fx.rate IS NOT NULL) AS a_usable,
         CASE WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS a_brl, c.source_printing_label AS a_label,
         c.obs_id AS a_obs_id, c.product_id AS a_product_id, fx.rate AS a_rate, fx.rate_date AS a_rate_date,
         (mp.price IS NOT NULL) AS m_has,
         (mp.price IS NOT NULL AND (mp.currency_code = 'BRL' OR mfx.rate IS NOT NULL)) AS m_usable,
         CASE WHEN mp.price IS NULL THEN NULL WHEN mp.currency_code = 'BRL' THEN mp.price WHEN mfx.rate IS NOT NULL THEN round(mp.price * mfx.rate, 2) END AS m_brl,
         mp.id AS m_id, mfx.rate AS m_rate, mfx.rate_date AS m_rate_date
    FROM a_asof_fbcards f
    LEFT JOIN a_asof_cand c ON c.card_id = f.card_id
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM public.pricing_fx_rate r WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL'
         AND r.rate_source_code = 'BCB_PTAX' AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < (SELECT p.antes FROM ptax p)
         ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
    LEFT JOIN LATERAL (SELECT m.id, m.price, m.currency_code, m.observed_at FROM public.pricing_manual_price m
         WHERE m.card_id = f.card_id AND m.condition_id = (SELECT id FROM a_asof_nm) AND m.created_at < (SELECT p.antes FROM ptax p)
         ORDER BY m.observed_at DESC, m.created_at DESC, m.id DESC LIMIT 1) mp ON TRUE
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM public.pricing_fx_rate r WHERE mp.currency_code IS NOT NULL AND mp.currency_code <> 'BRL'
         AND r.from_currency = mp.currency_code AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (mp.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < (SELECT p.antes FROM ptax p)
         ORDER BY r.rate_date DESC LIMIT 1) mfx ON TRUE
),
a_asof AS (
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
  FROM a_asof_v v LEFT JOIN a_asof_fb fb ON fb.card_id = v.card_id
),
d_asof_nm AS (SELECT id FROM public.card_condition WHERE code = 'NM'),
d_asof_v AS (
  SELECT cv.id AS card_variant_id, cv.card_id, c.price, c.currency_code, c.source_printing_label, c.observed_at, c.obs_id, c.product_id,
         (c.price IS NOT NULL AND (c.currency_code = 'BRL' OR fx.rate IS NOT NULL)) AS usable,
         CASE WHEN c.currency_code = 'BRL' THEN c.price WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS brl,
         fx.rate, fx.rate_date
    FROM (SELECT x.id FROM public.card_variant x) vs JOIN public.card_variant cv ON cv.id = vs.id
    LEFT JOIN LATERAL (
      SELECT o.price, o.currency_code, o.observed_at, pp.source_printing_label, o.id AS obs_id, pp.id AS product_id
        FROM public.pricing_product pp
        JOIN public.pricing_card_mapping pcm ON pcm.id = pp.pricing_card_mapping_id AND pcm.match_status = 'CONFIRMED' AND pcm.card_id = cv.card_id
        JOIN public.pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
        JOIN public.pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
        CROSS JOIN LATERAL (
          SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM public.pricing_observation po
           WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM d_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < (SELECT p.depois FROM ptax p)
           ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
       WHERE pp.card_variant_id = cv.id AND pp.is_active
       ORDER BY o.observed_at DESC, o.created_at DESC, o.id DESC LIMIT 1) c ON TRUE
    LEFT JOIN LATERAL (
      SELECT r.rate, r.rate_date FROM public.pricing_fx_rate r
       WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < (SELECT p.depois FROM ptax p)
       ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
),
d_asof_fbcards AS (SELECT DISTINCT card_id FROM d_asof_v WHERE NOT usable),
d_asof_cbp AS (
  SELECT DISTINCT ON (pcm.card_id, pp.source_printing_label) pcm.card_id, pp.source_printing_label, o.price, o.currency_code, o.observed_at,
         o.id AS obs_id, pp.id AS product_id
    FROM d_asof_fbcards f
    JOIN public.pricing_card_mapping pcm ON pcm.card_id = f.card_id AND pcm.match_status = 'CONFIRMED'
    JOIN public.pricing_product pp ON pp.pricing_card_mapping_id = pcm.id AND pp.is_active
         AND pp.source_printing_label IN ('Normal','Holofoil','Reverse Holofoil','Unlimited','Unlimited Holofoil','1st Edition','1st Edition Holofoil')
    JOIN public.pricing_source ps ON ps.id = pcm.pricing_source_id AND ps.is_active
    JOIN public.pricing_source_card_identity psci ON psci.id = pp.pricing_source_card_identity_id AND psci.identity_role = 'PRIMARY' AND psci.match_status = 'CONFIRMED'
    CROSS JOIN LATERAL (
      SELECT po.price, po.currency_code, po.observed_at, po.created_at, po.id FROM public.pricing_observation po
       WHERE po.pricing_product_id = pp.id AND po.condition_id = (SELECT id FROM d_asof_nm) AND po.price_type = 'MARKET' AND po.created_at < (SELECT p.depois FROM ptax p)
       ORDER BY po.observed_at DESC, po.created_at DESC, po.id DESC LIMIT 1) o
   ORDER BY pcm.card_id, pp.source_printing_label, o.observed_at DESC, o.created_at DESC, o.id DESC
),
d_asof_cand AS (
  SELECT DISTINCT ON (card_id) * FROM d_asof_cbp
   ORDER BY card_id, CASE source_printing_label WHEN 'Normal' THEN 1 WHEN 'Holofoil' THEN 2 WHEN 'Reverse Holofoil' THEN 3 WHEN 'Unlimited' THEN 4
            WHEN 'Unlimited Holofoil' THEN 5 WHEN '1st Edition' THEN 6 WHEN '1st Edition Holofoil' THEN 7 ELSE 8 END
),
d_asof_fb AS (
  SELECT f.card_id,
         (c.price IS NOT NULL) AS a_has, (fx.rate IS NOT NULL) AS a_usable,
         CASE WHEN fx.rate IS NOT NULL THEN round(c.price * fx.rate, 2) END AS a_brl, c.source_printing_label AS a_label,
         c.obs_id AS a_obs_id, c.product_id AS a_product_id, fx.rate AS a_rate, fx.rate_date AS a_rate_date,
         (mp.price IS NOT NULL) AS m_has,
         (mp.price IS NOT NULL AND (mp.currency_code = 'BRL' OR mfx.rate IS NOT NULL)) AS m_usable,
         CASE WHEN mp.price IS NULL THEN NULL WHEN mp.currency_code = 'BRL' THEN mp.price WHEN mfx.rate IS NOT NULL THEN round(mp.price * mfx.rate, 2) END AS m_brl,
         mp.id AS m_id, mfx.rate AS m_rate, mfx.rate_date AS m_rate_date
    FROM d_asof_fbcards f
    LEFT JOIN d_asof_cand c ON c.card_id = f.card_id
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM public.pricing_fx_rate r WHERE c.currency_code = 'USD' AND r.from_currency = 'USD' AND r.to_currency = 'BRL'
         AND r.rate_source_code = 'BCB_PTAX' AND r.rate_date <= (c.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < (SELECT p.depois FROM ptax p)
         ORDER BY r.rate_date DESC LIMIT 1) fx ON TRUE
    LEFT JOIN LATERAL (SELECT m.id, m.price, m.currency_code, m.observed_at FROM public.pricing_manual_price m
         WHERE m.card_id = f.card_id AND m.condition_id = (SELECT id FROM d_asof_nm) AND m.created_at < (SELECT p.depois FROM ptax p)
         ORDER BY m.observed_at DESC, m.created_at DESC, m.id DESC LIMIT 1) mp ON TRUE
    LEFT JOIN LATERAL (SELECT r.rate, r.rate_date FROM public.pricing_fx_rate r WHERE mp.currency_code IS NOT NULL AND mp.currency_code <> 'BRL'
         AND r.from_currency = mp.currency_code AND r.to_currency = 'BRL' AND r.rate_source_code = 'BCB_PTAX'
         AND r.rate_date <= (mp.observed_at AT TIME ZONE 'UTC')::date AND r.created_at < (SELECT p.depois FROM ptax p)
         ORDER BY r.rate_date DESC LIMIT 1) mfx ON TRUE
),
d_asof AS (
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
  FROM d_asof_v v LEFT JOIN d_asof_fb fb ON fb.card_id = v.card_id
),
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
