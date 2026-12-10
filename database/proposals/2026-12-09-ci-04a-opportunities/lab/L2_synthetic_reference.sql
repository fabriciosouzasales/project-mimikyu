/*
CI-04a — L2: dados de referência SINTÉTICOS do laboratório (CI-04a-LAB-HARDENING-01). NÃO EXECUTADO.
Só no banco mmkyu_lab_ci04a, recém-criado a partir do esquema (L1), ANTES da 5422. Uma transação; qualquer erro
desfaz tudo (rodar com psql -X -1 -v ON_ERROR_STOP=1 -f).

Nada aqui vem do LIVE: nenhum usuário, nenhum consentimento, nenhum documento real, nenhuma localização real.
Só o mínimo que PRE, harness 5909 (F.1) e fixture C1 leem:
  - catálogo: jogo POKEMON, idiomas pt-BR e en, tipo de variante STANDARD, categoria POKEMON, uma raridade e UMA carta
    de referência (o harness e o C1 copiam a raridade de uma carta existente);
  - escala canônica de condição M/NM/LP/MP/HP/DMG (ordens 1–6; nomes conforme C-229);
  - geografia fictícia que satisfaz o F.1: UF 35 com duas regiões imediatas, a primeira com dois municípios com ponto,
    e uma segunda UF (33). Códigos dentro das faixas do IBGE exigidas pelas restrições; nomes "Lab …". A fonte do
    ponto é o literal exigido pela restrição chk_geo_br_municipality_point_source — o valor é sintético;
  - documentos: TERMS_OF_USE, PRIVACY_POLICY e AGE_DECLARATION publicados na versão LAB1 (como os três publicados
    pela 5418) e GENERAL_TERMS/PRIVACY_POLICY da plataforma em LAB1. WISHLIST_MATCHING e SHOW_NEIGHBORHOOD NÃO são
    publicados (o harness e o C1 criam e desfazem os seus).
Recusa se o banco não for o laboratório, se houver usuário ou se alguma tabela-alvo já tiver linhas (carga única).
*/
do $lab$
declare
  v_game uuid; v_rar uuid; v_cat uuid; v_std uuid; v_exp uuid; v_set uuid; v_card uuid;
begin
  if current_database() <> 'mmkyu_lab_ci04a' then
    raise exception 'LAB_GUARD: banco % não é o laboratório mmkyu_lab_ci04a — RECUSAR', current_database();
  end if;
  if exists (select 1 from auth.users) then
    raise exception 'LAB: auth.users não está vazio — RECUSAR (laboratório sintético exige banco limpo)';
  end if;
  if exists (select 1 from public.game) or exists (select 1 from public.language) or exists (select 1 from public.card_condition)
     or exists (select 1 from public.geo_br_federative_unit) or exists (select 1 from public.network_consent_document)
     or exists (select 1 from public.platform_legal_document) or exists (select 1 from public.expansion) then
    raise exception 'LAB: tabelas de referência já carregadas — RECUSAR (recriar o banco do laboratório)';
  end if;
  if to_regclass('public.network_opportunity_query') is not null then
    raise exception 'LAB: 5422 já aplicada — a referência entra ANTES da 5422';
  end if;

  insert into public.game (code, name) values ('POKEMON', 'Pokémon TCG (LAB)') returning id into v_game;
  insert into public.language (code, name, native_name, language_order)
  values ('pt-BR', 'Portuguese (Brazil)', 'Português (Brasil)', 1), ('en', 'English', 'English', 2);
  insert into public.card_variant_type (game_id, code, name, description, display_order)
  values (v_game, 'STANDARD', 'Standard', null, 1) returning id into v_std;
  insert into public.card_category (game_id, code, name, display_order) values (v_game, 'POKEMON', 'Pokémon', 1) returning id into v_cat;
  insert into public.rarity (game_id, code, name, symbol_code, display_order)
  values (v_game, 'LAB_COMMON', 'Comum (LAB)', 'LAB_COMMON', 1) returning id into v_rar;
  insert into public.expansion (game_id, code, name, release_order) values (v_game, 'LABREF', 'LAB Referência', 1) returning id into v_exp;
  insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
  values (v_exp, 'LABREF', 'LAB Referência', 'REGULAR', 1, 1, 1) returning id into v_set;
  insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
  values (v_set, v_rar, v_cat, '1', 1, 'LAB Referência', true) returning id into v_card;
  insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (v_card, v_std, 1, true);

  insert into public.card_condition (code, name, condition_order) values
    ('M', 'Mint', 1), ('NM', 'Near Mint', 2), ('LP', 'Slightly Played', 3),
    ('MP', 'Moderately Played', 4), ('HP', 'Heavily Played', 5), ('DMG', 'Damaged', 6);

  insert into public.geo_br_federative_unit (code, acronym, name) values (35, 'SP', 'Lab UF 35'), (33, 'RJ', 'Lab UF 33');
  insert into public.geo_br_municipality (code, federative_unit_code, name, name_search, immediate_region_code, immediate_region_name) values
    (3500101, 35, 'Lab Alfa',  'lab alfa',  350001, 'Lab Região 1'),
    (3500102, 35, 'Lab Beta',  'lab beta',  350001, 'Lab Região 1'),
    (3500103, 35, 'Lab Gama',  'lab gama',  350002, 'Lab Região 2'),
    (3300101, 33, 'Lab Delta', 'lab delta', 330001, 'Lab Região 3');
  insert into public.geo_br_municipality_point (municipality_code, latitude, longitude, area_km2,
         bbox_min_lat, bbox_max_lat, bbox_min_lon, bbox_max_lon, source, collected_on) values
    (3500101, -23.55, -46.63, 100, -23.65, -23.45, -46.73, -46.53, 'IBGE_MALHAS_V3_CENTROIDE', date '2026-12-09'),
    (3500102, -23.60, -46.70, 100, -23.70, -23.50, -46.80, -46.60, 'IBGE_MALHAS_V3_CENTROIDE', date '2026-12-09'),
    (3500103, -22.90, -47.06, 100, -23.00, -22.80, -47.16, -46.96, 'IBGE_MALHAS_V3_CENTROIDE', date '2026-12-09'),
    (3300101, -22.91, -43.17, 100, -23.01, -22.81, -43.27, -43.07, 'IBGE_MALHAS_V3_CENTROIDE', date '2026-12-09');

  insert into public.network_consent_document (purpose, version, status, content_sha256, published_at) values
    ('TERMS_OF_USE', 'LAB1', 'PUBLISHED', null, now()),
    ('PRIVACY_POLICY', 'LAB1', 'PUBLISHED', null, now()),
    ('AGE_DECLARATION', 'LAB1', 'PUBLISHED', null, now());
  insert into public.platform_legal_document (purpose, version, status, content_sha256, published_at) values
    ('GENERAL_TERMS', 'LAB1', 'PUBLISHED', null, now()),
    ('PRIVACY_POLICY', 'LAB1', 'PUBLISHED', null, now());
end
$lab$;
