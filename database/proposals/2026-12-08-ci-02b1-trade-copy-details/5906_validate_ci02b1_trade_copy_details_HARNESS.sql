/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5906 - Harness CI-02B-1 (5420): identificação dos exemplares, titularidade, integração com a 5419
              (mesmos ids, mesma paginação), lote, ausência de escrita, resíduo zero
Versão......: 1.1 (2026-12-08, CI-02B-1 REVIEW-FIX: 4.2 confere a identidade exata do candidato x2; 1.0: rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Executar SOMENTE pela moldura gerada (5906_RUN_…_MGMTAPI.sql), pelo
              executor STD-005, depois da 5420, com autorização expressa: transação implícita única, trava de
              COMMIT e sentinela que sempre aborta. Usuários, catálogo e exemplares EFÊMEROS, desfeitos no próprio
              bloco (resíduo conferido em 99.1); nenhuma conta, exemplar ou documento real é alterado.
  GATE esperado: 12/12 PASS

Usuários efêmeros: A adulto · B adulto. Catálogo efêmero: K1 (número "1", total 2) com variante padrão.
Exemplares de A: x1, x2 (K1/pt, NM e LP) e y1 (K1/en). B: b1 (K1/pt).
================================================================
*/

create or replace function pg_temp.wh_5906_as(p_user uuid)
returns void language plpgsql volatile as $as$
begin
  execute 'reset role';
  if p_user is null then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('request.jwt.claim.sub', '', true);
  else
    perform set_config('request.jwt.claim.sub', p_user::text, true);
    perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  end if;
  execute 'set local role authenticated';
end;
$as$;

create or replace function pg_temp.wh_5906_try(p_sql text)
returns text language plpgsql volatile as $try$
begin
  execute p_sql;
  return 'OK';
exception when others then
  return sqlerrm;
end;
$try$;

create or replace function pg_temp.wh_5906_validate()
returns table (seq integer, check_id text, status text, detail text)
language plpgsql
as $fn$
#variable_conflict use_column
declare
  u_a uuid := gen_random_uuid(); u_b uuid := gen_random_uuid();
  v_sfx text := lower(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
  v_terms text; v_privacy text;
  v_game uuid; v_pt uuid; v_en uuid; v_rar uuid; v_cat uuid; v_std uuid; v_exp uuid; v_set uuid; k1 uuid; k1s uuid;
  v_inv_a uuid; v_inv_b uuid; x1 uuid; x2 uuid; y1 uuid; b1 uuid;
  v_txt text; v_err text; v_ids uuid[]; v_ids2 uuid[]; v_after uuid; n integer;
  b_counts bigint[]; e_counts bigint[];
  res jsonb := '[]'::jsonb; r jsonb; cnt integer := 0; passes integer := 0; v_expected integer := 12;
begin
  -- 0. Estrutura -------------------------------------------------------------------------------------
  res := res || jsonb_build_object('id','0.1','ok',
    exists (select 1 from pg_proc q where q.oid = to_regprocedure('public.get_my_trade_copy_details(uuid[])')
             and q.prosecdef and q.provolatile = 's' and q.proconfig @> array['search_path=""']
             and has_function_privilege('authenticated', q.oid, 'EXECUTE')
             and not has_function_privilege('anon', q.oid, 'EXECUTE')),
    'detail','5420: definer, estável (só leitura), search_path vazio, EXECUTE só para authenticated');
  perform pg_temp.wh_5906_as(null);
  v_err := pg_temp.wh_5906_try('select * from public.get_my_trade_copy_details(array[gen_random_uuid()])');
  execute 'reset role';
  res := res || jsonb_build_object('id','0.2','ok', v_err = 'NOT_AUTHENTICATED',
    'detail','sem identidade: NOT_AUTHENTICATED');

  select array[(select count(*) from auth.users), (select count(*) from public.physical_card),
               (select count(*) from public.card), (select count(*) from public.trade_availability),
               (select count(*) from public.trade_availability_revocation)]
    into b_counts;

  begin
    -- F. Fixture ---------------------------------------------------------------------------------------
    select g.id into v_game from public.game g where g.code = 'POKEMON';
    select l.id into v_pt from public.language l where l.code = 'pt-BR';
    select l.id into v_en from public.language l where l.code = 'en';
    select t.id into v_std from public.card_variant_type t where t.game_id = v_game and t.code = 'STANDARD';
    select c.id into v_cat from public.card_category c where c.game_id = v_game and c.code = 'POKEMON';
    select c0.rarity_id into v_rar
      from public.card c0 join public.card_set cs0 on cs0.id = c0.card_set_id
      join public.expansion e0 on e0.id = cs0.expansion_id where e0.game_id = v_game limit 1;
    if v_game is null or v_pt is null or v_en is null or v_std is null or v_cat is null or v_rar is null then
      res := res || jsonb_build_object('id','F.1','ok', false, 'detail','pré-requisitos de catálogo ausentes');
      raise exception 'MS906' using errcode = 'P0001';
    end if;
    insert into public.expansion (game_id, code, name, release_order)
    values (v_game, 'TD_' || upper(v_sfx), 'TD Harness ' || v_sfx,
            (select coalesce(max(x.release_order), 0) + 1000 from public.expansion x where x.game_id = v_game))
    returning id into v_exp;
    insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
    values (v_exp, 'TD' || upper(v_sfx), 'TD Set ' || v_sfx, 'REGULAR', 1, 2, 2) returning id into v_set;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, collector_total, name, is_active)
    values (v_set, v_rar, v_cat, '1', 1, 2, 'TD K1', true) returning id into k1;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k1, v_std, 1, true) returning id into k1s;

    -- Documentos gerais publicados (se houver): aceite canônico no cadastro (5413), sem alterar documentos.
    select d.version into v_terms from public.platform_legal_document d where d.purpose = 'GENERAL_TERMS' and d.status = 'PUBLISHED';
    select d.version into v_privacy from public.platform_legal_document d where d.purpose = 'PRIVACY_POLICY' and d.status = 'PUBLISHED';
    insert into auth.users (id, aud, role, email, raw_user_meta_data, created_at, updated_at)
    select u.id, 'authenticated', 'authenticated', 'wh906' || u.t || '_' || v_sfx || '@example.invalid',
           jsonb_strip_nulls(jsonb_build_object('username', 'wh906' || u.t || '_' || v_sfx, 'display_name', 'WH 5906 ' || upper(u.t),
                              'birth_year', 1990, 'birth_month', 1, 'terms_version', v_terms, 'privacy_version', v_privacy)),
           now(), now()
      from (values (u_a, 'a'), (u_b, 'b')) u(id, t);
    select i.id into v_inv_a from public.inventory i where i.owner_user_id = u_a;
    select i.id into v_inv_b from public.inventory i where i.owner_user_id = u_b;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code) values (k1s, v_pt, v_inv_a, 'NM') returning id into x1;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code) values (k1s, v_pt, v_inv_a, 'LP') returning id into x2;
    insert into public.physical_card (card_variant_id, language_id, inventory_id) values (k1s, v_en, v_inv_a) returning id into y1;
    insert into public.physical_card (card_variant_id, language_id, inventory_id) values (k1s, v_pt, v_inv_b) returning id into b1;
    res := res || jsonb_build_object('id','F.2','ok', v_inv_a is not null and v_inv_b is not null,
      'detail','fixture: A com 3 exemplares (K1/pt NM e LP, K1/en), B com 1');

    -- 1. Identificação -----------------------------------------------------------------------------------
    perform pg_temp.wh_5906_as(u_a);
    select string_agg(d.physical_card_id::text || '|' || d.card_name || '|' || d.collector_number || '/' || d.collector_total
                      || '|' || d.card_set_code || '|' || d.language_code || '|' || d.condition_code
                      || '|' || coalesce(d.variant_label, '-') || '|' || d.is_default_variant::text
                      || '|' || (d.card_variant_id = k1s)::text || '|' || (d.card_id = k1)::text
                      || '|' || coalesce(d.image_path_pt, '-') || coalesce(d.image_path_en, '-'), ',' order by d.physical_card_id)
      into v_txt from public.get_my_trade_copy_details(array[x1, x2, y1]) d;
    execute 'reset role';
    res := res || jsonb_build_object('id','1.1','ok',
      v_txt = (select string_agg(q.id::text || '|TD K1|1/2|TD' || upper(v_sfx) || '|' || q.lang || '|' || q.cond
                                 || '|' || (select vt.name from public.card_variant_type vt where vt.id = v_std) || '|true|true|true|--',
                                 ',' order by q.id)
                 from (values (x1, 'pt-BR', 'NM'), (x2, 'pt-BR', 'LP'), (y1, 'en', 'NM')) q(id, lang, cond)),
      'detail','carta, número/total, Set, idioma, condição, rótulo da variante, ids e imagem ausente (sem ativo) por exemplar');
    res := res || jsonb_build_object('id','1.2','ok', v_txt is not null and array_length(string_to_array(v_txt, ','), 1) = 3,
      'detail','uma linha por exemplar físico: dois exemplares iguais (x1, x2) não se fundem');

    -- 2. Titularidade ----------------------------------------------------------------------------------
    perform pg_temp.wh_5906_as(u_a);
    select array_agg(d.physical_card_id order by d.physical_card_id) into v_ids
      from public.get_my_trade_copy_details(array[x1, b1, gen_random_uuid()]) d;
    execute 'reset role';
    perform pg_temp.wh_5906_as(u_b);
    select count(*) into n from public.get_my_trade_copy_details(array[x1, x2, y1]);
    execute 'reset role';
    res := res || jsonb_build_object('id','2.1','ok', v_ids = array[x1] and n = 0,
      'detail','exemplar alheio ou inexistente não aparece (sem erro); B não vê os de A');

    -- 3. Lote ------------------------------------------------------------------------------------------
    perform pg_temp.wh_5906_as(u_a);
    v_err := pg_temp.wh_5906_try('select * from public.get_my_trade_copy_details(''{}''::uuid[])')
      || ';' || pg_temp.wh_5906_try('select * from public.get_my_trade_copy_details(null)')
      || ';' || pg_temp.wh_5906_try(format('select * from public.get_my_trade_copy_details(%L::uuid[])', array[x1, null]))
      || ';' || pg_temp.wh_5906_try(format('select * from public.get_my_trade_copy_details(%L::uuid[])', array[array[x1, x2]]))
      || ';' || pg_temp.wh_5906_try('select * from public.get_my_trade_copy_details((select array_agg(gen_random_uuid()) from generate_series(1, 501)))');
    select count(*) into n from public.get_my_trade_copy_details(array[x1, x1, x2]);
    execute 'reset role';
    res := res || jsonb_build_object('id','3.1','ok',
      v_err = 'INVALID_BATCH;INVALID_BATCH;INVALID_BATCH;INVALID_BATCH;BATCH_TOO_LARGE' and n = 2,
      'detail','lote vazio, nulo, com nulo, bidimensional e acima de 500 recusados; id repetido devolve uma linha');

    -- 4. Integração com a 5419 (fonte única de candidatos e paginação) ------------------------------------
    perform pg_temp.wh_5906_as(u_a);
    v_after := null; v_ids := '{}';
    loop
      select array_agg(c.physical_card_id order by c.physical_card_id) into v_ids2
        from public.get_my_trade_candidates('ALL_FREE', v_after, 2) c;
      exit when v_ids2 is null;
      v_ids := v_ids || (select array_agg(d.physical_card_id order by d.physical_card_id)
                           from public.get_my_trade_copy_details(v_ids2) d);
      v_after := v_ids2[cardinality(v_ids2)];
    end loop;
    select array_agg(c.physical_card_id order by c.physical_card_id) into v_ids2 from public.get_my_trade_candidates('KEEP_ONE') c;
    select count(*) into n from public.get_my_trade_copy_details(v_ids2);
    execute 'reset role';
    res := res || jsonb_build_object('id','4.1','ok',
      v_ids = (select array_agg(u order by u) from unnest(array[x1, x2, y1]) u),
      'detail','páginas da 5419 (limite 2) + identificação página a página = todos os candidatos, sem perda nem repetição');
    res := res || jsonb_build_object('id','4.2','ok', v_ids2 = array[x2] and n = 1,
      'detail','KEEP_ONE da 5419 (x2: K1/pt mantém o NM) identificado sem nova regra de elegibilidade');

    perform pg_temp.wh_5906_as(u_a);
    perform public.set_my_trade_classification(array[x2], 'MAKE_AVAILABLE');
    select array_agg(c.physical_card_id) into v_ids2 from public.get_my_trade_classified('AVAILABLE') c;
    select count(*) into n from public.get_my_trade_copy_details(v_ids2);
    execute 'reset role';
    res := res || jsonb_build_object('id','4.3','ok', v_ids2 = array[x2] and n = 1,
      'detail','classificados da 5419 identificados pelo mesmo caminho');

    -- 5. Só leitura ------------------------------------------------------------------------------------
    perform pg_temp.wh_5906_as(u_a);
    select count(*) into n from public.get_my_trade_copy_details(array[x1, x2, y1]);
    execute 'reset role';
    res := res || jsonb_build_object('id','5.1','ok', n = 3
      and (select count(*) from public.trade_availability t where t.inventory_id = v_inv_a) = 1
      and not exists (select 1 from public.trade_availability t where t.inventory_id = v_inv_b),
      'detail','a leitura não classifica nem altera nada (só a ação expressa da 5419 gravou x2)');

    execute 'reset role';
    raise exception 'MS906' using errcode = 'P0001';
  exception when others then
    if sqlerrm <> 'MS906' then
      res := res || jsonb_build_object('id','X.1','ok', false, 'detail','erro inesperado: ' || sqlstate || ' ' || sqlerrm);
    end if;
  end;

  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  select array[(select count(*) from auth.users), (select count(*) from public.physical_card),
               (select count(*) from public.card), (select count(*) from public.trade_availability),
               (select count(*) from public.trade_availability_revocation)]
    into e_counts;
  res := res || jsonb_build_object('id','99.1','ok', b_counts = e_counts and current_user = session_user,
    'detail','resíduo zero (5 contagens) e papel restaurado');

  for r in select * from jsonb_array_elements(res) loop
    cnt := cnt + 1;
    if coalesce((r ->> 'ok')::boolean, false) then passes := passes + 1; end if;
    seq := cnt; check_id := r ->> 'id';
    status := case when coalesce((r ->> 'ok')::boolean, false) then 'PASS' else 'FAIL' end;
    detail := r ->> 'detail';
    return next;
  end loop;
  seq := cnt + 1; check_id := 'GATE';
  status := case when passes = cnt and cnt = v_expected then 'PASS' else 'FAIL' end;
  detail := passes || '/' || cnt || ' PASS (esperado ' || v_expected || ')';
  return next;
end;
$fn$;
