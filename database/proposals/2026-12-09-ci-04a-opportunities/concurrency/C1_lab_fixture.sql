/*
CI-04a — prova de concorrência (MED-02). C1: fixture PERSISTENTE, SOMENTE no banco de laboratório isolado.
NÃO EXECUTADO. Recusa em qualquer banco cujo nome não seja exatamente mmkyu_lab_ci04a (o LIVE se chama postgres).
Pré-requisito do laboratório: esquema canônico restaurado com 5407–5419 e a 5422 candidata aplicada, e os três
documentos da Rede publicados (TERMS_OF_USE, PRIVACY_POLICY, AGE_DECLARATION). Usuários, catálogo e documento
WISHLIST_MATCHING 'LAB1' são do laboratório; nada disso existe no LIVE.
Resultado: tabela lab_ci04a_ids (chave → uuid) usada pelas sessões.
*/
do $lab$
declare
  v_game uuid; v_pt uuid; v_std uuid; v_cat uuid; v_rar uuid; v_exp uuid; v_set uuid; v_card uuid; v_var uuid;
  v_mun integer; v_fu smallint; v_viewer uuid := gen_random_uuid(); v_entry uuid; v_owner uuid; v_inv uuid; v_pc uuid;
  v_terms text; v_privacy text; i integer;
begin
  if current_database() <> 'mmkyu_lab_ci04a' then
    raise exception 'LAB: banco % não é o laboratório mmkyu_lab_ci04a — RECUSAR', current_database();
  end if;
  if to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)') is null then
    raise exception 'LAB: 5422 ausente';
  end if;
  if to_regclass('public.lab_ci04a_ids') is not null then
    raise exception 'LAB: fixture já existe (rode C9_lab_cleanup.sql antes)';
  end if;
  create table public.lab_ci04a_ids (k text primary key, v uuid not null);

  select g.id into v_game from public.game g where g.code = 'POKEMON';
  select l.id into v_pt from public.language l where l.code = 'pt-BR';
  select t.id into v_std from public.card_variant_type t where t.game_id = v_game and t.code = 'STANDARD';
  select c.id into v_cat from public.card_category c where c.game_id = v_game and c.code = 'POKEMON';
  select c0.rarity_id into v_rar from public.card c0 limit 1;
  select m.code, m.federative_unit_code into v_mun, v_fu from public.geo_br_municipality m
    join public.geo_br_municipality_point p on p.municipality_code = m.code order by m.code limit 1;
  insert into public.expansion (game_id, code, name, release_order)
  values (v_game, 'LABCI', 'LAB CI-04a', (select coalesce(max(x.release_order), 0) + 1000 from public.expansion x where x.game_id = v_game))
  returning id into v_exp;
  insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
  values (v_exp, 'LABCI', 'LAB CI-04a', 'REGULAR', 1, 1, 1) returning id into v_set;
  insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
  values (v_set, v_rar, v_cat, '1', 1, 'LAB X', true) returning id into v_card;
  insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (v_card, v_std, 1, true) returning id into v_var;

  if not exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    insert into public.network_consent_document (purpose, version, status, published_at) values ('WISHLIST_MATCHING', 'LAB1', 'PUBLISHED', now());
  end if;
  select d.version into v_terms from public.platform_legal_document d where d.purpose = 'GENERAL_TERMS' and d.status = 'PUBLISHED';
  select d.version into v_privacy from public.platform_legal_document d where d.purpose = 'PRIVACY_POLICY' and d.status = 'PUBLISHED';

  -- interessado + 40 donos (alcance Brasil, mesmo município), todos elegíveis e adultos
  for i in 0..40 loop
    v_owner := case when i = 0 then v_viewer else gen_random_uuid() end;
    insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at, created_at, updated_at)
    values (v_owner, 'authenticated', 'authenticated', 'labci' || i || '@example.invalid',
            jsonb_strip_nulls(jsonb_build_object('username', 'labci' || i, 'display_name', 'LAB ' || i, 'birth_year', 1990,
              'birth_month', 1, 'terms_version', v_terms, 'privacy_version', v_privacy)), now(), now(), now());
    insert into public.collector_location (user_id, federative_unit_code, municipality_code, neighborhood, postal_code)
    values (v_owner, v_fu, v_mun, 'Labbairro', '01001000');
    insert into public.network_participation (user_id, status, nickname, nickname_key, reach, activated_at)
    values (v_owner, 'ACTIVE', 'Lab ' || translate(lpad(i::text, 2, '0'), '0123456789', 'abcdefghij'),
            public.network_nickname_key('Lab ' || translate(lpad(i::text, 2, '0'), '0123456789', 'abcdefghij')), 'COUNTRY', now());
    insert into public.network_consent (user_id, purpose, version)
    select v_owner, d.purpose, d.version from public.network_consent_document d
     where d.status = 'PUBLISHED' and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')
        or (i = 0 and d.status = 'PUBLISHED' and d.purpose = 'WISHLIST_MATCHING');
    if i > 0 then
      select iv.id into v_inv from public.inventory iv where iv.owner_user_id = v_owner;
      insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code)
      values (v_var, v_pt, v_inv, 'NM') returning id into v_pc;
      insert into public.trade_availability (physical_card_id, inventory_id, state) values (v_pc, v_inv, 'AVAILABLE');
      insert into public.lab_ci04a_ids (k, v) values ('owner' || i, v_owner);
    end if;
  end loop;
  insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (v_viewer, v_var, v_pt) returning id into v_entry;
  insert into public.lab_ci04a_ids (k, v) values ('viewer', v_viewer), ('entry', v_entry), ('variant', v_var), ('card', v_card),
                                                 ('set', v_set), ('expansion', v_exp);
end
$lab$;
