/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5915_RUN_ci03c2b_harness_rollback_MGMTAPI.sql — validação funcional da 5428 (harness 5915)
Status......: GERADO por build_ci03c2b.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Só com autorização expressa, pelo
              executor STD-005 (CI03C2B_HARNESS_MANIFEST.txt, passo 2, modo write), DEPOIS da 5428 implantada.
Canal.......: mesma moldura do 5905/5909–5914: transação implícita única, trava de COMMIT, precheck (5427 e 5428
              presentes, descoberta e conversas fechadas, suspensão global desligada, WISHLIST_MATCHING não publicado,
              tabelas da 5428 sem dados), harness integral e sentinela que SEMPRE aborta — SQLSTATE C3EOK (aprovado)
              ou C3ENO (reprovado). O executor registra "STOP: erro no passo 2" — comportamento PREVISTO.
Aprovação...: 45 verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms + SQLSTATE C3EOK.
Fonte.......: 5915 v1.4 sha256 05d5021406ae280524411f9e18f7967946fc8df3d3ecc0bb7832a3752e4cfd82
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
  if to_regclass('public.network_report') is null
     or to_regclass('public.network_decision') is null
     or to_regprocedure('public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)') is null then
    raise exception 'C2 T6: 5427 ou 5428 ausente — RECUSAR';
  end if;
  if public.network_discovery_open()
     or public.network_conversations_open()
     or public.network_connection_suspended()
     or exists (select 1 from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED') then
    raise exception 'C2 T6: descoberta ou conversas abertas, suspensão global ligada ou WISHLIST_MATCHING publicado — RECUSAR';
  end if;
  if exists (select 1 from public.network_reviewer) or exists (select 1 from public.network_decision) or exists (select 1 from public.network_decision_event) or exists (select 1 from public.network_appeal) or exists (select 1 from public.network_return_request) or exists (select 1 from public.network_moderation_notice) or exists (select 1 from public.network_evidence_hold) or exists (select 1 from public.network_sanction_audit) then
    raise exception 'C2 T6: tabelas da 5428 com dados — RECUSAR';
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

-- @@T8 harness 5915 (texto integral, byte a byte)
/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5915_validate_ci03c2b_sanctions_HARNESS.sql — validação funcional da 5428 (CI-03c-2b, sanções e recursos)
Versão......: 1.4 (2026-12-12, CI-03c-2b-HARNESS-5915-HELPER-FIX-01: definição ausente de pg_temp.wh_5915_item incluída; sem mudança de prova)
Status......: PROPOSTA — NÃO EXECUTADA. Pressupõe a 5428 implantada. Roda SOMENTE dentro da moldura
              5915_RUN_ci03c2b_harness_rollback_MGMTAPI.sql (transação única que SEMPRE aborta), pelo executor STD-005,
              com autorização expressa.
Isolamento..: 12 usuários de FIXTURE (um administrador, três moderadores, revisores concedidos pelas públicas),
              participações, conexões, conversas, mensagens, solicitações, bloqueio, denúncias, casos, decisões, recursos,
              pedidos de retorno, avisos, preservações e auditoria EFÊMEROS, num subbloco desfeito no fim (resíduo em 99.1).
              Nenhum dado real é lido ou alterado. Decisões com datas passadas (expiração, prazos, 12 meses, retenção)
              são inseridas diretamente pela fixture — o único caminho para "voltar no tempo"; todas as demais pelas
              PÚBLICAS, como authenticated.
Papéis......: A denunciante; B afetado principal (advertência, cautelar, suspensão, recurso anulado); C afetado por
              suspensão de 30 dias reduzida e por decisões simultâneas; D parceiro de B (bloqueia B) e afetado pela
              cautelar levantada; H encerrado compulsoriamente (depois anulado e reativado por conta própria); T encerrado
              há 13 meses (retorno); Y encerrado há 10 dias (redução); X terceiro (sai voluntariamente);
              M moderador decisor (e denunciado num caso: conflito); N moderador e revisor; R moderador, revisor e
              denunciante de C (parte); K administrador.
Verificações: ver o README do pacote (matriz requisito → verificação).
================================================================
*/

create temp table wh5915_out (kind text not null, j jsonb not null) on commit drop;

create or replace function pg_temp.wh_5915_as(p_user uuid)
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
create or replace function pg_temp.wh_5915_call(p_user uuid, p_sql text)
returns jsonb language plpgsql volatile as $c$
declare v text;
begin
  perform pg_temp.wh_5915_as(p_user);
  begin
    execute p_sql into v;
  exception when others then
    v := jsonb_build_object('error', sqlerrm)::text;
  end;
  execute 'reset role';
  insert into pg_temp.wh5915_out (kind, j) values ('call', coalesce(v, 'null')::jsonb);
  return v::jsonb;
end;
$c$;

-- Execução como o papel da moldura (fixture e provas de imutabilidade): 'OK' ou a mensagem de erro.
create or replace function pg_temp.wh_5915_try(p_sql text)
returns text language plpgsql volatile as $t$
begin
  execute p_sql;
  return 'OK';
exception when others then
  return sqlerrm;
end;
$t$;

create or replace function pg_temp.wh_5915_user(p_id uuid, p_tag text, p_terms text, p_privacy text)
returns void language plpgsql volatile as $u$
begin
  insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at, created_at, updated_at)
  values (p_id, 'authenticated', 'authenticated', 'wh915' || p_tag || '@example.invalid',
          jsonb_strip_nulls(jsonb_build_object('username', 'wh915' || p_tag, 'display_name', 'WH 5915 ' || p_tag,
                             'birth_year', 1988, 'birth_month', 5,
                             'terms_version', p_terms, 'privacy_version', p_privacy)),
          now(), now(), now());
end;
$u$;

create or replace function pg_temp.wh_5915_join(p_id uuid, p_nick text, p_mun integer)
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
create or replace function pg_temp.wh_5915_conn(p_from uuid, p_to uuid, p_variant uuid, p_lang uuid)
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

create or replace function pg_temp.wh_5915_pending(p_from uuid, p_to uuid, p_variant uuid, p_lang uuid)
returns uuid language plpgsql volatile as $f$
declare v_req uuid; v_entry uuid; v_at timestamptz := clock_timestamp() - interval '1 hour';
begin
  insert into public.card_wishlist_entry (user_id, card_variant_id, language_id) values (p_from, p_variant, null)
  returning id into v_entry;
  insert into public.network_connection_request
    (requester_id, recipient_id, request_key, entry_id, card_variant_id, wish_language_id, copy_language_id, copy_condition,
     status, created_at, expires_at)
  values (p_from, p_to, gen_random_uuid(), v_entry, p_variant, null, p_lang, 'NM', 'PENDING', v_at, v_at + interval '14 days')
  returning id into v_req;
  return v_req;
end;
$f$;

-- Mesma composição de send_my_message depois das portas (5425).
create or replace function pg_temp.wh_5915_msg(p_viewer uuid, p_conn uuid, p_body text)
returns uuid language plpgsql volatile as $m$
declare v jsonb;
begin
  v := public.network_message_send_core(p_viewer, p_conn, p_body, gen_random_uuid());
  insert into pg_temp.wh5915_out (kind, j) values ('msg', v);
  return (v ->> 'message_id')::uuid;
end;
$m$;

create or replace function pg_temp.wh_5915_repmsg(p_user uuid, p_conn uuid, p_msg uuid, p_cat text)
returns jsonb language plpgsql volatile as $r$
begin
  return pg_temp.wh_5915_call(p_user, format('select public.report_message(%L, %L, %L, null, %L)::text',
                                             p_conn, p_msg, p_cat, gen_random_uuid()));
end;
$r$;

create or replace function pg_temp.wh_5915_decide2(p_user uuid, p_case uuid, p_kind text, p_cat text, p_rule text,
                                                   p_days integer, p_public text, p_reclass text)
returns jsonb language plpgsql volatile as $d$
begin
  return pg_temp.wh_5915_call(p_user, format('select public.moderation_decide(%L, %L, %L, %L, %L, %L, %L, %s, %L)::text',
                                             p_case, p_kind, p_cat, p_rule,
                                             'Fundamentação INTERNA do harness 5915: elementos do caso, contexto e consultas',
                                             p_public, p_reclass, coalesce(p_days::text, 'null'), gen_random_uuid()));
end;
$d$;

-- Texto comunicado padrão: sem identificadores, apelidos, mensagens ou relatos.
create or replace function pg_temp.wh_5915_decide(p_user uuid, p_case uuid, p_kind text, p_cat text, p_rule text,
                                                  p_days integer, p_key uuid)
returns jsonb language plpgsql volatile as $d$
begin
  return pg_temp.wh_5915_call(p_user, format('select public.moderation_decide(%L, %L, %L, %L, %L, %L, null, %s, %L)::text',
                                             p_case, p_kind, p_cat, p_rule,
                                             'Fundamentação INTERNA do harness 5915: elementos do caso, contexto e consultas',
                                             'Fundamentação comunicada: a conduta relatada viola a regra aplicada',
                                             coalesce(p_days::text, 'null'), coalesce(p_key, gen_random_uuid())));
end;
$d$;

-- Decisão com data passada (só para provar vigência, prazos e retenção): fixture direta, mesma forma das públicas.
create or replace function pg_temp.wh_5915_dec(p_subject uuid, p_kind text, p_at timestamptz, p_by uuid, p_left timestamptz default null,
                                               p_case uuid default null)
returns uuid language plpgsql volatile as $d$
declare v uuid;
begin
  insert into public.network_decision (subject_id, case_id, decision_key, kind, category, rule_code, rule_version,
                                       rationale, public_rationale, case_categories, participation_left_at,
                                       decided_by, decided_at, starts_at, ends_at)
  values (p_subject, coalesce(p_case, gen_random_uuid()), gen_random_uuid(), p_kind, 'HARASSMENT', 'HARASSMENT_THREAT', '2026-12',
          'Decisão INTERNA inserida pela fixture do harness 5915 (tempo)',
          'Fundamentação comunicada: decisão de fixture para prova de tempo', array['HARASSMENT'], p_left, p_by, p_at, p_at,
          case p_kind when 'WARNING' then p_at when 'SUSPENSION_7' then p_at + interval '7 days'
                      when 'SUSPENSION_30' then p_at + interval '30 days' end)
  returning id into v;
  return v;
end;
$d$;

-- Primeiro objeto (na ordem do array) de p_list -> p_key cujo campo p_field é igual a p_id; null se não houver.
-- Só lê o jsonb recebido: sem escrita, sem tabela, sem dependência de outra sessão.
create or replace function pg_temp.wh_5915_item(p_list jsonb, p_key text, p_field text, p_id uuid)
returns jsonb language sql immutable as $i$
  select e.x
    from jsonb_array_elements(case when jsonb_typeof(p_list -> p_key) = 'array' then p_list -> p_key else '[]'::jsonb end)
         with ordinality as e(x, ord)
   where e.x ->> p_field = p_id::text
   order by e.ord
   limit 1
$i$;

create or replace function pg_temp.wh_5915_counts()
returns bigint[] language sql stable as $k$
  select array[(select count(*) from auth.users), (select count(*) from public.inventory), (select count(*) from public.admin_user),
               (select count(*) from public.network_participation), (select count(*) from public.network_consent),
               (select count(*) from public.network_consent_event), (select count(*) from public.collector_location),
               (select count(*) from public.expansion), (select count(*) from public.card_set), (select count(*) from public.card),
               (select count(*) from public.card_variant), (select count(*) from public.network_connection_request),
               (select count(*) from public.network_connection), (select count(*) from public.network_notification),
               (select count(*) from public.network_conversation), (select count(*) from public.network_conversation_member),
               (select count(*) from public.network_message), (select count(*) from public.network_block),
               (select count(*) from public.network_conversation_block), (select count(*) from public.network_moderator),
               (select count(*) from public.network_moderator_event), (select count(*) from public.network_case),
               (select count(*) from public.network_report), (select count(*) from public.network_report_evidence),
               (select count(*) from public.network_case_note), (select count(*) from public.network_moderation_access),
               (select count(*) from public.network_rule), (select count(*) from public.network_reviewer),
               (select count(*) from public.network_decision), (select count(*) from public.network_decision_event),
               (select count(*) from public.network_appeal), (select count(*) from public.network_return_request),
               (select count(*) from public.network_moderation_notice), (select count(*) from public.network_evidence_hold),
               (select count(*) from public.network_sanction_audit), (select count(*) from public.card_wishlist_entry),
               (select count(*) from public.network_business_holiday)]
$k$;

create or replace function pg_temp.wh_5915_validate()
returns table (seq integer, check_id text, status text, detail text)
language plpgsql
as $fn$
#variable_conflict use_column
declare
  v_sfx text := translate(lower(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)), '0123456789', 'ghijklmnop');
  v_terms text; v_privacy text;
  v_game uuid; v_pt uuid; v_rar uuid; v_cat uuid; v_std uuid; v_exp uuid; v_set uuid; k1 uuid; vx uuid; m_a integer;
  u_a uuid := gen_random_uuid(); u_b uuid := gen_random_uuid(); u_c uuid := gen_random_uuid(); u_d uuid := gen_random_uuid();
  u_h uuid := gen_random_uuid(); u_t uuid := gen_random_uuid(); u_x uuid := gen_random_uuid(); u_m uuid := gen_random_uuid();
  u_n uuid := gen_random_uuid(); u_r uuid := gen_random_uuid(); u_k uuid := gen_random_uuid(); u_y uuid := gen_random_uuid();
  v_all uuid[];
  c_ab uuid; c_db uuid; c_am uuid; c_rc uuid; c_ah uuid; c_ad uuid; c_at uuid; q_bc uuid; q_xb uuid;
  b1 uuid; a1 uuid; b2 uuid; db1 uuid; m1 uuid; rc1 uuid; h1 uuid; d1 uuid; d2 uuid;
  r_a1 uuid; r_a2 uuid; r_m uuid; r_c uuid; r_h uuid; r_d uuid;
  v_c1 uuid; v_c2 uuid; v_cc uuid; v_ch uuid; v_cm uuid; v_cd uuid; v_cd2 uuid;
  d_w uuid; d_p uuid; d_s7 uuid; d_s30 uuid; d_t uuid; d_tt uuid; d_pd uuid; d_cx uuid; d_bw uuid; d_x1 uuid; d_x2 uuid;
  d_old uuid; d_anon uuid; d_y uuid; d_rc uuid; ap_y uuid; v_left timestamptz; bx uuid; v_msg_a3_second uuid; v_rel text; v_f3 text; n4 integer; n5 integer;
  ap_b uuid; ap_c uuid; ap_cx uuid; ap_h uuid; q_t uuid; v_hold uuid; k_w uuid := gen_random_uuid();
  n integer; n2 integer; n3 integer;
  j jsonb; j2 jsonb; j3 jsonb; j4 jsonb; j5 jsonb; j6 jsonb; j7 jsonb; j8 jsonb; j9 jsonb; v_txt text; v_err text;
  v_at timestamptz; v_end timestamptz;
  b_counts bigint[]; e_counts bigint[];
  res jsonb := '[]'::jsonb; r jsonb; cnt integer := 0; passes integer := 0; v_expected integer := 45;
begin
  -- 0. Estrutura e corpos da 5428 -----------------------------------------------------------------------
  res := res || jsonb_build_object('id','0.1','ok',
    (select count(*) from pg_class c
      where c.oid in (to_regclass('public.network_business_holiday'), to_regclass('public.network_rule'), to_regclass('public.network_reviewer'), to_regclass('public.network_decision'),
                      to_regclass('public.network_decision_event'), to_regclass('public.network_appeal'),
                      to_regclass('public.network_return_request'), to_regclass('public.network_moderation_notice'),
                      to_regclass('public.network_evidence_hold'), to_regclass('public.network_sanction_audit'))
        and c.relrowsecurity
        and not has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
        and not has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')) = 10
    and not exists (select 1 from pg_policies p where p.schemaname = 'public'
                     and p.tablename in ('network_business_holiday', 'network_rule', 'network_reviewer', 'network_decision', 'network_decision_event',
                                         'network_appeal', 'network_return_request', 'network_moderation_notice',
                                         'network_evidence_hold', 'network_sanction_audit'))
    and (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where s.nspname = 'public' and (p.proname, md5(p.prosrc)) in (
            ('admin_grant_appeal_reviewer', 'ed113f7a1bc4e04594a3e02eed17649b'),
            ('admin_revoke_appeal_reviewer', 'cf454c765d2689d7ba95466ea6304549'),
            ('file_my_appeal', 'bc6e1ca7475bcdbe5c881e10f823842b'),
            ('list_my_moderation_decisions', '9acfcae0157113529003ebdaf0e49061'),
            ('mark_my_moderation_notices_read', 'e14b63ccad85fe73d6c8607a481a0187'),
            ('moderation_add_note', '15eb3b37c0794619102f45534dfb3297'),
            ('moderation_close_case', 'c8a7c4dad6b6ebc45b547ccc77e22602'),
            ('moderation_decide', 'f792ca974d48824ac497e2ffd1627888'),
            ('moderation_decision_options', '4f4dc883e4f5d22277aa8b33c1b3670d'),
            ('moderation_get_case', '154d74cfc931d699ccd033d604d01146'),
            ('moderation_get_evidence', 'eab8b86e6574af07abef7019883eb24e'),
            ('moderation_hold_evidence', '1f7f5fad92eb078a4861fea337879064'),
            ('moderation_list_cases', 'b5bcf96486e8741996965bba4abd2ecb'),
            ('moderation_list_reviews', '339aab53f8f012fc516f4944f6dd13cb'),
            ('moderation_release_evidence_hold', 'c8ca635566190290c66f76bbcbb90351'),
            ('moderation_reveal_reporter', 'bbe27907028d622dd930a78ab284cae1'),
            ('moderation_review_appeal', '5a48a20acba14b6c5ba204f22ade965c'),
            ('moderation_review_precaution', 'cc67fb7c15863da2297696f178ef2eac'),
            ('moderation_review_return', '68827dc5f0d028299530e1754a33826e'),
            ('moderation_sanction_indicators', 'e81d1a93449137433b4822c7142d2f4d'),
            ('moderation_set_priority', '91caeb58f6b041e8bed49156a4bf2bef'),
            ('moderation_start_review', '35a52a8a7f40e4786491a85a9e2fe1d9'),
            ('moderation_whoami', '5f617223052895dab945465dee26174a'),
            ('network_append_only_guard', '022fdf1acdb824518264ecaff2e8c942'),
            ('network_business_due', '5784ba54c46158b2508abf414921ae4d'),
            ('network_case_preserved', '777f4522ba4cb184239c58ec9e52123c'),
            ('network_decision_end', '1ff806b12efc583981c38f3482aee75f'),
            ('network_decision_kind', '7848c9a9485a386aa021140ff9337e51'),
            ('network_decision_lift_precautions', '3b748da7683d3279da2085e1662b7b3b'),
            ('network_eligible_participants', '919f89aeeca96ac53c95e80ade7b162e'),
            ('network_moderation_conflict', '9440a6a24d8d366c8e75aec93884397f'),
            ('network_public_text_issue', 'e6a4be0e49d76a7f8b3564612522b4c2'),
            ('network_report_purge', '132f3ca13f0b1d1477934efabeaff0b2'),
            ('network_request_status', '5f123e5ab04846b9b9ab7fd2e73dd2db'),
            ('network_restriction_active', '3ed03dc61d05fee00f943329bf204682'),
            ('network_restriction_info', 'a9f0385da22a41b592c4d2149f64300b'),
            ('network_review_access', 'ac2857375062e8f84d97fe6620616322'),
            ('network_reviewer_eligible', '03584c556282694e907e22d6f55cb07d'),
            ('network_sanction_log', 'b0dc8272fd266c77bace71e7591a0c46'),
            ('network_sanction_notify', '090dc3eb0c560c5341002177f0c50868'),
            ('network_sanction_purge', '9b7bcd79be773343e0725340edaa85d0'),
            ('network_status_for', '01228f8b397254a363d7010ee11622ad'),
            ('network_terminate_participation', '683c12c85348ff4f6fbd4f474467398b'),
            ('network_text_norm', '96475af1d5d3ec11bc1c9f7a55b460d3'),
            ('request_my_return', '1424e4583eaabc4ff574ace1f747bb2a'))) = 45
    and (select count(*) from pg_proc q join pg_namespace s on s.oid = q.pronamespace
          where s.nspname = 'public' and q.proname in ('admin_grant_appeal_reviewer', 'admin_revoke_appeal_reviewer', 'file_my_appeal', 'list_my_moderation_decisions', 'mark_my_moderation_notices_read', 'moderation_add_note', 'moderation_close_case', 'moderation_decide', 'moderation_decision_options', 'moderation_get_case', 'moderation_get_evidence', 'moderation_hold_evidence', 'moderation_list_cases', 'moderation_list_reviews', 'moderation_release_evidence_hold', 'moderation_reveal_reporter', 'moderation_review_appeal', 'moderation_review_precaution', 'moderation_review_return', 'moderation_sanction_indicators', 'moderation_set_priority', 'moderation_start_review', 'moderation_whoami', 'request_my_return')
            and q.prosecdef and q.proconfig = array['search_path=""']
            and has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 24
    and (select count(*) from pg_proc q join pg_namespace s on s.oid = q.pronamespace
          where s.nspname = 'public' and q.proname in ('network_append_only_guard', 'network_business_due', 'network_case_preserved', 'network_decision_end', 'network_decision_kind', 'network_decision_lift_precautions', 'network_eligible_participants', 'network_moderation_conflict', 'network_public_text_issue', 'network_report_purge', 'network_request_status', 'network_restriction_active', 'network_restriction_info', 'network_review_access', 'network_reviewer_eligible', 'network_sanction_log', 'network_sanction_notify', 'network_sanction_purge', 'network_status_for', 'network_terminate_participation', 'network_text_norm')
            and not q.prosecdef and q.proconfig = array['search_path=""']
            and not has_function_privilege('authenticated', q.oid, 'EXECUTE')
            and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 21
    and exists (select 1 from cron.job jb where jb.jobname = 'network-sanctions-daily-purge' and jb.schedule = '25 4 * * *' and jb.active
                 and jb.command = ' set statement_timeout = ''5min''; select public.network_sanction_purge(); ')
    and (select count(*) from public.network_rule ru where ru.active and ru.version = '2026-12') = 8
    and (select count(*) from public.network_business_holiday) = 39
    and not exists (select 1 from public.network_reviewer) and not exists (select 1 from public.network_decision)
    and not public.network_connection_suspended()
    and pg_catalog.pg_get_constraintdef((select k.oid from pg_constraint k where k.conname = 'chk_network_consent_event_reason')) like '%''MODERATION''%',
    'detail','10 tabelas privadas; 45 corpos = migration (32 novos, 13 substituídos); públicas definer/só authenticated; internas fechadas; retenção agendada; catálogo com 8 regras; nenhum revisor nem decisão; suspensão global desligada');

  v_txt := (pg_temp.wh_5915_call(null, 'select public.list_my_moderation_decisions()::text') ->> 'error')
    || ';' || (pg_temp.wh_5915_call(null, 'select public.moderation_list_reviews()::text') ->> 'error')
    || ';' || (pg_temp.wh_5915_call(null, 'select public.file_my_appeal(gen_random_uuid(), ''pedido de revisão anônimo'')::text') ->> 'error');
  v_err := (pg_temp.wh_5915_call(null, 'select count(*)::text from public.network_decision') ->> 'error')
    || ';' || (pg_temp.wh_5915_call(gen_random_uuid(), 'select count(*)::text from public.network_appeal') ->> 'error')
    || ';' || (pg_temp.wh_5915_call(gen_random_uuid(), 'select count(*)::text from public.network_rule') ->> 'error');
  res := res || jsonb_build_object('id','0.2','ok',
    v_txt = 'NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED'
    and v_err like 'permission denied%;permission denied%;permission denied%',
    'detail','sem identidade: as públicas recusam; leitura direta de decisões, recursos e catálogo negada');

  b_counts := pg_temp.wh_5915_counts();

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
      and not exists (select 1 from public.network_decision) and not exists (select 1 from public.network_appeal),
      'detail','catálogo, município, 3 documentos da Rede publicados, 5428 sem dados');
    if v_game is null or m_a is null then
      raise exception 'MS915' using errcode = 'P0001';
    end if;

    insert into public.expansion (game_id, code, name, release_order)
    values (v_game, 'KE_' || upper(v_sfx), 'KE Harness ' || v_sfx,
            (select coalesce(max(x.release_order), 0) + 1000 from public.expansion x where x.game_id = v_game))
    returning id into v_exp;
    insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
    values (v_exp, 'KE' || upper(v_sfx), 'KE Set ' || v_sfx, 'REGULAR', 1, 1, 1) returning id into v_set;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '1', 1, 'KE X', true) returning id into k1;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k1, v_std, 1, true) returning id into vx;
    select d.version into v_terms from public.platform_legal_document d where d.purpose = 'GENERAL_TERMS' and d.status = 'PUBLISHED';
    select d.version into v_privacy from public.platform_legal_document d where d.purpose = 'PRIVACY_POLICY' and d.status = 'PUBLISHED';

    perform pg_temp.wh_5915_user(u_a, 'a_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5915_user(u_b, 'b_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5915_user(u_c, 'c_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5915_user(u_d, 'd_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5915_user(u_h, 'h_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5915_user(u_t, 't_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5915_user(u_x, 'x_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5915_user(u_m, 'm_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5915_user(u_n, 'n_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5915_user(u_r, 'r_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5915_user(u_k, 'k_' || v_sfx, v_terms, v_privacy);
    perform pg_temp.wh_5915_user(u_y, 'y_' || v_sfx, v_terms, v_privacy);
    v_all := array[u_a, u_b, u_c, u_d, u_h, u_t, u_x, u_m, u_n, u_r, u_k, u_y];
    perform pg_temp.wh_5915_join(u_a, 'Ke a ' || v_sfx, m_a);
    perform pg_temp.wh_5915_join(u_b, 'Ke b ' || v_sfx, m_a);
    perform pg_temp.wh_5915_join(u_c, 'Ke c ' || v_sfx, m_a);
    perform pg_temp.wh_5915_join(u_d, 'Ke d ' || v_sfx, m_a);
    perform pg_temp.wh_5915_join(u_h, 'Ke h ' || v_sfx, m_a);
    perform pg_temp.wh_5915_join(u_t, 'Ke t ' || v_sfx, m_a);
    perform pg_temp.wh_5915_join(u_x, 'Ke x ' || v_sfx, m_a);
    perform pg_temp.wh_5915_join(u_m, 'Ke m ' || v_sfx, m_a);
    perform pg_temp.wh_5915_join(u_r, 'Ke r ' || v_sfx, m_a);
    perform pg_temp.wh_5915_join(u_y, 'Ke y ' || v_sfx, m_a);
    insert into public.admin_user (id, granted_by) values (u_k, null);

    c_ab := pg_temp.wh_5915_conn(u_a, u_b, vx, v_pt);
    b1 := pg_temp.wh_5915_msg(u_b, c_ab, 'Ke-msg-b1 relato de teste');
    a1 := pg_temp.wh_5915_msg(u_a, c_ab, 'Ke-msg-a1 relato de teste');
    -- Conteúdo protegido sintético para a A3 (acentos, pontuação e linguagem padronizada do catálogo).
    bx := pg_temp.wh_5915_msg(u_b, c_ab, 'O comprador enviou informações pessoais durante a conversa.');
    v_msg_a3_second := pg_temp.wh_5915_msg(u_b, c_ab, 'Isso é assédio, ameaça ou discriminação contra o Zé Fulano.');
    b2 := pg_temp.wh_5915_msg(u_b, c_ab, 'Ke-msg-b2 relato de teste');
    c_db := pg_temp.wh_5915_conn(u_d, u_b, vx, v_pt);
    db1 := pg_temp.wh_5915_msg(u_b, c_db, 'Ke-msg-db1 relato de teste');
    c_am := pg_temp.wh_5915_conn(u_a, u_m, vx, v_pt);
    m1 := pg_temp.wh_5915_msg(u_m, c_am, 'Ke-msg-m1 relato de teste');
    c_rc := pg_temp.wh_5915_conn(u_r, u_c, vx, v_pt);
    rc1 := pg_temp.wh_5915_msg(u_c, c_rc, 'Ke-msg-rc1 relato de teste');
    c_ah := pg_temp.wh_5915_conn(u_a, u_h, vx, v_pt);
    h1 := pg_temp.wh_5915_msg(u_h, c_ah, 'Ke-msg-h1 relato de teste');
    c_ad := pg_temp.wh_5915_conn(u_a, u_d, vx, v_pt);
    d1 := pg_temp.wh_5915_msg(u_d, c_ad, 'Ke-msg-d1 relato de teste');
    d2 := pg_temp.wh_5915_msg(u_d, c_ad, 'Ke-msg-d2 relato de teste');
    c_at := pg_temp.wh_5915_conn(u_a, u_t, vx, v_pt);
    update public.network_connection n0 set ended_at = clock_timestamp() - interval '2 days', end_reason = 'LEFT' where n0.id = c_at;
    update public.network_participation p set status = 'LEFT', left_at = clock_timestamp() - interval '2 days' where p.user_id = u_t;
    delete from public.network_consent cs where cs.user_id = u_t;
    q_bc := pg_temp.wh_5915_pending(u_b, u_c, vx, v_pt);
    q_xb := pg_temp.wh_5915_pending(u_x, u_b, vx, v_pt);

    -- G. Papéis (DR3) ---------------------------------------------------------------------------------------
    j := pg_temp.wh_5915_call(u_k, format('select public.admin_grant_network_moderator(%L, false, %L)::text', u_m, 'designação de teste do harness'));
    j2 := pg_temp.wh_5915_call(u_k, format('select public.admin_grant_network_moderator(%L, false, %L)::text', u_n, 'designação de teste do harness'));
    j3 := pg_temp.wh_5915_call(u_k, format('select public.admin_grant_network_moderator(%L, false, %L)::text', u_r, 'designação de teste do harness'));
    j4 := pg_temp.wh_5915_call(u_k, format('select public.admin_grant_appeal_reviewer(%L, %L)::text', u_a, 'designação de revisão de teste'));
    j5 := pg_temp.wh_5915_call(u_m, format('select public.admin_grant_appeal_reviewer(%L, %L)::text', u_r, 'designação de revisão de teste'));
    j6 := pg_temp.wh_5915_call(u_k, format('select public.admin_grant_appeal_reviewer(%L, %L)::text', u_k, 'designação de revisão de teste'));
    j7 := pg_temp.wh_5915_call(u_m, 'select public.moderation_whoami()::text');
    res := res || jsonb_build_object('id','G0.1','ok',
      j ->> 'status' = 'GRANTED' and j2 ->> 'status' = 'GRANTED' and j3 ->> 'status' = 'GRANTED'
      and j4 = '{"status": "NOT_MODERATOR"}'::jsonb and j5 = '{"status": "NOT_ADMIN"}'::jsonb
      and j6 = '{"status": "SELF_GRANT_FORBIDDEN"}'::jsonb
      and (j7 ->> 'is_moderator')::boolean and not (j7 ->> 'can_review_appeals')::boolean
      and not exists (select 1 from public.network_reviewer),
      'detail','revisão só por administrador, nunca a si mesmo, só a moderador; moderador não concede; nada automático');

    -- S. Sem revisor elegível (DR3, A1) ---------------------------------------------------------------------
    j := pg_temp.wh_5915_repmsg(u_a, c_ab, b1, 'HARASSMENT');
    r_a1 := (j ->> 'report_id')::uuid;
    select r0.case_id into v_c1 from public.network_report r0 where r0.id = r_a1;
    j := pg_temp.wh_5915_call(u_m, format('select public.moderation_start_review(%L, %L)::text', v_c1, 'início da apuração do caso'));
    j := pg_temp.wh_5915_call(u_m, format('select public.moderation_get_evidence(%L, %L, %L)::text', v_c1, r_a1, 'verificar o relato de assédio'));
    j2 := pg_temp.wh_5915_decide(u_m, v_c1, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, null);
    j3 := pg_temp.wh_5915_decide(u_m, v_c1, 'PRECAUTION', 'HARASSMENT', 'HARASSMENT_THREAT', 3, null);
    j4 := pg_temp.wh_5915_decide(u_m, v_c1, 'TERMINATION', 'HARASSMENT', 'HARASSMENT_THREAT', null, null);
    j5 := pg_temp.wh_5915_repmsg(u_d, c_db, db1, 'HARASSMENT');
    j6 := pg_temp.wh_5915_call(u_d, format('select public.block_my_collector(''CONNECTION'', %L, %L)::text', c_db, gen_random_uuid()));
    res := res || jsonb_build_object('id','S1.1','ok',
      j ->> 'status' = 'OK'
      and j2 = '{"status": "NO_REVIEWER"}'::jsonb and j3 = j2 and j4 = j2
      and j5 ->> 'status' = 'RECEIVED' and j6 ->> 'status' = 'BLOCKED'
      and not exists (select 1 from public.network_decision)
      and public.network_status_for(u_b) ->> 'status' = 'ACTIVE',
      'detail','sem revisor elegível: suspensão, cautelar e encerramento recusados; denúncia, evidência e bloqueio voluntário continuam');

    -- V. Vínculo da decisão com os fatos do caso (A1) ------------------------------------------------------------
    j := pg_temp.wh_5915_decide(u_m, v_c1, 'WARNING', 'HARASSMENT', 'SPAM_COMMERCIAL', null, null);
    j2 := pg_temp.wh_5915_decide(u_m, v_c1, 'WARNING', 'SPAM', 'SPAM_COMMERCIAL', null, null);
    j3 := pg_temp.wh_5915_decide2(u_n, v_c1, 'WARNING', 'SPAM', 'SPAM_COMMERCIAL', null,
                                  'Fundamentação comunicada: a conduta relatada viola a regra aplicada',
                                  'Reenquadramento: o contexto apurado mostra oferta comercial insistente');
    j4 := pg_temp.wh_5915_decide2(u_m, v_c1, 'WARNING', 'HARASSMENT', 'HARASSMENT_THREAT', null,
                                  'Fundamentação comunicada: a conduta relatada viola a regra aplicada',
                                  'Reenquadramento desnecessário: a categoria já foi relatada no caso');
    j5 := pg_temp.wh_5915_decide2(u_m, v_c1, 'PRECAUTION', 'FRAUD', 'DECEPTION_FRAUD', 3,
                                  'Fundamentação comunicada: a conduta relatada viola a regra aplicada',
                                  'Reenquadramento: o contexto apurado indica tentativa de fraude na troca');
    res := res || jsonb_build_object('id','V1.1','ok',
      j = '{"status": "RULE_CATEGORY_MISMATCH"}'::jsonb and j2 = '{"status": "CATEGORY_NOT_IN_CASE"}'::jsonb
      and j3 = '{"status": "EVIDENCE_NOT_CONSULTED"}'::jsonb and j4 = '{"status": "INVALID"}'::jsonb
      and j5 = '{"status": "INVALID"}'::jsonb
      and not exists (select 1 from public.network_decision),
      'detail','vínculo com o caso: regra que não enquadra a categoria, categoria fora das denúncias sem reenquadramento, reenquadramento sem evidência consultada por quem decide, reenquadramento desnecessário e cautelar reenquadrada — todos recusados');

    -- D. Advertência --------------------------------------------------------------------------------------
    j := pg_temp.wh_5915_decide(u_m, v_c1, 'WARNING', 'HARASSMENT', 'HARASSMENT_THREAT', null, k_w);
    d_w := (j ->> 'decision_id')::uuid;
    j2 := pg_temp.wh_5915_decide(u_m, v_c1, 'WARNING', 'HARASSMENT', 'HARASSMENT_THREAT', null, k_w);
    res := res || jsonb_build_object('id','D1.1','ok',
      j ->> 'status' = 'DECIDED' and (j2 ->> 'decision_id')::uuid = d_w
      and (select count(*) from public.network_decision) = 1
      and (select d.ends_at = d.starts_at and d.subject_id = u_b and d.rule_version = '2026-12' from public.network_decision d where d.id = d_w)
      and public.network_status_for(u_b) ->> 'status' = 'ACTIVE' and public.network_status_for(u_b) -> 'restriction' = 'null'::jsonb
      and exists (select 1 from public.network_eligible_participants() e where e.user_id = u_b)
      and (select c.status = 'CLOSED' and c.close_reason = 'ACTION' from public.network_case c where c.id = v_c1)
      and not exists (select 1 from public.network_report r0 where r0.case_id = v_c1 and r0.status <> 'CONCLUDED')
      and (select count(*) from public.network_moderation_notice nt where nt.recipient_id = u_b and nt.kind = 'DECISION') = 1
      and exists (select 1 from public.network_sanction_audit au where au.decision_id = d_w and au.action = 'DECISION' and au.actor_id = u_m),
      'detail','advertência: registro, aviso privado e caso encerrado com ação; nenhuma restrição; idempotente pela chave');

    -- C. Cautelar (DR5, A1) -------------------------------------------------------------------------------
    v_txt := pg_temp.wh_5915_call(u_k, format('select public.admin_grant_appeal_reviewer(%L, %L)::text', u_r, 'designação de revisão de teste')) ->> 'status';
    j := pg_temp.wh_5915_repmsg(u_a, c_ab, b2, 'HARASSMENT');
    r_a2 := (j ->> 'report_id')::uuid;
    select r0.case_id into v_c2 from public.network_report r0 where r0.id = r_a2;
    j := pg_temp.wh_5915_call(u_m, format('select public.moderation_start_review(%L, %L)::text', v_c2, 'início da apuração do caso'));
    j2 := pg_temp.wh_5915_decide(u_n, v_c2, 'PRECAUTION', 'HARASSMENT', 'HARASSMENT_THREAT', 3, null);
    j := pg_temp.wh_5915_call(u_m, format('select public.moderation_get_evidence(%L, %L, %L)::text', v_c2, r_a2, 'verificar o relato de assédio'));
    j3 := pg_temp.wh_5915_decide(u_m, v_c2, 'PRECAUTION', 'HARASSMENT', 'HARASSMENT_THREAT', 8, null);
    j4 := pg_temp.wh_5915_decide(u_m, v_c2, 'PRECAUTION', 'OFFENSIVE', 'CONVERSATION_MISUSE', 3, null);
    j5 := pg_temp.wh_5915_decide(u_m, v_c2, 'PRECAUTION', 'HARASSMENT', 'HARASSMENT_THREAT', 3, null);
    d_p := (j5 ->> 'decision_id')::uuid;
    j6 := pg_temp.wh_5915_decide(u_m, v_c2, 'PRECAUTION', 'HARASSMENT', 'HARASSMENT_THREAT', 2, null);
    res := res || jsonb_build_object('id','C1.1','ok',
      v_txt = 'GRANTED' and j2 = '{"status": "EVIDENCE_NOT_CONSULTED"}'::jsonb
      and j3 = '{"status": "INVALID"}'::jsonb and j4 = '{"status": "CATEGORY_NOT_IN_CASE"}'::jsonb
      and j5 ->> 'status' = 'DECIDED' and j6 = '{"status": "PRECAUTION_EXISTS"}'::jsonb
      and (select d.kind = 'PRECAUTION' and d.ends_at = d.starts_at + interval '3 days' from public.network_decision d where d.id = d_p)
      and (select c.status from public.network_case c where c.id = v_c2) = 'IN_REVIEW'
      and public.network_restriction_info(u_b) ->> 'kind' = 'PRECAUTION',
      'detail','cautelar: só com revisor elegível, situação grave RELATADA no caso (nunca por categoria fora das denúncias), evidência consultada por quem decide, até 7 dias, uma por caso; caso segue em apuração');

    -- F. Fundamentação comunicada protegida no servidor (A3, AUDIT-CORRECTION-02) -----------------------------------
    -- Mensagem protegida bx: 'O comprador enviou informações pessoais durante a conversa.' (evidência do caso v_c2).
    n := (select count(*) from public.network_decision);
    n4 := (select count(*) from public.network_moderation_notice);
    v_err := concat_ws(';',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'Fundamentação comunicada: você escreveu ke-msg-b2 relato de teste na conversa', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'Fundamentação comunicada sem citações; trecho enviou infor apenas', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'Fundamentação comunicada: a pessoa enviou informações pessoais na troca', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'Fundamentação comunicada: O comprador enviou algo inadequado', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'Fundamentação comunicada: houve informações pessoais expostas', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'Fundamentação comunicada: tudo ocorreu durante a conversa.', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'FUNDAMENTAÇÃO COMUNICADA: O COMPRADOR ENVIOU DADOS', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'Fundamentação comunicada: houve   informações ' || chr(10) || '   pessoais na troca', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'Fundamentação comunicada: houve informacoes pessoais na troca', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'Fundamentação comunicada: relato feito por Ke a ' || v_sfx || ' sobre a conduta', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'Fundamentação comunicada: denúncia ' || u_a::text || ' confirmada', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'Fundamentação comunicada: contato pelo e-mail quem.denunciou@example.invalid', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'Fundamentação comunicada: telefone informado (11) 98765-4321 na conversa', null) ->> 'reason',
      pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null, 
                              'curta', null) ->> 'reason');
    res := res || jsonb_build_object('id','F1.1','ok',
      v_err = 'PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;PROTECTED_CONTENT;REPORTER_IDENTITY;IDENTIFIER;IDENTIFIER;IDENTIFIER;LENGTH'
      and (select count(*) from public.network_decision) = n
      and (select count(*) from public.network_moderation_notice) = n4,
      'detail','decisão: reprodução integral, de exatamente 12 caracteres, mais longa, do início, do meio e do fim; maiúsculas, espaços/quebras e acentos normalizados; apelido de denunciante, id, e-mail, telefone e texto curto — todos recusados, sem decisão nem aviso gravados');

    -- E. Efeitos da restrição -------------------------------------------------------------------------------
    j := public.network_status_for(u_b);
    j2 := pg_temp.wh_5915_call(u_b, 'select public.get_my_network_status()::text');
    res := res || jsonb_build_object('id','E1.1','ok',
      j ->> 'status' = 'RESTRICTED' and j -> 'missing' ? 'NETWORK_RESTRICTED' and not (j ->> 'eligible')::boolean
      and j2 ->> 'status' = 'RESTRICTED' and j2 -> 'restriction' ->> 'kind' = 'PRECAUTION'
      and not exists (select 1 from public.network_eligible_participants() e where e.user_id = u_b)
      and exists (select 1 from public.network_eligible_participants() e where e.user_id = u_a)
      and public.network_opportunity_core(u_b, gen_random_uuid(), null, 'QUERY') = '{"status": "RESTRICTED"}'::jsonb
      and public.network_trade_cards_core(u_b, 10, 0) = '{"status": "RESTRICTED"}'::jsonb
      and public.network_opportunity_core(u_a, gen_random_uuid(), null, 'QUERY') ->> 'status' <> 'RESTRICTED'
      and public.network_trade_cards_core(u_a, 10, 0) ->> 'status' <> 'RESTRICTED',
      'detail','restrito: estado RESTRICTED, sem elegibilidade, fora dos candidatos; Oportunidades e Buscar troca indisponíveis só para ele');
    j := pg_temp.wh_5915_call(u_c, 'select public.list_my_connection_requests(''RECEIVED'')::text');
    j2 := public.network_request_accept_core(u_b, q_xb);
    res := res || jsonb_build_object('id','E1.2','ok',
      j ->> 'status' = 'OK' and position(q_bc::text in j::text) = 0
      and (select q.status from public.network_connection_request q where q.id = q_bc) = 'PENDING'
      and (select public.network_request_status(q, u_c) from public.network_connection_request q where q.id = q_bc) is null
      and (select public.network_request_status(q, u_b) from public.network_connection_request q where q.id = q_bc) = 'AWAITING'
      and j2 = '{"status": "NOT_ELIGIBLE"}'::jsonb
      and (select q.status from public.network_connection_request q where q.id = q_xb) = 'PENDING',
      'detail','pendência ENVIADA por quem está restrito: oculta ao destinatário, sem cancelamento, prazo original; aceitar durante a restrição é recusado sem mexer na solicitação');
    n := (select count(*) from public.network_message);
    j := pg_temp.wh_5915_call(u_b, format('select public.list_my_messages(%L, null, 10)::text', c_ab));
    j2 := pg_temp.wh_5915_call(u_a, format('select public.list_my_messages(%L, null, 10)::text', c_ab));
    j3 := public.network_message_send_core(u_b, c_ab, 'Ke-msg-bloqueada-b', gen_random_uuid());
    j4 := public.network_message_send_core(u_a, c_ab, 'Ke-msg-bloqueada-a', gen_random_uuid());
    j5 := pg_temp.wh_5915_call(u_b, format('select public.list_my_messages(%L, null, 10)::text', c_db));
    res := res || jsonb_build_object('id','E1.3','ok',
      j ->> 'status' = 'OK' and jsonb_array_length(j -> 'messages') = 5 and not (j -> 'conversation' ->> 'can_send')::boolean
      and j2 ->> 'status' = 'OK' and jsonb_array_length(j2 -> 'messages') = 5
      and (select v.readable and not v.sendable from public.network_conversation_view(c_ab, null, u_b) v)
      and (select v.readable and not v.sendable from public.network_conversation_view(c_ab, null, u_a) v)
      and coalesce(j3 ->> 'message_id', '') = '' and coalesce(j4 ->> 'message_id', '') = ''
      and (select count(*) from public.network_message) = n
      and j5 = '{"status": "CLOSED"}'::jsonb,
      'detail','durante a restrição: os dois leem o histórico permitido e ninguém envia; o bloqueio de D continua prevalecendo sobre a leitura de B');
    res := res || jsonb_build_object('id','E1.4','ok',
      exists (select 1 from public.network_connection n0 where n0.id = c_ab and n0.ended_at is null)
      and (select p.status from public.network_participation p where p.user_id = u_b) = 'ACTIVE'
      and exists (select 1 from auth.users u where u.id = u_b)
      and not public.network_connection_suspended()
      and (select count(*) from public.network_consent cs where cs.user_id = u_b) = 3,
      'detail','conexões preservadas; estado persistido, consentimentos e conta intactos; suspensão global não usada — só a Rede é restringida');

    -- C2. Reavaliação da cautelar ---------------------------------------------------------------------------
    j := pg_temp.wh_5915_call(u_m, format('select public.moderation_review_precaution(%L, ''MAINTAIN'', %L)::text', d_p, 'Risco atual persiste segundo o relato consultado'));
    j2 := pg_temp.wh_5915_call(u_r, 'select public.moderation_list_reviews()::text');
    j3 := pg_temp.wh_5915_call(u_r, format('select public.moderation_review_precaution(%L, ''MAINTAIN'', %L)::text', d_p, 'Risco atual persiste segundo o relato consultado'));
    j4 := pg_temp.wh_5915_call(u_r, format('select public.moderation_review_precaution(%L, ''LIFT'', %L)::text', d_p, 'Risco atual persiste segundo o relato consultado'));
    res := res || jsonb_build_object('id','C1.2','ok',
      j = '{"status": "NOT_REVIEWER"}'::jsonb
      and j2 ->> 'status' = 'OK' and position(d_p::text in j2::text) > 0
      and position('Ke a' in j2::text) = 0 and position(u_a::text in j2::text) = 0 and position(u_b::text in j2::text) = 0
      and position('Fundamentação INTERNA' in j2::text) > 0 and position('Fundamentação comunicada' in j2::text) > 0
      and j3 = '{"status": "MAINTAINED"}'::jsonb and j4 = '{"status": "ALREADY_REVIEWED"}'::jsonb
      and public.network_restriction_info(u_b) ->> 'kind' = 'PRECAUTION',
      'detail','reavaliação prioritária só por revisor elegível (decisor não revê), sem identidades na fila; uma reavaliação por cautelar');

    -- S2. Suspensão de 7 dias substitui a cautelar -------------------------------------------------------------
    -- Linguagem padronizada (título da regra) também presente numa mensagem protegida: aceita (A3).
    j := pg_temp.wh_5915_decide2(u_m, v_c2, 'SUSPENSION_7', 'HARASSMENT', 'HARASSMENT_THREAT', null,
                                 'Fundamentação comunicada: conduta enquadrada em Assédio, ameaça ou discriminação', null);
    d_s7 := (j ->> 'decision_id')::uuid;
    res := res || jsonb_build_object('id','S2.1','ok',
      j ->> 'status' = 'DECIDED'
      and (select d.ends_at = d.starts_at + interval '7 days' from public.network_decision d where d.id = d_s7)
      and exists (select 1 from public.network_decision_event e where e.decision_id = d_p and e.kind = 'SUPERSEDED')
      and public.network_decision_end(d_p) <= clock_timestamp()
      and (select c.status = 'CLOSED' and c.close_reason = 'ACTION' from public.network_case c where c.id = v_c2)
      and public.network_restriction_info(u_b) ->> 'kind' = 'SUSPENSION'
      and (public.network_restriction_info(u_b) ->> 'ends_at')::timestamptz = (select d.ends_at from public.network_decision d where d.id = d_s7),
      'detail','suspensão de 7 dias: fim exato pela data; a cautelar do caso é substituída e deixa de restringir; caso encerrado com ação');

    -- S3. Suspensão de 30 dias e revisor fora das partes ---------------------------------------------------------
    j := pg_temp.wh_5915_call(u_r, format('select public.report_collector(''CONNECTION'', %L, ''FRAUD'', %L, %L)::text', c_rc,
                                          'Detalhe sintético: a troca prometida nunca foi enviada pelo correio.', gen_random_uuid()));
    r_c := (j ->> 'report_id')::uuid;
    select r0.case_id into v_cc from public.network_report r0 where r0.id = r_c;
    j := pg_temp.wh_5915_call(u_m, format('select public.moderation_start_review(%L, %L)::text', v_cc, 'início da apuração do caso'));
    j2 := pg_temp.wh_5915_decide(u_m, v_cc, 'SUSPENSION_30', 'FRAUD', 'DECEPTION_FRAUD', null, null);
    v_txt := pg_temp.wh_5915_call(u_k, format('select public.admin_grant_appeal_reviewer(%L, %L)::text', u_n, 'designação de revisão de teste')) ->> 'status';
    v_rel := pg_temp.wh_5915_decide2(u_m, v_cc, 'SUSPENSION_30', 'FRAUD', 'DECEPTION_FRAUD', null,
                                     'Fundamentação comunicada: A TROCA prometida  nunca foi entregue', null) ->> 'reason';
    j3 := pg_temp.wh_5915_decide(u_m, v_cc, 'SUSPENSION_30', 'FRAUD', 'DECEPTION_FRAUD', null, null);
    d_s30 := (j3 ->> 'decision_id')::uuid;
    res := res || jsonb_build_object('id','S3.1','ok',
      j2 = '{"status": "NO_REVIEWER"}'::jsonb and v_txt = 'GRANTED' and j3 ->> 'status' = 'DECIDED'
      and (select d.ends_at = d.starts_at + interval '30 days' from public.network_decision d where d.id = d_s30)
      and public.network_status_for(u_c) ->> 'status' = 'RESTRICTED',
      'detail','suspensão de 30 dias; revisor que é parte do caso (denunciante) não conta como elegível; com revisor independente, a decisão segue');
    res := res || jsonb_build_object('id','F1.2','ok',
      v_rel = 'PROTECTED_CONTENT'
      and d_s7 is not null and (select d.public_rationale like '%Assédio, ameaça ou discriminação' from public.network_decision d where d.id = d_s7)
      and public.network_public_text_issue(v_c2, 'Fundamentação comunicada: a conduta relatada viola a regra aplicada') is null
      and public.network_public_text_issue(v_c2, 'Fundamentação comunicada: Assédio, ameaça ou discriminação contra o Zé') = 'PROTECTED_CONTENT'
      and public.network_public_text_issue(v_c2, 'Fundamentação comunicada: contra o Zé Fulano houve conduta') = 'PROTECTED_CONTENT'
      and public.network_public_text_issue(v_c2, 'Fundamentação comunicada: Compartilhamento indevido de dados pessoais') is null
      and public.network_public_text_issue(v_c2, 'Fundamentação comunicada: houve xenviou infox sem mais') is null
      and public.network_text_norm('  Informações   PESSOAIS' || chr(10) || 'ç ã é ') = 'informacoes pessoais c a e',
      'detail','relato da denúncia reproduzido (caixa e espaços diferentes) recusado; linguagem padronizada do catálogo e das categorias aceita mesmo coincidindo com mensagem protegida; sequência que avança além dela (nome) recusada; acentos e espaços normalizados de forma documentada');

    -- X. Expiração pela data -----------------------------------------------------------------------------------
    d_x1 := pg_temp.wh_5915_dec(u_x, 'SUSPENSION_7', clock_timestamp() - interval '8 days', u_m);
    v_txt := public.network_status_for(u_x) ->> 'status';
    d_x2 := pg_temp.wh_5915_dec(u_x, 'SUSPENSION_7', clock_timestamp() - interval '6 days', u_m);
    res := res || jsonb_build_object('id','X1.1','ok',
      v_txt = 'ACTIVE' and public.network_decision_end(d_x1) < clock_timestamp()
      and public.network_status_for(u_x) ->> 'status' = 'RESTRICTED'
      and (public.network_restriction_info(u_x) ->> 'ends_at')::timestamptz = (select d.ends_at from public.network_decision d where d.id = d_x2)
      and not exists (select 1 from public.network_decision_event e where e.decision_id in (d_x1, d_x2))
      and (select p.status from public.network_participation p where p.user_id = u_x) = 'ACTIVE',
      'detail','vigência pelo relógio: suspensão vencida não restringe e ninguém escreve nada para encerrá-la; a vigente restringe até a data exata');

    -- A. Recursos ------------------------------------------------------------------------------------------------
    j := pg_temp.wh_5915_call(u_b, format('select public.file_my_appeal(%L, %L)::text', d_s7, 'Peço revisão desta decisão, não houve assédio'));
    ap_b := (j ->> 'appeal_id')::uuid;
    j2 := pg_temp.wh_5915_call(u_b, format('select public.file_my_appeal(%L, %L)::text', d_s7, 'Peço revisão desta decisão, segunda tentativa'));
    res := res || jsonb_build_object('id','A1.1','ok',
      j ->> 'status' = 'FILED' and j2 ->> 'status' = 'ALREADY_FILED' and (j2 ->> 'appeal_id')::uuid = ap_b
      and public.network_status_for(u_b) ->> 'status' = 'RESTRICTED'
      and (select count(*) from public.network_appeal a where a.decision_id = d_s7) = 1
      and public.network_restriction_info(u_b) ->> 'kind' = 'SUSPENSION',
      'detail','um recurso por decisão, apresentado durante a restrição; o recurso não suspende a medida');
    d_bw := pg_temp.wh_5915_dec(u_b, 'WARNING', clock_timestamp() - interval '16 days', u_m);
    j := pg_temp.wh_5915_call(u_b, format('select public.file_my_appeal(%L, %L)::text', d_bw, 'Peço revisão desta decisão antiga, fora do prazo'));
    res := res || jsonb_build_object('id','A1.2','ok',
      j = '{"status": "DEADLINE_PASSED"}'::jsonb and not exists (select 1 from public.network_appeal a where a.decision_id = d_bw),
      'detail','recurso depois de 15 dias da decisão é recusado');

    -- B. Meta de cinco dias úteis (A4): administrativa, sem efeito automático -------------------------------------
    j := pg_temp.wh_5915_call(u_r, 'select public.moderation_list_reviews()::text');
    v_at := (select a.filed_at from public.network_appeal a where a.id = ap_b);
    update public.network_appeal a set filed_at = clock_timestamp() - interval '20 days' where a.id = ap_b;
    j2 := pg_temp.wh_5915_call(u_m, 'select public.moderation_sanction_indicators()::text');
    res := res || jsonb_build_object('id','B1.1','ok',
      public.network_business_due('2026-12-24 15:00:00-03'::timestamptz, 5) = '2027-01-05 00:00:00-03'::timestamptz
      and public.network_business_due('2027-02-05 10:00:00-03'::timestamptz, 2) = '2027-02-12 00:00:00-03'::timestamptz
      and public.network_business_due('2026-12-26 10:00:00-03'::timestamptz, 1) = '2026-12-29 00:00:00-03'::timestamptz
      and (pg_temp.wh_5915_item(j, 'items', 'appeal_id', ap_b) ->> 'due_by')::timestamptz
          = public.network_business_due(v_at, 5)
      and (j2 ->> 'appeals_overdue')::integer >= 1 and j2 ->> 'holiday_calendar_until' = '2028-12-25'
      and (select a.status from public.network_appeal a where a.id = ap_b) = 'PENDING'
      and public.network_restriction_info(u_b) ->> 'kind' = 'SUSPENSION'
      and not exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
                       where s.nspname = 'public' and p.prosrc ~* 'network_business_due' and p.prosrc ~* 'update\s+public\.network_(appeal|decision)'),
      'detail','meta em dias úteis (America/Sao_Paulo; fins de semana, Natal, Ano Novo e Carnaval fora): 5 para recurso, 2 para cautelar; vencida, só aparece nos indicadores — não anula, não altera nem aprova nada');

    v_txt := pg_temp.wh_5915_call(u_k, format('select public.admin_grant_appeal_reviewer(%L, %L)::text', u_m, 'designação de revisão de teste')) ->> 'status';
    j := pg_temp.wh_5915_call(u_m, format('select public.moderation_review_appeal(%L, ''UPHOLD'', null, %L, %L)::text', ap_b, 'Revisão INTERNA: Mantida após nova análise dos elementos do caso', 'Resultado comunicado: Mantida após nova análise dos elementos do caso'));
    j2 := pg_temp.wh_5915_call(u_c, format('select public.file_my_appeal(%L, %L)::text', d_s30, 'Peço revisão, a troca foi cumprida por mim'));
    ap_c := (j2 ->> 'appeal_id')::uuid;
    j3 := pg_temp.wh_5915_call(u_r, format('select public.moderation_review_appeal(%L, ''UPHOLD'', null, %L, %L)::text', ap_c, 'Revisão INTERNA: Mantida após nova análise dos elementos do caso', 'Resultado comunicado: Mantida após nova análise dos elementos do caso'));
    j4 := pg_temp.wh_5915_call(u_r, 'select public.moderation_list_reviews()::text');
    j5 := pg_temp.wh_5915_call(u_m, 'select public.moderation_list_reviews()::text');
    j6 := pg_temp.wh_5915_call(u_n, 'select public.moderation_list_reviews()::text');
    res := res || jsonb_build_object('id','R1.1','ok',
      v_txt = 'GRANTED' and j = '{"status": "SAME_PERSON"}'::jsonb and j2 ->> 'status' = 'FILED'
      and j3 = '{"status": "NOT_FOUND"}'::jsonb
      and position(ap_b::text in j4::text) > 0 and position(ap_c::text in j4::text) = 0
      and position(ap_b::text in j5::text) = 0 and position(ap_c::text in j5::text) = 0
      and position(ap_b::text in j6::text) > 0 and position(ap_c::text in j6::text) > 0
      and (select a.status from public.network_appeal a where a.id = ap_b) = 'PENDING',
      'detail','revisor diferente do decisor (SAME_PERSON) e fora das partes (NOT_FOUND); a fila de cada revisor só traz o que ele pode rever');

    n5 := (select count(*) from public.network_moderation_notice);
    j := pg_temp.wh_5915_call(u_r, format('select public.moderation_review_appeal(%L, ''ANNUL'', null, %L, %L)::text', ap_b,
                                          'Revisão INTERNA: tentativa com texto comunicado inadequado',
                                          'Resultado comunicado: você enviou informações pessoais na conversa'));
    v_f3 := concat_ws(';', j ->> 'status', j ->> 'reason',
                      (select a.status from public.network_appeal a where a.id = ap_b),
                      (select count(*) from public.network_decision_event e where e.decision_id = d_s7)::text,
                      ((select count(*) from public.network_moderation_notice) = n5)::text,
                      (select string_agg(k, ',' order by k) from jsonb_object_keys(j) k));
    j := pg_temp.wh_5915_call(u_r, format('select public.moderation_review_appeal(%L, ''ANNUL'', null, %L, %L)::text', ap_b, 'Revisão INTERNA: Anulada: os elementos não sustentam a medida aplicada', 'Resultado comunicado: Anulada: os elementos não sustentam a medida aplicada'));
    j2 := pg_temp.wh_5915_call(u_c, 'select public.list_my_connection_requests(''RECEIVED'')::text');
    j3 := pg_temp.wh_5915_call(u_b, format('select public.list_my_messages(%L, null, 10)::text', c_db));
    res := res || jsonb_build_object('id','A1.3','ok',
      j = '{"status": "ANNULLED"}'::jsonb
      and public.network_status_for(u_b) ->> 'status' = 'ACTIVE' and public.network_status_for(u_b) -> 'restriction' = 'null'::jsonb
      and position(q_bc::text in j2::text) > 0
      and (select public.network_request_status(q, u_c) from public.network_connection_request q where q.id = q_bc) = 'PENDING'
      and j3 = '{"status": "CLOSED"}'::jsonb
      and exists (select 1 from public.network_connection n0 where n0.user_low = least(u_b, u_d) and n0.user_high = greatest(u_b, u_d) and n0.ended_at is not null)
      and (select d.ends_at = d.starts_at + interval '7 days' from public.network_decision d where d.id = d_s7)
      and exists (select 1 from public.network_moderation_notice nt where nt.recipient_id = u_b and nt.decision_id = d_s7 and nt.kind = 'APPEAL_RESULT'),
      'detail','anulação: efeito cessa na hora; pendência ainda válida volta ao destinatário; bloqueio e conexão encerrada continuam; o fato original fica registrado');

    j := pg_temp.wh_5915_call(u_n, format('select public.moderation_review_appeal(%L, ''REDUCE'', ''TERMINATION'', %L, %L)::text', ap_c, 'Revisão INTERNA: Redução proporcional ao contexto apresentado', 'Resultado comunicado: Redução proporcional ao contexto apresentado'));
    j2 := pg_temp.wh_5915_call(u_n, format('select public.moderation_review_appeal(%L, ''REDUCE'', ''SUSPENSION_30'', %L, %L)::text', ap_c, 'Revisão INTERNA: Redução proporcional ao contexto apresentado', 'Resultado comunicado: Redução proporcional ao contexto apresentado'));
    v_end := public.network_decision_end(d_s30);
    j3 := pg_temp.wh_5915_call(u_n, format('select public.moderation_review_appeal(%L, ''REDUCE'', ''SUSPENSION_7'', %L, %L)::text', ap_c, 'Revisão INTERNA: Redução proporcional ao contexto apresentado', 'Resultado comunicado: Redução proporcional ao contexto apresentado'));
    res := res || jsonb_build_object('id','A1.4','ok',
      j = '{"status": "INVALID"}'::jsonb and j2 = j and j3 = '{"status": "REDUCED"}'::jsonb
      and public.network_decision_end(d_s30) = (select d.starts_at + interval '7 days' from public.network_decision d where d.id = d_s30)
      and public.network_decision_end(d_s30) <= v_end
      and public.network_decision_kind(d_s30) = 'SUSPENSION_7'
      and (select d.kind = 'SUSPENSION_30' and d.ends_at = d.starts_at + interval '30 days' from public.network_decision d where d.id = d_s30)
      and (select a.status = 'REDUCED' and a.reduced_to = 'SUSPENSION_7' from public.network_appeal a where a.id = ap_c),
      'detail','redução: só para medida mais leve e nunca prolonga (fim = início + nova duração, limitado ao fim vigente); o fato original continua registrado');

    d_cx := pg_temp.wh_5915_dec(u_c, 'SUSPENSION_7', clock_timestamp() - interval '6 days', u_m);
    j := pg_temp.wh_5915_call(u_c, format('select public.file_my_appeal(%L, %L)::text', d_cx, 'Peço revisão desta outra decisão também'));
    ap_cx := (j ->> 'appeal_id')::uuid;
    j2 := pg_temp.wh_5915_call(u_n, format('select public.moderation_review_appeal(%L, ''ANNUL'', null, %L, %L)::text', ap_cx, 'Revisão INTERNA: Anulada: decisão sem fundamento suficiente no caso', 'Resultado comunicado: Anulada: decisão sem fundamento suficiente no caso'));
    res := res || jsonb_build_object('id','A1.5','ok',
      j ->> 'status' = 'FILED' and j2 = '{"status": "ANNULLED"}'::jsonb
      and public.network_status_for(u_c) ->> 'status' = 'RESTRICTED'
      and (public.network_restriction_info(u_c) ->> 'ends_at')::timestamptz = public.network_decision_end(d_s30)
      and public.network_decision_end(d_cx) <= clock_timestamp(),
      'detail','sanções simultâneas e independentes: anular uma não revoga a outra; a restrição segue até o fim efetivo da que continua');

    -- T. Encerramento compulsório e retorno ----------------------------------------------------------------------
    j := pg_temp.wh_5915_repmsg(u_a, c_ah, h1, 'HARASSMENT');
    r_h := (j ->> 'report_id')::uuid;
    select r0.case_id into v_ch from public.network_report r0 where r0.id = r_h;
    j := pg_temp.wh_5915_call(u_m, format('select public.moderation_start_review(%L, %L)::text', v_ch, 'início da apuração do caso'));
    j := pg_temp.wh_5915_decide(u_m, v_ch, 'TERMINATION', 'HARASSMENT', 'HARASSMENT_THREAT', null, null);
    d_t := (j ->> 'decision_id')::uuid;
    j2 := pg_temp.wh_5915_call(u_a, format('select public.list_my_messages(%L, null, 10)::text', c_ah));
    j3 := pg_temp.wh_5915_call(u_h, format('select public.list_my_messages(%L, null, 10)::text', c_ah));
    res := res || jsonb_build_object('id','T1.1','ok',
      j ->> 'status' = 'DECIDED'
      and (select p.status = 'LEFT' and p.left_at is not null from public.network_participation p where p.user_id = u_h)
      and not exists (select 1 from public.network_consent cs where cs.user_id = u_h)
      and public.network_status_for(u_h) ->> 'status' = 'LEFT'
      and (public.network_status_for(u_h) ->> 'left_by_moderation')::boolean
      and public.network_restriction_info(u_h) = '{"kind": "TERMINATION", "ends_at": null}'::jsonb
      and (select d.ends_at is null from public.network_decision d where d.id = d_t)
      and j2 ->> 'status' = 'OK' and j2 -> 'conversation' ->> 'state' = 'CLOSED'
      and j3 = '{"status": "NOT_PARTICIPANT"}'::jsonb,
      'detail','encerramento administrativo: efeitos da saída homologada sem ação do sancionado; o outro lê por 30 dias; o encerrado não lê');
    -- H volta a preparar o perfil (o que save_my_network_profile faria) e confirma os documentos de novo.
    update public.network_participation p set status = 'PREPARING', updated_at = now() where p.user_id = u_h;
    insert into public.network_consent (user_id, purpose, version)
    select u_h, d.purpose, d.version from public.network_consent_document d
     where d.status = 'PUBLISHED' and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION');
    j := pg_temp.wh_5915_call(u_h, 'select public.activate_my_network_participation()::text');
    res := res || jsonb_build_object('id','T1.2','ok',
      j ->> 'error' = 'NOT_ELIGIBLE'
      and public.network_status_for(u_h) -> 'missing' = '["NETWORK_RESTRICTED"]'::jsonb
      and (select p.status from public.network_participation p where p.user_id = u_h) = 'PREPARING',
      'detail','sem retorno automático: mesmo com perfil e documentos completos, ativar é recusado enquanto o encerramento vigorar');
    j := pg_temp.wh_5915_call(u_h, format('select public.request_my_return(%L, %L)::text', d_t, 'Peço o retorno à Rede, entendi as regras'));
    j2 := pg_temp.wh_5915_call(u_h, 'select public.list_my_moderation_decisions()::text');
    -- d_tt pertence ao caso v_c2 (com evidência), para provar a validação também na revisão do pedido de retorno.
    d_tt := pg_temp.wh_5915_dec(u_t, 'TERMINATION', clock_timestamp() - interval '13 months', u_m,
                                (select p.left_at from public.network_participation p where p.user_id = u_t), v_c2);
    j3 := pg_temp.wh_5915_call(u_t, format('select public.request_my_return(%L, %L)::text', d_tt, 'Peço o retorno à Rede, entendi as regras'));
    q_t := (j3 ->> 'request_id')::uuid;
    j4 := pg_temp.wh_5915_call(u_t, format('select public.request_my_return(%L, %L)::text', d_tt, 'Peço o retorno à Rede, segunda tentativa'));
    res := res || jsonb_build_object('id','T1.3','ok',
      j = '{"status": "TOO_EARLY"}'::jsonb
      and j2 ->> 'status' = 'OK' and pg_temp.wh_5915_item(j2, 'decisions', 'decision_id', d_t) ->> 'state' = 'IN_EFFECT'
      and (pg_temp.wh_5915_item(j2, 'decisions', 'decision_id', d_t) ->> 'return_available_from')::timestamptz
          = (select d.decided_at + interval '12 months' from public.network_decision d where d.id = d_t)
      and j3 ->> 'status' = 'REQUESTED' and j4 = '{"status": "ALREADY_PENDING"}'::jsonb,
      'detail','retorno só a partir de 12 meses (antes: TOO_EARLY), um pedido pendente por vez; o encerrado acompanha tudo pela conta, fora da Rede');
    n5 := (select count(*) from public.network_moderation_notice);
    j := pg_temp.wh_5915_call(u_r, format('select public.moderation_review_return(%L, ''GRANT'', %L, %L)::text', q_t,
                                          'Revisão INTERNA: tentativa com texto comunicado inadequado',
                                          'Resultado comunicado: retorno apesar de informações pessoais durante a conversa'));
    res := res || jsonb_build_object('id','F1.3','ok',
      v_f3 = 'PUBLIC_TEXT_REJECTED;PROTECTED_CONTENT;PENDING;0;true;reason,status'
      and j = '{"status": "PUBLIC_TEXT_REJECTED", "reason": "PROTECTED_CONTENT"}'::jsonb
      and (select q.status from public.network_return_request q where q.id = q_t) = 'PENDING'
      and not exists (select 1 from public.network_decision_event e where e.decision_id = d_tt)
      and (select count(*) from public.network_moderation_notice) = n5
      and position('informa' in j::text) = 0,
      'detail','revisão de recurso e de pedido de retorno: texto comunicado com trecho protegido recusado antes de qualquer gravação (recurso e pedido seguem pendentes, sem evento nem aviso); a resposta traz só status e motivo, nunca o trecho');
    n := (select count(*) from public.network_connection);
    n2 := (select count(*) from public.network_connection_request);
    j := pg_temp.wh_5915_call(u_r, format('select public.moderation_review_return(%L, ''GRANT'', %L, %L)::text', q_t, 'Revisão INTERNA: Retorno concedido após análise individual do pedido', 'Resultado comunicado: Retorno concedido após análise individual do pedido'));
    res := res || jsonb_build_object('id','T1.4','ok',
      j = '{"status": "GRANTED"}'::jsonb
      and public.network_restriction_info(u_t) is null
      and (select p.status from public.network_participation p where p.user_id = u_t) = 'LEFT'
      and (select n0.ended_at is not null from public.network_connection n0 where n0.id = c_at)
      and (select count(*) from public.network_connection) = n and (select count(*) from public.network_connection_request) = n2
      and not exists (select 1 from public.network_consent cs where cs.user_id = u_t)
      and exists (select 1 from public.network_moderation_notice nt where nt.recipient_id = u_t and nt.kind = 'RETURN_RESULT')
      and (public.network_status_for(u_t) ->> 'left_by_moderation')::boolean
      and not (public.network_status_for(u_t) -> 'missing' ? 'NETWORK_RESTRICTED'),
      'detail','retorno concedido: a restrição termina e a pessoa volta como participante nova; nenhuma conexão, solicitação, conversa ou autorização é restaurada');
    j := pg_temp.wh_5915_call(u_x, 'select public.leave_my_network_participation()::text');
    res := res || jsonb_build_object('id','T1.5','ok',
      j ->> 'status' = 'LEFT'
      and not (public.network_status_for(u_x) ->> 'left_by_moderation')::boolean
      and exists (select 1 from public.network_consent_event e where e.user_id = u_x and e.reason = 'LEAVE')
      and not exists (select 1 from public.network_consent_event e where e.user_id = u_x and e.reason = 'MODERATION')
      and exists (select 1 from public.network_consent_event e where e.user_id = u_h and e.reason = 'MODERATION' and e.action = 'REVOKED')
      and not exists (select 1 from public.network_consent_event e where e.user_id = u_h and e.reason = 'LEAVE')
      and (select d.participation_left_at from public.network_decision d where d.id = d_t)
          = (select p.left_at from public.network_participation p where p.user_id = u_h)
      and exists (select 1 from public.network_sanction_audit au where au.decision_id = d_t and au.action = 'DECISION'),
      'detail','saída voluntária (LEAVE) e encerramento compulsório (MODERATION, marca na decisão e no estado) nunca se confundem — nem nos registros nem para a pessoa');

    -- K. Conflito de interesses (DR8) -------------------------------------------------------------------------------
    j := pg_temp.wh_5915_repmsg(u_a, c_am, m1, 'OFFENSIVE');
    r_m := (j ->> 'report_id')::uuid;
    select r0.case_id into v_cm from public.network_report r0 where r0.id = r_m;
    v_txt := pg_temp.wh_5915_call(u_k, format('select public.admin_grant_network_moderator(%L, true, %L)::text', u_m, 'autorização de identificação de teste')) ->> 'status';
    n := (select count(*) from public.network_moderation_access a where a.case_id = v_cm);
    j := pg_temp.wh_5915_call(u_m, 'select public.moderation_list_cases()::text');
    j2 := pg_temp.wh_5915_call(u_n, 'select public.moderation_list_cases()::text');
    v_err := concat_ws(';',
      pg_temp.wh_5915_call(u_m, format('select public.moderation_get_case(%L, %L)::text', v_cm, 'tentativa no próprio caso')) ->> 'status',
      pg_temp.wh_5915_call(u_m, format('select public.moderation_start_review(%L, %L)::text', v_cm, 'tentativa no próprio caso')) ->> 'status',
      pg_temp.wh_5915_call(u_m, format('select public.moderation_set_priority(%L, ''CRITICAL'', %L)::text', v_cm, 'tentativa no próprio caso')) ->> 'status',
      pg_temp.wh_5915_call(u_m, format('select public.moderation_add_note(%L, %L)::text', v_cm, 'tentativa no próprio caso')) ->> 'status',
      pg_temp.wh_5915_call(u_n, format('select public.moderation_start_review(%L, %L)::text', v_cm, 'apuração por moderador independente')) ->> 'status',
      pg_temp.wh_5915_call(u_m, format('select public.moderation_get_evidence(%L, %L, %L)::text', v_cm, r_m, 'tentativa no próprio caso')) ->> 'status',
      pg_temp.wh_5915_call(u_m, format('select public.moderation_reveal_reporter(%L, %L, %L)::text', v_cm, r_m, 'tentativa no próprio caso')) ->> 'status',
      pg_temp.wh_5915_decide(u_m, v_cm, 'WARNING', 'OFFENSIVE', 'CONVERSATION_MISUSE', null, null) ->> 'status',
      pg_temp.wh_5915_call(u_m, format('select public.moderation_decision_options(%L)::text', v_cm)) ->> 'status',
      pg_temp.wh_5915_call(u_m, format('select public.moderation_hold_evidence(%L, ''SAFETY_INVESTIGATION'', %L, 30)::text', v_cm, 'Preservação pedida pelo próprio denunciado no caso')) ->> 'status',
      pg_temp.wh_5915_call(u_m, format('select public.moderation_close_case(%L, %L)::text', v_cm, 'tentativa no próprio caso')) ->> 'status');
    j9 := pg_temp.wh_5915_decide(u_n, v_cm, 'PRECAUTION', 'OFFENSIVE', 'CONVERSATION_MISUSE', 3, null);
    res := res || jsonb_build_object('id','K1.1','ok',
      v_txt = 'GRANTED' and j ->> 'status' = 'OK' and j9 = '{"status": "NOT_GRAVE"}'::jsonb
      and position(v_cm::text in j::text) = 0 and position(v_cm::text in j2::text) > 0
      and v_err = 'NOT_FOUND;NOT_FOUND;NOT_FOUND;NOT_FOUND;IN_REVIEW;NOT_FOUND;NOT_FOUND;NOT_FOUND;NOT_FOUND;NOT_FOUND;NOT_FOUND'
      and (select count(*) from public.network_moderation_access a where a.case_id = v_cm and a.moderator_id = u_m) = 0
      and (select c.status from public.network_case c where c.id = v_cm) = 'IN_REVIEW',
      'detail','conflito de interesses: o moderador denunciado não vê o caso na fila, não consulta, não revela, não decide nem encerra; o moderador independente apura (cautelar em categoria não grave recusada)');

    -- N. Avisos e informação ao denunciante (DR7) --------------------------------------------------------------------
    j := pg_temp.wh_5915_call(u_b, 'select public.list_my_moderation_decisions()::text');
    j2 := pg_temp.wh_5915_call(u_a, 'select public.list_my_reports()::text');
    j3 := pg_temp.wh_5915_call(u_b, 'select public.mark_my_moderation_notices_read()::text');
    res := res || jsonb_build_object('id','N1.1','ok',
      j ->> 'status' = 'OK' and (j ->> 'unread')::integer >= 4
      and (select count(*) from jsonb_array_elements(j -> 'notices') x where x ->> 'kind' = 'APPEAL_RESULT') = 1
      and pg_temp.wh_5915_item(j, 'decisions', 'decision_id', d_s7) ->> 'state' = 'ANNULLED'
      and pg_temp.wh_5915_item(j, 'decisions', 'decision_id', d_w) -> 'rule' ->> 'terms_ref' = '§10.1 (c)'
      and position('Ke a' in j::text) = 0 and position('Ke d' in j::text) = 0
      and not exists (select 1 from unnest(array[u_a, u_d, u_m, u_r, u_n, v_c1, v_c2]) s(id) where position(s.id::text in j::text) > 0)
      and position('Ke-msg' in j::text) = 0
      and position('INTERNA' in j::text) = 0 and position('Fundamentação comunicada' in j::text) > 0
      and position('Resultado comunicado' in j::text) > 0
      and not exists (select 1 from jsonb_array_elements(j -> 'decisions') x
                       where x ? 'rationale' or x ? 'reclassification' or (x -> 'appeal') ? 'review_rationale')
      and j2 ->> 'status' = 'OK'
      and (select bool_and(x ->> 'status' = 'CONCLUDED') from jsonb_array_elements(j2 -> 'reports') x
            where (x ->> 'report_id')::uuid in (r_a1, r_a2))
      and position('SUSPENSION' in j2::text) = 0 and position('WARNING' in j2::text) = 0 and position('PRECAUTION' in j2::text) = 0
      and (j3 ->> 'marked')::integer = (j ->> 'unread')::integer,
      'detail','avisos privados com categoria, regra (código e versão), medida, vigência e recurso; só a fundamentação COMUNICADA (nunca a interna), sem denunciante, moderador, caso nem mensagens; o denunciante só vê Concluída');

    -- L. Cautelar levantada no encerramento sem ação; sem cadeia de cautelares ----------------------------------------
    j := pg_temp.wh_5915_repmsg(u_a, c_ad, d1, 'FRAUD');
    r_d := (j ->> 'report_id')::uuid;
    select r0.case_id into v_cd from public.network_report r0 where r0.id = r_d;
    j := pg_temp.wh_5915_call(u_m, format('select public.moderation_start_review(%L, %L)::text', v_cd, 'início da apuração do caso'));
    j := pg_temp.wh_5915_call(u_m, format('select public.moderation_get_evidence(%L, %L, %L)::text', v_cd, r_d, 'verificar o relato de fraude'));
    j := pg_temp.wh_5915_decide(u_m, v_cd, 'PRECAUTION', 'FRAUD', 'DECEPTION_FRAUD', 2, null);
    d_pd := (j ->> 'decision_id')::uuid;
    v_txt := public.network_status_for(u_d) ->> 'status';
    j2 := pg_temp.wh_5915_call(u_m, format('select public.moderation_close_case(%L, %L)::text', v_cd, 'relatos insuficientes para medida definitiva'));
    j3 := pg_temp.wh_5915_repmsg(u_a, c_ad, d2, 'FRAUD');
    select r0.case_id into v_cd2 from public.network_report r0 where r0.id = (j3 ->> 'report_id')::uuid;
    j4 := pg_temp.wh_5915_call(u_m, format('select public.moderation_start_review(%L, %L)::text', v_cd2, 'início da apuração do caso'));
    j4 := pg_temp.wh_5915_call(u_m, format('select public.moderation_get_evidence(%L, %L, %L)::text', v_cd2, (j3 ->> 'report_id')::uuid, 'verificar o relato de fraude'));
    j5 := pg_temp.wh_5915_decide(u_m, v_cd2, 'PRECAUTION', 'FRAUD', 'DECEPTION_FRAUD', 2, null);
    res := res || jsonb_build_object('id','L1.1','ok',
      j ->> 'status' = 'DECIDED' and v_txt = 'RESTRICTED' and j2 = '{"status": "CLOSED"}'::jsonb
      and exists (select 1 from public.network_decision_event e where e.decision_id = d_pd and e.kind = 'LIFTED')
      and public.network_status_for(u_d) ->> 'status' = 'ACTIVE'
      and exists (select 1 from public.network_moderation_notice nt where nt.recipient_id = u_d and nt.kind = 'PRECAUTION_LIFTED')
      and j5 = '{"status": "PRECAUTION_RECENT"}'::jsonb,
      'detail','encerrar sem ação levanta a cautelar na hora (com aviso); nova cautelar para a mesma pessoa em 30 dias é recusada (sem prorrogação por cadeia)');
    j := pg_temp.wh_5915_decide2(u_m, v_cd2, 'WARNING', 'OFFENSIVE', 'DECEPTION_FRAUD', null,
                                 'Fundamentação comunicada: a conduta apurada viola a regra aplicada',
                                 'Reenquadramento: a evidência consultada mostra ofensas, além do relato de fraude');
    j2 := pg_temp.wh_5915_decide2(u_m, v_cd2, 'WARNING', 'OFFENSIVE', 'CONVERSATION_MISUSE', null,
                                  'Fundamentação comunicada: a conduta apurada viola a regra aplicada',
                                  'Reenquadramento: a evidência consultada mostra ofensas, além do relato de fraude');
    d_rc := (j2 ->> 'decision_id')::uuid;
    res := res || jsonb_build_object('id','V1.2','ok',
      j = '{"status": "RULE_CATEGORY_MISMATCH"}'::jsonb and j2 ->> 'status' = 'DECIDED'
      and (select d.category = 'OFFENSIVE' and d.case_categories = array['FRAUD'] and d.reclassification like 'Reenquadramento:%'
             from public.network_decision d where d.id = d_rc)
      and exists (select 1 from public.network_sanction_audit au where au.decision_id = d_rc and au.justification like '%Reenquadramento:%'),
      'detail','reenquadramento fundamentado preservado: só com evidência consultada por quem decide e regra que enquadre a nova categoria; categorias relatadas e motivo ficam registrados na decisão e na auditoria');

    -- I. Imutabilidade --------------------------------------------------------------------------------------------
    v_err := concat_ws(';',
      pg_temp.wh_5915_try(format('update public.network_decision set public_rationale = %L where id = %L', 'Fundamentação reescrita depois do fato registrado', d_w)),
      pg_temp.wh_5915_try(format('update public.network_decision set ends_at = ends_at + interval ''1 day'' where id = %L', d_s7)),
      pg_temp.wh_5915_try(format('update public.network_decision set subject_id = %L where id = %L', u_x, d_w)),
      pg_temp.wh_5915_try(format('update public.network_decision_event set effect_ends_at = effect_ends_at + interval ''1 day'' where decision_id = %L', d_s7)),
      pg_temp.wh_5915_try('update public.network_sanction_audit set justification = ''alterada depois'''));
    j := pg_temp.wh_5915_call(u_m, format('select public.moderation_review_appeal(%L, ''ANNUL'', null, %L, %L)::text', ap_b, 'Revisão INTERNA: Segunda revisão do mesmo recurso não é permitida', 'Resultado comunicado: Segunda revisão do mesmo recurso não é permitida'));
    res := res || jsonb_build_object('id','I1.1','ok',
      v_err = 'APPEND_ONLY;APPEND_ONLY;APPEND_ONLY;APPEND_ONLY;APPEND_ONLY'
      and j ->> 'status' in ('ALREADY_REVIEWED', 'SAME_PERSON')
      and (select d.rationale from public.network_decision d where d.id = d_w) = 'Fundamentação INTERNA do harness 5915: elementos do caso, contexto e consultas',
      'detail','decisão, eventos e auditoria são só inclusão (até para o papel do banco): fatos e efeitos não se reescrevem; recurso revisto não se revê de novo');

    -- P. Retenção (A4, DR6) ---------------------------------------------------------------------------------------
    j := pg_temp.wh_5915_call(u_h, format('select public.file_my_appeal(%L, %L)::text', d_t, 'Peço revisão do encerramento, fora da Rede'));
    ap_h := (j ->> 'appeal_id')::uuid;
    j2 := pg_temp.wh_5915_call(u_n, format('select public.moderation_close_case(%L, %L)::text', v_cm, 'relatos insuficientes nesta etapa'));
    j3 := pg_temp.wh_5915_call(u_n, format('select public.moderation_hold_evidence(%L, ''LEGAL_OBLIGATION'', %L, 30)::text', v_cm, 'Preservação por requisição formal ainda em análise jurídica'));
    v_hold := (j3 ->> 'hold_id')::uuid;
    j4 := pg_temp.wh_5915_call(u_n, format('select public.moderation_hold_evidence(%L, ''LEGAL_OBLIGATION'', %L, 30)::text', v_cm, 'Segunda preservação simultânea no mesmo caso'));
    j5 := pg_temp.wh_5915_call(u_n, format('select public.moderation_hold_evidence(%L, ''LEGAL_OBLIGATION'', %L, 120)::text', v_c1, 'Preservação longa demais para o limite do caso'));
    update public.network_case c set closed_at = clock_timestamp() - interval '181 days'
     where c.id in (v_c1, v_cc, v_ch, v_cm);
    j6 := public.network_report_purge();
    v_txt := concat_ws(';', exists (select 1 from public.network_case c where c.id = v_c1)::text,
                            exists (select 1 from public.network_case c where c.id = v_ch)::text,
                            exists (select 1 from public.network_report_evidence e where e.report_id = r_h)::text,
                            exists (select 1 from public.network_case c where c.id = v_cm)::text,
                            exists (select 1 from public.network_case c where c.id = v_cc)::text,
                            exists (select 1 from public.network_decision d where d.id = d_s30)::text);
    j7 := pg_temp.wh_5915_call(u_n, format('select public.moderation_release_evidence_hold(%L, %L)::text', v_hold, 'Requisição encerrada, preservação dispensada'));
    j8 := public.network_report_purge();
    res := res || jsonb_build_object('id','P1.1','ok',
      j ->> 'status' = 'FILED' and j2 = '{"status": "CLOSED"}'::jsonb and j3 ->> 'status' = 'HELD'
      and j4 = '{"status": "HOLD_ACTIVE"}'::jsonb and j5 = '{"status": "INVALID"}'::jsonb
      and v_txt = 'true;true;true;true;false;true'
      and j7 = '{"status": "RELEASED"}'::jsonb
      and not exists (select 1 from public.network_case c where c.id = v_cm)
      and exists (select 1 from public.network_sanction_audit au where au.case_id = v_cm and au.action = 'EVIDENCE_HOLD'),
      'detail','evidências preservadas no prazo de recurso, com recurso pendente e com preservação excepcional limitada (até 90 dias, uma por vez); fora disso a purga de 180 dias segue; a decisão sobrevive à purga do caso');
    d_old := pg_temp.wh_5915_dec(u_x, 'WARNING', clock_timestamp() - interval '25 months', u_m);
    d_anon := pg_temp.wh_5915_dec(null, 'SUSPENSION_7', clock_timestamp() - interval '25 months', u_m);
    insert into public.network_sanction_audit (actor_id, action, justification, created_at)
    values (u_m, 'DECISION', 'registro antigo do harness para a purga', clock_timestamp() - interval '25 months');
    j := public.network_sanction_purge();
    res := res || jsonb_build_object('id','P1.2','ok',
      not exists (select 1 from public.network_decision d where d.id in (d_old, d_anon))
      and exists (select 1 from public.network_decision d where d.id = d_t)
      and exists (select 1 from public.network_decision d where d.id = d_tt)
      and exists (select 1 from public.network_decision d where d.id = d_x1)
      and not exists (select 1 from public.network_sanction_audit au where au.created_at < clock_timestamp() - interval '24 months')
      and (j ->> 'decisions_deleted')::integer = 2,
      'detail','retenção administrativa: decisão sai 24 meses depois do fim efetivo (sem identidade: 24 meses da decisão); encerramento vigente fica; auditoria de 24 meses');

    -- R2. Reversão do encerramento sem restauração (A2) ---------------------------------------------------------------
    n := (select count(*) from public.network_connection);
    n2 := (select count(*) from public.network_connection_request);
    n3 := (select count(*) from public.network_consent c where c.user_id = u_h);
    j := pg_temp.wh_5915_call(u_n, format('select public.moderation_review_appeal(%L, ''ANNUL'', null, %L, %L)::text', ap_h,
                                          'Revisão INTERNA: encerramento desproporcional ao conjunto apurado',
                                          'Resultado comunicado: a medida foi anulada após nova análise'));
    v_txt := public.network_status_for(u_h) ->> 'status';
    j2 := pg_temp.wh_5915_call(u_h, 'select public.activate_my_network_participation()::text');
    j3 := pg_temp.wh_5915_call(u_h, format('select public.list_my_messages(%L, null, 10)::text', c_ah));
    res := res || jsonb_build_object('id','R2.1','ok',
      j = '{"status": "ANNULLED"}'::jsonb and v_txt = 'PREPARING'
      and public.network_restriction_info(u_h) is null
      and (select count(*) from public.network_connection) = n and (select count(*) from public.network_connection_request) = n2
      and (select count(*) from public.network_consent c where c.user_id = u_h) = n3
      and j2 ->> 'status' = 'ACTIVE'
      and j3 = '{"status": "CLOSED"}'::jsonb
      and (select v.conv_state = 'CLOSED' and not v.sendable from public.network_conversation_view(c_ah, null, u_a) v),
      'detail','anulação do encerramento: a restrição cessa e nada é restaurado (conexões, solicitações, autorizações, conversa); a pessoa volta só por ação própria, com novas autorizações, e a conversa antiga segue encerrada');
    v_left := public.network_terminate_participation(u_y);
    d_y := pg_temp.wh_5915_dec(u_y, 'TERMINATION', clock_timestamp() - interval '10 days', u_m, v_left);
    j := pg_temp.wh_5915_call(u_y, format('select public.file_my_appeal(%L, %L)::text', d_y, 'Peço revisão do encerramento, foi um engano'));
    ap_y := (j ->> 'appeal_id')::uuid;
    j2 := pg_temp.wh_5915_call(u_n, format('select public.moderation_review_appeal(%L, ''REDUCE'', ''SUSPENSION_7'', %L, %L)::text', ap_y,
                                           'Revisão INTERNA: reduzida pela primeira ocorrência registrada',
                                           'Resultado comunicado: a medida foi reduzida para suspensão curta'));
    j3 := pg_temp.wh_5915_call(u_y, 'select public.list_my_moderation_decisions()::text');
    j4 := pg_temp.wh_5915_call(u_y, format('select public.request_my_return(%L, %L)::text', d_y, 'Peço o retorno à Rede depois da redução'));
    res := res || jsonb_build_object('id','R2.2','ok',
      v_left is not null and j ->> 'status' = 'FILED' and j2 = '{"status": "REDUCED"}'::jsonb
      and public.network_restriction_info(u_y) is null
      and (select p.status from public.network_participation p where p.user_id = u_y) = 'LEFT'
      and (public.network_status_for(u_y) ->> 'left_by_moderation')::boolean
      and not (public.network_status_for(u_y) -> 'missing' ? 'NETWORK_RESTRICTED')
      and not exists (select 1 from public.network_consent c where c.user_id = u_y)
      and pg_temp.wh_5915_item(j3, 'decisions', 'decision_id', d_y) ->> 'effective_kind' = 'SUSPENSION_7'
      and pg_temp.wh_5915_item(j3, 'decisions', 'decision_id', d_y) ->> 'state' = 'ENDED'
      and j4 = '{"status": "NOT_ELIGIBLE"}'::jsonb,
      'detail','redução do encerramento para suspensão já cumprida: a restrição cessa, a participação segue encerrada (marcada como compulsória) e nada é restaurado; retorno não se aplica — a pessoa reativa por conta própria');

    -- E2. Exclusão de conta -----------------------------------------------------------------------------------------
    delete from public.inventory i0 where i0.owner_user_id = u_c;
    delete from auth.users u where u.id = u_c;
    res := res || jsonb_build_object('id','E2.1','ok',
      (select d.subject_id is null from public.network_decision d where d.id = d_s30)
      and (select a.appellant_id is null from public.network_appeal a where a.id = ap_c)
      and exists (select 1 from public.network_decision_event e where e.decision_id = d_s30 and e.kind = 'REDUCED')
      and not exists (select 1 from public.network_moderation_notice nt where nt.recipient_id = u_c)
      and not exists (select 1 from public.network_decision d where d.subject_id = u_c),
      'detail','exclusão de conta: decisões e recursos ficam sem identidade (SET NULL, permitido pela imutabilidade), avisos saem; nada mais muda');

    -- N2. Nenhuma sanção automática ---------------------------------------------------------------------------------
    res := res || jsonb_build_object('id','N2.1','ok',
      not exists (select 1 from public.network_decision d
                   where d.id not in (d_x1, d_x2, d_cx, d_bw, d_tt, d_y)
                     and not exists (select 1 from public.network_sanction_audit au
                                      where au.decision_id = d.id and au.action = 'DECISION' and au.actor_id is not null))
      and (select count(*) from public.network_decision d where d.subject_id = u_d) = 2
      and not exists (select 1 from public.network_decision d where d.subject_id = u_a)
      and exists (select 1 from public.network_report r0 where r0.case_id = v_cd2)
      and not exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
                       where s.nspname = 'public' and p.proname like 'report%' and p.prosrc ~* 'network_decision'),
      'detail','nenhuma sanção automática: toda decisão vem de um moderador identificado; denúncias, mesmo repetidas, não geram medida');

    -- I2. Isolamento ------------------------------------------------------------------------------------------------
    j := pg_temp.wh_5915_call(u_a, 'select public.list_my_moderation_decisions()::text');
    v_err := concat_ws(';',
      pg_temp.wh_5915_call(u_a, format('select public.file_my_appeal(%L, %L)::text', d_w, 'Tentativa de recorrer de decisão alheia')) ->> 'status',
      pg_temp.wh_5915_call(u_a, format('select public.request_my_return(%L, %L)::text', d_t, 'Tentativa de pedir retorno alheio')) ->> 'status',
      pg_temp.wh_5915_call(u_x, 'select public.moderation_list_reviews()::text') ->> 'status',
      pg_temp.wh_5915_decide(u_x, v_cd2, 'WARNING', 'FRAUD', 'DECEPTION_FRAUD', null, null) ->> 'status',
      pg_temp.wh_5915_call(u_m, format('select public.mark_my_moderation_notices_read(array[%L]::uuid[])::text',
                                       (select nt.id from public.network_moderation_notice nt where nt.recipient_id = u_d limit 1))) ->> 'marked',
      pg_temp.wh_5915_call(u_m, 'select count(*)::text from public.network_decision') ->> 'error');
    res := res || jsonb_build_object('id','I2.1','ok',
      j ->> 'status' = 'OK' and j -> 'decisions' = '[]'::jsonb and j -> 'notices' = '[]'::jsonb
      and v_err like 'NOT_FOUND;NOT_FOUND;NOT_REVIEWER;NOT_MODERATOR;0;permission denied%',
      'detail','isolamento: ninguém vê, recorre ou marca decisões e avisos de outra pessoa; papéis conferidos no banco; tabelas fechadas');

    execute 'reset role';
    raise exception 'MS915' using errcode = 'P0001';
  exception when others then
    if sqlerrm <> 'MS915' then
      res := res || jsonb_build_object('id','X.1','ok', false, 'detail','erro inesperado: ' || sqlstate || ' ' || sqlerrm);
    end if;
  end;

  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);

  -- G. Fundações 5422–5427 intactas (corpos vigentes não substituídos) e retenções agendadas ------------------------
  res := res || jsonb_build_object('id','G1.1','ok',
    (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
      where s.nspname = 'public' and (p.proname, md5(p.prosrc)) in (
        ('accept_my_connection_request', '7e54a98b5f1c689e272519ff8217de2f'),
        ('admin_grant_network_moderator', '3a965ec0f9481e6a41943f217198aec8'),
        ('admin_revoke_network_moderator', '1d125eeaeb1155fcd27df68464fccbef'),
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
        ('list_my_reports', '53c9bcc4d384a3842dc3b68a0410adde'),
        ('list_my_trade_cards', '5d7fa2bca27c4f8468c743b3c31f6cdf'),
        ('mark_my_conversation_read', '4140c6b67e9a814c05644adddc57616c'),
        ('mark_my_message_notifications_read', 'f1841354bec96206dfbb1700498d2e1a'),
        ('mark_my_network_notifications_read', '64d92408b4ac61a604d0d7409f460592'),
        ('moderation_indicators', 'efbeda265c440c26611475ca32226cbb'),
        ('network_band_rank', 'a5e1178c6bcfa8e32271495f161c5e08'),
        ('network_block_core', 'e1b2fbe0452e3e380b71af0537e40e92'),
        ('network_block_purge', '0c10f00d4c8ed684fd3520ab3cd04011'),
        ('network_connection_suspended', '1c0b95fc17b9b3f6469e454482cb4a49'),
        ('network_conversation_view', '484451ebc0c27537507430acc414c531'),
        ('network_conversations_open', '1c0b95fc17b9b3f6469e454482cb4a49'),
        ('network_is_moderator', '6182b1fa15d868f1f4f1039d7d12982f'),
        ('network_message_purge', '9a870521855655ef6869b6ba4958d772'),
        ('network_message_send_core', 'b1cf623afc7820a7aaa519fbf561d421'),
        ('network_moderation_log', '6cbf4793dd759587c28cc0cab84e6e58'),
        ('network_opportunity_blocked', '64e565b788fe4aab57d914574db6b1bb'),
        ('network_opportunity_core', '54c8bbf63a54356687ecb6ef382ee1e3'),
        ('network_opportunity_hidden_core', '8fc7e73513d5ab528986e77303899c9e'),
        ('network_opportunity_hide_core', '5c45c9a093177070c360ad36e02090b2'),
        ('network_opportunity_unhide_core', '751d4b1ec710ac04bd1f57d34cdbb134'),
        ('network_pair_in_reach', '5510a0bb5163a9fff1aa27d3b3970870'),
        ('network_reach_rank', '5bfd71121cc11aa8b6ff50f75c81a595'),
        ('network_report_create', '3ecb23361d58fa52ff874378a421c794'),
        ('network_report_priority', '0ba64b12fd3dba0a0857053ce212c7a8'),
        ('network_request_accept_core', 'd449ef8bb730c50540d415c6adc19177'),
        ('network_request_card', '01bf77635d2ed67943acbb235c6f54b3'),
        ('network_request_left', '7ee2393a6b81eba91303402deb31a0cc'),
        ('network_request_match', '5c6ab486015285ed908f6ee7024555d1'),
        ('network_request_purge', 'f7e68cfbc0a74d1e02c41a8c9072a481'),
        ('network_request_send_core', '2276c17725251e6d732d12f5c615430b'),
        ('network_trade_cards_core', 'f8e708fbae040863bd5417bba278dd14'),
        ('network_trade_record', '6fb81d95b22424d8631b1029ac07a748'),
        ('network_unblock_core', 'df675f4dbf9a2ca819d33d979fb143bc'),
        ('refuse_my_connection_request', '5e94ca1930a36083b53b65e6b6518ffc'),
        ('report_collector', '7877c81e1214ffd9d8e21f8add3c89d7'),
        ('report_message', '796681ae9d3712e89a24e2c3234131db'),
        ('search_my_wishlist_trade', '574810035599defb994fecbb45450f5f'),
        ('send_my_connection_request', 'd07336830c6985404abb7cb544e6ac38'),
        ('send_my_message', '2c9b20cbddb64c894a1b6ab8961e96c1'),
        ('unblock_my_collector', '5a3cda54a9eebb2754f61d349ff20df8'),
        ('unhide_my_wishlist_opportunity', '79ff0deffb75988ef677253531a9ed42'))) = 59
    and exists (select 1 from cron.job jb where jb.jobname = 'network-requests-daily-purge' and jb.active)
    and exists (select 1 from cron.job jb where jb.jobname = 'network-messages-daily-purge' and jb.active)
    and exists (select 1 from cron.job jb where jb.jobname = 'network-blocks-daily-purge' and jb.active)
    and exists (select 1 from cron.job jb where jb.jobname = 'network-reports-daily-purge' and jb.active)
    and not public.network_connection_suspended(),
    'detail','59 corpos vigentes da 5422–5427 (não substituídos) intactos; retenções da CI-03a/b/c-1/c-2a agendadas; suspensão global desligada');

  e_counts := pg_temp.wh_5915_counts();
  res := res || jsonb_build_object('id','99.1','ok', b_counts = e_counts and current_user = session_user,
    'detail','resíduo zero (37 contagens) e papel restaurado');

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
  select seq, check_id, status, detail from pg_temp.wh_5915_validate();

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
  v_ok := coalesce(v_total = 45 and v_passes = 45 and v_gate = 'PASS' and v_trap and v_ms <= 60000, false);
  raise exception using
    errcode = case when v_ok then 'C3EOK' else 'C3ENO' end,
    message = 'MS_C3E ' || case when v_ok then 'APROVADO ' else 'REPROVADO ' end || jsonb_build_object(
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
