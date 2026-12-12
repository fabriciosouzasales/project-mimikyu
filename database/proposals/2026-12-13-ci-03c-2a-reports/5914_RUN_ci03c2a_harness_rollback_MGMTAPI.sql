/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5914_RUN_ci03c2a_harness_rollback_MGMTAPI.sql — validação funcional da 5427 (harness 5914)
Status......: GERADO por build_ci03c2a.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI03C2A_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5427 implantada.
Canal.......: mesma moldura do 5905/5909–5913: transação implícita única, trava de COMMIT, precheck (5426 e 5427
              presentes, descoberta e conversas fechadas, WISHLIST_MATCHING não publicado, tabelas da 5427 vazias),
              harness integral e sentinela que SEMPRE aborta — SQLSTATE C3DOK (aprovado) ou C3DNO
              (reprovado). O executor registra "STOP: erro no passo 2" — comportamento PREVISTO.
Aprovação...: 28 verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms + SQLSTATE C3DOK.
Fonte.......: 5914 v1.0 sha256 b02e93b72066289a4a4a67d7f8b8935f908f6195927a8f562ab3fa2d09b5eb66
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
  if to_regclass('public.network_block') is null
     or to_regclass('public.network_report') is null
     or to_regprocedure('public.report_message(uuid, uuid, text, text, uuid)') is null then
    raise exception 'C2 T6: 5426 ou 5427 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or public.network_conversations_open()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta ou conversas abertas, ou WISHLIST_MATCHING publicado — RECUSAR';
  end if;
  if exists (select 1 from public.network_moderator) or exists (select 1 from public.network_moderator_event) or exists (select 1 from public.network_case) or exists (select 1 from public.network_report) or exists (select 1 from public.network_report_evidence) or exists (select 1 from public.network_case_note) or exists (select 1 from public.network_moderation_access) then
    raise exception 'C2 T6: tabelas da 5427 não vazias — RECUSAR';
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

-- @@T8 harness 5914 (texto integral, byte a byte)
/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5914_validate_ci03c2a_reports_HARNESS.sql — validação funcional da 5427 (CI-03c-2a, denúncias)
Versão......: 1.0 (2026-12-13, CI-03c-2a-IMPLEMENTATION-01)
Status......: PROPOSTA — NÃO EXECUTADA. Pressupõe a 5427 implantada. Roda SOMENTE dentro da moldura
              5914_RUN_ci03c2a_harness_rollback_MGMTAPI.sql (transação única que SEMPRE aborta), pelo executor STD-005,
              com autorização expressa.
Isolamento..: 9 usuários (um administrador e um moderador de FIXTURE), localizações, participações, consentimentos,
              solicitações, conexões, conversas, mensagens, bloqueios, denúncias, casos, evidências, anotações e
              registros de auditoria EFÊMEROS, num subbloco desfeito no fim (resíduo conferido em 99.1). Nenhum dado real
              é lido ou alterado. Exclusões de conta (E2) só de fixture, com o inventário removido antes.
Canal.......: denunciar, acompanhar, moderar e conceder o papel — tudo pelas PÚBLICAS, como authenticated. Mensagens
              e bloqueios pelos núcleos/públicas homologados (5425/5426).
Pares.......: A–B conversa (A denuncia B); A–D conversa com "apagar para mim"; E→B, G→B e G→C solicitações (outros
              denunciantes e limites); C e H estranhos à conversa A–B; K administrador; M moderador.
Verificações: ver o README do pacote (matriz requisito → verificação).
================================================================
*/

create temp table wh5914_out (kind text not null, j jsonb not null) on commit drop;

create or replace function pg_temp.wh_5914_as(p_user uuid)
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

-- Chamada como authenticated (p_user) — o resultado (ou o erro) volta como jsonb.
create or replace function pg_temp.wh_5914_call(p_user uuid, p_sql text)
returns jsonb language plpgsql volatile as $c$
declare v text;
begin
  perform pg_temp.wh_5914_as(p_user);
  begin
    execute p_sql into v;
  exception when others then
    v := jsonb_build_object('error', sqlerrm)::text;
  end;
  execute 'reset role';
  insert into pg_temp.wh5914_out (kind, j) values ('call', coalesce(v, 'null')::jsonb);
  return v::jsonb;
end;
$c$;

create or replace function pg_temp.wh_5914_user(p_id uuid, p_tag text, p_terms text, p_privacy text)
returns void language plpgsql volatile as $u$
begin
  insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at, created_at, updated_at)
  values (p_id, 'authenticated', 'authenticated', 'wh914' || p_tag || '@example.invalid',
          jsonb_strip_nulls(jsonb_build_object('username', 'wh914' || p_tag, 'display_name', 'WH 5914 ' || p_tag,
                             'birth_year', 1988, 'birth_month', 5,
                             'terms_version', p_terms, 'privacy_version', p_privacy)),
          now(), now(), now());
end;
$u$;

create or replace function pg_temp.wh_5914_join(p_id uuid, p_nick text, p_mun integer)
returns void language plpgsql volatile as $j$
declare v_fu smallint;
begin
  select m.federative_unit_code into v_fu from public.geo_br_municipality m where m.code = p_mun;
  insert into public.collector_location (user_id, federative_unit_code, municipality_code, neighborhood, postal_code)
  values (p_id, v_fu, p_mun, 'Kdbairro', '01001000');
  insert into public.network_participation (user_id, status, nickname, nickname_key, reach, activated_at)
  values (p_id, 'ACTIVE', p_nick, public.network_nickname_key(p_nick), 'STATE', now() - interval '30 days');
  insert into public.network_consent (user_id, purpose, version)
  select p_id, d.purpose, d.version from public.network_consent_document d
   where d.status = 'PUBLISHED' and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION');
end;
$j$;

-- Conexão aceita (5424): solicitação ACCEPTED + conexão ativa. Fixture; o aceite foi homologado pelo 5911.
create or replace function pg_temp.wh_5914_conn(p_from uuid, p_to uuid, p_variant uuid, p_lang uuid)
returns uuid language plpgsql volatile as $f$
declare v_req uuid; v_conn uuid; v_at timestamptz := clock_timestamp() - interval '1 day';
begin
  insert into public.network_connection_request
    (requester_id, recipient_id, request_key, entry_id, card_variant_id, wish_language_id, copy_language_id, copy_condition,
     status, created_at, expires_at, responded_at, closed_at)
  values (p_from, p_to, gen_random_uuid(), null, p_variant, null, p_lang, 'NM', 'ACCEPTED', v_at, v_at + interval '14 days',
          v_at + interval '1 hour', v_at + interval '1 hour')
  returning id into v_req;
  insert into public.network_connection (user_low, user_high, request_id, created_at)
  values (least(p_from, p_to), greatest(p_from, p_to), v_req, v_at + interval '1 hour')
  returning id into v_conn;
  return v_conn;
end;
$f$;

create or replace function pg_temp.wh_5914_pending(p_from uuid, p_to uuid, p_variant uuid, p_lang uuid)
returns uuid language plpgsql volatile as $f$
declare v_req uuid; v_at timestamptz := clock_timestamp() - interval '1 hour';
begin
  insert into public.network_connection_request
    (requester_id, recipient_id, request_key, entry_id, card_variant_id, wish_language_id, copy_language_id, copy_condition,
     status, created_at, expires_at)
  values (p_from, p_to, gen_random_uuid(), null, p_variant, null, p_lang, 'NM', 'PENDING', v_at, v_at + interval '14 days')
  returning id into v_req;
  return v_req;
end;
$f$;

-- Mesma composição de send_my_message depois das portas (5425).
create or replace function pg_temp.wh_5914_msg(p_viewer uuid, p_conn uuid, p_body text)
returns uuid language plpgsql volatile as $m$
declare v jsonb;
begin
  v := public.network_message_send_core(p_viewer, p_conn, p_body, gen_random_uuid());
  insert into pg_temp.wh5914_out (kind, j) values ('msg', v);
  return (v ->> 'message_id')::uuid;
end;
$m$;

create or replace function pg_temp.wh_5914_repmsg(p_user uuid, p_conn uuid, p_msg uuid, p_cat text, p_key uuid)
returns jsonb language plpgsql volatile as $r$
begin
  return pg_temp.wh_5914_call(p_user, 'select public.report_message(''' || p_conn || ''', ''' || p_msg || ''', ''' || p_cat
                                      || ''', null, ''' || p_key || ''')::text');
end;
$r$;

create or replace function pg_temp.wh_5914_repcol(p_user uuid, p_ctx text, p_ref uuid, p_cat text, p_key uuid)
returns jsonb language plpgsql volatile as $r$
begin
  return pg_temp.wh_5914_call(p_user, 'select public.report_collector(''' || p_ctx || ''', ''' || p_ref || ''', ''' || p_cat
                                      || ''', ''Kd-detalhe confidencial'', ''' || p_key || ''')::text');
end;
$r$;

create or replace function pg_temp.wh_5914_mod(p_user uuid, p_sql text)
returns jsonb language plpgsql volatile as $r$
begin
  return pg_temp.wh_5914_call(p_user, p_sql);
end;
$r$;

create or replace function pg_temp.wh_5914_item(p_list jsonb, p_key text, p_field text, p_id uuid)
returns jsonb language sql immutable as $i$
  select x from jsonb_array_elements(coalesce(p_list -> p_key, '[]'::jsonb)) x where x ->> p_field = p_id::text limit 1
$i$;

create or replace function pg_temp.wh_5914_validate()
returns table (seq integer, check_id text, status text, detail text)
language plpgsql
as $fn$
#variable_conflict use_column
declare
  v_sfx text := translate(lower(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)), '0123456789', 'ghijklmnop');
  v_terms text; v_privacy text;
  v_game uuid; v_pt uuid; v_rar uuid; v_cat uuid; v_std uuid; v_exp uuid; v_set uuid; k1 uuid; vx uuid; m_a integer;
  u_a uuid := gen_random_uuid(); u_b uuid := gen_random_uuid(); u_c uuid := gen_random_uuid(); u_d uuid := gen_random_uuid();
  u_e uuid := gen_random_uuid(); u_g uuid := gen_random_uuid(); u_k uuid := gen_random_uuid(); u_m uuid := gen_random_uuid();
  u_h uuid := gen_random_uuid();
  v_all uuid[];
  c_ab uuid; c_ad uuid; q_eb uuid; q_gb uuid; q_gc uuid; x_ab uuid;
  b1 uuid; a1 uuid; b2 uuid; a2 uuid; b3 uuid; a3 uuid; b4 uuid; b5 uuid; d1 uuid; d2 uuid; d3 uuid; d4 uuid;
  r_msg uuid; r_col uuid; r_hid uuid; r_e uuid; r_blk uuid; r_ba uuid; r_g uuid; r_gc uuid; s_g text; s_pg text;
  k_msg uuid := gen_random_uuid(); k_col uuid := gen_random_uuid();
  v_case uuid; v_case_a uuid; v_case2 uuid; v_case3 uuid;
  n integer; n2 integer; n3 integer; i integer;
  j jsonb; j2 jsonb; j3 jsonb; j4 jsonb; j5 jsonb; j6 jsonb; j7 jsonb; v_txt text; v_err text;
  b_counts bigint[]; e_counts bigint[];
  res jsonb := '[]'::jsonb; r jsonb; cnt integer := 0; passes integer := 0; v_expected integer := 28;
begin
  -- 0. Estrutura e corpos da 5427 -----------------------------------------------------------------------
  res := res || jsonb_build_object('id','0.1','ok',
    (select count(*) from pg_class c
      where c.oid in (to_regclass('public.network_moderator'), to_regclass('public.network_moderator_event'),
                      to_regclass('public.network_case'), to_regclass('public.network_report'),
                      to_regclass('public.network_report_evidence'), to_regclass('public.network_case_note'),
                      to_regclass('public.network_moderation_access'))
        and c.relrowsecurity
        and not has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
        and not has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')) = 7
    and not exists (select 1 from pg_policies p where p.schemaname = 'public'
                     and p.tablename in ('network_moderator', 'network_moderator_event', 'network_case', 'network_report',
                                         'network_report_evidence', 'network_case_note', 'network_moderation_access'))
    and (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where s.nspname = 'public' and (p.proname, md5(p.prosrc)) in (
            ('admin_grant_network_moderator', '3a965ec0f9481e6a41943f217198aec8'),
            ('admin_revoke_network_moderator', '1d125eeaeb1155fcd27df68464fccbef'),
            ('list_my_reports', '53c9bcc4d384a3842dc3b68a0410adde'),
            ('moderation_add_note', '4c70f1fe71a1656d91d81fc1a5f28412'),
            ('moderation_close_case', 'e2ec958e5ef764a4c86af42ca6b3f53b'),
            ('moderation_get_case', 'bbdd3c543ad8c9f651e966038609d096'),
            ('moderation_get_evidence', 'd687ea9876a83214f0f61954b2c77cc8'),
            ('moderation_indicators', 'efbeda265c440c26611475ca32226cbb'),
            ('moderation_list_cases', '9e589d17f7aec55eb2c0a2f0e19d14a6'),
            ('moderation_reveal_reporter', '349ed4e3754aabe2e0aabf915fd6ad5e'),
            ('moderation_set_priority', 'eac4f2b56818f2cb4a1195c172e062aa'),
            ('moderation_start_review', 'ea0068000b2278ecabc1736810b3babf'),
            ('moderation_whoami', '2a47d7b9b1217b2d57995db4354daa5a'),
            ('network_is_moderator', '6182b1fa15d868f1f4f1039d7d12982f'),
            ('network_moderation_log', '6cbf4793dd759587c28cc0cab84e6e58'),
            ('network_report_create', '3ecb23361d58fa52ff874378a421c794'),
            ('network_report_priority', '0ba64b12fd3dba0a0857053ce212c7a8'),
            ('network_report_purge', 'ba6c69d810bf790af321e59735c17b95'),
            ('report_collector', '7877c81e1214ffd9d8e21f8add3c89d7'),
            ('report_message', '796681ae9d3712e89a24e2c3234131db'))) = 20
    and (select count(*) from pg_proc q join pg_namespace s on s.oid = q.pronamespace
          where s.nspname = 'public' and q.proname in ('report_collector', 'report_message', 'list_my_reports', 'moderation_whoami',
                       'moderation_list_cases', 'moderation_get_case', 'moderation_start_review', 'moderation_set_priority',
                       'moderation_get_evidence', 'moderation_reveal_reporter', 'moderation_add_note', 'moderation_close_case',
                       'moderation_indicators', 'admin_grant_network_moderator', 'admin_revoke_network_moderator')
            and q.prosecdef and q.proconfig = array['search_path=""']
            and has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 15
    and (select count(*) from pg_proc q join pg_namespace s on s.oid = q.pronamespace
          where s.nspname = 'public' and q.proname in ('network_report_priority', 'network_is_moderator', 'network_report_create',
                                                       'network_moderation_log', 'network_report_purge')
            and not q.prosecdef and q.proconfig = array['search_path=""']
            and not has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 5
    and exists (select 1 from cron.job jb where jb.jobname = 'network-reports-daily-purge' and jb.schedule = '15 4 * * *' and jb.active
                 and jb.command = ' set statement_timeout = ''5min''; select public.network_report_purge(); ')
    and not exists (select 1 from public.network_moderator),
    'detail','7 tabelas privadas; 20 corpos = migration; 15 públicas definer/só authenticated; 5 internas fechadas; retenção agendada; nenhum moderador concedido');

  v_txt := (pg_temp.wh_5914_call(null, 'select public.report_collector(''CONNECTION'', gen_random_uuid(), ''SPAM'', null, gen_random_uuid())::text') ->> 'error')
    || ';' || (pg_temp.wh_5914_call(null, 'select public.moderation_list_cases()::text') ->> 'error')
    || ';' || (pg_temp.wh_5914_call(null, 'select public.admin_grant_network_moderator(gen_random_uuid(), false, ''justificativa longa'')::text') ->> 'error');
  v_err := (pg_temp.wh_5914_call(null, 'select count(*)::text from public.network_report_evidence') ->> 'error')
    || ';' || (pg_temp.wh_5914_call(gen_random_uuid(), 'select count(*)::text from public.network_report') ->> 'error');
  res := res || jsonb_build_object('id','0.2','ok',
    v_txt = 'NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED' and v_err like 'permission denied%;permission denied%',
    'detail','sem identidade: as públicas recusam; leitura direta de denúncias e evidências negada');

  select array[(select count(*) from auth.users), (select count(*) from public.inventory), (select count(*) from public.admin_user),
               (select count(*) from public.network_participation), (select count(*) from public.network_consent),
               (select count(*) from public.collector_location), (select count(*) from public.expansion),
               (select count(*) from public.card_set), (select count(*) from public.card), (select count(*) from public.card_variant),
               (select count(*) from public.network_connection_request), (select count(*) from public.network_connection),
               (select count(*) from public.network_notification), (select count(*) from public.network_conversation),
               (select count(*) from public.network_conversation_member), (select count(*) from public.network_message),
               (select count(*) from public.network_block), (select count(*) from public.network_conversation_block),
               (select count(*) from public.network_moderator), (select count(*) from public.network_moderator_event),
               (select count(*) from public.network_case), (select count(*) from public.network_report),
               (select count(*) from public.network_report_evidence), (select count(*) from public.network_case_note),
               (select count(*) from public.network_moderation_access)]
    into b_counts;

  begin
    -- F. Fixture -------------------------------------------------------------------------------------------
    select g0.id into v_game from public.game g0 where g0.code = 'POKEMON';
    select l.id into v_pt from public.language l where l.code = 'pt-BR';
    select t.id into v_std from public.card_variant_type t where t.game_id = v_game and t.code = 'STANDARD';
    select c.id into v_cat from public.card_category c where c.game_id = v_game and c.code = 'POKEMON';
    select c0.rarity_id into v_rar
      from public.card c0 join public.card_set cs0 on cs0.id = c0.card_set_id
      join public.expansion e0 on e0.id = cs0.expansion_id where e0.game_id = v_game limit 1;
    select min(m.code) into m_a from public.geo_br_municipality m
      join public.geo_br_municipality_point pt on pt.municipality_code = m.code;
    res := res || jsonb_build_object('id','F.1','ok',
      v_game is not null and v_pt is not null and v_std is not null and v_cat is not null and v_rar is not null and m_a is not null
      and (select count(*) from public.network_consent_document d
            where d.status = 'PUBLISHED' and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3
      and not exists (select 1 from public.network_report) and not exists (select 1 from public.network_case),
      'detail','catálogo, município, 3 documentos da Rede publicados, 5427 vazia');
    if v_game is null or m_a is null then
      raise exception 'MS914' using errcode = 'P0001';
    end if;

    insert into public.expansion (game_id, code, name, release_order)
    values (v_game, 'KD_' || upper(v_sfx), 'KD Harness ' || v_sfx,
            (select coalesce(max(x.release_order), 0) + 1000 from public.expansion x where x.game_id = v_game))
    returning id into v_exp;
    insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
    values (v_exp, 'KD' || upper(v_sfx), 'KD Set ' || v_sfx, 'REGULAR', 1, 1, 1) returning id into v_set;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '1', 1, 'KD X', true) returning id into k1;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k1, v_std, 1, true) returning id into vx;
    select d.version into v_terms from public.platform_legal_document d where d.purpose = 'GENERAL_TERMS' and d.status = 'PUBLISHED';
    select d.version into v_privacy from public.platform_legal_document d where d.purpose = 'PRIVACY_POLICY' and d.status = 'PUBLISHED';

    perform pg_temp.wh_5914_user(u_a, 'a_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5914_user(u_b, 'b_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5914_user(u_c, 'c_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5914_user(u_d, 'd_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5914_user(u_e, 'e_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5914_user(u_g, 'g_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5914_user(u_k, 'k_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5914_user(u_m, 'm_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5914_user(u_h, 'h_' || v_sfx, v_terms, v_privacy);
    v_all := array[u_a, u_b, u_c, u_d, u_e, u_g, u_k, u_m, u_h];
    perform pg_temp.wh_5914_join(u_a, 'Kd a ' || v_sfx, m_a);
    perform pg_temp.wh_5914_join(u_b, 'Kd b ' || v_sfx, m_a);
    perform pg_temp.wh_5914_join(u_c, 'Kd c ' || v_sfx, m_a);
    perform pg_temp.wh_5914_join(u_d, 'Kd d ' || v_sfx, m_a);
    perform pg_temp.wh_5914_join(u_e, 'Kd e ' || v_sfx, m_a);
    perform pg_temp.wh_5914_join(u_g, 'Kd g ' || v_sfx, m_a);
    perform pg_temp.wh_5914_join(u_h, 'Kd h ' || v_sfx, m_a);
    insert into public.admin_user (id, granted_by) values (u_k, null);

    -- A–B: B1 A1 B2 A2 B3 A3 B4 [denunciada] B5 (posterior).
    c_ab := pg_temp.wh_5914_conn(u_a, u_b, vx, v_pt);
    b1 := pg_temp.wh_5914_msg(u_b, c_ab, 'Kd-msg-b1');
    a1 := pg_temp.wh_5914_msg(u_a, c_ab, 'Kd-msg-a1');
    b2 := pg_temp.wh_5914_msg(u_b, c_ab, 'Kd-msg-b2');
    a2 := pg_temp.wh_5914_msg(u_a, c_ab, 'Kd-msg-a2');
    b3 := pg_temp.wh_5914_msg(u_b, c_ab, 'Kd-msg-b3');
    a3 := pg_temp.wh_5914_msg(u_a, c_ab, 'Kd-msg-a3');
    b4 := pg_temp.wh_5914_msg(u_b, c_ab, 'Kd-msg-b4');
    b5 := pg_temp.wh_5914_msg(u_b, c_ab, 'Kd-msg-b5');
    select x.id into x_ab from public.network_conversation x where x.connection_key = c_ab;
    -- A–D: D1 D2, A apaga para si, D3 D4.
    c_ad := pg_temp.wh_5914_conn(u_d, u_a, vx, v_pt);
    d1 := pg_temp.wh_5914_msg(u_d, c_ad, 'Kd-msg-d1');
    d2 := pg_temp.wh_5914_msg(u_d, c_ad, 'Kd-msg-d2');
    j := pg_temp.wh_5914_call(u_a, 'select public.hide_my_conversation(''' || c_ad || ''')::text');
    d3 := pg_temp.wh_5914_msg(u_d, c_ad, 'Kd-msg-d3');
    d4 := pg_temp.wh_5914_msg(u_d, c_ad, 'Kd-msg-d4');
    q_eb := pg_temp.wh_5914_pending(u_e, u_b, vx, v_pt);
    q_gb := pg_temp.wh_5914_pending(u_g, u_b, vx, v_pt);
    q_gc := pg_temp.wh_5914_pending(u_g, u_c, vx, v_pt);

    -- R. Denúncias e evidências --------------------------------------------------------------------------
    j := pg_temp.wh_5914_repmsg(u_a, c_ab, b4, 'HARASSMENT', k_msg);
    r_msg := (j ->> 'report_id')::uuid;
    select r0.case_id into v_case from public.network_report r0 where r0.id = r_msg;
    res := res || jsonb_build_object('id','R1.1','ok',
      j ->> 'status' = 'RECEIVED' and r_msg is not null and v_case is not null
      and (select count(*) from public.network_report_evidence e where e.report_id = r_msg) = 6
      and (select array_agg(e.source_message_id order by e.ordinal) from public.network_report_evidence e where e.report_id = r_msg)
          = array[b4, a3, b3, a2, b2, a1]
      and (select array_agg(e.author_role order by e.ordinal) from public.network_report_evidence e where e.report_id = r_msg)
          = array['REPORTED', 'REPORTER', 'REPORTED', 'REPORTER', 'REPORTED', 'REPORTER']
      and not exists (select 1 from public.network_report_evidence e where e.report_id = r_msg and e.source_message_id in (b1, b5))
      and (select c.priority from public.network_case c where c.id = v_case) = 'HIGH'
      and (select r0.reported_id = u_b and r0.reporter_id = u_a and r0.status = 'RECEIVED' from public.network_report r0 where r0.id = r_msg),
      'detail','mensagem recebida: a denunciada e as 5 anteriores, em ordem, por papel; nenhuma posterior (B5) nem a 7ª (B1); caso aberto com prioridade pela categoria grave');
    j := pg_temp.wh_5914_repmsg(u_a, c_ab, a3, 'SPAM', gen_random_uuid());
    j2 := pg_temp.wh_5914_repmsg(u_a, c_ab, gen_random_uuid(), 'SPAM', gen_random_uuid());
    res := res || jsonb_build_object('id','R1.2','ok',
      j = '{"status": "NOT_FOUND"}'::jsonb and j2 = j
      and (select count(*) from public.network_report r0 where r0.reporter_id = u_a) = 1,
      'detail','a própria mensagem (ou uma inexistente) não pode ser denunciada — a mesma resposta neutra');
    j := pg_temp.wh_5914_repmsg(u_a, c_ad, d4, 'OFFENSIVE', gen_random_uuid());
    r_hid := (j ->> 'report_id')::uuid;
    j2 := pg_temp.wh_5914_repmsg(u_a, c_ad, d1, 'OFFENSIVE', gen_random_uuid());
    res := res || jsonb_build_object('id','R1.3','ok',
      j ->> 'status' = 'RECEIVED'
      and (select array_agg(e.source_message_id order by e.ordinal) from public.network_report_evidence e where e.report_id = r_hid) = array[d4, d3]
      and j2 = '{"status": "NOT_FOUND"}'::jsonb,
      'detail','mensagens que o denunciante apagou para si ficam fora da evidência e não podem ser denunciadas');
    j := pg_temp.wh_5914_repcol(u_a, 'CONNECTION', c_ab, 'FRAUD', k_col);
    r_col := (j ->> 'report_id')::uuid;
    j2 := pg_temp.wh_5914_repcol(u_e, 'REQUEST', q_eb, 'SPAM', gen_random_uuid());
    r_e := (j2 ->> 'report_id')::uuid;
    res := res || jsonb_build_object('id','R1.4','ok',
      j ->> 'status' = 'RECEIVED' and j2 ->> 'status' = 'RECEIVED'
      and (select r0.case_id from public.network_report r0 where r0.id = r_col) = v_case
      and (select r0.case_id from public.network_report r0 where r0.id = r_e) = v_case
      and not exists (select 1 from public.network_report_evidence e where e.report_id in (r_col, r_e))
      and (select r0.context_snapshot ->> 'nickname' from public.network_report r0 where r0.id = r_col) = 'Kd b ' || v_sfx
      and (select r0.details from public.network_report r0 where r0.id = r_col) = 'Kd-detalhe confidencial'
      and (select count(*) from public.network_report r0 where r0.case_id = v_case) = 3,
      'detail','denúncia de colecionador (conexão e solicitação): só metadados do contexto, nenhuma mensagem; denúncias distintas no mesmo caso, sem fusão');
    j := pg_temp.wh_5914_repmsg(u_a, c_ab, b4, 'HARASSMENT', k_msg);
    j2 := pg_temp.wh_5914_repmsg(u_a, c_ab, b4, 'OTHER', gen_random_uuid());
    j3 := pg_temp.wh_5914_repcol(u_a, 'CONNECTION', c_ab, 'OTHER', gen_random_uuid());
    res := res || jsonb_build_object('id','R1.5','ok',
      (j ->> 'report_id')::uuid = r_msg and (j2 ->> 'report_id')::uuid = r_msg and (j3 ->> 'report_id')::uuid = r_col
      and (select count(*) from public.network_report r0 where r0.reporter_id = u_a) = 3
      and (select count(*) from public.network_report_evidence e where e.report_id = r_msg) = 6,
      'detail','idempotência: mesma chave, mesma mensagem ou mesmo colecionador em aberto devolvem a denúncia existente, sem duplicar evidência');
    insert into public.network_report (case_id, reporter_id, reported_id, report_key, target_kind, context_kind, category,
                                       message_id, context_snapshot, created_at)
    select v_case, u_g, u_b, gen_random_uuid(), 'MESSAGE', 'MESSAGE', 'SPAM', gen_random_uuid(), '{}'::jsonb, clock_timestamp() - interval '1 hour'
      from generate_series(1, 10);
    j := pg_temp.wh_5914_repcol(u_g, 'REQUEST', q_gb, 'SPAM', gen_random_uuid());
    j2 := pg_temp.wh_5914_repcol(u_g, 'REQUEST', q_gb, 'HARASSMENT', gen_random_uuid());
    r_g := (j2 ->> 'report_id')::uuid;
    insert into public.network_report (case_id, reporter_id, reported_id, report_key, target_kind, context_kind, category,
                                       message_id, context_snapshot, created_at)
    select v_case, u_g, u_b, gen_random_uuid(), 'MESSAGE', 'MESSAGE', 'FRAUD', gen_random_uuid(), '{}'::jsonb, clock_timestamp() - interval '1 hour'
      from generate_series(1, 19);
    j3 := pg_temp.wh_5914_repcol(u_g, 'CONNECTION', gen_random_uuid(), 'FRAUD', gen_random_uuid());
    res := res || jsonb_build_object('id','R1.6','ok',
      j = '{"status": "LIMIT"}'::jsonb and j2 ->> 'status' = 'RECEIVED' and r_g is not null
      and j3 = '{"status": "NOT_FOUND"}'::jsonb
      and (pg_temp.wh_5914_repcol(u_g, 'REQUEST', q_gb, 'PERSONAL_DATA', gen_random_uuid()) ->> 'report_id')::uuid = r_g,
      'detail','antiabuso: 10 comuns/24 h barra a 11ª comum, mas uma grave passa (relato grave não é impedido); referência sem vínculo = NOT_FOUND');
    -- R1.7 (AUDIT-CORRECTION-01): teto geral, exceção grave para situação nova, teto absoluto, sem sanção, isolamento.
    delete from public.network_report r0 where r0.reporter_id = u_g and r0.id <> r_g;
    s_g := (select r0.status from public.network_report r0 where r0.id = r_g);
    s_pg := (select p.status from public.network_participation p where p.user_id = u_g);
    -- Total no teto geral: r_g (grave contra B) + 9 comuns + 20 graves, todos contra B = 30.
    insert into public.network_report (case_id, reporter_id, reported_id, report_key, target_kind, context_kind, category,
                                       message_id, context_snapshot, created_at)
    select v_case, u_g, u_b, gen_random_uuid(), 'MESSAGE', 'MESSAGE', 'SPAM', gen_random_uuid(), '{}'::jsonb, clock_timestamp() - interval '1 hour'
      from generate_series(1, 9);
    insert into public.network_report (case_id, reporter_id, reported_id, report_key, target_kind, context_kind, category,
                                       message_id, context_snapshot, created_at)
    select v_case, u_g, u_b, gen_random_uuid(), 'MESSAGE', 'MESSAGE', 'FRAUD', gen_random_uuid(), '{}'::jsonb, clock_timestamp() - interval '1 hour'
      from generate_series(1, 20);
    j := pg_temp.wh_5914_repcol(u_g, 'REQUEST', q_gc, 'SPAM', gen_random_uuid());
    j2 := pg_temp.wh_5914_repcol(u_g, 'REQUEST', q_gc, 'FRAUD', gen_random_uuid());
    r_gc := (j2 ->> 'report_id')::uuid;
    j3 := pg_temp.wh_5914_repcol(u_g, 'REQUEST', q_gc, 'HARASSMENT', gen_random_uuid());
    -- Mesma pessoa (B) já denunciada como grave nas 24 h: sem exceção acima do teto geral.
    update public.network_report r0 set status = 'CONCLUDED' where r0.id = r_g;
    j4 := pg_temp.wh_5914_repcol(u_g, 'REQUEST', q_gb, 'FRAUD', gen_random_uuid());
    update public.network_report r0 set status = s_g where r0.id = r_g;
    -- Teto absoluto: com C de novo "situação nova", 49 ainda recebe; 50 recusa.
    delete from public.network_report r0 where r0.id = r_gc;
    insert into public.network_report (case_id, reporter_id, reported_id, report_key, target_kind, context_kind, category,
                                       message_id, context_snapshot, created_at)
    select v_case, u_g, u_b, gen_random_uuid(), 'MESSAGE', 'MESSAGE', 'FRAUD', gen_random_uuid(), '{}'::jsonb, clock_timestamp() - interval '1 hour'
      from generate_series(1, 19);
    j5 := pg_temp.wh_5914_repcol(u_g, 'REQUEST', q_gc, 'FRAUD', gen_random_uuid());
    delete from public.network_report r0 where r0.id = (j5 ->> 'report_id')::uuid;
    insert into public.network_report (case_id, reporter_id, reported_id, report_key, target_kind, context_kind, category,
                                       message_id, context_snapshot, created_at)
    select v_case, u_g, u_b, gen_random_uuid(), 'MESSAGE', 'MESSAGE', 'FRAUD', gen_random_uuid(), '{}'::jsonb, clock_timestamp() - interval '1 hour'
      from generate_series(1, 1);
    j6 := pg_temp.wh_5914_repcol(u_g, 'REQUEST', q_gc, 'PERSONAL_DATA', gen_random_uuid());
    -- Isolamento: o volume de G não limita C, que denuncia G pela solicitação recebida.
    j7 := pg_temp.wh_5914_repcol(u_c, 'REQUEST', q_gc, 'HARASSMENT', gen_random_uuid());
    res := res || jsonb_build_object('id','R1.7','ok',
      j = '{"status": "LIMIT"}'::jsonb
      and j2 ->> 'status' = 'RECEIVED' and r_gc is not null and (j2 -> 'created') is null
      and (j3 ->> 'report_id')::uuid = r_gc
      and j4 = '{"status": "LIMIT"}'::jsonb
      and j5 ->> 'status' = 'RECEIVED'
      and j6 = '{"status": "LIMIT"}'::jsonb
      and (select count(*) from public.network_report r0
            where r0.reporter_id = u_g and r0.created_at > clock_timestamp() - interval '24 hours') = 50
      and j7 ->> 'status' = 'RECEIVED'
      and (select count(*) from public.network_case c where c.reported_id = u_g)
          = (select count(*) from public.network_report r0 where r0.reported_id = u_g and r0.reporter_id = u_c)
      and (select p.status from public.network_participation p where p.user_id = u_g) is not distinct from s_pg
      and not exists (select 1 from public.network_block bk where bk.blocker_id = u_g or bk.blocked_id = u_g),
      'detail','teto geral 30/24 h: comum recusada; grave contra pessoa nova recebida (exceção), repetida devolvida, mesma pessoa recusada; teto absoluto 50/24 h; sem sanção ao denunciante; volume de um não limita outro');
    delete from public.network_case c where c.reported_id in (u_g, u_c);
    delete from public.network_report r0 where r0.reporter_id = u_g and r0.id <> r_g;
    j2 := pg_temp.wh_5914_call(u_c, 'select public.list_my_reports()::text');
    j4 := pg_temp.wh_5914_repmsg(u_h, c_ab, b4, 'FRAUD', gen_random_uuid());
    res := res || jsonb_build_object('id','R1.8','ok',
      j4 = '{"status": "NOT_FOUND"}'::jsonb
      and pg_temp.wh_5914_repcol(u_c, 'CONNECTION', c_ab, 'SPAM', gen_random_uuid()) = '{"status": "NOT_FOUND"}'::jsonb
      and j2 -> 'reports' = '[]'::jsonb,
      'detail','isolamento: estranho não denuncia mensagem nem colecionador de conversa alheia e não vê denúncias de ninguém');

    -- B. Bloqueios -----------------------------------------------------------------------------------------
    n := (select count(*) from public.network_block);
    j := pg_temp.wh_5914_call(u_a, 'select public.block_my_collector(''CONNECTION'', ''' || c_ab || ''', gen_random_uuid())::text');
    j2 := pg_temp.wh_5914_repmsg(u_a, c_ab, b5, 'HARASSMENT', gen_random_uuid());
    r_blk := (j2 ->> 'report_id')::uuid;
    j3 := pg_temp.wh_5914_repmsg(u_b, c_ab, a3, 'SPAM', gen_random_uuid());
    j4 := pg_temp.wh_5914_repcol(u_b, 'CONNECTION', c_ab, 'OTHER', gen_random_uuid());
    r_ba := (j4 ->> 'report_id')::uuid;
    res := res || jsonb_build_object('id','B1.1','ok',
      j ->> 'status' = 'BLOCKED' and j2 ->> 'status' = 'RECEIVED'
      and (select count(*) from public.network_report_evidence e where e.report_id = r_blk) = 6
      and j3 = '{"status": "NOT_FOUND"}'::jsonb and j4 ->> 'status' = 'RECEIVED'
      and (select r0.reported_id from public.network_report r0 where r0.id = r_ba) = u_a
      and (select count(*) from public.network_block) = n + 1,
      'detail','quem bloqueou denuncia mensagem enquanto lê; quem foi bloqueado não denuncia mensagem (sem leitura), mas denuncia o colecionador; denunciar não mexe em bloqueios');
    j := pg_temp.wh_5914_call(u_b, 'select public.block_my_collector(''CONNECTION'', ''' || c_ab || ''', gen_random_uuid())::text');
    j2 := pg_temp.wh_5914_repmsg(u_a, c_ab, b3, 'OFFENSIVE', gen_random_uuid());
    j3 := pg_temp.wh_5914_repcol(u_a, 'CONNECTION', c_ab, 'FRAUD', gen_random_uuid());
    res := res || jsonb_build_object('id','B1.2','ok',
      j ->> 'status' = 'BLOCKED' and j2 = '{"status": "NOT_FOUND"}'::jsonb and (j3 ->> 'report_id')::uuid = r_col
      and (select count(*) from public.network_block b where b.ended_at is null and b.pair_low = least(u_a, u_b) and b.pair_high = greatest(u_a, u_b)) = 2
      and not exists (select 1 from public.network_connection n0 where n0.user_low = least(u_a, u_b) and n0.user_high = greatest(u_a, u_b) and n0.ended_at is null)
      and pg_temp.wh_5914_call(u_a, 'select public.list_my_messages(''' || c_ab || ''', null, 10)::text') = '{"status": "CLOSED"}'::jsonb,
      'detail','bloqueio mútuo: sem leitura, nenhuma mensagem é denunciável; a denúncia de colecionador continua; nada é restaurado nem reaberto');

    -- E. Preservação ---------------------------------------------------------------------------------------
    update public.network_conversation x set closed_at = clock_timestamp() - interval '91 days' where x.id = x_ab;
    j := public.network_message_purge();
    res := res || jsonb_build_object('id','E1.1','ok',
      not exists (select 1 from public.network_conversation x where x.id = x_ab)
      and not exists (select 1 from public.network_message m where m.id in (b4, a3, b3))
      and (select count(*) from public.network_report_evidence e where e.report_id = r_msg) = 6
      and (select e.body from public.network_report_evidence e where e.report_id = r_msg and e.ordinal = 0) = 'Kd-msg-b4',
      'detail','conversa encerrada e purgada pela retenção comum (5425): a evidência continua intacta e independente');
    -- O = moderação ------------------------------------------------------------------------------------------
    j := pg_temp.wh_5914_mod(u_m, 'select public.moderation_list_cases()::text');
    j2 := pg_temp.wh_5914_mod(u_k, 'select public.moderation_list_cases()::text');
    j3 := pg_temp.wh_5914_mod(u_k, 'select public.admin_grant_network_moderator(''' || u_k || ''', true, ''designação de teste do harness'')::text');
    j4 := pg_temp.wh_5914_mod(u_m, 'select public.admin_grant_network_moderator(''' || u_c || ''', false, ''designação de teste do harness'')::text');
    v_txt := pg_temp.wh_5914_mod(u_k, 'select public.admin_grant_network_moderator(''' || u_m || ''', false, ''designação de teste do harness'')::text') ->> 'status';
    res := res || jsonb_build_object('id','O1.1','ok',
      j = '{"status": "NOT_MODERATOR"}'::jsonb and j2 = j
      and j3 = '{"status": "SELF_GRANT_FORBIDDEN"}'::jsonb and j4 = '{"status": "NOT_ADMIN"}'::jsonb and v_txt = 'GRANTED'
      and (select count(*) from public.network_moderator) = 1
      and (select count(*) from public.network_moderator_event e where e.subject_id = u_m and e.actor_id = u_k and e.action = 'GRANT') = 1
      and (pg_temp.wh_5914_mod(u_m, 'select public.moderation_whoami()::text') ->> 'is_moderator')::boolean
      and not (pg_temp.wh_5914_mod(u_k, 'select public.moderation_whoami()::text') ->> 'is_moderator')::boolean,
      'detail','papel separado: administrador não é moderador; ninguém concede a si mesmo; moderador não concede; concessão auditada');
    j := pg_temp.wh_5914_mod(u_m, 'select public.moderation_list_cases()::text');
    res := res || jsonb_build_object('id','O1.2','ok',
      j ->> 'status' = 'OK' and pg_temp.wh_5914_item(j, 'cases', 'case_id', v_case) is not null
      and (pg_temp.wh_5914_item(j, 'cases', 'case_id', v_case) ->> 'independent_reporters')::integer = 3
      and position('Kd-msg' in j::text) = 0 and position('Kd-detalhe' in j::text) = 0 and position('Kd b' in j::text) = 0,
      'detail','fila: só metadados (caso opaco, categorias, prioridade, datas, contagens); nenhum texto, nenhum apelido');
    j := pg_temp.wh_5914_mod(u_m, 'select public.moderation_get_case(''' || v_case || ''', '''')::text');
    j2 := pg_temp.wh_5914_mod(u_m, 'select public.moderation_get_case(''' || v_case || ''', ''triagem inicial do caso'')::text');
    res := res || jsonb_build_object('id','O1.3','ok',
      j = '{"status": "JUSTIFICATION_REQUIRED"}'::jsonb and j2 ->> 'status' = 'OK'
      and (select count(*) from public.network_moderation_access a where a.case_id = v_case and a.kind = 'CASE_VIEW' and a.moderator_id = u_m) = 1
      and (select count(distinct x ->> 'reporter_alias') from jsonb_array_elements(j2 -> 'reports') x) = 3
      and position('Kd a' in j2::text) = 0 and position('Kd e' in j2::text) = 0 and position('Kd g' in j2::text) = 0
      and not exists (select 1 from unnest(v_all) s(id) where position(s.id::text in j2::text) > 0)
      and position('Kd-msg' in j2::text) = 0,
      'detail','detalhe só com justificativa registrada; denunciantes como "Denunciante N", sem apelido nem id; nenhuma mensagem no detalhe');
    j := pg_temp.wh_5914_mod(u_m, 'select public.moderation_get_evidence(''' || v_case || ''', ''' || r_msg || ''', ''verificar o relato'')::text');
    j2 := pg_temp.wh_5914_mod(u_m, 'select public.moderation_start_review(''' || v_case || ''', ''início da apuração do caso'')::text');
    j3 := pg_temp.wh_5914_mod(u_m, 'select public.moderation_get_evidence(''' || v_case || ''', ''' || r_msg || ''', ''curta'')::text');
    j4 := pg_temp.wh_5914_mod(u_m, 'select public.moderation_get_evidence(''' || v_case || ''', ''' || r_msg || ''', ''verificar o relato de assédio'')::text');
    res := res || jsonb_build_object('id','O1.4','ok',
      j = '{"status": "NOT_FOUND"}'::jsonb and j2 = '{"status": "IN_REVIEW"}'::jsonb
      and j3 = '{"status": "JUSTIFICATION_REQUIRED"}'::jsonb
      and j4 ->> 'status' = 'OK' and jsonb_array_length(j4 -> 'messages') = 6 and position('Kd-msg-b4' in j4::text) > 0
      and position('Kd-msg-b5' in j4::text) = 0
      and (select count(*) from public.network_moderation_access a where a.report_id = r_msg and a.kind = 'EVIDENCE') = 1
      and (select count(*) from public.network_report r0 where r0.case_id = v_case and r0.status = 'IN_REVIEW') >= 3,
      'detail','evidência só com o caso em apuração e justificativa válida; cada consulta registrada; só a evidência da denúncia pedida');
    select r0.case_id into v_case_a from public.network_report r0 where r0.id = r_ba;
    j := pg_temp.wh_5914_mod(u_m, 'select public.moderation_start_review(''' || v_case_a || ''', ''início da apuração do caso'')::text');
    j2 := pg_temp.wh_5914_mod(u_m, 'select public.moderation_get_evidence(''' || v_case_a || ''', ''' || r_msg || ''', ''tentativa cruzada'')::text');
    j3 := pg_temp.wh_5914_mod(u_m, 'select public.list_my_messages(''' || c_ad || ''', null, 10)::text');
    v_err := (pg_temp.wh_5914_mod(u_m, 'select count(*)::text from public.network_message') ->> 'error')
      || ';' || (pg_temp.wh_5914_mod(u_m, 'select count(*)::text from public.network_report_evidence') ->> 'error');
    res := res || jsonb_build_object('id','O1.5','ok',
      j2 = '{"status": "NOT_FOUND"}'::jsonb and coalesce(j3 ->> 'status', 'x') <> 'OK'
      and v_err like 'permission denied%;permission denied%'
      and not exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
                       where s.nspname = 'public' and p.proname like 'moderation%' and p.prosrc ~* 'network_message\M'),
      'detail','sem acesso cruzado (denúncia de outro caso = NOT_FOUND); moderador não lê conversas nem tabelas; nenhuma função de moderação consulta mensagens');
    v_err := (pg_temp.wh_5914_mod(u_m, 'update public.network_moderation_access set justification = ''x'' returning 1') ->> 'error')
      || ';' || (pg_temp.wh_5914_mod(u_m, 'delete from public.network_moderation_access returning 1') ->> 'error')
      || ';' || (pg_temp.wh_5914_mod(u_m, 'select public.network_moderation_log(''' || u_m || ''', gen_random_uuid(), null, ''NOTE'', ''forjado pelo moderador'')::text') ->> 'error');
    res := res || jsonb_build_object('id','O1.6','ok',
      v_err like 'permission denied%;permission denied%;permission denied%'
      and not exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
                       where s.nspname = 'public' and p.proname not in ('network_report_purge')
                         and p.prosrc ~* '(update|delete\s+from)\s+public\.network_moderation_access'),
      'detail','auditoria imutável: moderador não altera, não apaga nem forja registros; só a purga de 24 meses remove');
    j := pg_temp.wh_5914_mod(u_m, 'select public.moderation_reveal_reporter(''' || v_case || ''', ''' || r_msg || ''', ''suspeita de abuso do mecanismo'')::text');
    v_txt := pg_temp.wh_5914_mod(u_k, 'select public.admin_grant_network_moderator(''' || u_m || ''', true, ''autorização de identificação excepcional'')::text') ->> 'status';
    j2 := pg_temp.wh_5914_mod(u_m, 'select public.moderation_reveal_reporter(''' || v_case || ''', ''' || r_msg || ''', ''suspeita de abuso do mecanismo'')::text');
    res := res || jsonb_build_object('id','O1.7','ok',
      j = '{"status": "NOT_AUTHORIZED"}'::jsonb and v_txt = 'GRANTED'
      and j2 ->> 'status' = 'OK' and j2 ->> 'reporter_nickname' = 'Kd a ' || v_sfx and position(u_a::text in j2::text) = 0
      and (select count(*) from public.network_moderation_access a where a.report_id = r_msg and a.kind = 'REPORTER_IDENTITY') = 1,
      'detail','identificação do denunciante só com autorização adicional e justificativa; devolve o apelido, nunca o id; registrada');
    j := pg_temp.wh_5914_mod(u_m, 'select public.moderation_add_note(''' || v_case || ''', ''Anotação de teste do harness'')::text');
    j2 := pg_temp.wh_5914_mod(u_m, 'select public.moderation_set_priority(''' || v_case || ''', ''CRITICAL'', ''risco relatado pelo denunciante'')::text');
    j3 := pg_temp.wh_5914_mod(u_m, 'select public.moderation_indicators()::text');
    res := res || jsonb_build_object('id','O1.8','ok',
      j = '{"status": "OK"}'::jsonb and j2 ->> 'priority' = 'CRITICAL'
      and (select c.priority_manual from public.network_case c where c.id = v_case)
      and j3 ->> 'status' = 'OK' and (j3 ->> 'exceptional_accesses_30d')::integer >= 2
      and position('Kd' in j3::text) = 0,
      'detail','anotação e prioridade manual auditadas; indicadores agregados sem conteúdo nem identidades');
    n := (select count(*) from public.network_notification);
    n2 := (select count(*) from public.network_block);
    j := pg_temp.wh_5914_mod(u_m, 'select public.moderation_close_case(''' || v_case || ''', ''relatos insuficientes nesta etapa'')::text');
    res := res || jsonb_build_object('id','O1.9','ok',
      j = '{"status": "CLOSED"}'::jsonb
      and (select c.status = 'CLOSED' and c.close_reason = 'NO_ACTION' from public.network_case c where c.id = v_case)
      and not exists (select 1 from public.network_report r0 where r0.case_id = v_case and r0.status <> 'CONCLUDED')
      and (select p.status from public.network_participation p where p.user_id = u_b) = 'ACTIVE'
      and public.network_status_for(u_b) ->> 'status' = 'ACTIVE'
      and (select count(*) from public.network_notification) = n and (select count(*) from public.network_block) = n2,
      'detail','nenhuma sanção: encerrar sem ação não muda participação, estado, bloqueios nem notifica; vários relatos não punem ninguém');
    j := pg_temp.wh_5914_call(u_a, 'select public.list_my_reports()::text');
    res := res || jsonb_build_object('id','U1.1','ok',
      j ->> 'status' = 'OK'
      and (select bool_and(x ->> 'status' = 'CONCLUDED') from jsonb_array_elements(j -> 'reports') x
            where (x ->> 'report_id')::uuid in (r_msg, r_col))
      and (select bool_and((select array_agg(k order by k collate "C") from jsonb_object_keys(x) k)
                           = array['category', 'created_at', 'report_id', 'status', 'target', 'updated_at'])
             from jsonb_array_elements(j -> 'reports') x)
      and position('Kd b' in j::text) = 0 and position('CRITICAL' in j::text) = 0 and position('NO_ACTION' in j::text) = 0,
      'detail','acompanhamento: Recebida/Em análise/Concluída; sem identidade do denunciado, sem medidas, sem outras denúncias');

    -- E2. Exclusão de conta ------------------------------------------------------------------------------------
    delete from public.inventory i0
    where i0.owner_user_id = u_b;
    delete from auth.users u where u.id = u_b;
    delete from public.inventory i0
    where i0.owner_user_id = u_e;
    delete from auth.users u where u.id = u_e;
    res := res || jsonb_build_object('id','E1.2','ok',
      (select count(*) from public.network_report_evidence e where e.report_id = r_msg) = 6
      and (select r0.reported_id is null from public.network_report r0 where r0.id = r_msg)
      and (select r0.reporter_id is null from public.network_report r0 where r0.id = r_e)
      and (select c.reported_id is null from public.network_case c where c.id = v_case)
      and not exists (select 1 from public.network_report r0 where r0.reporter_id in (u_b, u_e) or r0.reported_id in (u_b, u_e))
      and not exists (select 1 from public.network_report_evidence e where position(u_b::text in e.body) > 0),
      'detail','exclusão de conta (denunciado e denunciante): evidência preservada, identidades removidas (SET NULL), nada destruído em cascata');

    -- P. Retenção ----------------------------------------------------------------------------------------------
    select r0.case_id into v_case2 from public.network_report r0 where r0.id = r_hid;
    update public.network_case c set status = 'CLOSED', closed_at = clock_timestamp() - interval '181 days', close_reason = 'NO_ACTION'
     where c.id = v_case;
    update public.network_case c set status = 'CLOSED', closed_at = clock_timestamp() - interval '179 days', close_reason = 'NO_ACTION'
     where c.id = v_case2;
    update public.network_case c set last_report_at = clock_timestamp() - interval '366 days' where c.id = v_case_a;
    j := public.network_report_purge();
    res := res || jsonb_build_object('id','P1.1','ok',
      not exists (select 1 from public.network_case c where c.id = v_case)
      and not exists (select 1 from public.network_report_evidence e where e.report_id = r_msg)
      and exists (select 1 from public.network_report_evidence e where e.report_id = r_hid)
      and (select c.status = 'CLOSED' and c.close_reason = 'EXPIRED' from public.network_case c where c.id = v_case_a)
      and exists (select 1 from public.network_moderation_access a where a.case_id = v_case),
      'detail','retenção: encerrado há 181 dias sai com evidências; há 179 fica; sem encerramento por 365 dias expira sem efeito; auditoria sobrevive ao caso');

    execute 'reset role';
    raise exception 'MS914' using errcode = 'P0001';
  exception when others then
    if sqlerrm <> 'MS914' then
      res := res || jsonb_build_object('id','X.1','ok', false, 'detail','erro inesperado: ' || sqlstate || ' ' || sqlerrm);
    end if;
  end;

  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);

  -- G. Fundações 5422–5426 intactas (corpos vigentes) e retenções agendadas ------------------------------------
  res := res || jsonb_build_object('id','G1.1','ok',
    (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
      where s.nspname = 'public' and (p.proname, md5(p.prosrc)) in (
        ('accept_my_connection_request', '7e54a98b5f1c689e272519ff8217de2f'),
        ('block_my_collector', '66721d4719baf370e07de174c5887683'),
        ('cancel_my_connection_request', 'fef5edf971af4dae6f06ccb453688b3c'),
        ('get_my_wishlist_opportunities', '0129b60bcd8dc1111ca321344e6dd119'),
        ('hide_my_conversation', '6a1d0c104135b065f7a3a62ad1c30884'),
        ('hide_my_wishlist_opportunity', 'cd6643fdad5e9eeb6c01ff4c262c1cea'),
        ('hide_my_wishlist_trade', '1fc606457df48d861184999d4c1a3b53'),
        ('list_my_blocked_collectors', 'ccb0fb010456a4a7c70432dc2eec0640'),
        ('list_my_connection_requests', '2a355c942c8f18d3cb5c1289473d4953'),
        ('list_my_connections', '78acfe4fa03e9f54a0aab96271e2f57e'),
        ('list_my_conversations', '2fdd5a420d7134afec13fd1cea2c131e'),
        ('list_my_hidden_wishlist_opportunities', '693e57d984c37564f168077d515d17a9'),
        ('list_my_message_notifications', 'f3f5af81335343c9add21f79ddacfb2b'),
        ('list_my_messages', '1e4bb0600381c2940578c97ad7bd1cd9'),
        ('list_my_network_notifications', 'dd3876eb4216d96f4e70ce639f0139ed'),
        ('list_my_trade_cards', '5d7fa2bca27c4f8468c743b3c31f6cdf'),
        ('mark_my_conversation_read', '4140c6b67e9a814c05644adddc57616c'),
        ('mark_my_message_notifications_read', 'f1841354bec96206dfbb1700498d2e1a'),
        ('mark_my_network_notifications_read', '64d92408b4ac61a604d0d7409f460592'),
        ('network_band_rank', 'a5e1178c6bcfa8e32271495f161c5e08'),
        ('network_block_core', 'e1b2fbe0452e3e380b71af0537e40e92'),
        ('network_block_purge', '0c10f00d4c8ed684fd3520ab3cd04011'),
        ('network_connection_suspended', '1c0b95fc17b9b3f6469e454482cb4a49'),
        ('network_conversation_view', '484451ebc0c27537507430acc414c531'),
        ('network_conversations_open', '1c0b95fc17b9b3f6469e454482cb4a49'),
        ('network_eligible_participants', 'e7aa8db3fb1ced70d5e19cd6a1d1d5a0'),
        ('network_message_purge', '9a870521855655ef6869b6ba4958d772'),
        ('network_message_send_core', 'b1cf623afc7820a7aaa519fbf561d421'),
        ('network_opportunity_blocked', '64e565b788fe4aab57d914574db6b1bb'),
        ('network_opportunity_core', '54c8bbf63a54356687ecb6ef382ee1e3'),
        ('network_opportunity_hidden_core', '8fc7e73513d5ab528986e77303899c9e'),
        ('network_opportunity_hide_core', '5c45c9a093177070c360ad36e02090b2'),
        ('network_opportunity_unhide_core', '751d4b1ec710ac04bd1f57d34cdbb134'),
        ('network_pair_in_reach', '5510a0bb5163a9fff1aa27d3b3970870'),
        ('network_reach_rank', '5bfd71121cc11aa8b6ff50f75c81a595'),
        ('network_request_accept_core', 'd449ef8bb730c50540d415c6adc19177'),
        ('network_request_card', '01bf77635d2ed67943acbb235c6f54b3'),
        ('network_request_left', '7ee2393a6b81eba91303402deb31a0cc'),
        ('network_request_match', '5c6ab486015285ed908f6ee7024555d1'),
        ('network_request_purge', 'f7e68cfbc0a74d1e02c41a8c9072a481'),
        ('network_request_send_core', '2276c17725251e6d732d12f5c615430b'),
        ('network_request_status', 'ab60975293b2e030c96b87c4409433e4'),
        ('network_trade_cards_core', 'f8e708fbae040863bd5417bba278dd14'),
        ('network_trade_record', '6fb81d95b22424d8631b1029ac07a748'),
        ('network_unblock_core', 'df675f4dbf9a2ca819d33d979fb143bc'),
        ('refuse_my_connection_request', '5e94ca1930a36083b53b65e6b6518ffc'),
        ('search_my_wishlist_trade', '574810035599defb994fecbb45450f5f'),
        ('send_my_connection_request', 'd07336830c6985404abb7cb544e6ac38'),
        ('send_my_message', '2c9b20cbddb64c894a1b6ab8961e96c1'),
        ('unblock_my_collector', '5a3cda54a9eebb2754f61d349ff20df8'),
        ('unhide_my_wishlist_opportunity', '79ff0deffb75988ef677253531a9ed42'))) = 51
    and exists (select 1 from cron.job jb where jb.jobname = 'network-requests-daily-purge' and jb.active)
    and exists (select 1 from cron.job jb where jb.jobname = 'network-messages-daily-purge' and jb.active)
    and exists (select 1 from cron.job jb where jb.jobname = 'network-blocks-daily-purge' and jb.active),
    'detail','51 corpos vigentes da 5422–5426 intactos; retenções da CI-03a, CI-03b e CI-03c-1 agendadas');

  select array[(select count(*) from auth.users), (select count(*) from public.inventory), (select count(*) from public.admin_user),
               (select count(*) from public.network_participation), (select count(*) from public.network_consent),
               (select count(*) from public.collector_location), (select count(*) from public.expansion),
               (select count(*) from public.card_set), (select count(*) from public.card), (select count(*) from public.card_variant),
               (select count(*) from public.network_connection_request), (select count(*) from public.network_connection),
               (select count(*) from public.network_notification), (select count(*) from public.network_conversation),
               (select count(*) from public.network_conversation_member), (select count(*) from public.network_message),
               (select count(*) from public.network_block), (select count(*) from public.network_conversation_block),
               (select count(*) from public.network_moderator), (select count(*) from public.network_moderator_event),
               (select count(*) from public.network_case), (select count(*) from public.network_report),
               (select count(*) from public.network_report_evidence), (select count(*) from public.network_case_note),
               (select count(*) from public.network_moderation_access)]
    into e_counts;
  res := res || jsonb_build_object('id','99.1','ok', b_counts = e_counts and current_user = session_user,
    'detail','resíduo zero (25 contagens) e papel restaurado');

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
  select seq, check_id, status, detail from pg_temp.wh_5914_validate();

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
  v_ok := coalesce(v_total = 28 and v_passes = 28 and v_gate = 'PASS' and v_trap and v_ms <= 60000, false);
  raise exception using
    errcode = case when v_ok then 'C3DOK' else 'C3DNO' end,
    message = 'MS_C3D ' || case when v_ok then 'APROVADO ' else 'REPROVADO ' end || jsonb_build_object(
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
