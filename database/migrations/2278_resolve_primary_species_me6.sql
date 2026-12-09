/*
===============================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 2278 - Primary Species das cartas Pokémon da ME6 (Reinado Delta)
Status......: CANDIDATA — NÃO EXECUTADA. GERADA por build_me6.py (não editar à mão).
              Execução só com autorização expressa e específica, pelo executor STD-005
              (ME6_APPLY_MANIFEST.txt: PRE → 2278 → POST). Ensaio: 5908 (sempre aborta).
Origem......: database/proposals/2026-12-08-me6-primary-species/README.md

Problema
  Os arquivos da TCGdex para Delta Reign não publicam dexId, então
  resolve_card_primary_species_for_catalog_import_job (6116/6128) contou as 114
  cartas Pokémon da ME6 como "unresolved" sem erro, e o chamador da importação
  ignora esse resultado. Sem Primary Species, nenhuma carta ME6 é candidata a
  vínculo nem conta como disponível na Pokédex (5204/5208).

Procedimento (canônico, o mesmo da 2254 ME5.5/ME5.5CC)
  Mapeamento editorial congelado me6_primary_species_mapping.tsv
  (sha256 4b9388e55258a92d8bc523e4630935e299cf5530143deaf4ec91846a9f619563), fonte pokemontcg.io v2 cards?q=set.id:me6
  (nationalPokedexNumbers, um número por carta Pokémon), embutido abaixo.
  Gates antes de qualquer escrita:
    G0 plano íntegro (114 números únicos, md5 número:dex congelado) e Set ME6 único
    G1 cada número acha exatamente 1 carta ativa ME6, de categoria POKEMON, e a espécie existe
    G2 nome do catálogo = nome da fonte (normalizado); única exceção: equivalências
       editoriais EXATAS de me6_name_equivalences.tsv (sha256 e44807f7b9f548beb842e41b2e95f4858fb859002af0801edacc9992acf58a57) — ME6 023 e
       119, "Rotom Calor ex" (catálogo pt-BR) = "Heat Rotom ex" (fonte), espécie 479 —
       presas a número, nome exato do catálogo, nome exato da fonte e espécie; todas
       precisam ser usadas (G2b)
    G3 nenhuma carta Pokémon ativa da ME6 fora do plano
    G4 nunca sobrescreve: espécie já gravada diferente do plano → STOP (lista)
  Gravação só pelo writer editorial admin_resolve_card_primary_species()
  (EDITORIAL_RECONCILIATION + catalog_admin_action_log), só onde não há linha.
  G5 pós-condição: 114/114 iguais ao plano e nenhuma carta não-Pokémon com espécie.
  Reaplicação: idempotente (linhas iguais contam como inalteradas; nada é gravado).
  Espera por trava: a função fixa lock_timeout = 2s (o mesmo valor do ensaio 5908
  homologado); trava não obtida → SQLSTATE 55P03, a transação inteira aborta, nada
  é gravado. Não reexecutar sem nova autorização (ver README §17).

Fora do escopo: exemplares, alocações, locais, coleções, vínculos/capturas da
  Pokédex, funções 5204/5208, cartas Treinador e Energia (sem espécie).
===============================================================================
*/
drop function if exists pg_temp.m2278_resolve();
create function pg_temp.m2278_resolve()
returns jsonb
language plpgsql
set search_path = ''
set lock_timeout = '2s'
as $f$
#variable_conflict error
declare
  c_plan     constant jsonb := '[["001",214,"Heracross"],["002",283,"Surskit"],["003",284,"Masquerain"],["004",331,"Cacnea"],["005",332,"Cacturne"],["006",415,"Combee"],["007",416,"Vespiquen"],["008",492,"Shaymin"],["009",640,"Virizion"],["010",767,"Wimpod"],["011",768,"Mega Golisopod ex"],["012",906,"Sprigatito"],["013",907,"Floragato"],["014",908,"Meowscarada ex"],["015",928,"Smoliv"],["016",929,"Dolliv"],["017",930,"Arboliva"],["018",58,"Growlithe"],["019",59,"Arcanine"],["020",126,"Magmar"],["021",467,"Magmortar"],["022",324,"Torkoal"],["023",479,"Heat Rotom ex"],["024",631,"Heatmor"],["025",226,"Mantine"],["026",382,"Kyogre"],["027",592,"Frillish"],["028",593,"Jellicent"],["029",746,"Wishiwashi ex"],["030",125,"Electabuzz"],["031",466,"Electivire"],["032",135,"Jolteon"],["033",243,"Raikou ex"],["034",479,"Rotom"],["035",642,"Thundurus"],["036",871,"Pincurchin"],["037",921,"Pawmi"],["038",922,"Pawmo"],["039",923,"Pawmot"],["040",940,"Wattrel"],["041",941,"Kilowattrel"],["042",1008,"Miraidon"],["043",96,"Drowzee"],["044",97,"Hypno"],["045",487,"Giratina"],["046",622,"Golett"],["047",623,"Mega Golurk ex"],["048",905,"Enamorus"],["049",27,"Sandshrew"],["050",28,"Sandslash"],["051",95,"Onix"],["052",208,"Steelix"],["053",383,"Groudon"],["054",645,"Landorus"],["055",29,"Nidoran♀"],["056",30,"Nidorina"],["057",31,"Nidoqueen"],["058",167,"Spinarak"],["059",168,"Ariados"],["060",302,"Sableye"],["061",318,"Carvanha"],["062",319,"Sharpedo"],["063",491,"Darkrai"],["064",509,"Purrloin"],["065",510,"Liepard"],["066",570,"Zorua"],["067",571,"Zoroark ex"],["068",686,"Inkay"],["069",687,"Mega Malamar ex"],["070",877,"Morpeko"],["071",893,"Zarude"],["072",621,"Druddigon"],["073",782,"Jangmo-o"],["074",783,"Hakamo-o"],["075",784,"Kommo-o"],["076",967,"Cyclizar"],["077",128,"Tauros"],["078",133,"Eevee"],["079",225,"Delibird"],["080",298,"Azurill"],["081",333,"Swablu"],["082",334,"Altaria"],["083",352,"Kecleon"],["084",384,"Mega Rayquaza ex"],["085",641,"Tornadus"],["086",661,"Fletchling"],["087",662,"Fletchinder"],["088",663,"Talonflame ex"],["104",284,"Masquerain"],["105",906,"Sprigatito"],["106",58,"Growlithe"],["107",467,"Magmortar"],["108",466,"Electivire"],["109",871,"Pincurchin"],["110",905,"Enamorus"],["111",383,"Groudon"],["112",570,"Zorua"],["113",686,"Inkay"],["114",133,"Eevee"],["115",298,"Azurill"],["116",334,"Altaria"],["117",352,"Kecleon"],["118",768,"Mega Golisopod ex"],["119",479,"Heat Rotom ex"],["120",746,"Wishiwashi ex"],["121",243,"Raikou ex"],["122",623,"Mega Golurk ex"],["123",687,"Mega Malamar ex"],["124",663,"Talonflame ex"],["135",768,"Mega Golisopod ex"],["136",243,"Raikou ex"],["137",623,"Mega Golurk ex"],["138",384,"Mega Rayquaza ex"],["141",384,"Mega Rayquaza ex"]]';
  c_admin    constant uuid  := 'fe316458-49dd-44e1-aac0-f4b7604ef8f2';
  c_plan_md5 constant text  := '14f6450e16323edd6236e171bd6a0e74';
  c_tsv_sha  constant text  := '4b9388e55258a92d8bc523e4630935e299cf5530143deaf4ec91846a9f619563';
  c_eq       constant jsonb := '[["023","Rotom Calor ex","Heat Rotom ex",479],["119","Rotom Calor ex","Heat Rotom ex",479]]';
  c_eq_sha   constant text  := 'e44807f7b9f548beb842e41b2e95f4858fb859002af0801edacc9992acf58a57';
  v_n        integer;
  v_list     text;
  v_written  integer := 0;
  v_same     integer := 0;
  r          record;
begin
  if auth.uid() is distinct from c_admin or not public.is_admin() then
    raise exception 'M2278_NOT_ADMIN';
  end if;

  -- G0: plano íntegro e Set único
  if (select count(*) from jsonb_array_elements(c_plan)) <> 114
     or (select count(distinct e->>0) from jsonb_array_elements(c_plan) e) <> 114
     or (select md5(string_agg((e->>0) || ':' || (e->>1), ',' order by (e->>0) collate "C"))
           from jsonb_array_elements(c_plan) e) <> c_plan_md5 then
    raise exception 'G0_PLANO_ADULTERADO';
  end if;
  if jsonb_array_length(c_eq) <> 2 then
    raise exception 'G0_EQUIVALENCIAS_ADULTERADAS';
  end if;
  if (select count(*) from public.card_set s where s.code = 'ME6') <> 1 then
    raise exception 'G0_SET_ME6_NAO_UNICO';
  end if;

  drop table if exists pg_temp.m2278_plan;
  create temp table m2278_plan on commit drop as
  select e->>0 as num, (e->>1)::int as dex, e->>2 as sname, 'me6-' || ltrim(e->>0, '0') as ext,
         k.n, k.card_id, k.cat, k.cname, ps.id as species_id
  from jsonb_array_elements(c_plan) e
  left join lateral (
    select count(*)::int as n, (array_agg(c.id))[1] as card_id, min(cc.code) as cat, min(c.name) as cname
    from public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id
    where c.is_active and c.collector_number = e->>0
  ) k on true
  left join public.pokemon_species ps on ps.national_dex_number = (e->>1)::int;

  -- G1: carta única, categoria POKEMON, espécie existente
  select string_agg(p.num || ' (' || coalesce(p.n, 0) || ' cartas, ' || coalesce(p.cat, '-') || ', dex '
                    || p.dex || case when p.species_id is null then ' inexistente' else '' end || ')', '; ' order by p.num)
    into v_list
  from pg_temp.m2278_plan p
  where p.n <> 1 or p.cat is distinct from 'POKEMON' or p.species_id is null;
  if v_list is not null then
    raise exception 'G1_CARTA_CATEGORIA_OU_ESPECIE: %', v_list;
  end if;

  -- G2: nome do catálogo = nome da fonte (normalizado); exceção só por equivalência editorial exata
  select string_agg(p.num || ' ' || p.cname || ' <> ' || p.sname, '; ' order by p.num) into v_list
  from pg_temp.m2278_plan p
  where regexp_replace(lower(p.cname), '[[:space:].:''’-]', '', 'g') <> regexp_replace(lower(p.sname), '[[:space:].:''’-]', '', 'g')
    and not exists (select 1 from jsonb_array_elements(c_eq) q where q->>0 = p.num and q->>1 = p.cname and q->>2 = p.sname and (q->>3)::int = p.dex);
  if v_list is not null then
    raise exception 'G2_NOME_DIVERGENTE: %', v_list;
  end if;
  -- G2b: toda equivalência aprovada precisa ter sido usada (nenhuma sobra solta)
  select count(*) into v_n
  from pg_temp.m2278_plan p
  where regexp_replace(lower(p.cname), '[[:space:].:''’-]', '', 'g') <> regexp_replace(lower(p.sname), '[[:space:].:''’-]', '', 'g')
    and exists (select 1 from jsonb_array_elements(c_eq) q where q->>0 = p.num and q->>1 = p.cname and q->>2 = p.sname and (q->>3)::int = p.dex);
  if v_n <> jsonb_array_length(c_eq) then
    raise exception 'G2_EQUIVALENCIA_NAO_APLICADA: % de %', v_n, jsonb_array_length(c_eq);
  end if;

  -- G3: nenhuma carta Pokémon ativa da ME6 fora do plano
  select string_agg(c.collector_number, ', ' order by c.collector_number) into v_list
  from public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id
  where c.is_active and cc.code = 'POKEMON'
    and not exists (select 1 from pg_temp.m2278_plan p where p.card_id = c.id);
  if v_list is not null then
    raise exception 'G3_POKEMON_FORA_DO_PLANO: %', v_list;
  end if;

  -- G4: nunca sobrescrever. Trava a tabela contra inserção concorrente entre G4 e a escrita
  -- (o writer faria UPDATE/CORRECTED se outra sessão inserisse no meio); diferente do plano → STOP.
  lock table public.card_primary_species in share row exclusive mode;
  select string_agg(p.num || ' tem dex ' || ps.national_dex_number || ', plano ' || p.dex, '; ' order by p.num) into v_list
  from pg_temp.m2278_plan p
  join public.card_primary_species x on x.card_id = p.card_id
  join public.pokemon_species ps on ps.id = x.pokemon_species_id
  where x.pokemon_species_id <> p.species_id;
  if v_list is not null then
    raise exception 'G4_DIVERGENCIA: %', v_list;
  end if;

  for r in
    select p.*, (x.card_id is not null) as ja_existe
    from pg_temp.m2278_plan p
    left join public.card_primary_species x on x.card_id = p.card_id
    order by p.num
  loop
    if r.ja_existe then
      v_same := v_same + 1;
    else
      perform public.admin_resolve_card_primary_species(r.card_id, r.species_id, jsonb_build_object(
        'source', 'POKEMON_TCG_API',
        'external_card_id', r.ext,
        'national_dex_numbers', jsonb_build_array(r.dex),
        'source_name', r.sname,
        'evidence', 'pokemontcg.io v2 cards?q=set.id:me6 nationalPokedexNumbers; TCGdex Delta Reign sem dexId',
        'mapping_sha256', c_tsv_sha,
        'operation', '2278',
        'observed_at', '2026-12-08')
        || case when regexp_replace(lower(r.cname), '[[:space:].:''’-]', '', 'g') <> regexp_replace(lower(r.sname), '[[:space:].:''’-]', '', 'g')
                then jsonb_build_object('catalog_name', r.cname, 'name_equivalence_sha256', c_eq_sha)
                else '{}'::jsonb end);
      v_written := v_written + 1;
    end if;
  end loop;

  -- G5: pós-condição
  select count(*) into v_n
  from pg_temp.m2278_plan p
  join public.card_primary_species x on x.card_id = p.card_id and x.pokemon_species_id = p.species_id;
  if v_n <> 114 then
    raise exception 'G5_COBERTURA_INCOMPLETA: %', v_n;
  end if;
  if exists (select 1 from public.card_primary_species x join (public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id) on c.id = x.card_id where cc.code <> 'POKEMON') then
    raise exception 'G5_ESPECIE_FORA_DE_POKEMON';
  end if;

  return jsonb_build_object('planejadas', 114, 'gravadas', v_written, 'inalteradas', v_same);
end;
$f$;

do $p$
declare
  v_apply constant boolean := true;
  v_res   jsonb;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'fe316458-49dd-44e1-aac0-f4b7604ef8f2', 'role', 'authenticated')::text, true);
  if not public.is_admin() then
    raise exception 'NOT_ADMIN';
  end if;
  v_res := pg_temp.m2278_resolve();
  if (v_res->>'gravadas')::int + (v_res->>'inalteradas')::int <> 114 then
    raise exception 'M2278_CONTAGEM: %', v_res;
  end if;
  if not v_apply then
    raise exception 'DRYRUN_OK %', v_res;
  end if;
  raise notice 'APPLY_OK %', v_res;
end;
$p$;
