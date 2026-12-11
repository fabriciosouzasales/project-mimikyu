/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5912_RUN_ci03b_harness_rollback_MGMTAPI.sql — validação funcional da 5425 (harness 5912 v1.0)
Status......: GERADO por build_ci03b.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI03B_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5425 implantada.
Canal.......: mesma moldura do 5905/5909/5910/5911: transação implícita única, trava de COMMIT, precheck (5424 e
              5425 presentes, descoberta e conversas fechadas, WISHLIST_MATCHING não publicado, tabelas vazias), harness
              integral e sentinela que SEMPRE aborta — SQLSTATE C3COK (aprovado) ou C3CNO (reprovado). O
              executor registra "STOP: erro no passo 2" — comportamento PREVISTO; o resultado está no stderr.
Aprovação...: 29 verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms + SQLSTATE C3COK.
Fonte.......: 5912 v1.0 sha256 08045d41fb71c8cb195b28044f5c057075bd284d48ff617b166ac18711dfdf71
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
     or to_regclass('public.network_connection') is null
     or to_regclass('public.network_message') is null
     or to_regprocedure('public.network_message_send_core(uuid, uuid, text, uuid)') is null then
    raise exception 'C2 T6: 5424 ou 5425 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or public.network_conversations_open()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta ou conversas abertas, ou WISHLIST_MATCHING publicado — RECUSAR';
  end if;
  if exists (select 1 from public.network_conversation) or exists (select 1 from public.network_message)
     or exists (select 1 from public.network_conversation_member) then
    raise exception 'C2 T6: tabelas da 5425 não vazias — RECUSAR';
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

-- @@T8 harness 5912 v1.0 (texto integral, byte a byte)
/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5912_validate_ci03b_conversations_HARNESS.sql — validação funcional da 5425 (CI-03b)
Versão......: 1.2 (2026-12-11, CI-03b-X1-HARNESS-FIX-01: fixture remove o inventário antes de excluir a conta, como a P1/5417). v1.1: CI-03b-AUDIT-FIX-01 (A1.1–A1.4); v1.0: CI-03b-IMPLEMENTATION-01
Status......: PROPOSTA — NÃO EXECUTADA. Pressupõe a 5425 implantada. Roda SOMENTE dentro da moldura
              5912_RUN_ci03b_harness_rollback_MGMTAPI.sql (transação única que SEMPRE aborta), pelo executor STD-005,
              com autorização expressa.
Isolamento..: 6 usuários, catálogo (1 coleção, 1 carta, 1 variante), localizações, participações, consentimentos,
              desejo, solicitações aceitas e conexões (5424) e conversas/mensagens EFÊMEROS, num subbloco desfeito no
              fim (resíduo conferido em 99.1). Nenhum dado real é lido ou alterado.
Canal.......: com a descoberta fechada (e as conversas fechadas até os novos Termos e Política), send_my_message
              devolve DISCOVERY_CLOSED (D1.1). O envio usa o núcleo network_message_send_core, na mesma composição da
              pública (0.1 confere o md5 dos corpos). Leituras, "lida", "apagar para mim" e a Central N3 NÃO dependem da
              descoberta: são chamadas como authenticated, pelas públicas.
Fora daqui..: suspensão administrativa e bloqueio dependem de funções constantes (false) — o efeito é provado no
              static check (ordem das portas e ramos); a conexão encerrada por bloqueio é coberta como encerramento.
Exclusão...: A1.x exclui contas DE FIXTURE (auth.users) dentro do subbloco desfeito, como o 5860; nada real é tocado.
              Antes, remove o inventário provisionado pelo trigger on_auth_user_created_inventory (5002) — FK RESTRICT
              inventory.owner_user_id, mesmo pré-requisito do fluxo real (P1/5417).
Verificações (29): ver o README do pacote (matriz requisito → verificação).
================================================================
*/

create temp table wh5912_out (kind text not null, j jsonb not null) on commit drop;

create or replace function pg_temp.wh_5912_as(p_user uuid)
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

-- Chamada a uma função PÚBLICA como authenticated (p_user) — o resultado (ou o erro) volta como jsonb.
create or replace function pg_temp.wh_5912_call(p_user uuid, p_sql text)
returns jsonb language plpgsql volatile as $c$
declare v text;
begin
  perform pg_temp.wh_5912_as(p_user);
  begin
    execute p_sql into v;
  exception when others then
    v := jsonb_build_object('error', sqlerrm)::text;
  end;
  execute 'reset role';
  insert into pg_temp.wh5912_out (kind, j) values ('call', coalesce(v, 'null')::jsonb);
  return v::jsonb;
end;
$c$;

create or replace function pg_temp.wh_5912_user(p_id uuid, p_tag text, p_terms text, p_privacy text)
returns void language plpgsql volatile as $u$
begin
  insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at, created_at, updated_at)
  values (p_id, 'authenticated', 'authenticated', 'wh912' || p_tag || '@example.invalid',
          jsonb_strip_nulls(jsonb_build_object('username', 'wh912' || p_tag, 'display_name', 'WH 5912 ' || p_tag,
                             'birth_year', 1988, 'birth_month', 5,
                             'terms_version', p_terms, 'privacy_version', p_privacy)),
          now(), now(), now());
end;
$u$;

create or replace function pg_temp.wh_5912_join(p_id uuid, p_nick text, p_mun integer)
returns void language plpgsql volatile as $j$
declare v_fu smallint;
begin
  select m.federative_unit_code into v_fu from public.geo_br_municipality m where m.code = p_mun;
  insert into public.collector_location (user_id, federative_unit_code, municipality_code, neighborhood, postal_code)
  values (p_id, v_fu, p_mun, 'Cvbairro', '01001000');
  insert into public.network_participation (user_id, status, nickname, nickname_key, reach, activated_at)
  values (p_id, 'ACTIVE', p_nick, public.network_nickname_key(p_nick), 'STATE', now() - interval '30 days');
  insert into public.network_consent (user_id, purpose, version)
  select p_id, d.purpose, d.version from public.network_consent_document d
   where d.status = 'PUBLISHED' and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION');
end;
$j$;

-- Conexão aceita (5424) entre dois usuários: solicitação ACCEPTED + conexão ativa. Fixture: o caminho de aceite já foi
-- homologado pelo 5911; aqui o alvo são as conversas.
create or replace function pg_temp.wh_5912_conn(p_from uuid, p_to uuid, p_entry uuid, p_variant uuid, p_lang uuid)
returns uuid language plpgsql volatile as $f$
declare v_req uuid; v_conn uuid; v_at timestamptz := clock_timestamp() - interval '1 day';
begin
  insert into public.network_connection_request
    (requester_id, recipient_id, request_key, entry_id, card_variant_id, wish_language_id, copy_language_id, copy_condition,
     status, created_at, expires_at, responded_at, closed_at)
  values (p_from, p_to, gen_random_uuid(), p_entry, p_variant, null, p_lang, 'NM', 'ACCEPTED', v_at, v_at + interval '14 days',
          v_at + interval '1 hour', v_at + interval '1 hour')
  returning id into v_req;
  insert into public.network_connection (user_low, user_high, request_id, created_at)
  values (least(p_from, p_to), greatest(p_from, p_to), v_req, v_at + interval '1 hour')
  returning id into v_conn;
  return v_conn;
end;
$f$;

-- Mesma composição de send_my_message depois das portas.
create or replace function pg_temp.wh_5912_send(p_viewer uuid, p_conn uuid, p_body text, p_key uuid)
returns jsonb language plpgsql volatile as $s$
declare v jsonb;
begin
  v := public.network_message_send_core(p_viewer, p_conn, p_body, p_key);
  insert into pg_temp.wh5912_out (kind, j) values ('send', v);
  return v;
end;
$s$;

create or replace function pg_temp.wh_5912_msgs(p_user uuid, p_conn uuid)
returns jsonb language plpgsql volatile as $f$
begin
  return pg_temp.wh_5912_call(p_user, 'select public.list_my_messages(''' || p_conn || ''', null, 100)::text');
end;
$f$;

create or replace function pg_temp.wh_5912_convs(p_user uuid)
returns jsonb language plpgsql volatile as $f$
begin
  return pg_temp.wh_5912_call(p_user, 'select public.list_my_conversations(50, 0)::text');
end;
$f$;

create or replace function pg_temp.wh_5912_notes(p_user uuid)
returns jsonb language plpgsql volatile as $f$
begin
  return pg_temp.wh_5912_call(p_user, 'select public.list_my_message_notifications(50)::text');
end;
$f$;

create or replace function pg_temp.wh_5912_item(p_list jsonb, p_key text, p_conn uuid)
returns jsonb language sql immutable as $i$
  select x from jsonb_array_elements(coalesce(p_list -> p_key, '[]'::jsonb)) x where x ->> 'connection_id' = p_conn::text limit 1
$i$;

create or replace function pg_temp.wh_5912_conv(p_conn uuid)
returns uuid language sql stable as $c$
  select x.id from public.network_conversation x where x.connection_key = p_conn
$c$;

create or replace function pg_temp.wh_5912_snap5424()
returns text language sql stable as $c$
  select md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_connection_request x), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_connection x), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_notification x), ''))
$c$;

create or replace function pg_temp.wh_5912_validate()
returns table (seq integer, check_id text, status text, detail text)
language plpgsql
as $fn$
#variable_conflict use_column
declare
  v_sfx text := translate(lower(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)), '0123456789', 'ghijklmnop');
  v_terms text; v_privacy text;
  v_game uuid; v_pt uuid; v_rar uuid; v_cat uuid; v_std uuid; v_exp uuid; v_set uuid; k1 uuid; vx uuid;
  v_r1 integer; m_a integer;
  u_a uuid := gen_random_uuid(); u_b uuid := gen_random_uuid(); u_c uuid := gen_random_uuid();
  u_d uuid := gen_random_uuid(); u_e uuid := gen_random_uuid(); u_f uuid := gen_random_uuid();
  v_all uuid[];
  e_a uuid; c_ab uuid; c_ac uuid; c_ae uuid; c_af uuid; x_ab uuid; x_ac uuid; x_ae uuid; x_af uuid;
  m_1 uuid; m_old13 uuid; m_old11 uuid; m_after uuid; m_f uuid; v_side_f text; j_ev jsonb;
  k_1 uuid := gen_random_uuid();
  i integer; n integer; n2 integer;
  j jsonb; j2 jsonb; j3 jsonb; v_txt text; v_err text; s_5424 text; v_long text;
  b_counts bigint[]; e_counts bigint[];
  res jsonb := '[]'::jsonb; r jsonb; cnt integer := 0; passes integer := 0; v_expected integer := 29;
begin
  -- 0. Estrutura e corpos da 5425 -----------------------------------------------------------------------
  res := res || jsonb_build_object('id','0.1','ok',
    (select count(*) from pg_class c
      where c.oid in (to_regclass('public.network_conversation'), to_regclass('public.network_conversation_member'),
                      to_regclass('public.network_message'))
        and c.relrowsecurity
        and not has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
        and not has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')) = 3
    and not exists (select 1 from pg_policies p where p.schemaname = 'public'
                     and p.tablename in ('network_conversation', 'network_conversation_member', 'network_message'))
    and (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where s.nspname = 'public' and (p.proname, md5(p.prosrc)) in (
            ('network_conversations_open', '1c0b95fc17b9b3f6469e454482cb4a49'),
            ('network_conversation_view', '777caf8ba24b05e4e1e51097df06b32a'),
            ('network_message_send_core', 'b1cf623afc7820a7aaa519fbf561d421'),
            ('network_message_purge', '9a870521855655ef6869b6ba4958d772'),
            ('send_my_message', '2c9b20cbddb64c894a1b6ab8961e96c1'),
            ('list_my_conversations', '2fdd5a420d7134afec13fd1cea2c131e'),
            ('list_my_messages', '1e4bb0600381c2940578c97ad7bd1cd9'),
            ('mark_my_conversation_read', '4140c6b67e9a814c05644adddc57616c'),
            ('hide_my_conversation', '6a1d0c104135b065f7a3a62ad1c30884'),
            ('list_my_message_notifications', 'f3f5af81335343c9add21f79ddacfb2b'),
            ('mark_my_message_notifications_read', 'f1841354bec96206dfbb1700498d2e1a'))) = 11
    and (select count(*) from pg_proc q
          where q.oid in (to_regprocedure('public.send_my_message(uuid, text, uuid)'),
                          to_regprocedure('public.list_my_conversations(integer, integer)'),
                          to_regprocedure('public.list_my_messages(uuid, timestamp with time zone, integer)'),
                          to_regprocedure('public.mark_my_conversation_read(uuid)'),
                          to_regprocedure('public.hide_my_conversation(uuid)'),
                          to_regprocedure('public.list_my_message_notifications(integer)'),
                          to_regprocedure('public.mark_my_message_notifications_read(uuid[])'))
            and q.prosecdef and q.proconfig = array['search_path=""']
            and has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 7
    and (select count(*) from pg_proc q
          where q.oid in (to_regprocedure('public.network_conversations_open()'),
                          to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)'),
                          to_regprocedure('public.network_message_send_core(uuid, uuid, text, uuid)'),
                          to_regprocedure('public.network_message_purge()'))
            and not q.prosecdef and q.proconfig = array['search_path=""']
            and not has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 4
    and exists (select 1 from cron.job jb where jb.jobname = 'network-messages-daily-purge' and jb.schedule = '35 3 * * *' and jb.active
                 and jb.command = ' set statement_timeout = ''5min''; select public.network_message_purge(); ')
    and not public.network_discovery_open() and not public.network_conversations_open() and not public.network_connection_suspended(),
    'detail','3 tabelas privadas; 11 corpos = migration; 7 públicas definer/só authenticated; 4 internas fechadas; retenção agendada; descoberta e conversas fechadas; sem suspensão');

  v_txt := (pg_temp.wh_5912_call(null, 'select public.send_my_message(gen_random_uuid(), ''x'', gen_random_uuid())::text') ->> 'error')
    || ';' || (pg_temp.wh_5912_call(null, 'select public.list_my_conversations()::text') ->> 'error')
    || ';' || (pg_temp.wh_5912_call(null, 'select public.list_my_messages(gen_random_uuid())::text') ->> 'error')
    || ';' || (pg_temp.wh_5912_call(null, 'select public.list_my_message_notifications()::text') ->> 'error');
  v_err := pg_temp.wh_5912_call(null, 'select count(*)::text from public.network_message') ->> 'error';
  res := res || jsonb_build_object('id','0.2','ok',
    v_txt = 'NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED' and v_err like 'permission denied%',
    'detail','sem identidade: as públicas recusam (NOT_AUTHENTICATED); leitura direta das mensagens negada');

  select array[(select count(*) from auth.users), (select count(*) from public.network_participation),
               (select count(*) from public.network_consent), (select count(*) from public.collector_location),
               (select count(*) from public.card_wishlist_entry), (select count(*) from public.expansion),
               (select count(*) from public.card_set), (select count(*) from public.card), (select count(*) from public.card_variant),
               (select count(*) from public.network_connection_request), (select count(*) from public.network_connection),
               (select count(*) from public.network_conversation), (select count(*) from public.network_conversation_member),
               (select count(*) from public.network_message), (select count(*) from public.inventory)]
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
      and not exists (select 1 from public.network_conversation) and not exists (select 1 from public.network_message),
      'detail','catálogo, município, 3 documentos da Rede publicados, 5425 vazia');
    if v_game is null or m_a is null then
      raise exception 'MS912' using errcode = 'P0001';
    end if;

    insert into public.expansion (game_id, code, name, release_order)
    values (v_game, 'CV_' || upper(v_sfx), 'CV Harness ' || v_sfx,
            (select coalesce(max(x.release_order), 0) + 1000 from public.expansion x where x.game_id = v_game))
    returning id into v_exp;
    insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
    values (v_exp, 'CV' || upper(v_sfx), 'CV Set ' || v_sfx, 'REGULAR', 1, 1, 1) returning id into v_set;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '1', 1, 'CV X', true) returning id into k1;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k1, v_std, 1, true) returning id into vx;
    select d.version into v_terms from public.platform_legal_document d where d.purpose = 'GENERAL_TERMS' and d.status = 'PUBLISHED';
    select d.version into v_privacy from public.platform_legal_document d where d.purpose = 'PRIVACY_POLICY' and d.status = 'PUBLISHED';

    perform pg_temp.wh_5912_user(u_a, 'a_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5912_user(u_b, 'b_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5912_user(u_c, 'c_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5912_user(u_d, 'd_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5912_user(u_e, 'e_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5912_user(u_f, 'f_' || v_sfx, v_terms, v_privacy);
    v_all := array[u_a, u_b, u_c, u_d, u_e, u_f];
    perform pg_temp.wh_5912_join(u_a, 'Cv a ' || v_sfx, m_a);
    perform pg_temp.wh_5912_join(u_b, 'Cv b ' || v_sfx, m_a);
    perform pg_temp.wh_5912_join(u_c, 'Cv c ' || v_sfx, m_a);
    perform pg_temp.wh_5912_join(u_d, 'Cv d ' || v_sfx, m_a);
    perform pg_temp.wh_5912_join(u_e, 'Cv e ' || v_sfx, m_a);
    perform pg_temp.wh_5912_join(u_f, 'Cv f ' || v_sfx, m_a);
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_a, vx, null) returning id into e_a;
    c_ab := pg_temp.wh_5912_conn(u_a, u_b, e_a, vx, v_pt);
    c_ac := pg_temp.wh_5912_conn(u_a, u_c, e_a, vx, v_pt);
    c_ae := pg_temp.wh_5912_conn(u_a, u_e, e_a, vx, v_pt);
    c_af := pg_temp.wh_5912_conn(u_a, u_f, e_a, vx, v_pt);
    s_5424 := pg_temp.wh_5912_snap5424();

    -- M. Envio ---------------------------------------------------------------------------------------------
    j := pg_temp.wh_5912_send(u_a, c_ab, 'Rq-msg-1 olá', k_1);
    m_1 := (j ->> 'message_id')::uuid;
    x_ab := pg_temp.wh_5912_conv(c_ab);
    res := res || jsonb_build_object('id','M1.1','ok',
      j ->> 'status' = 'SENT' and m_1 is not null and x_ab is not null
      and (select count(*) from public.network_conversation_member mm where mm.conversation_id = x_ab) = 2
      and (select count(*) from public.network_message m where m.conversation_id = x_ab) = 1,
      'detail','primeira mensagem numa conexão aceita: conversa criada, os dois membros, uma mensagem');
    j := pg_temp.wh_5912_send(u_a, c_ab, 'Rq-msg-1 olá', k_1);
    j2 := pg_temp.wh_5912_send(u_a, c_ab, 'Rq-msg-2 tudo bem?', gen_random_uuid());
    res := res || jsonb_build_object('id','M1.2','ok',
      j ->> 'status' = 'SENT' and (j ->> 'message_id')::uuid = m_1 and j2 ->> 'status' = 'SENT' and (j2 ->> 'message_id')::uuid <> m_1
      and (select count(*) from public.network_message m where m.conversation_id = x_ab) = 2,
      'detail','mesma chave: a mesma mensagem (idempotente); chave nova: mensagem nova');
    v_long := repeat('x', 1000);
    v_txt := (pg_temp.wh_5912_send(u_a, c_ab, '', gen_random_uuid()) ->> 'status')
      || ';' || (pg_temp.wh_5912_send(u_a, c_ab, '   ', gen_random_uuid()) ->> 'status')
      || ';' || (pg_temp.wh_5912_send(u_a, c_ab, v_long || 'y', gen_random_uuid()) ->> 'status')
      || ';' || (pg_temp.wh_5912_send(u_a, c_ab, 'Rq-msg-bell' || chr(7), gen_random_uuid()) ->> 'status')
      || ';' || (pg_temp.wh_5912_send(u_a, c_ab, 'Rq-msg-3 ' || substr(v_long, 1, 991), gen_random_uuid()) ->> 'status');
    res := res || jsonb_build_object('id','M1.3','ok',
      v_txt = 'INVALID_MESSAGE;INVALID_MESSAGE;INVALID_MESSAGE;INVALID_MESSAGE;SENT'
      and (select count(*) from public.network_message m where m.conversation_id = x_ab) = 3
      and (select max(char_length(m.body)) from public.network_message m where m.conversation_id = x_ab) = 1000,
      'detail','vazia, só espaços, 1.001 caracteres e caractere de controle: INVALID_MESSAGE; 1.000 caracteres: enviada');
    n := (select count(*) from public.network_message);
    j := pg_temp.wh_5912_send(u_a, gen_random_uuid(), 'Rq-msg-x', gen_random_uuid());
    j2 := pg_temp.wh_5912_send(u_d, c_ab, 'Rq-msg-x', gen_random_uuid());
    res := res || jsonb_build_object('id','M1.4','ok',
      j = '{"status": "NOT_FOUND"}'::jsonb and j2 = j and (select count(*) from public.network_message) = n,
      'detail','conexão inexistente (ou solicitação não aceita) e participante estranho à conexão: NOT_FOUND, nada criado');

    -- L. Limites -------------------------------------------------------------------------------------------
    n := (select count(*) from public.network_message m where m.author_id = u_a and m.created_at > clock_timestamp() - interval '1 hour');
    insert into public.network_message (conversation_id, author_id, author_side, client_key, body, created_at)
    select x_ab, u_a, case when u_a < u_b then 'LOW' else 'HIGH' end, gen_random_uuid(), 'Rq-msg-bulk',
           clock_timestamp() - interval '30 minutes' from generate_series(1, 60 - n);
    j := pg_temp.wh_5912_send(u_a, c_ac, 'Rq-msg-c', gen_random_uuid());
    delete from public.network_message m where m.body = 'Rq-msg-bulk';
    res := res || jsonb_build_object('id','L1.1','ok',
      j = '{"status": "HOURLY_LIMIT"}'::jsonb and pg_temp.wh_5912_conv(c_ac) is null,
      'detail','60 mensagens na última hora (qualquer conversa): a 61ª recusada, nada criado');
    n2 := (select count(*) from public.network_message m where m.author_id = u_a and m.conversation_id = x_ab and m.created_at > clock_timestamp() - interval '1 minute');
    insert into public.network_message (conversation_id, author_id, author_side, client_key, body, created_at)
    select x_ab, u_a, case when u_a < u_b then 'LOW' else 'HIGH' end, gen_random_uuid(), 'Rq-msg-bulk',
           clock_timestamp() - interval '10 seconds' from generate_series(1, 20 - n2);
    j := pg_temp.wh_5912_send(u_a, c_ab, 'Rq-msg-ab', gen_random_uuid());
    j2 := pg_temp.wh_5912_send(u_a, c_ac, 'Rq-msg-c olá', gen_random_uuid());
    delete from public.network_message m where m.body = 'Rq-msg-bulk';
    x_ac := pg_temp.wh_5912_conv(c_ac);
    res := res || jsonb_build_object('id','L1.2','ok',
      j = '{"status": "MINUTE_LIMIT"}'::jsonb and j2 ->> 'status' = 'SENT' and x_ac is not null,
      'detail','20 mensagens no último minuto nesta conversa: a 21ª recusada; outra conversa continua permitida');

    -- N3 e não lidas ---------------------------------------------------------------------------------------
    j := pg_temp.wh_5912_notes(u_b);
    j2 := pg_temp.wh_5912_call(u_b, 'select public.mark_my_message_notifications_read()::text');
    j3 := pg_temp.wh_5912_notes(u_b);
    res := res || jsonb_build_object('id','N3.1','ok',
      (j ->> 'unread_notifications')::integer = 1 and (j ->> 'unread_messages')::integer = 3
      and jsonb_array_length(j -> 'items') = 1 and not (j -> 'items' -> 0 ->> 'read')::boolean
      and j -> 'items' -> 0 ->> 'kind' = 'MESSAGE_RECEIVED' and j -> 'items' -> 0 ->> 'counterpart_nickname' = 'Cv a ' || v_sfx
      and (j3 ->> 'unread_notifications')::integer = 0 and (j3 ->> 'unread_messages')::integer = 3
      and (j3 -> 'items' -> 0 ->> 'read')::boolean,
      'detail','N3: uma por conversa com 3 mensagens não lidas; marcar a notificação como lida não lê as mensagens (contadores separados)');
    j := pg_temp.wh_5912_convs(u_b);
    j2 := pg_temp.wh_5912_msgs(u_b, c_ab);
    j3 := pg_temp.wh_5912_convs(u_b);
    v_txt := pg_temp.wh_5912_call(u_b, 'select public.mark_my_conversation_read(''' || c_ab || ''')::text') ->> 'status';
    res := res || jsonb_build_object('id','U1.1','ok',
      (pg_temp.wh_5912_item(j, 'conversations', c_ab) ->> 'unread_count')::integer = 3
      and jsonb_array_length(j2 -> 'messages') = 3
      and (pg_temp.wh_5912_item(j3, 'conversations', c_ab) ->> 'unread_count')::integer = 3
      and v_txt = 'OK'
      and (pg_temp.wh_5912_item(pg_temp.wh_5912_convs(u_b), 'conversations', c_ab) ->> 'unread_count')::integer = 0
      and pg_temp.wh_5912_notes(u_b) -> 'items' = '[]'::jsonb,
      'detail','3 não lidas; abrir o histórico não marca; "lida" zera as não lidas e encerra a N3');
    j := pg_temp.wh_5912_send(u_a, c_ab, 'Rq-msg-4', gen_random_uuid());
    j := pg_temp.wh_5912_send(u_a, c_ab, 'Rq-msg-5', gen_random_uuid());
    j2 := pg_temp.wh_5912_notes(u_b);
    res := res || jsonb_build_object('id','N3.2','ok',
      jsonb_array_length(j2 -> 'items') = 1 and (j2 ->> 'unread_notifications')::integer = 1
      and (j2 ->> 'unread_messages')::integer = 2 and not (j2 -> 'items' -> 0 ->> 'read')::boolean
      and pg_temp.wh_5912_snap5424() = s_5424,
      'detail','nova mensagem rearma a N3 (uma só por conversa, 2 não lidas); envio não toca as tabelas da 5424');
    select string_agg(t.j::text, ' ') into v_txt from pg_temp.wh5912_out t
     where t.kind = 'call' and (t.j ? 'items' or t.j ? 'conversations');
    res := res || jsonb_build_object('id','N3.3','ok',
      v_txt is not null and position('Rq-msg-' in v_txt) = 0
      and position('Rq-msg-1' in (pg_temp.wh_5912_msgs(u_b, c_ab))::text) > 0,
      'detail','Central N3 e lista de conversas sem nenhum conteúdo de mensagem; o conteúdo só sai no histórico');

    -- P. Privacidade e isolamento --------------------------------------------------------------------------
    v_txt := (pg_temp.wh_5912_msgs(u_d, c_ab) ->> 'status')
      || ';' || (pg_temp.wh_5912_call(u_d, 'select public.mark_my_conversation_read(''' || c_ab || ''')::text') ->> 'status')
      || ';' || (pg_temp.wh_5912_call(u_d, 'select public.hide_my_conversation(''' || c_ab || ''')::text') ->> 'status')
      || ';' || jsonb_array_length(pg_temp.wh_5912_convs(u_d) -> 'conversations')
      || ';' || jsonb_array_length(pg_temp.wh_5912_notes(u_d) -> 'items')
      || ';' || (pg_temp.wh_5912_call(u_d, 'select public.mark_my_message_notifications_read(array[''' || c_ab || ''']::uuid[])::text') ->> 'updated');
    v_err := (pg_temp.wh_5912_call(u_d, 'select count(*)::text from public.network_conversation') ->> 'error')
      || ';' || (pg_temp.wh_5912_call(u_d, 'select count(*)::text from public.network_conversation_member') ->> 'error')
      || ';' || (pg_temp.wh_5912_call(u_d, 'select public.network_message_send_core(''' || u_d || ''', ''' || c_ab || ''', ''x'', gen_random_uuid())::text') ->> 'error')
      || ';' || (pg_temp.wh_5912_call(u_d, 'select public.network_conversation_view(''' || c_ab || ''', null, ''' || u_d || ''')::text') ->> 'error');
    res := res || jsonb_build_object('id','P1.1','ok',
      v_txt = 'NOT_FOUND;NOT_FOUND;NOT_FOUND;0;0;0' and v_err like 'permission denied%;permission denied%;permission denied%;permission denied%',
      'detail','participante estranho: não lê, não marca, não apaga, não vê na lista nem na Central; tabelas e internas negadas');
    j := pg_temp.wh_5912_msgs(u_a, c_ab);
    select string_agg(t.j::text, ' ') into v_txt from pg_temp.wh5912_out t where t.kind = 'call';
    res := res || jsonb_build_object('id','P1.2','ok',
      (select array_agg(k order by k collate "C") from jsonb_object_keys(j) k) = array['conversation', 'has_more', 'messages', 'status']
      and (select array_agg(k order by k collate "C") from jsonb_object_keys(j -> 'conversation') k)
          = array['can_send', 'card', 'connection_id', 'counterpart_nickname', 'read_only_until', 'state']
      and (select bool_and((select array_agg(k order by k collate "C") from jsonb_object_keys(x) k) = array['body', 'created_at', 'message_id', 'mine'])
             from jsonb_array_elements(j -> 'messages') x)
      and not exists (select 1 from unnest(v_all) s(id) where position(s.id::text in v_txt) > 0)
      and position('@example.invalid' in v_txt) = 0 and position('wh912' in v_txt) = 0
      and position('Cvbairro' in v_txt) = 0 and position('01001000' in v_txt) = 0,
      'detail','histórico com só as chaves aprovadas; nenhuma saída tem id de usuário, e-mail, usuário, bairro ou CEP');

    -- S. Estados -------------------------------------------------------------------------------------------
    update public.network_participation p set status = 'PAUSED', paused_at = now() where p.user_id = u_b;
    j := pg_temp.wh_5912_send(u_a, c_ab, 'Rq-msg-p', gen_random_uuid());
    j2 := pg_temp.wh_5912_msgs(u_a, c_ab);
    j3 := pg_temp.wh_5912_msgs(u_b, c_ab);
    update public.network_participation p set status = 'ACTIVE', paused_at = null where p.user_id = u_b;
    res := res || jsonb_build_object('id','S1.1','ok',
      j = '{"status": "PAUSED"}'::jsonb
      and j2 -> 'conversation' ->> 'state' = 'PAUSED' and not (j2 -> 'conversation' ->> 'can_send')::boolean
      and jsonb_array_length(j2 -> 'messages') = 5 and j3 -> 'conversation' ->> 'state' = 'PAUSED'
      and pg_temp.wh_5912_msgs(u_a, c_ab) -> 'conversation' ->> 'state' = 'ACTIVE',
      'detail','um participante pausado: nenhuma mensagem nova, histórico só leitura para os dois (estado neutro PAUSED); retomada volta a ACTIVE');
    update public.network_participation p set status = 'LEFT', left_at = now(), paused_at = null where p.user_id = u_c;
    delete from public.network_consent c where c.user_id = u_c;
    j := pg_temp.wh_5912_send(u_a, c_ac, 'Rq-msg-left', gen_random_uuid());
    j2 := pg_temp.wh_5912_msgs(u_a, c_ac);
    j3 := pg_temp.wh_5912_convs(u_c);
    res := res || jsonb_build_object('id','S2.1','ok',
      j = '{"status": "UNAVAILABLE"}'::jsonb
      and j2 ->> 'status' = 'OK' and j2 -> 'conversation' ->> 'state' = 'CLOSED' and not (j2 -> 'conversation' ->> 'can_send')::boolean
      and j2 -> 'conversation' ->> 'read_only_until' is not null and j2 -> 'conversation' -> 'counterpart_nickname' = 'null'::jsonb
      and j3 = '{"status": "NOT_PARTICIPANT"}'::jsonb,
      'detail','C saiu da Rede: sem mensagens novas; A lê por até 30 dias (CLOSED, sem o apelido de quem saiu); C perde o acesso');
    j := pg_temp.wh_5912_send(u_a, c_ae, 'Rq-msg-e', gen_random_uuid());
    x_ae := pg_temp.wh_5912_conv(c_ae);
    update public.network_connection n0 set ended_at = clock_timestamp() - interval '10 days', end_reason = 'BLOCKED' where n0.id = c_ae;
    j2 := pg_temp.wh_5912_msgs(u_a, c_ae);
    v_txt := pg_temp.wh_5912_send(u_a, c_ae, 'Rq-msg-e2', gen_random_uuid()) ->> 'status';
    update public.network_connection n0 set ended_at = clock_timestamp() - interval '31 days' where n0.id = c_ae;
    j3 := pg_temp.wh_5912_msgs(u_a, c_ae);
    res := res || jsonb_build_object('id','S3.1','ok',
      j ->> 'status' = 'SENT' and j2 -> 'conversation' ->> 'state' = 'CLOSED' and jsonb_array_length(j2 -> 'messages') = 1
      and v_txt = 'UNAVAILABLE' and j3 = '{"status": "CLOSED"}'::jsonb
      and pg_temp.wh_5912_item(pg_temp.wh_5912_convs(u_a), 'conversations', c_ae) is null,
      'detail','conexão encerrada (bloqueio) há 10 dias: só leitura, sem envio; há 31 dias: fechada sem conteúdo e fora da lista');

    -- D. Descoberta fechada ----------------------------------------------------------------------------------
    n := (select count(*) from public.network_message);
    j := pg_temp.wh_5912_call(u_a, 'select public.send_my_message(''' || c_ab || ''', ''Rq-msg-d'', gen_random_uuid())::text');
    res := res || jsonb_build_object('id','D1.1','ok',
      j = '{"status": "DISCOVERY_CLOSED"}'::jsonb and (select count(*) from public.network_message) = n
      and (pg_temp.wh_5912_convs(u_a) ->> 'status') = 'OK' and not (pg_temp.wh_5912_convs(u_a) ->> 'can_send_any')::boolean,
      'detail','descoberta fechada: envio público DISCOVERY_CLOSED (nada criado); histórico próprio legível, sem envio');

    -- H. Apagar para mim -------------------------------------------------------------------------------------
    j := pg_temp.wh_5912_call(u_a, 'select public.hide_my_conversation(''' || c_ab || ''')::text');
    j2 := pg_temp.wh_5912_convs(u_a);
    j3 := pg_temp.wh_5912_msgs(u_b, c_ab);
    v_txt := pg_temp.wh_5912_send(u_b, c_ab, 'Rq-msg-new', gen_random_uuid()) ->> 'status';
    res := res || jsonb_build_object('id','H1.1','ok',
      j = '{"status": "OK"}'::jsonb and pg_temp.wh_5912_item(j2, 'conversations', c_ab) is null
      and jsonb_array_length(j3 -> 'messages') = 5 and v_txt = 'SENT'
      and pg_temp.wh_5912_item(pg_temp.wh_5912_convs(u_a), 'conversations', c_ab) is not null
      and jsonb_array_length(pg_temp.wh_5912_msgs(u_a, c_ab) -> 'messages') = 1,
      'detail','A apaga para si: some da lista de A; B mantém as 5; nova mensagem de B volta a aparecer para A só com ela');

    -- R. Retenção --------------------------------------------------------------------------------------------
    insert into public.network_message (conversation_id, author_id, author_side, client_key, body, created_at)
    values (x_ac, u_a, case when u_a < u_c then 'LOW' else 'HIGH' end, gen_random_uuid(), 'Rq-msg-old13',
            clock_timestamp() - interval '13 months') returning id into m_old13;
    insert into public.network_message (conversation_id, author_id, author_side, client_key, body, created_at)
    values (x_ac, u_a, case when u_a < u_c then 'LOW' else 'HIGH' end, gen_random_uuid(), 'Rq-msg-old11',
            clock_timestamp() - interval '11 months') returning id into m_old11;
    j2 := pg_temp.wh_5912_msgs(u_a, c_ac);
    update public.network_conversation x set closed_at = clock_timestamp() - interval '91 days' where x.id = x_ae;
    j3 := pg_temp.wh_5912_call(u_b, 'select public.hide_my_conversation(''' || c_ab || ''')::text');
    j := pg_temp.wh_5912_send(u_a, c_ab, 'Rq-msg-after', gen_random_uuid());
    m_after := (j ->> 'message_id')::uuid;
    j := public.network_message_purge();
    res := res || jsonb_build_object('id','R1.1','ok',
      position('Rq-msg-old13' in j2::text) = 0 and position('Rq-msg-old11' in j2::text) > 0
      and not exists (select 1 from public.network_message m where m.id = m_old13)
      and exists (select 1 from public.network_message m where m.id = m_old11)
      and (select x.closed_at is not null from public.network_conversation x where x.id = x_ac),
      'detail','12 meses por mensagem: a de 13 meses some da leitura e da base; a de 11 fica; encerramento por saída ganha data');
    res := res || jsonb_build_object('id','R1.2','ok',
      not exists (select 1 from public.network_conversation x where x.id = x_ae)
      and not exists (select 1 from public.network_message m where m.conversation_id = x_ae)
      and not exists (select 1 from public.network_conversation_member mm where mm.conversation_id = x_ae)
      and (j ->> 'conversations_deleted')::integer >= 1,
      'detail','encerrada há 91 dias: conversa, mensagens e estados excluídos fisicamente');
    res := res || jsonb_build_object('id','R1.3','ok',
      j3 = '{"status": "OK"}'::jsonb
      and (select count(*) from public.network_message m where m.conversation_id = x_ab) = 2
      and exists (select 1 from public.network_message m where m.id = m_after)
      and exists (select 1 from public.network_message m where m.conversation_id = x_ab and m.body = 'Rq-msg-new')
      and (j ->> 'messages_hidden_by_both')::integer >= 1,
      'detail','apagada pelos dois: só o que ambos apagaram é excluído; a de B depois que A apagou e a posterior às duas ficam');

    -- A. Exclusão da conta (achado A da auditoria) ------------------------------------------------------------
    j := pg_temp.wh_5912_send(u_a, c_af, 'Rq-msg-af1', gen_random_uuid());
    x_af := pg_temp.wh_5912_conv(c_af);
    j := pg_temp.wh_5912_send(u_f, c_af, 'Rq-msg-fa1', gen_random_uuid());
    m_f := (j ->> 'message_id')::uuid;
    j := pg_temp.wh_5912_send(u_f, c_af, 'Rq-msg-fa2', gen_random_uuid());
    v_side_f := (select m.author_side from public.network_message m where m.id = m_f);
    -- Cópia capturada ANTES da exclusão, como a preservação de evidências da CI-03c fará (fora destas tabelas).
    select jsonb_build_object('message_id', m.id, 'conversation_id', m.conversation_id, 'author_side', m.author_side,
                              'created_at', m.created_at, 'body', m.body)
      into j_ev from public.network_message m where m.id = m_f;
    delete from public.inventory i
    where i.owner_user_id = u_f;
    delete from auth.users u where u.id = u_f;
    j := pg_temp.wh_5912_msgs(u_a, c_af);
    j2 := pg_temp.wh_5912_convs(u_a);
    j3 := pg_temp.wh_5912_notes(u_a);
    v_txt := pg_temp.wh_5912_send(u_a, c_af, 'Rq-msg-af2', gen_random_uuid()) ->> 'status';
    res := res || jsonb_build_object('id','A1.1','ok',
      j ->> 'status' = 'OK' and j -> 'conversation' ->> 'state' = 'CLOSED' and not (j -> 'conversation' ->> 'can_send')::boolean
      and j -> 'conversation' -> 'counterpart_nickname' = 'null'::jsonb
      and (j -> 'conversation' ->> 'read_only_until')::timestamptz > clock_timestamp() + interval '29 days'
      and jsonb_array_length(j -> 'messages') = 3
      and (select count(*) from jsonb_array_elements(j -> 'messages') x where not (x ->> 'mine')::boolean) = 2
      and position('Rq-msg-fa1' in j::text) > 0 and position('Rq-msg-fa2' in j::text) > 0
      and pg_temp.wh_5912_item(j2, 'conversations', c_af) is not null
      and (pg_temp.wh_5912_item(j3, 'items', c_af) ->> 'unread_messages')::integer = 2
      and v_txt = 'UNAVAILABLE'
      and (select count(*) from public.network_message m where m.conversation_id = x_af) = 3,
      'detail','conta de F excluída: A mantém a conversa (CLOSED, só leitura por 30 dias), as 2 mensagens de F como "do outro", a N3 e as não lidas; nada novo é enviado');
    res := res || jsonb_build_object('id','A1.2','ok',
      not exists (select 1 from public.network_conversation_member mm where mm.user_id = u_f)
      and not exists (select 1 from public.network_message m where m.author_id = u_f)
      and not exists (select 1 from public.network_conversation x where u_f in (x.user_low, x.user_high))
      and (select count(*) from public.network_message m where m.conversation_id = x_af and m.author_id is null and m.author_side = v_side_f) = 2
      and (select count(*) from public.network_message m where m.conversation_id = x_af and m.author_id = u_a) = 1
      and (select x.connection_id is null and x.connection_key = c_af and u_a in (x.user_low, x.user_high)
                  and (x.user_low is null) <> (x.user_high is null)
             from public.network_conversation x where x.id = x_af)
      and not exists (select 1 from public.network_connection n where n.id = c_af)
      and (select count(*) from pg_constraint k where k.conrelid in ('public.network_message'::regclass, 'public.network_conversation'::regclass)
            and k.contype = 'f' and k.confdeltype = 'n'
            and k.conname in ('fk_network_message_author', 'fk_network_conversation_user_low', 'fk_network_conversation_user_high',
                              'fk_network_conversation_connection')) = 4
      and exists (select 1 from pg_constraint k where k.conname = 'fk_network_conversation_member_user' and k.confdeltype = 'c'),
      'detail','anonimização: nenhum vínculo da 5425 aponta para F (autor null, lado null, estado de F removido); autoria só pelo lado; chave pública preservada; FKs set null');
    res := res || jsonb_build_object('id','A1.4','ok',
      (select jsonb_build_object('message_id', m.id, 'conversation_id', m.conversation_id, 'author_side', m.author_side,
                                 'created_at', m.created_at, 'body', m.body)
         from public.network_message m where m.id = m_f) = j_ev
      and not (j_ev ? 'author_id') and position(u_f::text in j_ev::text) = 0,
      'detail','evidência: a mensagem de F mantém id, conversa, lado, data e texto após a exclusão (captura da CI-03c possível na janela), sem identidade do autor');
    j := public.network_message_purge();
    v_txt := (select x.closed_at is not null from public.network_conversation x where x.id = x_af)::text;
    update public.network_conversation x set closed_at = clock_timestamp() - interval '31 days' where x.id = x_af;
    j2 := pg_temp.wh_5912_msgs(u_a, c_af);
    n := (select count(*) from public.network_message m where m.conversation_id = x_af);
    update public.network_conversation x set closed_at = clock_timestamp() - interval '91 days' where x.id = x_af;
    j := public.network_message_purge();
    delete from public.inventory i
    where i.owner_user_id in (u_a, u_b);
    delete from auth.users u where u.id in (u_a, u_b);
    j3 := public.network_message_purge();
    res := res || jsonb_build_object('id','A1.3','ok',
      v_txt = 'true' and j2 = '{"status": "CLOSED"}'::jsonb and n = 3
      and not exists (select 1 from public.network_conversation x where x.id = x_af)
      and not exists (select 1 from public.network_message m where m.conversation_id = x_af)
      and not exists (select 1 from public.network_conversation x where x.id = x_ab)
      and not exists (select 1 from public.network_message m where m.conversation_id = x_ab)
      and (j3 ->> 'conversations_deleted')::integer >= 1,
      'detail','encerramento datado pela purga; aos 31 dias sem leitura (dados ainda na base); aos 91 dias excluída; sem nenhum participante (A e B excluídos): excluída logo');

    execute 'reset role';
    raise exception 'MS912' using errcode = 'P0001';
  exception when others then
    if sqlerrm <> 'MS912' then
      res := res || jsonb_build_object('id','X.1','ok', false, 'detail','erro inesperado: ' || sqlstate || ' ' || sqlerrm);
    end if;
  end;

  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);

  -- G. Fundações intactas e N1/N2 sem regressão -------------------------------------------------------------
  res := res || jsonb_build_object('id','G1.1','ok',
    (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
      where s.nspname = 'public' and (p.proname, md5(p.prosrc)) in (
        ('network_opportunity_core', '54c8bbf63a54356687ecb6ef382ee1e3'), ('network_eligible_participants', 'e7aa8db3fb1ced70d5e19cd6a1d1d5a0'),
        ('network_trade_cards_core', 'f8e708fbae040863bd5417bba278dd14'), ('search_my_wishlist_trade', '574810035599defb994fecbb45450f5f'),
        ('network_connection_suspended', '1c0b95fc17b9b3f6469e454482cb4a49'), ('network_request_left', '7ee2393a6b81eba91303402deb31a0cc'),
        ('network_request_match', '5c6ab486015285ed908f6ee7024555d1'), ('network_request_purge', 'f7e68cfbc0a74d1e02c41a8c9072a481'),
        ('network_request_status', 'ab7ad82ac050ed4c64a4204280523133'), ('network_request_card', '01bf77635d2ed67943acbb235c6f54b3'),
        ('network_request_send_core', '2276c17725251e6d732d12f5c615430b'), ('network_request_accept_core', 'd449ef8bb730c50540d415c6adc19177'),
        ('send_my_connection_request', 'd07336830c6985404abb7cb544e6ac38'), ('accept_my_connection_request', '7e54a98b5f1c689e272519ff8217de2f'),
        ('refuse_my_connection_request', '5e94ca1930a36083b53b65e6b6518ffc'), ('cancel_my_connection_request', 'fef5edf971af4dae6f06ccb453688b3c'),
        ('list_my_connection_requests', '2a355c942c8f18d3cb5c1289473d4953'), ('list_my_connections', '78acfe4fa03e9f54a0aab96271e2f57e'),
        ('list_my_network_notifications', 'dd3876eb4216d96f4e70ce639f0139ed'), ('mark_my_network_notifications_read', '64d92408b4ac61a604d0d7409f460592'))) = 20
    and exists (select 1 from cron.job jb where jb.jobname = 'network-requests-daily-purge' and jb.active),
    'detail','corpos da 5422/5423 usados e os 16 da 5424 = homologados; retenção da CI-03a agendada (N1/N2 e solicitações intactas)');

  select array[(select count(*) from auth.users), (select count(*) from public.network_participation),
               (select count(*) from public.network_consent), (select count(*) from public.collector_location),
               (select count(*) from public.card_wishlist_entry), (select count(*) from public.expansion),
               (select count(*) from public.card_set), (select count(*) from public.card), (select count(*) from public.card_variant),
               (select count(*) from public.network_connection_request), (select count(*) from public.network_connection),
               (select count(*) from public.network_conversation), (select count(*) from public.network_conversation_member),
               (select count(*) from public.network_message), (select count(*) from public.inventory)]
    into e_counts;
  res := res || jsonb_build_object('id','99.1','ok', b_counts = e_counts and current_user = session_user,
    'detail','resíduo zero (15 contagens, inclui inventory) e papel restaurado');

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
  select seq, check_id, status, detail from pg_temp.wh_5912_validate();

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
  v_ok := coalesce(v_total = 29 and v_passes = 29 and v_gate = 'PASS' and v_trap and v_ms <= 60000, false);
  raise exception using
    errcode = case when v_ok then 'C3COK' else 'C3CNO' end,
    message = 'MS_C3C ' || case when v_ok then 'APROVADO ' else 'REPROVADO ' end || jsonb_build_object(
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
