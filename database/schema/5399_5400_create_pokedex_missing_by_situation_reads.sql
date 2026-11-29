/*
================================================================
Projeto.....: Project Mimikyu
Query.......: 5399 + 5400 - Leituras da P8-B "O que falta, por situação" (migration única, transacional)
Versão......: 1.1 (2026-11-29, P8-B consolidação final; 1.0: rodada A, duas migrations)
Status......: EXECUTADA / CANÔNICA. Aplicada no LIVE mimikyu-core em 2026-11-29 23:33:35Z (UTC)
              pelo executor por arquivo v1.4, papel postgres, manifesto b46be522…ed2efec
              (run-20261129T233331Z): PRE PASS, migration exit 0 (transação única), POST PASS.
              Validação 5898 v1.3 PASS funcional (run-20261129T234403Z, sentinela P8BOK). Do `begin;`
              ao `commit;` idêntica à proposta (sha256 58130af5…; só este bloco difere).
Cria........: 5399 public.get_my_pokedex_missing_summary(uuid)
              5400 public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)
Natureza....: LEITURAS novas e aditivas (SECURITY DEFINER, STABLE, search_path vazio, EXECUTE só
              authenticated). Não altera 5204, 5211, 5201, 5102 nem qualquer contrato existente.
Atomicidade.: as duas funções entram juntas ou nenhuma (uma transação).
Reversão....: ROLLBACK_5399_5400.sql (DROP só das duas funções novas, conferidas por md5).
Contrato....: README.md do pacote.
================================================================
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if to_regprocedure('public.get_my_pokedex_missing_summary(uuid)') is not null or to_regprocedure('public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)') is not null then
    raise exception 'PRECHECK P8-B: JÁ APLICADA ou ESTADO DIVERGENTE';
  end if;
  if not ((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_positions(uuid, text, text, integer, integer)')) = '79d2cd331031b5c98c64f2c43ecb077f' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_bulk_link_preview(uuid, text)')) = '2bdd2a7513f91f0055c4609ba3113aa4') then
    raise exception 'PRECHECK P8-B: 5204/5211 diferem do canônico — a regra replicada não vale mais';
  end if;
  if not (exists (select 1 from pg_catalog.pg_trigger t where t.tgrelid = to_regclass('public.card_primary_species') and t.tgname = 'trg_010_enforce_card_primary_species_category' and not t.tgisinternal)) then
    raise exception 'PRECHECK P8-B: invariante de categoria da espécie principal ausente';
  end if;
end;
$pre$;

-- 5399 ---------------------------------------------------------------------------------------
create function public.get_my_pokedex_missing_summary(
  p_collection_id uuid
)
returns table (
  row_kind            text,
  generation_code     text,
  generation_ordinal  integer,
  scope_total         integer,
  owned_count         integer,
  missing_count       integer,
  available_count     integer,
  elsewhere_count     integer,
  not_found_count     integer,
  held_unlinked_count integer,
  unidentified_copies integer,
  unidentified_cards  integer
)
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict use_column
declare
  v_user      uuid := (select auth.uid());
  v_ref       uuid;
  v_dex       uuid;
  v_scope     text;
  v_inventory uuid;
begin
  if v_user is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  -- Fronteira de autorização antes de qualquer tabela de acervo/catálogo — a mesma da 5211:
  -- coleção Pokédex ATIVA do titular. Alheia, inexistente, arquivada ou não Pokédex → zero linhas.
  select cr.id, cpr.pokedex_id, cpr.scope_kind into v_ref, v_dex, v_scope
  from public.collection c
  join public.collection_reference cr
    on cr.collection_id = c.id and cr.reference_kind = 'POKEDEX'
  join public.collection_pokedex_reference cpr
    on cpr.collection_reference_id = cr.id
  where c.id = p_collection_id
    and c.owner_user_id = v_user
    and c.lifecycle_status = 'ACTIVE'
    and c.mode = 'REFERENCE_BASED'
    and c.completion_policy = 'REFERENCE_POSITION';

  if v_ref is null then
    return;
  end if;

  select i.id into v_inventory
  from public.inventory i
  where i.owner_user_id = v_user;

  return query
  with
  mine as materialized (
    -- Exemplares do acervo do titular, lidos UMA vez (a partir do inventário, nunca do catálogo).
    select pc.id as pc_id, cv.card_id, (cc.code = 'POKEMON') as is_pkmn,
           cps.pokemon_species_id as sp_id, ca.id as alloc_id, ca.collection_id as coll_id,
           (ca.id is not null and exists (select 1 from public.collection_pokedex_position_assignment a2
                                          where a2.collection_allocation_id = ca.id)) as is_linked
    from public.physical_card pc
    join public.card_variant cv  on cv.id = pc.card_variant_id
    join public.card c           on c.id = cv.card_id
    join public.card_category cc on cc.id = c.category_id
    left join public.card_primary_species cps on cps.card_id = c.id
    left join public.collection_allocation ca on ca.physical_card_id = pc.id
    where pc.inventory_id = v_inventory
  ),
  scope as (
    select pp.id as pos_id, s.id as sp_id, g.code::text as gcode, g.ordinal_number::integer as gord
    from public.pokedex_position pp
    join public.pokemon_species s    on s.id = pp.species_id
    join public.pokemon_generation g on g.id = s.generation_id
    where pp.pokedex_id = v_dex
      and (v_scope = 'FULL_REFERENCE'
           or exists (select 1 from public.collection_pokedex_scope_generation sg
                      where sg.collection_reference_id = v_ref and sg.generation_id = s.generation_id))
  ),
  linked as (
    -- Conquista (5102/5103/5204): posição com >= 1 vínculo de carta DESTA coleção.
    select distinct a.pokedex_position_id as pos_id
    from public.collection_allocation ca
    join public.collection_pokedex_position_assignment a on a.collection_allocation_id = ca.id
    where ca.collection_id = p_collection_id
  ),
  inv as (
    -- Mesmas contagens da 5204 (livres; em outras coleções). held_n: cópias da espécie NESTA coleção
    -- sem vínculo — informativo, fora da precedência (não muda a situação, D5).
    select m.sp_id,
           count(*) filter (where m.alloc_id is null) as free_n,
           count(*) filter (where m.alloc_id is not null and m.coll_id <> p_collection_id) as other_n,
           count(*) filter (where m.coll_id = p_collection_id and not m.is_linked) as held_n
    from mine m
    where m.is_pkmn and m.sp_id is not null
    group by m.sp_id
  ),
  classified as (
    select sc.gcode, sc.gord,
           case when l.pos_id is not null then 'OWNED'
                when coalesce(iv.free_n, 0) > 0 then 'AVAILABLE'
                when coalesce(iv.other_n, 0) > 0 then 'ELSEWHERE'
                else 'NOT_FOUND' end as st,
           (l.pos_id is null and coalesce(iv.held_n, 0) > 0) as held
    from scope sc
    left join linked l on l.pos_id = sc.pos_id
    left join inv iv   on iv.sp_id = sc.sp_id
  ),
  unidentified as (
    -- D4: exemplares de cartas Pokémon SEM espécie principal, fora desta coleção. Não entram em
    -- nenhuma situação; contados em exemplares e em cartas distintas. Nada é inferido.
    select count(*)::integer as copies, count(distinct m.card_id)::integer as cards
    from mine m
    where m.is_pkmn and m.sp_id is null and m.coll_id is distinct from p_collection_id
  )
  -- N3: uma linha por geração (row_kind = 'GENERATION') e UMA linha de escopo (row_kind = 'SCOPE',
  -- generation_code nulo) com os totais. As contagens de cartas sem espécie (D4) são globais ao
  -- acervo: só existem na linha SCOPE (nulas nas linhas de geração) e nunca devem ser somadas.
  select case when grouping(k.gcode) = 1 then 'SCOPE' else 'GENERATION' end,
         k.gcode, k.gord,
         count(*)::integer,
         count(*) filter (where k.st = 'OWNED')::integer,
         count(*) filter (where k.st <> 'OWNED')::integer,
         count(*) filter (where k.st = 'AVAILABLE')::integer,
         count(*) filter (where k.st = 'ELSEWHERE')::integer,
         count(*) filter (where k.st = 'NOT_FOUND')::integer,
         count(*) filter (where k.held)::integer,
         case when grouping(k.gcode) = 1 then (select u.copies from unidentified u) end,
         case when grouping(k.gcode) = 1 then (select u.cards from unidentified u) end
  from classified k
  group by grouping sets ((k.gcode, k.gord), ())
  order by grouping(k.gcode), k.gord, k.gcode;
end;
$fn$;

comment on function public.get_my_pokedex_missing_summary(uuid) is
  'Pokédex P8-B (5399): resumo da coleção Pokédex ATIVA do titular — uma linha GENERATION por geração do escopo e uma linha SCOPE (generation_code nulo) com os totais. Faltantes por situação AVAILABLE/ELSEWHERE/NOT_FOUND (precedência da 5204; pronto = regra da 5211); soma = missing_count. held_unlinked_count (D5) fora da soma. unidentified_* (D4) são globais ao acervo e só aparecem na linha SCOPE.';

revoke all on function public.get_my_pokedex_missing_summary(uuid) from public, anon, service_role;
grant execute on function public.get_my_pokedex_missing_summary(uuid) to authenticated;

-- 5400 ---------------------------------------------------------------------------------------
create function public.get_my_pokedex_missing_positions(
  p_collection_id   uuid,
  p_situation       text,
  p_generation_code text    default null,
  p_limit           integer default 60,
  p_offset          integer default 0
)
returns table (
  pokedex_position_id           uuid,
  position_number               integer,
  species_id                    uuid,
  species_name                  text,
  generation_code               text,
  generation_ordinal            integer,
  species_artwork_path          text,
  situation                     text,
  copies_available              integer,
  copies_elsewhere              integer,
  held_unlinked                 boolean,
  elsewhere_collection_names    text[],
  elsewhere_collection_archived boolean[],
  elsewhere_collection_count    integer,
  elsewhere_archived_count      integer,
  total_count                   bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict use_column
declare
  v_user      uuid := (select auth.uid());
  v_ref       uuid;
  v_dex       uuid;
  v_scope     text;
  v_inventory uuid;
  v_situation text := upper(btrim(coalesce(p_situation, '')));
begin
  if v_user is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  -- Só as três situações de pendência (D2). OWNED não é pendência.
  if v_situation not in ('AVAILABLE', 'ELSEWHERE', 'NOT_FOUND') then
    raise exception 'INVALID_SITUATION' using errcode = '22023';
  end if;

  if p_limit is null or p_limit < 1 or p_limit > 500
     or p_offset is null or p_offset < 0 or p_offset > 2000 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;

  -- Fronteira de autorização antes de qualquer tabela de acervo/catálogo — a mesma da 5211:
  -- coleção Pokédex ATIVA do titular. Alheia, inexistente, arquivada ou não Pokédex → zero linhas.
  select cr.id, cpr.pokedex_id, cpr.scope_kind into v_ref, v_dex, v_scope
  from public.collection c
  join public.collection_reference cr
    on cr.collection_id = c.id and cr.reference_kind = 'POKEDEX'
  join public.collection_pokedex_reference cpr
    on cpr.collection_reference_id = cr.id
  where c.id = p_collection_id
    and c.owner_user_id = v_user
    and c.lifecycle_status = 'ACTIVE'
    and c.mode = 'REFERENCE_BASED'
    and c.completion_policy = 'REFERENCE_POSITION';

  if v_ref is null then
    return;
  end if;

  select i.id into v_inventory
  from public.inventory i
  where i.owner_user_id = v_user;

  return query
  with
  mine as materialized (
    -- Exemplares do acervo do titular, lidos UMA vez (a partir do inventário, nunca do catálogo).
    select pc.id as pc_id, cv.card_id, (cc.code = 'POKEMON') as is_pkmn,
           cps.pokemon_species_id as sp_id, ca.id as alloc_id, ca.collection_id as coll_id,
           (ca.id is not null and exists (select 1 from public.collection_pokedex_position_assignment a2
                                          where a2.collection_allocation_id = ca.id)) as is_linked
    from public.physical_card pc
    join public.card_variant cv  on cv.id = pc.card_variant_id
    join public.card c           on c.id = cv.card_id
    join public.card_category cc on cc.id = c.category_id
    left join public.card_primary_species cps on cps.card_id = c.id
    left join public.collection_allocation ca on ca.physical_card_id = pc.id
    where pc.inventory_id = v_inventory
  ),
  scope as (
    select pp.id as pos_id, pp.position_number as pnum, s.id as sp_id, s.canonical_name::text as sp_name,
           g.code::text as gcode, g.ordinal_number::integer as gord
    from public.pokedex_position pp
    join public.pokemon_species s    on s.id = pp.species_id
    join public.pokemon_generation g on g.id = s.generation_id
    where pp.pokedex_id = v_dex
      and (v_scope = 'FULL_REFERENCE'
           or exists (select 1 from public.collection_pokedex_scope_generation sg
                      where sg.collection_reference_id = v_ref and sg.generation_id = s.generation_id))
      and (p_generation_code is null or g.code = p_generation_code)
  ),
  linked as (
    -- Conquista (5102/5103/5204): posição com >= 1 vínculo de carta DESTA coleção.
    select distinct a.pokedex_position_id as pos_id
    from public.collection_allocation ca
    join public.collection_pokedex_position_assignment a on a.collection_allocation_id = ca.id
    where ca.collection_id = p_collection_id
  ),
  inv as (
    -- Mesmas contagens da 5204 (livres; em outras coleções). held_n: cópias da espécie NESTA coleção
    -- sem vínculo — informativo, fora da precedência (não muda a situação, D5).
    select m.sp_id,
           count(*) filter (where m.alloc_id is null) as free_n,
           count(*) filter (where m.alloc_id is not null and m.coll_id <> p_collection_id) as other_n,
           count(*) filter (where m.coll_id = p_collection_id and not m.is_linked) as held_n
    from mine m
    where m.is_pkmn and m.sp_id is not null
    group by m.sp_id
  ),
  classified as (
    select sc.pos_id, sc.pnum, sc.sp_id, sc.sp_name, sc.gcode, sc.gord,
           case when l.pos_id is not null then 'OWNED'
                when coalesce(iv.free_n, 0) > 0 then 'AVAILABLE'
                when coalesce(iv.other_n, 0) > 0 then 'ELSEWHERE'
                else 'NOT_FOUND' end as st,
           coalesce(iv.free_n, 0)::integer as free_n,
           coalesce(iv.other_n, 0)::integer as other_n,
           coalesce(iv.held_n, 0) > 0 as held
    from scope sc
    left join linked l on l.pos_id = sc.pos_id
    left join inv iv   on iv.sp_id = sc.sp_id
  ),
  page as (
    select k.*, count(*) over () as total
    from classified k
    where k.st = v_situation
    order by k.pnum, k.pos_id
    limit p_limit offset p_offset
  )
  select p.pos_id, p.pnum, p.sp_id, p.sp_name, p.gcode, p.gord,
         art.path,
         p.st, p.free_n, p.other_n, p.held,
         coalesce(oc.names, '{}'::text[]), coalesce(oc.archived, '{}'::boolean[]),
         coalesce(oc.n, 0), coalesce(oc.n_archived, 0),
         p.total
  from page p
  left join lateral (
    select w.display_storage_path::text as path
    from public.pokemon_species_artwork w
    where w.pokemon_species_id = p.sp_id
      and w.status = 'IMPORTED'
      and w.display_storage_path is not null
    order by w.created_at, w.id
    limit 1
  ) art on true
  left join lateral (
    -- D3/D6: OUTRAS coleções do titular com carta reconhecida da espécie — distintas; até 3 nomes,
    -- ativas antes de arquivadas, depois por nome e id. names[i] e archived[i] vêm da MESMA ordem
    -- (alinhados). n = total de coleções; n_archived = quantas delas estão arquivadas (inclusive as
    -- além das 3 exibidas). Só para ELSEWHERE: a condição fica DENTRO do subquery (N1), então o
    -- acervo não é varrido para as outras situações. Sem ids, sem movimentação.
    select (array_agg(d.name     order by d.archived, d.name, d.id))[1:3] as names,
           (array_agg(d.archived order by d.archived, d.name, d.id))[1:3] as archived,
           count(*)::integer as n,
           count(*) filter (where d.archived)::integer as n_archived
    from (select distinct col.id, col.name::text as name, (col.lifecycle_status = 'ARCHIVED') as archived
          from mine m
          join public.collection col on col.id = m.coll_id
          where p.st = 'ELSEWHERE'
            and m.is_pkmn and m.sp_id = p.sp_id
            and m.coll_id <> p_collection_id
            and col.owner_user_id = v_user) d
  ) oc on true
  order by p.pnum, p.pos_id;
end;
$fn$;

comment on function public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer) is
  'Pokédex P8-B (5400): Pokémon que faltam de UMA situação (AVAILABLE/ELSEWHERE/NOT_FOUND), geração opcional do escopo, ordem nacional, paginado no banco (1..500, offset <= 2000). ELSEWHERE: até 3 nomes das outras coleções do titular (ativas antes de arquivadas) com o indicador de arquivada alinhado, o total de coleções e quantas são arquivadas. Nunca devolve ids de acervo.';

revoke all on function public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer) from public, anon, service_role;
grant execute on function public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer) to authenticated;

do $post$
declare
  f oid;
begin
  f := to_regprocedure('public.get_my_pokedex_missing_summary(uuid)');
  if f is null
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = f) is distinct from '3cdcf4f15a15a3e77be8ec7b7127ef28'
     or (select p.prosecdef from pg_catalog.pg_proc p where p.oid = f) is not true
     or (select p.provolatile from pg_catalog.pg_proc p where p.oid = f) is distinct from 's'
     or not (array['search_path=""'::text] <@ coalesce((select p.proconfig from pg_catalog.pg_proc p where p.oid = f), array[]::text[]))
     or pg_catalog.has_function_privilege('authenticated', f, 'EXECUTE') is not true
     or pg_catalog.has_function_privilege('anon', f, 'EXECUTE') is not false
     or pg_catalog.has_function_privilege('service_role', f, 'EXECUTE') is not false
     or exists (select 1 from pg_catalog.pg_proc p cross join lateral pg_catalog.aclexplode(p.proacl) a where p.oid = f and a.grantee = 0) then
    raise exception 'POSTCHECK P8-B: public.get_my_pokedex_missing_summary(uuid) fora do estado esperado';
  end if;
  f := to_regprocedure('public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)');
  if f is null
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = f) is distinct from '46175b6eb5e03da919cd23f02b16642a'
     or (select p.prosecdef from pg_catalog.pg_proc p where p.oid = f) is not true
     or (select p.provolatile from pg_catalog.pg_proc p where p.oid = f) is distinct from 's'
     or not (array['search_path=""'::text] <@ coalesce((select p.proconfig from pg_catalog.pg_proc p where p.oid = f), array[]::text[]))
     or pg_catalog.has_function_privilege('authenticated', f, 'EXECUTE') is not true
     or pg_catalog.has_function_privilege('anon', f, 'EXECUTE') is not false
     or pg_catalog.has_function_privilege('service_role', f, 'EXECUTE') is not false
     or exists (select 1 from pg_catalog.pg_proc p cross join lateral pg_catalog.aclexplode(p.proacl) a where p.oid = f and a.grantee = 0) then
    raise exception 'POSTCHECK P8-B: public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer) fora do estado esperado';
  end if;
  if not ((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_positions(uuid, text, text, integer, integer)')) = '79d2cd331031b5c98c64f2c43ecb077f' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_bulk_link_preview(uuid, text)')) = '2bdd2a7513f91f0055c4609ba3113aa4') then
    raise exception 'POSTCHECK P8-B: 5204/5211 alteradas';
  end if;
end;
$post$;

commit;
