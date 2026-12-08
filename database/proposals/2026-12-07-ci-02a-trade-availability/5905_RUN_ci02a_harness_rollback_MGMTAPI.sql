/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5905_RUN_ci02a_harness_rollback_MGMTAPI.sql — validação funcional da 5419 (harness 5905 v1.2)
Status......: GERADO por build_5905_run.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Execução só com autorização
              expressa e específica, pelo executor STD-005 (CI02A_HARNESS_MANIFEST.txt, passo 2, modo write).
Canal.......: `supabase db query --file` (Management API): o texto inteiro é UMA transação IMPLÍCITA. Sem
              BEGIN/COMMIT/ROLLBACK/SET SESSION. A trava de COMMIT (T4) faz falhar qualquer confirmação; a
              sentinela (T9) SEMPRE aborta com SQLSTATE C2AOK (aprovado) ou C2ANO (reprovado): nada persiste.
              O executor registra "STOP: erro no passo 2" — comportamento PREVISTO (sentinela); o resultado
              está no stderr do passo 2.
Isolamento..: usuários, catálogo, coleção e fichário efêmeros do 5905 (criados e desfeitos dentro do próprio
              harness, resíduo conferido em 99.1); nenhuma conta, exemplar, coleção, fichário ou documento real
              é alterado; documentos gerais publicados só são LIDOS para o aceite canônico dos efêmeros.
Aprovação...: 36 verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms.
Fonte.......: 5905 v1.2 sha256 1cdc41b952874c5dd8e2ab7d5381b956e6d6d96a9634e563ee6f330b7825b531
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
     or to_regprocedure('public.set_my_trade_classification(uuid[], text)') is null then
    raise exception 'C2 T6: 5419 ausente — RECUSAR';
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

-- @@T8 harness 5905 v1.2 (texto integral, byte a byte)
/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5905 - Harness CI-02A (5419): titularidade, elegibilidade, proteção, transições, lote,
              estratégias, retirada automática ao organizar (P7) sem restauração, remoção do acervo,
              independência da Rede, resíduo zero
Versão......: 1.2 (2026-12-07, CI-02A REVIEW-FIX-01: invariantes de contagem em toda chamada; usuários efêmeros
              aceitam os documentos gerais publicados pelo cadastro canônico; 1.1: motivos; 1.0: rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Prova DINÂMICA da 5419. Sem ambiente isolado: executar SOMENTE
              sob o protocolo controlado já usado nos harnesses V1-13 (transação explícita READ WRITE
              terminada em ROLLBACK, conexão direta única, psql), depois da 5419, com autorização expressa e
              específica (TEST autorizado ou E4). Sem BEGIN/COMMIT próprios; não é comando de produção.
              Usuários, catálogo, coleção e fichário são EFÊMEROS: criados dentro de um bloco que termina
              sempre em exceção (desfeito no próprio bloco) e conferidos pelo resíduo zero (99.1). Nenhuma
              conta ou exemplar real é lido ou alterado.

  begin;
  select * from pg_temp.wh_5905_validate();   -- depois de carregar este arquivo
  rollback;
  -- GATE esperado: 36/36 PASS

Usuários efêmeros: A adulto (titular) · B adulto (outro titular) · M 17 anos (menor).
Exemplares de A (grupo = variante + idioma):
  K1/pt: x1 NM, x2 LP, x3 M      → KEEP_ONE mantém x3 (melhor condição)
  K2/pt: y1                      → cópia única
  K2/en: z1 (em coleção CS), z2  → z1 preservado; z2 candidato nas duas estratégias
  K1/en: r1                      → cópia única (usada na remoção do acervo)
  KEEP_ONE = {x1, x2, z2}; ALL_FREE = {x1, x2, x3, y1, z2, r1}; z1 nunca.
B: b1. M: m1.

Limitações declaradas:
  L1 SET LOCAL ROLE prova o banco, não o JWT do PostgREST.
  L2 Concorrência disponibilizar × organizar: provada por raciocínio de travas (README §3), não por duas
     sessões — PENDENTE de prova com duas conexões.
  L3 O plano do fichário (5224) pode posicionar z1 e reservar bolsos; o harness esvazia bolsos e conteúdo
     esperado antes dos testes (como o 5892).
================================================================
*/

create or replace function pg_temp.wh_5905_as(p_user uuid)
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

create or replace function pg_temp.wh_5905_try(p_sql text)
returns text language plpgsql volatile as $try$
begin
  execute p_sql;
  return 'OK';
exception when others then
  return sqlerrm;
end;
$try$;

-- Resultado de set_my_trade_classification como "pedidos/alterados/inalterados/inelegíveis".
create or replace function pg_temp.wh_5905_set(p_ids uuid[], p_action text)
returns text language plpgsql volatile as $st$
declare r record;
begin
  select * into r from public.set_my_trade_classification(p_ids, p_action);
  -- Invariantes do resultado (CI-02A REVIEW-FIX-01): nada negativo; pedidos = alterados + inalterados +
  -- inelegíveis; inelegíveis = soma dos motivos; só MAKE_AVAILABLE tem inelegíveis; pedidos = distintos.
  if least(r.requested_count, r.changed_count, r.unchanged_count, r.ineligible_count,
           r.ineligible_protected, r.ineligible_collection, r.ineligible_binder) < 0
     or r.ineligible_protected + r.ineligible_collection + r.ineligible_binder <> r.ineligible_count
     or r.requested_count <> r.changed_count + r.unchanged_count + r.ineligible_count
     or (p_action <> 'MAKE_AVAILABLE' and r.ineligible_count <> 0)
     or r.requested_count <> (select count(distinct x) from unnest(p_ids) x) then
    return 'COUNTS_INCONSISTENT';
  end if;
  return r.requested_count || '/' || r.changed_count || '/' || r.unchanged_count || '/' || r.ineligible_count
    || case when r.ineligible_count > 0
            then '|' || r.ineligible_protected || '/' || r.ineligible_collection || '/' || r.ineligible_binder else '' end;
exception when others then
  return sqlerrm;
end;
$st$;

create or replace function pg_temp.wh_5905_state(p_card uuid)
returns text language sql stable as $s$
  select coalesce((select t.state from public.trade_availability t where t.physical_card_id = p_card), 'NONE');
$s$;

create or replace function pg_temp.wh_5905_validate()
returns table (seq integer, check_id text, status text, detail text)
language plpgsql
as $fn$
#variable_conflict use_column
declare
  u_a uuid := gen_random_uuid(); u_b uuid := gen_random_uuid(); u_m uuid := gen_random_uuid();
  v_sfx text := lower(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
  v_minor date := (current_date - interval '17 years 6 months')::date;
  v_terms text; v_privacy text;
  v_game uuid; v_pt uuid; v_en uuid; v_rar uuid; v_cat uuid; v_std uuid; v_exp uuid; v_set uuid;
  k1 uuid; k2 uuid; k1s uuid; k2s uuid;
  v_inv_a uuid; v_inv_b uuid; v_inv_m uuid;
  x1 uuid; x2 uuid; x3 uuid; y1 uuid; z1 uuid; z2 uuid; r1 uuid; b1 uuid; m1 uuid;
  v_bc uuid; v_cs uuid; l_s uuid; c_s uuid; v_slot uuid; p record;
  v_txt text; v_err text; v_ids uuid[]; v_ids2 uuid[]; v_after uuid; n integer; v_j jsonb; v_md5 text;
  b_counts bigint[]; e_counts bigint[];
  res jsonb := '[]'::jsonb; r jsonb; cnt integer := 0; passes integer := 0; v_expected integer := 36;
begin
  -- 0. Estrutura ----------------------------------------------------------------------------------
  res := res || jsonb_build_object('id','0.1','ok',
    (select count(*) from pg_proc q
      where q.oid in (to_regprocedure('public.set_my_trade_classification(uuid[], text)'),
                      to_regprocedure('public.get_my_trade_overview()'),
                      to_regprocedure('public.get_my_trade_candidates(text, uuid, integer)'),
                      to_regprocedure('public.get_my_trade_classified(text, uuid, integer)'),
                      to_regprocedure('public.get_my_trade_states(uuid[])'),
                      to_regprocedure('public.get_my_trade_revocations(integer)'),
                      to_regprocedure('public.dismiss_my_trade_revocations(uuid[])'))
        and q.prosecdef and q.proconfig @> array['search_path=""']
        and has_function_privilege('authenticated', q.oid, 'EXECUTE')
        and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 7
    and not has_function_privilege('authenticated', to_regprocedure('public.trade_candidates(uuid, text)'), 'EXECUTE')
    and not has_function_privilege('authenticated', to_regprocedure('public.trade_copy_flags(uuid)'), 'EXECUTE')
    and not has_table_privilege('authenticated', 'public.trade_availability', 'SELECT, INSERT, UPDATE, DELETE')
    and not has_table_privilege('authenticated', 'public.trade_availability_revocation', 'SELECT, INSERT, UPDATE, DELETE'),
    'detail','7 RPCs do titular (definer, search_path vazio, só authenticated); ajudantes e tabelas fechados ao cliente');

  perform pg_temp.wh_5905_as(null);
  v_err := pg_temp.wh_5905_try('select * from public.set_my_trade_classification(array[gen_random_uuid()], ''WITHDRAW'')')
    || ';' || pg_temp.wh_5905_try('select public.get_my_trade_overview()')
    || ';' || pg_temp.wh_5905_try('select * from public.get_my_trade_candidates(''ALL_FREE'')')
    || ';' || pg_temp.wh_5905_try('select * from public.get_my_trade_classified(''AVAILABLE'')')
    || ';' || pg_temp.wh_5905_try('select * from public.get_my_trade_states(array[gen_random_uuid()])')
    || ';' || pg_temp.wh_5905_try('select * from public.get_my_trade_revocations()')
    || ';' || pg_temp.wh_5905_try('select public.dismiss_my_trade_revocations()');
  v_txt := pg_temp.wh_5905_try('select count(*) from public.trade_availability');
  execute 'reset role';
  res := res || jsonb_build_object('id','0.2','ok',
    v_err = 'NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED;NOT_AUTHENTICATED'
    and v_txt like 'permission denied%',
    'detail','sem identidade: as 7 funções recusam com NOT_AUTHENTICATED; leitura direta da tabela negada');

  select array[(select count(*) from auth.users), (select count(*) from public.physical_card),
               (select count(*) from public.collection), (select count(*) from public.collection_allocation),
               (select count(*) from public.collection_layout_slot_assignment), (select count(*) from public.storage_container),
               (select count(*) from public.trade_availability), (select count(*) from public.trade_availability_revocation),
               (select count(*) from public.network_participation), (select count(*) from public.card)]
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
    if v_game is null or v_pt is null or v_en is null or v_std is null or v_cat is null or v_rar is null then
      res := res || jsonb_build_object('id','F.1','ok', false, 'detail','pré-requisitos de catálogo ausentes');
      raise exception 'MS905' using errcode = 'P0001';
    end if;
    insert into public.expansion (game_id, code, name, release_order)
    values (v_game, 'TR_' || upper(v_sfx), 'TR Harness ' || v_sfx,
            (select coalesce(max(x.release_order), 0) + 1000 from public.expansion x where x.game_id = v_game))
    returning id into v_exp;
    insert into public.card_set (expansion_id, code, name, set_type, release_order, base_set_size, total_set_size)
    values (v_exp, 'TR' || upper(v_sfx), 'TR Set ' || v_sfx, 'REGULAR', 1, 2, 2) returning id into v_set;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '1', 1, 'TR K1', true) returning id into k1;
    insert into public.card (card_set_id, rarity_id, category_id, collector_number, collector_order, name, is_active)
    values (v_set, v_rar, v_cat, '2', 2, 'TR K2', true) returning id into k2;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k1, v_std, 1, true) returning id into k1s;
    insert into public.card_variant (card_id, variant_type_id, variant_order, is_default) values (k2, v_std, 1, true) returning id into k2s;

    -- Documentos gerais publicados (se houver) exigem o aceite da versão vigente no próprio cadastro (5413,
    -- platform_record_signup): os usuários efêmeros declaram essas versões pelo mecanismo canônico, que grava o
    -- aceite. Nenhum documento é alterado; sem documento publicado, nada é declarado (e nada é exigido).
    select d.version into v_terms from public.platform_legal_document d where d.purpose = 'GENERAL_TERMS' and d.status = 'PUBLISHED';
    select d.version into v_privacy from public.platform_legal_document d where d.purpose = 'PRIVACY_POLICY' and d.status = 'PUBLISHED';
    insert into auth.users (id, aud, role, email, raw_user_meta_data, created_at, updated_at)
    select u.id, 'authenticated', 'authenticated', 'wh905' || u.t || '_' || v_sfx || '@example.invalid',
           jsonb_strip_nulls(jsonb_build_object('username', 'wh905' || u.t || '_' || v_sfx, 'display_name', 'WH 5905 ' || upper(u.t),
                              'birth_year', u.y, 'birth_month', u.m, 'terms_version', v_terms, 'privacy_version', v_privacy)),
           now(), now()
      from (values (u_a, 'a', 1990, 1), (u_b, 'b', 1991, 2),
                   (u_m, 'm', extract(year from v_minor)::integer, extract(month from v_minor)::integer)) u(id, t, y, m);
    select i.id into v_inv_a from public.inventory i where i.owner_user_id = u_a;
    select i.id into v_inv_b from public.inventory i where i.owner_user_id = u_b;
    select i.id into v_inv_m from public.inventory i where i.owner_user_id = u_m;

    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code)
    values (k1s, v_pt, v_inv_a, 'NM') returning id into x1;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code)
    values (k1s, v_pt, v_inv_a, 'LP') returning id into x2;
    insert into public.physical_card (card_variant_id, language_id, inventory_id, condition_code)
    values (k1s, v_pt, v_inv_a, 'M') returning id into x3;
    insert into public.physical_card (card_variant_id, language_id, inventory_id) values (k2s, v_pt, v_inv_a) returning id into y1;
    insert into public.physical_card (card_variant_id, language_id, inventory_id) values (k2s, v_en, v_inv_a) returning id into z1;
    insert into public.physical_card (card_variant_id, language_id, inventory_id) values (k2s, v_en, v_inv_a) returning id into z2;
    insert into public.physical_card (card_variant_id, language_id, inventory_id) values (k1s, v_en, v_inv_a) returning id into r1;
    insert into public.physical_card (card_variant_id, language_id, inventory_id) values (k1s, v_pt, v_inv_b) returning id into b1;
    insert into public.physical_card (card_variant_id, language_id, inventory_id) values (k1s, v_pt, v_inv_m) returning id into m1;

    perform pg_temp.wh_5905_as(u_a);
    select x.storage_container_id into v_bc from public.create_my_storage_container(gen_random_uuid(), 'BIN 5905', 'BINDER') x;
    select x.collection_id into v_cs from public.create_my_free_collection(gen_random_uuid(), 'CS 5905', v_bc) x;
    perform public.allocate_physical_cards_to_collection(v_cs, array[z1]);
    select * into p from public.preview_my_collection_binder(v_cs, 2, 2, 'PRINCIPAL_ONLY');
    perform count(*) from public.create_my_collection_binder(v_cs, 2, 2, 'PRINCIPAL_ONLY', p.plan_token);
    execute 'reset role';
    select l.id, l.storage_container_id into l_s, c_s from public.collection_layout l where l.collection_id = v_cs;
    delete from public.collection_layout_slot_assignment a using public.collection_layout_slot s, public.collection_layout_page pg
     where a.slot_id = s.id and s.page_id = pg.id and pg.layout_id = l_s;
    delete from public.collection_layout_slot_expected_content e using public.collection_layout_slot s, public.collection_layout_page pg
     where e.slot_id = s.id and s.page_id = pg.id and pg.layout_id = l_s;
    delete from public.collection_layout_slot_expected_content e where e.collection_id = v_cs;
    select s.id into v_slot from public.collection_layout_slot s join public.collection_layout_page pg on pg.id = s.page_id
     where pg.layout_id = l_s and not s.locked order by pg.page_number, s.row_index, s.column_index limit 1;
    res := res || jsonb_build_object('id','F.2','ok',
      l_s is not null and v_slot is not null and v_inv_a is not null and v_inv_b is not null and v_inv_m is not null
      and (select count(*) from public.platform_legal_acceptance la where la.user_id in (u_a, u_b, u_m))
          = 3 * ((v_terms is not null)::int + (v_privacy is not null)::int)
      and exists (select 1 from public.collection_allocation a where a.physical_card_id = z1 and a.collection_id = v_cs)
      and not exists (select 1 from public.collection_layout_slot_assignment a where a.physical_card_id = z1),
      'detail','fixture: A com 7 exemplares, z1 em CS (fichário 2×2 vazio), B e M com um exemplar cada; aceites dos documentos gerais publicados registrados pelo cadastro canônico');

    -- C. Estratégias (antes de qualquer classificação) -----------------------------------------------
    perform pg_temp.wh_5905_as(u_a);
    select array_agg(c.physical_card_id order by c.physical_card_id) into v_ids from public.get_my_trade_candidates('KEEP_ONE') c;
    select array_agg(c.physical_card_id order by c.physical_card_id) into v_ids2 from public.get_my_trade_candidates('ALL_FREE') c;
    execute 'reset role';
    res := res || jsonb_build_object('id','C.1','ok',
      v_ids = (select array_agg(u order by u) from unnest(array[x1, x2, z2]) u),
      'detail','KEEP_ONE: excedentes de K1/pt (x3, de melhor condição, fica) e z2 (z1 já preservado em coleção)');
    res := res || jsonb_build_object('id','C.2','ok',
      v_ids2 = (select array_agg(u order by u) from unnest(array[x1, x2, x3, y1, z2, r1]) u) and not (z1 = any (v_ids2)),
      'detail','ALL_FREE: todos os livres, inclusive cópias únicas (y1, r1); o exemplar em coleção (z1) nunca');
    perform pg_temp.wh_5905_as(u_a);
    select c.group_copies || '/' || c.group_preserved into v_txt from public.get_my_trade_candidates('ALL_FREE') c where c.physical_card_id = z2;
    v_after := null; v_ids := '{}';
    loop
      select array_agg(c.physical_card_id order by c.physical_card_id) into v_ids2
        from public.get_my_trade_candidates('ALL_FREE', v_after, 2) c;
      exit when v_ids2 is null;
      v_ids := v_ids || v_ids2; v_after := v_ids2[cardinality(v_ids2)];
    end loop;
    execute 'reset role';
    res := res || jsonb_build_object('id','C.3','ok',
      v_txt = '2/1' and v_ids = (select array_agg(u order by u) from unnest(array[x1, x2, x3, y1, z2, r1]) u),
      'detail','grupo de z2 = 2 cópias, 1 preservada; paginação por chave (limite 2) devolve o conjunto inteiro, sem repetição');
    perform pg_temp.wh_5905_as(u_a);
    v_j := public.get_my_trade_overview();
    v_err := pg_temp.wh_5905_try('select * from public.get_my_trade_candidates(''SELL'')')
      || ';' || pg_temp.wh_5905_try('select * from public.get_my_trade_candidates(''ALL_FREE'', null, 501)')
      || ';' || pg_temp.wh_5905_try('select * from public.get_my_trade_classified(''FOR_SALE'')');
    execute 'reset role';
    res := res || jsonb_build_object('id','C.4','ok',
      (v_j ->> 'copies')::int = 7 and (v_j ->> 'free')::int = 6 and (v_j ->> 'organized')::int = 1
      and (v_j ->> 'available')::int = 0 and (v_j -> 'candidates' ->> 'KEEP_ONE')::int = 3
      and (v_j -> 'candidates' ->> 'ALL_FREE')::int = 6 and (v_j ->> 'can_offer')::boolean
      and not (v_j ->> 'discovery_open')::boolean,
      'detail','visão geral: 7 exemplares, 6 livres, 1 organizado, candidatos 3/6, adulto, descoberta fechada');
    res := res || jsonb_build_object('id','C.5','ok', v_err = 'INVALID_STRATEGY;INVALID_LIMIT;INVALID_STATE',
      'detail','estratégia, limite e estado inválidos recusados (não existe venda)');

    -- T. Titularidade e isolamento ------------------------------------------------------------------
    perform pg_temp.wh_5905_as(u_a);
    v_err := pg_temp.wh_5905_set(array[b1], 'MAKE_AVAILABLE')
      || ';' || pg_temp.wh_5905_set(array[x1, b1], 'MAKE_AVAILABLE')
      || ';' || pg_temp.wh_5905_set(array[gen_random_uuid()], 'PROTECT');
    execute 'reset role';
    res := res || jsonb_build_object('id','T.1','ok',
      v_err = 'PHYSICAL_CARD_NOT_FOUND;PHYSICAL_CARD_NOT_FOUND;PHYSICAL_CARD_NOT_FOUND'
      and pg_temp.wh_5905_state(b1) = 'NONE' and pg_temp.wh_5905_state(x1) = 'NONE',
      'detail','exemplar alheio ou inexistente reprova o lote inteiro, sem efeito parcial (x1 continua sem marcação)');

    -- E. Elegibilidade, proteção e transições --------------------------------------------------------
    perform pg_temp.wh_5905_as(u_a);
    v_txt := pg_temp.wh_5905_set(array[x1], 'MAKE_AVAILABLE') || ';' || pg_temp.wh_5905_set(array[x1], 'MAKE_AVAILABLE');
    execute 'reset role';
    res := res || jsonb_build_object('id','E.1','ok', v_txt = '1/1/0/0;1/0/1/0' and pg_temp.wh_5905_state(x1) = 'AVAILABLE',
      'detail','disponibilizar exemplar livre; repetir é idempotente (inalterado)');
    perform pg_temp.wh_5905_as(u_b);
    select count(*) into n from public.get_my_trade_states(array[x1]);
    v_j := public.get_my_trade_overview();
    v_txt := (select count(*) from public.get_my_trade_classified('AVAILABLE'))::text;
    v_err := pg_temp.wh_5905_set(array[x1], 'WITHDRAW');
    execute 'reset role';
    res := res || jsonb_build_object('id','E.2','ok',
      n = 0 and (v_j ->> 'available')::int = 0 and v_txt = '0' and v_err = 'PHYSICAL_CARD_NOT_FOUND'
      and pg_temp.wh_5905_state(x1) = 'AVAILABLE',
      'detail','B não vê nem altera a classificação de A (estado, visão geral, listagem e retirada)');
    perform pg_temp.wh_5905_as(u_a);
    v_txt := pg_temp.wh_5905_set(array[z1], 'MAKE_AVAILABLE');
    execute 'reset role';
    res := res || jsonb_build_object('id','E.3','ok', v_txt = '1/0/0/1|0/1/0' and pg_temp.wh_5905_state(z1) = 'NONE',
      'detail','exemplar em coleção é inelegível (P1), com o motivo COLEÇÃO no retorno');
    perform pg_temp.wh_5905_as(u_a);
    v_txt := pg_temp.wh_5905_set(array[x2], 'PROTECT') || ';' || pg_temp.wh_5905_set(array[x2], 'MAKE_AVAILABLE')
      || ';' || pg_temp.wh_5905_set(array[x2], 'PROTECT');
    execute 'reset role';
    res := res || jsonb_build_object('id','E.4','ok', v_txt = '1/1/0/0;1/0/0/1|1/0/0;1/0/1/0' and pg_temp.wh_5905_state(x2) = 'NOT_NEGOTIABLE',
      'detail','protegido não é disponibilizado e a proteção nunca é removida implicitamente (P5)');
    perform pg_temp.wh_5905_as(u_a);
    v_txt := pg_temp.wh_5905_set(array[x1], 'PROTECT');
    execute 'reset role';
    res := res || jsonb_build_object('id','E.5','ok',
      v_txt = '1/1/0/0' and pg_temp.wh_5905_state(x1) = 'NOT_NEGOTIABLE'
      and (select count(*) from public.trade_availability t where t.physical_card_id = x1) = 1,
      'detail','proteger um disponível troca o estado (uma linha: disponibilidade e proteção exclusivas)');
    perform pg_temp.wh_5905_as(u_a);
    v_txt := pg_temp.wh_5905_set(array[x1], 'UNPROTECT') || ';' || pg_temp.wh_5905_set(array[x1], 'WITHDRAW')
      || ';' || pg_temp.wh_5905_set(array[x1], 'UNPROTECT');
    execute 'reset role';
    res := res || jsonb_build_object('id','E.6','ok', v_txt = '1/1/0/0;1/0/1/0;1/0/1/0' and pg_temp.wh_5905_state(x1) = 'NONE',
      'detail','remover proteção volta a "sem marcação" (não disponibiliza); retirar/desproteger sem efeito = inalterado');
    perform pg_temp.wh_5905_as(u_m);
    v_txt := pg_temp.wh_5905_set(array[m1], 'MAKE_AVAILABLE');
    v_j := public.get_my_trade_overview();
    v_err := pg_temp.wh_5905_set(array[m1], 'PROTECT') || ';' || pg_temp.wh_5905_set(array[m1], 'UNPROTECT');
    execute 'reset role';
    res := res || jsonb_build_object('id','E.7','ok',
      v_txt = 'AGE_RESTRICTED' and not (v_j ->> 'can_offer')::boolean and v_err = '1/1/0/0;1/1/0/0'
      and pg_temp.wh_5905_state(m1) = 'NONE',
      'detail','menor de 18 não disponibiliza (5414); proteger e desproteger continuam livres');
    perform pg_temp.wh_5905_as(u_a);
    v_err := pg_temp.wh_5905_set(array[x1], 'SELL')
      || ';' || pg_temp.wh_5905_set('{}'::uuid[], 'WITHDRAW')
      || ';' || pg_temp.wh_5905_set(array[x1, null], 'WITHDRAW')
      || ';' || pg_temp.wh_5905_set(array[array[x1, x3]], 'WITHDRAW')
      || ';' || pg_temp.wh_5905_set((select array_agg(gen_random_uuid()) from generate_series(1, 501)), 'WITHDRAW')
      || ';' || pg_temp.wh_5905_set(null, 'WITHDRAW');
    execute 'reset role';
    res := res || jsonb_build_object('id','E.8','ok',
      v_err = 'INVALID_ACTION;INVALID_BATCH;INVALID_BATCH;INVALID_BATCH;BATCH_TOO_LARGE;INVALID_BATCH',
      'detail','ação desconhecida, lote vazio, com nulo, bidimensional, acima de 500 ou nulo: recusados antes de qualquer escrita');
    v_err := pg_temp.wh_5905_try(format('update public.trade_availability set state = %L where physical_card_id = %L', 'AVAILABLE', x2))
      || ';' || pg_temp.wh_5905_try(format('insert into public.trade_availability (physical_card_id, inventory_id, state) values (%L, %L, %L)', z1, v_inv_a, 'AVAILABLE'));
    res := res || jsonb_build_object('id','E.9','ok', v_err = 'TRADE_PROTECTED;TRADE_NOT_ELIGIBLE'
      and pg_temp.wh_5905_state(x2) = 'NOT_NEGOTIABLE' and pg_temp.wh_5905_state(z1) = 'NONE',
      'detail','gatilho de integridade recusa até escrita direta: protegido → disponível e disponível em coleção');
    perform pg_temp.wh_5905_as(u_a);
    select string_agg(s.state || ':' || coalesce(s.blocked_by, '-'), ',' order by array_position(array[x1, x2, z1, x3], s.physical_card_id))
      into v_txt from public.get_my_trade_states(array[x1, x2, z1, x3, b1]) s;
    execute 'reset role';
    res := res || jsonb_build_object('id','E.10','ok', v_txt = 'NONE:-,NOT_NEGOTIABLE:NOT_NEGOTIABLE,NONE:COLLECTION,NONE:-',
      'detail','estado e impedimento por exemplar; o exemplar de B pedido por A não aparece');

    -- L. Lote --------------------------------------------------------------------------------------
    perform pg_temp.wh_5905_as(u_a);
    v_txt := pg_temp.wh_5905_set(array[x1, x2, x3, y1, z1, z2, r1], 'MAKE_AVAILABLE');
    execute 'reset role';
    res := res || jsonb_build_object('id','L.1','ok', v_txt = '7/5/0/2|1/1/0'
      and (select count(*) from public.trade_availability t where t.inventory_id = v_inv_a and t.state = 'AVAILABLE') = 5,
      'detail','lote misto: 5 disponibilizados, 2 inelegíveis (x2 protegido, z1 em coleção), resultado previsível');
    perform pg_temp.wh_5905_as(u_a);
    v_txt := pg_temp.wh_5905_set(array[x1, x1, x1], 'MAKE_AVAILABLE');
    v_after := null; v_ids := '{}';
    loop
      select array_agg(c.physical_card_id order by c.physical_card_id) into v_ids2
        from public.get_my_trade_classified('AVAILABLE', v_after, 2) c;
      exit when v_ids2 is null;
      v_ids := v_ids || v_ids2; v_after := v_ids2[cardinality(v_ids2)];
    end loop;
    v_j := public.get_my_trade_overview();
    execute 'reset role';
    res := res || jsonb_build_object('id','L.2','ok', v_txt = '1/0/1/0'
      and v_ids = (select array_agg(u order by u) from unnest(array[x1, x3, y1, z2, r1]) u),
      'detail','ids repetidos contam uma vez; listagem paginada (limite 2) devolve os 5 disponíveis');
    res := res || jsonb_build_object('id','L.3','ok',
      (v_j ->> 'available')::int = 5 and (v_j ->> 'not_negotiable')::int = 1 and (v_j ->> 'free')::int = 0
      and (v_j -> 'candidates' ->> 'KEEP_ONE')::int = 0 and (v_j -> 'candidates' ->> 'ALL_FREE')::int = 0,
      'detail','visão geral coerente: 5 disponíveis, 1 protegido, nenhum candidato restante');
    perform pg_temp.wh_5905_as(u_a);
    v_txt := pg_temp.wh_5905_set(array[x1, x3, y1, z2, r1], 'WITHDRAW') || ';' || pg_temp.wh_5905_set(array[x1, x3, y1, z2, r1], 'MAKE_AVAILABLE');
    execute 'reset role';
    res := res || jsonb_build_object('id','L.4','ok', v_txt = '5/5/0/0;5/5/0/0',
      'detail','retirada em lote e nova disponibilização em lote');

    -- P. P7: organizar retira a disponibilidade, sem restauração --------------------------------------
    perform pg_temp.wh_5905_as(u_a);
    perform public.allocate_physical_cards_to_collection(v_cs, array[x1]);
    execute 'reset role';
    res := res || jsonb_build_object('id','P.1','ok',
      pg_temp.wh_5905_state(x1) = 'NONE'
      and exists (select 1 from public.collection_allocation a where a.physical_card_id = x1 and a.collection_id = v_cs)
      and (select r0.reason from public.trade_availability_revocation r0 where r0.physical_card_id = x1) = 'COLLECTION',
      'detail','associar a uma coleção: a associação acontece e a disponibilidade sai na mesma operação, com aviso COLLECTION');
    perform pg_temp.wh_5905_as(u_a);
    perform public.deallocate_physical_cards_from_collection(v_cs, array[x1]);
    execute 'reset role';
    res := res || jsonb_build_object('id','P.2','ok',
      pg_temp.wh_5905_state(x1) = 'NONE' and not exists (select 1 from public.collection_allocation a where a.physical_card_id = x1),
      'detail','desvincular NÃO restaura a disponibilidade');
    insert into public.collection_allocation (physical_card_id, collection_id) values (x3, v_cs);
    res := res || jsonb_build_object('id','P.3','ok', pg_temp.wh_5905_state(x3) = 'NONE'
      and (select r0.reason from public.trade_availability_revocation r0 where r0.physical_card_id = x3) = 'COLLECTION',
      'detail','qualquer escritor (aqui, inserção direta) dispara a retirada: a regra está na tabela, não num fluxo da interface');
    delete from public.collection_allocation a where a.physical_card_id = x3;
    perform pg_temp.wh_5905_as(u_a);
    perform public.allocate_physical_cards_to_collection(v_cs, array[x2]);
    execute 'reset role';
    res := res || jsonb_build_object('id','P.4','ok', pg_temp.wh_5905_state(x2) = 'NOT_NEGOTIABLE'
      and not exists (select 1 from public.trade_availability_revocation r0 where r0.physical_card_id = x2),
      'detail','organizar um exemplar protegido preserva a proteção (sem aviso)');
    update public.physical_card pc set storage_container_id = c_s where pc.id = y1;
    perform pg_temp.wh_5905_as(u_a);
    perform count(*) from public.place_my_physical_card_in_slot(v_cs, v_slot, y1);
    v_err := pg_temp.wh_5905_set(array[y1], 'MAKE_AVAILABLE');
    execute 'reset role';
    res := res || jsonb_build_object('id','P.5','ok', pg_temp.wh_5905_state(y1) = 'NONE'
      and exists (select 1 from public.collection_layout_slot_assignment a where a.physical_card_id = y1 and a.slot_id = v_slot)
      and (select r0.reason from public.trade_availability_revocation r0 where r0.physical_card_id = y1) = 'BINDER'
      and v_err = '1/0/0/1|0/0/1',
      'detail','alocar em fichário digital: posicionado, disponibilidade retirada com aviso BINDER; no bolso é inelegível (motivo FICHÁRIO)');
    perform pg_temp.wh_5905_as(u_a);
    perform public.remove_slot_assignment(array[v_slot]);
    execute 'reset role';
    res := res || jsonb_build_object('id','P.6','ok', pg_temp.wh_5905_state(y1) = 'NONE'
      and not exists (select 1 from public.collection_layout_slot_assignment a where a.physical_card_id = y1),
      'detail','tirar do bolso NÃO restaura a disponibilidade');
    perform pg_temp.wh_5905_as(u_a);
    select string_agg(v.reason, ',' order by v.physical_card_id) into v_txt from public.get_my_trade_revocations() v;
    execute 'reset role';
    perform pg_temp.wh_5905_as(u_b);
    select count(*) into n from public.get_my_trade_revocations();
    execute 'reset role';
    res := res || jsonb_build_object('id','P.7','ok',
      (select count(*) from public.trade_availability_revocation r0 where r0.inventory_id = v_inv_a) = 3 and n = 0
      and v_txt = (select string_agg(q.reason, ',' order by q.id)
                     from (values (x1, 'COLLECTION'), (x3, 'COLLECTION'), (y1, 'BINDER')) q(id, reason)),
      'detail','avisos de A: x1 e x3 (coleção), y1 (fichário); B não vê nenhum');
    perform pg_temp.wh_5905_as(u_a);
    n := public.dismiss_my_trade_revocations(array[x1]);
    v_txt := pg_temp.wh_5905_set(array[y1], 'MAKE_AVAILABLE');
    execute 'reset role';
    res := res || jsonb_build_object('id','P.8','ok',
      n = 1 and v_txt = '1/1/0/0' and pg_temp.wh_5905_state(y1) = 'AVAILABLE'
      and not exists (select 1 from public.trade_availability_revocation r0 where r0.physical_card_id in (x1, y1))
      and exists (select 1 from public.trade_availability_revocation r0 where r0.physical_card_id = x3),
      'detail','descartar um aviso; nova disponibilização expressa (fora do fichário) é aceita e limpa o aviso do exemplar');
    perform pg_temp.wh_5905_as(u_b);
    n := public.dismiss_my_trade_revocations();
    execute 'reset role';
    perform pg_temp.wh_5905_as(u_a);
    n := n * 10 + public.dismiss_my_trade_revocations();
    execute 'reset role';
    res := res || jsonb_build_object('id','P.9','ok', n = 1
      and not exists (select 1 from public.trade_availability_revocation r0 where r0.inventory_id = v_inv_a),
      'detail','descartar todos: B não alcança os avisos de A (0); A descarta o restante (1)');

    -- R. Remoção do acervo --------------------------------------------------------------------------
    perform pg_temp.wh_5905_as(u_a);
    perform public.remove_my_physical_card(r1);
    execute 'reset role';
    res := res || jsonb_build_object('id','R.1','ok',
      not exists (select 1 from public.physical_card pc where pc.id = r1)
      and not exists (select 1 from public.trade_availability t where t.physical_card_id = r1),
      'detail','exemplar removido do acervo: a classificação some junto (sem órfão)');

    -- N. Rede: pausar e sair preservam as classificações (P6) --------------------------------------------
    select md5(string_agg(t.physical_card_id::text || ':' || t.state, ',' order by t.physical_card_id)) into v_md5
      from public.trade_availability t where t.inventory_id = v_inv_a;
    insert into public.network_participation (user_id, status, nickname, nickname_key, reach, activated_at)
    values (u_a, 'ACTIVE', 'Harness Troca', public.network_nickname_key('Harness Troca'), 'CITY', now());
    perform pg_temp.wh_5905_as(u_a);
    v_err := pg_temp.wh_5905_try('select public.pause_my_network_participation()')
      || ';' || pg_temp.wh_5905_try('select public.leave_my_network_participation()');
    execute 'reset role';
    res := res || jsonb_build_object('id','N.1','ok',
      v_err = 'OK;OK' and (select np.status from public.network_participation np where np.user_id = u_a) = 'LEFT'
      and (select md5(string_agg(t.physical_card_id::text || ':' || t.state, ',' order by t.physical_card_id))
             from public.trade_availability t where t.inventory_id = v_inv_a) = v_md5,
      'detail','pausar e sair da Rede não tocam nas classificações privadas');

    -- 9. Contagens finais ---------------------------------------------------------------------------
    res := res || jsonb_build_object('id','9.1','ok',
      (select array_agg(t.physical_card_id order by t.physical_card_id) from public.trade_availability t
        where t.inventory_id = v_inv_a and t.state = 'AVAILABLE') = (select array_agg(u order by u) from unnest(array[y1, z2]) u)
      and (select array_agg(t.physical_card_id) from public.trade_availability t
            where t.inventory_id = v_inv_a and t.state = 'NOT_NEGOTIABLE') = array[x2]
      and not exists (select 1 from public.trade_availability t where t.inventory_id in (v_inv_b, v_inv_m)),
      'detail','estado final: disponíveis y1 e z2 (x1 e x3 retirados ao organizar e não restaurados; r1 removido), protegido x2; B e M sem nada');

    execute 'reset role';
    raise exception 'MS905' using errcode = 'P0001';
  exception when others then
    if sqlerrm <> 'MS905' then
      res := res || jsonb_build_object('id','X.1','ok', false, 'detail','erro inesperado: ' || sqlstate || ' ' || sqlerrm);
    end if;
  end;

  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  select array[(select count(*) from auth.users), (select count(*) from public.physical_card),
               (select count(*) from public.collection), (select count(*) from public.collection_allocation),
               (select count(*) from public.collection_layout_slot_assignment), (select count(*) from public.storage_container),
               (select count(*) from public.trade_availability), (select count(*) from public.trade_availability_revocation),
               (select count(*) from public.network_participation), (select count(*) from public.card)]
    into e_counts;
  res := res || jsonb_build_object('id','99.1','ok', b_counts = e_counts and current_user = session_user,
    'detail','resíduo zero (10 contagens) e papel restaurado');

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
  select seq, check_id, status, detail from pg_temp.wh_5905_validate();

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
    errcode = case when v_ok then 'C2AOK' else 'C2ANO' end,
    message = 'MS_C2A ' || case when v_ok then 'APROVADO ' else 'REPROVADO ' end || jsonb_build_object(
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
