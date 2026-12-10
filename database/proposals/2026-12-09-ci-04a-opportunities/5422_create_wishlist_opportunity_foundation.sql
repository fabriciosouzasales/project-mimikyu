/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5422 - CI-04a: fundação das oportunidades da Conexão Inteligente (Matching Inteligente)
Versão......: 1.1 (2026-12-09, CI-04a-A01-AUDIT-FIX-01: alcances mistos — capacidade de bairro separada do alcance
              (HIGH-01); 1.0: CI-04a-A01 — Rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Executar só pelo executor STD-005 (CI04A_MANIFEST.txt), com
              autorização expressa: PRE (gate) → 5422 → POST (gate). Validação funcional: harness 5909
              (CI04A_HARNESS_MANIFEST.txt), depois da implantação, também só com autorização.
Autor.......: Fabrício Sales / Claude
Contrato....: docs/domain-modeling/connections/ci-01-collector-profile-contract.md v0.55 §21 (D-18 a D-29) +
              decisões complementares do proprietário na rodada CI-04a-A01 (2026-12-09): D-27 com limitação
              de frequência de 10 consultas por 60 s; C1 (sem indicadores na visão geral; consulta = pedido
              efetivo de uma carta desejada); C2 (ocultar livre, reposição na mesma operação); C3 (bloqueio
              bilateral da CI-03c: só o gancho, sem exceção temporária); C4 (k = 5: município → região
              geográfica imediata → UF → país, dentro do menor alcance dos dois).
Objetivo....: para UMA carta da Lista de desejos do interessado, até 5 colecionadores elegíveis distintos que
              têm um exemplar compatível DISPONÍVEL para troca, com os campos de D-28 e as proteções D-26/D-27.
              DESCOBERTA FECHADA: enquanto network_discovery_open() = false (5409), as quatro funções públicas
              devolvem {"status":"DISCOVERY_CLOSED"} SEM consultar nada, SEM contar consulta e SEM revelar
              ninguém. Esta migration NÃO altera network_discovery_open(), NÃO publica WISHLIST_MATCHING e NÃO
              cria consentimentos: depois de implantada, ninguém vê ninguém.
Correspondência (D-19): variante exata; idioma do desejo (NULL = qualquer); exemplar AVAILABLE pela 5419 (estado
              da linha de trade_availability, autoridade da classificação); dono ≠ interessado; interessado e dono
              elegíveis — estado derivado ACTIVE da 5409 (mesma regra de network_status_for) E faixa etária ADULT
              (5413/5414); autorização WISHLIST_MATCHING vigente do interessado; não ocultado; não bloqueado
              (gancho network_opportunity_blocked, hoje sempre false — CI-03c); dentro do MENOR alcance efetivo
              dos dois: bairro (só se os DOIS têm alcance efetivo NEIGHBORHOOD, mesmo município e mesmo bairro),
              cidade (mesmo município), região (mesma região imediata), estado (mesma UF), Brasil (qualquer).
              v1.1 (HIGH-01): o par está no alcance quando a área do alcance efetivo de CADA UM contém o outro
              (interseção; equivale a aplicar o menor alcance). A área de bairro só pode ser usada para quem tem
              CAPACIDADE de bairro — CEP CONFIRMED e autorização SHOW_NEIGHBORHOOD vigente —, nos DOIS lados,
              independentemente do alcance que o outro escolheu (D-03: "mostrar bairro ligado pelos dois lados";
              "correspondência por bairro só com localização confirmada"). Regra pura: network_pair_in_reach.
Seleção.....: filtro de condição ANTES do limite (D-21); um colecionador por carta, com a MELHOR condição
              compatível (D-18/D-28); ordem (D-29 + D-26): 1) proximidade EXIBÍVEL — faixa (5410) só quando o
              município pode ser exibido; senão o nível de área exibido; 2) melhor condição; 3) desempate estável
              por md5(interessado:dono:variante), que não usa nem permite inferir distância. Até 5 por carta.
Geografia (D-26/C4): nível exibido = o mais fino entre município → região imediata → UF → país com pelo menos
              5 participantes elegíveis na área do DONO, e nunca acima do menor alcance dos dois (país só com os
              dois em "Todo o Brasil"). Sem nível válido: {"level":"WITHIN_REACH"}, sem faixa. A faixa (5410) só
              sai com o município. Nunca CEP, bairro, endereço, coordenada, distância ou contagem.
Limites (D-27, contados no banco, janelas MÓVEIS, por interessado, serializados por trava consultiva de transação
              por interessado — sem corrida entre chamadas simultâneas da mesma conta):
              - 10 consultas por 60 s e 100 consultas por 24 h (cumulativos); consulta = cada pedido efetivo
                (get_my_wishlist_opportunities), inclusive repetição, troca de filtro ou atualização;
              - 25 identidades distintas reveladas por carta desejada (variante) em 24 h; reexibir identidade ainda
                na janela não consome; identidade cuja última exibição saiu da janela conta como nova;
              - chamada recusada (RATE_LIMITED / DAILY_LIMIT) não grava nada e não consome nada;
              - a chave é a VARIANTE (não a linha da Lista de desejos): remover e reincluir a carta, trocar o
                filtro, paginar ou atualizar não reiniciam nada.
Ocultação (D-23/C2): livre, persistente por (interessado, variante, dono), reversível, sem aviso ao ocultado, não é
              bloqueio, não conta consulta e funciona com os limites esgotados. A resposta traz SÓ as reposições
              (referências que não estavam no último resultado), calculadas com o FILTRO GUARDADO da última
              consulta efetiva (o chamador não escolhe filtro); identidade nova na reposição consome saldo; sem
              saldo, nenhuma identidade nova ("more_later": true). Reexibir não reinicia janela.
Saída.......: por oportunidade, exclusivamente: ref (identificador opaco aleatório, por interessado+variante+dono,
              para ocultar), nickname (apelido da Rede), language (código do idioma), best_condition (código
              canônico), proximity_band (ou null), area. Nunca: ids de usuário/acervo/exemplar, quantidades,
              acervo, Lista de desejos de terceiros, contato, CEP, bairro, coordenadas, distância, contagens.
Acesso......: 4 tabelas novas com RLS ligada, nenhuma política, nenhum privilégio para anon/authenticated.
              Funções públicas (SECURITY DEFINER, search_path vazio, auth.uid() obrigatório) só para authenticated:
                get_my_wishlist_opportunities(p_entry_id uuid, p_conditions text[] default null) → jsonb
                hide_my_wishlist_opportunity(p_entry_id uuid, p_ref uuid)                          → jsonb
                unhide_my_wishlist_opportunity(p_entry_id uuid, p_ref uuid)                        → jsonb
                list_my_hidden_wishlist_opportunities(p_entry_id uuid)                             → jsonb
              Funções internas (sem EXECUTE para anon/authenticated): network_reach_rank, network_band_rank,
              network_pair_in_reach,
              network_opportunity_blocked, network_eligible_participants, network_opportunity_core,
              network_opportunity_hide_core, network_opportunity_unhide_core, network_opportunity_hidden_core.
Status (jsonb "status"): OK | DISCOVERY_CLOSED | NOT_PARTICIPANT | PREPARING | PAUSED | LEFT | REQUIRES_ATTENTION |
              NOT_ELIGIBLE | NO_AUTHORIZATION | ENTRY_NOT_FOUND | NOT_FOUND | RATE_LIMITED | DAILY_LIMIT
              (com retry_after_seconds). Erros: 28000 NOT_AUTHENTICATED; 22023 INVALID_CONDITION | INVALID_CALL.
              Entrada de outra pessoa e entrada inexistente têm a MESMA resposta (ENTRY_NOT_FOUND).
Desempenho..: índice novo ix_physical_card_card_variant (exemplares por variante, entrada do cálculo); janelas por
              índices (interessado, instante); limpeza oportunista das consultas do próprio interessado com mais
              de 24 h. Metas: README do pacote (medição antes de qualquer abertura).
Não altera..: 5409/5410/5419/5420/5421 (funções e tabelas), network_discovery_open(), documentos e consentimentos,
              Lista de desejos, acervo, coleções, fichários.
================================================================
*/
begin;

set local lock_timeout = '5s';

-- ---------------------------------------------------------------- pré-condições (falha rápida)
do $pre$
begin
  if public.network_discovery_open() then
    raise exception 'PRECHECK 5422: descoberta aberta — RECUSAR';
  end if;
  if to_regclass('public.trade_availability') is null
     or to_regclass('public.card_wishlist_entry') is null
     or to_regclass('public.collector_location') is null
     or to_regclass('public.geo_br_municipality_point') is null
     or to_regclass('public.user_age_profile') is null
     or to_regprocedure('public.network_status_for(uuid)') is null
     or to_regprocedure('public.network_effective_reach(text, text, boolean)') is null
     or to_regprocedure('public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision)') is null
     or to_regprocedure('public.network_distance_band(jsonb)') is null
     or to_regprocedure('public.platform_age_band(integer)') is null
     or to_regprocedure('public.platform_age_years(integer, integer, date)') is null then
    raise exception 'PRECHECK 5422: dependência ausente';
  end if;
  if (select string_agg(c.code || ':' || c.condition_order, ',' order by c.condition_order) from public.card_condition c)
     is distinct from 'M:1,NM:2,LP:3,MP:4,HP:5,DMG:6' then
    raise exception 'PRECHECK 5422: escala card_condition diverge';
  end if;
  if to_regclass('public.network_opportunity_reveal') is not null
     or to_regclass('public.ix_physical_card_card_variant') is not null then
    raise exception 'PRECHECK 5422: já aplicada';
  end if;
end
$pre$;

-- ---------------------------------------------------------------- índice de entrada do cálculo
create index ix_physical_card_card_variant on public.physical_card (card_variant_id);

-- ---------------------------------------------------------------- tabelas (privadas)

-- Uma linha por consulta efetiva aceita (D-27). Chamadas recusadas não gravam.
create table public.network_opportunity_query (
  id              bigint      generated always as identity,
  viewer_id       uuid        not null,
  card_variant_id uuid        not null,
  queried_at      timestamptz not null default clock_timestamp(),
  constraint pk_network_opportunity_query primary key (id),
  constraint fk_network_opportunity_query_viewer foreign key (viewer_id)
    references auth.users (id) on update restrict on delete cascade
);
create index ix_network_opportunity_query_viewer_at on public.network_opportunity_query (viewer_id, queried_at);

-- Identidades reveladas por (interessado, variante, dono): ref opaco estável e última exibição (janela de 25/24 h).
create table public.network_opportunity_reveal (
  viewer_id         uuid        not null,
  card_variant_id   uuid        not null,
  owner_id          uuid        not null,
  ref               uuid        not null default gen_random_uuid(),
  first_revealed_at timestamptz not null default clock_timestamp(),
  last_revealed_at  timestamptz not null default clock_timestamp(),
  constraint pk_network_opportunity_reveal primary key (viewer_id, card_variant_id, owner_id),
  constraint uq_network_opportunity_reveal_ref unique (ref),
  constraint fk_network_opportunity_reveal_viewer foreign key (viewer_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_network_opportunity_reveal_owner foreign key (owner_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint chk_network_opportunity_reveal_pair check (viewer_id <> owner_id)
);
create index ix_network_opportunity_reveal_window
  on public.network_opportunity_reveal (viewer_id, card_variant_id, last_revealed_at);
create index ix_network_opportunity_reveal_owner on public.network_opportunity_reveal (owner_id);

-- Ocultação (D-23): por interessado, variante e dono; apelido guardado no momento de ocultar (sem leitura viva).
create table public.network_opportunity_hidden (
  viewer_id         uuid        not null,
  card_variant_id   uuid        not null,
  owner_id          uuid        not null,
  nickname_snapshot text        not null,
  hidden_at         timestamptz not null default clock_timestamp(),
  constraint pk_network_opportunity_hidden primary key (viewer_id, card_variant_id, owner_id),
  constraint fk_network_opportunity_hidden_viewer foreign key (viewer_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_network_opportunity_hidden_owner foreign key (owner_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint chk_network_opportunity_hidden_pair check (viewer_id <> owner_id)
);
create index ix_network_opportunity_hidden_owner on public.network_opportunity_hidden (owner_id);

-- Estado da última consulta efetiva por (interessado, variante): filtro guardado (a reposição usa este, nunca um
-- filtro do chamador) e referências do último resultado (a reposição devolve só o que é novo).
create table public.network_opportunity_view (
  viewer_id       uuid        not null,
  card_variant_id uuid        not null,
  conditions      text[]      not null,
  last_refs       uuid[]      not null default '{}',
  updated_at      timestamptz not null default clock_timestamp(),
  constraint pk_network_opportunity_view primary key (viewer_id, card_variant_id),
  constraint fk_network_opportunity_view_viewer foreign key (viewer_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint chk_network_opportunity_view_conditions check (cardinality(conditions) between 1 and 6)
);

comment on table public.network_opportunity_query is
  'CI-04a (D-27): consultas efetivas de oportunidades aceitas, por interessado (janelas móveis de 60 s e 24 h). Privada; escrita só por network_opportunity_core.';
comment on table public.network_opportunity_reveal is
  'CI-04a (D-27): identidades reveladas por interessado e variante (25 por 24 h móveis) e ref opaco estável. Privada; nunca devolve owner_id.';
comment on table public.network_opportunity_hidden is
  'CI-04a (D-23/C2): ocultações do interessado por variante; sem aviso ao ocultado; não é bloqueio. Privada.';
comment on table public.network_opportunity_view is
  'CI-04a (C2): filtro e referências da última consulta efetiva por variante, usados pela reposição. Privada.';

alter table public.network_opportunity_query enable row level security;
alter table public.network_opportunity_reveal enable row level security;
alter table public.network_opportunity_hidden enable row level security;
alter table public.network_opportunity_view enable row level security;

revoke all on table public.network_opportunity_query from public;
revoke all on table public.network_opportunity_query from anon;
revoke all on table public.network_opportunity_query from authenticated;
revoke all on table public.network_opportunity_reveal from public;
revoke all on table public.network_opportunity_reveal from anon;
revoke all on table public.network_opportunity_reveal from authenticated;
revoke all on table public.network_opportunity_hidden from public;
revoke all on table public.network_opportunity_hidden from anon;
revoke all on table public.network_opportunity_hidden from authenticated;
revoke all on table public.network_opportunity_view from public;
revoke all on table public.network_opportunity_view from anon;
revoke all on table public.network_opportunity_view from authenticated;
revoke all on sequence public.network_opportunity_query_id_seq from public;
revoke all on sequence public.network_opportunity_query_id_seq from anon;
revoke all on sequence public.network_opportunity_query_id_seq from authenticated;

-- ---------------------------------------------------------------- regras puras (internas)

create function public.network_reach_rank(p_reach text)
returns integer
language sql
immutable
set search_path = ''
as $fn$
  select case p_reach when 'NEIGHBORHOOD' then 0 when 'CITY' then 1 when 'REGION' then 2
                      when 'STATE' then 3 when 'COUNTRY' then 4 end
$fn$;

create function public.network_band_rank(p_band text)
returns integer
language sql
immutable
set search_path = ''
as $fn$
  select case p_band when 'SAME_CITY' then 1 when 'UP_TO_25' then 2 when 'UP_TO_50' then 3
                     when 'UP_TO_100' then 4 when 'UP_TO_250' then 5 when 'OVER_250' then 6 else 7 end
$fn$;

-- HIGH-01 — alcance do par (regra pura). Cada alcance efetivo define uma área em volta do seu titular; o par está
-- no alcance quando a área de CADA UM contém o outro (interseção = "vale o menor", D-03). A área de bairro só existe
-- para quem tem capacidade de bairro e só compara com quem também tem (os dois lados). Relações geográficas
-- encadeadas: mesmo bairro ⇒ mesmo município ⇒ mesma região imediata ⇒ mesma UF.
create function public.network_pair_in_reach(
  p_reach_a text, p_capable_a boolean, p_reach_b text, p_capable_b boolean,
  p_same_neighborhood boolean, p_same_municipality boolean, p_same_region boolean, p_same_uf boolean)
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select case least(public.network_reach_rank(p_reach_a), public.network_reach_rank(p_reach_b))
           when 0 then coalesce(p_capable_a, false) and coalesce(p_capable_b, false)
                       and coalesce(p_same_municipality, false) and coalesce(p_same_neighborhood, false)
           when 1 then coalesce(p_same_municipality, false)
           when 2 then coalesce(p_same_region, false)
           when 3 then coalesce(p_same_uf, false)
           when 4 then true
           else false
         end
$fn$;

-- C3 — gancho do bloqueio bilateral. A CI-03c substitui o corpo (bloqueio em qualquer sentido) ANTES de qualquer
-- abertura da descoberta; até lá a descoberta fica fechada e nada é exposto. Não é exceção temporária: com a
-- descoberta fechada, nenhuma função pública chega a usar este gancho.
create function public.network_opportunity_blocked(p_a uuid, p_b uuid)
returns boolean
language sql
stable
set search_path = ''
as $fn$
  select false
$fn$;

-- Participantes elegíveis, em conjunto (mesma regra de network_status_for: persistido ACTIVE, e-mail confirmado,
-- localização, apelido, alcance e as três autorizações obrigatórias na versão PUBLICADA vigente) + faixa etária
-- ADULT. Equivalência com network_status_for provada no harness 5909 (M.10).
create function public.network_eligible_participants()
returns table (
  user_id               uuid,
  nickname              text,
  reach_effective       text,
  municipality_code     integer,
  federative_unit_code  smallint,
  immediate_region_code integer,
  neighborhood_key      text,
  neighborhood_capable  boolean
)
language sql
stable
set search_path = ''
as $fn$
  with docs as (
    select d.purpose, d.version from public.network_consent_document d where d.status = 'PUBLISHED'
  ),
  req as (
    select count(*) filter (where docs.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3 as ok
      from docs
  )
  select p.user_id,
         p.nickname,
         public.network_effective_reach(
           p.reach, l.postal_code_status,
           exists (select 1 from public.network_consent c join docs d on d.purpose = c.purpose and d.version = c.version
                    where c.user_id = p.user_id and c.purpose = 'SHOW_NEIGHBORHOOD')),
         l.municipality_code,
         l.federative_unit_code,
         m.immediate_region_code,
         lower(l.neighborhood),
         l.postal_code_status = 'CONFIRMED'
           and exists (select 1 from public.network_consent c join docs d on d.purpose = c.purpose and d.version = c.version
                        where c.user_id = p.user_id and c.purpose = 'SHOW_NEIGHBORHOOD')
    from public.network_participation p
    join auth.users u on u.id = p.user_id and u.email_confirmed_at is not null
    join public.collector_location l on l.user_id = p.user_id
    join public.geo_br_municipality m on m.code = l.municipality_code
    join public.user_age_profile a on a.user_id = p.user_id
   where p.status = 'ACTIVE'
     and btrim(p.nickname) <> ''
     and p.reach is not null
     and (select req.ok from req)
     and public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date)) = 'ADULT'
     and (select count(*) from public.network_consent c join docs d on d.purpose = c.purpose and d.version = c.version
           where c.user_id = p.user_id and c.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3
$fn$;

-- ---------------------------------------------------------------- núcleo (interno)

create function public.network_opportunity_core(p_viewer uuid, p_entry_id uuid, p_conditions text[], p_mode text)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  c_k      constant integer := 5;   -- D-26: participantes elegíveis por área exibida
  c_slots  constant integer := 5;   -- D-18: colecionadores por carta
  c_minute constant integer := 10;  -- D-27: consultas por 60 s
  c_day    constant integer := 100; -- D-27: consultas por 24 h
  c_ident  constant integer := 25;  -- D-27: identidades novas por carta (variante) por 24 h
  v_now    timestamptz;
  v_status jsonb;
  v_entry  public.card_wishlist_entry%rowtype;
  v_view   public.network_opportunity_view%rowtype;
  v_conds  text[];
  v_n60    integer;
  v_n24    integer;
  v_old    timestamptz;
  v_used   integer;
  v_ref    uuid;
  v_inwin  boolean;
  v_refs   uuid[] := '{}';
  v_sel    jsonb := '[]'::jsonb;
  v_more   boolean := false;
  r        record;
begin
  if p_viewer is null or p_entry_id is null or p_mode is null or p_mode not in ('QUERY', 'REFILL') then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;

  -- Serializa as chamadas da mesma conta: contagens e gravações sem corrida (D-27).
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci04a-opportunities:' || p_viewer::text, 0));
  v_now := pg_catalog.clock_timestamp();

  -- Interessado: estado derivado ACTIVE (5409), adulto, autorização WISHLIST_MATCHING vigente. Nada é gravado
  -- antes de tudo isto passar.
  v_status := public.network_status_for(p_viewer);
  if v_status ->> 'status' is distinct from 'ACTIVE' then
    return jsonb_build_object('status', coalesce(v_status ->> 'status', 'NOT_PARTICIPANT'));
  end if;
  -- ACTIVE derivado (acima) + adulto = membro de network_eligible_participants() (equivalência provada em M.10),
  -- sem calcular o conjunto inteiro duas vezes.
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

  -- Só uma carta da própria Lista de desejos; de outra pessoa ou inexistente: mesma resposta.
  select * into v_entry from public.card_wishlist_entry w where w.id = p_entry_id and w.user_id = p_viewer;
  if not found then
    return jsonb_build_object('status', 'ENTRY_NOT_FOUND');
  end if;

  if p_mode = 'QUERY' then
    if p_conditions is null or cardinality(p_conditions) = 0 then
      v_conds := array(select c.code from public.card_condition c order by c.condition_order);
    else
      if exists (select 1 from unnest(p_conditions) x(code)
                  where x.code is null or not exists (select 1 from public.card_condition c where c.code = x.code)) then
        raise exception 'INVALID_CONDITION' using errcode = '22023';
      end if;
      v_conds := array(select c.code from public.card_condition c where c.code = any (p_conditions) order by c.condition_order);
    end if;

    -- D-27: janelas móveis; recusa não grava nada.
    select count(*) filter (where q.queried_at > v_now - interval '60 seconds'),
           count(*),
           min(q.queried_at) filter (where q.queried_at > v_now - interval '60 seconds')
      into v_n60, v_n24, v_old
      from public.network_opportunity_query q
     where q.viewer_id = p_viewer and q.queried_at > v_now - interval '24 hours';
    if v_n60 >= c_minute then
      return jsonb_build_object('status', 'RATE_LIMITED', 'retry_after_seconds',
        greatest(1, ceil(extract(epoch from (v_old + interval '60 seconds' - v_now)))::integer));
    end if;
    if v_n24 >= c_day then
      select min(q.queried_at) into v_old from public.network_opportunity_query q
       where q.viewer_id = p_viewer and q.queried_at > v_now - interval '24 hours';
      return jsonb_build_object('status', 'DAILY_LIMIT', 'retry_after_seconds',
        greatest(1, ceil(extract(epoch from (v_old + interval '24 hours' - v_now)))::integer));
    end if;

    -- Aceita: limpeza das consultas expiradas do próprio interessado e registro desta consulta.
    delete from public.network_opportunity_query q
     where q.viewer_id = p_viewer and q.queried_at <= v_now - interval '24 hours';
    insert into public.network_opportunity_query (viewer_id, card_variant_id, queried_at)
    values (p_viewer, v_entry.card_variant_id, v_now);
    insert into public.network_opportunity_view as v (viewer_id, card_variant_id, conditions, last_refs, updated_at)
    values (p_viewer, v_entry.card_variant_id, v_conds, '{}', v_now)
    on conflict on constraint pk_network_opportunity_view
    do update set conditions = excluded.conditions, updated_at = excluded.updated_at;
  else
    -- Reposição: filtro guardado da última consulta efetiva; sem consulta, nada a repor.
    select * into v_view from public.network_opportunity_view v
     where v.viewer_id = p_viewer and v.card_variant_id = v_entry.card_variant_id;
    if not found then
      return jsonb_build_object('status', 'OK', 'replacements', '[]'::jsonb, 'more_later', false);
    end if;
    v_conds := v_view.conditions;
  end if;

  -- Saldo de identidades da variante na janela de 24 h.
  select count(*) into v_used
    from public.network_opportunity_reveal x
   where x.viewer_id = p_viewer and x.card_variant_id = v_entry.card_variant_id
     and x.last_revealed_at > v_now - interval '24 hours';

  for r in
    with e as materialized (
      select * from public.network_eligible_participants()
    ),
    me as (
      select * from e where e.user_id = p_viewer
    ),
    copies as (
      select i.owner_user_id as owner_id, cc.condition_order, cc.code as condition_code,
             lg.code as language_code, lg.language_order
        from public.physical_card pc
        join public.trade_availability ta on ta.physical_card_id = pc.id and ta.state = 'AVAILABLE'
        join public.inventory i on i.id = ta.inventory_id and i.id = pc.inventory_id
        join public.card_condition cc on cc.code = pc.condition_code
        join public.language lg on lg.id = pc.language_id
       where pc.card_variant_id = v_entry.card_variant_id
         and (v_entry.language_id is null or pc.language_id = v_entry.language_id)
         and pc.condition_code = any (v_conds)
         and i.owner_user_id <> p_viewer
    ),
    best as (
      select distinct on (cp.owner_id) cp.owner_id, cp.condition_order, cp.condition_code, cp.language_code
        from copies cp
       order by cp.owner_id, cp.condition_order, cp.language_order
    ),
    cand as (
      select b.owner_id, b.condition_order, b.condition_code, b.language_code,
             o.nickname, o.municipality_code, o.federative_unit_code, o.immediate_region_code,
             least(public.network_reach_rank(me.reach_effective), public.network_reach_rank(o.reach_effective)) as pair_rank,
             me.municipality_code as my_municipality
        from best b
        join e o on o.user_id = b.owner_id
        cross join me
       where not exists (select 1 from public.network_opportunity_hidden h
                          where h.viewer_id = p_viewer and h.card_variant_id = v_entry.card_variant_id
                            and h.owner_id = b.owner_id)
         and not public.network_opportunity_blocked(p_viewer, b.owner_id)
         and public.network_pair_in_reach(
               me.reach_effective, me.neighborhood_capable, o.reach_effective, o.neighborhood_capable,
               o.neighborhood_key = me.neighborhood_key,
               o.municipality_code = me.municipality_code,
               o.immediate_region_code = me.immediate_region_code,
               o.federative_unit_code = me.federative_unit_code)
    ),
    n_mun as (select e.municipality_code as code, count(*) as n from e group by e.municipality_code),
    n_reg as (select e.immediate_region_code as code, count(*) as n from e group by e.immediate_region_code),
    n_uf  as (select e.federative_unit_code as code, count(*) as n from e group by e.federative_unit_code),
    n_br  as (select count(*) as n from e),
    leveled as (
      select c.*,
             case
               when coalesce(nm.n, 0) >= c_k then 1
               when greatest(c.pair_rank, 1) >= 2 and coalesce(nr.n, 0) >= c_k then 2
               when greatest(c.pair_rank, 1) >= 3 and coalesce(nu.n, 0) >= c_k then 3
               when greatest(c.pair_rank, 1) >= 4 and nb.n >= c_k then 4
             end as display_level
        from cand c
        left join n_mun nm on nm.code = c.municipality_code
        left join n_reg nr on nr.code = c.immediate_region_code
        left join n_uf nu on nu.code = c.federative_unit_code
        cross join n_br nb
    ),
    shown as (
      select lv.*,
             case when lv.display_level = 1 then
               public.network_distance_band(public.network_distance_classify(
                 lv.my_municipality, pm.latitude, pm.longitude, pm.area_km2,
                 lv.municipality_code, po.latitude, po.longitude, po.area_km2))
             end as band,
             gm.name as municipality_name, gm.immediate_region_name, fu.acronym as uf_acronym
        from leveled lv
        left join public.geo_br_municipality_point pm on pm.municipality_code = lv.my_municipality
        left join public.geo_br_municipality_point po on po.municipality_code = lv.municipality_code
        join public.geo_br_municipality gm on gm.code = lv.municipality_code
        join public.geo_br_federative_unit fu on fu.code = lv.federative_unit_code
    )
    select z.*
      from (select s.*,
                   case when s.display_level = 1 then public.network_band_rank(s.band)
                        when s.display_level is null then 20
                        else 10 + s.display_level end as proximity_rank,
                   pg_catalog.md5(p_viewer::text || ':' || s.owner_id::text || ':' || v_entry.card_variant_id::text) as tie
              from shown s) z
     order by z.proximity_rank, z.condition_order, z.tie
  loop
    exit when cardinality(v_refs) >= c_slots;

    v_ref := null;
    v_inwin := false;
    select x.ref, x.last_revealed_at > v_now - interval '24 hours' into v_ref, v_inwin
      from public.network_opportunity_reveal x
     where x.viewer_id = p_viewer and x.card_variant_id = v_entry.card_variant_id and x.owner_id = r.owner_id;
    if not coalesce(v_inwin, false) then
      if v_used >= c_ident then
        v_more := true;   -- sem saldo: nenhuma identidade nova; a vaga fica vazia
        continue;
      end if;
      v_used := v_used + 1;
    end if;

    insert into public.network_opportunity_reveal as x (viewer_id, card_variant_id, owner_id, first_revealed_at, last_revealed_at)
    values (p_viewer, v_entry.card_variant_id, r.owner_id, v_now, v_now)
    on conflict on constraint pk_network_opportunity_reveal
    do update set last_revealed_at = excluded.last_revealed_at
    returning x.ref into v_ref;

    v_refs := v_refs || v_ref;
    v_sel := v_sel || jsonb_build_array(jsonb_build_object(
      'ref', v_ref,
      'nickname', r.nickname,
      'language', r.language_code,
      'best_condition', r.condition_code,
      'proximity_band', r.band,
      'area', case r.display_level
                when 1 then jsonb_build_object('level', 'MUNICIPALITY', 'municipality', r.municipality_name, 'uf', r.uf_acronym)
                when 2 then jsonb_build_object('level', 'IMMEDIATE_REGION', 'region', r.immediate_region_name, 'uf', r.uf_acronym)
                when 3 then jsonb_build_object('level', 'UF', 'uf', r.uf_acronym)
                when 4 then jsonb_build_object('level', 'COUNTRY', 'country', 'BR')
                else jsonb_build_object('level', 'WITHIN_REACH')
              end));
  end loop;

  if p_mode = 'QUERY' then
    update public.network_opportunity_view v
       set last_refs = v_refs, updated_at = v_now
     where v.viewer_id = p_viewer and v.card_variant_id = v_entry.card_variant_id;
    return jsonb_build_object('status', 'OK', 'opportunities', v_sel, 'more_later', v_more);
  end if;

  update public.network_opportunity_view v
     set last_refs = v_refs, updated_at = v_now
   where v.viewer_id = p_viewer and v.card_variant_id = v_entry.card_variant_id;
  return jsonb_build_object(
    'status', 'OK',
    'replacements', coalesce((select jsonb_agg(o.value order by o.ordinality)
                                from jsonb_array_elements(v_sel) with ordinality o
                               where not ((o.value ->> 'ref')::uuid = any (v_view.last_refs))), '[]'::jsonb),
    'more_later', v_more);
end
$fn$;

-- Ocultar (C2): não conta consulta, funciona com limites esgotados; a reposição usa o filtro guardado.
create function public.network_opportunity_hide_core(p_viewer uuid, p_entry_id uuid, p_ref uuid)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_entry  public.card_wishlist_entry%rowtype;
  v_owner  uuid;
  v_nick   text;
  v_res    jsonb;
begin
  if p_viewer is null or p_entry_id is null or p_ref is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci04a-opportunities:' || p_viewer::text, 0));

  select * into v_entry from public.card_wishlist_entry w where w.id = p_entry_id and w.user_id = p_viewer;
  if not found then
    return jsonb_build_object('status', 'ENTRY_NOT_FOUND');
  end if;
  select x.owner_id into v_owner from public.network_opportunity_reveal x
   where x.ref = p_ref and x.viewer_id = p_viewer and x.card_variant_id = v_entry.card_variant_id;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  select p.nickname into v_nick from public.network_participation p where p.user_id = v_owner;

  insert into public.network_opportunity_hidden (viewer_id, card_variant_id, owner_id, nickname_snapshot)
  values (p_viewer, v_entry.card_variant_id, v_owner, coalesce(v_nick, 'Participante'))
  on conflict on constraint pk_network_opportunity_hidden do nothing;

  -- Reposição: só se o interessado continua apto; senão a ocultação vale e nada é revelado.
  v_res := public.network_opportunity_core(p_viewer, p_entry_id, null, 'REFILL');
  if v_res ->> 'status' = 'OK' then
    return v_res || jsonb_build_object('hidden', true);
  end if;
  return jsonb_build_object('status', 'OK', 'hidden', true, 'replacements', '[]'::jsonb, 'more_later', false);
end
$fn$;

create function public.network_opportunity_unhide_core(p_viewer uuid, p_entry_id uuid, p_ref uuid)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_entry public.card_wishlist_entry%rowtype;
  v_owner uuid;
begin
  if p_viewer is null or p_entry_id is null or p_ref is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci04a-opportunities:' || p_viewer::text, 0));
  select * into v_entry from public.card_wishlist_entry w where w.id = p_entry_id and w.user_id = p_viewer;
  if not found then
    return jsonb_build_object('status', 'ENTRY_NOT_FOUND');
  end if;
  select x.owner_id into v_owner from public.network_opportunity_reveal x
   where x.ref = p_ref and x.viewer_id = p_viewer and x.card_variant_id = v_entry.card_variant_id;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  delete from public.network_opportunity_hidden h
   where h.viewer_id = p_viewer and h.card_variant_id = v_entry.card_variant_id and h.owner_id = v_owner;
  return jsonb_build_object('status', 'OK');
end
$fn$;

-- Ocultados: só ref, apelido guardado e data; nada sobre disponibilidade atual.
create function public.network_opportunity_hidden_core(p_viewer uuid, p_entry_id uuid)
returns jsonb
language plpgsql
stable
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_entry public.card_wishlist_entry%rowtype;
begin
  if p_viewer is null or p_entry_id is null then
    raise exception 'INVALID_CALL' using errcode = '22023';
  end if;
  select * into v_entry from public.card_wishlist_entry w where w.id = p_entry_id and w.user_id = p_viewer;
  if not found then
    return jsonb_build_object('status', 'ENTRY_NOT_FOUND');
  end if;
  return jsonb_build_object('status', 'OK', 'hidden', coalesce((
    select jsonb_agg(jsonb_build_object('ref', x.ref, 'nickname', h.nickname_snapshot, 'hidden_at', h.hidden_at)
                     order by h.hidden_at desc, x.ref)
      from public.network_opportunity_hidden h
      join public.network_opportunity_reveal x
        on x.viewer_id = h.viewer_id and x.card_variant_id = h.card_variant_id and x.owner_id = h.owner_id
     where h.viewer_id = p_viewer and h.card_variant_id = v_entry.card_variant_id), '[]'::jsonb));
end
$fn$;

-- ---------------------------------------------------------------- funções públicas (descoberta fechada = nada)

create function public.get_my_wishlist_opportunities(p_entry_id uuid, p_conditions text[] default null)
returns jsonb
language plpgsql
volatile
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
  return public.network_opportunity_core(v_uid, p_entry_id, p_conditions, 'QUERY');
end
$fn$;

create function public.hide_my_wishlist_opportunity(p_entry_id uuid, p_ref uuid)
returns jsonb
language plpgsql
volatile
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
  return public.network_opportunity_hide_core(v_uid, p_entry_id, p_ref);
end
$fn$;

create function public.unhide_my_wishlist_opportunity(p_entry_id uuid, p_ref uuid)
returns jsonb
language plpgsql
volatile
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
  return public.network_opportunity_unhide_core(v_uid, p_entry_id, p_ref);
end
$fn$;

create function public.list_my_hidden_wishlist_opportunities(p_entry_id uuid)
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
  return public.network_opportunity_hidden_core(v_uid, p_entry_id);
end
$fn$;

-- ---------------------------------------------------------------- privilégios

revoke all on function public.network_reach_rank(text) from public;
revoke all on function public.network_reach_rank(text) from anon;
revoke all on function public.network_reach_rank(text) from authenticated;
revoke all on function public.network_band_rank(text) from public;
revoke all on function public.network_band_rank(text) from anon;
revoke all on function public.network_band_rank(text) from authenticated;
revoke all on function public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean) from public;
revoke all on function public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean) from anon;
revoke all on function public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean) from authenticated;
revoke all on function public.network_opportunity_blocked(uuid, uuid) from public;
revoke all on function public.network_opportunity_blocked(uuid, uuid) from anon;
revoke all on function public.network_opportunity_blocked(uuid, uuid) from authenticated;
revoke all on function public.network_eligible_participants() from public;
revoke all on function public.network_eligible_participants() from anon;
revoke all on function public.network_eligible_participants() from authenticated;
revoke all on function public.network_opportunity_core(uuid, uuid, text[], text) from public;
revoke all on function public.network_opportunity_core(uuid, uuid, text[], text) from anon;
revoke all on function public.network_opportunity_core(uuid, uuid, text[], text) from authenticated;
revoke all on function public.network_opportunity_hide_core(uuid, uuid, uuid) from public;
revoke all on function public.network_opportunity_hide_core(uuid, uuid, uuid) from anon;
revoke all on function public.network_opportunity_hide_core(uuid, uuid, uuid) from authenticated;
revoke all on function public.network_opportunity_unhide_core(uuid, uuid, uuid) from public;
revoke all on function public.network_opportunity_unhide_core(uuid, uuid, uuid) from anon;
revoke all on function public.network_opportunity_unhide_core(uuid, uuid, uuid) from authenticated;
revoke all on function public.network_opportunity_hidden_core(uuid, uuid) from public;
revoke all on function public.network_opportunity_hidden_core(uuid, uuid) from anon;
revoke all on function public.network_opportunity_hidden_core(uuid, uuid) from authenticated;

revoke all on function public.get_my_wishlist_opportunities(uuid, text[]) from public;
revoke all on function public.get_my_wishlist_opportunities(uuid, text[]) from anon;
grant execute on function public.get_my_wishlist_opportunities(uuid, text[]) to authenticated;
revoke all on function public.hide_my_wishlist_opportunity(uuid, uuid) from public;
revoke all on function public.hide_my_wishlist_opportunity(uuid, uuid) from anon;
grant execute on function public.hide_my_wishlist_opportunity(uuid, uuid) to authenticated;
revoke all on function public.unhide_my_wishlist_opportunity(uuid, uuid) from public;
revoke all on function public.unhide_my_wishlist_opportunity(uuid, uuid) from anon;
grant execute on function public.unhide_my_wishlist_opportunity(uuid, uuid) to authenticated;
revoke all on function public.list_my_hidden_wishlist_opportunities(uuid) from public;
revoke all on function public.list_my_hidden_wishlist_opportunities(uuid) from anon;
grant execute on function public.list_my_hidden_wishlist_opportunities(uuid) to authenticated;

commit;
