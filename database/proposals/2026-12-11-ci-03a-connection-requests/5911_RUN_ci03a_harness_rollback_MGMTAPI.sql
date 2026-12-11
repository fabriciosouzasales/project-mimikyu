/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5911_RUN_ci03a_harness_rollback_MGMTAPI.sql — validação funcional da 5424 (harness 5911 v1.0)
Status......: GERADO por build_ci03a.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI03A_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5424 implantada.
Canal.......: mesma moldura do 5905/5909/5910: transação implícita única, trava de COMMIT, precheck (5422, 5423 e
              5424 presentes, descoberta fechada, WISHLIST_MATCHING não publicado, tabelas da 5424 vazias), harness
              integral e sentinela que SEMPRE aborta — SQLSTATE C3ROK (aprovado) ou C3RNO (reprovado). O
              executor registra "STOP: erro no passo 2" — comportamento PREVISTO; o resultado está no stderr.
Aprovação...: 50 verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms + SQLSTATE C3ROK.
Fonte.......: 5911 v1.0 sha256 37f87eab4cdf4e5c12b5af0f854f8abbb875dffc2576b65a3f4aad1e09d038aa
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
     or to_regclass('public.network_trade_match') is null
     or to_regclass('public.network_connection_request') is null
     or to_regprocedure('public.network_request_send_core(uuid, uuid, uuid, uuid)') is null
     or to_regprocedure('public.network_request_accept_core(uuid, uuid)') is null then
    raise exception 'C2 T6: 5422, 5423 ou 5424 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta aberta ou WISHLIST_MATCHING publicado — RECUSAR';
  end if;
  if exists (select 1 from public.network_connection_request) or exists (select 1 from public.network_connection)
     or exists (select 1 from public.network_notification) then
    raise exception 'C2 T6: tabelas da 5424 não vazias — RECUSAR';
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

-- @@T8 harness 5911 v1.0 (texto integral, byte a byte)
/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5911_validate_ci03a_requests_HARNESS.sql — validação funcional da 5424 (CI-03a)
Versão......: 1.2 (2026-12-11, CI-03a-AUDIT-FIX-01: V2.1–V2.4, aceite exige a carta em comum apresentada;
              1.1: CI-03a-AUDIT-PREP-01: faixa de proximidade, retenção diária, 44º dia exato, aceite
              pendente com a Rede fechada, independência D-10 × D-27; 1.0: CI-03a-IMPLEMENTATION-01)
Status......: PROPOSTA — NÃO EXECUTADA. Pressupõe a 5424 implantada. Roda SOMENTE dentro da moldura
              5911_RUN_ci03a_harness_rollback_MGMTAPI.sql (transação única que SEMPRE aborta), pelo executor STD-005,
              com autorização expressa.
Isolamento..: 39 usuários, catálogo (1 coleção, 2 cartas, 2 variantes), localizações, participações, consentimentos,
              exemplares, desejos, correspondências, solicitações, conexões e notificações EFÊMEROS, num subbloco
              desfeito no fim (resíduo conferido em 99.1). Documento WISHLIST_MATCHING EFÊMERO 'H5911'.
Canal.......: com a descoberta fechada, send_my_connection_request e accept_my_connection_request devolvem
              DISCOVERY_CLOSED (D1.1). Os cenários usam os núcleos network_request_send_core / _accept_core, na mesma
              composição das públicas (0.1 confere o md5 dos corpos implantados). Recusar, cancelar, listas e
              notificações NÃO dependem da descoberta (CI03A-D04): são chamadas como authenticated, pelas públicas.
Tempo.......: prazos e janelas são deslocados no próprio registro (created_at e expires_at juntos), como no 5909.
Verificações (50): ver o README do pacote (matriz requisito → verificação).
================================================================
*/

create temp table wh5911_out (kind text not null, j jsonb not null) on commit drop;

create or replace function pg_temp.wh_5911_as(p_user uuid)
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

create or replace function pg_temp.wh_5911_try(p_sql text)
returns text language plpgsql volatile as $try$
declare v text;
begin
  execute p_sql into v;
  return coalesce(v, 'OK');
exception when others then
  return sqlerrm;
end;
$try$;

-- Chamada a uma função PÚBLICA como authenticated (p_user) — o resultado (ou o erro) volta como jsonb.
create or replace function pg_temp.wh_5911_call(p_user uuid, p_sql text)
returns jsonb language plpgsql volatile as $c$
declare v text;
begin
  perform pg_temp.wh_5911_as(p_user);
  begin
    execute p_sql into v;
  exception when others then
    v := jsonb_build_object('error', sqlerrm)::text;
  end;
  execute 'reset role';
  insert into pg_temp.wh5911_out (kind, j) values ('call', coalesce(v, 'null')::jsonb);
  return v::jsonb;
end;
$c$;

create or replace function pg_temp.wh_5911_user(p_id uuid, p_tag text, p_terms text, p_privacy text)
returns void language plpgsql volatile as $u$
begin
  insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at, created_at, updated_at)
  values (p_id, 'authenticated', 'authenticated', 'wh911' || p_tag || '@example.invalid',
          jsonb_strip_nulls(jsonb_build_object('username', 'wh911' || p_tag, 'display_name', 'WH 5911 ' || p_tag,
                             'birth_year', 1988, 'birth_month', 5,
                             'terms_version', p_terms, 'privacy_version', p_privacy)),
          now(), now(), now());
end;
$u$;

create or replace function pg_temp.wh_5911_join(p_id uuid, p_nick text, p_mun integer, p_purposes text[])
returns void language plpgsql volatile as $j$
declare v_fu smallint;
begin
  select m.federative_unit_code into v_fu from public.geo_br_municipality m where m.code = p_mun;
  insert into public.collector_location (user_id, federative_unit_code, municipality_code, neighborhood, postal_code)
  values (p_id, v_fu, p_mun, 'Rqbairro', '01001000');
  insert into public.network_participation (user_id, status, nickname, nickname_key, reach, activated_at)
  values (p_id, 'ACTIVE', p_nick, public.network_nickname_key(p_nick), 'STATE', now() - interval '30 days');
  insert into public.network_consent (user_id, purpose, version)
  select p_id, d.purpose, d.version from public.network_consent_document d
   where d.status = 'PUBLISHED' and d.purpose = any (p_purposes);
end;
$j$;

create or replace function pg_temp.wh_5911_copy(p_owner uuid, p_variant uuid, p_lang uuid)
returns void language plpgsql volatile as $c$
declare v_inv uuid; v_id uuid;
begin
  select i.id into v_inv from public.inventory i where i.owner_user_id = p_owner;
  insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code)
  values (p_variant, p_lang, v_inv, 'NM') returning id into v_id;
  insert into public.trade_availability (physical_card_id, inventory_id, state) values (v_id, v_inv, 'AVAILABLE');
end;
$c$;

-- Exemplar com condição escolhida (V2: carta em comum no aceite).
create or replace function pg_temp.wh_5911_copyc(p_owner uuid, p_variant uuid, p_lang uuid, p_cond text)
returns void language plpgsql volatile as $c$
declare v_inv uuid; v_id uuid;
begin
  select i.id into v_inv from public.inventory i where i.owner_user_id = p_owner;
  insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code)
  values (p_variant, p_lang, v_inv, p_cond) returning id into v_id;
  insert into public.trade_availability (physical_card_id, inventory_id, state) values (v_id, v_inv, 'AVAILABLE');
end;
$c$;

create or replace function pg_temp.wh_5911_protect(p_owner uuid, p_variant uuid)
returns void language plpgsql volatile as $p$
begin
  update public.trade_availability t set state = 'NOT_NEGOTIABLE'
   where t.physical_card_id in (select pc.id from public.physical_card pc join public.inventory iv on iv.id = pc.inventory_id
                                 where iv.owner_user_id = p_owner and pc.card_variant_id = p_variant);
end;
$p$;

-- Busca da CI-04a (5423): núcleo QUERY + registro por entrada — a mesma composição de search_my_wishlist_trade.
create or replace function pg_temp.wh_5911_search(p_viewer uuid, p_entry uuid)
returns jsonb language plpgsql volatile as $s$
declare v jsonb;
begin
  v := public.network_opportunity_core(p_viewer, p_entry, null, 'QUERY');
  perform public.network_trade_record(p_viewer, p_entry, v, 'opportunities', true);
  return v;
end;
$s$;

create or replace function pg_temp.wh_5911_ref(p_viewer uuid, p_variant uuid, p_owner uuid)
returns uuid language sql stable as $r$
  select x.ref from public.network_opportunity_reveal x
   where x.viewer_id = p_viewer and x.card_variant_id = p_variant and x.owner_id = p_owner
$r$;

-- Mesma composição de send_my_connection_request / accept_my_connection_request depois das portas.
create or replace function pg_temp.wh_5911_send(p_viewer uuid, p_entry uuid, p_ref uuid, p_key uuid)
returns jsonb language plpgsql volatile as $s$
declare v jsonb;
begin
  v := public.network_request_send_core(p_viewer, p_entry, p_ref, p_key);
  insert into pg_temp.wh5911_out (kind, j) values ('send', v);
  return v;
end;
$s$;

create or replace function pg_temp.wh_5911_accept(p_viewer uuid, p_id uuid)
returns jsonb language plpgsql volatile as $a$
declare v jsonb;
begin
  v := public.network_request_accept_core(p_viewer, p_id);
  insert into pg_temp.wh5911_out (kind, j) values ('accept', v);
  return v;
end;
$a$;

-- Item de uma lista pública (Recebidas/Enviadas ou notificações) pelo request_id; null se ausente.
create or replace function pg_temp.wh_5911_item(p_list jsonb, p_key text, p_id uuid)
returns jsonb language sql immutable as $i$
  select x from jsonb_array_elements(coalesce(p_list -> p_key, '[]'::jsonb)) x where x ->> 'request_id' = p_id::text limit 1
$i$;

create or replace function pg_temp.wh_5911_sent(p_user uuid, p_id uuid)
returns jsonb language plpgsql volatile as $f$
begin
  return pg_temp.wh_5911_item(pg_temp.wh_5911_call(p_user, 'select public.list_my_connection_requests(''SENT'', 50, 0)::text'), 'requests', p_id);
end;
$f$;

create or replace function pg_temp.wh_5911_received(p_user uuid, p_id uuid)
returns jsonb language plpgsql volatile as $f$
begin
  return pg_temp.wh_5911_item(pg_temp.wh_5911_call(p_user, 'select public.list_my_connection_requests(''RECEIVED'', 50, 0)::text'), 'requests', p_id);
end;
$f$;

create or replace function pg_temp.wh_5911_notes(p_user uuid)
returns jsonb language plpgsql volatile as $f$
begin
  return pg_temp.wh_5911_call(p_user, 'select public.list_my_network_notifications(50)::text');
end;
$f$;

-- Desloca uma solicitação no tempo (created_at e expires_at juntos, preservando a regra de 14 dias).
create or replace function pg_temp.wh_5911_shift(p_id uuid, p_days integer)
returns void language sql volatile as $f$
  update public.network_connection_request q
     set created_at = q.created_at - make_interval(days => p_days),
         expires_at = q.expires_at - make_interval(days => p_days),
         responded_at = q.responded_at - make_interval(days => p_days),
         closed_at = q.closed_at - make_interval(days => p_days)
   where q.id = p_id
$f$;

-- Solicitação inserida diretamente (só para limites, prazos e desejo removido; nunca para o caminho de envio).
create or replace function pg_temp.wh_5911_row(p_from uuid, p_to uuid, p_entry uuid, p_variant uuid, p_lang uuid,
                                               p_status text, p_age interval)
returns uuid language plpgsql volatile as $f$
declare v uuid; v_at timestamptz := clock_timestamp() - p_age;
begin
  insert into public.network_connection_request
    (requester_id, recipient_id, request_key, entry_id, card_variant_id, wish_language_id, copy_language_id, copy_condition,
     status, created_at, expires_at, closed_at)
  values (p_from, p_to, gen_random_uuid(), p_entry, p_variant, null, p_lang, 'NM', p_status, v_at, v_at + interval '14 days',
          case when p_status = 'CANCELLED' then v_at end)
  returning id into v;
  return v;
end;
$f$;

create or replace function pg_temp.wh_5911_snapbase()
returns text language sql stable as $c$
  select md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_query x), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_reveal x), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_view x), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_opportunity_hidden x), '')
    || '|' || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_trade_match x), ''))
$c$;

create or replace function pg_temp.wh_5911_validate()
returns table (seq integer, check_id text, status text, detail text)
language plpgsql
as $fn$
#variable_conflict use_column
declare
  v_sfx text := translate(lower(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)), '0123456789', 'ghijklmnop');
  v_terms text; v_privacy text;
  v_game uuid; v_pt uuid; v_en uuid; v_rar uuid; v_cat uuid; v_std uuid; v_exp uuid; v_set uuid;
  k1 uuid; k2 uuid; vx uuid; vy uuid;
  v_u1 smallint; v_r1 integer; m_a integer; m_b integer;
  u_a uuid := gen_random_uuid(); u_b uuid := gen_random_uuid(); u_c uuid := gen_random_uuid();
  u_d uuid := gen_random_uuid(); u_e uuid := gen_random_uuid(); u_f uuid := gen_random_uuid(); u_g uuid := gen_random_uuid();
  z uuid[] := array(select gen_random_uuid() from generate_series(1, 32));
  v_all uuid[];
  e_a uuid; e_a2 uuid; e_b uuid;
  r_b uuid; r_c uuid; r_d uuid; r_f uuid; r_g uuid; r_ba uuid;
  q_g1 uuid; q_g2 uuid; q_g3 uuid; v_conn2 uuid; q_o1 uuid; q_o2 uuid; q_b uuid; q_b2 uuid; q_b3 uuid; q_b4 uuid; q_c uuid; q_d uuid; q_f uuid; q_z1 uuid; q_z2 uuid; v_conn uuid;
  k_1 uuid := gen_random_uuid();
  i integer; n integer; n2 integer;
  j jsonb; j2 jsonb; j3 jsonb; it1 jsonb; it2 jsonb; v_txt text; v_err text; s_base text; v_at timestamptz;
  b_counts bigint[]; e_counts bigint[];
  res jsonb := '[]'::jsonb; r jsonb; cnt integer := 0; passes integer := 0; v_expected integer := 50;
begin
  -- 0. Estrutura e corpos da 5424 -----------------------------------------------------------------------
  res := res || jsonb_build_object('id','0.1','ok',
    (select count(*) from pg_class c
      where c.oid in (to_regclass('public.network_connection_request'), to_regclass('public.network_connection'),
                      to_regclass('public.network_notification'))
        and c.relrowsecurity
        and not has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
        and not has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')) = 3
    and not exists (select 1 from pg_policies p where p.schemaname = 'public'
                     and p.tablename in ('network_connection_request', 'network_connection', 'network_notification'))
    and (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where s.nspname = 'public' and (p.proname, md5(p.prosrc)) in (
            ('network_connection_suspended', '1c0b95fc17b9b3f6469e454482cb4a49'),
            ('network_request_left', '7ee2393a6b81eba91303402deb31a0cc'),
            ('network_request_match', '5c6ab486015285ed908f6ee7024555d1'),
            ('network_request_status', 'ab7ad82ac050ed4c64a4204280523133'),
            ('network_request_card', '01bf77635d2ed67943acbb235c6f54b3'),
            ('network_request_purge', 'f7e68cfbc0a74d1e02c41a8c9072a481'),
            ('network_request_send_core', '2276c17725251e6d732d12f5c615430b'),
            ('network_request_accept_core', 'd449ef8bb730c50540d415c6adc19177'),
            ('send_my_connection_request', 'd07336830c6985404abb7cb544e6ac38'),
            ('accept_my_connection_request', '7e54a98b5f1c689e272519ff8217de2f'),
            ('refuse_my_connection_request', '5e94ca1930a36083b53b65e6b6518ffc'),
            ('cancel_my_connection_request', 'fef5edf971af4dae6f06ccb453688b3c'),
            ('list_my_connection_requests', '2a355c942c8f18d3cb5c1289473d4953'),
            ('list_my_connections', '78acfe4fa03e9f54a0aab96271e2f57e'),
            ('list_my_network_notifications', 'dd3876eb4216d96f4e70ce639f0139ed'),
            ('mark_my_network_notifications_read', '64d92408b4ac61a604d0d7409f460592'))) = 16
    and (select count(*) from pg_proc q
          where q.oid in (to_regprocedure('public.send_my_connection_request(uuid, uuid, uuid)'),
                          to_regprocedure('public.accept_my_connection_request(uuid)'),
                          to_regprocedure('public.refuse_my_connection_request(uuid)'),
                          to_regprocedure('public.cancel_my_connection_request(uuid)'),
                          to_regprocedure('public.list_my_connection_requests(text, integer, integer)'),
                          to_regprocedure('public.list_my_connections(integer, integer)'),
                          to_regprocedure('public.list_my_network_notifications(integer)'),
                          to_regprocedure('public.mark_my_network_notifications_read(uuid[])'))
            and q.prosecdef and q.proconfig = array['search_path=""']
            and has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 8
    and (select count(*) from pg_proc q
          where q.oid in (to_regprocedure('public.network_connection_suspended()'),
                          to_regprocedure('public.network_request_left(uuid, timestamp with time zone)'),
                          to_regprocedure('public.network_request_match(uuid, uuid, uuid)'),
                          to_regprocedure('public.network_request_status(public.network_connection_request, uuid)'),
                          to_regprocedure('public.network_request_card(uuid, uuid, text)'),
                          to_regprocedure('public.network_request_send_core(uuid, uuid, uuid, uuid)'),
                          to_regprocedure('public.network_request_accept_core(uuid, uuid)'),
                          to_regprocedure('public.network_request_purge()'))
            and not q.prosecdef and q.proconfig = array['search_path=""']
            and not has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 8
    and exists (select 1 from cron.job j where j.jobname = 'network-requests-daily-purge' and j.schedule = '25 3 * * *' and j.active
                 and j.command = ' set statement_timeout = ''5min''; select public.network_request_purge(); ')
    and not public.network_discovery_open() and not public.network_connection_suspended(),
    'detail','3 tabelas privadas; 16 corpos = migration; 8 públicas definer/só authenticated; 8 internas fechadas; retenção agendada; descoberta fechada; sem suspensão');

  v_txt := (pg_temp.wh_5911_call(null, 'select public.send_my_connection_request(gen_random_uuid(), gen_random_uuid(), gen_random_uuid())::text') ->> 'error')
    || ';' || (pg_temp.wh_5911_call(null, 'select public.accept_my_connection_request(gen_random_uuid())::text') ->> 'error')
    || ';' || (pg_temp.wh_5911_call(null, 'select public.refuse_my_connection_request(gen_random_uuid())::text') ->> 'error')
    || ';' || (pg_temp.wh_5911_call(null, 'select public.cancel_my_connection_request(gen_random_uuid())::text') ->> 'error')
    || ';' || (pg_temp.wh_5911_call(null, 'select public.list_my_connection_requests(''SENT'')::text') ->> 'error')
    || ';' || (pg_temp.wh_5911_call(null, 'select public.list_my_network_notifications()::text') ->> 'error');
  v_err := pg_temp.wh_5911_call(null, 'select count(*)::text from public.network_connection_request') ->> 'error';
  res := res || jsonb_build_object('id','0.2','ok',
    v_txt = 'NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED'
    and v_err like 'permission denied%',
    'detail','sem identidade: as públicas recusam (NOT_AUTHENTICATED); leitura direta das solicitações negada');

  select array[(select count(*) from auth.users), (select count(*) from public.physical_card),
               (select count(*) from public.trade_availability), (select count(*) from public.network_participation),
               (select count(*) from public.network_consent), (select count(*) from public.network_consent_document),
               (select count(*) from public.collector_location), (select count(*) from public.card_wishlist_entry),
               (select count(*) from public.expansion), (select count(*) from public.card_set),
               (select count(*) from public.card), (select count(*) from public.card_variant),
               (select count(*) from public.network_opportunity_query), (select count(*) from public.network_opportunity_reveal),
               (select count(*) from public.network_opportunity_hidden), (select count(*) from public.network_opportunity_view),
               (select count(*) from public.network_trade_match), (select count(*) from public.network_connection_request),
               (select count(*) from public.network_connection), (select count(*) from public.network_notification)]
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

    res := res || jsonb_build_object('id','F.1','ok',
      v_game is not null and v_pt is not null and v_en is not null and v_std is not null and v_cat is not null and v_rar is not null
      and m_a is not null and m_b is not null
      and (select count(*) from public.network_consent_document d
            where d.status = 'PUBLISHED' and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3
      and not exists (select 1 from public.network_consent_document d where d.status = 'PUBLISHED' and d.purpose = 'WISHLIST_MATCHING')
      and not exists (select 1 from public.network_connection_request)
      and not exists (select 1 from public.network_notification),
      'detail','catálogo, município sem elegíveis reais, 3 documentos da Rede publicados, WISHLIST_MATCHING não publicado, 5424 vazia');
    if v_game is null or m_a is null or m_b is null then
      raise exception 'MS911' using errcode = 'P0001';
    end if;

    insert into public.expansion (game_id, code, name, release_order)
    values (v_game, 'RQ_' || upper(v_sfx), 'RQ Harness ' || v_sfx,
            (select coalesce(max(x.release_order), 0) + 1000 from public.expansion x where x.game_id = v_game))
    returning id into v_exp;
    insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
    values (v_exp, 'RQ' || upper(v_sfx), 'RQ Set ' || v_sfx, 'REGULAR', 1, 2, 2) returning id into v_set;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '1', 1, 'RQ X', true) returning id into k1;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '2', 2, 'RQ Y', true) returning id into k2;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k1, v_std, 1, true) returning id into vx;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k2, v_std, 1, true) returning id into vy;

    insert into public.network_consent_document (purpose, version, status, content_sha256, published_at)
    values ('WISHLIST_MATCHING', 'H5911', 'PUBLISHED', null, now());
    select d.version into v_terms from public.platform_legal_document d where d.purpose = 'GENERAL_TERMS' and d.status = 'PUBLISHED';
    select d.version into v_privacy from public.platform_legal_document d where d.purpose = 'PRIVACY_POLICY' and d.status = 'PUBLISHED';

    perform pg_temp.wh_5911_user(u_a, 'a_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5911_user(u_b, 'b_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5911_user(u_c, 'c_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5911_user(u_d, 'd_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5911_user(u_e, 'e_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5911_user(u_f, 'f_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5911_user(u_g, 'g_' || v_sfx, v_terms, v_privacy);
    for i in 1..32 loop perform pg_temp.wh_5911_user(z[i], 'z' || i || '_' || v_sfx, v_terms, v_privacy); end loop;
    v_all := array[u_a, u_b, u_c, u_d, u_e, u_f, u_g] || z;

    perform pg_temp.wh_5911_join(u_a, 'Rq a ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION','WISHLIST_MATCHING']);
    perform pg_temp.wh_5911_join(u_b, 'Rq b ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION','WISHLIST_MATCHING']);
    perform pg_temp.wh_5911_join(u_c, 'Rq c ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5911_join(u_d, 'Rq d ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5911_join(u_e, 'Rq e ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION','WISHLIST_MATCHING']);
    perform pg_temp.wh_5911_join(u_f, 'Rq f ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5911_join(u_g, 'Rq g ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);

    -- X: B, C, D, F, G têm (pt, NM). Y: A tem (pt, NM).
    perform pg_temp.wh_5911_copy(u_b, vx, v_pt);
    perform pg_temp.wh_5911_copy(u_c, vx, v_pt);
    perform pg_temp.wh_5911_copy(u_d, vx, v_pt);
    perform pg_temp.wh_5911_copy(u_f, vx, v_pt);
    perform pg_temp.wh_5911_copy(u_g, vx, v_pt);
    perform pg_temp.wh_5911_copy(u_a, vy, v_pt);
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_a, vx, null) returning id into e_a;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_b, vy, null) returning id into e_b;

    -- Correspondências reveladas pela busca explícita da CI-04a (5423).
    j := pg_temp.wh_5911_search(u_a, e_a);
    j2 := pg_temp.wh_5911_search(u_b, e_b);
    r_b := pg_temp.wh_5911_ref(u_a, vx, u_b); r_c := pg_temp.wh_5911_ref(u_a, vx, u_c); r_d := pg_temp.wh_5911_ref(u_a, vx, u_d);
    r_f := pg_temp.wh_5911_ref(u_a, vx, u_f); r_g := pg_temp.wh_5911_ref(u_a, vx, u_g); r_ba := pg_temp.wh_5911_ref(u_b, vy, u_a);
    if r_b is null or r_c is null or r_d is null or r_f is null or r_g is null or r_ba is null then
      raise exception 'MS911F fixture: a busca da CI-04a não revelou os 5 donos de X ou A para Y' using errcode = 'P0001';
    end if;

    -- S. Envio ---------------------------------------------------------------------------------------------
    j := pg_temp.wh_5911_send(u_a, e_a, r_b, k_1);
    q_b := (j ->> 'request_id')::uuid;
    res := res || jsonb_build_object('id','S1.1','ok',
      j ->> 'status' = 'SENT' and q_b is not null
      and exists (select 1 from public.network_connection_request q
                   where q.id = q_b and q.requester_id = u_a and q.recipient_id = u_b and q.status = 'PENDING'
                     and q.expires_at = q.created_at + interval '14 days' and q.entry_id = e_a and q.card_variant_id = vx
                     and q.copy_language_id = v_pt and q.copy_condition = 'NM' and q.responded_at is null)
      and (select count(*) from public.network_notification nt where nt.request_id = q_b) = 1
      and exists (select 1 from public.network_notification nt where nt.request_id = q_b and nt.recipient_id = u_b and nt.kind = 'REQUEST_RECEIVED'),
      'detail','envio a partir da correspondência revelada: PENDING, prazo = criação + 14 dias, carta em comum (pt, NM), N1 só para o destinatário');
    j := pg_temp.wh_5911_send(u_a, e_a, r_b, k_1);
    j2 := pg_temp.wh_5911_send(u_a, e_a, r_b, gen_random_uuid());
    res := res || jsonb_build_object('id','S1.2','ok',
      j = jsonb_build_object('status', 'SENT', 'request_id', q_b) and j2 = '{"status": "ALREADY_PENDING"}'::jsonb
      and (select count(*) from public.network_connection_request q where q.requester_id = u_a) = 1
      and (select count(*) from public.network_notification nt where nt.recipient_id = u_b) = 1,
      'detail','mesma chave: a mesma solicitação (idempotente); outra chave ao mesmo destinatário: ALREADY_PENDING; uma linha e um N1');
    v_txt := pg_temp.wh_5911_try('insert into public.network_connection_request (requester_id, recipient_id, request_key, entry_id, card_variant_id, copy_language_id, copy_condition, status, created_at, expires_at) select q.requester_id, q.recipient_id, q.request_key, q.entry_id, q.card_variant_id, q.copy_language_id, q.copy_condition, ''CANCELLED'', q.created_at, q.expires_at from public.network_connection_request q where q.id = ''' || q_b || '''');
    v_err := pg_temp.wh_5911_try('insert into public.network_connection_request (requester_id, recipient_id, request_key, entry_id, card_variant_id, copy_language_id, copy_condition, status, created_at, expires_at) select q.recipient_id, q.requester_id, gen_random_uuid(), null, q.card_variant_id, q.copy_language_id, q.copy_condition, ''PENDING'', q.created_at, q.expires_at from public.network_connection_request q where q.id = ''' || q_b || '''');
    res := res || jsonb_build_object('id','S1.3','ok',
      v_txt like '%uq_network_connection_request_key%' and v_err like '%uq_network_connection_request_pair_pending%'
      and exists (select 1 from pg_locks lk where lk.locktype = 'advisory' and lk.pid = pg_backend_pid() and lk.granted),
      'detail','concorrência no banco: chave repetida e segunda pendente do par (mesmo invertido) recusadas por índice único; travas consultivas tomadas');
    j := pg_temp.wh_5911_send(u_b, e_b, r_ba, gen_random_uuid());
    res := res || jsonb_build_object('id','S1.4','ok',
      j = jsonb_build_object('status', 'REVERSE_PENDING', 'request_id', q_b)
      and not exists (select 1 from public.network_connection_request q where q.requester_id = u_b),
      'detail','B tenta enviar para A com a pendente de A visível: REVERSE_PENDING (responder), nada criado');
    n := (select count(*) from public.network_connection_request);
    j := pg_temp.wh_5911_send(u_a, e_a, r_ba, gen_random_uuid());
    j2 := pg_temp.wh_5911_send(u_a, e_a, gen_random_uuid(), gen_random_uuid());
    j3 := pg_temp.wh_5911_send(u_e, e_a, r_c, gen_random_uuid());
    res := res || jsonb_build_object('id','S2.1','ok',
      j = '{"status": "UNAVAILABLE"}'::jsonb and j2 = j and j3 = j and (select count(*) from public.network_connection_request) = n,
      'detail','ref de outro interessado, ref inexistente e entrada de outra pessoa: UNAVAILABLE idêntico, nada criado');
    update public.network_trade_match m set revealed_at = clock_timestamp() - interval '25 hours' where m.viewer_id = u_a and m.ref = r_c;
    j := pg_temp.wh_5911_send(u_a, e_a, r_c, gen_random_uuid());
    update public.network_trade_match m set revealed_at = clock_timestamp() where m.viewer_id = u_a and m.ref = r_c;
    insert into public.network_opportunity_hidden (viewer_id, card_variant_id, owner_id, nickname_snapshot) values (u_a, vx, u_c, 'x');
    j2 := pg_temp.wh_5911_send(u_a, e_a, r_c, gen_random_uuid());
    delete from public.network_opportunity_hidden h where h.viewer_id = u_a and h.owner_id = u_c;
    res := res || jsonb_build_object('id','S2.2','ok',
      j = '{"status": "UNAVAILABLE"}'::jsonb and j2 = j and (select count(*) from public.network_connection_request) = n,
      'detail','correspondência vencida (25 h) ou dono ocultado: UNAVAILABLE (mesmos predicados da 5423), nada criado');
    delete from public.network_consent c where c.user_id = u_a and c.purpose = 'WISHLIST_MATCHING';
    j := pg_temp.wh_5911_send(u_a, e_a, r_c, gen_random_uuid());
    insert into public.network_consent (user_id, purpose, version) values (u_a, 'WISHLIST_MATCHING', 'H5911');
    update public.network_participation p set status = 'PAUSED', paused_at = now() where p.user_id = u_c;
    j2 := pg_temp.wh_5911_send(u_a, e_a, r_c, gen_random_uuid());
    update public.network_participation p set status = 'ACTIVE', paused_at = null where p.user_id = u_c;
    res := res || jsonb_build_object('id','S2.3','ok',
      j = '{"status": "UNAVAILABLE"}'::jsonb and j2 = j and (select count(*) from public.network_connection_request) = n,
      'detail','interessado sem WISHLIST_MATCHING ou dono pausado: UNAVAILABLE no envio, nada criado');

    -- A. Aceite ---------------------------------------------------------------------------------------------
    s_base := pg_temp.wh_5911_snapbase();
    j := pg_temp.wh_5911_send(u_a, e_a, r_c, gen_random_uuid());
    q_c := (j ->> 'request_id')::uuid;
    j2 := pg_temp.wh_5911_accept(u_c, q_c);
    v_conn := (j2 ->> 'connection_id')::uuid;
    j3 := pg_temp.wh_5911_accept(u_c, q_c);
    res := res || jsonb_build_object('id','A1.1','ok',
      j ->> 'status' = 'SENT' and j2 ->> 'status' = 'ACCEPTED' and v_conn is not null and j3 = j2
      and (select count(*) from public.network_connection n0 where n0.user_low = least(u_a, u_c) and n0.user_high = greatest(u_a, u_c)) = 1
      and exists (select 1 from public.network_connection_request q where q.id = q_c and q.status = 'ACCEPTED' and q.responded_at is not null)
      and (select count(*) from public.network_notification nt where nt.request_id = q_c and nt.kind = 'REQUEST_ACCEPTED' and nt.recipient_id = u_a) = 1,
      'detail','C aceita: conexão criada, N2 para A; aceitar de novo devolve a mesma conexão (idempotente), sem duplicar');
    j := pg_temp.wh_5911_send(u_a, e_a, r_c, gen_random_uuid());
    v_txt := pg_temp.wh_5911_try('insert into public.network_connection (user_low, user_high, request_id) values (''' || least(u_a, u_c) || ''', '''
                                  || greatest(u_a, u_c) || ''', ''' || q_b || ''')');
    res := res || jsonb_build_object('id','A1.2','ok',
      j = '{"status": "ALREADY_CONNECTED"}'::jsonb and v_txt like '%uq_network_connection_pair_active%'
      and pg_temp.wh_5911_snapbase() = s_base,
      'detail','novo envio a quem já está conectado: ALREADY_CONNECTED; segunda conexão ativa do par recusada por índice; envio e aceite não tocam 5422/5423');
    j := pg_temp.wh_5911_call(u_a, 'select public.list_my_connections()::text');
    j2 := pg_temp.wh_5911_call(u_c, 'select public.list_my_connections()::text');
    it1 := pg_temp.wh_5911_sent(u_a, q_c);
    res := res || jsonb_build_object('id','A1.3','ok',
      jsonb_array_length(j -> 'connections') = 1 and j -> 'connections' -> 0 ->> 'counterpart_nickname' = 'Rq c ' || v_sfx
      and (j -> 'connections' -> 0 ->> 'connection_id')::uuid = v_conn
      and jsonb_array_length(j2 -> 'connections') = 1 and j2 -> 'connections' -> 0 ->> 'counterpart_nickname' = 'Rq a ' || v_sfx
      and it1 ->> 'status' = 'ACCEPTED' and (it1 ->> 'connection_id')::uuid = v_conn,
      'detail','os dois veem a conexão (apelido do outro e a carta em comum); a enviada mostra ACCEPTED com a conexão');

    -- N. Central mínima --------------------------------------------------------------------------------------
    j := pg_temp.wh_5911_notes(u_b);
    j2 := pg_temp.wh_5911_notes(u_a);
    res := res || jsonb_build_object('id','N1.1','ok',
      (j ->> 'unread')::integer = 1 and jsonb_array_length(j -> 'items') = 1
      and j -> 'items' -> 0 ->> 'kind' = 'REQUEST_RECEIVED' and (j -> 'items' -> 0 ->> 'actionable')::boolean
      and (j -> 'items' -> 0 ->> 'request_id')::uuid = q_b and j -> 'items' -> 0 ->> 'counterpart_nickname' = 'Rq a ' || v_sfx
      and j -> 'items' -> 0 -> 'card' ->> 'card_name' = 'RQ X',
      'detail','N1: B tem 1 não lida, acionável, com o apelido de A e a carta em comum; sem duplicar pelo reenvio idempotente');
    res := res || jsonb_build_object('id','N1.2','ok',
      (j2 ->> 'unread')::integer = 1
      and exists (select 1 from jsonb_array_elements(j2 -> 'items') x
                   where x ->> 'kind' = 'REQUEST_ACCEPTED' and (x ->> 'connection_id')::uuid = v_conn and (x ->> 'actionable')::boolean)
      and not exists (select 1 from jsonb_array_elements(j2 -> 'items') x where x ->> 'kind' = 'REQUEST_RECEIVED'),
      'detail','N2: A tem 1 não lida (aceite de C) com acesso à conexão; nenhuma N1 para quem envia');

    -- R. Recusa silenciosa -------------------------------------------------------------------------------------
    it1 := pg_temp.wh_5911_sent(u_a, q_b);
    n := (select count(*) from public.network_connection_request q where q.requester_id = u_a and public.network_request_status(q, u_a) = 'AWAITING');
    j := pg_temp.wh_5911_call(u_b, 'select public.refuse_my_connection_request(''' || q_b || ''')::text');
    j2 := pg_temp.wh_5911_call(u_b, 'select public.refuse_my_connection_request(''' || q_b || ''')::text');
    it2 := pg_temp.wh_5911_sent(u_a, q_b);
    res := res || jsonb_build_object('id','R1.1','ok',
      j = '{"status": "REFUSED"}'::jsonb and j2 = j and it1 is not null and it1 = it2 and it2 ->> 'status' = 'AWAITING'
      and (it2 ->> 'can_cancel')::boolean and position('responded' in it2::text) = 0
      and (select count(*) from public.network_connection_request q where q.requester_id = u_a and public.network_request_status(q, u_a) = 'AWAITING') = n,
      'detail','B recusa (idempotente): para A, o item é IDÊNTICO ao de antes (AWAITING), sem data de resposta, e a contagem de pendentes não muda');
    j := pg_temp.wh_5911_accept(u_b, q_b);
    it2 := pg_temp.wh_5911_received(u_b, q_b);
    j2 := pg_temp.wh_5911_send(u_a, e_a, r_b, gen_random_uuid());
    j3 := pg_temp.wh_5911_notes(u_b);
    res := res || jsonb_build_object('id','R1.2','ok',
      j = '{"status": "NOT_PENDING"}'::jsonb and it2 ->> 'status' = 'REFUSED' and not (it2 ->> 'can_accept')::boolean
      and j2 = '{"status": "ALREADY_PENDING"}'::jsonb and (j3 ->> 'unread')::integer = 0
      and not exists (select 1 from public.network_notification nt where nt.request_id = q_b and nt.kind <> 'REQUEST_RECEIVED'),
      'detail','para B a recusa vale na hora (não aceita mais, N1 deixa de contar); para A, reenviar dá ALREADY_PENDING como antes; nenhuma notificação de recusa');

    -- E. Expiração --------------------------------------------------------------------------------------------
    q_z1 := pg_temp.wh_5911_row(u_a, z[1], e_a, vx, v_pt, 'PENDING', interval '15 days');
    insert into public.network_notification (recipient_id, kind, request_id) values (z[1], 'REQUEST_RECEIVED', q_z1);
    j := pg_temp.wh_5911_accept(z[1], q_z1);
    perform pg_temp.wh_5911_shift(q_b, 15);
    it1 := pg_temp.wh_5911_sent(u_a, q_b);
    it2 := pg_temp.wh_5911_sent(u_a, q_z1);
    res := res || jsonb_build_object('id','E1.1','ok',
      j = '{"status": "NOT_PENDING"}'::jsonb
      and not exists (select 1 from public.network_connection n0 where n0.request_id = q_z1)
      and it1 ->> 'status' = 'NO_RESPONSE' and it2 ->> 'status' = 'NO_RESPONSE'
      and (it1 - 'request_id' - 'created_at' - 'expires_at' - 'counterpart_nickname' - 'card')
          = (it2 - 'request_id' - 'created_at' - 'expires_at' - 'counterpart_nickname' - 'card'),
      'detail','vencida: aceite recusado (NOT_PENDING), nenhuma conexão; recusada e não respondida aparecem iguais (NO_RESPONSE) depois do 14º dia');
    res := res || jsonb_build_object('id','E1.2','ok',
      public.network_request_status((select q from public.network_connection_request q where q.id = q_z1), u_a) = 'NO_RESPONSE'
      and public.network_request_status((select q from public.network_connection_request q where q.id = q_z1), z[1]) = 'EXPIRED'
      and (select count(*) from public.network_connection_request q
            where q.requester_id = u_a and public.network_request_status(q, u_a) = 'AWAITING') = 0,
      'detail','validade calculada pelo prazo: sem tarefa agendada; vencidas fora da contagem de pendentes');

    -- C. Espera de 30 dias após o fim visível ------------------------------------------------------------------
    select q.created_at into v_at from public.network_connection_request q where q.id = q_b;
    j := pg_temp.wh_5911_send(u_a, e_a, r_b, gen_random_uuid());
    perform pg_temp.wh_5911_shift(q_b, 28);
    j2 := pg_temp.wh_5911_send(u_a, e_a, r_b, gen_random_uuid());
    perform pg_temp.wh_5911_shift(q_b, 2);
    j3 := pg_temp.wh_5911_send(u_a, e_a, r_b, gen_random_uuid());
    q_b2 := (j3 ->> 'request_id')::uuid;
    res := res || jsonb_build_object('id','C1.1','ok',
      j ->> 'status' = 'COOLDOWN' and (j ->> 'retry_at')::timestamptz = v_at + interval '44 days'
      and j2 ->> 'status' = 'COOLDOWN' and j3 ->> 'status' = 'SENT' and q_b2 is not null,
      'detail','recusada: novo envio só em criação + 44 dias (15º dia e 43º dia: COOLDOWN; 45º dia: enviada); data independe do instante da recusa');
    select q.created_at into v_at from public.network_connection_request q where q.id = q_b2;
    perform pg_temp.wh_5911_shift(q_b2, 15);
    j := pg_temp.wh_5911_send(u_a, e_a, r_b, gen_random_uuid());
    perform pg_temp.wh_5911_shift(q_b2, 30);
    j2 := pg_temp.wh_5911_send(u_a, e_a, r_b, gen_random_uuid());
    q_b3 := (j2 ->> 'request_id')::uuid;
    res := res || jsonb_build_object('id','C1.2','ok',
      j ->> 'status' = 'COOLDOWN' and (j ->> 'retry_at')::timestamptz = v_at - interval '15 days' + interval '44 days'
      and j2 ->> 'status' = 'SENT',
      'detail','sem resposta (expirada): a mesma regra — COOLDOWN até criação + 44 dias, depois enviada');

    -- X. Cancelamento ------------------------------------------------------------------------------------------
    j := pg_temp.wh_5911_call(u_a, 'select public.cancel_my_connection_request(''' || q_b3 || ''')::text');
    j2 := pg_temp.wh_5911_call(u_a, 'select public.cancel_my_connection_request(''' || q_b3 || ''')::text');
    it1 := pg_temp.wh_5911_received(u_b, q_b3);
    j3 := pg_temp.wh_5911_send(u_a, e_a, r_b, gen_random_uuid());
    res := res || jsonb_build_object('id','X1.1','ok',
      j = '{"status": "CANCELLED"}'::jsonb and j2 = j and it1 is null and j3 ->> 'status' = 'COOLDOWN'
      and pg_temp.wh_5911_sent(u_a, q_b3) ->> 'status' = 'CANCELLED'
      and not exists (select 1 from jsonb_array_elements(pg_temp.wh_5911_notes(u_b) -> 'items') x where (x ->> 'request_id')::uuid = q_b3),
      'detail','A cancela (idempotente): some das Recebidas e da Central de B; reenvio segue a mesma espera (não permite inferir recusa)');
    v_at := clock_timestamp() - interval '44 days' + interval '1 second';
    update public.network_connection_request q set created_at = v_at, expires_at = v_at + interval '14 days', closed_at = v_at where q.id = q_b3;
    j2 := pg_temp.wh_5911_send(u_a, e_a, r_b, gen_random_uuid());
    v_at := clock_timestamp() - interval '44 days';
    update public.network_connection_request q set created_at = v_at, expires_at = v_at + interval '14 days', closed_at = v_at where q.id = q_b3;
    j := pg_temp.wh_5911_send(u_a, e_a, r_b, gen_random_uuid());
    q_b4 := (j ->> 'request_id')::uuid;
    res := res || jsonb_build_object('id','C1.3','ok',
      j2 ->> 'status' = 'COOLDOWN' and (j2 ->> 'retry_at')::timestamptz > clock_timestamp() - interval '1 second'
      and j ->> 'status' = 'SENT' and q_b4 is not null,
      'detail','limite exato: 1 s antes de criação + 44 dias, COOLDOWN; no instante (criação + 44 dias), enviada');

    -- W/P/V. Revalidação depois do envio --------------------------------------------------------------------------
    delete from public.network_consent c where c.user_id = u_a and c.purpose = 'WISHLIST_MATCHING';
    it1 := pg_temp.wh_5911_received(u_b, q_b4);
    insert into public.network_consent (user_id, purpose, version) values (u_a, 'WISHLIST_MATCHING', 'H5911');
    res := res || jsonb_build_object('id','W1.1','ok',
      j ->> 'status' = 'SENT' and it1 ->> 'status' = 'PENDING' and (it1 ->> 'can_accept')::boolean,
      'detail','A revoga WISHLIST_MATCHING depois de enviar: a solicitação legítima continua pendente para B');
    it1 := pg_temp.wh_5911_received(u_b, q_b4);
    update public.collector_location l set municipality_code = m_b where l.user_id = u_a;
    it2 := pg_temp.wh_5911_received(u_b, q_b4);
    update public.collector_location l set municipality_code = m_a where l.user_id = u_a;
    res := res || jsonb_build_object('id','G2.1','ok',
      it1 ->> 'proximity_band' = 'SAME_CITY' and it1 -> 'area' = '{"level": "WITHIN_REACH"}'::jsonb
      and it2 ->> 'status' = 'PENDING' and it2 -> 'proximity_band' = 'null'::jsonb and it2 -> 'area' = '{"level": "WITHIN_REACH"}'::jsonb,
      'detail','faixa antes do aceite: com k >= 5 elegíveis no município do solicitante, SAME_CITY; com o solicitante num município de 1 elegível, sem faixa (D-26); nunca município');
    update public.network_participation p set status = 'PAUSED', paused_at = now() where p.user_id = u_a;
    it1 := pg_temp.wh_5911_received(u_b, q_b4);
    j3 := pg_temp.wh_5911_notes(u_b);
    j2 := pg_temp.wh_5911_accept(u_b, q_b4);
    update public.network_participation p set status = 'ACTIVE', paused_at = null where p.user_id = u_a;
    it2 := pg_temp.wh_5911_received(u_b, q_b4);
    res := res || jsonb_build_object('id','P1.1','ok',
      it1 is null and j2 = '{"status": "NOT_PENDING"}'::jsonb and it2 ->> 'status' = 'PENDING'
      and (select q.status from public.network_connection_request q where q.id = q_b4) = 'PENDING'
      and not exists (select 1 from jsonb_array_elements(j3 -> 'items') x where (x ->> 'request_id')::uuid = q_b4),
      'detail','solicitante pausado: a enviada fica oculta e congelada para B (não aceitável, fora da Central); ao retomar, volta (D-14)');
    perform pg_temp.wh_5911_protect(u_b, vx);
    j := pg_temp.wh_5911_accept(u_b, q_b4);
    it1 := pg_temp.wh_5911_sent(u_a, q_b4);
    it2 := pg_temp.wh_5911_received(u_b, q_b4);
    res := res || jsonb_build_object('id','V1.1','ok',
      j = '{"status": "UNAVAILABLE"}'::jsonb and it1 ->> 'status' = 'UNAVAILABLE' and it1 -> 'counterpart_nickname' = 'null'::jsonb
      and it2 is null and not exists (select 1 from public.network_connection n0 where n0.request_id = q_b4),
      'detail','exemplar de B deixou de estar disponível: aceite recusado e a solicitação termina como Não disponível, sem conexão');
    j := pg_temp.wh_5911_send(u_a, e_a, r_d, gen_random_uuid());
    q_d := (j ->> 'request_id')::uuid;
    update public.network_participation p set status = 'PAUSED', paused_at = now() where p.user_id = u_d;
    j2 := pg_temp.wh_5911_accept(u_d, q_d);
    update public.network_participation p set status = 'ACTIVE', paused_at = null where p.user_id = u_d;
    res := res || jsonb_build_object('id','P1.2','ok',
      j ->> 'status' = 'SENT' and j2 ->> 'status' = 'ACCEPTED',
      'detail','destinatário pausado continua podendo responder uma pendente recebida (D-14)');
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_a, vx, v_en) returning id into e_a2;
    q_z2 := pg_temp.wh_5911_row(u_a, z[2], e_a2, vx, v_pt, 'PENDING', interval '1 hour');
    delete from public.card_wishlist_entry w where w.id = e_a2;
    res := res || jsonb_build_object('id','W1.2','ok',
      public.network_request_status((select q from public.network_connection_request q where q.id = q_z2), u_a) = 'CANCELLED'
      and public.network_request_status((select q from public.network_connection_request q where q.id = q_z2), z[2]) is null
      and pg_temp.wh_5911_accept(z[2], q_z2) = '{"status": "NOT_PENDING"}'::jsonb,
      'detail','A tira a carta da Lista de desejos: a solicitação vira Cancelada para A e some para o destinatário');

    -- D. Descoberta fechada × histórico privado (CI03A-D04) ------------------------------------------------------
    n := (select count(*) from public.network_connection_request);
    j := pg_temp.wh_5911_call(u_a, 'select public.send_my_connection_request(''' || e_a || ''', ''' || r_f || ''', gen_random_uuid())::text');
    j2 := pg_temp.wh_5911_call(u_d, 'select public.accept_my_connection_request(''' || q_d || ''')::text');
    j3 := pg_temp.wh_5911_call(u_a, 'select public.list_my_connection_requests(''SENT'', 50, 0)::text');
    res := res || jsonb_build_object('id','D1.1','ok',
      j = '{"status": "DISCOVERY_CLOSED"}'::jsonb and j2 = j and (select count(*) from public.network_connection_request) = n
      and j3 ->> 'status' = 'OK' and jsonb_array_length(j3 -> 'requests') >= 3 and not (j3 ->> 'discovery_open')::boolean,
      'detail','com a descoberta fechada: envio e aceite públicos devolvem DISCOVERY_CLOSED (nada criado); o histórico próprio continua legível');
    res := res || jsonb_build_object('id','D1.2','ok',
      (pg_temp.wh_5911_call(u_b, 'select public.list_my_connection_requests(''RECEIVED'', 50, 0)::text') ->> 'status') = 'OK'
      and (pg_temp.wh_5911_notes(u_a) ->> 'status') = 'OK'
      and (pg_temp.wh_5911_call(u_a, 'select public.list_my_connections()::text') ->> 'status') = 'OK',
      'detail','recebidas, conexões e Central legíveis com a descoberta fechada (recusar e cancelar também: R1.1 e X1.1)');

    -- L. Limites D-10 ---------------------------------------------------------------------------------------------
    update public.network_connection_request q
       set created_at = q.created_at - interval '20 days', expires_at = q.expires_at - interval '20 days',
           responded_at = q.responded_at - interval '20 days', closed_at = q.closed_at - interval '20 days'
     where q.requester_id = u_a;
    delete from public.network_opportunity_query q where q.viewer_id = u_a;
    insert into public.network_opportunity_query (viewer_id, card_variant_id, queried_at)
    select u_a, vx, clock_timestamp() - interval '10 minutes' from generate_series(1, 100);
    update public.network_participation p set activated_at = clock_timestamp() - interval '1 day' where p.user_id = u_a;
    for i in 3..7 loop perform pg_temp.wh_5911_row(u_a, z[i], e_a, vx, v_pt, 'CANCELLED', interval '1 hour'); end loop;
    j := pg_temp.wh_5911_send(u_a, e_a, r_f, gen_random_uuid());
    update public.network_participation p set activated_at = clock_timestamp() - interval '30 days' where p.user_id = u_a;
    j2 := pg_temp.wh_5911_send(u_a, e_a, r_f, gen_random_uuid());
    q_f := (j2 ->> 'request_id')::uuid;
    res := res || jsonb_build_object('id','L1.1','ok',
      j = '{"status": "DAILY_LIMIT"}'::jsonb and j2 ->> 'status' = 'SENT',
      'detail','nos primeiros 7 dias de participação ativa: 5 envios em 24 h esgotam (6º recusado); depois, o 6º passa');
    res := res || jsonb_build_object('id','L1.4','ok',
      (select count(*) from public.network_opportunity_query q where q.viewer_id = u_a) = 100
      and j2 ->> 'status' = 'SENT'
      and (pg_temp.wh_5911_search(u_a, e_a) ->> 'status') = 'DAILY_LIMIT',
      'detail','D-10 × D-27 independentes: com as 100 consultas de D-27 esgotadas o envio passa, não consome consulta, e a consulta continua em DAILY_LIMIT');
    for i in 8..11 loop perform pg_temp.wh_5911_row(u_a, z[i], e_a, vx, v_pt, 'CANCELLED', interval '1 hour'); end loop;
    j := pg_temp.wh_5911_send(u_a, e_a, r_g, gen_random_uuid());
    res := res || jsonb_build_object('id','L1.2','ok',
      j = '{"status": "DAILY_LIMIT"}'::jsonb
      and (select count(*) from public.network_connection_request q where q.requester_id = u_a and q.created_at > clock_timestamp() - interval '24 hours') = 10,
      'detail','10 envios em 24 h móveis (inclusive cancelados): o 11º recusado, nada criado');
    delete from public.network_connection_request q where q.requester_id = u_a and q.recipient_id = any (z[3:11]);
    perform pg_temp.wh_5911_shift(q_f, 2);
    for i in 12..30 loop perform pg_temp.wh_5911_row(u_a, z[i], e_a, vx, v_pt, 'PENDING', interval '2 days'); end loop;
    j := pg_temp.wh_5911_send(u_a, e_a, r_g, gen_random_uuid());
    res := res || jsonb_build_object('id','L1.3','ok',
      j = '{"status": "PENDING_LIMIT"}'::jsonb
      and (select count(*) from public.network_connection_request q where q.requester_id = u_a
             and public.network_request_status(q, u_a) = 'AWAITING') = 20,
      'detail','20 aguardando resposta: a 21ª recusada (PENDING_LIMIT), independente do teto diário');

    j := pg_temp.wh_5911_call(u_f, 'select public.accept_my_connection_request(''' || q_f || ''')::text');
    res := res || jsonb_build_object('id','D1.3','ok',
      j = '{"status": "DISCOVERY_CLOSED"}'::jsonb
      and (select q.status from public.network_connection_request q where q.id = q_f) = 'PENDING'
      and not exists (select 1 from public.network_connection n0 where n0.request_id = q_f)
      and not exists (select 1 from public.network_notification nt where nt.request_id = q_f and nt.kind = 'REQUEST_ACCEPTED'),
      'detail','Rede fechada: o destinatário não aceita uma pendente válida pela pública (DISCOVERY_CLOSED); nada muda');

    -- I. Isolamento -------------------------------------------------------------------------------------------------
    j := pg_temp.wh_5911_call(u_e, 'select public.list_my_connection_requests(''SENT'', 50, 0)::text');
    j2 := pg_temp.wh_5911_call(u_e, 'select public.list_my_connection_requests(''RECEIVED'', 50, 0)::text');
    j3 := pg_temp.wh_5911_notes(u_e);
    res := res || jsonb_build_object('id','I1.1','ok',
      j -> 'requests' = '[]'::jsonb and j2 -> 'requests' = '[]'::jsonb and j3 -> 'items' = '[]'::jsonb and (j3 ->> 'unread')::integer = 0
      and (pg_temp.wh_5911_call(u_e, 'select public.list_my_connections()::text') -> 'connections') = '[]'::jsonb,
      'detail','participante alheio (E): listas, conexões e Central vazias');
    v_txt := (pg_temp.wh_5911_call(u_e, 'select public.refuse_my_connection_request(''' || q_f || ''')::text') ->> 'status')
      || ';' || (pg_temp.wh_5911_call(u_e, 'select public.cancel_my_connection_request(''' || q_f || ''')::text') ->> 'status')
      || ';' || (pg_temp.wh_5911_accept(u_e, q_f) ->> 'status')
      || ';' || (pg_temp.wh_5911_call(u_e, 'select public.mark_my_network_notifications_read(array(select gen_random_uuid())::uuid[])::text') ->> 'updated');
    n := (select count(*) from public.network_notification nt where nt.read_at is not null);
    j := pg_temp.wh_5911_call(u_e, 'select public.mark_my_network_notifications_read(array[''' ||
           (select string_agg(nt.id::text, ''',''') from public.network_notification nt) || ''']::uuid[])::text');
    res := res || jsonb_build_object('id','I1.2','ok',
      v_txt = 'NOT_FOUND;NOT_FOUND;NOT_FOUND;0' and (j ->> 'updated')::integer = 0
      and (select count(*) from public.network_notification nt where nt.read_at is not null) = n
      and (select string_agg(coalesce(q.status, ''), ',') from public.network_connection_request q where q.id = q_f) = 'PENDING',
      'detail','E não recusa, não cancela, não aceita e não marca como lidas as solicitações e notificações dos outros');
    v_txt := (pg_temp.wh_5911_call(u_e, 'select count(*)::text from public.network_connection') ->> 'error')
      || ';' || (pg_temp.wh_5911_call(u_e, 'select count(*)::text from public.network_notification') ->> 'error')
      || ';' || (pg_temp.wh_5911_call(u_e, 'select public.network_request_send_core(''' || u_e || ''', gen_random_uuid(), gen_random_uuid(), gen_random_uuid())::text') ->> 'error')
      || ';' || (pg_temp.wh_5911_call(u_e, 'select public.network_request_status(null::public.network_connection_request, ''' || u_e || ''')::text') ->> 'error');
    res := res || jsonb_build_object('id','I1.3','ok',
      v_txt like 'permission denied%;permission denied%;permission denied%;permission denied%',
      'detail','authenticated: leitura direta de conexões e notificações e chamada de núcleos internos — negadas');

    -- N. Leitura e eventos ------------------------------------------------------------------------------------------
    j := pg_temp.wh_5911_notes(u_a);
    j2 := pg_temp.wh_5911_call(u_a, 'select public.mark_my_network_notifications_read()::text');
    j3 := pg_temp.wh_5911_notes(u_a);
    res := res || jsonb_build_object('id','N2.1','ok',
      (j ->> 'unread')::integer = 2 and (j2 ->> 'updated')::integer >= 2 and (j3 ->> 'unread')::integer = 0
      and jsonb_array_length(j3 -> 'items') = jsonb_array_length(j -> 'items')
      and (select count(*) from public.network_connection_request q where q.id in (q_c, q_d) and q.status = 'ACCEPTED') = 2,
      'detail','A: 2 N2 não lidas (C e D); marcar todas zera o contador sem mudar nenhuma solicitação');
    res := res || jsonb_build_object('id','N2.2','ok',
      not exists (select 1 from public.network_notification nt join public.network_connection_request q on q.id = nt.request_id
                   where not ((nt.kind = 'REQUEST_RECEIVED' and nt.recipient_id = q.recipient_id)
                              or (nt.kind = 'REQUEST_ACCEPTED' and nt.recipient_id = q.requester_id and q.status = 'ACCEPTED')))
      and (select count(*) from public.network_notification nt where nt.kind = 'REQUEST_ACCEPTED')
          = (select count(*) from public.network_connection_request q where q.status = 'ACCEPTED' and q.requester_id = u_a)
      and (select count(*) from public.network_notification nt where nt.recipient_id = u_a and nt.kind = 'REQUEST_RECEIVED') = 0,
      'detail','só N1 (ao destinatário, no envio) e N2 (ao solicitante, no aceite): nenhuma notificação de recusa, expiração ou cancelamento');

    -- V2. Aceite exige a carta em comum APRESENTADA (variante, idioma e condição registrados no envio) --------------
    -- G tem X (pt, NM). As solicitações A→G registram (X, pt, NM); são inseridas diretamente porque o alvo é o aceite.
    perform pg_temp.wh_5911_copyc(u_g, vx, v_pt, 'LP');
    update public.trade_availability t set state = 'NOT_NEGOTIABLE'
     where t.physical_card_id in (select pc.id from public.physical_card pc join public.inventory iv on iv.id = pc.inventory_id
                                   where iv.owner_user_id = u_g and pc.card_variant_id = vx and pc.condition_code = 'NM');
    q_g1 := pg_temp.wh_5911_row(u_a, u_g, e_a, vx, v_pt, 'PENDING', interval '1 hour');
    j := pg_temp.wh_5911_accept(u_g, q_g1);
    res := res || jsonb_build_object('id','V2.1','ok',
      j = '{"status": "UNAVAILABLE"}'::jsonb
      and (select q.status from public.network_connection_request q where q.id = q_g1) = 'UNAVAILABLE',
      'detail','apresentada em NM; sobra só LP do mesmo idioma: aceite recusado (UNAVAILABLE)');
    perform pg_temp.wh_5911_copyc(u_g, vx, v_en, 'NM');
    q_g2 := pg_temp.wh_5911_row(u_a, u_g, e_a, vx, v_pt, 'PENDING', interval '1 hour');
    j := pg_temp.wh_5911_accept(u_g, q_g2);
    res := res || jsonb_build_object('id','V2.2','ok',
      j = '{"status": "UNAVAILABLE"}'::jsonb
      and (select q.status from public.network_connection_request q where q.id = q_g2) = 'UNAVAILABLE',
      'detail','apresentada em pt-BR NM; sobram en NM e pt-BR LP: aceite recusado (o desejo sem idioma não amplia a carta apresentada)');
    res := res || jsonb_build_object('id','V2.4','ok',
      not exists (select 1 from public.network_connection n0 where n0.request_id in (q_g1, q_g2))
      and not exists (select 1 from public.network_notification nt where nt.request_id in (q_g1, q_g2))
      and not exists (select 1 from public.network_connection n0 where n0.user_low = least(u_a, u_g) and n0.user_high = greatest(u_a, u_g)),
      'detail','indisponibilidade no aceite: nenhuma conexão, nenhuma N2');
    perform pg_temp.wh_5911_copyc(u_g, vx, v_pt, 'NM');
    q_g3 := pg_temp.wh_5911_row(u_a, u_g, e_a, vx, v_pt, 'PENDING', interval '1 hour');
    j := pg_temp.wh_5911_accept(u_g, q_g3);
    v_conn2 := (j ->> 'connection_id')::uuid;
    res := res || jsonb_build_object('id','V2.3','ok',
      j ->> 'status' = 'ACCEPTED' and v_conn2 is not null
      and exists (select 1 from public.network_connection n0 where n0.id = v_conn2 and n0.request_id = q_g3 and n0.ended_at is null)
      and exists (select 1 from public.network_notification nt where nt.request_id = q_g3 and nt.kind = 'REQUEST_ACCEPTED' and nt.recipient_id = u_a),
      'detail','outro exemplar equivalente (mesma variante, idioma pt-BR e NM, outro physical_card) disponível: aceite permitido, conexão e N2');

    -- RT. Retenção operacional (purga diária) ---------------------------------------------------------------------
    q_o1 := pg_temp.wh_5911_row(u_a, z[31], e_a, vx, v_pt, 'CANCELLED', interval '120 days');
    insert into public.network_notification (recipient_id, kind, request_id) values (z[31], 'REQUEST_RECEIVED', q_o1);
    q_o2 := pg_temp.wh_5911_row(u_a, z[32], e_a, vx, v_pt, 'CANCELLED', interval '60 days');
    update public.network_connection n0 set ended_at = clock_timestamp() - interval '100 days', end_reason = 'LEFT' where n0.request_id = q_d;
    j := public.network_request_purge();
    res := res || jsonb_build_object('id','RT1.1','ok',
      not exists (select 1 from public.network_connection_request q where q.id = q_o1)
      and not exists (select 1 from public.network_notification nt where nt.request_id = q_o1)
      and exists (select 1 from public.network_connection_request q where q.id = q_o2)
      and not exists (select 1 from public.network_connection_request q where q.id = q_d)
      and not exists (select 1 from public.network_connection n0 where n0.request_id = q_d)
      and exists (select 1 from public.network_connection n0 where n0.id = v_conn and n0.ended_at is null)
      and exists (select 1 from public.network_connection_request q where q.id = q_c)
      and (j ->> 'requests_deleted')::integer >= 1 and (j ->> 'accepted_deleted')::integer = 1,
      'detail','purga diária: encerrada há 120 dias sai (com a notificação); há 60 dias fica; aceita com conexão encerrada há 100 dias sai; conexão ativa fica');

    -- P. Dados antes do aceite --------------------------------------------------------------------------------------
    j := pg_temp.wh_5911_call(u_b, 'select public.list_my_connection_requests(''RECEIVED'', 50, 0)::text');
    select string_agg(t.j::text, ' ') into v_txt from pg_temp.wh5911_out t where t.kind = 'call';
    res := res || jsonb_build_object('id','P2.1','ok',
      not exists (select 1 from pg_temp.wh5911_out t, jsonb_array_elements(coalesce(t.j -> 'requests', '[]'::jsonb)) x
                   where (select array_agg(k order by k collate "C") from jsonb_object_keys(x) k)
                         <> array['area', 'can_accept', 'can_cancel', 'can_refuse', 'card', 'connection_id', 'counterpart_nickname',
                                  'created_at', 'expires_at', 'proximity_band', 'request_id', 'status']
                      or (x -> 'proximity_band' <> 'null'::jsonb
                          and x ->> 'proximity_band' not in ('SAME_CITY', 'UP_TO_25', 'UP_TO_50', 'UP_TO_100', 'UP_TO_250', 'OVER_250'))
                      or (select array_agg(k order by k collate "C") from jsonb_object_keys(x -> 'card') k)
                         <> array['card_name', 'card_set_code', 'card_set_name', 'card_variant_id', 'collector_number',
                                  'collector_total', 'condition_code', 'image_path_en', 'image_path_pt', 'language_code', 'variant_label']
                      or (x -> 'area' <> 'null'::jsonb and x -> 'area' <> '{"level": "WITHIN_REACH"}'::jsonb))
      and not exists (select 1 from pg_temp.wh5911_out t, jsonb_array_elements(coalesce(t.j -> 'items', '[]'::jsonb)) x
                       where (select array_agg(k order by k collate "C") from jsonb_object_keys(x) k)
                             <> array['actionable', 'card', 'connection_id', 'counterpart_nickname', 'created_at', 'kind',
                                      'notification_id', 'read', 'request_id']),
      'detail','Recebidas/Enviadas e Central: só as chaves aprovadas; área só "dentro do alcance"; carta em comum com 11 campos de catálogo');
    res := res || jsonb_build_object('id','P2.2','ok',
      not exists (select 1 from unnest(v_all) s(id) where position(s.id::text in v_txt) > 0)
      and position('@example.invalid' in v_txt) = 0 and position('wh911' in v_txt) = 0
      and position('Rqbairro' in v_txt) = 0 and position('01001000' in v_txt) = 0 and position('responded' in v_txt) = 0
      and position('entry_id' in v_txt) = 0 and position('"ref"' in v_txt) = 0
      and position((select to_jsonb(m.name::text)::text from public.geo_br_municipality m where m.code = m_a) in v_txt) = 0
      and position('municipality' in v_txt) = 0 and position('distance' in v_txt) = 0,
      'detail','nenhuma saída tem id de usuário, e-mail, usuário, bairro, CEP, município, distância, data de resposta, entrada de desejo ou ref');

    execute 'reset role';
    raise exception 'MS911' using errcode = 'P0001';
  exception when others then
    if sqlerrm <> 'MS911' then
      res := res || jsonb_build_object('id','X.1','ok', false, 'detail','erro inesperado: ' || sqlstate || ' ' || sqlerrm);
    end if;
  end;

  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);

  -- G. Fundação da CI-04a intacta ---------------------------------------------------------------------------------
  res := res || jsonb_build_object('id','G1.1','ok',
    (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
      where s.nspname = 'public' and (p.proname, md5(p.prosrc)) in (
        ('network_reach_rank', '5bfd71121cc11aa8b6ff50f75c81a595'), ('network_band_rank', 'a5e1178c6bcfa8e32271495f161c5e08'),
        ('network_pair_in_reach', '5510a0bb5163a9fff1aa27d3b3970870'), ('network_opportunity_blocked', '1c0b95fc17b9b3f6469e454482cb4a49'),
        ('network_eligible_participants', 'e7aa8db3fb1ced70d5e19cd6a1d1d5a0'), ('network_opportunity_core', '54c8bbf63a54356687ecb6ef382ee1e3'),
        ('network_opportunity_hide_core', '5c45c9a093177070c360ad36e02090b2'), ('network_opportunity_unhide_core', '751d4b1ec710ac04bd1f57d34cdbb134'),
        ('network_opportunity_hidden_core', '8fc7e73513d5ab528986e77303899c9e'), ('get_my_wishlist_opportunities', '0129b60bcd8dc1111ca321344e6dd119'),
        ('hide_my_wishlist_opportunity', 'cd6643fdad5e9eeb6c01ff4c262c1cea'), ('unhide_my_wishlist_opportunity', '79ff0deffb75988ef677253531a9ed42'),
        ('list_my_hidden_wishlist_opportunities', '693e57d984c37564f168077d515d17a9'),
        ('network_trade_record', '6fb81d95b22424d8631b1029ac07a748'), ('network_trade_cards_core', 'f8e708fbae040863bd5417bba278dd14'),
        ('search_my_wishlist_trade', '574810035599defb994fecbb45450f5f'), ('hide_my_wishlist_trade', '1fc606457df48d861184999d4c1a3b53'),
        ('list_my_trade_cards', '5d7fa2bca27c4f8468c743b3c31f6cdf'))) = 18,
    'detail','18 corpos da 5422 e da 5423 = homologados');

  select array[(select count(*) from auth.users), (select count(*) from public.physical_card),
               (select count(*) from public.trade_availability), (select count(*) from public.network_participation),
               (select count(*) from public.network_consent), (select count(*) from public.network_consent_document),
               (select count(*) from public.collector_location), (select count(*) from public.card_wishlist_entry),
               (select count(*) from public.expansion), (select count(*) from public.card_set),
               (select count(*) from public.card), (select count(*) from public.card_variant),
               (select count(*) from public.network_opportunity_query), (select count(*) from public.network_opportunity_reveal),
               (select count(*) from public.network_opportunity_hidden), (select count(*) from public.network_opportunity_view),
               (select count(*) from public.network_trade_match), (select count(*) from public.network_connection_request),
               (select count(*) from public.network_connection), (select count(*) from public.network_notification)]
    into e_counts;
  res := res || jsonb_build_object('id','99.1','ok', b_counts = e_counts and current_user = session_user,
    'detail','resíduo zero (20 contagens) e papel restaurado');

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
  select seq, check_id, status, detail from pg_temp.wh_5911_validate();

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
  v_ok := coalesce(v_total = 50 and v_passes = 50 and v_gate = 'PASS' and v_trap and v_ms <= 60000, false);
  raise exception using
    errcode = case when v_ok then 'C3ROK' else 'C3RNO' end,
    message = 'MS_C3R ' || case when v_ok then 'APROVADO ' else 'REPROVADO ' end || jsonb_build_object(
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
