/*
================================================================
Projeto.....: Project Mimikyu
Query.......: 5898 v1.3 - Validação funcional das leituras 5399/5400 (Pokédex P8-B)
Versão......: 1.3 (2026-11-29): dois IF com CASE passam a ter o CASE entre parênteses — o PL/pgSQL
              encerra a condição do IF no primeiro THEN, inclusive o de um CASE (erro 42601 da v1.2,
              run-20261129T233928Z). 1.2: só a moldura de canal muda. A Management API (`supabase db query
              --remote`, usada pelo executor) roda o texto inteiro numa transação IMPLÍCITA
              (e1e2/README.md §11, prova G2A-PROOF-01); BEGIN/ROLLBACK explícitos saíram. As
              verificações 0–14 da v1.1 são idênticas.
Status......: PROPOSTA — NÃO EXECUTADA. Executar só pelo executor (P8B_VALIDATION_MANIFEST.txt), com
              autorização expressa.
Natureza....: nada é gravado: o texto não tem nenhuma escrita, e a sentinela final SEMPRE aborta a
              transação implícita. Usa a identidade do titular da primeira coleção Pokédex ATIVA só
              como claim de sessão (precedente 6841) e uma identidade fictícia para o isolamento.
              Nenhum dado de usuário é impresso.
Fontes......: as igualdades usam fontes canônicas EXISTENTES e independentes das funções novas — R1
              (get_my_collection), 5211 (prévia do lote), 5204 (grade) — e, para D4/D5/D6, contagens
              diretas calculadas pelo dono do banco ANTES da troca de papel, com SQL próprio.
Igualdades..: `set transaction isolation level repeatable read` é a PRIMEIRA instrução: todas as
              leituras ocorrem no mesmo snapshot; uma divergência aqui é defeito, não concorrência.
Resultado...: PASS = o executor devolve exatamente o erro SQLSTATE P8BOK com a mensagem
              "5898 PASS" (sentinela final, só alcançada se todas as verificações anteriores
              passaram). Qualquer outro erro (5898 FAIL n, 28000, 22023, 42xxx...) = FAIL. Ausência
              de erro (sentinela não alcançada) = FAIL.
================================================================
*/

set transaction isolation level repeatable read;

-- 0. Alvo e expectativas independentes (como dono do banco, antes de trocar de papel).
select set_config('p8b.cid', coalesce((select c.id::text from public.collection c
                                       where c.completion_policy = 'REFERENCE_POSITION' and c.lifecycle_status = 'ACTIVE'
                                       order by c.created_at, c.id limit 1), ''), true) is not null as alvo;

do $$
declare
  v_cid   uuid := nullif(current_setting('p8b.cid'), '')::uuid;
  v_owner uuid;
  v_ref   uuid;
  v_t1    text;
  v_t2    text;
begin
  if v_cid is null then
    raise exception '5898 FAIL 0: nenhuma coleção Pokédex ativa para validar';
  end if;
  select c.owner_user_id into v_owner from public.collection c where c.id = v_cid;
  select cr.id into v_ref from public.collection_reference cr where cr.collection_id = v_cid and cr.reference_kind = 'POKEDEX';

  -- Outra coleção do titular que NÃO é Pokédex (para a recusa por tipo), se existir.
  perform set_config('p8b.other_cid', coalesce((select c.id::text from public.collection c
                                                where c.owner_user_id = v_owner and c.completion_policy <> 'REFERENCE_POSITION'
                                                order by c.created_at, c.id limit 1), ''), true);
  -- Uma geração catalogada FORA do escopo, se existir.
  perform set_config('p8b.gen_out', coalesce((select g.code::text from public.pokemon_generation g
                                              where not exists (select 1 from public.collection_pokedex_scope_generation sg
                                                                where sg.collection_reference_id = v_ref and sg.generation_id = g.id)
                                              order by g.ordinal_number limit 1), ''), true);

  -- D4 independente: exemplares (e cartas) Pokémon do titular sem espécie principal, fora desta coleção.
  perform set_config('p8b.d4_copies', (select count(*)::text
      from public.physical_card pc
      join public.inventory i on i.id = pc.inventory_id and i.owner_user_id = v_owner
      join public.card_variant cv on cv.id = pc.card_variant_id
      join public.card c on c.id = cv.card_id
      join public.card_category cc on cc.id = c.category_id and cc.code = 'POKEMON'
      where not exists (select 1 from public.card_primary_species x where x.card_id = c.id)
        and not exists (select 1 from public.collection_allocation a where a.physical_card_id = pc.id and a.collection_id = v_cid)), true);
  perform set_config('p8b.d4_cards', (select count(distinct cv.card_id)::text
      from public.physical_card pc
      join public.inventory i on i.id = pc.inventory_id and i.owner_user_id = v_owner
      join public.card_variant cv on cv.id = pc.card_variant_id
      join public.card c on c.id = cv.card_id
      join public.card_category cc on cc.id = c.category_id and cc.code = 'POKEMON'
      where not exists (select 1 from public.card_primary_species x where x.card_id = c.id)
        and not exists (select 1 from public.collection_allocation a where a.physical_card_id = pc.id and a.collection_id = v_cid)), true);
  -- D5 independente: posições do escopo NÃO conquistadas com carta da espécie nesta coleção, sem vínculo.
  perform set_config('p8b.d5', (select count(*)::text
      from public.pokedex_position pp
      join public.collection_pokedex_reference cpr on cpr.collection_reference_id = v_ref and cpr.pokedex_id = pp.pokedex_id
      join public.pokemon_species s on s.id = pp.species_id
      where (cpr.scope_kind = 'FULL_REFERENCE' or exists (select 1 from public.collection_pokedex_scope_generation sg
                                                          where sg.collection_reference_id = v_ref and sg.generation_id = s.generation_id))
        and not exists (select 1 from public.collection_pokedex_position_assignment a
                        join public.collection_allocation ca on ca.id = a.collection_allocation_id
                        where a.pokedex_position_id = pp.id and ca.collection_id = v_cid)
        and exists (select 1 from public.collection_allocation ca
                    join public.physical_card pc on pc.id = ca.physical_card_id
                    join public.card_variant cv on cv.id = pc.card_variant_id
                    join public.card_primary_species x on x.card_id = cv.card_id and x.pokemon_species_id = pp.species_id
                    where ca.collection_id = v_cid
                      and not exists (select 1 from public.collection_pokedex_position_assignment a2 where a2.collection_allocation_id = ca.id))), true);
  -- D6 independente: para as espécies faltantes SEM cópia livre e COM cópia em outra coleção do titular
  -- (definição de ELSEWHERE escrita aqui de forma própria), pares (espécie, coleção) e quantos arquivados.
  with mine as (
    select pc.id, cps.pokemon_species_id as sp, ca.collection_id as coll
    from public.physical_card pc
    join public.inventory i on i.id = pc.inventory_id and i.owner_user_id = v_owner
    join public.card_variant cv on cv.id = pc.card_variant_id
    join public.card c on c.id = cv.card_id
    join public.card_category cc on cc.id = c.category_id and cc.code = 'POKEMON'
    join public.card_primary_species cps on cps.card_id = c.id
    left join public.collection_allocation ca on ca.physical_card_id = pc.id
  ),
  missing as (
    select pp.species_id as sp
    from public.pokedex_position pp
    join public.collection_pokedex_reference cpr on cpr.collection_reference_id = v_ref and cpr.pokedex_id = pp.pokedex_id
    join public.pokemon_species s on s.id = pp.species_id
    where (cpr.scope_kind = 'FULL_REFERENCE' or exists (select 1 from public.collection_pokedex_scope_generation sg
                                                        where sg.collection_reference_id = v_ref and sg.generation_id = s.generation_id))
      and not exists (select 1 from public.collection_pokedex_position_assignment a
                      join public.collection_allocation ca on ca.id = a.collection_allocation_id
                      where a.pokedex_position_id = pp.id and ca.collection_id = v_cid)
      and not exists (select 1 from mine m where m.sp = pp.species_id and m.coll is null)
  ),
  pairs as (
    select distinct m.sp, oc.id, oc.lifecycle_status
    from missing x
    join mine m on m.sp = x.sp and m.coll is not null and m.coll <> v_cid
    join public.collection oc on oc.id = m.coll and oc.owner_user_id = v_owner
  )
  select set_config('p8b.d6_pairs', (select count(*)::text from pairs), true),
         set_config('p8b.d6_archived', (select count(*)::text from pairs where lifecycle_status = 'ARCHIVED'), true)
    into v_t1, v_t2;

  -- 1. anon não executa
  if pg_catalog.has_function_privilege('anon', to_regprocedure('public.get_my_pokedex_missing_summary(uuid)'), 'EXECUTE')
     or pg_catalog.has_function_privilege('anon', to_regprocedure('public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)'), 'EXECUTE') then
    raise exception '5898 FAIL 1: anon executa 5399/5400';
  end if;

  -- Identidade do titular como claim (nada é gravado).
  perform set_config('request.jwt.claims', json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
end;
$$;

set local role authenticated;

do $$
declare
  v_cid uuid := current_setting('p8b.cid')::uuid;
  v_other uuid := nullif(current_setting('p8b.other_cid'), '')::uuid;
  v_gen_out text := nullif(current_setting('p8b.gen_out'), '');
  v_total bigint; v_sat bigint;
  v_rows integer; v_bad integer;
  v_scope bigint; v_owned bigint; v_missing bigint; v_av bigint; v_el bigint; v_nf bigint; v_held bigint;
  v_s record;
  v_5211 bigint;
  v_sit text;
  v_g record;
  v_list bigint; v_list_distinct bigint; v_list_total bigint;
  v_5204 bigint;
  v_a uuid[]; v_b uuid[];
  v_pairs_seen bigint;
begin
  -- 2. Resumo: linhas GENERATION somam; linha SCOPE = soma; partição das situações
  select count(*) filter (where row_kind = 'GENERATION'), count(*) filter (where row_kind = 'SCOPE'),
         count(*) filter (where available_count + elsewhere_count + not_found_count <> missing_count
                             or owned_count + missing_count <> scope_total)
    into v_rows, v_total, v_bad
    from public.get_my_pokedex_missing_summary(v_cid);
  if v_rows = 0 or v_total <> 1 then raise exception '5898 FAIL 2a: % linhas de geração, % linhas de escopo', v_rows, v_total; end if;
  if v_bad <> 0 then raise exception '5898 FAIL 2b: % linha(s) com soma das situações <> faltantes', v_bad; end if;
  select coalesce(sum(scope_total), 0), coalesce(sum(owned_count), 0), coalesce(sum(missing_count), 0),
         coalesce(sum(available_count), 0), coalesce(sum(elsewhere_count), 0), coalesce(sum(not_found_count), 0),
         coalesce(sum(held_unlinked_count), 0), count(*) filter (where unidentified_copies is not null or unidentified_cards is not null)
    into v_scope, v_owned, v_missing, v_av, v_el, v_nf, v_held, v_bad
    from public.get_my_pokedex_missing_summary(v_cid) where row_kind = 'GENERATION';
  if v_bad <> 0 then raise exception '5898 FAIL 2c: contagens D4 em linha de geração'; end if;
  select * into v_s from public.get_my_pokedex_missing_summary(v_cid) where row_kind = 'SCOPE';
  if v_s.generation_code is not null or v_s.scope_total <> v_scope or v_s.owned_count <> v_owned or v_s.missing_count <> v_missing
     or v_s.available_count <> v_av or v_s.elsewhere_count <> v_el or v_s.not_found_count <> v_nf or v_s.held_unlinked_count <> v_held then
    raise exception '5898 FAIL 2d: linha SCOPE diferente da soma das gerações';
  end if;

  -- 3. Completude canônica (R1)
  select total_positions, satisfied_positions into v_total, v_sat from public.get_my_collection(v_cid);
  if v_scope <> v_total or v_owned <> v_sat then
    raise exception '5898 FAIL 3: resumo (%/%) <> R1 (%/%)', v_owned, v_scope, v_sat, v_total;
  end if;

  -- 4. "Pronto" = prévia do lote (5211), no escopo e por geração
  select coalesce(max(total_count), 0) into v_5211 from public.get_my_pokedex_bulk_link_preview(v_cid, null);
  if v_av <> v_5211 then raise exception '5898 FAIL 4a: prontos % <> 5211 %', v_av, v_5211; end if;
  select count(*) into v_bad
    from public.get_my_pokedex_missing_summary(v_cid) s
   where s.row_kind = 'GENERATION'
     and s.available_count <> (select coalesce(max(b.total_count), 0) from public.get_my_pokedex_bulk_link_preview(v_cid, s.generation_code) b);
  if v_bad <> 0 then raise exception '5898 FAIL 4b: % geração(ões) com prontos <> 5211', v_bad; end if;

  -- 5/6. Estados = 5204; lista = resumo; sem repetição; paginação estável (páginas de 60 = página de 500)
  for v_sit in select unnest(array['AVAILABLE', 'ELSEWHERE', 'NOT_FOUND']) loop
    select count(*) into v_5204 from (
      select acervo_state from public.get_my_pokedex_positions(v_cid, 'MISSING', null, 500, 0)
      union all select acervo_state from public.get_my_pokedex_positions(v_cid, 'MISSING', null, 500, 500)
      union all select acervo_state from public.get_my_pokedex_positions(v_cid, 'MISSING', null, 500, 1000)) x
     where x.acervo_state = v_sit;
    if v_5204 <> (case v_sit when 'AVAILABLE' then v_av when 'ELSEWHERE' then v_el else v_nf end) then
      raise exception '5898 FAIL 5: % = % na 5204, diferente do resumo', v_sit, v_5204;
    end if;

    select count(*), count(distinct pokedex_position_id), coalesce(max(total_count), 0) into v_list, v_list_distinct, v_list_total from (
      select * from public.get_my_pokedex_missing_positions(v_cid, v_sit, null, 500, 0)
      union all select * from public.get_my_pokedex_missing_positions(v_cid, v_sit, null, 500, 500)
      union all select * from public.get_my_pokedex_missing_positions(v_cid, v_sit, null, 500, 1000)) y;
    if v_list <> v_5204 or v_list_distinct <> v_list or v_list_total <> v_list then
      raise exception '5898 FAIL 6a: lista % (%, distintos %, total %) <> %', v_sit, v_list, v_list_distinct, v_list_total, v_5204;
    end if;

    select array_agg(z.pokedex_position_id order by z.ordinality) into v_a
      from public.get_my_pokedex_missing_positions(v_cid, v_sit, null, 500, 0) with ordinality z;
    select array_agg(q.pokedex_position_id order by q0.pg, q.ordinality) into v_b
      from generate_series(0, 8) as q0(pg)
      cross join lateral public.get_my_pokedex_missing_positions(v_cid, v_sit, null, 60, q0.pg * 60) with ordinality q;
    if coalesce(v_a, '{}') is distinct from coalesce(v_b[1:cardinality(coalesce(v_a, '{}'))], '{}')
       or coalesce(cardinality(v_b), 0) <> least(v_list, 540) then
      raise exception '5898 FAIL 6b: paginação de % instável (60 x 500)', v_sit;
    end if;

    -- 6c. Filtro por geração: total da lista = contagem do resumo, para cada geração do escopo
    for v_g in select * from public.get_my_pokedex_missing_summary(v_cid) where row_kind = 'GENERATION' loop
      select coalesce(max(total_count), 0) into v_list_total from public.get_my_pokedex_missing_positions(v_cid, v_sit, v_g.generation_code, 500, 0);
      if v_list_total <> (case v_sit when 'AVAILABLE' then v_g.available_count when 'ELSEWHERE' then v_g.elsewhere_count else v_g.not_found_count end) then
        raise exception '5898 FAIL 6c: % na geração % = % na lista', v_sit, v_g.generation_code, v_list_total;
      end if;
    end loop;
  end loop;

  -- 7. Nenhuma posição em duas situações
  select count(*) - count(distinct pokedex_position_id) into v_bad from (
    select pokedex_position_id from public.get_my_pokedex_missing_positions(v_cid, 'AVAILABLE', null, 500, 0)
    union all select pokedex_position_id from public.get_my_pokedex_missing_positions(v_cid, 'AVAILABLE', null, 500, 500)
    union all select pokedex_position_id from public.get_my_pokedex_missing_positions(v_cid, 'ELSEWHERE', null, 500, 0)
    union all select pokedex_position_id from public.get_my_pokedex_missing_positions(v_cid, 'ELSEWHERE', null, 500, 500)
    union all select pokedex_position_id from public.get_my_pokedex_missing_positions(v_cid, 'NOT_FOUND', null, 500, 0)
    union all select pokedex_position_id from public.get_my_pokedex_missing_positions(v_cid, 'NOT_FOUND', null, 500, 500)
    union all select pokedex_position_id from public.get_my_pokedex_missing_positions(v_cid, 'NOT_FOUND', null, 500, 1000)) z;
  if v_bad <> 0 then raise exception '5898 FAIL 7: % posição(ões) em mais de uma situação', v_bad; end if;

  -- 8. Escopo de gerações: inexistente e fora do escopo → vazio
  if exists (select * from public.get_my_pokedex_missing_positions(v_cid, 'NOT_FOUND', 'GENERATION_INEXISTENTE', 500, 0)) then
    raise exception '5898 FAIL 8a: geração inexistente devolveu linhas';
  end if;
  if v_gen_out is not null and exists (select * from public.get_my_pokedex_missing_positions(v_cid, 'NOT_FOUND', v_gen_out, 500, 0)) then
    raise exception '5898 FAIL 8b: geração fora do escopo devolveu linhas';
  end if;

  -- 9. D6: nomes e indicador alinhados, ativas antes de arquivadas, total e arquivadas coerentes
  select count(*) into v_bad from (
    select * from public.get_my_pokedex_missing_positions(v_cid, 'ELSEWHERE', null, 500, 0)
    union all select * from public.get_my_pokedex_missing_positions(v_cid, 'ELSEWHERE', null, 500, 500)) e
   where e.elsewhere_collection_count < 1
      or cardinality(e.elsewhere_collection_names) <> least(e.elsewhere_collection_count, 3)
      or cardinality(e.elsewhere_collection_archived) <> cardinality(e.elsewhere_collection_names)
      or e.elsewhere_archived_count < 0 or e.elsewhere_archived_count > e.elsewhere_collection_count
      or (select count(*) from unnest(e.elsewhere_collection_archived) a where a) > e.elsewhere_archived_count
      or exists (select 1 from unnest(e.elsewhere_collection_archived) with ordinality u(a, i)
                 join unnest(e.elsewhere_collection_archived) with ordinality w(b, j) on j = i + 1
                 where u.a and not w.b)
      or (e.elsewhere_collection_count - e.elsewhere_archived_count >= least(e.elsewhere_collection_count, 3)
          and (select count(*) from unnest(e.elsewhere_collection_archived) a where a) <> 0);
  if v_bad <> 0 then raise exception '5898 FAIL 9a: % linha(s) ELSEWHERE com nomes/arquivadas incoerentes', v_bad; end if;
  select count(*) into v_bad from (
    select * from public.get_my_pokedex_missing_positions(v_cid, 'AVAILABLE', null, 500, 0) union all select * from public.get_my_pokedex_missing_positions(v_cid, 'NOT_FOUND', null, 500, 0)) a
   where a.elsewhere_collection_count <> 0 or cardinality(a.elsewhere_collection_names) <> 0 or cardinality(a.elsewhere_collection_archived) <> 0;
  if v_bad <> 0 then raise exception '5898 FAIL 9b: nomes fora de ELSEWHERE'; end if;
  -- 9c. independente: total de coleções e de arquivadas por espécie ELSEWHERE = pares calculados à parte
  select coalesce(sum(e.elsewhere_collection_count), 0), coalesce(sum(e.elsewhere_archived_count), 0) into v_pairs_seen, v_list from (
    select * from public.get_my_pokedex_missing_positions(v_cid, 'ELSEWHERE', null, 500, 0) union all select * from public.get_my_pokedex_missing_positions(v_cid, 'ELSEWHERE', null, 500, 500)) e;
  if v_pairs_seen <> current_setting('p8b.d6_pairs')::bigint or v_list <> current_setting('p8b.d6_archived')::bigint then
    raise exception '5898 FAIL 9c: coleções % (arquivadas %) <> independente % (%)', v_pairs_seen, v_list,
      current_setting('p8b.d6_pairs'), current_setting('p8b.d6_archived');
  end if;

  -- 10. D4 e D5 = contagens independentes
  if v_s.unidentified_copies <> current_setting('p8b.d4_copies')::integer
     or v_s.unidentified_cards <> current_setting('p8b.d4_cards')::integer then
    raise exception '5898 FAIL 10a: D4 % / % <> independente % / %', v_s.unidentified_copies, v_s.unidentified_cards,
      current_setting('p8b.d4_copies'), current_setting('p8b.d4_cards');
  end if;
  if v_held <> current_setting('p8b.d5')::bigint then
    raise exception '5898 FAIL 10b: D5 % <> independente %', v_held, current_setting('p8b.d5');
  end if;

  -- 11. Parâmetros inválidos (22023)
  begin
    perform 1 from public.get_my_pokedex_missing_positions(v_cid, 'OWNED', null, 10, 0);
    raise exception '5898 FAIL 11a: OWNED aceita como situação';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform 1 from public.get_my_pokedex_missing_positions(v_cid, 'AVAILABLE', null, 501, 0);
    raise exception '5898 FAIL 11b: limite > 500 aceito';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform 1 from public.get_my_pokedex_missing_positions(v_cid, 'AVAILABLE', null, 10, 2001);
    raise exception '5898 FAIL 11c: offset > 2000 aceito';
  exception when invalid_parameter_value then null;
  end;

  -- 12. Coleção que não é Pokédex → zero linhas
  if v_other is not null and (exists (select 1 from public.get_my_pokedex_missing_summary(v_other))
                              or exists (select * from public.get_my_pokedex_missing_positions(v_other, 'NOT_FOUND', null, 500, 0))) then
    raise exception '5898 FAIL 12: coleção que não é Pokédex devolveu linhas';
  end if;

  raise notice '5898 titular: escopo %, conquistados %, faltantes %, prontos %, outra coleção %, sem carta %, D5 %, D4 %/%',
    v_scope, v_owned, v_missing, v_av, v_el, v_nf, v_held, v_s.unidentified_copies, v_s.unidentified_cards;
end;
$$;

-- 13. Sem sessão: recusa 28000
select set_config('request.jwt.claims', '{}', true) is not null as sem_sessao;

do $$
declare
  v_cid uuid := current_setting('p8b.cid')::uuid;
begin
  begin
    perform 1 from public.get_my_pokedex_missing_summary(v_cid);
    raise exception '5898 FAIL 13a: 5399 sem sessão não recusou';
  exception when sqlstate '28000' then null;
  end;
  begin
    perform 1 from public.get_my_pokedex_missing_positions(v_cid, 'NOT_FOUND', null, 10, 0);
    raise exception '5898 FAIL 13b: 5400 sem sessão não recusou';
  exception when sqlstate '28000' then null;
  end;
end;
$$;

-- 14. Isolamento: outra conta (fictícia) não vê nada desta coleção
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000000","role":"authenticated"}', true) is not null as outra_conta;

do $$
declare
  v_cid uuid := current_setting('p8b.cid')::uuid;
begin
  if exists (select 1 from public.get_my_pokedex_missing_summary(v_cid))
     or exists (select * from public.get_my_pokedex_missing_positions(v_cid, 'NOT_FOUND', null, 500, 0))
     or exists (select * from public.get_my_pokedex_missing_positions(v_cid, 'AVAILABLE', null, 500, 0))
     or exists (select * from public.get_my_pokedex_missing_positions(v_cid, 'ELSEWHERE', null, 500, 0)) then
    raise exception '5898 FAIL 14: outra conta leu a coleção do titular';
  end if;
end;
$$;

-- 15. Sentinela final: só é alcançada se todas as verificações acima passaram. Aborta SEMPRE a
--     transação implícita (nada persiste); SQLSTATE próprio e mensagem fixa = PASS.
do $$
begin
  raise exception using errcode = 'P8BOK', message = '5898 PASS';
end;
$$;
