/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5910_RUN_r3_harness_rollback_MGMTAPI.sql — validação funcional da 5423 v1.1 (harness 5910 v1.0)
Status......: GERADO por build_r3.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (R3_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5423 implantada.
Canal.......: mesma moldura do 5905/5909: transação implícita única, trava de COMMIT, precheck (5422 e 5423
              presentes, descoberta fechada, WISHLIST_MATCHING não publicado, registro vazio), harness integral e
              sentinela que SEMPRE aborta — SQLSTATE C4TOK (aprovado) ou C4TNO (reprovado). O executor
              registra "STOP: erro no passo 2" — comportamento PREVISTO; o resultado está no stderr.
Aprovação...: 36 verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms + SQLSTATE C4TOK.
Fonte.......: 5910 v1.0 sha256 5f332a60c20fd5b5dbc54284a8b79a9521fe092251a3f3f8a6dab9bf2cd18c90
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
     or to_regclass('public.network_trade_match') is null
     or to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)') is null
     or to_regprocedure('public.network_trade_record(uuid, uuid, jsonb, text, boolean)') is null then
    raise exception 'C2 T6: 5422 ou 5423 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta aberta ou WISHLIST_MATCHING publicado — RECUSAR';
  end if;
  if exists (select 1 from public.network_trade_match) then
    raise exception 'C2 T6: registro da 5423 não vazio — RECUSAR';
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

-- @@T8 harness 5910 v1.0 (texto integral, byte a byte)
/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5910_validate_r3_trade_cards_HARNESS.sql — validação funcional da 5423 v1.1 (CI-04a-R3)
Versão......: 1.0 (2026-12-11, CI-04a-R3-HOMOLOGATION-01)
Status......: PROPOSTA — NÃO EXECUTADA. Pressupõe a 5423 v1.1 implantada (sha256 87de43e6…bdb9b). Roda SOMENTE
              dentro da moldura 5910_RUN_r3_harness_rollback_MGMTAPI.sql (transação única que SEMPRE aborta), pelo
              executor STD-005, com autorização expressa.
Isolamento..: 11 usuários, catálogo (1 coleção, 4 cartas, 4 variantes), localizações, participações, consentimentos,
              exemplares e desejos EFÊMEROS, criados num subbloco desfeito no fim (resíduo conferido em 99.1).
              Documento WISHLIST_MATCHING EFÊMERO, versão 'H5910', só dentro do subbloco. Nenhuma conta,
              consentimento, documento ou dado real é alterado.
Canal.......: com a descoberta fechada, as três funções públicas da 5423 devolvem DISCOVERY_CLOSED (provado em H11.1)
              e não podem exercitar o resto. Como no 5909, o harness usa os núcleos internos, na MESMA composição das
              públicas: wh_5910_search ≡ corpo de search_my_wishlist_trade depois das portas (núcleo QUERY + registro
              'opportunities', substituindo); wh_5910_hide ≡ corpo de hide_my_wishlist_trade (núcleo de ocultação +
              registro 'replacements', acrescentando); wh_5910_read ≡ list_my_trade_cards (núcleo da leitura). 0.1
              confere o md5 exato dos cinco corpos implantados — a composição testada é a das públicas.
Limite D-27.: 10 consultas por 60 s valem também aqui; o harness apaga as consultas do interessado EFÊMERO entre
              cenários (wh_5910_reset) — o limite em si é exercido em H10.2.
Verificações (36):
  0.1 estrutura e corpos da 5423      0.2 sem identidade: NOT_AUTHENTICATED; tabela fechada   F.1 fixture
  H01.1 cenário do defeito (estado por variante permitiria a entrada pt)   H01.2 grade só com a entrada buscada (en)
  H02.1 duas entradas buscadas: ambas   H02.2 paginação sem duplicar
  H03.1 idioma sem exemplar: não entra   H03.2 en buscada não traz pt   H03.3 nova busca da entrada substitui o registro
  H04.1 pt deixa de estar disponível: só en, sem nova consulta   H04.2 en também: nenhuma (registro permanece)
  H05.1 busca com 6 donos: 5 registrados   H05.2 ocultar: reposição registrada na entrada
  H05.3 ocultado não sustenta a carta; reposição sim
  H06.1 dono pausado sai e volta   H06.2 dono menor (elegibilidade) sai e volta
  H07.1 dono sem autorização obrigatória sai   H07.2 interessado sem WISHLIST_MATCHING / pausado: só o estado
  H08.1 dono em outra UF (fora do alcance ESTADO) sai   H08.2 alcance CIDADE do interessado exclui outro município
  H08.3 saída sem geografia (município, região, UF, bairro, CEP, faixa)
  H09.1 janela de 24 h do registro (23 h entra, 25 h sai)   H09.2 limpeza só dos próprios registros vencidos
  H10.1 leitura não consome nem grava nada   H10.2 busca sujeita a D-27 (1 por busca, 10/60 s, 100/24 h)
  H10.3 registro só aceita refs do próprio interessado e da variante   H10.4 leitura sem identidade (ref, apelido, dono)
  H11.1 rede fechada: públicas (5423 e 5422) devolvem DISCOVERY_CLOSED sem gravar nada
  H12.1 tabela e núcleos negados a authenticated   H12.2 grade de um não mostra entradas do outro
  H12.3 tentativas cruzadas não gravam nada   H12.4 desejo removido leva o registro
  H13.1 5422 intacta (13 corpos e privilégios)   H13.2 registro e leitura não alteram as tabelas da 5422
  99.1 resíduo zero
================================================================
*/

create temp table wh5910_out (kind text not null, j jsonb not null) on commit drop;

create or replace function pg_temp.wh_5910_as(p_user uuid)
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

create or replace function pg_temp.wh_5910_try(p_sql text)
returns text language plpgsql volatile as $try$
declare v text;
begin
  execute p_sql into v;
  return coalesce(v, 'OK');
exception when others then
  return sqlerrm;
end;
$try$;

create or replace function pg_temp.wh_5910_user(p_id uuid, p_tag text, p_year integer, p_month integer,
                                                p_terms text, p_privacy text)
returns void language plpgsql volatile as $u$
begin
  insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at, created_at, updated_at)
  values (p_id, 'authenticated', 'authenticated', 'wh910' || p_tag || '@example.invalid',
          jsonb_strip_nulls(jsonb_build_object('username', 'wh910' || p_tag, 'display_name', 'WH 5910 ' || p_tag,
                             'birth_year', p_year, 'birth_month', p_month,
                             'terms_version', p_terms, 'privacy_version', p_privacy)),
          now(), now(), now());
end;
$u$;

create or replace function pg_temp.wh_5910_join(p_id uuid, p_nick text, p_reach text, p_mun integer, p_purposes text[])
returns void language plpgsql volatile as $j$
declare v_fu smallint;
begin
  select m.federative_unit_code into v_fu from public.geo_br_municipality m where m.code = p_mun;
  insert into public.collector_location (user_id, federative_unit_code, municipality_code, neighborhood, postal_code)
  values (p_id, v_fu, p_mun, 'Hzbairro', '01001000');
  insert into public.network_participation (user_id, status, nickname, nickname_key, reach, activated_at)
  values (p_id, 'ACTIVE', p_nick, public.network_nickname_key(p_nick), p_reach, now());
  insert into public.network_consent (user_id, purpose, version)
  select p_id, d.purpose, d.version from public.network_consent_document d
   where d.status = 'PUBLISHED' and d.purpose = any (p_purposes);
end;
$j$;

create or replace function pg_temp.wh_5910_copy(p_owner uuid, p_variant uuid, p_lang uuid, p_cond text)
returns uuid language plpgsql volatile as $c$
declare v_inv uuid; v_id uuid;
begin
  select i.id into v_inv from public.inventory i where i.owner_user_id = p_owner;
  insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code)
  values (p_variant, p_lang, v_inv, p_cond) returning id into v_id;
  insert into public.trade_availability (physical_card_id, inventory_id, state) values (v_id, v_inv, 'AVAILABLE');
  return v_id;
end;
$c$;

-- Proteger (AVAILABLE → NOT_NEGOTIABLE) os exemplares de um dono numa variante (e idioma, se dado).
create or replace function pg_temp.wh_5910_protect(p_owner uuid, p_variant uuid, p_lang uuid)
returns void language plpgsql volatile as $p$
begin
  update public.trade_availability t set state = 'NOT_NEGOTIABLE'
   where t.physical_card_id in (select pc.id from public.physical_card pc join public.inventory iv on iv.id = pc.inventory_id
                                 where iv.owner_user_id = p_owner and pc.card_variant_id = p_variant
                                   and (p_lang is null or pc.language_id = p_lang));
end;
$p$;

-- Mesma composição de search_my_wishlist_trade depois das portas (auth.uid, descoberta).
create or replace function pg_temp.wh_5910_search(p_viewer uuid, p_entry uuid, p_conds text[])
returns jsonb language plpgsql volatile as $s$
declare v jsonb;
begin
  v := public.network_opportunity_core(p_viewer, p_entry, p_conds, 'QUERY');
  perform public.network_trade_record(p_viewer, p_entry, v, 'opportunities', true);
  insert into pg_temp.wh5910_out (kind, j) values ('search', v);
  return v;
end;
$s$;

-- Mesma composição de hide_my_wishlist_trade depois das portas.
create or replace function pg_temp.wh_5910_hide(p_viewer uuid, p_entry uuid, p_ref uuid)
returns jsonb language plpgsql volatile as $h$
declare v jsonb;
begin
  v := public.network_opportunity_hide_core(p_viewer, p_entry, p_ref);
  perform public.network_trade_record(p_viewer, p_entry, v, 'replacements', false);
  insert into pg_temp.wh5910_out (kind, j) values ('hide', v);
  return v;
end;
$h$;

-- Mesma chamada de list_my_trade_cards depois das portas.
create or replace function pg_temp.wh_5910_read(p_viewer uuid, p_limit integer, p_offset integer)
returns jsonb language plpgsql volatile as $r$
declare v jsonb;
begin
  v := public.network_trade_cards_core(p_viewer, p_limit, p_offset);
  insert into pg_temp.wh5910_out (kind, j) values ('read', v);
  return v;
end;
$r$;

create or replace function pg_temp.wh_5910_sorted(p uuid[])
returns uuid[] language sql immutable as $o$
  select coalesce(array_agg(x order by x::text), '{}') from unnest(p) x
$o$;

-- Entradas da grade (página única de 60), ordenadas pelo texto do id.
create or replace function pg_temp.wh_5910_grid(p_viewer uuid)
returns uuid[] language plpgsql volatile as $g$
declare v jsonb;
begin
  v := pg_temp.wh_5910_read(p_viewer, 60, 0);
  return pg_temp.wh_5910_sorted(array(select (t.x ->> 'entry_id')::uuid
                                        from jsonb_array_elements(coalesce(v -> 'entries', '[]'::jsonb)) t(x)));
end;
$g$;

create or replace function pg_temp.wh_5910_refs(p jsonb)
returns uuid[] language sql immutable as $n$
  select coalesce(array_agg((t.x ->> 'ref')::uuid order by t.o), '{}')
    from jsonb_array_elements(coalesce(p -> 'opportunities', p -> 'replacements', '[]'::jsonb)) with ordinality t(x, o)
$n$;

create or replace function pg_temp.wh_5910_rows(p_viewer uuid, p_entry uuid)
returns integer language sql stable as $c$
  select count(*)::integer from public.network_trade_match m where m.viewer_id = p_viewer and m.entry_id = p_entry
$c$;

create or replace function pg_temp.wh_5910_qcount(p_viewer uuid)
returns integer language sql stable as $c$
  select count(*)::integer from public.network_opportunity_query q where q.viewer_id = p_viewer
$c$;

create or replace function pg_temp.wh_5910_reset(p_viewer uuid)
returns void language sql volatile as $c$
  delete from public.network_opportunity_query q where q.viewer_id = p_viewer
$c$;

-- Estado completo de um interessado (D-27 + registro): consultas, revelações, filtro, ocultações e registro.
create or replace function pg_temp.wh_5910_snap(p_viewer uuid)
returns text language sql stable as $c$
  select md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_query x where x.viewer_id = p_viewer), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_reveal x where x.viewer_id = p_viewer), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_view x where x.viewer_id = p_viewer), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_hidden x where x.viewer_id = p_viewer), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_trade_match x where x.viewer_id = p_viewer), ''))
$c$;

-- Todas as linhas das quatro tabelas da 5422.
create or replace function pg_temp.wh_5910_snap5422()
returns text language sql stable as $c$
  select md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_query x), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_reveal x), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_view x), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_hidden x), ''))
$c$;

create or replace function pg_temp.wh_5910_validate()
returns table (seq integer, check_id text, status text, detail text)
language plpgsql
as $fn$
#variable_conflict use_column
declare
  v_sfx text := translate(lower(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)), '0123456789', 'ghijklmnop');
  v_minor date := (current_date - interval '17 years 6 months')::date;
  v_terms text; v_privacy text;
  v_game uuid; v_pt uuid; v_en uuid; v_rar uuid; v_cat uuid; v_std uuid; v_exp uuid; v_set uuid;
  k1 uuid; k2 uuid; k3 uuid; k4 uuid; vx uuid; vy uuid; vz uuid; vw uuid;
  v_u1 smallint; v_u2 smallint; v_r1 integer; m_a integer; m_b integer; m_d integer;
  u_v uuid := gen_random_uuid(); u_x uuid := gen_random_uuid();
  o1 uuid := gen_random_uuid(); o2 uuid := gen_random_uuid(); o3 uuid := gen_random_uuid();
  z uuid[] := array(select gen_random_uuid() from generate_series(1, 6));
  v_all uuid[];
  e_en uuid; e_pt uuid; e_yen uuid; e_ypt uuid; e_z uuid; e_w uuid; e_x uuid;
  i integer; n integer; n2 integer;
  j jsonb; j2 jsonb; j3 jsonb; v_txt text; v_err text; g uuid[]; g2 uuid[];
  v_refs uuid[]; v_ref uuid; r_hidden uuid; r_repl uuid; w_hidden uuid; w_repl uuid;
  r_x uuid; r_v uuid; r_z uuid; r_1 uuid;
  s_v text; s_x text; s_5422 text;
  v_reveal_refs uuid[];
  b_counts bigint[]; e_counts bigint[];
  res jsonb := '[]'::jsonb; r jsonb; cnt integer := 0; passes integer := 0; v_expected integer := 36;
begin
  -- 0. Estrutura e corpos da 5423 (os helpers repetem exatamente estas composições) -----------------------
  res := res || jsonb_build_object('id','0.1','ok',
    (select c.relrowsecurity from pg_class c where c.oid = to_regclass('public.network_trade_match'))
    and not exists (select 1 from pg_policies p where p.schemaname = 'public' and p.tablename = 'network_trade_match')
    and not has_table_privilege('authenticated', 'public.network_trade_match', 'SELECT, INSERT, UPDATE, DELETE')
    and not has_table_privilege('anon', 'public.network_trade_match', 'SELECT, INSERT, UPDATE, DELETE')
    and (select md5(p.prosrc) from pg_proc p where p.oid = to_regprocedure('public.search_my_wishlist_trade(uuid, text[])')) = '574810035599defb994fecbb45450f5f'
    and (select md5(p.prosrc) from pg_proc p where p.oid = to_regprocedure('public.hide_my_wishlist_trade(uuid, uuid)')) = '1fc606457df48d861184999d4c1a3b53'
    and (select md5(p.prosrc) from pg_proc p where p.oid = to_regprocedure('public.list_my_trade_cards(integer, integer)')) = '5d7fa2bca27c4f8468c743b3c31f6cdf'
    and (select md5(p.prosrc) from pg_proc p where p.oid = to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)')) = 'f8e708fbae040863bd5417bba278dd14'
    and (select md5(p.prosrc) from pg_proc p where p.oid = to_regprocedure('public.network_trade_record(uuid, uuid, jsonb, text, boolean)')) = '6fb81d95b22424d8631b1029ac07a748'
    and (select count(*) from pg_proc q
          where q.oid in (to_regprocedure('public.search_my_wishlist_trade(uuid, text[])'),
                          to_regprocedure('public.hide_my_wishlist_trade(uuid, uuid)'),
                          to_regprocedure('public.list_my_trade_cards(integer, integer)'))
            and q.prosecdef and q.proconfig = array['search_path=""']
            and has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 3
    and (select count(*) from pg_proc q
          where q.oid in (to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)'),
                          to_regprocedure('public.network_trade_record(uuid, uuid, jsonb, text, boolean)'))
            and not q.prosecdef and q.proconfig = array['search_path=""']
            and not has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 2
    and not public.network_discovery_open(),
    'detail','tabela com RLS, sem política nem privilégio; 5 corpos = migration v1.1; 3 públicas definer/só authenticated; 2 internas fechadas; descoberta fechada');

  perform pg_temp.wh_5910_as(null);
  v_err := pg_temp.wh_5910_try('select public.search_my_wishlist_trade(gen_random_uuid())::text')
    || ';' || pg_temp.wh_5910_try('select public.hide_my_wishlist_trade(gen_random_uuid(), gen_random_uuid())::text')
    || ';' || pg_temp.wh_5910_try('select public.list_my_trade_cards()::text');
  v_txt := pg_temp.wh_5910_try('select count(*)::text from public.network_trade_match');
  execute 'reset role';
  res := res || jsonb_build_object('id','0.2','ok',
    v_err = 'NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED' and v_txt like 'permission denied%',
    'detail','sem identidade: as 3 públicas recusam (NOT_AUTHENTICATED); leitura direta do registro negada');

  select array[(select count(*) from auth.users), (select count(*) from public.physical_card),
               (select count(*) from public.trade_availability), (select count(*) from public.network_participation),
               (select count(*) from public.network_consent), (select count(*) from public.network_consent_document),
               (select count(*) from public.collector_location), (select count(*) from public.card_wishlist_entry),
               (select count(*) from public.expansion), (select count(*) from public.card_set),
               (select count(*) from public.card), (select count(*) from public.card_variant),
               (select count(*) from public.user_age_profile), (select count(*) from public.network_opportunity_query),
               (select count(*) from public.network_opportunity_reveal), (select count(*) from public.network_opportunity_hidden),
               (select count(*) from public.network_opportunity_view), (select count(*) from public.network_trade_match)]
    into b_counts;

  begin
    -- F. Fixture -------------------------------------------------------------------------------------------
    select g0.id into v_game from public.game g0 where g0.code = 'POKEMON';
    select l.id into v_pt from public.language l where l.code = 'pt-BR';
    select l.id into v_en from public.language l where l.code = 'en';
    select t.id into v_std from public.card_variant_type t where t.game_id = v_game and t.code = 'STANDARD';
    select c.id into v_cat from public.card_category c where c.game_id = v_game and c.code = 'POKEMON';
    select c0.rarity_id into v_rar
      from public.card c0 join public.card_set cs0 on cs0.id = c0.card_set_id
      join public.expansion e0 on e0.id = cs0.expansion_id where e0.game_id = v_game limit 1;

    -- Geografia: região imediata com 2+ municípios (m_a, m_b) numa UF sem elegíveis reais; m_d noutra UF.
    select m.immediate_region_code, m.federative_unit_code into v_r1, v_u1
      from public.geo_br_municipality m join public.geo_br_municipality_point pt on pt.municipality_code = m.code
     where m.federative_unit_code not in (select e.federative_unit_code from public.network_eligible_participants() e)
     group by m.immediate_region_code, m.federative_unit_code
    having count(*) >= 2
     order by m.immediate_region_code limit 1;
    select min(m.code) into m_a from public.geo_br_municipality m
      join public.geo_br_municipality_point pt on pt.municipality_code = m.code where m.immediate_region_code = v_r1;
    select min(m.code) into m_b from public.geo_br_municipality m
      join public.geo_br_municipality_point pt on pt.municipality_code = m.code
     where m.immediate_region_code = v_r1 and m.code <> m_a;
    select min(m.federative_unit_code) into v_u2 from public.geo_br_municipality m
      join public.geo_br_municipality_point pt on pt.municipality_code = m.code
     where m.federative_unit_code <> v_u1
       and m.federative_unit_code not in (select e.federative_unit_code from public.network_eligible_participants() e);
    select min(m.code) into m_d from public.geo_br_municipality m
      join public.geo_br_municipality_point pt on pt.municipality_code = m.code where m.federative_unit_code = v_u2;

    res := res || jsonb_build_object('id','F.1','ok',
      v_game is not null and v_pt is not null and v_en is not null and v_std is not null and v_cat is not null and v_rar is not null
      and m_a is not null and m_b is not null and m_d is not null
      and (select count(*) from public.network_consent_document d
            where d.status = 'PUBLISHED' and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3
      and not exists (select 1 from public.network_consent_document d where d.status = 'PUBLISHED' and d.purpose = 'WISHLIST_MATCHING')
      and not exists (select 1 from public.network_trade_match),
      'detail','catálogo, geografia (m_a e m_b na mesma região; m_d noutra UF), 3 documentos da Rede publicados, WISHLIST_MATCHING não publicado, registro vazio');
    if v_game is null or m_a is null or m_b is null or m_d is null then
      raise exception 'MS910' using errcode = 'P0001';
    end if;

    insert into public.expansion (game_id, code, name, release_order)
    values (v_game, 'TR_' || upper(v_sfx), 'TR Harness ' || v_sfx,
            (select coalesce(max(x.release_order), 0) + 1000 from public.expansion x where x.game_id = v_game))
    returning id into v_exp;
    insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
    values (v_exp, 'TR' || upper(v_sfx), 'TR Set ' || v_sfx, 'REGULAR', 1, 4, 4) returning id into v_set;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '1', 1, 'TR X', true) returning id into k1;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '2', 2, 'TR Y', true) returning id into k2;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '3', 3, 'TR Z', true) returning id into k3;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '4', 4, 'TR W', true) returning id into k4;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k1, v_std, 1, true) returning id into vx;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k2, v_std, 1, true) returning id into vy;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k3, v_std, 1, true) returning id into vz;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k4, v_std, 1, true) returning id into vw;

    insert into public.network_consent_document (purpose, version, status, content_sha256, published_at)
    values ('WISHLIST_MATCHING', 'H5910', 'PUBLISHED', null, now());

    select d.version into v_terms from public.platform_legal_document d where d.purpose = 'GENERAL_TERMS' and d.status = 'PUBLISHED';
    select d.version into v_privacy from public.platform_legal_document d where d.purpose = 'PRIVACY_POLICY' and d.status = 'PUBLISHED';

    perform pg_temp.wh_5910_user(u_v, 'v_' || v_sfx, 1990, 1, v_terms, v_privacy);
    perform pg_temp.wh_5910_user(u_x, 'x_' || v_sfx, 1990, 1, v_terms, v_privacy);
    perform pg_temp.wh_5910_user(o1, 'o1_' || v_sfx, 1985, 3, v_terms, v_privacy);
    perform pg_temp.wh_5910_user(o2, 'o2_' || v_sfx, 1985, 3, v_terms, v_privacy);
    perform pg_temp.wh_5910_user(o3, 'o3_' || v_sfx, 1985, 3, v_terms, v_privacy);
    for i in 1..6 loop perform pg_temp.wh_5910_user(z[i], 'z' || i || '_' || v_sfx, 1985, 3, v_terms, v_privacy); end loop;
    v_all := array[u_v, u_x, o1, o2, o3] || z;

    -- Todos ativos, alcance ESTADO, em m_a. Interessados com WISHLIST_MATCHING; donos só com os três obrigatórios.
    perform pg_temp.wh_5910_join(u_v, 'Tz v ' || v_sfx, 'STATE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION','WISHLIST_MATCHING']);
    perform pg_temp.wh_5910_join(u_x, 'Tz x ' || v_sfx, 'STATE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION','WISHLIST_MATCHING']);
    perform pg_temp.wh_5910_join(o1, 'Tz o1 ' || v_sfx, 'STATE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5910_join(o2, 'Tz o2 ' || v_sfx, 'STATE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5910_join(o3, 'Tz o3 ' || v_sfx, 'STATE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    for i in 1..6 loop
      perform pg_temp.wh_5910_join(z[i], 'Tz z' || i || ' ' || v_sfx, 'STATE', m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    end loop;

    -- Exemplares: X (o1: en e pt), Y (o2: só en), Z (z1..z6: en), W (o3: pt).
    perform pg_temp.wh_5910_copy(o1, vx, v_en, 'NM');
    perform pg_temp.wh_5910_copy(o1, vx, v_pt, 'NM');
    perform pg_temp.wh_5910_copy(o2, vy, v_en, 'NM');
    for i in 1..6 loop perform pg_temp.wh_5910_copy(z[i], vz, v_en, 'NM'); end loop;
    perform pg_temp.wh_5910_copy(o3, vw, v_pt, 'NM');

    -- Desejos: o mesmo interessado tem X em en e em pt (mesma variante), Y em en e pt, Z em en, W em qualquer idioma.
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_v, vx, v_en) returning id into e_en;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_v, vx, v_pt) returning id into e_pt;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_v, vy, v_en) returning id into e_yen;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_v, vy, v_pt) returning id into e_ypt;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_v, vz, v_en) returning id into e_z;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_v, vw, null) returning id into e_w;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_x, vw, null) returning id into e_x;

    -- H01 Associação por entrada: busca SÓ da entrada en -----------------------------------------------------
    j := pg_temp.wh_5910_search(u_v, e_en, null);
    r_1 := (pg_temp.wh_5910_refs(j))[1];
    res := res || jsonb_build_object('id','H01.1','ok',
      j ->> 'status' = 'OK' and cardinality(pg_temp.wh_5910_refs(j)) = 1
      and (select x.owner_id from public.network_opportunity_reveal x where x.ref = r_1) = o1
      and exists (select 1 from public.network_opportunity_view v where v.viewer_id = u_v and v.card_variant_id = vx)
      and exists (select 1 from public.physical_card pc join public.trade_availability ta on ta.physical_card_id = pc.id
                    join public.inventory iv on iv.id = pc.inventory_id
                   where iv.owner_user_id = o1 and pc.card_variant_id = vx and pc.language_id = v_pt and ta.state = 'AVAILABLE')
      and pg_temp.wh_5910_rows(u_v, e_en) = 1 and pg_temp.wh_5910_rows(u_v, e_pt) = 0,
      'detail','cenário do defeito: o1 revelado para a variante X e com exemplar pt disponível (a associação por variante da v1.0 listaria a entrada pt); registro só na entrada en');
    g := pg_temp.wh_5910_grid(u_v);
    res := res || jsonb_build_object('id','H01.2','ok',
      g = pg_temp.wh_5910_sorted(array[e_en]),
      'detail','grade = só a entrada en; a entrada pt não aparece por compartilhar a variante');

    -- H02 Duas entradas consultadas ----------------------------------------------------------------------------
    j := pg_temp.wh_5910_search(u_v, e_pt, null);
    g := pg_temp.wh_5910_grid(u_v);
    res := res || jsonb_build_object('id','H02.1','ok',
      j ->> 'status' = 'OK' and pg_temp.wh_5910_refs(j) = array[r_1]
      and g = pg_temp.wh_5910_sorted(array[e_en, e_pt])
      and pg_temp.wh_5910_rows(u_v, e_en) = 1 and pg_temp.wh_5910_rows(u_v, e_pt) = 1,
      'detail','busca legítima da entrada pt: as duas entradas na grade, cada uma com o seu próprio registro');
    j := pg_temp.wh_5910_read(u_v, 1, 0);
    j2 := pg_temp.wh_5910_read(u_v, 1, 1);
    res := res || jsonb_build_object('id','H02.2','ok',
      jsonb_array_length(j -> 'entries') = 1 and (j -> 'has_more')::boolean
      and jsonb_array_length(j2 -> 'entries') = 1 and not (j2 -> 'has_more')::boolean
      and pg_temp.wh_5910_sorted(array[(j -> 'entries' -> 0 ->> 'entry_id')::uuid, (j2 -> 'entries' -> 0 ->> 'entry_id')::uuid]) = g,
      'detail','páginas de 1: primeira com has_more, segunda sem; juntas = a grade, sem duplicar');

    -- H04 Disponibilidade atual (sem nova consulta) ------------------------------------------------------------
    n := pg_temp.wh_5910_qcount(u_v);
    s_v := pg_temp.wh_5910_snap(u_v);
    perform pg_temp.wh_5910_protect(o1, vx, v_pt);
    g := pg_temp.wh_5910_grid(u_v);
    res := res || jsonb_build_object('id','H04.1','ok',
      g = pg_temp.wh_5910_sorted(array[e_en]) and pg_temp.wh_5910_qcount(u_v) = n and pg_temp.wh_5910_snap(u_v) = s_v,
      'detail','exemplar pt de o1 protegido: a entrada pt sai, a en fica; nenhuma consulta nova, nenhum estado alterado');
    perform pg_temp.wh_5910_protect(o1, vx, v_en);
    g := pg_temp.wh_5910_grid(u_v);
    res := res || jsonb_build_object('id','H04.2','ok',
      g = '{}'::uuid[] and pg_temp.wh_5910_rows(u_v, e_en) = 1 and pg_temp.wh_5910_rows(u_v, e_pt) = 1
      and pg_temp.wh_5910_snap(u_v) = s_v,
      'detail','exemplar en também protegido: nenhuma entrada; os registros permanecem (a revalidação é que exclui)');

    -- H03 Idioma incompatível ---------------------------------------------------------------------------------
    perform pg_temp.wh_5910_reset(u_v);
    j := pg_temp.wh_5910_search(u_v, e_ypt, null);
    g := pg_temp.wh_5910_grid(u_v);
    res := res || jsonb_build_object('id','H03.1','ok',
      j ->> 'status' = 'OK' and jsonb_array_length(j -> 'opportunities') = 0
      and pg_temp.wh_5910_rows(u_v, e_ypt) = 0 and not (e_ypt = any (g)),
      'detail','entrada pt de Y buscada, mas o2 só tem exemplar en: nada revelado, nada registrado, fora da grade');
    j := pg_temp.wh_5910_search(u_v, e_yen, null);
    g := pg_temp.wh_5910_grid(u_v);
    res := res || jsonb_build_object('id','H03.2','ok',
      cardinality(pg_temp.wh_5910_refs(j)) = 1 and e_yen = any (g) and not (e_ypt = any (g))
      and pg_temp.wh_5910_rows(u_v, e_yen) = 1 and pg_temp.wh_5910_rows(u_v, e_ypt) = 0,
      'detail','entrada en de Y buscada: entra; a pt continua fora (estado da variante não a arrasta)');
    j := pg_temp.wh_5910_search(u_v, e_yen, array['M']);
    g := pg_temp.wh_5910_grid(u_v);
    res := res || jsonb_build_object('id','H03.3','ok',
      j ->> 'status' = 'OK' and jsonb_array_length(j -> 'opportunities') = 0
      and pg_temp.wh_5910_rows(u_v, e_yen) = 0 and not (e_yen = any (g)),
      'detail','nova busca da mesma entrada (só M; o2 tem NM): substitui o registro dela, que sai da grade');

    -- H05 Ocultação e reposição ---------------------------------------------------------------------------------
    perform pg_temp.wh_5910_reset(u_v);
    j := pg_temp.wh_5910_search(u_v, e_z, null);
    v_refs := pg_temp.wh_5910_refs(j);
    g := pg_temp.wh_5910_grid(u_v);
    res := res || jsonb_build_object('id','H05.1','ok',
      cardinality(v_refs) = 5 and pg_temp.wh_5910_rows(u_v, e_z) = 5 and e_z = any (g),
      'detail','6 donos de Z: a busca revela 5 (D-18) e os 5 ficam registrados na entrada');
    r_hidden := v_refs[1];
    n := pg_temp.wh_5910_qcount(u_v);
    j2 := pg_temp.wh_5910_hide(u_v, e_z, r_hidden);
    r_repl := (pg_temp.wh_5910_refs(j2))[1];
    g := pg_temp.wh_5910_grid(u_v);
    res := res || jsonb_build_object('id','H05.2','ok',
      j2 ->> 'status' = 'OK' and (j2 -> 'hidden')::boolean and cardinality(pg_temp.wh_5910_refs(j2)) = 1
      and not (r_repl = any (v_refs))
      and exists (select 1 from public.network_trade_match m where m.viewer_id = u_v and m.entry_id = e_z and m.ref = r_repl)
      and pg_temp.wh_5910_rows(u_v, e_z) = 6 and pg_temp.wh_5910_qcount(u_v) = n and e_z = any (g),
      'detail','ocultar o 1º: reposição (6º dono) registrada na própria entrada; ocultar não conta consulta');
    select x.owner_id into w_hidden from public.network_opportunity_reveal x where x.ref = r_hidden;
    select x.owner_id into w_repl from public.network_opportunity_reveal x where x.ref = r_repl;
    for i in 1..6 loop
      if z[i] <> w_hidden and z[i] <> w_repl then perform pg_temp.wh_5910_protect(z[i], vz, null); end if;
    end loop;
    g := pg_temp.wh_5910_grid(u_v);
    perform pg_temp.wh_5910_protect(w_repl, vz, null);
    g2 := pg_temp.wh_5910_grid(u_v);
    res := res || jsonb_build_object('id','H05.3','ok',
      e_z = any (g) and not (e_z = any (g2))
      and exists (select 1 from public.physical_card pc join public.trade_availability ta on ta.physical_card_id = pc.id
                    join public.inventory iv on iv.id = pc.inventory_id
                   where iv.owner_user_id = w_hidden and pc.card_variant_id = vz and ta.state = 'AVAILABLE'),
      'detail','só o ocultado e a reposição disponíveis: a reposição sustenta a carta; sem ela, sai — o ocultado (ainda disponível) não conta');

    -- H06–H08 Participação, elegibilidade, autorizações e alcance (entrada W, qualquer idioma; dono o3) ---------
    perform pg_temp.wh_5910_reset(u_v);
    j := pg_temp.wh_5910_search(u_v, e_w, null);
    r_v := (pg_temp.wh_5910_refs(j))[1];
    g := pg_temp.wh_5910_grid(u_v);
    update public.network_participation p set status = 'PAUSED', paused_at = now() where p.user_id = o3;
    g2 := pg_temp.wh_5910_grid(u_v);
    update public.network_participation p set status = 'ACTIVE', paused_at = null where p.user_id = o3;
    res := res || jsonb_build_object('id','H06.1','ok',
      cardinality(pg_temp.wh_5910_refs(j)) = 1 and e_w = any (g) and not (e_w = any (g2))
      and e_w = any (pg_temp.wh_5910_grid(u_v)),
      'detail','entrada sem idioma com o3 (pt): entra; o3 pausado sai; reativado volta, sem nova busca');
    update public.user_age_profile a set birth_year = extract(year from v_minor)::smallint, birth_month = extract(month from v_minor)::smallint
     where a.user_id = o3;
    g2 := pg_temp.wh_5910_grid(u_v);
    update public.user_age_profile a set birth_year = 1985, birth_month = 3 where a.user_id = o3;
    res := res || jsonb_build_object('id','H06.2','ok',
      not (e_w = any (g2)) and e_w = any (pg_temp.wh_5910_grid(u_v)),
      'detail','o3 deixa de ser adulto (fora de network_eligible_participants): sai; adulto de novo: volta');

    delete from public.network_consent c where c.user_id = o3 and c.purpose = 'AGE_DECLARATION';
    g2 := pg_temp.wh_5910_grid(u_v);
    insert into public.network_consent (user_id, purpose, version)
    select o3, d.purpose, d.version from public.network_consent_document d where d.status = 'PUBLISHED' and d.purpose = 'AGE_DECLARATION';
    res := res || jsonb_build_object('id','H07.1','ok',
      not (e_w = any (g2)) and e_w = any (pg_temp.wh_5910_grid(u_v)),
      'detail','o3 retira uma autorização obrigatória: deixa de ser ACTIVE e sai; autorizada de novo: volta');
    delete from public.network_consent c where c.user_id = u_v and c.purpose = 'WISHLIST_MATCHING';
    j := pg_temp.wh_5910_read(u_v, 60, 0);
    insert into public.network_consent (user_id, purpose, version) values (u_v, 'WISHLIST_MATCHING', 'H5910');
    update public.network_participation p set status = 'PAUSED', paused_at = now() where p.user_id = u_v;
    j2 := pg_temp.wh_5910_read(u_v, 60, 0);
    update public.network_participation p set status = 'ACTIVE', paused_at = null where p.user_id = u_v;
    res := res || jsonb_build_object('id','H07.2','ok',
      j = '{"status": "NO_AUTHORIZATION"}'::jsonb and j2 = '{"status": "PAUSED"}'::jsonb
      and e_w = any (pg_temp.wh_5910_grid(u_v)),
      'detail','interessado sem WISHLIST_MATCHING: só NO_AUTHORIZATION; pausado: só PAUSED; nenhuma entrada exposta');

    update public.collector_location l set federative_unit_code = v_u2, municipality_code = m_d where l.user_id = o3;
    g2 := pg_temp.wh_5910_grid(u_v);
    update public.collector_location l set federative_unit_code = v_u1, municipality_code = m_a where l.user_id = o3;
    res := res || jsonb_build_object('id','H08.1','ok',
      not (e_w = any (g2)) and e_w = any (pg_temp.wh_5910_grid(u_v)),
      'detail','o3 muda para outra UF (interessado com alcance ESTADO): sai; de volta: entra');
    update public.collector_location l set municipality_code = m_b where l.user_id = o3;
    update public.network_participation p set reach = 'CITY' where p.user_id = u_v;
    g2 := pg_temp.wh_5910_grid(u_v);
    update public.network_participation p set reach = 'STATE' where p.user_id = u_v;
    g := pg_temp.wh_5910_grid(u_v);
    update public.collector_location l set municipality_code = m_a where l.user_id = o3;
    res := res || jsonb_build_object('id','H08.2','ok',
      not (e_w = any (g2)) and e_w = any (g),
      'detail','o3 em outro município da região e interessado com alcance CIDADE: sai; interessado ESTADO: entra');

    -- H12 Isolamento entre interessados ------------------------------------------------------------------------
    j := pg_temp.wh_5910_search(u_x, e_x, null);
    r_x := (pg_temp.wh_5910_refs(j))[1];
    perform pg_temp.wh_5910_as(u_x);
    v_txt := pg_temp.wh_5910_try('select count(*)::text from public.network_trade_match')
      || ';' || pg_temp.wh_5910_try('select public.network_trade_cards_core(''' || u_v || ''', 60, 0)::text')
      || ';' || pg_temp.wh_5910_try('select public.network_trade_record(''' || u_x || ''', ''' || e_w
                                     || ''', ''{"status": "OK"}''::jsonb, ''opportunities'', false)::text')
      || ';' || pg_temp.wh_5910_try('select count(*)::text from public.network_opportunity_reveal');
    execute 'reset role';
    res := res || jsonb_build_object('id','H12.1','ok',
      v_txt like 'permission denied%;permission denied%;permission denied%;permission denied%',
      'detail','authenticated: ler o registro, chamar o núcleo da leitura ou o registro e ler as revelações — tudo negado');
    g := pg_temp.wh_5910_grid(u_x);
    g2 := pg_temp.wh_5910_grid(u_v);
    res := res || jsonb_build_object('id','H12.2','ok',
      r_x is not null and r_x <> r_v and g = array[e_x] and not (e_x = any (g2)) and e_w = any (g2)
      and not (g && array[e_en, e_pt, e_yen, e_ypt, e_z, e_w]),
      'detail','x busca W (mesmo dono o3): ref próprio; a grade de x só tem a entrada de x; a de v não tem a de x');
    n := (select count(*) from public.network_trade_match m where m.viewer_id = u_x);
    n2 := pg_temp.wh_5910_rows(u_v, e_w);
    j := pg_temp.wh_5910_search(u_x, e_w, null);
    j2 := pg_temp.wh_5910_hide(u_x, e_x, r_v);
    perform public.network_trade_record(u_x, e_w, jsonb_build_object('status', 'OK', 'opportunities', jsonb_build_array(jsonb_build_object('ref', r_x))), 'opportunities', false);
    perform public.network_trade_record(u_x, e_x, jsonb_build_object('status', 'OK', 'opportunities', jsonb_build_array(jsonb_build_object('ref', r_v))), 'opportunities', false);
    res := res || jsonb_build_object('id','H12.3','ok',
      j = '{"status": "ENTRY_NOT_FOUND"}'::jsonb and j2 = '{"status": "NOT_FOUND"}'::jsonb
      and (select count(*) from public.network_trade_match m where m.viewer_id = u_x) = n
      and pg_temp.wh_5910_rows(u_v, e_w) = n2
      and not exists (select 1 from public.network_trade_match m where m.viewer_id = u_x and m.entry_id = e_w),
      'detail','x busca a entrada de v (ENTRY_NOT_FOUND), oculta com ref de v (NOT_FOUND), registra a entrada de v ou o ref de v: nada gravado');
    n := pg_temp.wh_5910_rows(u_v, e_pt);
    delete from public.card_wishlist_entry w where w.id = e_pt;
    res := res || jsonb_build_object('id','H12.4','ok',
      n = 1 and pg_temp.wh_5910_rows(u_v, e_pt) = 0 and pg_temp.wh_5910_rows(u_v, e_en) = 1
      and not (e_pt = any (pg_temp.wh_5910_grid(u_v))),
      'detail','desejo pt removido: o registro dele sai junto (cascata); o da entrada en fica');

    -- H09 Janela de 24 h do registro ---------------------------------------------------------------------------
    update public.network_trade_match m set revealed_at = clock_timestamp() - interval '23 hours' where m.viewer_id = u_v and m.entry_id = e_w;
    g := pg_temp.wh_5910_grid(u_v);
    update public.network_trade_match m set revealed_at = clock_timestamp() - interval '25 hours' where m.viewer_id = u_v and m.entry_id = e_w;
    g2 := pg_temp.wh_5910_grid(u_v);
    res := res || jsonb_build_object('id','H09.1','ok',
      e_w = any (g) and not (e_w = any (g2))
      and (select x.last_revealed_at > clock_timestamp() - interval '24 hours' from public.network_opportunity_reveal x where x.ref = r_v),
      'detail','registro com 23 h: entra; com 25 h: sai, mesmo com a revelação da 5422 ainda na janela dela');
    update public.network_trade_match m set revealed_at = clock_timestamp() - interval '25 hours' where m.viewer_id = u_x;
    perform pg_temp.wh_5910_reset(u_v);
    j := pg_temp.wh_5910_search(u_v, e_yen, null);
    res := res || jsonb_build_object('id','H09.2','ok',
      j ->> 'status' = 'OK' and pg_temp.wh_5910_rows(u_v, e_w) = 0 and pg_temp.wh_5910_rows(u_v, e_yen) = 1
      and (select count(*) from public.network_trade_match m where m.viewer_id = u_x) = 1,
      'detail','a busca seguinte de v limpa só os registros vencidos de v; o registro vencido de x continua (é de x)');

    -- H10 D-27 --------------------------------------------------------------------------------------------------
    s_v := pg_temp.wh_5910_snap(u_v);
    s_x := pg_temp.wh_5910_snap(u_x);
    s_5422 := pg_temp.wh_5910_snap5422();
    n := pg_temp.wh_5910_qcount(u_v);
    for i in 1..3 loop g := pg_temp.wh_5910_grid(u_v); end loop;
    j := pg_temp.wh_5910_read(u_v, 1, 0);
    res := res || jsonb_build_object('id','H10.1','ok',
      pg_temp.wh_5910_snap(u_v) = s_v and pg_temp.wh_5910_snap(u_x) = s_x and pg_temp.wh_5910_snap5422() = s_5422
      and pg_temp.wh_5910_qcount(u_v) = n and g = array[e_yen] and jsonb_array_length(j -> 'entries') = 1,
      'detail','4 leituras: consultas, revelações, filtros, ocultações e registros de v e x idênticos; nenhuma consulta contada');
    perform pg_temp.wh_5910_reset(u_v);
    j := pg_temp.wh_5910_search(u_v, e_yen, null);
    n := pg_temp.wh_5910_qcount(u_v);
    n2 := pg_temp.wh_5910_rows(u_v, e_yen);
    perform pg_temp.wh_5910_reset(u_v);
    insert into public.network_opportunity_query (viewer_id, card_variant_id, queried_at)
    select u_v, vy, clock_timestamp() - interval '5 seconds' from generate_series(1, 10);
    s_v := pg_temp.wh_5910_snap(u_v);
    j2 := pg_temp.wh_5910_search(u_v, e_yen, array['M']);
    v_txt := pg_temp.wh_5910_snap(u_v);
    perform pg_temp.wh_5910_reset(u_v);
    insert into public.network_opportunity_query (viewer_id, card_variant_id, queried_at)
    select u_v, vy, clock_timestamp() - interval '10 minutes' from generate_series(1, 100);
    s_x := pg_temp.wh_5910_snap(u_v);
    j3 := pg_temp.wh_5910_search(u_v, e_yen, array['M']);
    res := res || jsonb_build_object('id','H10.2','ok',
      j ->> 'status' = 'OK' and n = 1 and n2 = 1
      and j2 ->> 'status' = 'RATE_LIMITED' and v_txt = s_v
      and j3 ->> 'status' = 'DAILY_LIMIT' and pg_temp.wh_5910_snap(u_v) = s_x
      and pg_temp.wh_5910_rows(u_v, e_yen) = 1,
      'detail','busca aceita conta 1 consulta; 11ª em 60 s (RATE_LIMITED) e 101ª em 24 h (DAILY_LIMIT): nada gravado, registro intacto');
    perform pg_temp.wh_5910_reset(u_v);

    -- Registro forjado: ref de outro interessado, ref de outra variante, ref inexistente, resposta não OK.
    select x.ref into r_z from public.network_opportunity_reveal x where x.viewer_id = u_v and x.card_variant_id = vz limit 1;
    s_5422 := pg_temp.wh_5910_snap5422();
    n := pg_temp.wh_5910_rows(u_v, e_en);
    perform public.network_trade_record(u_v, e_en, jsonb_build_object('status', 'OK', 'opportunities',
      jsonb_build_array(jsonb_build_object('ref', r_x), jsonb_build_object('ref', r_z), jsonb_build_object('ref', gen_random_uuid()))),
      'opportunities', false);
    perform public.network_trade_record(u_v, e_en, jsonb_build_object('status', 'RATE_LIMITED', 'opportunities',
      jsonb_build_array(jsonb_build_object('ref', r_1))), 'opportunities', true);
    v_err := pg_temp.wh_5910_try('select public.network_trade_record(''' || u_v || ''', ''' || e_en
                                  || ''', ''{"status": "OK"}''::jsonb, ''outra'', false)::text');
    res := res || jsonb_build_object('id','H10.3','ok',
      n = 1 and pg_temp.wh_5910_rows(u_v, e_en) = 1
      and not exists (select 1 from public.network_trade_match m where m.viewer_id = u_v and m.entry_id = e_en and m.ref <> r_1)
      and v_err = 'INVALID_CALL',
      'detail','registro recusa ref de x, ref da variante Z, ref inexistente e resposta não OK (sem apagar o existente); chave inválida → INVALID_CALL');
    res := res || jsonb_build_object('id','H13.2','ok',
      pg_temp.wh_5910_snap5422() = s_5422,
      'detail','registros forjados não tocam as tabelas da 5422 (leituras já conferidas em H10.1)');

    -- H08.3 / H10.4 Saída da leitura: só os 12 campos de catálogo/entrada --------------------------------------
    select string_agg(t.j::text, ' ') into v_txt from pg_temp.wh5910_out t where t.kind = 'read';
    v_reveal_refs := array(select x.ref from public.network_opportunity_reveal x where x.viewer_id in (u_v, u_x));
    res := res || jsonb_build_object('id','H08.3','ok',
      position('Hzbairro' in v_txt) = 0 and position('01001000' in v_txt) = 0
      and position((select to_jsonb(m.name::text)::text from public.geo_br_municipality m where m.code = m_a) in v_txt) = 0
      and position((select to_jsonb(m.name::text)::text from public.geo_br_municipality m where m.code = m_b) in v_txt) = 0
      and position((select to_jsonb(m.immediate_region_name::text)::text from public.geo_br_municipality m where m.code = m_a) in v_txt) = 0
      and not exists (select 1 from pg_temp.wh5910_out t, jsonb_object_keys(t.j) k
                       where t.kind = 'read' and k not in ('status', 'entries', 'has_more'))
      and not exists (select 1 from pg_temp.wh5910_out t, jsonb_array_elements(coalesce(t.j -> 'entries', '[]'::jsonb)) x(o)
                       where t.kind = 'read'
                         and (select array_agg(k order by k collate "C") from jsonb_object_keys(x.o) k)
                             <> array['card_name', 'card_set_code', 'card_set_name', 'card_variant_id', 'collector_number',
                                      'collector_total', 'entry_id', 'image_path_en', 'image_path_pt', 'language_code',
                                      'variant_available', 'variant_label']),
      'detail','todas as leituras: só status/entries/has_more e os 12 campos; sem município, região, bairro, CEP, área ou faixa');
    res := res || jsonb_build_object('id','H10.4','ok',
      (select count(*) from pg_temp.wh5910_out t where t.kind = 'read') >= 10
      and not exists (select 1 from unnest(v_reveal_refs || v_all) s(id) where position(s.id::text in v_txt) > 0)
      and position('Tz ' in v_txt) = 0 and position('@example.invalid' in v_txt) = 0,
      'detail','nenhuma leitura contém ref, id de usuário, apelido ou e-mail');

    -- H11 Rede fechada: as públicas, chamadas como o interessado com registros, não expõem nem gravam nada -------
    s_v := pg_temp.wh_5910_snap(u_v);
    s_5422 := pg_temp.wh_5910_snap5422();
    perform pg_temp.wh_5910_as(u_v);
    v_txt := pg_temp.wh_5910_try('select public.search_my_wishlist_trade(''' || e_yen || ''')::text')
      || ';' || pg_temp.wh_5910_try('select public.hide_my_wishlist_trade(''' || e_yen || ''', ''' || r_v || ''')::text')
      || ';' || pg_temp.wh_5910_try('select public.list_my_trade_cards()::text')
      || ';' || pg_temp.wh_5910_try('select public.get_my_wishlist_opportunities(''' || e_yen || ''')::text')
      || ';' || pg_temp.wh_5910_try('select public.hide_my_wishlist_opportunity(''' || e_yen || ''', ''' || r_v || ''')::text');
    execute 'reset role';
    res := res || jsonb_build_object('id','H11.1','ok',
      v_txt = '{"status": "DISCOVERY_CLOSED"};{"status": "DISCOVERY_CLOSED"};{"status": "DISCOVERY_CLOSED"};{"status": "DISCOVERY_CLOSED"};{"status": "DISCOVERY_CLOSED"}'
      and pg_temp.wh_5910_snap(u_v) = s_v and pg_temp.wh_5910_snap5422() = s_5422
      and exists (select 1 from public.network_trade_match m where m.viewer_id = u_v),
      'detail','interessado com registros: as 3 públicas da 5423 e as da 5422 devolvem DISCOVERY_CLOSED; nada gravado, nada exposto');

    execute 'reset role';
    raise exception 'MS910' using errcode = 'P0001';
  exception when others then
    if sqlerrm <> 'MS910' then
      res := res || jsonb_build_object('id','X.1','ok', false, 'detail','erro inesperado: ' || sqlstate || ' ' || sqlerrm);
    end if;
  end;

  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);

  -- H13.1 5422 intacta: os 13 corpos homologados e os privilégios -----------------------------------------------
  res := res || jsonb_build_object('id','H13.1','ok',
    (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
      where s.nspname = 'public' and (p.proname, md5(p.prosrc)) in (
        ('network_reach_rank', '5bfd71121cc11aa8b6ff50f75c81a595'), ('network_band_rank', 'a5e1178c6bcfa8e32271495f161c5e08'),
        ('network_pair_in_reach', '5510a0bb5163a9fff1aa27d3b3970870'), ('network_opportunity_blocked', '1c0b95fc17b9b3f6469e454482cb4a49'),
        ('network_eligible_participants', 'e7aa8db3fb1ced70d5e19cd6a1d1d5a0'), ('network_opportunity_core', '54c8bbf63a54356687ecb6ef382ee1e3'),
        ('network_opportunity_hide_core', '5c45c9a093177070c360ad36e02090b2'), ('network_opportunity_unhide_core', '751d4b1ec710ac04bd1f57d34cdbb134'),
        ('network_opportunity_hidden_core', '8fc7e73513d5ab528986e77303899c9e'), ('get_my_wishlist_opportunities', '0129b60bcd8dc1111ca321344e6dd119'),
        ('hide_my_wishlist_opportunity', 'cd6643fdad5e9eeb6c01ff4c262c1cea'), ('unhide_my_wishlist_opportunity', '79ff0deffb75988ef677253531a9ed42'),
        ('list_my_hidden_wishlist_opportunities', '693e57d984c37564f168077d515d17a9'))) = 13
    and (select count(*) from pg_proc q
          where q.oid in (to_regprocedure('public.get_my_wishlist_opportunities(uuid, text[])'),
                          to_regprocedure('public.hide_my_wishlist_opportunity(uuid, uuid)'),
                          to_regprocedure('public.unhide_my_wishlist_opportunity(uuid, uuid)'),
                          to_regprocedure('public.list_my_hidden_wishlist_opportunities(uuid)'))
            and q.prosecdef and has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 4
    and (select count(*) from pg_proc q
          where q.oid in (to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)'),
                          to_regprocedure('public.network_opportunity_hide_core(uuid, uuid, uuid)'),
                          to_regprocedure('public.network_opportunity_unhide_core(uuid, uuid, uuid)'),
                          to_regprocedure('public.network_opportunity_hidden_core(uuid, uuid)'),
                          to_regprocedure('public.network_eligible_participants()'))
            and not q.prosecdef and not has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 5
    and (select count(*) from pg_class c
          where c.oid in ('public.network_opportunity_query'::regclass, 'public.network_opportunity_reveal'::regclass,
                          'public.network_opportunity_hidden'::regclass, 'public.network_opportunity_view'::regclass)
            and c.relrowsecurity
            and not has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
            and not has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')) = 4,
    'detail','13 corpos da 5422 = homologados; 4 públicas definer/só authenticated; núcleos fechados; 4 tabelas fechadas');

  select array[(select count(*) from auth.users), (select count(*) from public.physical_card),
               (select count(*) from public.trade_availability), (select count(*) from public.network_participation),
               (select count(*) from public.network_consent), (select count(*) from public.network_consent_document),
               (select count(*) from public.collector_location), (select count(*) from public.card_wishlist_entry),
               (select count(*) from public.expansion), (select count(*) from public.card_set),
               (select count(*) from public.card), (select count(*) from public.card_variant),
               (select count(*) from public.user_age_profile), (select count(*) from public.network_opportunity_query),
               (select count(*) from public.network_opportunity_reveal), (select count(*) from public.network_opportunity_hidden),
               (select count(*) from public.network_opportunity_view), (select count(*) from public.network_trade_match)]
    into e_counts;
  res := res || jsonb_build_object('id','99.1','ok', b_counts = e_counts and current_user = session_user,
    'detail','resíduo zero (18 contagens) e papel restaurado');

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
  select seq, check_id, status, detail from pg_temp.wh_5910_validate();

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
  v_ok := coalesce(v_total = 36 and v_passes = 36 and v_gate = 'PASS' and v_trap and v_ms <= 60000, false);
  raise exception using
    errcode = case when v_ok then 'C4TOK' else 'C4TNO' end,
    message = 'MS_C4T ' || case when v_ok then 'APROVADO ' else 'REPROVADO ' end || jsonb_build_object(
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
