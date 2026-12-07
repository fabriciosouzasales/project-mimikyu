/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5417 - P1: exclusão administrativa mínima de conta (procedimento operacional)
Versão......: 1.0 (2026-12-07, rodada A — PROPOSTA, NÃO EXECUTADA)
Decisão.....: proprietário, 2026-12-07 — exclusão administrativa mínima, sem interface nova, autoexclusão,
              automação ou exclusão em lote; histórico etário apagado com a conta; só a evidência mínima do
              responsável é conservada (durante o vínculo + 12 meses); hash = pseudônimo, NÃO anonimização.
Base........: leitura somente das dependências reais no LIVE (pg_constraint/pg_trigger, 2026-12-07): seis
              ligações RESTRICT bloqueiam a exclusão em Authentication (inventory, collection, bulk_operation,
              collection_creation_request, storage_container_creation_request, collection_master_set_finish
              .adopted_by_user_id); as demais são CASCADE/SET NULL e saem com a conta. Os gatilhos de guarda
              (atividade imutável, fichário, Lock, presença de escopo) já liberam a exclusão em cascata.
Fases.......: (A) p1_suspend_account — bloqueia NOVOS logins e renovações (banned_until; sessões removidas).
                  Tokens de acesso já emitidos (JWT) NÃO são invalidados: continuam aceitos até expirar. Por
                  isso o pedido registra a janela de espera (≥ validade configurada do token de acesso no
                  projeto, conferida no painel) e nenhum dado é expurgado antes dela;
              (B) p1_purge_account_data — depois da janela (sem token válido do titular): remove, na ordem
                  segura, os dados de colecionismo que impedem a exclusão. Referências em coleções de terceiros
                  NÃO bloqueiam e NÃO apagam dados do outro titular: acabamento adotado pelo titular em coleção
                  alheia é reatribuído ao dono da coleção; vínculos com exemplares/coleções do titular
                  (alocação, posição, hóspede) saem — os exemplares e coleções do outro titular ficam;
                  conserva a evidência do responsável (referência nula + pseudônimo + prazo);
              (manual) remoção dos arquivos no Storage e exclusão do usuário em Authentication (painel);
              (C) p1_complete_account_deletion — confere Authentication e Storage vazios e conclui.
              p1_cancel_account_deletion só antes do expurgo. p1_purge_expired_evidence descarta evidências
              vencidas (manual). A exclusão só está concluída depois de C.
Acesso......: funções do OPERADOR, sem nenhum privilégio para anon, authenticated ou service_role: executadas
              só pelo executor STD-005 (papel postgres). Tabela com RLS e sem políticas.
================================================================
*/
begin;

set local lock_timeout = '5s';

-- ---------------------------------------------------------------- (1) evidência do responsável sobrevive à conta

alter table public.platform_guardian_consent
  alter column minor_user_id drop not null,
  add column minor_user_ref text null,
  add column account_closed_at timestamptz null,
  add column retain_until date null,
  add constraint chk_platform_guardian_consent_subject check (minor_user_id is not null or minor_user_ref is not null),
  add constraint chk_platform_guardian_consent_ref check (minor_user_ref is null or minor_user_ref ~ '^[0-9a-f]{64}$');

alter table public.platform_guardian_consent
  drop constraint fk_platform_guardian_consent_minor;

alter table public.platform_guardian_consent
  add constraint fk_platform_guardian_consent_minor foreign key (minor_user_id)
    references auth.users (id) on update restrict on delete set null;

-- ---------------------------------------------------------------- (2) pedido de exclusão (rastreabilidade)

create table public.account_deletion_request (
  id                bigint      generated always as identity,
  user_id           uuid        null,
  user_ref          text        not null,
  request_reference text        not null,
  requested_on      date        not null,
  token_window_minutes integer  not null,
  status            text        not null default 'SUSPENDED',
  operator          text        not null,
  suspended_at      timestamptz not null default now(),
  purged_at         timestamptz null,
  completed_at      timestamptz null,
  cancelled_at      timestamptz null,
  cancel_reason     text        null,
  counts            jsonb       null,
  constraint pk_account_deletion_request primary key (id),
  constraint chk_account_deletion_request_status check (status in ('SUSPENDED', 'PURGED', 'COMPLETED', 'CANCELLED')),
  constraint chk_account_deletion_request_ref check (user_ref ~ '^[0-9a-f]{64}$'),
  constraint chk_account_deletion_request_reference check (char_length(request_reference) between 3 and 200),
  constraint chk_account_deletion_request_operator check (char_length(operator) between 2 and 120),
  constraint chk_account_deletion_request_window check (token_window_minutes between 60 and 10080),
  constraint chk_account_deletion_request_flow check (
    (status in ('SUSPENDED', 'PURGED')) = (user_id is not null)
    and (status in ('PURGED', 'COMPLETED')) = (purged_at is not null)
    and (status = 'COMPLETED') = (completed_at is not null)
    and (status = 'CANCELLED') = (cancelled_at is not null)
    and (status = 'CANCELLED') = (cancel_reason is not null)
  )
);

create unique index uq_account_deletion_request_open
  on public.account_deletion_request (user_id) where status in ('SUSPENDED', 'PURGED');

alter table public.account_deletion_request enable row level security;

revoke all on table public.account_deletion_request from public;
revoke all on table public.account_deletion_request from anon;
revoke all on table public.account_deletion_request from authenticated;
revoke all on table public.account_deletion_request from service_role;
revoke all on sequence public.account_deletion_request_id_seq from public;
revoke all on sequence public.account_deletion_request_id_seq from anon;
revoke all on sequence public.account_deletion_request_id_seq from authenticated;
revoke all on sequence public.account_deletion_request_id_seq from service_role;

-- ---------------------------------------------------------------- (3) funções do operador

-- Pseudônimo estável do titular (sha256 do id). Dado pessoal pseudonimizado — NÃO é anonimização.
create function public.p1_user_ref(p_uid uuid)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select encode(pg_catalog.sha256(convert_to(p_uid::text, 'UTF8')), 'hex')
$fn$;

-- (A) Suspensão: bloqueia novos logins e renovações e encerra as sessões; abre o pedido com a janela de espera
-- (minutos ≥ validade do token de acesso configurada no projeto; mínimo 60). Tokens já emitidos seguem válidos
-- até expirar — o expurgo só é aceito depois da janela.
create function public.p1_suspend_account(p_username text, p_request_reference text, p_requested_on date, p_operator text, p_token_window_minutes integer)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
declare
  v_uid uuid;
  v_id  bigint;
  v_ref text := btrim(coalesce(p_request_reference, ''));
  v_op  text := btrim(coalesce(p_operator, ''));
begin
  select up.id into v_uid from public.user_profile up where up.username = lower(btrim(coalesce(p_username, '')));
  if v_uid is null then
    raise exception 'USER_NOT_FOUND' using errcode = '22023';
  end if;
  if exists (select 1 from public.admin_user a where a.id = v_uid) then
    raise exception 'TARGET_IS_ADMIN' using errcode = '42501', hint = 'revogue o papel administrativo antes';
  end if;
  if exists (select 1 from public.account_deletion_request r where r.user_id = v_uid and r.status in ('SUSPENDED', 'PURGED')) then
    raise exception 'REQUEST_ALREADY_OPEN' using errcode = '55000';
  end if;
  if char_length(v_ref) not between 3 and 200 then
    raise exception 'INVALID_REQUEST_REFERENCE' using errcode = '22023';
  end if;
  if p_requested_on is null or p_requested_on > current_date then
    raise exception 'INVALID_REQUESTED_ON' using errcode = '22023';
  end if;
  if char_length(v_op) not between 2 and 80 then
    raise exception 'INVALID_OPERATOR' using errcode = '22023';
  end if;
  if p_token_window_minutes is null or p_token_window_minutes not between 60 and 10080 then
    raise exception 'INVALID_TOKEN_WINDOW' using errcode = '22023', hint = 'minutos ≥ validade do token de acesso do projeto (mínimo 60)';
  end if;

  update auth.users u set banned_until = 'infinity'::timestamptz where u.id = v_uid;
  delete from auth.sessions s where s.user_id = v_uid;

  insert into public.account_deletion_request (user_id, user_ref, request_reference, requested_on, token_window_minutes, operator)
  values (v_uid, public.p1_user_ref(v_uid), v_ref, p_requested_on, p_token_window_minutes, current_user || ' / ' || v_op)
  returning id into v_id;

  return jsonb_build_object('request_id', v_id, 'user_ref', public.p1_user_ref(v_uid),
                            'purge_not_before', now() + make_interval(mins => p_token_window_minutes));
end
$fn$;

-- Cancelamento (só antes do expurgo): devolve o acesso.
create function public.p1_cancel_account_deletion(p_request_id bigint, p_reason text, p_operator text)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
declare
  r public.account_deletion_request%rowtype;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  select * into r from public.account_deletion_request d where d.id = p_request_id for update;
  if not found then
    raise exception 'REQUEST_NOT_FOUND' using errcode = '22023';
  end if;
  if r.status <> 'SUSPENDED' then
    raise exception 'CANNOT_CANCEL' using errcode = '55000', hint = 'só pedidos ainda não expurgados';
  end if;
  if char_length(v_reason) not between 10 and 500 or char_length(btrim(coalesce(p_operator, ''))) not between 2 and 80 then
    raise exception 'INVALID_REASON' using errcode = '22023';
  end if;
  update auth.users u set banned_until = null where u.id = r.user_id;
  update public.account_deletion_request d
     set status = 'CANCELLED', cancelled_at = now(), cancel_reason = v_reason, user_id = null,
         operator = d.operator || ' | cancelado: ' || current_user || ' / ' || btrim(p_operator)
   where d.id = p_request_id;
  return jsonb_build_object('request_id', p_request_id, 'status', 'CANCELLED');
end
$fn$;

-- (B) Expurgo dos dados de colecionismo que impedem a exclusão em Authentication. Transação única: qualquer
-- recusa ou falha desfaz tudo. Dados do outro titular (exemplares, coleções, fichários) nunca são apagados.
create function public.p1_purge_account_data(p_request_id bigint, p_username_confirm text, p_operator text)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
declare
  r        public.account_deletion_request%rowtype;
  v_uid    uuid;
  v_inv    uuid;
  v_cols   uuid[];
  v_lays   uuid[];
  v_conts  uuid[];
  v_n      integer;
  v_counts jsonb := '{}'::jsonb;
  v_tp     jsonb;
begin
  select * into r from public.account_deletion_request d where d.id = p_request_id for update;
  if not found then
    raise exception 'REQUEST_NOT_FOUND' using errcode = '22023';
  end if;
  if r.status <> 'SUSPENDED' then
    raise exception 'REQUEST_NOT_SUSPENDED' using errcode = '55000';
  end if;
  v_uid := r.user_id;
  if not exists (select 1 from public.user_profile up where up.id = v_uid and up.username = lower(btrim(coalesce(p_username_confirm, '')))) then
    raise exception 'USERNAME_MISMATCH' using errcode = '22023';
  end if;
  if not exists (select 1 from auth.users u where u.id = v_uid and u.banned_until is not null and u.banned_until > now()) then
    raise exception 'ACCESS_NOT_BLOCKED' using errcode = '55000';
  end if;
  if now() < r.suspended_at + make_interval(mins => r.token_window_minutes) then
    raise exception 'TOO_EARLY' using errcode = '55000', hint = 'aguarde a janela registrada (validade do token de acesso)';
  end if;
  if char_length(btrim(coalesce(p_operator, ''))) not between 2 and 80 then
    raise exception 'INVALID_OPERATOR' using errcode = '22023';
  end if;
  delete from auth.sessions s where s.user_id = v_uid;

  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;
  v_cols  := array(select c.id from public.collection c where c.owner_user_id = v_uid);
  v_lays  := array(select l.id from public.collection_layout l where l.collection_id = any (v_cols));
  v_conts := array(select sc.id from public.storage_container sc where sc.inventory_id is not distinct from v_inv and v_inv is not null);

  -- Terceiros. Local do titular usado por coleção/fichário alheio não deveria existir (o local acompanha o dono);
  -- se existir, é inconsistência: recusa sem alterar nada (procedimento: tratar como defeito, não como pedido).
  v_tp := jsonb_build_object(
    'local_usado_por_alheio', (select count(*) from public.collection c where c.default_storage_container_id = any (v_conts) and c.owner_user_id <> v_uid)
                            + (select count(*) from public.collection_layout l where l.storage_container_id = any (v_conts) and not (l.collection_id = any (v_cols))));
  if (v_tp ->> 'local_usado_por_alheio')::bigint > 0 then
    raise exception 'THIRD_PARTY_INCONSISTENCY' using errcode = '55000', detail = v_tp::text,
      hint = 'local do titular referenciado por dado de outra conta; tratar como defeito antes do expurgo';
  end if;

  -- Acabamento adotado pelo titular em coleção de outra conta: a coleção e o acabamento são do outro titular;
  -- só a atribuição passa ao dono da coleção (a exclusão em Authentication seria bloqueada por essa referência).
  update public.collection_master_set_finish f
     set adopted_by_user_id = c.owner_user_id
    from public.collection c
   where c.id = f.collection_id and f.adopted_by_user_id = v_uid and c.owner_user_id <> v_uid;
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('terceiros_acabamentos_reatribuidos', v_n);

  -- Vínculos cruzados que saem (os objetos do outro titular ficam): exemplar do titular alocado em coleção
  -- alheia; exemplar alheio alocado em coleção do titular.
  v_counts := v_counts || jsonb_build_object('terceiros_alocacoes_desfeitas', (
    select count(*) from public.collection_allocation a join public.collection c on c.id = a.collection_id
      join public.physical_card p on p.id = a.physical_card_id
     where (c.owner_user_id = v_uid) <> (p.inventory_id is not distinct from v_inv and v_inv is not null)));

  -- Ordem segura (dependências reais, 2026-12-07).
  delete from public.collection_allocation a
   where a.collection_id = any (v_cols)
      or a.physical_card_id in (select p.id from public.physical_card p where p.inventory_id = v_inv);
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('alocacoes', v_n);
  delete from public.physical_card p where p.inventory_id = v_inv;
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('exemplares', v_n);

  delete from public.collection_layout_guest g where g.layout_id = any (v_lays) or g.collection_id = any (v_cols);
  -- Posições do titular travadas (Lock) com exemplar de outra conta: destravar as posições DO TITULAR antes de
  -- esvaziá-las (o exemplar alheio continua no inventário do dono).
  update public.collection_layout_slot s set locked = false
    from public.collection_layout_page pg
   where s.page_id = pg.id and pg.layout_id = any (v_lays) and s.locked;
  delete from public.collection_layout_slot_assignment sa
   using public.collection_layout_slot s, public.collection_layout_page pg
   where sa.slot_id = s.id and s.page_id = pg.id and pg.layout_id = any (v_lays);
  delete from public.collection_layout_slot_expected_content e where e.collection_id = any (v_cols);
  delete from public.collection_layout_slot_expected_content e
   using public.collection_layout_slot s, public.collection_layout_page pg
   where e.slot_id = s.id and s.page_id = pg.id and pg.layout_id = any (v_lays);
  delete from public.collection_layout_slot_image i
   using public.collection_layout_slot s, public.collection_layout_page pg
   where i.slot_id = s.id and s.page_id = pg.id and pg.layout_id = any (v_lays);
  delete from public.collection_layout_slot s using public.collection_layout_page pg
   where s.page_id = pg.id and pg.layout_id = any (v_lays);
  delete from public.collection_layout_region_image ri
   using public.collection_layout_region rg, public.collection_layout_page pg
   where ri.region_id = rg.id and rg.page_id = pg.id and pg.layout_id = any (v_lays);
  delete from public.collection_layout_region rg using public.collection_layout_page pg
   where rg.page_id = pg.id and pg.layout_id = any (v_lays);
  delete from public.collection_layout_page pg where pg.layout_id = any (v_lays);
  delete from public.collection_layout l where l.id = any (v_lays);
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('ficharios', v_n);

  delete from public.collection_pokedex_position_primary_representative pr where pr.collection_id = any (v_cols);
  delete from public.collection c where c.owner_user_id = v_uid;
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('colecoes', v_n);
  delete from public.collection_creation_request cr where cr.owner_user_id = v_uid;
  delete from public.storage_container_creation_request sr where sr.owner_user_id = v_uid;
  delete from public.storage_container sc where sc.id = any (v_conts);
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('locais', v_n);
  delete from public.bulk_operation b where b.owner_user_id = v_uid;
  delete from public.inventory i where i.owner_user_id = v_uid;
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('inventario', v_n);

  -- Evidência mínima do responsável: conservada pelo prazo (vínculo encerrado + 12 meses), com pseudônimo.
  update public.platform_guardian_consent g
     set revoked_at = coalesce(g.revoked_at, now()),
         revoke_reason = coalesce(g.revoke_reason, 'Encerramento da conta (P1, pedido ' || p_request_id || ')'),
         account_closed_at = now(),
         retain_until = (current_date + interval '12 months')::date,
         minor_user_ref = r.user_ref
   where g.minor_user_id = v_uid;
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('evidencias_responsavel_conservadas', v_n);

  v_counts := v_counts || jsonb_build_object('storage_pendente', (
    select coalesce(jsonb_object_agg(x.bucket_id, x.n), '{}'::jsonb)
      from (select o.bucket_id, count(*) as n from storage.objects o
             where o.owner = v_uid or o.owner_id = v_uid::text group by o.bucket_id) x));

  update public.account_deletion_request d
     set status = 'PURGED', purged_at = now(), counts = v_counts,
         operator = d.operator || ' | expurgo: ' || current_user || ' / ' || btrim(p_operator)
   where d.id = p_request_id;
  return jsonb_build_object('request_id', p_request_id, 'status', 'PURGED', 'counts', v_counts);
end
$fn$;

-- (C) Conclusão: só com Authentication e Storage sem nada do titular.
create function public.p1_complete_account_deletion(p_request_id bigint, p_operator text)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
declare
  r public.account_deletion_request%rowtype;
  v_storage bigint;
begin
  select * into r from public.account_deletion_request d where d.id = p_request_id for update;
  if not found then
    raise exception 'REQUEST_NOT_FOUND' using errcode = '22023';
  end if;
  if r.status <> 'PURGED' then
    raise exception 'REQUEST_NOT_PURGED' using errcode = '55000';
  end if;
  if exists (select 1 from auth.users u where u.id = r.user_id) then
    raise exception 'AUTH_PENDING' using errcode = '55000', hint = 'excluir o usuário em Authentication (painel)';
  end if;
  select count(*) into v_storage from storage.objects o where o.owner = r.user_id or o.owner_id = r.user_id::text;
  if v_storage > 0 then
    raise exception 'STORAGE_PENDING' using errcode = '55000', detail = v_storage::text, hint = 'remover os arquivos do titular no Storage (painel)';
  end if;
  if exists (select 1 from public.user_profile p where p.id = r.user_id)
     or exists (select 1 from public.inventory i where i.owner_user_id = r.user_id)
     or exists (select 1 from public.collection c where c.owner_user_id = r.user_id)
     or exists (select 1 from public.user_age_profile a where a.user_id = r.user_id)
     or exists (select 1 from public.platform_guardian_consent g where g.minor_user_id = r.user_id) then
    raise exception 'RESIDUAL_DATA' using errcode = '55000';
  end if;
  if char_length(btrim(coalesce(p_operator, ''))) not between 2 and 80 then
    raise exception 'INVALID_OPERATOR' using errcode = '22023';
  end if;
  update public.account_deletion_request d
     set status = 'COMPLETED', completed_at = now(), user_id = null,
         operator = d.operator || ' | conclusão: ' || current_user || ' / ' || btrim(p_operator)
   where d.id = p_request_id;
  return jsonb_build_object('request_id', p_request_id, 'status', 'COMPLETED');
end
$fn$;

-- Descarte manual das evidências vencidas (prazo da política) e dos pedidos encerrados há mais de 12 meses.
create function public.p1_purge_expired_evidence(p_operator text)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
declare
  v_g integer;
  v_r integer;
begin
  if char_length(btrim(coalesce(p_operator, ''))) not between 2 and 80 then
    raise exception 'INVALID_OPERATOR' using errcode = '22023';
  end if;
  delete from public.platform_guardian_consent g
   where (g.retain_until is not null and g.retain_until < current_date)
      or (g.account_closed_at is null and g.revoked_at is not null and g.revoked_at < now() - interval '12 months');
  get diagnostics v_g = row_count;
  delete from public.account_deletion_request d
   where d.status in ('COMPLETED', 'CANCELLED')
     and coalesce(d.completed_at, d.cancelled_at) < now() - interval '12 months';
  get diagnostics v_r = row_count;
  return jsonb_build_object('evidencias_descartadas', v_g, 'pedidos_descartados', v_r);
end
$fn$;

-- ---------------------------------------------------------------- privilégios: só o operador (papel postgres)

revoke all on function public.p1_user_ref(uuid) from public, anon, authenticated, service_role;
revoke all on function public.p1_suspend_account(text, text, date, text, integer) from public, anon, authenticated, service_role;
revoke all on function public.p1_cancel_account_deletion(bigint, text, text) from public, anon, authenticated, service_role;
revoke all on function public.p1_purge_account_data(bigint, text, text) from public, anon, authenticated, service_role;
revoke all on function public.p1_complete_account_deletion(bigint, text) from public, anon, authenticated, service_role;
revoke all on function public.p1_purge_expired_evidence(text) from public, anon, authenticated, service_role;

do $chk$
begin
  if not (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.account_deletion_request'::regclass) then
    raise exception '5417: RLS ausente';
  end if;
  if exists (select 1 from public.account_deletion_request) then
    raise exception '5417: dado inesperado';
  end if;
  if (select c.confdeltype from pg_catalog.pg_constraint c
       where c.conrelid = 'public.platform_guardian_consent'::regclass and c.conname = 'fk_platform_guardian_consent_minor') <> 'n' then
    raise exception '5417: evidência do responsável ainda seria apagada com a conta';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
