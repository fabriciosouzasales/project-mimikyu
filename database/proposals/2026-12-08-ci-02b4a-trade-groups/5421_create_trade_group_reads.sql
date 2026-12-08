/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5421 - CI-02B-4a: leitura paginada dos exemplares classificados (Disponíveis para troca e Cartas
              protegidas), com filtros, agrupamento por carta + variante + idioma e totais coerentes
Versão......: 1.1 (2026-12-08, CI-02B-4a AUDIT-FIX: lista de exemplares montada só para os grupos da página; 1.0: rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Executar só pelo executor STD-005 (CI02B4A_MANIFEST.txt), com
              autorização expressa: PRE (gate) → 5421 → POST (gate).
Autor.......: Fabrício Sales / Claude
Contrato....: docs/domain-modeling/connections/ci-01-collector-profile-contract.md §20 (CI-02B); 5419 (CI-02A).
Objetivo....: servir as páginas "Disponíveis para troca" e "Cartas protegidas" sem carregar o acervo inteiro no
              navegador: o banco filtra, agrupa, conta e pagina (mesmo modelo da Lista de desejos, 5346/5347/5350).
Princípio...: SOMENTE LEITURA. A classificação (AVAILABLE | NOT_NEGOTIABLE) é lida da tabela canônica da 5419
              (trade_availability) e nunca recalculada; nenhuma regra de elegibilidade é repetida aqui (quem pode
              ser disponibilizado continua sendo decidido só pela 5419: set_my_trade_classification e
              get_my_trade_states). Identificação com as mesmas regras da 5420 (rótulo da variante, imagem) e
              raridade canônica do catálogo (card.rarity_id → rarity). Cada grupo lista os seus exemplares
              físicos (ids), para as ações individuais continuarem agindo sobre um exemplar real.
Funções.....:
  1. get_my_trade_groups(p_state, p_search, p_card_set_id, p_language, p_rarity, p_conditions, p_limit, p_offset)
     p_state       'AVAILABLE' | 'NOT_NEGOTIABLE' (obrigatório)
     p_search      nome ou número (até 100 caracteres) — mesma regra do painel CI-02B-2 (lib/troca groupMatches):
                   nome sem acento/caixa por trecho; número completo com ou sem "#", zeros e total ("SWSH095",
                   "#swsh095/307", "58/102", "058"); número com letras também por início ("swsh09"); Set por
                   início do código ou trecho do nome (só sem "/").
     p_card_set_id Card Set (identidade canônica; o código só é único por expansão)
     p_language    código do idioma do exemplar ('pt-BR', 'en', …)
     p_rarity      código canônico da raridade (rarity.code; caixa indiferente)
     p_conditions  códigos de condição (card_condition.code); nulo ou vazio = todas. Filtra POR EXEMPLAR antes
                   de agrupar: um grupo com NM e DMG mostra só os exemplares que atendem.
     p_limit/p_offset  1..100 / 0..100000 (página de grupos)
     → uma linha por grupo (variante + idioma) da página, na ordem estável: Set mais recente primeiro (data de
       lançamento, ordem, código, id), número na ordem editorial, variante padrão primeiro, ordem da variante,
       idioma; desempate final pela chave do grupo (única) — mesma página, mesma resposta.
       card_variant_id, language_code, card_id, card_name, collector_number, collector_total, card_set_id,
       card_set_code, card_set_name, rarity_code, rarity_name, variant_label, is_default_variant,
       image_path_pt, image_path_en,
       copy_count       exemplares do grupo que atendem aos filtros (os listados em copies)
       state_copy_count exemplares do grupo neste estado, sem o filtro de condição
       copies           [{physical_card_id, condition_code, classified_at}] (condição canônica, data, id)
       total_groups, total_copies, total_cards, total_sets — do conjunto FILTRADO inteiro (não da página)
     Card Set, idioma ou raridade inexistentes = 0 linhas (a URL pode ficar velha; nunca erro).
  2. get_my_trade_group_facets(p_state) → jsonb do estado inteiro (sem filtros): copies, groups, cards, sets e as
     opções presentes com contagem de exemplares — card_sets [{id, code, name, copies}] (mais recente primeiro),
     languages [{code, copies}], rarities [{code, name, copies}] (ordem do catálogo), conditions [{code, copies}]
     (ordem canônica). Indicadores das páginas e opções dos filtros.
Privacidade.: SECURITY DEFINER, search_path vazio, estáveis, auth.uid() obrigatório; só o inventário do próprio
              titular (trade_availability.inventory_id e physical_card.inventory_id). Não lê localização,
              coleção, fichário, preço, Rede nem dados de outro colecionador. EXECUTE só para authenticated.
              Menores: a leitura não depende da idade (a proteção privada continua acessível, D3); disponibilizar
              continua exigindo adulto na 5419.
Desempenho..: por chamada, só as linhas do titular no estado pedido (ix_trade_availability_inventory_state:
              inventory_id, state, physical_card_id) e junções por chave primária; imagens só das cartas da página.
              Custo proporcional aos exemplares classificados do próprio titular, nunca ao banco inteiro.
Erros.......: 28000 NOT_AUTHENTICATED; 22023 INVALID_STATE | INVALID_PAGE | INVALID_SEARCH (> 100) |
              INVALID_CONDITION (código desconhecido, nulo, não unidimensional ou mais de 12).
Não altera..: nenhuma tabela, dado, índice ou função existente (5419 e 5420 intactas: conferido pelo PRE/POST).
Reverter....: ROLLBACK_5421.sql (remove só as duas funções).
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public' and p.proname in ('get_my_trade_groups', 'get_my_trade_group_facets')) then
    raise exception 'PRECHECK 5421: funções já existem';
  end if;
  if to_regclass('public.trade_availability') is null
     or to_regprocedure('public.get_my_trade_classified(text, uuid, integer)') is null
     or to_regprocedure('public.get_my_trade_copy_details(uuid[])') is null then
    raise exception 'PRECHECK 5421: 5419 ou 5420 ausente';
  end if;
  if to_regclass('public.ix_trade_availability_inventory_state') is null then
    raise exception 'PRECHECK 5421: índice ix_trade_availability_inventory_state ausente';
  end if;
  if to_regprocedure('extensions.unaccent(text)') is null then
    raise exception 'PRECHECK 5421: extensions.unaccent ausente (2094)';
  end if;
  if (select string_agg(c.code || ':' || c.condition_order, ',' order by c.condition_order) from public.card_condition c)
     is distinct from 'M:1,NM:2,LP:3,MP:4,HP:5,DMG:6' then
    raise exception 'PRECHECK 5421: escala card_condition diverge (C-105)';
  end if;
end
$pre$;

create function public.get_my_trade_groups(
  p_state       text,
  p_search      text    default null,
  p_card_set_id uuid    default null,
  p_language    text    default null,
  p_rarity      text    default null,
  p_conditions  text[]  default null,
  p_limit       integer default 60,
  p_offset      integer default 0
)
returns table (
  card_variant_id    uuid,
  language_code      text,
  card_id            uuid,
  card_name          text,
  collector_number   text,
  collector_total    integer,
  card_set_id        uuid,
  card_set_code      text,
  card_set_name      text,
  rarity_code        text,
  rarity_name        text,
  variant_label      text,
  is_default_variant boolean,
  image_path_pt      text,
  image_path_en      text,
  copy_count         integer,
  state_copy_count   integer,
  copies             jsonb,
  total_groups       bigint,
  total_copies       bigint,
  total_cards        bigint,
  total_sets         bigint
)
language plpgsql
security definer
stable
set search_path = ''
as $fn$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_inv     uuid;
  v_q       text := btrim(coalesce(p_search, ''));
  v_slash   integer;
  v_num     text;
  v_num_n   text;
  v_tot     text;
  v_like_nm text;
  v_like_nb text;
  v_like_cd text;
  v_lang    text := nullif(btrim(coalesce(p_language, '')), '');
  v_rar     text := nullif(upper(btrim(coalesce(p_rarity, ''))), '');
  v_conds   text[];
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_state is null or p_state not in ('AVAILABLE', 'NOT_NEGOTIABLE') then
    raise exception 'INVALID_STATE' using errcode = '22023';
  end if;
  if p_limit is null or p_limit not between 1 and 100 or p_offset is null or p_offset not between 0 and 100000 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if length(v_q) > 100 then
    raise exception 'INVALID_SEARCH' using errcode = '22023';
  end if;
  if p_conditions is not null and cardinality(p_conditions) > 0 then
    if array_ndims(p_conditions) <> 1 or cardinality(p_conditions) > 12 then
      raise exception 'INVALID_CONDITION' using errcode = '22023';
    end if;
    if array_position(p_conditions, null) is not null
       or exists (select 1 from unnest(p_conditions) x(code)
                   where not exists (select 1 from public.card_condition cc where cc.code = upper(btrim(x.code)))) then
      raise exception 'INVALID_CONDITION' using errcode = '22023';
    end if;
    select array_agg(distinct upper(btrim(x.code))) into v_conds from unnest(p_conditions) x(code);
  end if;

  -- Busca: a mesma regra do painel CI-02B-2 (lib/troca/trade.ts, groupMatches).
  v_q := nullif(btrim(regexp_replace(v_q, '^#+', '')), '');
  if v_q is not null then
    v_slash := strpos(v_q, '/');
    if v_slash > 0 then
      v_num := btrim(regexp_replace(btrim(substr(v_q, 1, v_slash - 1)), '^#+', ''));
      v_tot := btrim(regexp_replace(btrim(split_part(substr(v_q, v_slash + 1), '/', 1)), '^#+', ''));
    else
      v_num := v_q;
    end if;
    v_num_n := regexp_replace(upper(v_num), '^0+(?=[0-9])', '');
    v_like_nm := '%' || replace(replace(replace(lower(extensions.unaccent(v_q)), '\', '\\'), '%', '\%'), '_', '\_') || '%';
    v_like_nb := replace(replace(replace(upper(v_num), '\', '\\'), '%', '\%'), '_', '\_') || '%';
    v_like_cd := replace(replace(replace(lower(v_q), '\', '\\'), '%', '\%'), '_', '\_') || '%';
  end if;

  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;

  return query
  with mine as (
    -- Exemplares do titular no estado pedido: a classificação canônica da 5419, lida, nunca recalculada.
    select t.physical_card_id as copy_id, t.classified_at as cls_at, pc.card_variant_id as variant_id,
           pc.language_id as lang_id, pc.condition_code as cond
      from public.trade_availability t
      join public.physical_card pc on pc.id = t.physical_card_id and pc.inventory_id = v_inv
     where t.inventory_id = v_inv and t.state = p_state
  ), grp as (
    -- Atributos de grupo (variante + idioma) e filtros que valem para o grupo inteiro.
    select k.variant_id, k.lang_id, k.n_state, lg.code::text as lang_code,
           c.id as c_id, c.name::text as c_name, c.collector_number::text as c_num, c.collector_total as c_tot,
           c.collector_order as c_order, cs.id as s_id, cs.code::text as s_code, cs.name::text as s_name,
           cs.release_date as s_date, cs.release_order as s_order, r.code::text as r_code, r.name::text as r_name,
           nullif(concat_ws(' · ', vt.name, pp.name, ec.name), '')::text as v_label, cv.is_default as v_default,
           cv.variant_order as v_order
      from (select m.variant_id, m.lang_id, count(*)::integer as n_state from mine m group by m.variant_id, m.lang_id) k
      join public.card_variant cv on cv.id = k.variant_id
      join public.card c on c.id = cv.card_id
      join public.card_set cs on cs.id = c.card_set_id
      join public.rarity r on r.id = c.rarity_id
      join public.language lg on lg.id = k.lang_id
      left join public.card_variant_type vt on vt.id = cv.variant_type_id
      left join public.card_printing_profile pp on pp.id = cv.printing_profile_id
      left join public.card_edition_context_profile ec on ec.id = cv.edition_context_profile_id
     where (p_card_set_id is null or cs.id = p_card_set_id)
       and (v_lang is null or lg.code = v_lang)
       and (v_rar is null or r.code = v_rar)
       and (v_q is null
            or lower(extensions.unaccent(c.name)) like v_like_nm escape '\'
            or (v_num <> ''
                and (regexp_replace(upper(c.collector_number), '^0+(?=[0-9])', '') = v_num_n
                     or (v_slash = 0 and v_num ~ '[A-Za-z]' and c.collector_number ~ '[0-9]'
                         and regexp_replace(upper(c.collector_number), '^0+(?=[0-9])', '') like v_like_nb escape '\'))
                and (v_tot is null or v_tot = ''
                     or (c.collector_total is not null
                         and regexp_replace(upper(v_tot), '^0+(?=[0-9])', '') = c.collector_total::text)))
            or (v_slash = 0
                and (lower(cs.code) like v_like_cd escape '\' or lower(extensions.unaccent(cs.name)) like v_like_nm escape '\')))
  ), cp as (
    -- Condição: filtro POR EXEMPLAR, antes de agrupar.
    select m.copy_id, m.cls_at, m.cond, m.variant_id, m.lang_id
      from mine m
      join grp g on g.variant_id = m.variant_id and g.lang_id = m.lang_id
     where v_conds is null or m.cond = any (v_conds)
  ), agg as (
    -- Só a contagem por grupo; a lista dos exemplares é montada depois, só para os grupos da página.
    select cp.variant_id, cp.lang_id, count(*)::integer as n
      from cp
     group by cp.variant_id, cp.lang_id
  ), sel as (
    select g.*, a.n
      from agg a
      join grp g on g.variant_id = a.variant_id and g.lang_id = a.lang_id
  ), tot as (
    select count(*)::bigint as t_groups, coalesce(sum(s.n), 0)::bigint as t_copies,
           count(distinct s.c_id)::bigint as t_cards, count(distinct s.s_id)::bigint as t_sets
      from sel s
  ), page as (
    select s.*,
           row_number() over (order by s.s_date desc nulls last, s.s_order desc, s.s_code, s.s_id, s.c_order, s.c_id,
                                       s.v_default desc, s.v_order, s.variant_id, s.lang_code, s.lang_id) as pos
      from sel s
     order by pos
     limit p_limit offset p_offset
  ), front as (
    select ca.card_id as f_card,
           max(ca.storage_path) filter (where l.code = 'pt-BR') as path_pt,
           max(ca.storage_path) filter (where l.code = 'en') as path_en
      from public.card_asset ca
      join public.card_asset_type cat on cat.id = ca.asset_type_id
      join public.language l on l.id = ca.language_id
     where cat.code = 'CARD_FRONT' and ca.is_primary and ca.is_active
       and ca.card_id in (select p.c_id from page p)
     group by ca.card_id
  )
  select p.variant_id, p.lang_code, p.c_id, p.c_name, p.c_num, p.c_tot, p.s_id, p.s_code, p.s_name, p.r_code, p.r_name,
         p.v_label, p.v_default, f.path_pt::text, f.path_en::text, p.n, p.n_state, l.list,
         t.t_groups, t.t_copies, t.t_cards, t.t_sets
    from page p
   cross join tot t
    left join front f on f.f_card = p.c_id
   cross join lateral (
     -- Exemplares físicos do grupo que atendem aos filtros (os mesmos contados em agg), na ordem canônica da condição.
     select jsonb_agg(jsonb_build_object('physical_card_id', x.copy_id, 'condition_code', x.cond, 'classified_at', x.cls_at)
                      order by cc.condition_order, x.cls_at, x.copy_id) as list
       from cp x
       left join public.card_condition cc on cc.code = x.cond
      where x.variant_id = p.variant_id and x.lang_id = p.lang_id
   ) l
   order by p.pos;
end
$fn$;

comment on function public.get_my_trade_groups(text, text, uuid, text, text, text[], integer, integer) is
  'CI-02B-4a (5421): página de grupos (variante + idioma) dos exemplares do próprio titular num estado de troca (AVAILABLE | NOT_NEGOTIABLE), com busca, filtros por Set, idioma, raridade e condição (por exemplar, antes de agrupar), ids dos exemplares físicos e totais do conjunto filtrado. Somente leitura; classificação lida da 5419, nunca recalculada. Exige auth.uid().';

create function public.get_my_trade_group_facets(p_state text)
returns jsonb
language plpgsql
security definer
stable
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_inv uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_state is null or p_state not in ('AVAILABLE', 'NOT_NEGOTIABLE') then
    raise exception 'INVALID_STATE' using errcode = '22023';
  end if;
  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;

  return (
    with mine as (
      select pc.card_variant_id as variant_id, pc.language_id as lang_id, pc.condition_code as cond
        from public.trade_availability t
        join public.physical_card pc on pc.id = t.physical_card_id and pc.inventory_id = v_inv
       where t.inventory_id = v_inv and t.state = p_state
    ), det as (
      select k.n, c.id as c_id, cs.id as s_id, cs.code::text as s_code, cs.name::text as s_name, cs.release_date as s_date,
             cs.release_order as s_order, r.code::text as r_code, r.name::text as r_name, r.display_order as r_order,
             lg.code::text as l_code
        from (select m.variant_id, m.lang_id, count(*)::integer as n from mine m group by m.variant_id, m.lang_id) k
        join public.card_variant cv on cv.id = k.variant_id
        join public.card c on c.id = cv.card_id
        join public.card_set cs on cs.id = c.card_set_id
        join public.rarity r on r.id = c.rarity_id
        join public.language lg on lg.id = k.lang_id
    )
    select jsonb_build_object(
      'copies', coalesce((select sum(d.n) from det d), 0),
      'groups', (select count(*) from det),
      'cards', (select count(distinct d.c_id) from det d),
      'sets', (select count(distinct d.s_id) from det d),
      'card_sets', coalesce((select jsonb_agg(jsonb_build_object('id', x.s_id, 'code', x.s_code, 'name', x.s_name, 'copies', x.n)
                                              order by x.s_date desc nulls last, x.s_order desc, x.s_code, x.s_id)
                               from (select d.s_id, d.s_code, d.s_name, d.s_date, d.s_order, sum(d.n) as n
                                       from det d group by d.s_id, d.s_code, d.s_name, d.s_date, d.s_order) x), '[]'::jsonb),
      'languages', coalesce((select jsonb_agg(jsonb_build_object('code', x.l_code, 'copies', x.n) order by x.l_code)
                               from (select d.l_code, sum(d.n) as n from det d group by d.l_code) x), '[]'::jsonb),
      'rarities', coalesce((select jsonb_agg(jsonb_build_object('code', x.r_code, 'name', x.r_name, 'copies', x.n)
                                             order by x.r_order, x.r_code)
                              from (select d.r_code, d.r_name, d.r_order, sum(d.n) as n
                                      from det d group by d.r_code, d.r_name, d.r_order) x), '[]'::jsonb),
      'conditions', coalesce((select jsonb_agg(jsonb_build_object('code', x.code, 'copies', x.n) order by x.ord, x.code)
                                from (select m.cond as code, cc.condition_order as ord, count(*) as n
                                        from mine m left join public.card_condition cc on cc.code = m.cond
                                       group by m.cond, cc.condition_order) x), '[]'::jsonb)
    )
  );
end
$fn$;

comment on function public.get_my_trade_group_facets(text) is
  'CI-02B-4a (5421): indicadores (exemplares, grupos, cartas, Sets) e opções de filtro presentes (Sets, idiomas, raridades, condições, com contagem de exemplares) dos exemplares do próprio titular num estado de troca. Somente leitura; classificação lida da 5419. Exige auth.uid().';

revoke all on function public.get_my_trade_groups(text, text, uuid, text, text, text[], integer, integer) from public, anon;
grant execute on function public.get_my_trade_groups(text, text, uuid, text, text, text[], integer, integer) to authenticated;
revoke all on function public.get_my_trade_group_facets(text) from public, anon;
grant execute on function public.get_my_trade_group_facets(text) to authenticated;

do $chk$
begin
  if (select count(*) from pg_catalog.pg_proc q
       where q.oid in (to_regprocedure('public.get_my_trade_groups(text, text, uuid, text, text, text[], integer, integer)'),
                       to_regprocedure('public.get_my_trade_group_facets(text)'))
         and q.prosecdef and q.provolatile = 's' and q.proconfig @> array['search_path=""']
         and has_function_privilege('authenticated', q.oid, 'EXECUTE')
         and not has_function_privilege('anon', q.oid, 'EXECUTE')) <> 2 then
    raise exception 'POSTCHECK 5421: funções sem a forma esperada';
  end if;
  if coalesce(public.network_discovery_open(), true) then
    raise exception 'POSTCHECK 5421: descoberta da Rede aberta';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
