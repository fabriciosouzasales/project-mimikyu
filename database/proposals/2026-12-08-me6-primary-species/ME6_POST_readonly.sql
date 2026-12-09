/*
ME6-SPECIES-RECOVERY-02 — POST, SOMENTE LEITURA (um SELECT, modo gate). GERADO por build_me6.py.
Cobertura 114/114, só Pokémon com espécie, plano conferido por md5 (número:Pokédex nacional), evidência e
auditoria completas, casos de regressão nomeados e as mesmas chaves *_md5 do PRE (nada colateral mudou).
*/
select jsonb_build_object(
  'executor', current_user,
  'aplicada_114', r.op2278 = 114,
  'cobertura_total', r.pokemon = 114 and r.com_especie = 114,
  'sem_especie_fora_de_pokemon', r.nao_pokemon_com_especie = 0,
  'plano_confere', r.plano_md5 = '14f6450e16323edd6236e171bd6a0e74',
  'evidencia_completa', r.evid_ok = 114,
  'auditoria_114', (select count(distinct l.entity_id) from public.catalog_admin_action_log l
                      join public.card c on c.id = l.entity_id join public.card_set s on s.id = c.card_set_id and s.code = 'ME6'
                     where l.action = 'CARD_PRIMARY_SPECIES_RESOLVED' and l.entity_type = 'CARD_PRIMARY_SPECIES'
                       and l.metadata->'new_source_evidence'->>'operation' = '2278') = 114,
  'nidoqueen_057_31', r.d057 = 31,
  'darkrai_063_491', r.d063 = 491,
  'heat_rotom_023_479', r.d023 = 479,
  'rotom_034_479', r.d034 = 479,
  'mega_rayquaza_084_138_141_384', r.d084 = 384 and r.d138 = 384 and r.d141 = 384,
  'nidoran_f_055_29', r.d055 = 29,
  'especiais_104_141', r.esp_ok = 26,
  'cobertura_me6', r.com_especie,
  'catalogo_me6_md5', (select md5(coalesce(string_agg(c.id::text || '/' || c.collector_number || '/' || c.name || '/' || cc.code || '/' || c.is_active::text, ',' order by c.id::text), '')) from public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id),
  'cps_fora_me6_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.card_primary_species x where not exists (select 1 from public.card c join public.card_set s on s.id = c.card_set_id where c.id = x.card_id and s.code = 'ME6')),
  'exemplares_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.physical_card x),
  'alocacoes_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.collection_allocation x),
  'vinculos_pokedex_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.collection_pokedex_position_assignment x),
  'bolsos_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.collection_layout_slot_assignment x),
  'colecoes_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.collection x),
  'locais_md5', (select md5(coalesce(string_agg(x::text, ',' order by x::text), '')) from public.storage_container x),
  'funcoes_md5', (select md5(coalesce(string_agg(p.oid::regprocedure::text || '/' || md5(p.prosrc) || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ';'), ''), ',' order by p.oid::regprocedure::text), '')) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in ('get_my_pokedex_positions', 'get_my_pokedex_link_candidates', 'admin_resolve_card_primary_species', 'resolve_card_primary_species_bulk', 'resolve_card_primary_species_for_catalog_import_job', 'auto_assign_pokedex_position_species_match')),
  'gatilhos_md5', (select md5(coalesce(string_agg(t.tgrelid::regclass::text || '/' || t.tgname || '/' || t.tgenabled::text || '/' || t.tgfoid::regproc::text, ',' order by t.tgrelid::regclass::text, t.tgname), '')) from pg_catalog.pg_trigger t where not t.tgisinternal and t.tgrelid in ('public.card_primary_species'::regclass, 'public.collection_allocation'::regclass, 'public.collection_pokedex_position_assignment'::regclass))
) as me6_post
from (select '[["001",214,"Heracross"],["002",283,"Surskit"],["003",284,"Masquerain"],["004",331,"Cacnea"],["005",332,"Cacturne"],["006",415,"Combee"],["007",416,"Vespiquen"],["008",492,"Shaymin"],["009",640,"Virizion"],["010",767,"Wimpod"],["011",768,"Mega Golisopod ex"],["012",906,"Sprigatito"],["013",907,"Floragato"],["014",908,"Meowscarada ex"],["015",928,"Smoliv"],["016",929,"Dolliv"],["017",930,"Arboliva"],["018",58,"Growlithe"],["019",59,"Arcanine"],["020",126,"Magmar"],["021",467,"Magmortar"],["022",324,"Torkoal"],["023",479,"Heat Rotom ex"],["024",631,"Heatmor"],["025",226,"Mantine"],["026",382,"Kyogre"],["027",592,"Frillish"],["028",593,"Jellicent"],["029",746,"Wishiwashi ex"],["030",125,"Electabuzz"],["031",466,"Electivire"],["032",135,"Jolteon"],["033",243,"Raikou ex"],["034",479,"Rotom"],["035",642,"Thundurus"],["036",871,"Pincurchin"],["037",921,"Pawmi"],["038",922,"Pawmo"],["039",923,"Pawmot"],["040",940,"Wattrel"],["041",941,"Kilowattrel"],["042",1008,"Miraidon"],["043",96,"Drowzee"],["044",97,"Hypno"],["045",487,"Giratina"],["046",622,"Golett"],["047",623,"Mega Golurk ex"],["048",905,"Enamorus"],["049",27,"Sandshrew"],["050",28,"Sandslash"],["051",95,"Onix"],["052",208,"Steelix"],["053",383,"Groudon"],["054",645,"Landorus"],["055",29,"Nidoran♀"],["056",30,"Nidorina"],["057",31,"Nidoqueen"],["058",167,"Spinarak"],["059",168,"Ariados"],["060",302,"Sableye"],["061",318,"Carvanha"],["062",319,"Sharpedo"],["063",491,"Darkrai"],["064",509,"Purrloin"],["065",510,"Liepard"],["066",570,"Zorua"],["067",571,"Zoroark ex"],["068",686,"Inkay"],["069",687,"Mega Malamar ex"],["070",877,"Morpeko"],["071",893,"Zarude"],["072",621,"Druddigon"],["073",782,"Jangmo-o"],["074",783,"Hakamo-o"],["075",784,"Kommo-o"],["076",967,"Cyclizar"],["077",128,"Tauros"],["078",133,"Eevee"],["079",225,"Delibird"],["080",298,"Azurill"],["081",333,"Swablu"],["082",334,"Altaria"],["083",352,"Kecleon"],["084",384,"Mega Rayquaza ex"],["085",641,"Tornadus"],["086",661,"Fletchling"],["087",662,"Fletchinder"],["088",663,"Talonflame ex"],["104",284,"Masquerain"],["105",906,"Sprigatito"],["106",58,"Growlithe"],["107",467,"Magmortar"],["108",466,"Electivire"],["109",871,"Pincurchin"],["110",905,"Enamorus"],["111",383,"Groudon"],["112",570,"Zorua"],["113",686,"Inkay"],["114",133,"Eevee"],["115",298,"Azurill"],["116",334,"Altaria"],["117",352,"Kecleon"],["118",768,"Mega Golisopod ex"],["119",479,"Heat Rotom ex"],["120",746,"Wishiwashi ex"],["121",243,"Raikou ex"],["122",623,"Mega Golurk ex"],["123",687,"Mega Malamar ex"],["124",663,"Talonflame ex"],["135",768,"Mega Golisopod ex"],["136",243,"Raikou ex"],["137",623,"Mega Golurk ex"],["138",384,"Mega Rayquaza ex"],["141",384,"Mega Rayquaza ex"]]'::jsonb as plan) p
cross join lateral (
  select count(*) filter (where cc.code = 'POKEMON' and c.is_active) as pokemon,
         count(x.card_id) filter (where cc.code = 'POKEMON' and c.is_active) as com_especie,
         count(x.card_id) filter (where cc.code <> 'POKEMON') as nao_pokemon_com_especie,
         count(x.card_id) filter (where x.source_evidence->>'operation' = '2278') as op2278,
         md5(string_agg(c.collector_number || ':' || ps.national_dex_number, ',' order by c.collector_number collate "C")
               filter (where x.card_id is not null)) as plano_md5,
         count(*) filter (where x.resolution_basis = 'EDITORIAL_RECONCILIATION'
                            and x.resolved_by_user_id = 'fe316458-49dd-44e1-aac0-f4b7604ef8f2'::uuid
                            and x.source_evidence->>'source' = 'POKEMON_TCG_API'
                            and x.source_evidence->>'operation' = '2278'
                            and x.source_evidence->>'external_card_id' = 'me6-' || ltrim(c.collector_number, '0')
                            and x.source_evidence->'national_dex_numbers' = jsonb_build_array(ps.national_dex_number)
                            and x.source_evidence->>'mapping_sha256' = '4b9388e55258a92d8bc523e4630935e299cf5530143deaf4ec91846a9f619563'
                            and x.source_evidence->>'source_name' = (select e->>2 from jsonb_array_elements(p.plan) e
                                                                      where e->>0 = c.collector_number)) as evid_ok,
         max(ps.national_dex_number) filter (where c.collector_number = '057') as d057,
         max(ps.national_dex_number) filter (where c.collector_number = '063') as d063,
         max(ps.national_dex_number) filter (where c.collector_number = '023') as d023,
         max(ps.national_dex_number) filter (where c.collector_number = '034') as d034,
         max(ps.national_dex_number) filter (where c.collector_number = '084') as d084,
         max(ps.national_dex_number) filter (where c.collector_number = '138') as d138,
         max(ps.national_dex_number) filter (where c.collector_number = '141') as d141,
         max(ps.national_dex_number) filter (where c.collector_number = '055') as d055,
         count(*) filter (where c.collector_number collate "C" >= '104' and x.card_id is not null
                            and exists (select 1 from jsonb_array_elements(p.plan) e
                                         where e->>0 = c.collector_number and (e->>1)::int = ps.national_dex_number)) as esp_ok
  from public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id
  left join public.card_primary_species x on x.card_id = c.id
  left join public.pokemon_species ps on ps.id = x.pokemon_species_id
  where c.is_active or x.card_id is not null
) r;
