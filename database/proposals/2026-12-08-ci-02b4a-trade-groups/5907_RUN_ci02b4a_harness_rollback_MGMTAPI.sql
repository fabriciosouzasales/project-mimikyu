/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5907_RUN_ci02b4a_harness_rollback_MGMTAPI.sql — validação funcional da 5421 (harness 5907 v1.1)
Status......: GERADO por build_ci02b4a.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI02B4A_HARNESS_MANIFEST.txt, passo 2, modo write).
Canal.......: mesma moldura do 5905/5906: transação implícita única, trava de COMMIT, precheck, harness integral e
              sentinela que SEMPRE aborta — SQLSTATE C4AOK (aprovado) ou C4ANO (reprovado). O executor registra
              "STOP: erro no passo 2" — comportamento PREVISTO; o resultado está no stderr.
Aprovação...: 18 verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms.
Fonte.......: 5907 v1.1 sha256 ea86760a05786eb502d02d1ebf0c4174b3ce19575910f82dcdc4d4ae9aa4b0ba
================================================================
*/

-- @@T2 esta transação escreve (só objetos efêmeros, desfeitos pela sentinela)
SET TRANSACTION READ WRITE;

-- @@T3 limites
SET LOCAL lock_timeout = '2s';
SET LOCAL statement_timeout = '60s';
SET LOCAL idle_in_transaction_session_timeout = '15s';

-- @@T4 trava de COMMIT
create temp table c2_trap_parent (id integer primary key) on commit drop;
create temp table c2_trap_child (
  parent_id integer not null
    constraint c2_trap_fk references c2_trap_parent (id) deferrable initially deferred
) on commit drop;
insert into c2_trap_child (parent_id) values (1);

-- @@T5 evidência
create temp table c2_evidence (seq integer, check_id text, status text, detail text) on commit drop;
create temp table c2_meta (k text primary key, v jsonb not null) on commit drop;

-- @@T6 precheck
do $t6$
declare
  v_ext  jsonb;
  v_long integer;
begin
  if pg_catalog.current_setting('transaction_read_only') <> 'off' then
    raise exception 'C2 T6: transação não está READ WRITE';
  end if;
  if pg_catalog.current_setting('session_replication_role') <> 'origin' then
    raise exception 'C2 T6: session_replication_role <> origin (gatilhos P7 estariam desligados)';
  end if;
  if pg_catalog.pg_is_in_recovery() then
    raise exception 'C2 T6: servidor em recuperação';
  end if;
  if current_user <> 'postgres' or session_user <> 'postgres' then
    raise exception 'C2 T6: executor deve ser postgres, sem SET ROLE';
  end if;
  if (select count(*) from pg_temp.c2_trap_child) <> 1
     or not exists (select 1 from pg_catalog.pg_constraint k
                    where k.conname = 'c2_trap_fk' and k.contype = 'f' and k.condeferrable and k.condeferred
                      and k.conrelid = 'pg_temp.c2_trap_child'::regclass) then
    raise exception 'C2 T6: trava de COMMIT ausente ou não adiada';
  end if;
  if to_regclass('public.trade_availability') is null
     or to_regprocedure('public.set_my_trade_classification(uuid[], text)') is null
     or to_regprocedure('public.get_my_trade_copy_details(uuid[])') is null
     or to_regprocedure('public.get_my_trade_groups(text, text, uuid, text, text, text[], integer, integer)') is null
     or to_regprocedure('public.get_my_trade_group_facets(text)') is null then
    raise exception 'C2 T6: 5419, 5420 ou 5421 ausente — RECUSAR';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('tabela', n.nspname || '.' || c.relname, 'gatilho', t.tgname)), '[]'::jsonb)
    into v_ext
  from pg_catalog.pg_trigger t
  join pg_catalog.pg_class c on c.oid = t.tgrelid
  join pg_catalog.pg_namespace n on n.oid = c.relnamespace
  join pg_catalog.pg_proc p on p.oid = t.tgfoid
  where not t.tgisinternal
    and n.nspname in ('public', 'auth', 'storage')
    and p.prosrc ~* '(net\.|http_|pg_net|dblink|pg_notify|notify\s)';
  if jsonb_array_length(v_ext) > 0 then
    raise exception 'C2 T6: gatilho com possível efeito externo: % — RECUSAR', v_ext;
  end if;
  select count(*) into v_long
  from pg_catalog.pg_locks l
  join pg_catalog.pg_stat_activity a on a.pid = l.pid
  where l.relation in (to_regclass('public.trade_availability'), to_regclass('public.trade_availability_revocation'),
                       to_regclass('public.collection_allocation'), to_regclass('public.collection_layout_slot_assignment'),
                       to_regclass('public.network_participation'))
    and l.pid <> pg_catalog.pg_backend_pid()
    and (a.xact_start is null or a.xact_start < pg_catalog.clock_timestamp() - interval '1 second');
  if v_long > 0 then
    raise exception 'C2 T6: % sessão(ões) com lock antigo nas tabelas do ensaio — RECUSAR', v_long;
  end if;
  insert into pg_temp.c2_meta (k, v) values
    ('t_start', to_jsonb(pg_catalog.clock_timestamp())),
    ('server_version_num', to_jsonb(pg_catalog.current_setting('server_version_num')::int));
end;
$t6$;

-- @@T8 harness 5907 v1.1 (texto integral, byte a byte)
/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5907 - Harness CI-02B-4a (5421): estados separados, filtro de condição por exemplar antes de agrupar,
              busca e filtros, totais do conjunto filtrado, titularidade, parâmetros, opções, paginação estável
              e volume (2.004 exemplares), ausência de escrita, resíduo zero
Versão......: 1.1 (2026-12-08, CI-02B-4a AUDIT-FIX: busca com termos discriminantes (3.1, 3.3), identificação
              contra a 5420 com imagem real (1.3), ordem declarada conferida (6.1); 1.0: rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Executar SOMENTE pela moldura gerada (5907_RUN_…_MGMTAPI.sql), pelo
              executor STD-005, depois da 5421, com autorização expressa: transação implícita única, trava de
              COMMIT e sentinela que sempre aborta. Usuários, catálogo e exemplares EFÊMEROS, desfeitos no próprio
              bloco (resíduo conferido em 99.1); nenhuma conta, exemplar ou documento real é alterado.
  GATE esperado: 18/18 PASS

Usuários efêmeros: A adulto · B adulto. Catálogo efêmero (sufixo só com letras, para nenhuma busca numérica casar
com o nome do Set): Set S1 com K1 "TD Pikáchu" (SWSH095/307, raridade r1) e K2 "TD Eevee" (058/102, raridade r2);
Set S2 com 40 cartas "TD V <número em letras>" (volume; nomes sem dígitos). K1 tem frente pt-BR primária ativa (1.3).
Depois do volume: K3 "TD Ditto" (número só com letras, "XY") no Set S1, exemplar a7 protegido (3.3).
Exemplares de A: a1 K1/pt NM, a2 K1/pt DMG, a3 K1/pt LP, a4 K1/en NM → disponíveis; a5 K2/pt MP → protegido;
a6 K2/pt NM sem marcação. B: b1 K1/pt NM → disponível.
================================================================
*/

create or replace function pg_temp.wh_5907_as(p_user uuid)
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

create or replace function pg_temp.wh_5907_try(p_sql text)
returns text language plpgsql volatile as $try$
begin
  execute p_sql;
  return 'OK';
exception when others then
  return sqlerrm;
end;
$try$;

create or replace function pg_temp.wh_5907_validate()
returns table (seq integer, check_id text, status text, detail text)
language plpgsql
as $fn$
#variable_conflict use_column
declare
  u_a uuid := gen_random_uuid(); u_b uuid := gen_random_uuid();
  v_sfx text := translate(lower(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)), '0123456789', 'ghijklmnop');
  v_terms text; v_privacy text;
  v_game uuid; v_pt uuid; v_en uuid; v_cat uuid; v_std uuid; v_exp uuid; v_set uuid; v_set2 uuid;
  v_r1 uuid; v_r2 uuid; v_r1c text; v_r2c text;
  k1 uuid; k1s uuid; k2 uuid; k2s uuid;
  v_inv_a uuid; v_inv_b uuid; a1 uuid; a2 uuid; a3 uuid; a4 uuid; a5 uuid; a6 uuid; b1 uuid;
  v_txt text; v_txt2 text; v_txt3 text; v_asset_err text; v_exp_keys text[]; k3 uuid; k3s uuid; a7 uuid; v_err text; v_ids uuid[]; n integer; n2 integer; v_j jsonb; v_t0 timestamptz; v_ms integer;
  v_b integer; v_ta_before bigint; v_keys text[]; v_page text[]; v_copies bigint; v_totals_ok boolean; v_off integer;
  b_counts bigint[]; e_counts bigint[];
  res jsonb := '[]'::jsonb; r jsonb; cnt integer := 0; passes integer := 0; v_expected integer := 18;
  c_groups constant text := 'public.get_my_trade_groups(text, text, uuid, text, text, text[], integer, integer)';
  c_facets constant text := 'public.get_my_trade_group_facets(text)';
begin
  -- 0. Estrutura -------------------------------------------------------------------------------------
  res := res || jsonb_build_object('id','0.1','ok',
    (select count(*) from pg_proc q where q.oid in (to_regprocedure(c_groups), to_regprocedure(c_facets))
       and q.prosecdef and q.provolatile = 's' and q.proconfig @> array['search_path=""']
       and has_function_privilege('authenticated', q.oid, 'EXECUTE')
       and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 2,
    'detail','5421: duas funções definer, estáveis (só leitura), search_path vazio, EXECUTE só para authenticated');
  perform pg_temp.wh_5907_as(null);
  v_err := pg_temp.wh_5907_try('select * from public.get_my_trade_groups(''AVAILABLE'')')
    || ';' || pg_temp.wh_5907_try('select public.get_my_trade_group_facets(''AVAILABLE'')');
  execute 'reset role';
  res := res || jsonb_build_object('id','0.2','ok', v_err = 'NOT_AUTHENTICATED;NOT_AUTHENTICATED',
    'detail','sem identidade: NOT_AUTHENTICATED nas duas');

  select array[(select count(*) from auth.users), (select count(*) from public.physical_card),
               (select count(*) from public.card), (select count(*) from public.card_variant),
               (select count(*) from public.card_set), (select count(*) from public.trade_availability),
               (select count(*) from public.trade_availability_revocation), (select count(*) from public.card_asset)]
    into b_counts;

  begin
    -- F. Fixture ---------------------------------------------------------------------------------------
    select g.id into v_game from public.game g where g.code = 'POKEMON';
    select l.id into v_pt from public.language l where l.code = 'pt-BR';
    select l.id into v_en from public.language l where l.code = 'en';
    select t.id into v_std from public.card_variant_type t where t.game_id = v_game and t.code = 'STANDARD';
    select c.id into v_cat from public.card_category c where c.game_id = v_game and c.code = 'POKEMON';
    select x.id, x.code into v_r1, v_r1c from public.rarity x where x.game_id = v_game order by x.display_order, x.code limit 1;
    select x.id, x.code into v_r2, v_r2c from public.rarity x where x.game_id = v_game order by x.display_order, x.code offset 1 limit 1;
    if v_game is null or v_pt is null or v_en is null or v_std is null or v_cat is null or v_r1 is null or v_r2 is null then
      res := res || jsonb_build_object('id','F.1','ok', false, 'detail','pré-requisitos de catálogo ausentes');
      raise exception 'MS907' using errcode = 'P0001';
    end if;
    insert into public.expansion (game_id, code, name, release_order)
    values (v_game, 'TD_' || upper(v_sfx), 'TD Harness ' || v_sfx,
            (select coalesce(max(x.release_order), 0) + 1000 from public.expansion x where x.game_id = v_game))
    returning id into v_exp;
    insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
    values (v_exp, 'TD' || upper(v_sfx), 'TD Set ' || v_sfx, 'REGULAR', 1, 307, 307) returning id into v_set;
    insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
    values (v_exp, 'TD' || upper(v_sfx) || 'B', 'TD Set ' || v_sfx || ' B', 'REGULAR', 2, 40, 40) returning id into v_set2;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, collector_total, name, is_active)
    values (v_set, v_r1, v_cat, 'SWSH095', 95, 307, 'TD Pikáchu', true) returning id into k1;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, collector_total, name, is_active)
    values (v_set, v_r2, v_cat, '058', 58, 102, 'TD Eevee', true) returning id into k2;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k1, v_std, 1, true) returning id into k1s;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k2, v_std, 1, true) returning id into k2s;
    -- Frente pt-BR primária e ativa de K1 (mesmas colunas da 2120); falha aqui reprova o 1.3 com o motivo.
    begin
      insert into public.card_asset (card_id, asset_type_id, language_id, storage_bucket_id, storage_path, mime_type, file_extension,
                                     file_size_bytes, checksum_sha256, source_code, is_primary, asset_order, is_active)
      select k1, cat.id, v_pt, sb.id, 'td-harness/' || v_sfx || '/k1-pt.webp', 'image/webp', 'webp', 1, repeat('a', 64), 'MANUAL', true, 1, true
        from public.card_asset_type cat cross join public.storage_bucket sb
       where cat.code = 'CARD_FRONT' and cat.game_id = v_game and sb.code = 'card-front' and sb.is_active;
      get diagnostics n = row_count;
      v_asset_err := case when n = 1 then null else 'tipo CARD_FRONT ou bucket card-front ausente' end;
    exception when others then
      v_asset_err := sqlstate || ' ' || sqlerrm;
    end;

    select d.version into v_terms from public.platform_legal_document d where d.purpose = 'GENERAL_TERMS' and d.status = 'PUBLISHED';
    select d.version into v_privacy from public.platform_legal_document d where d.purpose = 'PRIVACY_POLICY' and d.status = 'PUBLISHED';
    insert into auth.users (id, aud, role, email, raw_user_meta_data, created_at, updated_at)
    select u.id, 'authenticated', 'authenticated', 'wh907' || u.t || '_' || v_sfx || '@example.invalid',
           jsonb_strip_nulls(jsonb_build_object('username', 'wh907' || u.t || '_' || v_sfx, 'display_name', 'WH 5907 ' || upper(u.t),
                              'birth_year', 1990, 'birth_month', 1, 'terms_version', v_terms, 'privacy_version', v_privacy)),
           now(), now()
      from (values (u_a, 'a'), (u_b, 'b')) u(id, t);
    select i.id into v_inv_a from public.inventory i where i.owner_user_id = u_a;
    select i.id into v_inv_b from public.inventory i where i.owner_user_id = u_b;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code) values (k1s, v_pt, v_inv_a, 'NM') returning id into a1;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code) values (k1s, v_pt, v_inv_a, 'DMG') returning id into a2;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code) values (k1s, v_pt, v_inv_a, 'LP') returning id into a3;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code) values (k1s, v_en, v_inv_a, 'NM') returning id into a4;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code) values (k2s, v_pt, v_inv_a, 'MP') returning id into a5;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code) values (k2s, v_pt, v_inv_a, 'NM') returning id into a6;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code) values (k1s, v_pt, v_inv_b, 'NM') returning id into b1;
    -- Classificação SÓ pela ação expressa da 5419.
    perform pg_temp.wh_5907_as(u_a);
    perform public.set_my_trade_classification(array[a1, a2, a3, a4], 'MAKE_AVAILABLE');
    perform public.set_my_trade_classification(array[a5], 'PROTECT');
    perform pg_temp.wh_5907_as(u_b);
    perform public.set_my_trade_classification(array[b1], 'MAKE_AVAILABLE');
    execute 'reset role';
    res := res || jsonb_build_object('id','F.2','ok',
      (select string_agg(t.state || ':' || t.n, ',' order by t.state)
         from (select x.state, count(*) as n from public.trade_availability x where x.inventory_id = v_inv_a group by x.state) t)
        = 'AVAILABLE:4,NOT_NEGOTIABLE:1'
      and (select count(*) from public.trade_availability x where x.inventory_id = v_inv_b) = 1,
      'detail','fixture: A com 4 disponíveis, 1 protegido e 1 sem marcação; B com 1 disponível (pela 5419)');
    select count(*) into v_ta_before from public.trade_availability;

    -- 1. Estados e identificação -----------------------------------------------------------------------
    perform pg_temp.wh_5907_as(u_a);
    select string_agg(g.language_code || '|' || g.card_name || '|' || g.collector_number || '/' || g.collector_total
                      || '|' || (g.card_set_id = v_set)::text || '|' || g.rarity_code || '|' || g.copy_count || '|' || g.state_copy_count
                      || '|' || (select string_agg(x.e ->> 'physical_card_id', ',' order by x.i)
                                   from jsonb_array_elements(g.copies) with ordinality x(e, i)),
                      ';' order by g.ordinality),
           max(g.total_groups || '/' || g.total_copies || '/' || g.total_cards || '/' || g.total_sets)
      into v_txt, v_txt2
      from public.get_my_trade_groups('AVAILABLE') with ordinality g;
    execute 'reset role';
    res := res || jsonb_build_object('id','1.1','ok',
      v_txt = 'en|TD Pikáchu|SWSH095/307|true|' || v_r1c || '|1|1|' || a4
              || ';pt-BR|TD Pikáchu|SWSH095/307|true|' || v_r1c || '|3|3|' || a1 || ',' || a3 || ',' || a2
      and v_txt2 = '2/4/1/1',
      'detail','disponíveis de A: 2 grupos (variante + idioma), identificação, raridade canônica, exemplares na ordem da condição (NM, LP, DMG) e totais 2/4/1/1');

    perform pg_temp.wh_5907_as(u_a);
    select string_agg(g.card_name || '|' || g.collector_number || '|' || g.rarity_code || '|' || g.copies::text, ';'),
           max(g.total_groups || '/' || g.total_copies)
      into v_txt, v_txt2
      from public.get_my_trade_groups('NOT_NEGOTIABLE') g;
    select count(*) into n from (
      select x.e ->> 'physical_card_id' as id
        from public.get_my_trade_groups('AVAILABLE') g cross join lateral jsonb_array_elements(g.copies) x(e)
      union all
      select x.e ->> 'physical_card_id'
        from public.get_my_trade_groups('NOT_NEGOTIABLE') g cross join lateral jsonb_array_elements(g.copies) x(e)) q
     where q.id in (a6::text, b1::text);
    execute 'reset role';
    res := res || jsonb_build_object('id','1.2','ok',
      v_txt like 'TD Eevee|058|' || v_r2c || '|[{"%' and v_txt like '%' || a5::text || '%' and v_txt like '%"MP"%'
      and v_txt2 = '1/1' and n = 0,
      'detail','protegidos: só K2/pt com a5; o sem marcação (a6) e o de B (b1) não aparecem em nenhum estado');

    perform pg_temp.wh_5907_as(u_a);
    select g.card_set_code || '|' || g.card_set_name || '|' || coalesce(g.variant_label, '-') || '|' || g.is_default_variant::text
           || '|' || coalesce(g.image_path_pt, '-') || '|' || coalesce(g.image_path_en, '-') || '|' || g.card_id::text
           || '|' || g.card_name || '|' || g.collector_number || '/' || g.collector_total || '|' || g.rarity_name
           || '|' || (select string_agg(x.e ->> 'condition_code', ',' order by x.i) from jsonb_array_elements(g.copies) with ordinality x(e, i)),
           g.copies -> 0 ->> 'classified_at'
      into v_txt, v_txt3
      from public.get_my_trade_groups('AVAILABLE', p_language => 'pt-BR') g;
    select d.card_set_code || '|' || d.card_set_name || '|' || coalesce(d.variant_label, '-') || '|' || d.is_default_variant::text
           || '|' || coalesce(d.image_path_pt, '-') || '|' || coalesce(d.image_path_en, '-') || '|' || d.card_id::text
           || '|' || d.card_name || '|' || d.collector_number || '/' || d.collector_total
      into v_txt2
      from public.get_my_trade_copy_details(array[a1]) d;
    execute 'reset role';
    res := res || jsonb_build_object('id','1.3','ok',
      v_asset_err is null
      and v_txt = v_txt2 || '|' || (select x.name from public.rarity x where x.id = v_r1) || '|NM,LP,DMG'
      and v_txt like 'TD' || upper(v_sfx) || '|TD Set ' || v_sfx || '|%|true|td-harness/' || v_sfx || '/k1-pt.webp|-|' || k1::text || '|%'
      and v_txt3::timestamptz = (select t.classified_at from public.trade_availability t where t.physical_card_id = a1),
      'detail','identificação igual à 5420 (Set, rótulo, padrão, imagem pt-BR real e en ausente, carta, número) + nome da raridade, condição e data de cada exemplar' || coalesce(' — ativo: ' || v_asset_err, ''));

    -- 2. Condição por exemplar, antes de agrupar ---------------------------------------------------------
    perform pg_temp.wh_5907_as(u_a);
    select string_agg(g.language_code || '|' || g.copy_count || '|' || g.state_copy_count || '|'
                      || (select string_agg(x.e ->> 'physical_card_id', ',' order by x.i)
                            from jsonb_array_elements(g.copies) with ordinality x(e, i)),
                      ';' order by g.ordinality),
           max(g.total_groups || '/' || g.total_copies)
      into v_txt, v_txt2
      from public.get_my_trade_groups('AVAILABLE', p_conditions => array['NM', 'LP', 'MP', 'HP']) with ordinality g;
    execute 'reset role';
    res := res || jsonb_build_object('id','2.1','ok',
      v_txt = 'en|1|1|' || a4 || ';pt-BR|2|3|' || a1 || ',' || a3 and v_txt2 = '2/3',
      'detail','NM/LP/MP/HP: o DMG (a2) sai do grupo K1/pt, que mostra 2 de 3; totais do conjunto filtrado 2/3');

    perform pg_temp.wh_5907_as(u_a);
    select string_agg(g.language_code || '|' || g.copy_count || '|' || g.state_copy_count || '|' || (g.copies -> 0 ->> 'physical_card_id'), ';'),
           max(g.total_groups || '/' || g.total_copies)
      into v_txt, v_txt2
      from public.get_my_trade_groups('AVAILABLE', p_conditions => array['dmg']) g;
    execute 'reset role';
    res := res || jsonb_build_object('id','2.2','ok', v_txt = 'pt-BR|1|3|' || a2 and v_txt2 = '1/1',
      'detail','só DMG (caixa indiferente): um grupo com a2; o grupo K1/en some (nenhum exemplar atende)');

    -- 3. Busca e filtros --------------------------------------------------------------------------------
    perform pg_temp.wh_5907_as(u_a);
    select string_agg(q.n::text, ',' order by q.i) into v_txt
      from unnest(array['swsh095', '#SWSH095/307', 'swsh09', 'SWSH095/306', 'pikachu', 'PIKÁCHU', '095', 'swsh095/', 'eevee',
                        'td' || v_sfx, 'td set', 'zz%_', 'swsh09/307', 'swsh_9', 'td_'])
             with ordinality s(term, i)
      cross join lateral (select count(*)::integer as n, s.i from public.get_my_trade_groups('AVAILABLE', s.term) g) q;
    select count(*) into n from public.get_my_trade_groups('NOT_NEGOTIABLE', '58/102');
    select count(*) into n2 from public.get_my_trade_groups('NOT_NEGOTIABLE', '#058');
    execute 'reset role';
    res := res || jsonb_build_object('id','3.1','ok', v_txt = '2,2,2,0,2,2,0,2,0,2,2,0,0,0,0' and n = 1 and n2 = 1,
      'detail','busca: número completo com #/total, início com letras, total errado não casa, nome sem acento/caixa, só dígitos não casam por início, Set por código/nome, curingas literais (nome, número e código), com "/" sem busca por início; 58/102 e #058 nos protegidos — obtido: ' || coalesce(v_txt, '-'));

    perform pg_temp.wh_5907_as(u_a);
    select (select count(*) from public.get_my_trade_groups('AVAILABLE', p_card_set_id => v_set)) || ','
        || (select count(*) from public.get_my_trade_groups('AVAILABLE', p_card_set_id => gen_random_uuid())) || ','
        || (select count(*) from public.get_my_trade_groups('AVAILABLE', p_language => 'en')) || ','
        || (select count(*) from public.get_my_trade_groups('AVAILABLE', p_language => 'xx')) || ','
        || (select count(*) from public.get_my_trade_groups('AVAILABLE', p_rarity => lower(v_r1c))) || ','
        || (select count(*) from public.get_my_trade_groups('AVAILABLE', p_rarity => v_r2c)) || ','
        || (select count(*) from public.get_my_trade_groups('NOT_NEGOTIABLE', p_rarity => v_r2c)) || ','
        || (select count(*) from public.get_my_trade_groups('AVAILABLE', 'swsh', v_set, 'pt-BR', v_r1c, array['LP']))
      into v_txt;
    execute 'reset role';
    res := res || jsonb_build_object('id','3.2','ok', v_txt = '2,0,1,0,2,0,1,1',
      'detail','Set, idioma e raridade (caixa indiferente); valores inexistentes = 0 linhas, sem erro; filtros combinados — obtido: ' || coalesce(v_txt, '-'));

    -- 4. Titularidade e parâmetros -----------------------------------------------------------------------
    perform pg_temp.wh_5907_as(u_b);
    select string_agg(g.copies::text, ';'), max(g.total_copies) into v_txt, n
      from public.get_my_trade_groups('AVAILABLE') g;
    select count(*) into n2 from public.get_my_trade_groups('NOT_NEGOTIABLE');
    v_j := public.get_my_trade_group_facets('AVAILABLE');
    execute 'reset role';
    res := res || jsonb_build_object('id','4.1','ok',
      v_txt like '%' || b1::text || '%' and v_txt not like '%' || a1::text || '%' and n = 1 and n2 = 0
      and (v_j ->> 'copies')::integer = 1,
      'detail','B vê só o próprio exemplar (b1), nunca os de A, inclusive nos indicadores');

    perform pg_temp.wh_5907_as(u_a);
    v_err := pg_temp.wh_5907_try('select * from public.get_my_trade_groups(null)')
      || ';' || pg_temp.wh_5907_try('select * from public.get_my_trade_groups(''NONE'')')
      || ';' || pg_temp.wh_5907_try('select * from public.get_my_trade_groups(''AVAILABLE'', p_limit => 0)')
      || ';' || pg_temp.wh_5907_try('select * from public.get_my_trade_groups(''AVAILABLE'', p_limit => 101)')
      || ';' || pg_temp.wh_5907_try('select * from public.get_my_trade_groups(''AVAILABLE'', p_offset => -1)')
      || ';' || pg_temp.wh_5907_try('select * from public.get_my_trade_groups(''AVAILABLE'', repeat(''x'', 101))')
      || ';' || pg_temp.wh_5907_try('select * from public.get_my_trade_groups(''AVAILABLE'', p_conditions => array[''XX''])')
      || ';' || pg_temp.wh_5907_try('select * from public.get_my_trade_groups(''AVAILABLE'', p_conditions => array[''NM'', null])')
      || ';' || pg_temp.wh_5907_try('select * from public.get_my_trade_groups(''AVAILABLE'', p_conditions => array[array[''NM''], array[''LP'']])')
      || ';' || pg_temp.wh_5907_try('select public.get_my_trade_group_facets(''NONE'')');
    select count(*) into n from public.get_my_trade_groups('AVAILABLE', p_conditions => '{}'::text[]);
    execute 'reset role';
    res := res || jsonb_build_object('id','4.2','ok',
      v_err = 'INVALID_STATE;INVALID_STATE;INVALID_PAGE;INVALID_PAGE;INVALID_PAGE;INVALID_SEARCH;INVALID_CONDITION;INVALID_CONDITION;INVALID_CONDITION;INVALID_STATE'
      and n = 2,
      'detail','estado, página, busca > 100 e condições inválidas recusados (22023); condições vazias = todas — obtido: ' || coalesce(v_err, '-'));

    -- 5. Indicadores e opções ------------------------------------------------------------------------------
    perform pg_temp.wh_5907_as(u_a);
    v_j := public.get_my_trade_group_facets('AVAILABLE');
    n := (public.get_my_trade_group_facets('NOT_NEGOTIABLE') ->> 'copies')::integer;
    execute 'reset role';
    res := res || jsonb_build_object('id','5.1','ok',
      (v_j ->> 'copies')::integer = 4 and (v_j ->> 'groups')::integer = 2 and (v_j ->> 'cards')::integer = 1
      and (v_j ->> 'sets')::integer = 1 and n = 1
      and v_j -> 'conditions' = '[{"code":"NM","copies":2},{"code":"LP","copies":1},{"code":"DMG","copies":1}]'::jsonb
      and v_j -> 'languages' = '[{"code":"en","copies":1},{"code":"pt-BR","copies":3}]'::jsonb
      and v_j -> 'rarities' = jsonb_build_array(jsonb_build_object('code', v_r1c, 'name', (select x.name from public.rarity x where x.id = v_r1), 'copies', 4))
      and v_j -> 'card_sets' = jsonb_build_array(jsonb_build_object('id', v_set, 'code', 'TD' || upper(v_sfx), 'name', 'TD Set ' || v_sfx, 'copies', 4)),
      'detail','indicadores 4 exemplares / 2 grupos / 1 carta / 1 Set; opções presentes com contagem, na ordem canônica — obtido: ' || left(v_j::text, 300));

    -- 7. Só leitura (antes do volume, que grava pela 5419) --------------------------------------------------
    res := res || jsonb_build_object('id','7.1','ok', (select count(*) from public.trade_availability) = v_ta_before,
      'detail','nenhuma leitura classificou, alterou ou removeu nada');

    -- 6. Volume e paginação estável --------------------------------------------------------------------
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, collector_total, name, is_active)
    select v_set2, v_r1, v_cat, g::text, g, 40, 'TD V ' || translate(g::text, '0123456789', 'abcdefghij'), true from generate_series(1, 40) g;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default)
    select c.id, v_std, 1, true from public.card c where c.card_set_id = v_set2;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code)
    select cv.id, l.id, v_inv_a, (array['NM', 'LP', 'MP', 'HP', 'DMG'])[1 + s % 5]
      from public.card_variant cv join public.card c on c.id = cv.card_id
      cross join (values (v_pt), (v_en)) l(id)
      cross join generate_series(1, 25) s
     where c.card_set_id = v_set2;
    select array_agg(pc.id order by pc.id) into v_ids
      from public.physical_card pc join public.card_variant cv on cv.id = pc.card_variant_id
      join public.card c on c.id = cv.card_id
     where pc.inventory_id = v_inv_a and c.card_set_id = v_set2;
    perform pg_temp.wh_5907_as(u_a);
    for v_b in 0 .. 3 loop
      -- Lotes de 500 (limite da 5419), só pela ação expressa do titular.
      perform public.set_my_trade_classification(v_ids[v_b * 500 + 1 : v_b * 500 + 500], 'MAKE_AVAILABLE');
    end loop;
    v_t0 := clock_timestamp();
    select count(*) into n from public.get_my_trade_groups('AVAILABLE', p_limit => 100);
    v_ms := (extract(epoch from clock_timestamp() - v_t0) * 1000)::integer;
    v_keys := '{}'; v_copies := 0; v_totals_ok := true; v_off := 0;
    loop
      select coalesce(array_agg(g.card_variant_id::text || '.' || g.language_code), '{}'), coalesce(sum(g.copy_count), 0),
             coalesce(bool_and(g.total_groups = 82 and g.total_copies = 2004 and g.total_cards = 41 and g.total_sets = 2), true)
        into v_page, n2, v_totals_ok
        from (select g.card_variant_id, g.language_code, g.copy_count, g.total_groups, g.total_copies, g.total_cards, g.total_sets
                from public.get_my_trade_groups('AVAILABLE', p_limit => 30, p_offset => v_off) g) g;
      exit when v_page is null or cardinality(v_page) = 0;
      v_keys := v_keys || v_page;
      v_copies := v_copies + n2;
      v_off := v_off + 30;
      exit when v_off > 300 or not v_totals_ok;
    end loop;
    execute 'reset role';
    -- Ordem declarada, montada do catálogo (independente da 5421): Set mais recente primeiro (S2, ordem 2), número
    -- editorial, idioma; depois S1 (K1 en, pt-BR).
    select array_agg(q.k order by q.o1, q.o2, q.o3) into v_exp_keys
      from (select cv.id::text || '.' || l.code as k, 1 as o1, c.collector_order as o2, l.code as o3
              from public.card c join public.card_variant cv on cv.card_id = c.id
              cross join (values ('en'), ('pt-BR')) l(code)
             where c.card_set_id = v_set2
            union all
            select k1s::text || '.' || l.code, 2, 0, l.code from (values ('en'), ('pt-BR')) l(code)) q;
    res := res || jsonb_build_object('id','6.1','ok',
      v_totals_ok and cardinality(v_keys) = 82 and (select count(distinct k) from unnest(v_keys) k) = 82 and v_copies = 2004
      and v_keys = v_exp_keys and n = 82 and v_ms < 3000,
      'detail','2.004 exemplares disponíveis / 82 grupos: páginas de 30 cobrem todos os grupos sem repetir, somam 2.004 exemplares e repetem os totais 82/2004/41/2, na ordem declarada (Set mais recente, número, idioma); página única (limite 100) em ' || v_ms || ' ms (informativo)');

    perform pg_temp.wh_5907_as(u_a);
    select string_agg(g.card_variant_id::text || '.' || g.language_code, ',' order by g.ordinality) into v_txt
      from public.get_my_trade_groups('AVAILABLE', p_limit => 30, p_offset => 30) with ordinality g;
    select string_agg(g.card_variant_id::text || '.' || g.language_code, ',' order by g.ordinality) into v_txt2
      from public.get_my_trade_groups('AVAILABLE', p_limit => 30, p_offset => 30) with ordinality g;
    select count(*) into n from public.get_my_trade_groups('AVAILABLE', p_limit => 30, p_offset => 90);
    select count(*) into n2 from public.get_my_trade_groups('AVAILABLE', p_limit => 30, p_offset => 60);
    execute 'reset role';
    res := res || jsonb_build_object('id','6.2','ok', v_txt is not null and v_txt = v_txt2 and n = 0 and n2 = 22,
      'detail','mesma página, mesma resposta e ordem; última página parcial (22); página além do fim = 0 linhas');

    -- 3.3 Busca depois do volume: só dígitos não casam por início; curinga literal; número só com letras não casa por início.
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, collector_total, name, is_active)
    values (v_set, v_r1, v_cat, 'XY', 200, null, 'TD Ditto', true) returning id into k3;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k3, v_std, 1, true) returning id into k3s;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code) values (k3s, v_pt, v_inv_a, 'NM') returning id into a7;
    perform pg_temp.wh_5907_as(u_a);
    perform public.set_my_trade_classification(array[a7], 'PROTECT');
    select string_agg(q.n::text, ',' order by q.i) into v_txt
      from unnest(array['1', '_']) with ordinality s(term, i)
      cross join lateral (select count(*)::integer as n, s.i from public.get_my_trade_groups('AVAILABLE', s.term) g) q;
    select count(*) into n from public.get_my_trade_groups('NOT_NEGOTIABLE', 'x');
    select count(*) into n2 from public.get_my_trade_groups('NOT_NEGOTIABLE', '#xy');
    execute 'reset role';
    res := res || jsonb_build_object('id','3.3','ok', v_txt = '2,0' and n = 0 and n2 = 1,
      'detail','"1" só a carta 1 (não 10–19); "_" literal; "x" não casa por início com número sem dígito; "#xy" casa completo — obtido: ' || coalesce(v_txt, '-') || ' / ' || n || ' / ' || n2);

    execute 'reset role';
    raise exception 'MS907' using errcode = 'P0001';
  exception when others then
    if sqlerrm <> 'MS907' then
      res := res || jsonb_build_object('id','X.1','ok', false, 'detail','erro inesperado: ' || sqlstate || ' ' || sqlerrm);
    end if;
  end;

  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  select array[(select count(*) from auth.users), (select count(*) from public.physical_card),
               (select count(*) from public.card), (select count(*) from public.card_variant),
               (select count(*) from public.card_set), (select count(*) from public.trade_availability),
               (select count(*) from public.trade_availability_revocation), (select count(*) from public.card_asset)]
    into e_counts;
  res := res || jsonb_build_object('id','99.1','ok', b_counts = e_counts and current_user = session_user,
    'detail','resíduo zero (8 contagens) e papel restaurado');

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

insert into pg_temp.c2_evidence (seq, check_id, status, detail)
  select seq, check_id, status, detail from pg_temp.wh_5907_validate();

-- @@T9 sentinela: SEMPRE aborta (nada persiste)
do $t9sentinel$
declare
  v_total integer; v_passes integer; v_gate text; v_failed jsonb; v_x1 jsonb; v_trap boolean; v_ms numeric; v_ok boolean;
begin
  select count(*) filter (where check_id <> 'GATE'),
         count(*) filter (where check_id <> 'GATE' and status = 'PASS'),
         max(status) filter (where check_id = 'GATE'),
         coalesce(jsonb_agg(check_id order by seq) filter (where check_id <> 'GATE' and status <> 'PASS'), '[]'::jsonb),
         coalesce(jsonb_agg(translate(left(detail, 80), '"\', '') order by seq) filter (where check_id in ('F.1', 'X.1')), '[]'::jsonb)
    into v_total, v_passes, v_gate, v_failed, v_x1
  from pg_temp.c2_evidence;
  v_trap := (select count(*) from pg_temp.c2_trap_child) = 1;
  v_ms := round(extract(epoch from (pg_catalog.clock_timestamp()
           - (select (v #>> '{}')::timestamptz from pg_temp.c2_meta where k = 't_start'))) * 1000);
  v_ok := coalesce(v_total = 18 and v_passes = 18 and v_gate = 'PASS' and v_trap and v_ms <= 60000, false);
  raise exception using
    errcode = case when v_ok then 'C4AOK' else 'C4ANO' end,
    message = 'MS_C4A ' || case when v_ok then 'APROVADO ' else 'REPROVADO ' end || jsonb_build_object(
      'ok', v_ok, 'txid', pg_catalog.txid_current_if_assigned(), 'total', v_total, 'passes', v_passes, 'gate', v_gate,
      'failed_count', jsonb_array_length(v_failed),
      'failed', coalesce((select jsonb_agg(e.value order by e.ordinality) from jsonb_array_elements(v_failed) with ordinality e
                           where e.ordinality <= 10), '[]'::jsonb),
      'failed_truncated', jsonb_array_length(v_failed) > 10,
      'x1', coalesce((select jsonb_agg(e.value order by e.ordinality) from jsonb_array_elements(v_x1) with ordinality e
                       where e.ordinality <= 2), '[]'::jsonb),
      'trap_intact', v_trap, 'duration_ms', v_ms,
      'server_version_num', (select v from pg_temp.c2_meta where k = 'server_version_num'))::text;
end;
$t9sentinel$;

-- T10/T11 omitidos: a sentinela aborta a transação implícita; nada é executado depois dela.
