/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5423_create_list_my_trade_cards.sql — CI-04a-R3: cartas da página Troca de Cartas
Versão......: 1.1 (2026-12-11, CI-04a-R3-CORRECTION-01: associação por ENTRADA da Lista de desejos; PROPOSTA,
              NÃO EXECUTADA). 1.0: associação por variante (defeito: uma busca de uma entrada fazia outra entrada da
              mesma variante, noutro idioma, aparecer).
Depende de..: 5422 v1.1 (aplicada e homologada no LIVE em 2026-12-10). NÃO altera nada da 5422.
Objetivo....: listar, para o PRÓPRIO interessado, as entradas da sua Lista de desejos que tiveram correspondência
              revelada por uma BUSCA EXPLÍCITA DAQUELA ENTRADA nas últimas 24 h e que continua válida AGORA.
Por que uma tabela nova (correção): a 5422 guarda a última consulta e as identidades reveladas por VARIANTE
              (network_opportunity_view / _reveal), sem a entrada que originou a consulta. Duas entradas da mesma
              variante (ex.: idiomas diferentes) ficam indistinguíveis. A 5423 registra, por ENTRADA, os refs que a
              própria busca (ou a reposição ao ocultar) revelou — em network_trade_match, privada — por meio de duas
              funções que apenas envolvem o núcleo homologado da 5422:
                search_my_wishlist_trade(p_entry_id, p_conditions)  ≡ get_my_wishlist_opportunities + registro
                hide_my_wishlist_trade(p_entry_id, p_ref)           ≡ hide_my_wishlist_opportunity + registro
              Mesmo núcleo (network_opportunity_core / _hide_core), mesmas portas, mesmo D-27, mesma resposta; o
              registro guarda só (interessado, entrada, ref, condições efetivas, instante). Nada novo é revelado.
Leitura.....: list_my_trade_cards(p_limit, p_offset) — somente leitura, não consome D-27, não revela identidade nova.
  - Fonte: network_trade_match da PRÓPRIA entrada (ref registrado há menos de 24 h) × network_opportunity_reveal
    (ref → dono). Uma entrada só aparece por refs da sua própria busca.
  - Revalidação a cada leitura (mesmos predicados do núcleo da 5422): dono em network_eligible_participants();
    não ocultado; sem bloqueio (gancho C3); par no alcance (D-03/D-31); exemplar AVAILABLE (5419) da variante,
    no idioma da entrada (ou qualquer, se a entrada não tem idioma) e numa das condições efetivas daquela busca.
  - Interessado: mesmas portas do núcleo (ACTIVE, adulto, WISHLIST_MATCHING vigente).
Saída.......: jsonb { status: 'OK', entries: [ … ], has_more } com, por carta, SÓ dados da própria entrada e do
              catálogo: entry_id, card_variant_id, card_name, collector_number, collector_total, card_set_code,
              card_set_name, variant_label, variant_available, language_code, image_path_pt, image_path_en.
              Nunca: apelido, dono, ref, área, faixa, condição de terceiros, quantidade, contagem.
Acesso......: três funções públicas SECURITY DEFINER, search_path vazio, só authenticated; núcleos internos sem
              EXECUTE para anon/authenticated; tabela privada (RLS ligada, nenhuma política, nenhum privilégio).
================================================================
*/
begin;

set local lock_timeout = '5s';

-- ---------------------------------------------------------------- pré-condições (falha rápida)
do $pre$
begin
  if public.network_discovery_open() then
    raise exception 'PRECHECK 5423: descoberta aberta — RECUSAR';
  end if;
  if to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)') is null
     or to_regprocedure('public.network_opportunity_hide_core(uuid, uuid, uuid)') is null
     or to_regclass('public.network_opportunity_view') is null
     or to_regclass('public.network_opportunity_reveal') is null
     or to_regclass('public.network_opportunity_hidden') is null
     or to_regprocedure('public.network_eligible_participants()') is null
     or to_regprocedure('public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean)') is null
     or to_regprocedure('public.network_opportunity_blocked(uuid, uuid)') is null
     or to_regprocedure('public.network_status_for(uuid)') is null then
    raise exception 'PRECHECK 5423: 5422 ausente';
  end if;
  if to_regclass('public.network_trade_match') is not null
     or to_regprocedure('public.list_my_trade_cards(integer, integer)') is not null
     or to_regprocedure('public.network_trade_cards_core(uuid, integer, integer)') is not null then
    raise exception 'PRECHECK 5423: já aplicada';
  end if;
end
$pre$;

-- ---------------------------------------------------------------- registro por entrada (privado)
-- Um ref revelado ao interessado por uma busca explícita DAQUELA entrada (ou pela reposição ao ocultar nela).
create table public.network_trade_match (
  viewer_id   uuid        not null,
  entry_id    uuid        not null,
  ref         uuid        not null,
  conditions  text[]      not null,
  revealed_at timestamptz not null default clock_timestamp(),
  constraint pk_network_trade_match primary key (viewer_id, entry_id, ref),
  constraint fk_network_trade_match_viewer foreign key (viewer_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_network_trade_match_entry foreign key (entry_id)
    references public.card_wishlist_entry (id) on update restrict on delete cascade,
  constraint fk_network_trade_match_ref foreign key (ref)
    references public.network_opportunity_reveal (ref) on update restrict on delete cascade,
  constraint chk_network_trade_match_conditions check (cardinality(conditions) between 1 and 6)
);
create index ix_network_trade_match_viewer_at on public.network_trade_match (viewer_id, revealed_at);
create index ix_network_trade_match_entry on public.network_trade_match (entry_id);
create index ix_network_trade_match_ref on public.network_trade_match (ref);

comment on table public.network_trade_match is
  'CI-04a-R3 (5423): refs revelados ao interessado por busca explícita de UMA entrada da Lista de desejos (associação por entrada, não por variante). Privada; escrita só por network_trade_record.';

alter table public.network_trade_match enable row level security;
revoke all on table public.network_trade_match from public;
revoke all on table public.network_trade_match from anon;
revoke all on table public.network_trade_match from authenticated;

-- ---------------------------------------------------------------- registro (interno)
-- Grava os refs de uma resposta OK do núcleo para a entrada. p_replace: busca (substitui o registro da entrada);
-- falso: reposição ao ocultar (acrescenta). Condições = as efetivas guardadas pela própria chamada do núcleo.
create function public.network_trade_record(p_viewer uuid, p_entry_id uuid, p_result jsonb, p_key text, p_replace boolean)
returns void
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_variant uuid;
  v_conds   text[];
begin
  if p_viewer is null or p_entry_id is null or p_result is null or p_replace is null
     or p_key is null or p_key not in ('opportunities', 'replacements') then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  if p_result ->> 'status' is distinct from 'OK' then
    return;
  end if;
  select w.card_variant_id into v_variant
    from public.card_wishlist_entry w where w.id = p_entry_id and w.user_id = p_viewer;
  if not found then
    return;
  end if;
  select v.conditions into v_conds
    from public.network_opportunity_view v where v.viewer_id = p_viewer and v.card_variant_id = v_variant;
  if not found then
    return;
  end if;

  -- Limpeza oportunista do próprio interessado (fora da janela de 24 h não serve para nada).
  delete from public.network_trade_match m
   where m.viewer_id = p_viewer and m.revealed_at <= clock_timestamp() - interval '24 hours';
  if p_replace then
    delete from public.network_trade_match m where m.viewer_id = p_viewer and m.entry_id = p_entry_id;
  end if;

  insert into public.network_trade_match as m (viewer_id, entry_id, ref, conditions, revealed_at)
  select p_viewer, p_entry_id, x.ref, v_conds, clock_timestamp()
    from jsonb_array_elements(coalesce(p_result -> p_key, '[]'::jsonb)) o(value)
    join public.network_opportunity_reveal x
      on x.ref = (o.value ->> 'ref')::uuid and x.viewer_id = p_viewer and x.card_variant_id = v_variant
  on conflict on constraint pk_network_trade_match
  do update set conditions = excluded.conditions, revealed_at = excluded.revealed_at;
end
$fn$;

comment on function public.network_trade_record(uuid, uuid, jsonb, text, boolean) is
  'CI-04a-R3 (5423): registra por ENTRADA os refs revelados por uma busca explícita (ou reposição). Interna.';

-- ---------------------------------------------------------------- núcleo da leitura (interno, somente leitura)
create function public.network_trade_cards_core(p_viewer uuid, p_limit integer, p_offset integer)
returns jsonb
language plpgsql
stable
set search_path = ''
as $fn$
#variable_conflict error
declare
  c_window constant interval := interval '24 hours'; -- mesma janela móvel de D-27
  v_status jsonb;
  v_rows   jsonb;
  v_n      integer;
begin
  if p_viewer is null or p_limit is null or p_offset is null
     or p_limit not between 1 and 60 or p_offset not between 0 and 10000 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;

  -- Portas do interessado: as mesmas do núcleo da 5422 (nada é lido antes delas).
  v_status := public.network_status_for(p_viewer);
  if v_status ->> 'status' is distinct from 'ACTIVE' then
    return jsonb_build_object('status', coalesce(v_status ->> 'status', 'NOT_PARTICIPANT'));
  end if;
  if not exists (select 1 from public.user_age_profile a
                  where a.user_id = p_viewer
                    and public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date)) = 'ADULT') then
    return jsonb_build_object('status', 'NOT_ELIGIBLE');
  end if;
  if not exists (select 1
                   from public.network_consent c
                   join public.network_consent_document d
                     on d.purpose = c.purpose and d.version = c.version and d.status = 'PUBLISHED'
                  where c.user_id = p_viewer and c.purpose = 'WISHLIST_MATCHING') then
    return jsonb_build_object('status', 'NO_AUTHORIZATION');
  end if;

  with known as (
    -- Só refs registrados para ESTA entrada por uma busca dela (associação por entrada, não por variante).
    select w.id as entry_id, w.card_variant_id, w.language_id, w.created_at, m.conditions, x.owner_id
      from public.network_trade_match m
      join public.card_wishlist_entry w
        on w.id = m.entry_id and w.user_id = p_viewer
      join public.network_opportunity_reveal x
        on x.ref = m.ref and x.viewer_id = p_viewer and x.card_variant_id = w.card_variant_id
     where m.viewer_id = p_viewer
       and m.revealed_at > now() - c_window
  ),
  e as materialized (
    select * from public.network_eligible_participants()
  ),
  me as (
    select * from e where e.user_id = p_viewer
  ),
  valid as (
    select distinct k.entry_id, k.card_variant_id, k.language_id, k.created_at
      from known k
      join e o on o.user_id = k.owner_id
      cross join me
     where not exists (select 1 from public.network_opportunity_hidden h
                        where h.viewer_id = p_viewer and h.card_variant_id = k.card_variant_id
                          and h.owner_id = k.owner_id)
       and not public.network_opportunity_blocked(p_viewer, k.owner_id)
       and public.network_pair_in_reach(
             me.reach_effective, me.neighborhood_capable, o.reach_effective, o.neighborhood_capable,
             o.neighborhood_key = me.neighborhood_key,
             o.municipality_code = me.municipality_code,
             o.immediate_region_code = me.immediate_region_code,
             o.federative_unit_code = me.federative_unit_code)
       and exists (select 1
                     from public.physical_card pc
                     join public.trade_availability ta on ta.physical_card_id = pc.id and ta.state = 'AVAILABLE'
                     join public.inventory i on i.id = ta.inventory_id and i.id = pc.inventory_id
                    where pc.card_variant_id = k.card_variant_id
                      and i.owner_user_id = k.owner_id
                      and (k.language_id is null or pc.language_id = k.language_id)
                      and pc.condition_code = any (k.conditions))
  ),
  page as (
    select * from valid order by valid.created_at desc, valid.entry_id limit p_limit + 1 offset p_offset
  ),
  front_asset as (
    select ca.card_id,
           max(ca.storage_path) filter (where l.code = 'pt-BR') as image_path_pt,
           max(ca.storage_path) filter (where l.code = 'en')    as image_path_en
      from public.card_asset ca
      join public.card_asset_type cat on cat.id = ca.asset_type_id
      join public.language l on l.id = ca.language_id
     where cat.code = 'CARD_FRONT' and ca.is_primary and ca.is_active
       and ca.card_id in (select cv0.card_id from public.card_variant cv0 where cv0.id in (select pg.card_variant_id from page pg))
     group by ca.card_id
  ),
  itens as (
    select pg.created_at, pg.entry_id,
           jsonb_build_object(
             'entry_id', pg.entry_id,
             'card_variant_id', pg.card_variant_id,
             'card_name', c.name::text,
             'collector_number', c.collector_number::text,
             'collector_total', c.collector_total,
             'card_set_code', cs.code::text,
             'card_set_name', cs.name::text,
             'variant_label', nullif(concat_ws(' · ', vt.name, pp.name, ec.name), ''),
             'variant_available', (cv.is_active and c.is_active),
             'language_code', wl.code::text,
             'image_path_pt', fa.image_path_pt::text,
             'image_path_en', fa.image_path_en::text) as item
      from page pg
      join public.card_variant cv on cv.id = pg.card_variant_id
      join public.card c on c.id = cv.card_id
      join public.card_set cs on cs.id = c.card_set_id
      left join public.card_variant_type vt            on vt.id = cv.variant_type_id
      left join public.card_printing_profile pp        on pp.id = cv.printing_profile_id
      left join public.card_edition_context_profile ec on ec.id = cv.edition_context_profile_id
      left join public.language wl                     on wl.id = pg.language_id
      left join front_asset fa                         on fa.card_id = c.id
  )
  select coalesce(jsonb_agg(r.item order by r.created_at desc, r.entry_id), '[]'::jsonb), count(*)
    into v_rows, v_n
    from itens r;

  if v_n > p_limit then
    -- O item extra só indica que há próxima página; não é devolvido.
    v_rows := v_rows - p_limit;
  end if;
  return jsonb_build_object('status', 'OK', 'entries', v_rows, 'has_more', v_n > p_limit);
end
$fn$;

comment on function public.network_trade_cards_core(uuid, integer, integer) is
  'CI-04a-R3 (5423): entradas do interessado com correspondência revelada por busca DA PRÓPRIA ENTRADA (últimas 24 h) e ainda válida; somente leitura; não revela identidade nova nem consome D-27. Interna.';

-- ---------------------------------------------------------------- públicas (só authenticated)

-- Busca explícita de UMA entrada: o mesmo núcleo, as mesmas portas e o mesmo D-27 de get_my_wishlist_opportunities,
-- com a mesma resposta; acrescenta só o registro por entrada.
create function public.search_my_wishlist_trade(p_entry_id uuid, p_conditions text[] default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_res jsonb;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_discovery_open() then
    return jsonb_build_object('status', 'DISCOVERY_CLOSED');
  end if;
  v_res := public.network_opportunity_core(v_uid, p_entry_id, p_conditions, 'QUERY');
  perform public.network_trade_record(v_uid, p_entry_id, v_res, 'opportunities', true);
  return v_res;
end
$fn$;

-- Ocultar a partir de uma entrada: o mesmo núcleo de hide_my_wishlist_opportunity; a reposição fica registrada
-- para ESTA entrada.
create function public.hide_my_wishlist_trade(p_entry_id uuid, p_ref uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_res jsonb;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_discovery_open() then
    return jsonb_build_object('status', 'DISCOVERY_CLOSED');
  end if;
  v_res := public.network_opportunity_hide_core(v_uid, p_entry_id, p_ref);
  perform public.network_trade_record(v_uid, p_entry_id, v_res, 'replacements', false);
  return v_res;
end
$fn$;

-- Leitura da grade.
create function public.list_my_trade_cards(p_limit integer default 60, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_discovery_open() then
    return jsonb_build_object('status', 'DISCOVERY_CLOSED');
  end if;
  return public.network_trade_cards_core(v_uid, p_limit, p_offset);
end
$fn$;

comment on function public.search_my_wishlist_trade(uuid, text[]) is
  'CI-04a-R3 (5423): busca explícita de troca para UMA entrada (mesmo núcleo e D-27 da 5422) + registro por entrada.';
comment on function public.hide_my_wishlist_trade(uuid, uuid) is
  'CI-04a-R3 (5423): ocultar a partir de UMA entrada (mesmo núcleo da 5422) + registro da reposição por entrada.';
comment on function public.list_my_trade_cards(integer, integer) is
  'CI-04a-R3 (5423): página Troca de Cartas — só entradas com correspondência revelada por busca da própria entrada nas últimas 24 h e ainda válida. DISCOVERY_CLOSED com a Rede fechada.';

revoke all on function public.network_trade_record(uuid, uuid, jsonb, text, boolean) from public;
revoke all on function public.network_trade_record(uuid, uuid, jsonb, text, boolean) from anon;
revoke all on function public.network_trade_record(uuid, uuid, jsonb, text, boolean) from authenticated;
revoke all on function public.network_trade_cards_core(uuid, integer, integer) from public;
revoke all on function public.network_trade_cards_core(uuid, integer, integer) from anon;
revoke all on function public.network_trade_cards_core(uuid, integer, integer) from authenticated;
revoke all on function public.search_my_wishlist_trade(uuid, text[]) from public;
revoke all on function public.search_my_wishlist_trade(uuid, text[]) from anon;
revoke all on function public.hide_my_wishlist_trade(uuid, uuid) from public;
revoke all on function public.hide_my_wishlist_trade(uuid, uuid) from anon;
revoke all on function public.list_my_trade_cards(integer, integer) from public;
revoke all on function public.list_my_trade_cards(integer, integer) from anon;
grant execute on function public.search_my_wishlist_trade(uuid, text[]) to authenticated;
grant execute on function public.hide_my_wishlist_trade(uuid, uuid) to authenticated;
grant execute on function public.list_my_trade_cards(integer, integer) to authenticated;

commit;
