/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5909_RUN_ci04a_harness_rollback_MGMTAPI.sql — validação funcional da 5422 (harness 5909 v1.0)
Status......: GERADO por build_ci04a.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI04A_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5422 implantada.
Canal.......: mesma moldura do 5905/5906/5907: transação implícita única, trava de COMMIT, precheck (5422 presente,
              descoberta fechada, WISHLIST_MATCHING não publicado), harness integral e sentinela que SEMPRE aborta —
              SQLSTATE C4MOK (aprovado) ou C4MNO (reprovado). O executor registra "STOP: erro no passo 2" —
              comportamento PREVISTO; o resultado está no stderr.
Aprovação...: 44 verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms.
Fonte.......: 5909 v1.0 sha256 f755b0a6ed9802058888a4993b1e0c7700a472bfea9f1f9430d39fe290c1e795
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
     or to_regclass('public.network_opportunity_reveal') is null
     or to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)') is null
     or to_regprocedure('public.get_my_wishlist_opportunities(uuid, text[])') is null then
    raise exception 'C2 T6: 5419 ou 5422 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta aberta ou WISHLIST_MATCHING publicado — RECUSAR';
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

-- @@T8 harness 5909 v1.0 (texto integral, byte a byte)
/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5909_validate_ci04a_opportunities_HARNESS.sql — validação funcional da 5422 (CI-04a)
Versão......: 1.1 (2026-12-09, CI-04a-A01-AUDIT-FIX-01: A.1 matriz de alcances, G.4 revisto, A.2, T.1–T.5;
              1.0: CI-04a-A01 — Rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Pressupõe a 5422 implantada. Roda SOMENTE dentro da moldura
              5909_RUN_ci04a_harness_rollback_MGMTAPI.sql (transação única que SEMPRE aborta), pelo executor
              STD-005, com autorização expressa.
Isolamento..: 48 usuários, catálogo (1 coleção, 2 cartas, 2 variantes), localizações, participações, consentimentos,
              exemplares, classificações e desejos EFÊMEROS, criados num subbloco desfeito no fim (resíduo conferido
              em 99.1). Documento WISHLIST_MATCHING (e SHOW_NEIGHBORHOOD, se não houver publicado) EFÊMERO, versão
              'H5909', só dentro do subbloco. Nenhuma conta, consentimento, documento ou dado real é alterado.
              O núcleo (network_opportunity_core) é exercitado diretamente: com a descoberta fechada, as funções
              públicas devolvem DISCOVERY_CLOSED (provado em S.1) e não podem ser usadas para o resto.
Geografia...: escolhida no banco (não fixa): UF u1 sem nenhum participante elegível real, com duas regiões
              imediatas (r1 com dois municípios m_a e m_b; r2 com m_c) e UF u2 (m_d) também sem elegíveis reais —
              as contagens k = 5 dependem só do fixture.
Verificações (44):
  0.1 estrutura e privilégios        0.2 sem identidade recusa; tabelas fechadas
  F.1 pré-requisitos do fixture       S.1 descoberta fechada: públicas devolvem DISCOVERY_CLOSED, nada gravado
  S.3 sem WISHLIST_MATCHING: NO_AUTHORIZATION, nada gravado
  S.5 carta de outro/inexistente: ENTRY_NOT_FOUND idêntico, nada gravado
  S.6 condição inválida: INVALID_CONDITION, nada gravado
  M.10 elegibilidade em conjunto = network_status_for ACTIVE + adulto (48 usuários)
  M.1 ordem D-29 (faixa → condição → desempate md5)   M.2 exclusões (inelegíveis, variante, estado, idioma,
  alcance, próprio)   M.3 município e faixa   M.4 filtro antes do limite + região/UF sem faixa
  M.5 repetição estável sem identidade nova   M.6 desejo sem idioma   M.7 alcance Brasil × estado
  G.1 k < 5 sem ampliação possível → WITHIN_REACH   G.2 saída só com os campos permitidos, sem segredos
  G.3 oráculo independente das contagens k   G.4 bairro: interessado em bairro × dono com/sem capacidade de bairro
  A.1 matriz pura dos 25 pares de alcance × 5 relações × 4 capacidades (500 casos) contra oráculo de interseção
  A.2 inverso: dono em bairro × interessado com/sem capacidade de bairro
  T.1–T.5 transições depois de revelar: autorização retirada, pausa, saída, exemplar indisponível, dono inelegível
  R.1 exemplar protegido sai   R.2 dono pausado sai   R.3 revogação → NO_AUTHORIZATION   R.4 interessado pausado
  L.1 10/60 s (recusa sem consumo)   L.2 100/24 h   L.3 janela móvel   L.4 remover/reincluir não reinicia
  L.5 25 identidades por carta   L.6 esgotado: só as já reveladas   L.7 janela móvel das identidades
  L.8 trava consultiva por interessado
  H.1 ocultar com limites esgotados   H.2 reexibir não reinicia nada   H.3 ref alheio/inexistente → NOT_FOUND
  H.4 ocultados só ref/apelido/data   H.5 reposição usa o filtro guardado
  99.1 resíduo zero
================================================================
*/

create temp table wh5909_out (j jsonb) on commit drop;

create or replace function pg_temp.wh_5909_as(p_user uuid)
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

create or replace function pg_temp.wh_5909_try(p_sql text)
returns text language plpgsql volatile as $try$
declare v text;
begin
  execute p_sql into v;
  return coalesce(v, 'OK');
exception when others then
  return sqlerrm;
end;
$try$;

create or replace function pg_temp.wh_5909_user(p_id uuid, p_tag text, p_year integer, p_month integer,
                                                p_confirmed boolean, p_terms text, p_privacy text)
returns void language plpgsql volatile as $u$
begin
  insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at, created_at, updated_at)
  values (p_id, 'authenticated', 'authenticated', 'wh909' || p_tag || '@example.invalid',
          jsonb_strip_nulls(jsonb_build_object('username', 'wh909' || p_tag, 'display_name', 'WH 5909 ' || p_tag,
                             'birth_year', p_year, 'birth_month', p_month,
                             'terms_version', p_terms, 'privacy_version', p_privacy)),
          case when p_confirmed then now() end, now(), now());
end;
$u$;

create or replace function pg_temp.wh_5909_join(p_id uuid, p_nick text, p_reach text, p_status text,
                                                p_mun integer, p_purposes text[])
returns void language plpgsql volatile as $j$
declare v_fu smallint;
begin
  select m.federative_unit_code into v_fu from public.geo_br_municipality m where m.code = p_mun;
  insert into public.collector_location (user_id, federative_unit_code, municipality_code, neighborhood, postal_code)
  values (p_id, v_fu, p_mun, 'Hzbairro', '01001000');
  insert into public.network_participation (user_id, status, nickname, nickname_key, reach, activated_at, paused_at, left_at)
  values (p_id, p_status, p_nick, public.network_nickname_key(p_nick), p_reach, now(),
          case when p_status = 'PAUSED' then now() end, case when p_status = 'LEFT' then now() end);
  insert into public.network_consent (user_id, purpose, version)
  select p_id, d.purpose, d.version from public.network_consent_document d
   where d.status = 'PUBLISHED' and d.purpose = any (p_purposes);
end;
$j$;

create or replace function pg_temp.wh_5909_copy(p_owner uuid, p_variant uuid, p_lang uuid, p_cond text, p_state text)
returns uuid language plpgsql volatile as $c$
declare v_inv uuid; v_id uuid;
begin
  select i.id into v_inv from public.inventory i where i.owner_user_id = p_owner;
  insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code)
  values (p_variant, p_lang, v_inv, p_cond) returning id into v_id;
  if p_state is not null then
    insert into public.trade_availability (physical_card_id, inventory_id, state) values (v_id, v_inv, p_state);
  end if;
  return v_id;
end;
$c$;

create or replace function pg_temp.wh_5909_q(p_viewer uuid, p_entry uuid, p_conds text[])
returns jsonb language plpgsql volatile as $q$
declare v jsonb;
begin
  v := public.network_opportunity_core(p_viewer, p_entry, p_conds, 'QUERY');
  insert into pg_temp.wh5909_out (j) values (v);
  return v;
end;
$q$;

create or replace function pg_temp.wh_5909_hide(p_viewer uuid, p_entry uuid, p_ref uuid)
returns jsonb language plpgsql volatile as $h$
declare v jsonb;
begin
  v := public.network_opportunity_hide_core(p_viewer, p_entry, p_ref);
  insert into pg_temp.wh5909_out (j) values (v);
  return v;
end;
$h$;

-- Apelidos e refs, na ordem, de "opportunities" ou "replacements".
create or replace function pg_temp.wh_5909_nicks(p jsonb)
returns text[] language sql immutable as $n$
  select coalesce(array_agg(t.x ->> 'nickname' order by t.o), '{}')
    from jsonb_array_elements(coalesce(p -> 'opportunities', p -> 'replacements', '[]'::jsonb)) with ordinality t(x, o)
$n$;

create or replace function pg_temp.wh_5909_refs(p jsonb)
returns uuid[] language sql immutable as $n$
  select coalesce(array_agg((t.x ->> 'ref')::uuid order by t.o), '{}')
    from jsonb_array_elements(coalesce(p -> 'opportunities', p -> 'replacements', '[]'::jsonb)) with ordinality t(x, o)
$n$;

create or replace function pg_temp.wh_5909_qcount(p_viewer uuid)
returns integer language sql stable as $c$
  select count(*)::integer from public.network_opportunity_query q where q.viewer_id = p_viewer
$c$;

create or replace function pg_temp.wh_5909_window(p_viewer uuid, p_variant uuid)
returns integer language sql stable as $c$
  select count(*)::integer from public.network_opportunity_reveal x
   where x.viewer_id = p_viewer and x.card_variant_id = p_variant and x.last_revealed_at > clock_timestamp() - interval '24 hours'
$c$;

create or replace function pg_temp.wh_5909_validate()
returns table (seq integer, check_id text, status text, detail text)
language plpgsql
as $fn$
#variable_conflict use_column
declare
  v_sfx text := translate(lower(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)), '0123456789', 'ghijklmnop');
  v_minor date := (current_date - interval '17 years 6 months')::date;
  v_terms text; v_privacy text;
  v_game uuid; v_pt uuid; v_en uuid; v_rar uuid; v_cat uuid; v_std uuid; v_exp uuid; v_set uuid;
  k1 uuid; k2 uuid; vx uuid; vy uuid;
  v_u1 smallint; v_u2 smallint; v_r1 integer; v_r2 integer; m_a integer; m_b integer; m_c integer; m_d integer;
  u_v uuid := gen_random_uuid(); u_v2 uuid := gen_random_uuid(); u_v3 uuid := gen_random_uuid();
  u_p uuid := gen_random_uuid(); u_l uuid := gen_random_uuid(); u_n uuid := gen_random_uuid();
  u_k uuid := gen_random_uuid(); u_q uuid := gen_random_uuid();
  o uuid[] := array(select gen_random_uuid() from generate_series(1, 9));
  w uuid[] := array(select gen_random_uuid() from generate_series(1, 4));
  z uuid[] := array(select gen_random_uuid() from generate_series(1, 27));
  v_all uuid[];
  v_cards uuid[] := '{}';
  c_id uuid;
  e_vx uuid; e_vy uuid; e_v2x uuid; e_v3x uuid; e_new uuid;
  i integer; n integer; n2 integer; n3 integer;
  j jsonb; j2 jsonb; v_txt text; v_err text; v_exp_nicks text[]; v_nicks text[]; v_refs uuid[]; v_vis uuid[];
  v_seen uuid[]; v_ref uuid; v_doc_sn boolean := false; v_ok boolean;
  b_counts bigint[]; e_counts bigint[];
  res jsonb := '[]'::jsonb; r jsonb; cnt integer := 0; passes integer := 0; v_expected integer := 44;
begin
  -- 0. Estrutura ----------------------------------------------------------------------------------
  res := res || jsonb_build_object('id','0.1','ok',
    (select count(*) from pg_proc q
      where q.oid in (to_regprocedure('public.get_my_wishlist_opportunities(uuid, text[])'),
                      to_regprocedure('public.hide_my_wishlist_opportunity(uuid, uuid)'),
                      to_regprocedure('public.unhide_my_wishlist_opportunity(uuid, uuid)'),
                      to_regprocedure('public.list_my_hidden_wishlist_opportunities(uuid)'))
        and q.prosecdef and q.proconfig @> array['search_path=""']
        and has_function_privilege('authenticated', q.oid, 'EXECUTE')
        and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 4
    and (select count(*) from pg_proc q
          where q.oid in (to_regprocedure('public.network_reach_rank(text)'), to_regprocedure('public.network_band_rank(text)'),
                          to_regprocedure('public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean)'),
                          to_regprocedure('public.network_opportunity_blocked(uuid, uuid)'),
                          to_regprocedure('public.network_eligible_participants()'),
                          to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)'),
                          to_regprocedure('public.network_opportunity_hide_core(uuid, uuid, uuid)'),
                          to_regprocedure('public.network_opportunity_unhide_core(uuid, uuid, uuid)'),
                          to_regprocedure('public.network_opportunity_hidden_core(uuid, uuid)'))
            and not q.prosecdef and q.proconfig @> array['search_path=""']
            and not has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 9
    and (select count(*) from pg_class c
          where c.oid in ('public.network_opportunity_query'::regclass, 'public.network_opportunity_reveal'::regclass,
                          'public.network_opportunity_hidden'::regclass, 'public.network_opportunity_view'::regclass)
            and c.relrowsecurity
            and not has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
            and not has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')) = 4
    and not exists (select 1 from pg_policies p where p.schemaname = 'public' and p.tablename like 'network\_opportunity\_%')
    and not public.network_discovery_open(),
    'detail','4 públicas (definer, search_path vazio, só authenticated); 9 internas fechadas; 4 tabelas com RLS, sem política nem privilégio; descoberta fechada');

  perform pg_temp.wh_5909_as(null);
  v_err := pg_temp.wh_5909_try('select public.get_my_wishlist_opportunities(gen_random_uuid())::text')
    || ';' || pg_temp.wh_5909_try('select public.hide_my_wishlist_opportunity(gen_random_uuid(), gen_random_uuid())::text')
    || ';' || pg_temp.wh_5909_try('select public.unhide_my_wishlist_opportunity(gen_random_uuid(), gen_random_uuid())::text')
    || ';' || pg_temp.wh_5909_try('select public.list_my_hidden_wishlist_opportunities(gen_random_uuid())::text');
  v_txt := pg_temp.wh_5909_try('select count(*)::text from public.network_opportunity_reveal')
    || ';' || pg_temp.wh_5909_try('select count(*)::text from public.network_opportunity_query');
  execute 'reset role';
  res := res || jsonb_build_object('id','0.2','ok',
    v_err = 'NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED'
    and v_txt like 'permission denied%;permission denied%',
    'detail','sem identidade: as 4 públicas recusam (NOT_AUTHENTICATED); leitura direta das tabelas negada');

  select array[(select count(*) from auth.users), (select count(*) from public.physical_card),
               (select count(*) from public.trade_availability), (select count(*) from public.network_participation),
               (select count(*) from public.network_consent), (select count(*) from public.network_consent_document),
               (select count(*) from public.collector_location), (select count(*) from public.card_wishlist_entry),
               (select count(*) from public.card), (select count(*) from public.network_opportunity_query),
               (select count(*) from public.network_opportunity_reveal), (select count(*) from public.network_opportunity_hidden),
               (select count(*) from public.network_opportunity_view)]
    into b_counts;

  begin
    -- F. Fixture -------------------------------------------------------------------------------------
    select g.id into v_game from public.game g where g.code = 'POKEMON';
    select l.id into v_pt from public.language l where l.code = 'pt-BR';
    select l.id into v_en from public.language l where l.code = 'en';
    select t.id into v_std from public.card_variant_type t where t.game_id = v_game and t.code = 'STANDARD';
    select c.id into v_cat from public.card_category c where c.game_id = v_game and c.code = 'POKEMON';
    select c0.rarity_id into v_rar
      from public.card c0 join public.card_set cs0 on cs0.id = c0.card_set_id
      join public.expansion e0 on e0.id = cs0.expansion_id where e0.game_id = v_game limit 1;

    -- Geografia sem participantes elegíveis reais (as contagens k dependem só do fixture).
    select m.federative_unit_code into v_u1
      from public.geo_br_municipality m join public.geo_br_municipality_point pt on pt.municipality_code = m.code
     where m.federative_unit_code not in (select e.federative_unit_code from public.network_eligible_participants() e)
     group by m.federative_unit_code
    having count(distinct m.immediate_region_code) >= 2
     order by m.federative_unit_code limit 1;
    select m.immediate_region_code into v_r1
      from public.geo_br_municipality m join public.geo_br_municipality_point pt on pt.municipality_code = m.code
     where m.federative_unit_code = v_u1
     group by m.immediate_region_code having count(*) >= 2
     order by m.immediate_region_code limit 1;
    select min(m.code) into m_a from public.geo_br_municipality m
      join public.geo_br_municipality_point pt on pt.municipality_code = m.code where m.immediate_region_code = v_r1;
    select min(m.code) into m_b from public.geo_br_municipality m
      join public.geo_br_municipality_point pt on pt.municipality_code = m.code
     where m.immediate_region_code = v_r1 and m.code <> m_a;
    select min(m.immediate_region_code) into v_r2 from public.geo_br_municipality m
      join public.geo_br_municipality_point pt on pt.municipality_code = m.code
     where m.federative_unit_code = v_u1 and m.immediate_region_code <> v_r1;
    select min(m.code) into m_c from public.geo_br_municipality m
      join public.geo_br_municipality_point pt on pt.municipality_code = m.code where m.immediate_region_code = v_r2;
    select min(m.federative_unit_code) into v_u2 from public.geo_br_municipality m
      join public.geo_br_municipality_point pt on pt.municipality_code = m.code
     where m.federative_unit_code <> v_u1
       and m.federative_unit_code not in (select e.federative_unit_code from public.network_eligible_participants() e);
    select min(m.code) into m_d from public.geo_br_municipality m
      join public.geo_br_municipality_point pt on pt.municipality_code = m.code where m.federative_unit_code = v_u2;

    res := res || jsonb_build_object('id','F.1','ok',
      v_game is not null and v_pt is not null and v_en is not null and v_std is not null and v_cat is not null and v_rar is not null
      and m_a is not null and m_b is not null and m_c is not null and m_d is not null
      and (select count(*) from public.network_consent_document d
            where d.status = 'PUBLISHED' and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3
      and not exists (select 1 from public.network_consent_document d where d.status = 'PUBLISHED' and d.purpose = 'WISHLIST_MATCHING'),
      'detail','catálogo, geografia sem elegíveis reais (u1/u2), 3 documentos da Rede publicados, WISHLIST_MATCHING não publicado');
    if v_game is null or m_a is null or m_b is null or m_c is null or m_d is null then
      raise exception 'MS909' using errcode = 'P0001';
    end if;

    insert into public.expansion (game_id, code, name, release_order)
    values (v_game, 'TM_' || upper(v_sfx), 'TM Harness ' || v_sfx,
            (select coalesce(max(x.release_order), 0) + 1000 from public.expansion x where x.game_id = v_game))
    returning id into v_exp;
    insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
    values (v_exp, 'TM' || upper(v_sfx), 'TM Set ' || v_sfx, 'REGULAR', 1, 2, 2) returning id into v_set;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '1', 1, 'TM X', true) returning id into k1;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '2', 2, 'TM Y', true) returning id into k2;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k1, v_std, 1, true) returning id into vx;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k2, v_std, 1, true) returning id into vy;

    insert into public.network_consent_document (purpose, version, status, content_sha256, published_at)
    values ('WISHLIST_MATCHING', 'H5909', 'PUBLISHED', null, now());
    if not exists (select 1 from public.network_consent_document d where d.status = 'PUBLISHED' and d.purpose = 'SHOW_NEIGHBORHOOD') then
      insert into public.network_consent_document (purpose, version, status, content_sha256, published_at)
      values ('SHOW_NEIGHBORHOOD', 'H5909', 'PUBLISHED', null, now());
      v_doc_sn := true;
    end if;

    select d.version into v_terms from public.platform_legal_document d where d.purpose = 'GENERAL_TERMS' and d.status = 'PUBLISHED';
    select d.version into v_privacy from public.platform_legal_document d where d.purpose = 'PRIVACY_POLICY' and d.status = 'PUBLISHED';

    -- Usuários (adultos, e-mail confirmado), salvo n (sem confirmação) e k (menor).
    perform pg_temp.wh_5909_user(u_v, 'v_' || v_sfx, 1990, 1, true, v_terms, v_privacy);
    perform pg_temp.wh_5909_user(u_v2, 'v2_' || v_sfx, 1990, 1, true, v_terms, v_privacy);
    perform pg_temp.wh_5909_user(u_v3, 'v3_' || v_sfx, 1990, 1, true, v_terms, v_privacy);
    perform pg_temp.wh_5909_user(u_p, 'p_' || v_sfx, 1990, 1, true, v_terms, v_privacy);
    perform pg_temp.wh_5909_user(u_l, 'l_' || v_sfx, 1990, 1, true, v_terms, v_privacy);
    perform pg_temp.wh_5909_user(u_n, 'n_' || v_sfx, 1990, 1, false, v_terms, v_privacy);
    perform pg_temp.wh_5909_user(u_k, 'k_' || v_sfx, extract(year from v_minor)::integer, extract(month from v_minor)::integer, true, v_terms, v_privacy);
    perform pg_temp.wh_5909_user(u_q, 'q_' || v_sfx, 1990, 1, true, v_terms, v_privacy);
    for i in 1..9 loop perform pg_temp.wh_5909_user(o[i], 'o' || i || '_' || v_sfx, 1985, 3, true, v_terms, v_privacy); end loop;
    for i in 1..4 loop perform pg_temp.wh_5909_user(w[i], 'w' || i || '_' || v_sfx, 1985, 3, true, v_terms, v_privacy); end loop;
    for i in 1..27 loop perform pg_temp.wh_5909_user(z[i], 'z' || i || '_' || v_sfx, 1985, 3, true, v_terms, v_privacy); end loop;
    v_all := array[u_v, u_v2, u_v3, u_p, u_l, u_n, u_k, u_q] || o || w || z;

    -- Participações e localizações. Requisitos: TERMS_OF_USE, PRIVACY_POLICY, AGE_DECLARATION.
    perform pg_temp.wh_5909_join(u_v, 'Hz v ' || v_sfx, 'STATE', 'ACTIVE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5909_join(u_v2, 'Hz vb ' || v_sfx, 'COUNTRY', 'ACTIVE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5909_join(u_v3, 'Hz vc ' || v_sfx, 'CITY', 'ACTIVE', m_c, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5909_join(u_p, 'Hz p ' || v_sfx, 'STATE', 'PAUSED', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5909_join(u_l, 'Hz l ' || v_sfx, 'STATE', 'LEFT', m_a, array[]::text[]);
    perform pg_temp.wh_5909_join(u_n, 'Hz n ' || v_sfx, 'STATE', 'ACTIVE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5909_join(u_k, 'Hz k ' || v_sfx, 'STATE', 'ACTIVE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5909_join(u_q, 'Hz q ' || v_sfx, 'STATE', 'ACTIVE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY']);
    for i in 1..5 loop
      perform pg_temp.wh_5909_join(o[i], 'Hz o' || i || ' ' || v_sfx, 'STATE', 'ACTIVE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    end loop;
    perform pg_temp.wh_5909_join(o[6], 'Hz o6 ' || v_sfx, 'STATE', 'ACTIVE', m_b, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5909_join(o[7], 'Hz o7 ' || v_sfx, 'STATE', 'ACTIVE', m_c, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5909_join(o[8], 'Hz o8 ' || v_sfx, 'COUNTRY', 'ACTIVE', m_d, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5909_join(o[9], 'Hz o9 ' || v_sfx, 'CITY', 'ACTIVE', m_b, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    for i in 1..4 loop
      perform pg_temp.wh_5909_join(w[i], 'Hz w' || i || ' ' || v_sfx, 'STATE', 'ACTIVE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    end loop;
    for i in 1..27 loop
      perform pg_temp.wh_5909_join(z[i], 'Hz z' || i || ' ' || v_sfx, 'STATE', 'ACTIVE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    end loop;

    -- Exemplares (X = vx, Y = vy).
    v_cards := v_cards || pg_temp.wh_5909_copy(o[1], vx, v_pt, 'NM', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(o[2], vx, v_pt, 'LP', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(o[3], vx, v_pt, 'M', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(o[4], vx, v_pt, 'MP', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(o[4], vx, v_pt, 'NM', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(o[5], vx, v_pt, 'HP', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(o[6], vx, v_pt, 'NM', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(o[7], vx, v_pt, 'NM', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(o[8], vx, v_pt, 'DMG', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(o[9], vx, v_pt, 'NM', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(u_p, vx, v_pt, 'NM', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(u_l, vx, v_pt, 'NM', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(u_n, vx, v_pt, 'NM', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(u_k, vx, v_pt, 'NM', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(u_q, vx, v_pt, 'NM', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(w[1], vy, v_pt, 'NM', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(w[2], vx, v_pt, 'NM', 'NOT_NEGOTIABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(w[3], vx, v_pt, 'NM', null);
    v_cards := v_cards || pg_temp.wh_5909_copy(w[4], vx, v_en, 'NM', 'AVAILABLE');
    v_cards := v_cards || pg_temp.wh_5909_copy(u_v, vx, v_pt, 'NM', 'AVAILABLE');
    for i in 1..27 loop v_cards := v_cards || pg_temp.wh_5909_copy(z[i], vy, v_pt, 'NM', 'AVAILABLE'); end loop;

    -- Desejos.
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_v, vx, v_pt) returning id into e_vx;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_v, vy, v_pt) returning id into e_vy;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_v2, vx, null) returning id into e_v2x;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_v3, vx, v_pt) returning id into e_v3x;

    -- S.1 Descoberta fechada: públicas não consultam, não contam e não revelam -------------------------
    insert into public.network_consent (user_id, purpose, version) values (u_v, 'WISHLIST_MATCHING', 'H5909');
    perform pg_temp.wh_5909_as(u_v);
    v_txt := pg_temp.wh_5909_try('select public.get_my_wishlist_opportunities(''' || e_vx || ''')::text')
      || ';' || pg_temp.wh_5909_try('select public.hide_my_wishlist_opportunity(''' || e_vx || ''', gen_random_uuid())::text')
      || ';' || pg_temp.wh_5909_try('select public.unhide_my_wishlist_opportunity(''' || e_vx || ''', gen_random_uuid())::text')
      || ';' || pg_temp.wh_5909_try('select public.list_my_hidden_wishlist_opportunities(''' || e_vx || ''')::text');
    execute 'reset role';
    res := res || jsonb_build_object('id','S.1','ok',
      v_txt = '{"status": "DISCOVERY_CLOSED"};{"status": "DISCOVERY_CLOSED"};{"status": "DISCOVERY_CLOSED"};{"status": "DISCOVERY_CLOSED"}'
      and pg_temp.wh_5909_qcount(u_v) = 0
      and not exists (select 1 from public.network_opportunity_reveal x where x.viewer_id = u_v)
      and not exists (select 1 from public.network_opportunity_view x where x.viewer_id = u_v),
      'detail','interessado apto e autorizado: as 4 públicas devolvem DISCOVERY_CLOSED; nenhuma consulta, revelação ou estado gravado');
    delete from public.network_consent c where c.user_id = u_v and c.purpose = 'WISHLIST_MATCHING';

    -- M.10 Elegibilidade em conjunto = network_status_for ACTIVE + adulto ------------------------------
    res := res || jsonb_build_object('id','M.10','ok',
      (select bool_and((exists (select 1 from public.network_eligible_participants() e where e.user_id = u.id))
                       = (public.network_status_for(u.id) ->> 'status' = 'ACTIVE'
                          and exists (select 1 from public.user_age_profile a where a.user_id = u.id
                                       and public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date)) = 'ADULT')))
         from unnest(v_all) u(id))
      and not exists (select 1 from public.network_eligible_participants() e where e.user_id in (u_p, u_l, u_n, u_k, u_q))
      and (select count(*) from public.network_eligible_participants() e where e.user_id = any (v_all)) = 43,
      'detail','48 usuários: pertence ao conjunto ⇔ ACTIVE derivado (5409) e adulto; p, l, n, k (menor) e q fora; 43 elegíveis');

    -- A.1 Matriz de alcances (HIGH-01): regra pura × oráculo de interseção, 500 casos ----------------------
    -- Relação: 0 mesmo bairro, 1 mesmo município, 2 mesma região imediata, 3 mesma UF, 4 UFs diferentes.
    -- Oráculo: a área do alcance efetivo de CADA UM contém o outro; área de bairro só com os dois capazes.
    with reach(r, rk) as (values ('NEIGHBORHOOD', 0), ('CITY', 1), ('REGION', 2), ('STATE', 3), ('COUNTRY', 4)),
         rel(lv) as (values (0), (1), (2), (3), (4)),
         cap(ca, cb) as (values (false, false), (false, true), (true, false), (true, true)),
         cases as (
           select public.network_pair_in_reach(a.r, cap.ca, b.r, cap.cb, rel.lv <= 0, rel.lv <= 1, rel.lv <= 2, rel.lv <= 3) as got,
                  (case when a.rk = 0 then cap.ca and cap.cb and rel.lv = 0 else rel.lv <= a.rk end)
                  and (case when b.rk = 0 then cap.ca and cap.cb and rel.lv = 0 else rel.lv <= b.rk end) as want,
                  a.rk as ka, b.rk as kb, rel.lv as lv, cap.ca as ca, cap.cb as cb
             from reach a cross join reach b cross join rel cross join cap)
    select count(*), count(*) filter (where cs.got is distinct from cs.want), count(*) filter (where cs.got)
      into n, n2, n3 from cases cs;
    res := res || jsonb_build_object('id','A.1','ok',
      n = 500 and n2 = 0 and n3 = 193
      and public.network_pair_in_reach('NEIGHBORHOOD', true, 'STATE', true, true, true, true, true)
      and not public.network_pair_in_reach('NEIGHBORHOOD', true, 'STATE', false, true, true, true, true)
      and not public.network_pair_in_reach('NEIGHBORHOOD', true, 'COUNTRY', true, false, true, true, true)
      and public.network_pair_in_reach('REGION', false, 'COUNTRY', false, false, false, true, true)
      and not public.network_pair_in_reach('STATE', false, 'CITY', false, false, false, true, true),
      'detail','500 casos (25 pares × 5 relações × 4 capacidades): ' || n2 || ' divergências do oráculo; ' || n3
               || ' no alcance; bairro × estado capaz entra, sem capacidade não; mesma região com Brasil entra; estado × cidade de outro município não');

    -- S.3 Sem WISHLIST_MATCHING ----------------------------------------------------------------------
    j := pg_temp.wh_5909_q(u_v, e_vx, null);
    res := res || jsonb_build_object('id','S.3','ok',
      j = '{"status": "NO_AUTHORIZATION"}'::jsonb and pg_temp.wh_5909_qcount(u_v) = 0
      and not exists (select 1 from public.network_opportunity_reveal x where x.viewer_id = u_v),
      'detail','sem autorização vigente: NO_AUTHORIZATION, nada gravado');

    insert into public.network_consent (user_id, purpose, version)
    select u.id, 'WISHLIST_MATCHING', 'H5909' from unnest(array[u_v, u_v2, u_v3]) u(id);

    -- S.5 Carta de outra pessoa / inexistente --------------------------------------------------------
    j := pg_temp.wh_5909_q(u_v, e_v2x, null);
    j2 := pg_temp.wh_5909_q(u_v, gen_random_uuid(), null);
    res := res || jsonb_build_object('id','S.5','ok',
      j = '{"status": "ENTRY_NOT_FOUND"}'::jsonb and j2 = j and pg_temp.wh_5909_qcount(u_v) = 0,
      'detail','desejo de outra pessoa e inexistente: mesma resposta ENTRY_NOT_FOUND, nada gravado');

    -- S.6 Condição inválida ---------------------------------------------------------------------------
    v_txt := pg_temp.wh_5909_try('select public.network_opportunity_core(''' || u_v || ''', ''' || e_vx
                                  || ''', array[''SP''], ''QUERY'')::text');
    res := res || jsonb_build_object('id','S.6','ok',
      v_txt = 'INVALID_CONDITION' and pg_temp.wh_5909_qcount(u_v) = 0,
      'detail','código de condição fora da escala canônica: INVALID_CONDITION, nada gravado');

    -- M.1–M.3 Consulta completa do interessado v (alcance STATE, m_a) ---------------------------------
    j := pg_temp.wh_5909_q(u_v, e_vx, null);
    v_nicks := pg_temp.wh_5909_nicks(j);
    select array['Hz o3 ' || v_sfx]
           || array(select 'Hz o' || t.k || ' ' || v_sfx from (values (1, o[1]), (4, o[4])) t(k, id)
                     order by md5(u_v::text || ':' || t.id::text || ':' || vx::text))
           || array['Hz o2 ' || v_sfx, 'Hz o5 ' || v_sfx]
      into v_exp_nicks;
    res := res || jsonb_build_object('id','M.1','ok',
      j ->> 'status' = 'OK' and v_nicks = v_exp_nicks
      and (select array_agg(t.x ->> 'best_condition' order by t.o) from jsonb_array_elements(j -> 'opportunities') with ordinality t(x, o))
          = array['M', 'NM', 'NM', 'LP', 'HP']
      and not (j -> 'more_later')::boolean,
      'detail','5 colecionadores: faixa igual (mesma cidade) → melhor condição (M, NM, NM, LP, HP) → desempate md5; o4 com MP e NM aparece uma vez, como NM');
    res := res || jsonb_build_object('id','M.2','ok',
      not (v_nicks && array['Hz p ' || v_sfx, 'Hz l ' || v_sfx, 'Hz n ' || v_sfx, 'Hz k ' || v_sfx, 'Hz q ' || v_sfx,
                            'Hz w1 ' || v_sfx, 'Hz w2 ' || v_sfx, 'Hz w3 ' || v_sfx, 'Hz w4 ' || v_sfx,
                            'Hz o8 ' || v_sfx, 'Hz o9 ' || v_sfx, 'Hz v ' || v_sfx]),
      'detail','fora: pausado, saiu, e-mail não confirmado, menor, sem autorização obrigatória, outra variante, protegido, sem marcação, outro idioma, fora do alcance (outra UF; dono só cidade), o próprio');
    res := res || jsonb_build_object('id','M.3','ok',
      (select bool_and(t.x -> 'area' ->> 'level' = 'MUNICIPALITY'
                       and t.x -> 'area' ->> 'municipality' = (select m.name from public.geo_br_municipality m where m.code = m_a)
                       and t.x ->> 'proximity_band' = 'SAME_CITY' and t.x ->> 'language' = 'pt-BR')
         from jsonb_array_elements(j -> 'opportunities') t(x)),
      'detail','município com 5+ elegíveis: área = município + UF, faixa SAME_CITY, idioma pt-BR');

    -- M.4 Filtro antes do limite; região/UF sem faixa ----------------------------------------------------
    j := pg_temp.wh_5909_q(u_v, e_vx, array['NM']);
    v_nicks := pg_temp.wh_5909_nicks(j);
    res := res || jsonb_build_object('id','M.4','ok',
      v_nicks = (array(select 'Hz o' || t.k || ' ' || v_sfx from (values (1, o[1]), (4, o[4])) t(k, id)
                        order by md5(u_v::text || ':' || t.id::text || ':' || vx::text))
                 || array['Hz o6 ' || v_sfx, 'Hz o7 ' || v_sfx])
      and j -> 'opportunities' -> 2 -> 'area' ->> 'level' = 'IMMEDIATE_REGION'
      and j -> 'opportunities' -> 2 -> 'area' ->> 'region' = (select m.immediate_region_name from public.geo_br_municipality m where m.code = m_b)
      and j -> 'opportunities' -> 2 -> 'proximity_band' = 'null'::jsonb
      and j -> 'opportunities' -> 3 -> 'area' ->> 'level' = 'UF'
      and j -> 'opportunities' -> 3 -> 'proximity_band' = 'null'::jsonb,
      'detail','"só NM": o6 e o7 entram (filtro antes do limite); o6 com região imediata e o7 com UF (município < 5), sem faixa');

    -- M.5 Repetição estável, sem identidade nova ---------------------------------------------------------
    n := pg_temp.wh_5909_window(u_v, vx);
    j2 := pg_temp.wh_5909_q(u_v, e_vx, array['NM']);
    res := res || jsonb_build_object('id','M.5','ok',
      pg_temp.wh_5909_refs(j2) = pg_temp.wh_5909_refs(j) and n = 7 and pg_temp.wh_5909_window(u_v, vx) = 7
      and pg_temp.wh_5909_qcount(u_v) = 3,
      'detail','mesma consulta repetida: mesmos refs e ordem; 7 identidades na janela, nenhuma nova; cada pedido conta (3)');

    -- M.6 Desejo sem idioma (v2, Brasil) -------------------------------------------------------------------
    j := pg_temp.wh_5909_q(u_v2, e_v2x, array['NM']);
    v_nicks := pg_temp.wh_5909_nicks(j);
    res := res || jsonb_build_object('id','M.6','ok',
      cardinality(v_nicks) = 5
      and v_nicks[1:4] @> array['Hz o1 ' || v_sfx, 'Hz o4 ' || v_sfx, 'Hz w4 ' || v_sfx, 'Hz v ' || v_sfx]
      and v_nicks[5] = 'Hz o6 ' || v_sfx
      and (select t.x ->> 'language' from jsonb_array_elements(j -> 'opportunities') t(x) where t.x ->> 'nickname' = 'Hz w4 ' || v_sfx) = 'en',
      'detail','desejo "qualquer idioma": w4 (en) entra; v aparece como dono para v2; quatro da cidade e depois o6 (região)');

    -- M.7 Alcance Brasil × estado -------------------------------------------------------------------------
    j := pg_temp.wh_5909_q(u_v2, e_v2x, array['DMG']);
    j2 := pg_temp.wh_5909_q(u_v, e_vx, array['DMG']);
    res := res || jsonb_build_object('id','M.7','ok',
      pg_temp.wh_5909_nicks(j) = array['Hz o8 ' || v_sfx]
      and j -> 'opportunities' -> 0 -> 'area' = '{"level": "COUNTRY", "country": "BR"}'::jsonb
      and j -> 'opportunities' -> 0 -> 'proximity_band' = 'null'::jsonb
      and j2 ->> 'status' = 'OK' and jsonb_array_length(j2 -> 'opportunities') = 0,
      'detail','o8 (outra UF, Brasil): v2 (Brasil) vê com área País, sem faixa; v (estado) não vê');

    -- G.1 k < 5 sem ampliação possível ----------------------------------------------------------------------
    j := pg_temp.wh_5909_q(u_v3, e_v3x, array['NM']);
    res := res || jsonb_build_object('id','G.1','ok',
      pg_temp.wh_5909_nicks(j) = array['Hz o7 ' || v_sfx]
      and j -> 'opportunities' -> 0 -> 'area' = '{"level": "WITHIN_REACH"}'::jsonb
      and j -> 'opportunities' -> 0 -> 'proximity_band' = 'null'::jsonb,
      'detail','v3 (cidade) e o7 no mesmo município com 2 elegíveis: alcance não permite ampliar → só "dentro do alcance", sem município nem faixa');

    -- G.3 Oráculo independente das contagens k (status_for por usuário, sem a função em conjunto) ----------
    select count(*) filter (where l.municipality_code = m_a), count(*) filter (where l.municipality_code = m_b),
           count(*) filter (where m.immediate_region_code = v_r1), count(*) filter (where l.municipality_code = m_c),
           count(*) filter (where m.immediate_region_code = v_r2), count(*) filter (where l.federative_unit_code = v_u1)
      into n, n2, n3, i, cnt, passes
      from unnest(v_all) u(id)
      join public.collector_location l on l.user_id = u.id
      join public.geo_br_municipality m on m.code = l.municipality_code
     where public.network_status_for(u.id) ->> 'status' = 'ACTIVE'
       and exists (select 1 from public.user_age_profile a where a.user_id = u.id
                    and public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date)) = 'ADULT');
    res := res || jsonb_build_object('id','G.3','ok',
      n >= 5 and n2 < 5 and n3 >= 5 and i < 5 and cnt < 5 and passes >= 5,
      'detail','oráculo: m_a ' || n || ' (≥5 → município), m_b ' || n2 || ' e r1 ' || n3 || ' (→ região), m_c ' || i
               || ' e r2 ' || cnt || ' e u1 ' || passes || ' (→ UF) — coerente com M.3/M.4/G.1');
    cnt := 0; passes := 0;

    -- G.4 Bairro (HIGH-01): interessado com alcance de bairro × dono com/sem capacidade de bairro ------------
    update public.collector_location l set postal_code_status = 'CONFIRMED', postal_code_confirmed_at = now() where l.user_id = u_v3;
    insert into public.network_consent (user_id, purpose, version)
    select u_v3, d.purpose, d.version from public.network_consent_document d where d.status = 'PUBLISHED' and d.purpose = 'SHOW_NEIGHBORHOOD';
    update public.network_participation p set reach = 'NEIGHBORHOOD' where p.user_id = u_v3;
    j := pg_temp.wh_5909_q(u_v3, e_v3x, array['NM']);
    update public.collector_location l set postal_code_status = 'CONFIRMED', postal_code_confirmed_at = now() where l.user_id = o[7];
    insert into public.network_consent (user_id, purpose, version)
    select o[7], d.purpose, d.version from public.network_consent_document d where d.status = 'PUBLISHED' and d.purpose = 'SHOW_NEIGHBORHOOD';
    j2 := pg_temp.wh_5909_q(u_v3, e_v3x, array['NM']);
    update public.collector_location l set neighborhood = 'Hzoutro' where l.user_id = o[7];
    v_txt := (pg_temp.wh_5909_q(u_v3, e_v3x, array['NM']) -> 'opportunities')::text;
    res := res || jsonb_build_object('id','G.4','ok',
      jsonb_array_length(j -> 'opportunities') = 0
      and pg_temp.wh_5909_nicks(j2) = array['Hz o7 ' || v_sfx]
      and j2 -> 'opportunities' -> 0 -> 'area' = '{"level": "WITHIN_REACH"}'::jsonb
      and v_txt = '[]',
      'detail','v3 em bairro: o7 (alcance ESTADO) sem capacidade de bairro fica fora; com CEP confirmado + autorização de bairro, no mesmo bairro, entra (alcance do outro não importa); bairro diferente sai; bairro nunca exibido');
    update public.collector_location l set neighborhood = 'Hzbairro' where l.user_id = o[7];

    -- A.2 Inverso: dono com alcance de bairro × interessado com/sem capacidade --------------------------------
    update public.network_participation p set reach = 'CITY' where p.user_id = u_v3;
    update public.network_participation p set reach = 'NEIGHBORHOOD' where p.user_id = o[7];
    j := pg_temp.wh_5909_q(u_v3, e_v3x, array['NM']);
    delete from public.network_consent c where c.user_id = u_v3 and c.purpose = 'SHOW_NEIGHBORHOOD';
    j2 := pg_temp.wh_5909_q(u_v3, e_v3x, array['NM']);
    res := res || jsonb_build_object('id','A.2','ok',
      pg_temp.wh_5909_nicks(j) = array['Hz o7 ' || v_sfx] and jsonb_array_length(j2 -> 'opportunities') = 0,
      'detail','o7 só no próprio bairro: v3 (cidade) capaz e no mesmo bairro vê; sem a autorização de bairro de v3, o7 fica fora');
    update public.network_participation p set reach = 'STATE' where p.user_id = o[7];

    -- H.3 ref alheio / inexistente / de outra carta ------------------------------------------------------
    select x.ref into v_ref from public.network_opportunity_reveal x where x.viewer_id = u_v2 and x.card_variant_id = vx limit 1;
    n := (select count(*) from public.network_opportunity_hidden);
    j := pg_temp.wh_5909_hide(u_v, e_vx, v_ref);
    j2 := pg_temp.wh_5909_hide(u_v, e_vx, gen_random_uuid());
    select x.ref into v_ref from public.network_opportunity_reveal x where x.viewer_id = u_v and x.card_variant_id = vx limit 1;
    v_txt := pg_temp.wh_5909_hide(u_v, e_vy, v_ref)::text;
    res := res || jsonb_build_object('id','H.3','ok',
      j = '{"status": "NOT_FOUND"}'::jsonb and j2 = j and v_txt = '{"status": "NOT_FOUND"}'
      and (select count(*) from public.network_opportunity_hidden) = n,
      'detail','ref de outro interessado, ref inexistente e ref de outra carta: NOT_FOUND idêntico, nada ocultado');

    -- R. Revalidação a cada leitura -----------------------------------------------------------------------
    delete from public.network_opportunity_query q where q.viewer_id = u_v;
    update public.trade_availability t set state = 'NOT_NEGOTIABLE'
     where t.physical_card_id in (select pc.id from public.physical_card pc join public.inventory iv on iv.id = pc.inventory_id
                                   where iv.owner_user_id = o[3]);
    j := pg_temp.wh_5909_q(u_v, e_vx, null);
    res := res || jsonb_build_object('id','R.1','ok',
      j ->> 'status' = 'OK' and not ('Hz o3 ' || v_sfx = any (pg_temp.wh_5909_nicks(j))),
      'detail','exemplar de o3 protegido depois de revelado: sai na consulta seguinte');
    update public.network_participation p set status = 'PAUSED', paused_at = now() where p.user_id = o[2];
    j := pg_temp.wh_5909_q(u_v, e_vx, null);
    res := res || jsonb_build_object('id','R.2','ok',
      j ->> 'status' = 'OK' and not ('Hz o2 ' || v_sfx = any (pg_temp.wh_5909_nicks(j)))
      and pg_temp.wh_5909_nicks(j) @> array['Hz o5 ' || v_sfx, 'Hz o6 ' || v_sfx],
      'detail','o2 pausou: sai; a vaga é preenchida pelos seguintes (o5, o6)');
    n := pg_temp.wh_5909_qcount(u_v);
    delete from public.network_consent c where c.user_id = u_v and c.purpose = 'WISHLIST_MATCHING';
    j := pg_temp.wh_5909_q(u_v, e_vx, null);
    res := res || jsonb_build_object('id','R.3','ok',
      j = '{"status": "NO_AUTHORIZATION"}'::jsonb and pg_temp.wh_5909_qcount(u_v) = n,
      'detail','autorização retirada: NO_AUTHORIZATION imediato, sem consumo');
    insert into public.network_consent (user_id, purpose, version) values (u_v, 'WISHLIST_MATCHING', 'H5909');
    update public.network_participation p set status = 'PAUSED', paused_at = now() where p.user_id = u_v;
    j := pg_temp.wh_5909_q(u_v, e_vx, null);
    res := res || jsonb_build_object('id','R.4','ok',
      j = '{"status": "PAUSED"}'::jsonb and pg_temp.wh_5909_qcount(u_v) = n,
      'detail','interessado pausado: PAUSED, sem consumo (pausa suspende as oportunidades)');
    update public.network_participation p set status = 'ACTIVE', paused_at = null where p.user_id = u_v;

    -- H.5 Reposição usa o filtro guardado ---------------------------------------------------------------------
    delete from public.network_opportunity_query q where q.viewer_id = u_v;
    j := pg_temp.wh_5909_q(u_v, e_vx, array['NM']);
    v_ref := (pg_temp.wh_5909_refs(j))[1];
    n := pg_temp.wh_5909_qcount(u_v);
    j2 := pg_temp.wh_5909_hide(u_v, e_vx, v_ref);
    res := res || jsonb_build_object('id','H.5','ok',
      cardinality(pg_temp.wh_5909_refs(j)) = 4 and j2 ->> 'status' = 'OK' and (j2 -> 'hidden')::boolean
      and j2 -> 'replacements' = '[]'::jsonb and not (j2 -> 'more_later')::boolean
      and pg_temp.wh_5909_qcount(u_v) = n,
      'detail','"só NM" guardado: ao ocultar, nenhuma reposição de outra condição (o5 HP fica fora); ocultar não conta consulta');

    -- L.1 10 consultas por 60 s; recusa sem consumo ----------------------------------------------------------
    delete from public.network_opportunity_query q where q.viewer_id = u_v;
    v_ok := true;
    for i in 1..10 loop
      j := pg_temp.wh_5909_q(u_v, e_vx, case when i % 2 = 0 then array['NM'] end);
      v_ok := v_ok and j ->> 'status' = 'OK';
    end loop;
    n := (select count(*) from public.network_opportunity_reveal x where x.viewer_id = u_v);
    n2 := (select count(*) from public.network_opportunity_view x where x.viewer_id = u_v);
    j := pg_temp.wh_5909_q(u_v, e_vx, null);
    res := res || jsonb_build_object('id','L.1','ok',
      v_ok and j ->> 'status' = 'RATE_LIMITED' and (j ->> 'retry_after_seconds')::integer between 1 and 60
      and pg_temp.wh_5909_qcount(u_v) = 10
      and (select count(*) from public.network_opportunity_reveal x where x.viewer_id = u_v) = n
      and (select count(*) from public.network_opportunity_view x where x.viewer_id = u_v) = n2
      and (select array_agg(k order by k) from jsonb_object_keys(j) k) = array['retry_after_seconds', 'status'],
      'detail','10 pedidos (alternando filtro) aceitos; o 11º em 60 s: RATE_LIMITED com espera, nada gravado, sem dados de participantes');

    -- L.2 100 consultas por 24 h ----------------------------------------------------------------------------
    delete from public.network_opportunity_query q where q.viewer_id = u_v;
    insert into public.network_opportunity_query (viewer_id, card_variant_id, queried_at)
    select u_v, vx, clock_timestamp() - interval '10 minutes' from generate_series(1, 99);
    j := pg_temp.wh_5909_q(u_v, e_vx, null);
    j2 := pg_temp.wh_5909_q(u_v, e_vx, null);
    res := res || jsonb_build_object('id','L.2','ok',
      j ->> 'status' = 'OK' and j2 ->> 'status' = 'DAILY_LIMIT'
      and (j2 ->> 'retry_after_seconds')::integer between 84000 and 86400
      and pg_temp.wh_5909_qcount(u_v) = 100,
      'detail','99 consultas há 10 min + 1: aceita a 100ª; a 101ª em 24 h: DAILY_LIMIT (espera ≈ 23 h 50 min), nada gravado');

    -- L.3 Janela móvel ---------------------------------------------------------------------------------------
    update public.network_opportunity_query q set queried_at = clock_timestamp() - interval '25 hours' where q.viewer_id = u_v;
    j := pg_temp.wh_5909_q(u_v, e_vx, null);
    res := res || jsonb_build_object('id','L.3','ok',
      j ->> 'status' = 'OK' and pg_temp.wh_5909_qcount(u_v) = 1,
      'detail','consultas com mais de 24 h deixam de contar e são limpas na consulta aceita seguinte');

    -- L.4 Remover/reincluir a carta não reinicia ----------------------------------------------------------------
    delete from public.network_opportunity_query q where q.viewer_id = u_v;
    insert into public.network_opportunity_query (viewer_id, card_variant_id, queried_at)
    select u_v, vx, clock_timestamp() - interval '10 minutes' from generate_series(1, 100);
    n := pg_temp.wh_5909_window(u_v, vx);
    delete from public.card_wishlist_entry w where w.id = e_vx;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_v, vx, v_pt) returning id into e_new;
    j := pg_temp.wh_5909_q(u_v, e_new, null);
    delete from public.network_opportunity_query q where q.viewer_id = u_v;
    j2 := pg_temp.wh_5909_q(u_v, e_new, null);
    res := res || jsonb_build_object('id','L.4','ok',
      j ->> 'status' = 'DAILY_LIMIT' and j2 ->> 'status' = 'OK' and pg_temp.wh_5909_window(u_v, vx) = n
      and exists (select 1 from public.network_opportunity_hidden h where h.viewer_id = u_v and h.card_variant_id = vx),
      'detail','desejo removido e reincluído (novo id): limite diário continua; identidades e ocultação da carta preservadas');
    e_vx := e_new;

    -- L.5 25 identidades por carta (Y: 28 candidatos) -----------------------------------------------------------
    delete from public.network_opportunity_query q where q.viewer_id = u_v;
    j := pg_temp.wh_5909_q(u_v, e_vy, null);
    v_vis := pg_temp.wh_5909_refs(j);
    v_seen := v_vis;
    v_ok := cardinality(v_vis) = 5;
    for i in 1..20 loop
      j2 := pg_temp.wh_5909_hide(u_v, e_vy, v_vis[1]);
      v_refs := pg_temp.wh_5909_refs(j2);
      v_ok := v_ok and j2 ->> 'status' = 'OK' and cardinality(v_refs) = 1 and not (v_refs[1] = any (v_seen));
      v_vis := v_vis[2:] || v_refs;
      v_seen := v_seen || v_refs;
    end loop;
    n := pg_temp.wh_5909_window(u_v, vy);
    j2 := pg_temp.wh_5909_hide(u_v, e_vy, v_vis[1]);
    v_vis := v_vis[2:];
    res := res || jsonb_build_object('id','L.5','ok',
      v_ok and n = 25 and cardinality(v_seen) = 25
      and j2 ->> 'status' = 'OK' and j2 -> 'replacements' = '[]'::jsonb and (j2 -> 'more_later')::boolean
      and pg_temp.wh_5909_window(u_v, vy) = 25 and pg_temp.wh_5909_qcount(u_v) = 1,
      'detail','5 + 20 reposições (uma nova por ocultação) = 25 identidades; a 21ª ocultação não revela ninguém (more_later); ocultar não conta consulta');

    -- L.6 Esgotado: só as já reveladas ------------------------------------------------------------------------
    j := pg_temp.wh_5909_q(u_v, e_vy, null);
    res := res || jsonb_build_object('id','L.6','ok',
      j ->> 'status' = 'OK' and cardinality(pg_temp.wh_5909_refs(j)) = 4
      and pg_temp.wh_5909_refs(j) <@ v_seen and (j -> 'more_later')::boolean
      and pg_temp.wh_5909_window(u_v, vy) = 25,
      'detail','nova consulta com o saldo esgotado: só as 4 já reveladas e não ocultadas; nenhuma identidade nova; more_later');

    -- L.7 Janela móvel das identidades ----------------------------------------------------------------------------
    update public.network_opportunity_reveal x set last_revealed_at = clock_timestamp() - interval '25 hours'
     where x.viewer_id = u_v and x.card_variant_id = vy;
    j := pg_temp.wh_5909_q(u_v, e_vy, null);
    res := res || jsonb_build_object('id','L.7','ok',
      j ->> 'status' = 'OK' and cardinality(pg_temp.wh_5909_refs(j)) = 5 and pg_temp.wh_5909_window(u_v, vy) = 5
      and not (j -> 'more_later')::boolean,
      'detail','revelações com mais de 24 h liberam o saldo: 5 sugestões (7 não ocultadas), 5 na janela; ocultados continuam fora');

    -- H.1 Ocultar com os limites esgotados ---------------------------------------------------------------------
    delete from public.network_opportunity_query q where q.viewer_id = u_v;
    insert into public.network_opportunity_query (viewer_id, card_variant_id, queried_at)
    select u_v, vy, clock_timestamp() - interval '10 minutes' from generate_series(1, 100);
    v_ref := (pg_temp.wh_5909_refs(j))[1];
    j2 := pg_temp.wh_5909_hide(u_v, e_vy, v_ref);
    res := res || jsonb_build_object('id','H.1','ok',
      j2 ->> 'status' = 'OK' and (j2 -> 'hidden')::boolean and pg_temp.wh_5909_qcount(u_v) = 100
      and exists (select 1 from public.network_opportunity_hidden h join public.network_opportunity_reveal x
                    on x.viewer_id = h.viewer_id and x.card_variant_id = h.card_variant_id and x.owner_id = h.owner_id
                   where x.ref = v_ref),
      'detail','100 consultas em 24 h (limite diário esgotado): ocultar continua disponível e não consome consulta');

    -- H.2 Reexibir não reinicia nada ---------------------------------------------------------------------------
    n := pg_temp.wh_5909_window(u_v, vy);
    n2 := (select count(*) from public.network_opportunity_hidden h where h.viewer_id = u_v and h.card_variant_id = vy);
    j2 := public.network_opportunity_unhide_core(u_v, e_vy, v_ref);
    res := res || jsonb_build_object('id','H.2','ok',
      j2 = '{"status": "OK"}'::jsonb and pg_temp.wh_5909_qcount(u_v) = 100 and pg_temp.wh_5909_window(u_v, vy) = n
      and (select count(*) from public.network_opportunity_hidden h where h.viewer_id = u_v and h.card_variant_id = vy) = n2 - 1,
      'detail','reexibir remove a ocultação sem mexer em consultas nem identidades');

    -- H.4 Ocultados: só ref, apelido guardado e data ------------------------------------------------------------
    j := public.network_opportunity_hidden_core(u_v, e_vy);
    insert into pg_temp.wh5909_out (j) values (j);
    res := res || jsonb_build_object('id','H.4','ok',
      j ->> 'status' = 'OK' and jsonb_array_length(j -> 'hidden') = n2 - 1
      and (select bool_and((select array_agg(k order by k) from jsonb_object_keys(t.x) k) = array['hidden_at', 'nickname', 'ref'])
             from jsonb_array_elements(j -> 'hidden') t(x)),
      'detail','lista de ocultados com exatamente ref, apelido (guardado ao ocultar) e data; nada sobre disponibilidade');

    -- T. Transições depois de revelar (MED-03): nada novo de terceiros, refs sem efeito além do próprio uso ------
    delete from public.network_opportunity_query q where q.viewer_id = u_v;
    j := pg_temp.wh_5909_q(u_v, e_vx, null);
    v_refs := pg_temp.wh_5909_refs(j);
    n := (select count(*) from public.network_opportunity_reveal x where x.viewer_id = u_v);
    -- T.1 autorização retirada
    delete from public.network_consent c where c.user_id = u_v and c.purpose = 'WISHLIST_MATCHING';
    n2 := pg_temp.wh_5909_qcount(u_v);
    j2 := pg_temp.wh_5909_q(u_v, e_vx, null);
    v_txt := pg_temp.wh_5909_hide(u_v, e_vx, v_refs[1])::text;
    v_err := public.network_opportunity_unhide_core(u_v, e_vx, v_refs[1])::text;
    res := res || jsonb_build_object('id','T.1','ok',
      cardinality(v_refs) >= 3 and j2 = '{"status": "NO_AUTHORIZATION"}'::jsonb
      and v_txt::jsonb = '{"status": "OK", "hidden": true, "replacements": [], "more_later": false}'::jsonb
      and v_err = '{"status": "OK"}' and pg_temp.wh_5909_qcount(u_v) = n2
      and (select count(*) from public.network_opportunity_reveal x where x.viewer_id = u_v) = n,
      'detail','autorização retirada depois de revelar: consulta NO_AUTHORIZATION; ocultar/reexibir um ref conhecido funciona sem reposição e sem revelar ninguém; nada consumido');
    insert into public.network_consent (user_id, purpose, version) values (u_v, 'WISHLIST_MATCHING', 'H5909');
    -- T.2 pausa
    update public.network_participation p set status = 'PAUSED', paused_at = now() where p.user_id = u_v;
    j2 := pg_temp.wh_5909_q(u_v, e_vx, null);
    j := pg_temp.wh_5909_hide(u_v, e_vx, v_refs[2]);
    res := res || jsonb_build_object('id','T.2','ok',
      j2 = '{"status": "PAUSED"}'::jsonb and j -> 'replacements' = '[]'::jsonb and (j -> 'hidden')::boolean
      and (select count(*) from public.network_opportunity_reveal x where x.viewer_id = u_v) = n,
      'detail','pausado depois de revelar: consulta PAUSED; ocultar vale, sem reposição nem revelação');
    perform public.network_opportunity_unhide_core(u_v, e_vx, v_refs[2]);
    -- T.3 saída
    update public.network_participation p set status = 'LEFT', left_at = now(), paused_at = null where p.user_id = u_v;
    delete from public.network_consent c where c.user_id = u_v;
    j2 := pg_temp.wh_5909_q(u_v, e_vx, null);
    j := pg_temp.wh_5909_hide(u_v, e_vx, v_refs[3]);
    v_txt := public.network_opportunity_hidden_core(u_v, e_vx)::text;
    res := res || jsonb_build_object('id','T.3','ok',
      j2 = '{"status": "LEFT"}'::jsonb and j -> 'replacements' = '[]'::jsonb
      and (select count(*) from public.network_opportunity_reveal x where x.viewer_id = u_v) = n
      and v_txt::jsonb ->> 'status' = 'OK',
      'detail','saiu da Rede depois de revelar: consulta LEFT; ocultar e listar ocultados só tocam os próprios registros, sem reposição');
    perform public.network_opportunity_unhide_core(u_v, e_vx, v_refs[3]);
    update public.network_participation p set status = 'ACTIVE', left_at = null where p.user_id = u_v;
    insert into public.network_consent (user_id, purpose, version)
    select u_v, d.purpose, d.version from public.network_consent_document d
     where d.status = 'PUBLISHED' and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION', 'WISHLIST_MATCHING');
    -- T.4 exemplar indisponível depois de revelado, com reposição
    j := pg_temp.wh_5909_q(u_v, e_vx, null);
    update public.trade_availability t set state = 'NOT_NEGOTIABLE'
     where t.physical_card_id in (select pc.id from public.physical_card pc join public.inventory iv on iv.id = pc.inventory_id
                                   where iv.owner_user_id = o[5]);
    select (t.x ->> 'ref')::uuid into v_ref from jsonb_array_elements(j -> 'opportunities') t(x) where t.x ->> 'nickname' = 'Hz o6 ' || v_sfx;
    j2 := pg_temp.wh_5909_hide(u_v, e_vx, v_ref);
    v_nicks := pg_temp.wh_5909_nicks(pg_temp.wh_5909_q(u_v, e_vx, null));
    res := res || jsonb_build_object('id','T.4','ok',
      'Hz o5 ' || v_sfx = any (pg_temp.wh_5909_nicks(j)) and v_ref is not null
      and not ('Hz o5 ' || v_sfx = any (pg_temp.wh_5909_nicks(j2))) and not ('Hz o5 ' || v_sfx = any (v_nicks)),
      'detail','exemplar de o5 protegido depois de revelado: não volta na reposição nem na consulta seguinte');
    -- T.5 dono deixa de ser elegível depois de revelado
    select (t.x ->> 'ref')::uuid into v_ref from jsonb_array_elements(j -> 'opportunities') t(x) where t.x ->> 'nickname' = 'Hz o7 ' || v_sfx;
    update public.network_participation p set status = 'PAUSED', paused_at = now() where p.user_id = o[7];
    v_nicks := pg_temp.wh_5909_nicks(pg_temp.wh_5909_q(u_v, e_vx, null));
    j2 := pg_temp.wh_5909_hide(u_v, e_vx, v_ref);
    res := res || jsonb_build_object('id','T.5','ok',
      v_ref is not null and not ('Hz o7 ' || v_sfx = any (v_nicks))
      and j2 ->> 'status' = 'OK' and not ('Hz o7 ' || v_sfx = any (pg_temp.wh_5909_nicks(j2))),
      'detail','o7 pausou depois de revelado: sai da consulta; ocultá-lo pelo ref antigo não o traz de volta nem revela outro dado');

    -- L.8 Trava consultiva por interessado ------------------------------------------------------------------------
    res := res || jsonb_build_object('id','L.8','ok',
      exists (select 1 from pg_locks lk where lk.locktype = 'advisory' and lk.pid = pg_backend_pid() and lk.granted),
      'detail','as chamadas tomam a trava consultiva de transação do interessado (serialização das contagens)');

    -- G.2 Saída: só campos permitidos, sem segredos -------------------------------------------------------------------
    select string_agg(t.j::text, ' ') into v_txt from pg_temp.wh5909_out t;
    res := res || jsonb_build_object('id','G.2','ok',
      not exists (select 1 from unnest(v_all || v_cards || array[vx, vy, e_vx, e_vy, e_v2x, e_v3x]) s(id)
                   where position(s.id::text in v_txt) > 0)
      and position('@example.invalid' in v_txt) = 0 and position('01001000' in v_txt) = 0
      and position('Hzbairro' in v_txt) = 0 and position('Hzoutro' in v_txt) = 0
      and position('latitude' in v_txt) = 0 and position('distance' in v_txt) = 0
      and not exists (select 1 from pg_temp.wh5909_out t, jsonb_object_keys(t.j) k
                       where k not in ('status', 'opportunities', 'replacements', 'more_later', 'hidden', 'retry_after_seconds'))
      and not exists (select 1 from pg_temp.wh5909_out t,
                             jsonb_array_elements(coalesce(t.j -> 'opportunities', t.j -> 'replacements', '[]'::jsonb)) x(o)
                       where (select array_agg(k order by k) from jsonb_object_keys(x.o) k)
                             <> array['area', 'best_condition', 'language', 'nickname', 'proximity_band', 'ref']
                          or exists (select 1 from jsonb_object_keys(x.o -> 'area') k
                                      where k not in ('level', 'municipality', 'region', 'uf', 'country'))),
      'detail','todas as respostas: sem ids de usuário/exemplar/desejo, e-mail, CEP, bairro, coordenada ou distância; só as chaves de D-28');

    execute 'reset role';
    raise exception 'MS909' using errcode = 'P0001';
  exception when others then
    if sqlerrm <> 'MS909' then
      res := res || jsonb_build_object('id','X.1','ok', false, 'detail','erro inesperado: ' || sqlstate || ' ' || sqlerrm);
    end if;
  end;

  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  select array[(select count(*) from auth.users), (select count(*) from public.physical_card),
               (select count(*) from public.trade_availability), (select count(*) from public.network_participation),
               (select count(*) from public.network_consent), (select count(*) from public.network_consent_document),
               (select count(*) from public.collector_location), (select count(*) from public.card_wishlist_entry),
               (select count(*) from public.card), (select count(*) from public.network_opportunity_query),
               (select count(*) from public.network_opportunity_reveal), (select count(*) from public.network_opportunity_hidden),
               (select count(*) from public.network_opportunity_view)]
    into e_counts;
  res := res || jsonb_build_object('id','99.1','ok', b_counts = e_counts and current_user = session_user,
    'detail','resíduo zero (13 contagens) e papel restaurado');

  cnt := 0; passes := 0;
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
  select seq, check_id, status, detail from pg_temp.wh_5909_validate();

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
  v_ok := coalesce(v_total = 44 and v_passes = 44 and v_gate = 'PASS' and v_trap and v_ms <= 60000, false);
  raise exception using
    errcode = case when v_ok then 'C4MOK' else 'C4MNO' end,
    message = 'MS_C4M ' || case when v_ok then 'APROVADO ' else 'REPROVADO ' end || jsonb_build_object(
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
