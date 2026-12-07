/*
CI-01B-2 / Gate 5B-C — WRITE: encerramento administrativo da conta TEST (transação única, REPEATABLE READ). MODELO: só executável preenchido por `build_closeout.py bind`.
Escopo: exclusivamente a conta cuja impressão digital SHA-256 do UUID é a autorizada, com o marcador
'homolog_ci01b2', criada na janela autorizada, sem sessões e com tokens expirados. Não é mecanismo genérico.
Ordem: confere o modelo e o papel → trava perfil → conta → inventário → revalida identidade, fecho e guardas →
conta, para CADA caminho do fecho de cascata (recursivo, chaves compostas), as linhas alcançáveis a partir do
titular (só arestas PROPRIOS podem ter linhas) → captura o estado dos demais titulares → remove o inventário
(id + titular) e a conta (id) → confere zero resíduo nas arestas diretas, invariantes globais e estado dos
demais titulares IDÊNTICO no mesmo instantâneo (REPEATABLE READ: qualquer diferença só pode ter vindo desta
transação). Qualquer divergência lança exceção: nada é gravado. Sem CASCADE explícito, sem desligar gatilhos.
*/

begin isolation level repeatable read;
set local lock_timeout = '5s';
set local statement_timeout = '120s';

do $closeout$
declare
  v_sha      constant text := '<<TITULAR_SHA256>>';
  v_fecho    constant text := '<<FECHO_MD5>>';
  v_ini      constant timestamptz := timestamptz '<<JANELA_INICIO>>';
  v_fim      constant timestamptz := timestamptz '<<JANELA_FIM>>';
  v_nao_ant  constant timestamptz := timestamptz '<<NAO_ANTES>>';
  v_proprios constant text[] := array['auth.identities(user_id)>auth.users:c', 'auth.mfa_amr_claims(session_id)>auth.sessions:c', 'auth.mfa_challenges(factor_id)>auth.mfa_factors:c', 'auth.mfa_factors(user_id)>auth.users:c', 'auth.one_time_tokens(user_id)>auth.users:c', 'auth.refresh_tokens(session_id)>auth.sessions:c', 'auth.sessions(user_id)>auth.users:c', 'public.collector_postal_check(user_id)>auth.users:c', 'public.inventory(owner_user_id)>auth.users:r', 'public.user_profile(id)>auth.users:c']::text[];
  v_uid      uuid;
  v_inv      uuid;
  v_n        bigint;
  v_caminhos bigint := 0;
  v_contas   bigint;
  v_outros   text;
  v_sql      text;
  v_on       text;
  v_tab      text;
  v_prev     text;
  r          record;
begin
  -- 0. modelo preenchido, papel com visibilidade total, condição de tokens
  if v_sha !~ '^[0-9a-f]{64}$' or v_fecho !~ '^[0-9a-f]{32}$' or v_fim <= v_ini then
    raise exception 'CLOSEOUT STOP: modelo nao preenchido';
  end if;
  if current_setting('transaction_isolation') <> 'repeatable read' then
    raise exception 'CLOSEOUT STOP: isolamento diferente de repeatable read';
  end if;
  if not coalesce((select rl.rolsuper or rl.rolbypassrls from pg_catalog.pg_roles rl where rl.rolname = current_user), false) then
    raise exception 'CLOSEOUT STOP: papel sem visibilidade total (RLS)';
  end if;
  if now() < v_nao_ant then
    raise exception 'CLOSEOUT STOP: tokens da sessao TEST ainda podem estar validos';
  end if;

  -- 1. identidade: marcador único, impressão digital autorizada, janela; travas perfil → conta → inventário
  if (select count(*) from public.user_profile p where p.username = 'homolog_ci01b2') <> 1 then
    raise exception 'CLOSEOUT STOP: conta TEST ausente ou ambigua';
  end if;
  select p.id into strict v_uid from public.user_profile p where p.username = 'homolog_ci01b2' for update;
  if encode(sha256(convert_to((v_uid)::text, 'UTF8')), 'hex') <> v_sha then
    raise exception 'CLOSEOUT STOP: impressao digital divergente';
  end if;
  perform 1 from auth.users u where u.id = v_uid and u.created_at >= v_ini and u.created_at < v_fim for update;
  if not found then
    raise exception 'CLOSEOUT STOP: conta fora da janela autorizada';
  end if;
  if (select count(*) from public.inventory i where i.owner_user_id = v_uid) <> 1 then
    raise exception 'CLOSEOUT STOP: inventario ausente ou duplicado';
  end if;
  select i.id into strict v_inv from public.inventory i where i.owner_user_id = v_uid for update;
  if (select count(*) from auth.users) <= 1 then
    raise exception 'CLOSEOUT STOP: unica conta do projeto';
  end if;

  -- 2. fecho de cascata e gatilhos iguais aos do IDENT/PRE; tabelas legíveis; arestas da raiz com uma coluna
  if (select md5(coalesce(string_agg(f.k, ',' order by f.k collate "C"), '')) from (select distinct (select cn.nspname::text || '.' || ct.relname::text || '(' || (select string_agg(att.attname::text, ',' order by u.ord) from unnest(k.conkey) with ordinality u(n, ord) join pg_catalog.pg_attribute att on att.attrelid = k.conrelid and att.attnum = u.n) || ')>' || pn.nspname::text || '.' || pt.relname::text || ':' || k.confdeltype::text from pg_catalog.pg_constraint k join pg_catalog.pg_class ct on ct.oid = k.conrelid join pg_catalog.pg_namespace cn on cn.oid = ct.relnamespace join pg_catalog.pg_class pt on pt.oid = k.confrelid join pg_catalog.pg_namespace pn on pn.oid = pt.relnamespace where k.oid = a.con) as k from (with recursive a(con, filho, pai, acao, raiz, visitados, ciclo, caminho) as ( select c.oid, c.conrelid, c.confrelid, c.confdeltype::text, c.confrelid, array[c.confrelid, c.conrelid]::oid[], c.conrelid = c.confrelid, array[c.oid]::oid[] from pg_catalog.pg_constraint c where c.contype = 'f' and c.confrelid in ('auth.users'::regclass, 'public.inventory'::regclass) union all select c.oid, c.conrelid, c.confrelid, c.confdeltype::text, a.raiz, a.visitados || c.conrelid, c.conrelid = any(a.visitados), a.caminho || c.oid from a join pg_catalog.pg_constraint c on c.contype = 'f' and c.confrelid = a.filho where a.acao = 'c' and not a.ciclo) select * from a) a union select t.k from (select 'T:' || tn.nspname::text || '.' || tc.relname::text || ':' || tg.tgname::text || ':' || tg.tgtype::integer::text || ':' || fn.nspname::text || '.' || fp.proname::text as k from pg_catalog.pg_trigger tg join pg_catalog.pg_class tc on tc.oid = tg.tgrelid join pg_catalog.pg_namespace tn on tn.oid = tc.relnamespace join pg_catalog.pg_proc fp on fp.oid = tg.tgfoid join pg_catalog.pg_namespace fn on fn.oid = fp.pronamespace where not tg.tgisinternal and (tg.tgtype::integer & 8) <> 0 and tg.tgrelid in (select rr.oid from pg_catalog.pg_class rr where rr.oid in ('auth.users'::regclass, 'public.inventory'::regclass) union select a.filho from (with recursive a(con, filho, pai, acao, raiz, visitados, ciclo, caminho) as ( select c.oid, c.conrelid, c.confrelid, c.confdeltype::text, c.confrelid, array[c.confrelid, c.conrelid]::oid[], c.conrelid = c.confrelid, array[c.oid]::oid[] from pg_catalog.pg_constraint c where c.contype = 'f' and c.confrelid in ('auth.users'::regclass, 'public.inventory'::regclass) union all select c.oid, c.conrelid, c.confrelid, c.confdeltype::text, a.raiz, a.visitados || c.conrelid, c.conrelid = any(a.visitados), a.caminho || c.oid from a join pg_catalog.pg_constraint c on c.contype = 'f' and c.confrelid = a.filho where a.acao = 'c' and not a.ciclo) select a.filho from a where a.acao = 'c') a)) t) f) <> v_fecho then
    raise exception 'CLOSEOUT STOP: fecho de dependencias mudou';
  end if;
  if not (not exists (select 1 from (with recursive a(con, filho, pai, acao, raiz, visitados, ciclo, caminho) as ( select c.oid, c.conrelid, c.confrelid, c.confdeltype::text, c.confrelid, array[c.confrelid, c.conrelid]::oid[], c.conrelid = c.confrelid, array[c.oid]::oid[] from pg_catalog.pg_constraint c where c.contype = 'f' and c.confrelid in ('auth.users'::regclass, 'public.inventory'::regclass) union all select c.oid, c.conrelid, c.confrelid, c.confdeltype::text, a.raiz, a.visitados || c.conrelid, c.conrelid = any(a.visitados), a.caminho || c.oid from a join pg_catalog.pg_constraint c on c.contype = 'f' and c.confrelid = a.filho where a.acao = 'c' and not a.ciclo) select a.filho from a) f where not has_table_privilege(f.filho, 'SELECT'))) then
    raise exception 'CLOSEOUT STOP: tabela do fecho sem leitura';
  end if;
  if not (not exists (select 1 from pg_catalog.pg_constraint c where c.contype = 'f' and c.confrelid in ('auth.users'::regclass, 'public.inventory'::regclass) and cardinality(c.conkey) <> 1)) then
    raise exception 'CLOSEOUT STOP: chave da raiz com varias colunas';
  end if;

  -- 3. guardas e invariantes globais (as mesmas do PRE), agora sob trava e no instantâneo da transação
  if not (exists (select 1 from auth.users x where x.id = v_uid)) then
    raise exception 'CLOSEOUT STOP: guarda conta_existe';
  end if;
  if not ((select count(*) from public.inventory x where x.owner_user_id = v_uid) = 1) then
    raise exception 'CLOSEOUT STOP: guarda inventario_unico';
  end if;
  if not (not exists (select 1 from public.admin_user x where x.id = v_uid)) then
    raise exception 'CLOSEOUT STOP: guarda nao_administrador';
  end if;
  if not (not exists (select 1 from public.v1_13_barrier_identity x where x.user_id = v_uid)) then
    raise exception 'CLOSEOUT STOP: guarda fora_da_barreira';
  end if;
  if not (not exists (select 1 from public.collector_location x where x.user_id = v_uid)) then
    raise exception 'CLOSEOUT STOP: guarda sem_localizacao';
  end if;
  if not (not exists (select 1 from public.network_participation x where x.user_id = v_uid) and not exists (select 1 from public.network_consent x where x.user_id = v_uid) and not exists (select 1 from public.network_consent_event x where x.user_id = v_uid)) then
    raise exception 'CLOSEOUT STOP: guarda sem_rede';
  end if;
  if not (not exists (select 1 from public.collection x where x.owner_user_id = v_uid) and not exists (select 1 from public.collection_membership x where x.user_id = v_uid or x.invited_by = v_uid) and not exists (select 1 from public.collection_master_set_finish x where x.adopted_by_user_id = v_uid)) then
    raise exception 'CLOSEOUT STOP: guarda sem_colecoes';
  end if;
  if not (not exists (select 1 from public.collection_creation_request x where x.owner_user_id = v_uid) and not exists (select 1 from public.storage_container_creation_request x where x.owner_user_id = v_uid) and not exists (select 1 from public.bulk_operation x where x.owner_user_id = v_uid)) then
    raise exception 'CLOSEOUT STOP: guarda sem_solicitacoes';
  end if;
  if not (not exists (select 1 from public.physical_card x where x.inventory_id = v_inv)) then
    raise exception 'CLOSEOUT STOP: guarda sem_exemplares';
  end if;
  if not (not exists (select 1 from public.storage_container x where x.inventory_id = v_inv)) then
    raise exception 'CLOSEOUT STOP: guarda sem_conteineres';
  end if;
  if not (not exists (select 1 from internal.f1_physical_card_exit x where x.inventory_id = v_inv) and not exists (select 1 from internal.f1_inventory_check x where x.inventory_id = v_inv) and not exists (select 1 from internal.f1_history_floor x where x.inventory_id = v_inv)) then
    raise exception 'CLOSEOUT STOP: guarda sem_historico_f1';
  end if;
  if not (not exists (select 1 from public.card_favorite x where x.user_id = v_uid) and not exists (select 1 from public.card_wishlist_entry x where x.user_id = v_uid)) then
    raise exception 'CLOSEOUT STOP: guarda sem_favoritos_desejos';
  end if;
  if not (not exists (select 1 from public.binder_activity_event x where x.owner_user_id = v_uid) and not exists (select 1 from public.binder_activity_coverage x where x.owner_user_id = v_uid) and not exists (select 1 from public.collection_activity_event x where x.owner_user_id = v_uid)) then
    raise exception 'CLOSEOUT STOP: guarda sem_atividade';
  end if;
  if not (not exists (select 1 from storage.objects x where x.owner = v_uid or x.owner_id = (v_uid)::text) and not exists (select 1 from storage.buckets x where x.owner = v_uid or x.owner_id = (v_uid)::text) and not exists (select 1 from storage.s3_multipart_uploads x where x.owner_id = (v_uid)::text)) then
    raise exception 'CLOSEOUT STOP: guarda sem_arquivos';
  end if;
  if not (not exists (select 1 from auth.sessions x where x.user_id = v_uid)) then
    raise exception 'CLOSEOUT STOP: guarda sem_sessoes';
  end if;
  if not (not exists (select 1 from public.inventory i where not exists (select 1 from auth.users u where u.id = i.owner_user_id))) then
    raise exception 'CLOSEOUT STOP: invariante sem_inventario_orfao';
  end if;
  if not (not exists (select 1 from public.collector_postal_check k where not exists (select 1 from auth.users u where u.id = k.user_id))) then
    raise exception 'CLOSEOUT STOP: invariante sem_controle_orfao';
  end if;
  if not (not exists (select 1 from public.collector_postal_check c where c.postal_code is not null and not exists (select 1 from public.collector_location l where l.user_id = c.user_id))) then
    raise exception 'CLOSEOUT STOP: invariante sem_cep_orfao';
  end if;

  -- 4. varredura de TODOS os caminhos do fecho: linhas alcançáveis a partir do titular
  for r in
    with recursive a(con, filho, pai, acao, raiz, visitados, ciclo, caminho) as ( select c.oid, c.conrelid, c.confrelid, c.confdeltype::text, c.confrelid, array[c.confrelid, c.conrelid]::oid[], c.conrelid = c.confrelid, array[c.oid]::oid[] from pg_catalog.pg_constraint c where c.contype = 'f' and c.confrelid in ('auth.users'::regclass, 'public.inventory'::regclass) union all select c.oid, c.conrelid, c.confrelid, c.confdeltype::text, a.raiz, a.visitados || c.conrelid, c.conrelid = any(a.visitados), a.caminho || c.oid from a join pg_catalog.pg_constraint c on c.contype = 'f' and c.confrelid = a.filho where a.acao = 'c' and not a.ciclo)
    select a.caminho, a.raiz, (select cn.nspname::text || '.' || ct.relname::text || '(' || (select string_agg(att.attname::text, ',' order by u.ord) from unnest(k.conkey) with ordinality u(n, ord) join pg_catalog.pg_attribute att on att.attrelid = k.conrelid and att.attnum = u.n) || ')>' || pn.nspname::text || '.' || pt.relname::text || ':' || k.confdeltype::text from pg_catalog.pg_constraint k join pg_catalog.pg_class ct on ct.oid = k.conrelid join pg_catalog.pg_namespace cn on cn.oid = ct.relnamespace join pg_catalog.pg_class pt on pt.oid = k.confrelid join pg_catalog.pg_namespace pn on pn.oid = pt.relnamespace where k.oid = a.con) as k from a
  loop
    v_sql := format('select count(*) from %s r0', r.raiz::regclass);
    v_prev := 'r0';
    for i in 1 .. cardinality(r.caminho) loop
      select string_agg(format('t%s.%I = %s.%I', i, ca.attname, v_prev, pa.attname), ' and ' order by u.ord),
             min(c.conrelid::regclass::text)
        into v_on, v_tab
        from pg_catalog.pg_constraint c
        cross join lateral unnest(c.conkey, c.confkey) with ordinality as u(ck, pk, ord)
        join pg_catalog.pg_attribute ca on ca.attrelid = c.conrelid and ca.attnum = u.ck
        join pg_catalog.pg_attribute pa on pa.attrelid = c.confrelid and pa.attnum = u.pk
       where c.oid = r.caminho[i];
      if v_on is null or v_tab is null then
        raise exception 'CLOSEOUT STOP: caminho do fecho sem colunas';
      end if;
      v_sql := v_sql || format(' join %s t%s on %s', v_tab, i, v_on);
      v_prev := 't' || i;
    end loop;
    execute v_sql || ' where r0.id = $1'
       into v_n using case when r.raiz = 'auth.users'::regclass then v_uid else v_inv end;
    if v_n > 0 and not (r.k = any(v_proprios)) then
      raise exception 'CLOSEOUT STOP: linhas alcancaveis em aresta nao autorizada %', r.k;
    end if;
    v_caminhos := v_caminhos + 1;
  end loop;
  if v_caminhos < 3 then
    raise exception 'CLOSEOUT STOP: fecho vazio';
  end if;

  -- 5. estado dos demais titulares e contagem de contas, no instantâneo da transação
  v_contas := (select count(*) from auth.users);
  v_outros := md5(concat_ws('#', (select md5(coalesce(string_agg(u.id::text, ',' order by u.id), '')) from auth.users u where encode(sha256(convert_to((u.id)::text, 'UTF8')), 'hex') <> v_sha), (select md5(coalesce(string_agg(p.id::text || '/' || p.username, ',' order by p.id), '')) from public.user_profile p where encode(sha256(convert_to((p.id)::text, 'UTF8')), 'hex') <> v_sha), (select md5(coalesce(string_agg(i.id::text || '/' || i.owner_user_id::text, ',' order by i.id), '')) from public.inventory i where encode(sha256(convert_to((i.owner_user_id)::text, 'UTF8')), 'hex') <> v_sha), (select md5(coalesce(string_agg(coalesce((l.user_id)::text, '-') || '/' || coalesce((l.country_code)::text, '-') || '/' || coalesce((l.federative_unit_code)::text, '-') || '/' || coalesce((l.municipality_code)::text, '-') || '/' || coalesce((l.neighborhood)::text, '-') || '/' || coalesce((l.postal_code)::text, '-') || '/' || coalesce((l.postal_code_status)::text, '-') || '/' || coalesce(extract(epoch from l.postal_code_confirmed_at)::text, '-') || '/' || coalesce(extract(epoch from l.created_at)::text, '-') || '/' || coalesce(extract(epoch from l.updated_at)::text, '-'), ',' order by l.user_id), '')) from public.collector_location l where encode(sha256(convert_to((l.user_id)::text, 'UTF8')), 'hex') <> v_sha), (select md5(coalesce(string_agg(coalesce((k.user_id)::text, '-') || '/' || coalesce((k.postal_code)::text, '-') || '/' || coalesce((k.municipality_code)::text, '-') || '/' || coalesce((k.result)::text, '-') || '/' || coalesce(extract(epoch from k.checked_at)::text, '-') || '/' || coalesce((select string_agg(extract(epoch from q.t)::text, ';' order by q.o) from unnest(k.attempts) with ordinality q(t, o)), '-'), ',' order by k.user_id), '')) from public.collector_postal_check k where encode(sha256(convert_to((k.user_id)::text, 'UTF8')), 'hex') <> v_sha), (select md5(coalesce(string_agg(coalesce((n.user_id)::text, '-') || '/' || coalesce((n.status)::text, '-') || '/' || coalesce((n.nickname)::text, '-') || '/' || coalesce((n.nickname_key)::text, '-') || '/' || coalesce((n.reach)::text, '-') || '/' || coalesce(extract(epoch from n.nickname_changed_at)::text, '-') || '/' || coalesce(extract(epoch from n.activated_at)::text, '-') || '/' || coalesce(extract(epoch from n.paused_at)::text, '-') || '/' || coalesce(extract(epoch from n.left_at)::text, '-') || '/' || coalesce(extract(epoch from n.created_at)::text, '-') || '/' || coalesce(extract(epoch from n.updated_at)::text, '-'), ',' order by n.user_id), '')) from public.network_participation n where encode(sha256(convert_to((n.user_id)::text, 'UTF8')), 'hex') <> v_sha)));

  -- 6. exclusões explícitas, por identificador
  delete from public.inventory i where i.id = v_inv and i.owner_user_id = v_uid;
  get diagnostics v_n = row_count;
  if v_n <> 1 then
    raise exception 'CLOSEOUT STOP: inventario nao removido';
  end if;
  delete from auth.users u where u.id = v_uid;
  get diagnostics v_n = row_count;
  if v_n <> 1 then
    raise exception 'CLOSEOUT STOP: conta nao removida';
  end if;

  -- 7. resíduo zero nas arestas ligadas às raízes (as demais camadas dependem de linhas já removidas e são
  --    garantidas pelas próprias restrições: CASCADE remove, RESTRICT/NO ACTION aborta)
  for r in
    with recursive a(con, filho, pai, acao, raiz, visitados, ciclo, caminho) as ( select c.oid, c.conrelid, c.confrelid, c.confdeltype::text, c.confrelid, array[c.confrelid, c.conrelid]::oid[], c.conrelid = c.confrelid, array[c.oid]::oid[] from pg_catalog.pg_constraint c where c.contype = 'f' and c.confrelid in ('auth.users'::regclass, 'public.inventory'::regclass) union all select c.oid, c.conrelid, c.confrelid, c.confdeltype::text, a.raiz, a.visitados || c.conrelid, c.conrelid = any(a.visitados), a.caminho || c.oid from a join pg_catalog.pg_constraint c on c.contype = 'f' and c.confrelid = a.filho where a.acao = 'c' and not a.ciclo)
    select a.filho, a.raiz, (select att.attname::text from pg_catalog.pg_constraint k join pg_catalog.pg_attribute att
            on att.attrelid = k.conrelid and att.attnum = k.conkey[1] where k.oid = a.con) as col
      from a where cardinality(a.caminho) = 1
  loop
    execute format('select count(*) from %s where %I = $1', r.filho::regclass, r.col)
       into v_n using case when r.raiz = 'auth.users'::regclass then v_uid else v_inv end;
    if v_n <> 0 then
      raise exception 'CLOSEOUT STOP: residuo em %.%', r.filho::regclass, r.col;
    end if;
  end loop;
  if exists (select 1 from public.user_profile p where p.id = v_uid)
     or exists (select 1 from public.inventory i where i.id = v_inv)
     or exists (select 1 from public.collector_postal_check k where k.user_id = v_uid)
     or exists (select 1 from public.collector_location l where l.user_id = v_uid)
     or exists (select 1 from auth.sessions s where s.user_id = v_uid) then
    raise exception 'CLOSEOUT STOP: residuo direto';
  end if;
  if not (not exists (select 1 from public.inventory i where not exists (select 1 from auth.users u where u.id = i.owner_user_id))) then
    raise exception 'CLOSEOUT STOP: invariante sem_inventario_orfao';
  end if;
  if not (not exists (select 1 from public.collector_postal_check k where not exists (select 1 from auth.users u where u.id = k.user_id))) then
    raise exception 'CLOSEOUT STOP: invariante sem_controle_orfao';
  end if;
  if not (not exists (select 1 from public.collector_postal_check c where c.postal_code is not null and not exists (select 1 from public.collector_location l where l.user_id = c.user_id))) then
    raise exception 'CLOSEOUT STOP: invariante sem_cep_orfao';
  end if;

  -- 8. demais titulares intactos (mesmo instantâneo)
  if (select count(*) from auth.users) <> v_contas - 1 then
    raise exception 'CLOSEOUT STOP: contagem de contas inesperada';
  end if;
  if md5(concat_ws('#', (select md5(coalesce(string_agg(u.id::text, ',' order by u.id), '')) from auth.users u where encode(sha256(convert_to((u.id)::text, 'UTF8')), 'hex') <> v_sha), (select md5(coalesce(string_agg(p.id::text || '/' || p.username, ',' order by p.id), '')) from public.user_profile p where encode(sha256(convert_to((p.id)::text, 'UTF8')), 'hex') <> v_sha), (select md5(coalesce(string_agg(i.id::text || '/' || i.owner_user_id::text, ',' order by i.id), '')) from public.inventory i where encode(sha256(convert_to((i.owner_user_id)::text, 'UTF8')), 'hex') <> v_sha), (select md5(coalesce(string_agg(coalesce((l.user_id)::text, '-') || '/' || coalesce((l.country_code)::text, '-') || '/' || coalesce((l.federative_unit_code)::text, '-') || '/' || coalesce((l.municipality_code)::text, '-') || '/' || coalesce((l.neighborhood)::text, '-') || '/' || coalesce((l.postal_code)::text, '-') || '/' || coalesce((l.postal_code_status)::text, '-') || '/' || coalesce(extract(epoch from l.postal_code_confirmed_at)::text, '-') || '/' || coalesce(extract(epoch from l.created_at)::text, '-') || '/' || coalesce(extract(epoch from l.updated_at)::text, '-'), ',' order by l.user_id), '')) from public.collector_location l where encode(sha256(convert_to((l.user_id)::text, 'UTF8')), 'hex') <> v_sha), (select md5(coalesce(string_agg(coalesce((k.user_id)::text, '-') || '/' || coalesce((k.postal_code)::text, '-') || '/' || coalesce((k.municipality_code)::text, '-') || '/' || coalesce((k.result)::text, '-') || '/' || coalesce(extract(epoch from k.checked_at)::text, '-') || '/' || coalesce((select string_agg(extract(epoch from q.t)::text, ';' order by q.o) from unnest(k.attempts) with ordinality q(t, o)), '-'), ',' order by k.user_id), '')) from public.collector_postal_check k where encode(sha256(convert_to((k.user_id)::text, 'UTF8')), 'hex') <> v_sha), (select md5(coalesce(string_agg(coalesce((n.user_id)::text, '-') || '/' || coalesce((n.status)::text, '-') || '/' || coalesce((n.nickname)::text, '-') || '/' || coalesce((n.nickname_key)::text, '-') || '/' || coalesce((n.reach)::text, '-') || '/' || coalesce(extract(epoch from n.nickname_changed_at)::text, '-') || '/' || coalesce(extract(epoch from n.activated_at)::text, '-') || '/' || coalesce(extract(epoch from n.paused_at)::text, '-') || '/' || coalesce(extract(epoch from n.left_at)::text, '-') || '/' || coalesce(extract(epoch from n.created_at)::text, '-') || '/' || coalesce(extract(epoch from n.updated_at)::text, '-'), ',' order by n.user_id), '')) from public.network_participation n where encode(sha256(convert_to((n.user_id)::text, 'UTF8')), 'hex') <> v_sha))) <> v_outros then
    raise exception 'CLOSEOUT STOP: estado de outros titulares mudou';
  end if;
  raise notice 'CLOSEOUT OK';
end
$closeout$;

commit;
