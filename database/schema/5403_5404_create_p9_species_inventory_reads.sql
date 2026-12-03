/*
================================================================
Projeto.....: Project Mimikyu
Query.......: 5403 - get_my_species_inventory_items(): itens do acervo do titular de uma espécie
              5404 - get_card_variant_species(): espécie principal de uma variante (catálogo)
Versão......: 1.1 (2026-12-02, auditoria P9-2A: ordenação p_sort = a da 5261, SET_NUMBER | RECENT;
              limite de página é POR CHAMADA, não de navegação; 1.0: rodada A)
Status......: EXECUTADA / CANÔNICA. Aplicada no LIVE mimikyu-core em 2026-12-03 (UTC) pelo executor
              por arquivo v1.4, papel postgres, manifesto 45759a5f…bfae89e6 (run-20261203T002628Z):
              PRE PASS, migration exit 0 (transação única), POST PASS. Validação 5900 v1.2 PASS
              funcional (run-20261203T002704Z, sentinela P92OK, verify_p92_5900_result.py PASS). Do
              `begin;` ao `commit;` idêntica à proposta (sha256 792d3c76…; só este bloco difere).
Autor.......: Fabrício Sales / Claude
Contexto....: Pokédex P9-2 (P9-01 "No meu acervo" na ficha da espécie; P9-04 carta → espécie).

Por que existem (lacunas comprovadas na P9-2A):
  - card_primary_species tem RLS com leitura só para administradores (policy catalog_admin_select):
    o titular não consegue relacionar o próprio acervo às espécies sem uma leitura do servidor.
  - 5220/5261 get_my_inventory_items não filtra por espécie (busca por nome não equivale à
    espécie principal e não deve ser usada para isso — D2).
  - get_my_inventory_item_copies, 5204, 5208 e get_catalog_cards_for_species não respondem
    "itens do MEU acervo desta espécie" nem "espécie desta variante".
  Nenhuma função existente é alterada.

Contrato 5403 — get_my_species_inventory_items(p_national_dex_number integer,
                                               p_limit integer default 12,   -- 1..60 POR CHAMADA
                                               p_offset integer default 0,   -- 0..10000
                                               p_sort text default 'SET_NUMBER')  -- SET_NUMBER | RECENT
  → card_variant_id, language_code, language_name, card_name, collector_number, collector_total,
    card_set_code, card_set_name, is_default_variant, variant_label, image_path,
    variant_type_code, rarity_code,
    copies_total, copies_free, copies_allocated, last_added_at,
    items_total, copies_sum, free_sum, allocated_sum
  - Item = Card Variant + idioma (o mesmo grupo do Meu acervo, 5159/5220/5261); exemplar =
    physical_card do Inventory do usuário da sessão.
  - Espécie do item = card_primary_species da carta (a espécie PRINCIPAL, a mesma regra de
    SPECIES_MATCH da 6119/6122/5204). Carta sem espécie resolvida nunca aparece. Nada por nome.
  - Livre = exemplar sem collection_allocation; alocado = com allocation (em qualquer coleção).
    collection_allocation.physical_card_id é UNIQUE → livre + alocado = total, por item e no total.
    Alocado NÃO significa vinculado a uma posição da Pokédex nem espécie conquistada (isso continua
    na 5204/5102). Local físico (storage_container) não entra.
  - Totais (items_total, copies_sum, free_sum, allocated_sum) = toda a espécie no acervo, iguais
    em todas as linhas e independentes da página.
  - Ordem: as duas do Meu acervo, com as mesmas chaves da 5261 (caminho completo):
    SET_NUMBER (padrão; "Set e número": Set mais recente, número, variante, idioma) ou RECENT
    (exemplar mais recente do item primeiro, depois número, variante, idioma). Desempate final
    por variante e idioma → ordem total e determinística.
  - Paginação: p_limit limita a CHAMADA (≤ 60), não a navegação — p_offset avança até o fim.
    Página além do fim → zero linhas (os totais vêm da página anterior; a interface trata).
    Entre chamadas, cadastros novos podem deslocar itens (como no Meu acervo); SET_NUMBER só
    desloca quando entra um item novo da espécie.
  - Apresentação (variant_label, image_path, variant_type_code, rarity_code) = mesmas junções e
    mesma escolha de imagem da 5261, para a interface reutilizar a carta do Meu acervo.
  - Usuário sem Inventory, espécie inexistente ou página além do fim → zero linhas, sem erro.

Contrato 5404 — get_card_variant_species(p_card_variant_id uuid)
  → national_dex_number, species_name   (0 ou 1 linha)
  - Dado de CATÁLOGO (o mesmo mapa que get_catalog_cards_for_species já expõe no sentido
    espécie → cartas): não lê nem revela acervo, coleção ou dono. Variante inexistente ou carta
    sem espécie resolvida → zero linhas (a interface não mostra vínculo).

Erros: 28000 sem identidade; 22023 INVALID_SPECIES / INVALID_PAGE / INVALID_SORT / INVALID_INPUT.
Segurança: SECURITY DEFINER, STABLE, search_path '', auth.uid() obrigatório antes de qualquer
tabela; 5403 resolve o Inventory pelo dono = auth.uid() (nenhum parâmetro de usuário); EXECUTE
só authenticated (revogado de PUBLIC e anon). Nenhum acesso direto novo a card_primary_species.
Desempenho: 5403 parte do índice de espécie (idx_card_primary_species_pokemon_species_id) →
variantes (ix_card_variant_card_id) → exemplares do Inventory (ix_physical_card_inventory_variant)
→ allocation (UNIQUE physical_card_id); imagem só nas linhas da página (≤ 60). Medido no LIVE
(2026-12-02, leitura diagnóstica equivalente, #4): 2,7 ms de execução.
Recuperação: ROLLBACK_5403_5404.sql (drop das duas funções; nada mais é tocado).
Como validar: P92_POST_readonly.sql (gate) e 5900 (P92_VALIDATION_MANIFEST.txt).
================================================================
*/

begin;

-- Pré-checagem: funções ausentes; dependências com a forma que as regras pressupõem.
do $pre$
begin
  if to_regprocedure('public.get_my_species_inventory_items(integer, integer, integer, text)') is not null
     or to_regprocedure('public.get_card_variant_species(uuid)') is not null then
    raise exception 'PRECHECK P9-2: função já existe';
  end if;
  if not exists (select 1 from pg_catalog.pg_constraint
                 where conrelid = 'public.card_primary_species'::regclass and contype = 'p'
                   and pg_catalog.pg_get_constraintdef(oid) = 'PRIMARY KEY (card_id)') then
    raise exception 'PRECHECK P9-2: card_primary_species sem PK (card_id) — uma espécie por carta não está garantida';
  end if;
  if not exists (select 1 from pg_catalog.pg_constraint
                 where conrelid = 'public.collection_allocation'::regclass and contype = 'u'
                   and pg_catalog.pg_get_constraintdef(oid) = 'UNIQUE (physical_card_id)') then
    raise exception 'PRECHECK P9-2: collection_allocation sem UNIQUE (physical_card_id) — livre + alocado = total não está garantido';
  end if;
end
$pre$;

create function public.get_my_species_inventory_items(
  p_national_dex_number integer,
  p_limit               integer default 12,
  p_offset              integer default 0,
  p_sort                text    default 'SET_NUMBER'
)
returns table (
  card_variant_id    uuid,
  language_code      text,
  language_name      text,
  card_name          text,
  collector_number   text,
  collector_total    integer,
  card_set_code      text,
  card_set_name      text,
  is_default_variant boolean,
  variant_label      text,
  image_path         text,
  variant_type_code  text,
  rarity_code        text,
  copies_total       integer,
  copies_free        integer,
  copies_allocated   integer,
  last_added_at      timestamptz,
  items_total        bigint,
  copies_sum         bigint,
  free_sum           bigint,
  allocated_sum      bigint
)
language plpgsql
security definer
stable
set search_path = ''
as $fn$
declare
  v_user      uuid := auth.uid();
  v_inventory uuid;
  v_species   uuid;
  v_sort      text := upper(coalesce(nullif(btrim(p_sort), ''), 'SET_NUMBER'));
begin
  if v_user is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if p_national_dex_number is null or p_national_dex_number not between 1 and 10000 then
    raise exception 'INVALID_SPECIES' using errcode = '22023';
  end if;
  if p_limit is null or p_limit not between 1 and 60
     or p_offset is null or p_offset not between 0 and 10000 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if v_sort not in ('SET_NUMBER', 'RECENT') then
    raise exception 'INVALID_SORT' using errcode = '22023';
  end if;

  select i.id into v_inventory
  from public.inventory i
  where i.owner_user_id = v_user;
  if v_inventory is null then
    return;  -- usuário sem Inventory: nada no acervo, sem erro
  end if;

  select s.id into v_species
  from public.pokemon_species s
  where s.national_dex_number = p_national_dex_number;
  if v_species is null then
    return;  -- espécie inexistente: zero linhas
  end if;

  return query
  with grouped as (
    select pc.card_variant_id as variant_id,
           pc.language_id,
           count(*)::integer                                  as n,
           (count(*) filter (where ca.id is null))::integer     as free_n,
           (count(*) filter (where ca.id is not null))::integer as alloc_n,
           max(pc.created_at)                                 as last_added
    from public.card_primary_species cps
    join public.card_variant cv          on cv.card_id = cps.card_id
    join public.physical_card pc         on pc.inventory_id = v_inventory and pc.card_variant_id = cv.id
    left join public.collection_allocation ca on ca.physical_card_id = pc.id
    where cps.pokemon_species_id = v_species
    group by pc.card_variant_id, pc.language_id
  ),
  ordered as (
    select g.variant_id, g.language_id, g.n, g.free_n, g.alloc_n, g.last_added,
           count(*) over ()     as items_n,
           sum(g.n) over ()     as copies_n,
           sum(g.free_n) over ()  as free_t,
           sum(g.alloc_n) over () as alloc_t,
           row_number() over (order by
             case when v_sort = 'RECENT' then g.last_added end desc nulls last,
             case when v_sort = 'SET_NUMBER' then cs.release_date end desc nulls last,
             case when v_sort = 'SET_NUMBER' then cs.release_order end desc nulls last,
             case when v_sort = 'SET_NUMBER' then cs.code end asc,
             c.collector_order asc, cv.variant_order asc, l.language_order asc,
             g.variant_id asc, g.language_id asc) as ord
    from grouped g
    join public.card_variant cv on cv.id = g.variant_id
    join public.card c          on c.id = cv.card_id
    join public.card_set cs     on cs.id = c.card_set_id
    join public.language l      on l.id = g.language_id
  )
  select o.variant_id,
         l.code::text,
         l.name::text,
         c.name::text,
         c.collector_number::text,
         c.collector_total,
         cs.code::text,
         cs.name::text,
         cv.is_default,
         nullif(concat_ws(' · ', vt.name, pp.name, ec.name), '')::text,
         img.storage_path::text,
         vt.code::text,
         r.code::text,
         o.n,
         o.free_n,
         o.alloc_n,
         o.last_added,
         o.items_n,
         o.copies_n::bigint,
         o.free_t::bigint,
         o.alloc_t::bigint
  from ordered o
  join public.card_variant cv on cv.id = o.variant_id
  join public.card c          on c.id = cv.card_id
  join public.card_set cs     on cs.id = c.card_set_id
  join public.language l      on l.id = o.language_id
  left join public.card_variant_type vt            on vt.id = cv.variant_type_id
  left join public.rarity r                        on r.id = c.rarity_id
  left join public.card_printing_profile pp        on pp.id = cv.printing_profile_id
  left join public.card_edition_context_profile ec on ec.id = cv.edition_context_profile_id
  left join lateral (
    select ca.storage_path
    from public.card_asset ca
    join public.card_asset_type cat on cat.id = ca.asset_type_id and cat.code = 'CARD_FRONT'
    join public.language al on al.id = ca.language_id
    where ca.card_id = c.id
      and ca.is_primary
      and ca.is_active
      and ca.storage_path is not null
    order by (ca.language_id = o.language_id) desc,
             (al.code = 'pt-BR') desc,
             (al.code = 'en') desc,
             al.language_order asc
    limit 1
  ) img on true
  where o.ord > p_offset and o.ord <= p_offset + p_limit
  order by o.ord;
end;
$fn$;

comment on function public.get_my_species_inventory_items(integer, integer, integer, text) is
  'Pokédex P9-2 (5403): itens (Card Variant + idioma) do acervo do usuário da sessão cuja carta tem a espécie principal (card_primary_species) do número nacional informado, paginados (≤ 60 por chamada; ordem SET_NUMBER ou RECENT, as da 5261), com exemplares totais/livres/alocados por item e totais da espécie. Livre = sem collection_allocation; alocado ≠ vinculado à Pokédex. Exige auth.uid(); dono resolvido no servidor.';

create function public.get_card_variant_species(
  p_card_variant_id uuid
)
returns table (
  national_dex_number integer,
  species_name        text
)
language plpgsql
security definer
stable
set search_path = ''
as $fn$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if p_card_variant_id is null then
    raise exception 'INVALID_INPUT' using errcode = '22023';
  end if;

  return query
  select s.national_dex_number, s.canonical_name::text
  from public.card_variant cv
  join public.card_primary_species cps on cps.card_id = cv.card_id
  join public.pokemon_species s         on s.id = cps.pokemon_species_id
  where cv.id = p_card_variant_id;
end;
$fn$;

comment on function public.get_card_variant_species(uuid) is
  'Pokédex P9-2 (5404): espécie principal (card_primary_species) da carta de uma variante — dado de catálogo, sem acervo nem dono. Zero linhas quando a carta não tem espécie resolvida. Exige auth.uid().';

revoke all on function public.get_my_species_inventory_items(integer, integer, integer, text) from public;
revoke all on function public.get_my_species_inventory_items(integer, integer, integer, text) from anon;
grant execute on function public.get_my_species_inventory_items(integer, integer, integer, text) to authenticated;

revoke all on function public.get_card_variant_species(uuid) from public;
revoke all on function public.get_card_variant_species(uuid) from anon;
grant execute on function public.get_card_variant_species(uuid) to authenticated;

-- Pós-checagem na mesma transação.
do $post$
begin
  if not (select p.prosecdef and p.proconfig = array['search_path=""'] from pg_catalog.pg_proc p
          where p.oid = to_regprocedure('public.get_my_species_inventory_items(integer, integer, integer, text)'))
     or not (select p.prosecdef and p.proconfig = array['search_path=""'] from pg_catalog.pg_proc p
             where p.oid = to_regprocedure('public.get_card_variant_species(uuid)')) then
    raise exception 'POSTCHECK P9-2: SECURITY DEFINER/search_path';
  end if;
  if pg_catalog.has_function_privilege('anon', 'public.get_my_species_inventory_items(integer, integer, integer, text)', 'EXECUTE')
     or pg_catalog.has_function_privilege('anon', 'public.get_card_variant_species(uuid)', 'EXECUTE')
     or not pg_catalog.has_function_privilege('authenticated', 'public.get_my_species_inventory_items(integer, integer, integer, text)', 'EXECUTE')
     or not pg_catalog.has_function_privilege('authenticated', 'public.get_card_variant_species(uuid)', 'EXECUTE') then
    raise exception 'POSTCHECK P9-2: EXECUTE';
  end if;
end
$post$;

notify pgrst, 'reload schema';

commit;
