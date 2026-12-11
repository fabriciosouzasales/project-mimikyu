/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5913_RUN_ci03c1_harness_rollback_MGMTAPI.sql — validação funcional da 5426 (harness 5913)
Status......: GERADO por build_ci03c1.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI03C1_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5426 implantada.
Canal.......: mesma moldura do 5905/5909–5912: transação implícita única, trava de COMMIT, precheck (5425 e 5426
              presentes, descoberta e conversas fechadas, WISHLIST_MATCHING não publicado, tabelas da 5426 vazias),
              harness integral e sentinela que SEMPRE aborta — SQLSTATE C3KOK (aprovado) ou C3KNO
              (reprovado). O executor registra "STOP: erro no passo 2" — comportamento PREVISTO.
Aprovação...: 29 verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms + SQLSTATE C3KOK.
Fonte.......: 5913 v1.0 sha256 ef393fc50b2ac53106737962007dfac9c27d7a1e4984541a0b2df04d9abb235e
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
     or to_regclass('public.network_message') is null
     or to_regclass('public.network_block') is null
     or to_regprocedure('public.network_block_core(uuid, uuid, uuid)') is null then
    raise exception 'C2 T6: 5425 ou 5426 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or public.network_conversations_open()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta ou conversas abertas, ou WISHLIST_MATCHING publicado — RECUSAR';
  end if;
  if exists (select 1 from public.network_block) or exists (select 1 from public.network_conversation_block) then
    raise exception 'C2 T6: tabelas da 5426 não vazias — RECUSAR';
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

-- @@T8 harness 5913 (texto integral, byte a byte)
/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5913_validate_ci03c1_blocking_HARNESS.sql — validação funcional da 5426 (CI-03c-1, bloqueio)
Versão......: 1.0 (2026-12-12, CI-03c-1-IMPLEMENTATION-01)
Status......: PROPOSTA — NÃO EXECUTADA. Pressupõe a 5426 implantada. Roda SOMENTE dentro da moldura
              5913_RUN_ci03c1_harness_rollback_MGMTAPI.sql (transação única que SEMPRE aborta), pelo executor STD-005,
              com autorização expressa.
Isolamento..: 10 usuários, catálogo (1 coleção, 3 cartas), localizações, participações, consentimentos, documento
              WISHLIST_MATCHING EFÊMERO 'H5913', exemplares, desejos, solicitações, conexões, conversas, mensagens e
              bloqueios EFÊMEROS, num subbloco desfeito no fim (resíduo conferido em 99.1). Nenhum dado real é lido ou
              alterado. Exclusões de conta (K5) só de usuários de fixture, com o inventário removido antes (FK RESTRICT,
              como a P1/5417 e o 5912 v1.2).
Canal.......: bloquear, desbloquear e listar — e todas as leituras — pelas PÚBLICAS, como authenticated (não dependem
              da descoberta). Busca, envio e aceite de solicitações e envio de mensagens pelos núcleos (as públicas
              devolvem DISCOVERY_CLOSED/CONVERSATIONS_CLOSED), na mesma composição homologada (5911/5912).
Pares.......: A–B oportunidades, Buscar troca e solicitação real (A bloqueia B); C–D conexão e conversa (D bloqueia C,
              depois bloqueio mútuo e desbloqueios); E–F solicitação pendente F→E (E bloqueia F), travas e
              idempotência; G–H e I–J exclusão de conta (do bloqueado e de quem bloqueou).
Verificações (29): ver o README do pacote (matriz requisito → verificação).
================================================================
*/

create temp table wh5913_out (kind text not null, j jsonb not null) on commit drop;

create or replace function pg_temp.wh_5913_as(p_user uuid)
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
create or replace function pg_temp.wh_5913_call(p_user uuid, p_sql text)
returns jsonb language plpgsql volatile as $c$
declare v text;
begin
  perform pg_temp.wh_5913_as(p_user);
  begin
    execute p_sql into v;
  exception when others then
    v := jsonb_build_object('error', sqlerrm)::text;
  end;
  execute 'reset role';
  insert into pg_temp.wh5913_out (kind, j) values ('call', coalesce(v, 'null')::jsonb);
  return v::jsonb;
end;
$c$;

create or replace function pg_temp.wh_5913_user(p_id uuid, p_tag text, p_terms text, p_privacy text)
returns void language plpgsql volatile as $u$
begin
  insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at, created_at, updated_at)
  values (p_id, 'authenticated', 'authenticated', 'wh913' || p_tag || '@example.invalid',
          jsonb_strip_nulls(jsonb_build_object('username', 'wh913' || p_tag, 'display_name', 'WH 5913 ' || p_tag,
                             'birth_year', 1988, 'birth_month', 5,
                             'terms_version', p_terms, 'privacy_version', p_privacy)),
          now(), now(), now());
end;
$u$;

create or replace function pg_temp.wh_5913_join(p_id uuid, p_nick text, p_mun integer, p_purposes text[])
returns void language plpgsql volatile as $j$
declare v_fu smallint;
begin
  select m.federative_unit_code into v_fu from public.geo_br_municipality m where m.code = p_mun;
  insert into public.collector_location (user_id, federative_unit_code, municipality_code, neighborhood, postal_code)
  values (p_id, v_fu, p_mun, 'Kbbairro', '01001000');
  insert into public.network_participation (user_id, status, nickname, nickname_key, reach, activated_at)
  values (p_id, 'ACTIVE', p_nick, public.network_nickname_key(p_nick), 'STATE', now() - interval '30 days');
  insert into public.network_consent (user_id, purpose, version)
  select p_id, d.purpose, d.version from public.network_consent_document d
   where d.status = 'PUBLISHED' and d.purpose = any (p_purposes);
end;
$j$;

create or replace function pg_temp.wh_5913_copy(p_owner uuid, p_variant uuid, p_lang uuid)
returns void language plpgsql volatile as $c$
declare v_inv uuid; v_id uuid;
begin
  select i.id into v_inv from public.inventory i where i.owner_user_id = p_owner;
  insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code)
  values (p_variant, p_lang, v_inv, 'NM') returning id into v_id;
  insert into public.trade_availability (physical_card_id, inventory_id, state) values (v_id, v_inv, 'AVAILABLE');
end;
$c$;

-- Busca da CI-04a (5423): núcleo QUERY + registro por entrada — a mesma composição de search_my_wishlist_trade.
create or replace function pg_temp.wh_5913_search(p_viewer uuid, p_entry uuid)
returns jsonb language plpgsql volatile as $s$
declare v jsonb;
begin
  v := public.network_opportunity_core(p_viewer, p_entry, null, 'QUERY');
  perform public.network_trade_record(p_viewer, p_entry, v, 'opportunities', true);
  return v;
end;
$s$;

create or replace function pg_temp.wh_5913_ref(p_viewer uuid, p_variant uuid, p_owner uuid)
returns uuid language sql stable as $r$
  select x.ref from public.network_opportunity_reveal x
   where x.viewer_id = p_viewer and x.card_variant_id = p_variant and x.owner_id = p_owner
$r$;

-- Buscar troca (5423): entradas do próprio interessado com correspondência válida.
create or replace function pg_temp.wh_5913_trade(p_viewer uuid)
returns jsonb language plpgsql volatile as $t$
begin
  return public.network_trade_cards_core(p_viewer, 60, 0);
end;
$t$;

-- Mesma composição de send_my_connection_request / accept_my_connection_request / send_my_message depois das portas.
create or replace function pg_temp.wh_5913_send(p_viewer uuid, p_entry uuid, p_ref uuid, p_key uuid)
returns jsonb language plpgsql volatile as $s$
declare v jsonb;
begin
  v := public.network_request_send_core(p_viewer, p_entry, p_ref, p_key);
  insert into pg_temp.wh5913_out (kind, j) values ('send', v);
  return v;
end;
$s$;

create or replace function pg_temp.wh_5913_accept(p_viewer uuid, p_id uuid)
returns jsonb language plpgsql volatile as $a$
declare v jsonb;
begin
  v := public.network_request_accept_core(p_viewer, p_id);
  insert into pg_temp.wh5913_out (kind, j) values ('accept', v);
  return v;
end;
$a$;

create or replace function pg_temp.wh_5913_msg(p_viewer uuid, p_conn uuid, p_body text)
returns jsonb language plpgsql volatile as $m$
declare v jsonb;
begin
  v := public.network_message_send_core(p_viewer, p_conn, p_body, gen_random_uuid());
  insert into pg_temp.wh5913_out (kind, j) values ('msg', v);
  return v;
end;
$m$;

-- Conexão aceita (5424) entre dois usuários: solicitação ACCEPTED + conexão ativa + N2 ao solicitante. Fixture: o
-- caminho de aceite já foi homologado pelo 5911; aqui o alvo é o bloqueio.
create or replace function pg_temp.wh_5913_conn(p_from uuid, p_to uuid, p_entry uuid, p_variant uuid, p_lang uuid, p_age interval)
returns uuid language plpgsql volatile as $f$
declare v_req uuid; v_conn uuid; v_at timestamptz := clock_timestamp() - p_age;
begin
  insert into public.network_connection_request
    (requester_id, recipient_id, request_key, entry_id, card_variant_id, wish_language_id, copy_language_id, copy_condition,
     status, created_at, expires_at, responded_at, closed_at)
  values (p_from, p_to, gen_random_uuid(), p_entry, p_variant, null, p_lang, 'NM', 'ACCEPTED', v_at, v_at + interval '14 days',
          v_at + p_age / 24, v_at + p_age / 24)
  returning id into v_req;
  insert into public.network_connection (user_low, user_high, request_id, created_at)
  values (least(p_from, p_to), greatest(p_from, p_to), v_req, v_at + p_age / 24)
  returning id into v_conn;
  insert into public.network_notification (recipient_id, kind, request_id) values (p_from, 'REQUEST_ACCEPTED', v_req);
  return v_conn;
end;
$f$;

-- Solicitação pendente inserida diretamente (+ N1 ao destinatário). Fixture para o par sem correspondência real.
create or replace function pg_temp.wh_5913_pending(p_from uuid, p_to uuid, p_entry uuid, p_variant uuid, p_lang uuid)
returns uuid language plpgsql volatile as $f$
declare v_req uuid; v_at timestamptz := clock_timestamp() - interval '1 hour';
begin
  insert into public.network_connection_request
    (requester_id, recipient_id, request_key, entry_id, card_variant_id, wish_language_id, copy_language_id, copy_condition,
     status, created_at, expires_at)
  values (p_from, p_to, gen_random_uuid(), p_entry, p_variant, null, p_lang, 'NM', 'PENDING', v_at, v_at + interval '14 days')
  returning id into v_req;
  insert into public.network_notification (recipient_id, kind, request_id) values (p_to, 'REQUEST_RECEIVED', v_req);
  return v_req;
end;
$f$;

create or replace function pg_temp.wh_5913_block(p_user uuid, p_ctx text, p_ref uuid, p_key uuid)
returns jsonb language plpgsql volatile as $b$
begin
  return pg_temp.wh_5913_call(p_user, 'select public.block_my_collector(''' || p_ctx || ''', ''' || p_ref || ''', '''
                                      || p_key || ''')::text');
end;
$b$;

create or replace function pg_temp.wh_5913_unblock(p_user uuid, p_id uuid)
returns jsonb language plpgsql volatile as $b$
begin
  return pg_temp.wh_5913_call(p_user, 'select public.unblock_my_collector(''' || p_id || ''')::text');
end;
$b$;

create or replace function pg_temp.wh_5913_blocked(p_user uuid)
returns jsonb language plpgsql volatile as $b$
begin
  return pg_temp.wh_5913_call(p_user, 'select public.list_my_blocked_collectors(100, 0)::text');
end;
$b$;

create or replace function pg_temp.wh_5913_msgs(p_user uuid, p_conn uuid)
returns jsonb language plpgsql volatile as $f$
begin
  return pg_temp.wh_5913_call(p_user, 'select public.list_my_messages(''' || p_conn || ''', null, 100)::text');
end;
$f$;

create or replace function pg_temp.wh_5913_convs(p_user uuid)
returns jsonb language plpgsql volatile as $f$
begin
  return pg_temp.wh_5913_call(p_user, 'select public.list_my_conversations(50, 0)::text');
end;
$f$;

create or replace function pg_temp.wh_5913_n3(p_user uuid)
returns jsonb language plpgsql volatile as $f$
begin
  return pg_temp.wh_5913_call(p_user, 'select public.list_my_message_notifications(50)::text');
end;
$f$;

create or replace function pg_temp.wh_5913_n12(p_user uuid)
returns jsonb language plpgsql volatile as $f$
begin
  return pg_temp.wh_5913_call(p_user, 'select public.list_my_network_notifications(50)::text');
end;
$f$;

create or replace function pg_temp.wh_5913_box(p_user uuid, p_box text)
returns jsonb language plpgsql volatile as $f$
begin
  return pg_temp.wh_5913_call(p_user, 'select public.list_my_connection_requests(''' || p_box || ''', 50, 0)::text');
end;
$f$;

create or replace function pg_temp.wh_5913_links(p_user uuid)
returns jsonb language plpgsql volatile as $f$
begin
  return pg_temp.wh_5913_call(p_user, 'select public.list_my_connections(30, 0)::text');
end;
$f$;

-- Elemento de uma lista pública por chave; null se ausente.
create or replace function pg_temp.wh_5913_item(p_list jsonb, p_key text, p_field text, p_id uuid)
returns jsonb language sql immutable as $i$
  select x from jsonb_array_elements(coalesce(p_list -> p_key, '[]'::jsonb)) x where x ->> p_field = p_id::text limit 1
$i$;

-- Trava consultiva (bigint) mantida por ESTA sessão, pela chave textual.
create or replace function pg_temp.wh_5913_holds(p_key text)
returns boolean language sql stable as $h$
  select exists (select 1 from pg_locks l
                  where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted and l.objsubid = 1
                    and l.classid = ((hashtextextended(p_key, 0) >> 32) & 4294967295)::bigint::oid
                    and l.objid = (hashtextextended(p_key, 0) & 4294967295)::bigint::oid)
$h$;

create or replace function pg_temp.wh_5913_validate()
returns table (seq integer, check_id text, status text, detail text)
language plpgsql
as $fn$
#variable_conflict use_column
declare
  v_sfx text := translate(lower(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)), '0123456789', 'ghijklmnop');
  v_terms text; v_privacy text;
  v_game uuid; v_pt uuid; v_rar uuid; v_cat uuid; v_std uuid; v_exp uuid; v_set uuid;
  k1 uuid; k2 uuid; k3 uuid; vx uuid; vy uuid; vz uuid;
  v_r1 integer; v_u1 smallint; m_a integer;
  u_a uuid := gen_random_uuid(); u_b uuid := gen_random_uuid(); u_c uuid := gen_random_uuid();
  u_d uuid := gen_random_uuid(); u_e uuid := gen_random_uuid(); u_f uuid := gen_random_uuid();
  u_g uuid := gen_random_uuid(); u_h uuid := gen_random_uuid(); u_i uuid := gen_random_uuid(); u_j uuid := gen_random_uuid();
  v_all uuid[];
  e_a uuid; e_a2 uuid; e_b uuid; e_c uuid; e_g uuid; e_i uuid;
  r_b uuid; r_ba uuid; r_cz uuid;
  q_ab uuid; q_fe uuid; c_cd uuid; c_cd2 uuid; c_gh uuid; c_ij uuid; x_cd uuid; x_cd2 uuid; x_gh uuid; x_ij uuid;
  b_ab uuid; b_dc uuid; b_cd uuid; b_ef uuid; b_ef2 uuid; b_gh uuid; b_ij uuid;
  k_ab uuid := gen_random_uuid(); k_ef uuid := gen_random_uuid(); k_ef2 uuid := gen_random_uuid();
  v_low uuid; v_high uuid; v_side_d text; v_locks_before boolean; v_locks_after boolean;
  n_msgs integer;
  j jsonb; j2 jsonb; j3 jsonb; j4 jsonb; v_txt text; v_err text;
  b_counts bigint[]; e_counts bigint[];
  res jsonb := '[]'::jsonb; r jsonb; cnt integer := 0; passes integer := 0; v_expected integer := 29;
begin
  -- 0. Estrutura e corpos da 5426 -----------------------------------------------------------------------
  res := res || jsonb_build_object('id','0.1','ok',
    (select count(*) from pg_class c
      where c.oid in (to_regclass('public.network_block'), to_regclass('public.network_conversation_block'))
        and c.relrowsecurity
        and not has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
        and not has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')) = 2
    and not exists (select 1 from pg_policies p where p.schemaname = 'public'
                     and p.tablename in ('network_block', 'network_conversation_block'))
    and (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where s.nspname = 'public' and (p.proname, md5(p.prosrc)) in (
            ('block_my_collector', '66721d4719baf370e07de174c5887683'),
            ('list_my_blocked_collectors', 'ccb0fb010456a4a7c70432dc2eec0640'),
            ('network_block_core', 'e1b2fbe0452e3e380b71af0537e40e92'),
            ('network_block_purge', '0c10f00d4c8ed684fd3520ab3cd04011'),
            ('network_conversation_view', '484451ebc0c27537507430acc414c531'),
            ('network_opportunity_blocked', '64e565b788fe4aab57d914574db6b1bb'),
            ('network_request_status', 'ab60975293b2e030c96b87c4409433e4'),
            ('network_unblock_core', 'df675f4dbf9a2ca819d33d979fb143bc'),
            ('unblock_my_collector', '5a3cda54a9eebb2754f61d349ff20df8'))) = 9
    and (select count(*) from pg_proc q
          where q.oid in (to_regprocedure('public.block_my_collector(text, uuid, uuid)'),
                          to_regprocedure('public.unblock_my_collector(uuid)'),
                          to_regprocedure('public.list_my_blocked_collectors(integer, integer)'))
            and q.prosecdef and q.proconfig = array['search_path=""']
            and has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 3
    and (select count(*) from pg_proc q
          where q.oid in (to_regprocedure('public.network_block_core(uuid, uuid, uuid)'),
                          to_regprocedure('public.network_unblock_core(uuid, uuid)'),
                          to_regprocedure('public.network_block_purge()'),
                          to_regprocedure('public.network_opportunity_blocked(uuid, uuid)'),
                          to_regprocedure('public.network_request_status(public.network_connection_request, uuid)'),
                          to_regprocedure('public.network_conversation_view(uuid, uuid, uuid)'))
            and not q.prosecdef and q.proconfig = array['search_path=""']
            and not has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 6
    and exists (select 1 from cron.job jb where jb.jobname = 'network-blocks-daily-purge' and jb.schedule = '5 4 * * *' and jb.active
                 and jb.command = ' set statement_timeout = ''5min''; select public.network_block_purge(); ')
    and not public.network_discovery_open() and not public.network_conversations_open() and not public.network_connection_suspended(),
    'detail','2 tabelas privadas; 9 corpos = migration (6 novas + 3 substituídas); 3 públicas definer/só authenticated; 6 internas fechadas; retenção agendada; descoberta e conversas fechadas');

  v_txt := (pg_temp.wh_5913_call(null, 'select public.block_my_collector(''CONNECTION'', gen_random_uuid(), gen_random_uuid())::text') ->> 'error')
    || ';' || (pg_temp.wh_5913_call(null, 'select public.unblock_my_collector(gen_random_uuid())::text') ->> 'error')
    || ';' || (pg_temp.wh_5913_call(null, 'select public.list_my_blocked_collectors()::text') ->> 'error');
  v_err := (pg_temp.wh_5913_call(null, 'select count(*)::text from public.network_block') ->> 'error')
    || ';' || (pg_temp.wh_5913_call(gen_random_uuid(), 'select count(*)::text from public.network_conversation_block') ->> 'error');
  res := res || jsonb_build_object('id','0.2','ok',
    v_txt = 'NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED' and v_err like 'permission denied%;permission denied%',
    'detail','sem identidade: as públicas recusam (NOT_AUTHENTICATED); leitura direta dos bloqueios negada');

  select array[(select count(*) from auth.users), (select count(*) from public.inventory), (select count(*) from public.physical_card),
               (select count(*) from public.trade_availability), (select count(*) from public.network_participation),
               (select count(*) from public.network_consent), (select count(*) from public.network_consent_document),
               (select count(*) from public.collector_location), (select count(*) from public.card_wishlist_entry),
               (select count(*) from public.expansion), (select count(*) from public.card_set),
               (select count(*) from public.card), (select count(*) from public.card_variant),
               (select count(*) from public.network_opportunity_query), (select count(*) from public.network_opportunity_reveal),
               (select count(*) from public.network_opportunity_view), (select count(*) from public.network_trade_match),
               (select count(*) from public.network_connection_request), (select count(*) from public.network_connection),
               (select count(*) from public.network_notification), (select count(*) from public.network_conversation),
               (select count(*) from public.network_conversation_member), (select count(*) from public.network_message),
               (select count(*) from public.network_block), (select count(*) from public.network_conversation_block)]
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
    -- Município numa UF sem participantes elegíveis reais (nenhum dado real entra nas buscas).
    select m.immediate_region_code, m.federative_unit_code into v_r1, v_u1
      from public.geo_br_municipality m join public.geo_br_municipality_point pt on pt.municipality_code = m.code
     where m.federative_unit_code not in (select e.federative_unit_code from public.network_eligible_participants() e)
     group by m.immediate_region_code, m.federative_unit_code
     order by m.immediate_region_code limit 1;
    select min(m.code) into m_a from public.geo_br_municipality m
      join public.geo_br_municipality_point pt on pt.municipality_code = m.code where m.immediate_region_code = v_r1;
    res := res || jsonb_build_object('id','F.1','ok',
      v_game is not null and v_pt is not null and v_std is not null and v_cat is not null and v_rar is not null and m_a is not null
      and (select count(*) from public.network_consent_document d
            where d.status = 'PUBLISHED' and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3
      and not exists (select 1 from public.network_consent_document d where d.status = 'PUBLISHED' and d.purpose = 'WISHLIST_MATCHING')
      and not exists (select 1 from public.network_block) and not exists (select 1 from public.network_conversation_block),
      'detail','catálogo, município sem elegíveis reais, 3 documentos da Rede publicados, WISHLIST_MATCHING não publicado, 5426 vazia');
    if v_game is null or m_a is null then
      raise exception 'MS913' using errcode = 'P0001';
    end if;

    insert into public.expansion (game_id, code, name, release_order)
    values (v_game, 'KB_' || upper(v_sfx), 'KB Harness ' || v_sfx,
            (select coalesce(max(x.release_order), 0) + 1000 from public.expansion x where x.game_id = v_game))
    returning id into v_exp;
    insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
    values (v_exp, 'KB' || upper(v_sfx), 'KB Set ' || v_sfx, 'REGULAR', 1, 3, 3) returning id into v_set;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '1', 1, 'KB X', true) returning id into k1;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '2', 2, 'KB Y', true) returning id into k2;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '3', 3, 'KB Z', true) returning id into k3;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k1, v_std, 1, true) returning id into vx;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k2, v_std, 1, true) returning id into vy;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k3, v_std, 1, true) returning id into vz;

    insert into public.network_consent_document (purpose, version, status, content_sha256, published_at)
    values ('WISHLIST_MATCHING', 'H5913', 'PUBLISHED', null, now());
    select d.version into v_terms from public.platform_legal_document d where d.purpose = 'GENERAL_TERMS' and d.status = 'PUBLISHED';
    select d.version into v_privacy from public.platform_legal_document d where d.purpose = 'PRIVACY_POLICY' and d.status = 'PUBLISHED';

    perform pg_temp.wh_5913_user(u_a, 'a_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5913_user(u_b, 'b_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5913_user(u_c, 'c_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5913_user(u_d, 'd_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5913_user(u_e, 'e_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5913_user(u_f, 'f_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5913_user(u_g, 'g_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5913_user(u_h, 'h_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5913_user(u_i, 'i_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5913_user(u_j, 'j_' || v_sfx, v_terms, v_privacy);
    v_all := array[u_a, u_b, u_c, u_d, u_e, u_f, u_g, u_h, u_i, u_j];
    perform pg_temp.wh_5913_join(u_a, 'Kb a ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION','WISHLIST_MATCHING']);
    perform pg_temp.wh_5913_join(u_b, 'Kb b ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION','WISHLIST_MATCHING']);
    perform pg_temp.wh_5913_join(u_c, 'Kb c ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5913_join(u_d, 'Kb d ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5913_join(u_e, 'Kb e ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5913_join(u_f, 'Kb f ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5913_join(u_g, 'Kb g ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5913_join(u_h, 'Kb h ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5913_join(u_i, 'Kb i ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);
    perform pg_temp.wh_5913_join(u_j, 'Kb j ' || v_sfx, m_a, array['TERMS_OF_USE','PRIVACY_POLICY','AGE_DECLARATION']);

    -- X só com B; Y só com A; Z só com C (controle). A quer X e Z; B quer Y.
    perform pg_temp.wh_5913_copy(u_b, vx, v_pt);
    perform pg_temp.wh_5913_copy(u_a, vy, v_pt);
    perform pg_temp.wh_5913_copy(u_c, vz, v_pt);
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_a, vx, null) returning id into e_a;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_a, vz, null) returning id into e_a2;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_b, vy, null) returning id into e_b;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_c, vy, null) returning id into e_c;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_g, vy, null) returning id into e_g;
    insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (u_i, vy, null) returning id into e_i;

    j := pg_temp.wh_5913_search(u_a, e_a);
    j := pg_temp.wh_5913_search(u_a, e_a2);
    j := pg_temp.wh_5913_search(u_b, e_b);
    r_b := pg_temp.wh_5913_ref(u_a, vx, u_b); r_cz := pg_temp.wh_5913_ref(u_a, vz, u_c); r_ba := pg_temp.wh_5913_ref(u_b, vy, u_a);
    if r_b is null or r_cz is null or r_ba is null then
      raise exception 'MS913F fixture: a busca da CI-04a não revelou B (X), C (Z) ou A (Y)' using errcode = 'P0001';
    end if;
    j2 := pg_temp.wh_5913_trade(u_a);
    j3 := pg_temp.wh_5913_trade(u_b);
    j := pg_temp.wh_5913_send(u_a, e_a, r_b, k_ab);
    q_ab := (j ->> 'request_id')::uuid;

    -- C–D: conexão aceita (C solicitou) e conversa com mensagens dos dois.
    c_cd := pg_temp.wh_5913_conn(u_c, u_d, e_c, vy, v_pt, interval '1 day');
    j := pg_temp.wh_5913_msg(u_c, c_cd, 'Kb-msg-c1');
    j := pg_temp.wh_5913_msg(u_d, c_cd, 'Kb-msg-d1');
    j := pg_temp.wh_5913_msg(u_c, c_cd, 'Kb-msg-c2');
    select x.id into x_cd from public.network_conversation x where x.connection_key = c_cd;
    v_low := least(u_c, u_d); v_high := greatest(u_c, u_d);
    v_side_d := case when u_d = v_low then 'LOW' else 'HIGH' end;
    -- E–F: solicitação pendente F→E (E é o destinatário e vai bloquear).
    q_fe := pg_temp.wh_5913_pending(u_f, u_e, null, vx, v_pt);
    -- G–H e I–J: conexões e conversas para a exclusão de conta.
    c_gh := pg_temp.wh_5913_conn(u_g, u_h, e_g, vy, v_pt, interval '1 day');
    j := pg_temp.wh_5913_msg(u_g, c_gh, 'Kb-msg-g1');
    j := pg_temp.wh_5913_msg(u_h, c_gh, 'Kb-msg-h1');
    select x.id into x_gh from public.network_conversation x where x.connection_key = c_gh;
    c_ij := pg_temp.wh_5913_conn(u_i, u_j, e_i, vy, v_pt, interval '1 day');
    j := pg_temp.wh_5913_msg(u_i, c_ij, 'Kb-msg-i1');
    j := pg_temp.wh_5913_msg(u_j, c_ij, 'Kb-msg-j1');
    select x.id into x_ij from public.network_conversation x where x.connection_key = c_ij;

    -- K1. A bloqueia B: oportunidades, Buscar troca e solicitações ---------------------------------------
    res := res || jsonb_build_object('id','K1.1','ok',
      q_ab is not null and pg_temp.wh_5913_item(j2, 'entries', 'entry_id', e_a) is not null
      and pg_temp.wh_5913_item(j2, 'entries', 'entry_id', e_a2) is not null
      and pg_temp.wh_5913_item(j3, 'entries', 'entry_id', e_b) is not null
      and pg_temp.wh_5913_item(pg_temp.wh_5913_box(u_b, 'RECEIVED'), 'requests', 'request_id', q_ab) ->> 'status' = 'PENDING'
      and x_cd is not null and x_gh is not null and x_ij is not null and q_fe is not null,
      'detail','linha de base: A e B se encontram (X/Y) e A tem C (Z); solicitação A→B pendente; conversas C–D, G–H, I–J');
    j := pg_temp.wh_5913_block(u_a, 'REQUEST', q_ab, gen_random_uuid());
    b_ab := (j ->> 'block_id')::uuid;
    j2 := pg_temp.wh_5913_box(u_a, 'SENT');
    j3 := pg_temp.wh_5913_box(u_b, 'RECEIVED');
    res := res || jsonb_build_object('id','K1.2','ok',
      j ->> 'status' = 'BLOCKED' and b_ab is not null
      and (select q.status from public.network_connection_request q where q.id = q_ab) = 'UNAVAILABLE'
      and pg_temp.wh_5913_item(j2, 'requests', 'request_id', q_ab) ->> 'status' = 'UNAVAILABLE'
      and pg_temp.wh_5913_item(j2, 'requests', 'request_id', q_ab) -> 'counterpart_nickname' = 'null'::jsonb
      and pg_temp.wh_5913_item(j3, 'requests', 'request_id', q_ab) is null
      and pg_temp.wh_5913_item(pg_temp.wh_5913_n12(u_b), 'items', 'request_id', q_ab) is null
      and public.network_opportunity_blocked(u_a, u_b) and public.network_opportunity_blocked(u_b, u_a)
      and not public.network_opportunity_blocked(u_a, u_c),
      'detail','A bloqueia B (unilateral): pendente A→B encerrada; A vê "Indisponível" sem apelido; B não vê a solicitação nem a N1; impedimento nos dois sentidos, só deste par');
    j := pg_temp.wh_5913_search(u_a, e_a);
    j2 := pg_temp.wh_5913_search(u_b, e_b);
    j3 := pg_temp.wh_5913_search(u_a, e_a2);
    res := res || jsonb_build_object('id','K1.3','ok',
      j ->> 'status' = 'OK' and position(r_b::text in j::text) = 0 and jsonb_array_length(j -> 'opportunities') = 0
      and j2 ->> 'status' = 'OK' and position(r_ba::text in j2::text) = 0 and jsonb_array_length(j2 -> 'opportunities') = 0
      and position(r_cz::text in j3::text) > 0,
      'detail','oportunidades ocultas nos dois sentidos (A não vê B; B não vê A); o controle (C para A) continua');
    j := pg_temp.wh_5913_trade(u_a);
    j2 := pg_temp.wh_5913_trade(u_b);
    res := res || jsonb_build_object('id','K1.4','ok',
      pg_temp.wh_5913_item(j, 'entries', 'entry_id', e_a) is null and pg_temp.wh_5913_item(j, 'entries', 'entry_id', e_a2) is not null
      and pg_temp.wh_5913_item(j2, 'entries', 'entry_id', e_b) is null,
      'detail','Buscar troca oculto nos dois sentidos; o desejo atendido por C continua');
    j := pg_temp.wh_5913_send(u_a, e_a, r_b, gen_random_uuid());
    j2 := pg_temp.wh_5913_send(u_b, e_b, r_ba, gen_random_uuid());
    j3 := pg_temp.wh_5913_accept(u_b, q_ab);
    res := res || jsonb_build_object('id','K1.5','ok',
      j = '{"status": "UNAVAILABLE"}'::jsonb and j2 = '{"status": "UNAVAILABLE"}'::jsonb and j3 = '{"status": "NOT_PENDING"}'::jsonb
      and not exists (select 1 from public.network_connection n where n.user_low = least(u_a, u_b) and n.user_high = greatest(u_a, u_b)),
      'detail','novos pedidos nos dois sentidos e o aceite da antiga recusados; nenhuma conexão A–B');

    -- K2. D bloqueia C: conexão, conversa, leitura direcional, mensagens e notificações -------------------
    n_msgs := (select count(*) from public.network_message m where m.conversation_id = x_cd);
    j4 := pg_temp.wh_5913_n3(u_d);
    j := pg_temp.wh_5913_block(u_d, 'CONNECTION', c_cd, gen_random_uuid());
    b_dc := (j ->> 'block_id')::uuid;
    res := res || jsonb_build_object('id','K2.1','ok',
      j ->> 'status' = 'BLOCKED' and (pg_temp.wh_5913_item(j4, 'items', 'connection_id', c_cd) ->> 'unread_messages')::integer = 1
      and (select n0.end_reason = 'BLOCKED' and n0.ended_at is not null from public.network_connection n0 where n0.id = c_cd)
      and (select x.closed_at is not null from public.network_conversation x where x.id = x_cd)
      and exists (select 1 from public.network_conversation_block k where k.conversation_id = x_cd and k.blocker_side = v_side_d)
      and (select count(*) from public.network_conversation_block k where k.conversation_id = x_cd) = 1
      and pg_temp.wh_5913_item(pg_temp.wh_5913_n3(u_d), 'items', 'connection_id', c_cd) ->> 'read' = 'true'
      and (pg_temp.wh_5913_links(u_c) -> 'connections') = '[]'::jsonb and (pg_temp.wh_5913_links(u_d) -> 'connections') = '[]'::jsonb,
      'detail','D bloqueia C (quem recebeu a solicitação): conexão encerrada BLOCKED, conversa encerrada e marcada pelo lado de D, N3 de D lida, fora de Conexões');
    j := pg_temp.wh_5913_msgs(u_d, c_cd);
    res := res || jsonb_build_object('id','K2.2','ok',
      j ->> 'status' = 'OK' and j -> 'conversation' ->> 'state' = 'CLOSED' and not (j -> 'conversation' ->> 'can_send')::boolean
      and (j -> 'conversation' ->> 'read_only_until')::timestamptz between clock_timestamp() + interval '29 days' and clock_timestamp() + interval '31 days'
      and jsonb_array_length(j -> 'messages') = 3
      and pg_temp.wh_5913_item(pg_temp.wh_5913_convs(u_d), 'conversations', 'connection_id', c_cd) is not null,
      'detail','quem bloqueou (D) lê o histórico por até 30 dias, só leitura (R1/D2)');
    j := pg_temp.wh_5913_msgs(u_c, c_cd);
    res := res || jsonb_build_object('id','K2.3','ok',
      j = '{"status": "CLOSED"}'::jsonb
      and pg_temp.wh_5913_item(pg_temp.wh_5913_convs(u_c), 'conversations', 'connection_id', c_cd) is null
      and pg_temp.wh_5913_item(pg_temp.wh_5913_n3(u_c), 'items', 'connection_id', c_cd) is null,
      'detail','quem foi bloqueado (C) não lê: CLOSED sem conteúdo, fora da lista e da N3 — estado neutro, sem autor nem motivo');
    j := pg_temp.wh_5913_msg(u_c, c_cd, 'Kb-msg-x1');
    j2 := pg_temp.wh_5913_msg(u_d, c_cd, 'Kb-msg-x2');
    res := res || jsonb_build_object('id','K2.4','ok',
      j = '{"status": "UNAVAILABLE"}'::jsonb and j2 = '{"status": "UNAVAILABLE"}'::jsonb
      and (select count(*) from public.network_message m where m.conversation_id = x_cd) = n_msgs,
      'detail','nenhuma mensagem nova, em nenhum sentido');
    j := public.network_message_purge();
    j2 := pg_temp.wh_5913_n12(u_c);
    res := res || jsonb_build_object('id','K2.5','ok',
      (select count(*) from public.network_message m where m.conversation_id = x_cd) = 3
      and exists (select 1 from public.network_conversation x where x.id = x_cd)
      and not exists (select 1 from jsonb_array_elements(coalesce(j2 -> 'items', '[]'::jsonb)) x where x ->> 'kind' = 'REQUEST_ACCEPTED'),
      'detail','mensagens retidas (nada apagado pelo bloqueio nem pela purga dentro do prazo, D7); N2 "aceita" de C oculta');

    -- K3. Bloqueio mútuo e desbloqueios: nada é restaurado ---------------------------------------------
    j := pg_temp.wh_5913_block(u_c, 'CONNECTION', c_cd, gen_random_uuid());
    b_cd := (j ->> 'block_id')::uuid;
    j2 := pg_temp.wh_5913_msgs(u_d, c_cd);
    j3 := pg_temp.wh_5913_msgs(u_c, c_cd);
    res := res || jsonb_build_object('id','K3.1','ok',
      j ->> 'status' = 'BLOCKED' and b_cd is not null and b_cd <> b_dc
      and (select count(*) from public.network_block b where b.pair_low = v_low and b.pair_high = v_high and b.ended_at is null) = 2
      and (select count(*) from public.network_conversation_block k where k.conversation_id = x_cd) = 2
      and j2 = '{"status": "CLOSED"}'::jsonb and j3 = '{"status": "CLOSED"}'::jsonb,
      'detail','bloqueio mútuo: dois registros independentes; ninguém lê (sem a exceção de quem bloqueou, D6)');
    j := pg_temp.wh_5913_unblock(u_d, b_dc);
    j2 := pg_temp.wh_5913_msg(u_d, c_cd, 'Kb-msg-x3');
    res := res || jsonb_build_object('id','K3.2','ok',
      j = '{"status": "UNBLOCKED"}'::jsonb
      and (select b.ended_at is not null from public.network_block b where b.id = b_dc)
      and (select b.ended_at is null from public.network_block b where b.id = b_cd)
      and public.network_opportunity_blocked(u_c, u_d) and j2 = '{"status": "UNAVAILABLE"}'::jsonb
      and pg_temp.wh_5913_msgs(u_d, c_cd) = '{"status": "CLOSED"}'::jsonb,
      'detail','D desbloqueia: o bloqueio de C continua; interação ainda impedida; ninguém lê');
    j := pg_temp.wh_5913_unblock(u_c, b_cd);
    res := res || jsonb_build_object('id','K3.3','ok',
      j = '{"status": "UNBLOCKED"}'::jsonb and not public.network_opportunity_blocked(u_c, u_d)
      and not exists (select 1 from public.network_block b where b.pair_low = v_low and b.pair_high = v_high and b.ended_at is null)
      and (select count(*) from public.network_block b where b.pair_low = v_low and b.pair_high = v_high) = 2,
      'detail','C também desbloqueia: nenhum bloqueio vigente; os registros desfeitos ficam (retenção de 90 dias)');
    j := pg_temp.wh_5913_msg(u_c, c_cd, 'Kb-msg-x4');
    j2 := pg_temp.wh_5913_n12(u_c);
    j3 := pg_temp.wh_5913_box(u_c, 'SENT');
    res := res || jsonb_build_object('id','K3.4','ok',
      (select n0.end_reason = 'BLOCKED' from public.network_connection n0 where n0.id = c_cd)
      and not exists (select 1 from public.network_connection n0 where n0.user_low = v_low and n0.user_high = v_high and n0.ended_at is null)
      and j = '{"status": "UNAVAILABLE"}'::jsonb
      and pg_temp.wh_5913_msgs(u_c, c_cd) = '{"status": "CLOSED"}'::jsonb
      and pg_temp.wh_5913_msgs(u_d, c_cd) = '{"status": "CLOSED"}'::jsonb
      and not exists (select 1 from jsonb_array_elements(coalesce(j2 -> 'items', '[]'::jsonb)) x where x ->> 'kind' = 'REQUEST_ACCEPTED')
      and not exists (select 1 from jsonb_array_elements(coalesce(j3 -> 'requests', '[]'::jsonb)) x where x ->> 'status' = 'ACCEPTED')
      and (pg_temp.wh_5913_links(u_c) -> 'connections') = '[]'::jsonb,
      'detail','depois dos desbloqueios: conexão continua encerrada, sem envio, histórico não reaparece, N2 e "aceita" antigas não voltam (R2/D3)');
    c_cd2 := pg_temp.wh_5913_conn(u_c, u_d, e_c, vy, v_pt, interval '0');
    j := pg_temp.wh_5913_msg(u_d, c_cd2, 'Kb-msg-new');
    select x.id into x_cd2 from public.network_conversation x where x.connection_key = c_cd2;
    res := res || jsonb_build_object('id','K3.5','ok',
      j ->> 'status' = 'SENT' and x_cd2 is not null and x_cd2 <> x_cd
      and not exists (select 1 from public.network_conversation_block k where k.conversation_id = x_cd2)
      and jsonb_array_length(pg_temp.wh_5913_msgs(u_c, c_cd2) -> 'messages') = 1
      and pg_temp.wh_5913_msgs(u_c, c_cd) = '{"status": "CLOSED"}'::jsonb,
      'detail','reconexão só por nova solicitação e novo aceite: conversa NOVA, independente; a antiga continua fechada');

    -- K4. E bloqueia F: pendente no outro sentido, travas, idempotência ------------------------------------
    v_locks_before := pg_temp.wh_5913_holds('ci03c-block:' || u_e) or pg_temp.wh_5913_holds('ci03b-send:' || u_e)
                      or pg_temp.wh_5913_holds('ci03b-send:' || u_f)
                      or pg_temp.wh_5913_holds('ci03a-pair:' || least(u_e, u_f) || ':' || greatest(u_e, u_f));
    j := pg_temp.wh_5913_block(u_e, 'REQUEST', q_fe, k_ef);
    b_ef := (j ->> 'block_id')::uuid;
    v_locks_after := pg_temp.wh_5913_holds('ci03c-block:' || u_e) and pg_temp.wh_5913_holds('ci03b-send:' || u_e)
                     and pg_temp.wh_5913_holds('ci03b-send:' || u_f)
                     and pg_temp.wh_5913_holds('ci03a-pair:' || least(u_e, u_f) || ':' || greatest(u_e, u_f));
    res := res || jsonb_build_object('id','K4.1','ok',
      j ->> 'status' = 'BLOCKED' and (select q.status from public.network_connection_request q where q.id = q_fe) = 'UNAVAILABLE'
      and pg_temp.wh_5913_item(pg_temp.wh_5913_box(u_e, 'RECEIVED'), 'requests', 'request_id', q_fe) is null
      and pg_temp.wh_5913_item(pg_temp.wh_5913_n12(u_e), 'items', 'request_id', q_fe) is null
      and pg_temp.wh_5913_item(pg_temp.wh_5913_box(u_f, 'SENT'), 'requests', 'request_id', q_fe) ->> 'status' = 'UNAVAILABLE',
      'detail','destinatário bloqueia o solicitante: pendente F→E encerrada; E não vê nem a N1; F vê só "Indisponível"');
    res := res || jsonb_build_object('id','C1.1','ok',
      not v_locks_before and v_locks_after,
      'detail','concorrência: o bloqueio toma as travas do autor, do PAR (a mesma do envio/aceite da 5424) e de ENVIO dos dois (a mesma da 5425)');
    j := pg_temp.wh_5913_block(u_e, 'REQUEST', q_fe, k_ef);
    j2 := pg_temp.wh_5913_block(u_e, 'REQUEST', q_fe, k_ef2);
    j3 := pg_temp.wh_5913_unblock(u_e, b_ef);
    j4 := pg_temp.wh_5913_unblock(u_e, b_ef);
    v_txt := (pg_temp.wh_5913_block(u_e, 'REQUEST', q_fe, k_ef) ->> 'status');
    b_ef2 := (pg_temp.wh_5913_block(u_e, 'REQUEST', q_fe, gen_random_uuid()) ->> 'block_id')::uuid;
    res := res || jsonb_build_object('id','K4.2','ok',
      (j ->> 'block_id')::uuid = b_ef and (j2 ->> 'block_id')::uuid = b_ef
      and j3 = '{"status": "UNBLOCKED"}'::jsonb and j4 = '{"status": "UNBLOCKED"}'::jsonb
      and v_txt = 'STALE_KEY' and b_ef2 is not null and b_ef2 <> b_ef
      and (select count(*) from public.network_block b where b.blocker_id = u_e) = 2
      and (select count(*) from public.network_block b where b.blocker_id = u_e and b.ended_at is null) = 1,
      'detail','idempotência: mesma chave e mesmo sentido devolvem o mesmo bloqueio; desbloquear duas vezes = UNBLOCKED; chave antiga = STALE_KEY; novo bloqueio = registro novo');

    -- K5. Exclusão de conta -------------------------------------------------------------------------------
    j := pg_temp.wh_5913_block(u_g, 'CONNECTION', c_gh, gen_random_uuid());
    b_gh := (j ->> 'block_id')::uuid;
    delete from public.inventory i
    where i.owner_user_id = u_h;
    delete from auth.users u where u.id = u_h;
    j2 := pg_temp.wh_5913_msgs(u_g, c_gh);
    res := res || jsonb_build_object('id','K5.1','ok',
      b_gh is not null and not exists (select 1 from public.network_block b where b.blocker_id = u_g or b.blocked_id = u_h)
      and j2 ->> 'status' = 'OK' and j2 -> 'conversation' ->> 'state' = 'CLOSED' and jsonb_array_length(j2 -> 'messages') = 2
      and (select count(*) from public.network_message m where m.conversation_id = x_gh and m.author_id is null) = 1,
      'detail','conta do bloqueado excluída: o registro do bloqueio sai em cascata; quem bloqueou segue lendo por 30 dias; a autoria do excluído fica anônima');
    j := pg_temp.wh_5913_block(u_i, 'CONNECTION', c_ij, gen_random_uuid());
    b_ij := (j ->> 'block_id')::uuid;
    delete from public.inventory i
    where i.owner_user_id = u_i;
    delete from auth.users u where u.id = u_i;
    j2 := pg_temp.wh_5913_msgs(u_j, c_ij);
    res := res || jsonb_build_object('id','K5.2','ok',
      b_ij is not null and not exists (select 1 from public.network_block b where b.id = b_ij)
      and j2 = '{"status": "CLOSED"}'::jsonb
      and exists (select 1 from public.network_conversation_block k where k.conversation_id = x_ij)
      and (select count(*) from public.network_message m where m.conversation_id = x_ij) = 2,
      'detail','conta de quem bloqueou excluída: o registro sai, mas o bloqueado NÃO volta a ler (marca sem identidade); mensagens retidas');

    -- N. Notificações: nada indevido ------------------------------------------------------------------------
    res := res || jsonb_build_object('id','N1.1','ok',
      pg_temp.wh_5913_item(pg_temp.wh_5913_n12(u_b), 'items', 'request_id', q_ab) is null
      and pg_temp.wh_5913_item(pg_temp.wh_5913_n12(u_e), 'items', 'request_id', q_fe) is null
      and pg_temp.wh_5913_item(pg_temp.wh_5913_n3(u_c), 'items', 'connection_id', c_cd) is null
      and pg_temp.wh_5913_item(pg_temp.wh_5913_n3(u_j), 'items', 'connection_id', c_ij) is null
      and position('BLOCK' in coalesce((select string_agg(t.j::text, ' ') from pg_temp.wh5913_out t
                                         where t.kind = 'call' and (t.j ? 'items')), '')) = 0,
      'detail','N1/N2/N3: nada do par bloqueado aparece para o bloqueado; nenhuma notificação fala em bloqueio');

    -- P. Privacidade e isolamento ---------------------------------------------------------------------------
    j := pg_temp.wh_5913_blocked(u_a);
    j2 := pg_temp.wh_5913_blocked(u_b);
    select string_agg(t.j::text, ' ') into v_txt from pg_temp.wh5913_out t where t.kind = 'call';
    res := res || jsonb_build_object('id','P1.1','ok',
      jsonb_array_length(j -> 'blocked') = 1 and j -> 'blocked' -> 0 ->> 'nickname' = 'Kb b ' || v_sfx
      and (select array_agg(k order by k collate "C") from jsonb_object_keys(j -> 'blocked' -> 0) k) = array['block_id', 'blocked_at', 'nickname']
      and j2 -> 'blocked' = '[]'::jsonb
      and not exists (select 1 from unnest(v_all) s(id) where position(s.id::text in v_txt) > 0)
      and position('@example.invalid' in v_txt) = 0 and position('wh913' in v_txt) = 0
      and position('Kbbairro' in v_txt) = 0 and position('01001000' in v_txt) = 0,
      'detail','lista só dos próprios bloqueios (apelido, data, id opaco); o bloqueado não vê nada; nenhuma saída tem id de usuário, e-mail, bairro ou CEP');
    v_txt := (pg_temp.wh_5913_unblock(u_d, b_ab) ->> 'status')
      || ';' || (pg_temp.wh_5913_unblock(u_b, b_ab) ->> 'status')
      || ';' || (pg_temp.wh_5913_block(u_d, 'REQUEST', q_ab, gen_random_uuid()) ->> 'status')
      || ';' || (pg_temp.wh_5913_block(u_d, 'CONNECTION', gen_random_uuid(), gen_random_uuid()) ->> 'status')
      || ';' || (pg_temp.wh_5913_block(u_d, 'OPPORTUNITY', r_b, gen_random_uuid()) ->> 'status');
    v_err := (pg_temp.wh_5913_call(u_d, 'select public.network_block_core(''' || u_d || ''', ''' || u_a || ''', gen_random_uuid())::text') ->> 'error')
      || ';' || (pg_temp.wh_5913_call(u_d, 'select public.network_unblock_core(''' || u_a || ''', ''' || b_ab || ''')::text') ->> 'error')
      || ';' || (pg_temp.wh_5913_call(u_d, 'select public.network_block_purge()::text') ->> 'error');
    res := res || jsonb_build_object('id','P1.2','ok',
      v_txt = 'NOT_FOUND;NOT_FOUND;NOT_FOUND;NOT_FOUND;NOT_FOUND'
      and v_err like 'permission denied%;permission denied%;permission denied%'
      and (select b.ended_at is null from public.network_block b where b.id = b_ab),
      'detail','isolamento: estranho e bloqueado não desbloqueiam; referências alheias não bloqueiam ninguém; internas negadas');

    -- R. Retenção dos bloqueios ----------------------------------------------------------------------------
    update public.network_block b set created_at = clock_timestamp() - interval '120 days', ended_at = clock_timestamp() - interval '91 days'
     where b.id = b_ef;
    j := public.network_block_purge();
    res := res || jsonb_build_object('id','R1.1','ok',
      (j ->> 'blocks_deleted')::integer >= 1 and not exists (select 1 from public.network_block b where b.id = b_ef)
      and exists (select 1 from public.network_block b where b.id = b_dc) and exists (select 1 from public.network_block b where b.id = b_ab)
      and exists (select 1 from public.network_block b where b.id = b_ef2),
      'detail','desfeito há mais de 90 dias sai; desfeitos recentes e ativos ficam (D4)');

    execute 'reset role';
    raise exception 'MS913' using errcode = 'P0001';
  exception when others then
    if sqlerrm <> 'MS913' then
      res := res || jsonb_build_object('id','X.1','ok', false, 'detail','erro inesperado: ' || sqlstate || ' ' || sqlerrm);
    end if;
  end;

  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);

  -- G. Fundações: corpos não substituídos da 5422–5425 intactos; retenções agendadas ------------------------
  res := res || jsonb_build_object('id','G1.1','ok',
    (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
      where s.nspname = 'public' and (p.proname, md5(p.prosrc)) in (
        ('accept_my_connection_request', '7e54a98b5f1c689e272519ff8217de2f'),
        ('cancel_my_connection_request', 'fef5edf971af4dae6f06ccb453688b3c'),
        ('get_my_wishlist_opportunities', '0129b60bcd8dc1111ca321344e6dd119'),
        ('hide_my_conversation', '6a1d0c104135b065f7a3a62ad1c30884'),
        ('hide_my_wishlist_opportunity', 'cd6643fdad5e9eeb6c01ff4c262c1cea'),
        ('hide_my_wishlist_trade', '1fc606457df48d861184999d4c1a3b53'),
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
        ('network_connection_suspended', '1c0b95fc17b9b3f6469e454482cb4a49'),
        ('network_conversations_open', '1c0b95fc17b9b3f6469e454482cb4a49'),
        ('network_eligible_participants', 'e7aa8db3fb1ced70d5e19cd6a1d1d5a0'),
        ('network_message_purge', '9a870521855655ef6869b6ba4958d772'),
        ('network_message_send_core', 'b1cf623afc7820a7aaa519fbf561d421'),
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
        ('network_trade_cards_core', 'f8e708fbae040863bd5417bba278dd14'),
        ('network_trade_record', '6fb81d95b22424d8631b1029ac07a748'),
        ('refuse_my_connection_request', '5e94ca1930a36083b53b65e6b6518ffc'),
        ('search_my_wishlist_trade', '574810035599defb994fecbb45450f5f'),
        ('send_my_connection_request', 'd07336830c6985404abb7cb544e6ac38'),
        ('send_my_message', '2c9b20cbddb64c894a1b6ab8961e96c1'),
        ('unhide_my_wishlist_opportunity', '79ff0deffb75988ef677253531a9ed42'))) = 42
    and exists (select 1 from cron.job jb where jb.jobname = 'network-requests-daily-purge' and jb.active)
    and exists (select 1 from cron.job jb where jb.jobname = 'network-messages-daily-purge' and jb.active),
    'detail','42 corpos da 5422–5425 não substituídos = homologados; retenções da CI-03a e da CI-03b agendadas');

  select array[(select count(*) from auth.users), (select count(*) from public.inventory), (select count(*) from public.physical_card),
               (select count(*) from public.trade_availability), (select count(*) from public.network_participation),
               (select count(*) from public.network_consent), (select count(*) from public.network_consent_document),
               (select count(*) from public.collector_location), (select count(*) from public.card_wishlist_entry),
               (select count(*) from public.expansion), (select count(*) from public.card_set),
               (select count(*) from public.card), (select count(*) from public.card_variant),
               (select count(*) from public.network_opportunity_query), (select count(*) from public.network_opportunity_reveal),
               (select count(*) from public.network_opportunity_view), (select count(*) from public.network_trade_match),
               (select count(*) from public.network_connection_request), (select count(*) from public.network_connection),
               (select count(*) from public.network_notification), (select count(*) from public.network_conversation),
               (select count(*) from public.network_conversation_member), (select count(*) from public.network_message),
               (select count(*) from public.network_block), (select count(*) from public.network_conversation_block)]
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
  select seq, check_id, status, detail from pg_temp.wh_5913_validate();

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
    errcode = case when v_ok then 'C3KOK' else 'C3KNO' end,
    message = 'MS_C3K ' || case when v_ok then 'APROVADO ' else 'REPROVADO ' end || jsonb_build_object(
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
