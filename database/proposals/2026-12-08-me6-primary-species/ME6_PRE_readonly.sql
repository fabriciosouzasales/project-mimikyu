/*
ME6-SPECIES-RECOVERY-02 — PRE, SOMENTE LEITURA (um SELECT, modo gate). GERADO por build_me6.py.
Todo booleano do topo precisa ser true. As chaves *_md5 são comparadas pelo executor com o gate seguinte
(POST na aplicação; PRE de novo após o rollback): catálogo ME6, Primary Species fora da ME6, exemplares,
alocações, vínculos da Pokédex, bolsos, coleções, locais, funções 5204/5208/6114–6116/6119 e gatilhos.
'nomes_divergentes' lista número, nome no catálogo e nome da fonte quando o gate G2 reprovaria; as equivalências
editoriais exatas (me6_name_equivalences.tsv: só 023 e 119) não contam como divergência e precisam ser todas usadas.
*/
select jsonb_build_object(
  'executor', current_user,
  'me6_unico', (select count(*) from public.card_set s where s.code = 'ME6') = 1,
  'me6_pokemon_114', (select count(*) from public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id where c.is_active and cc.code = 'POKEMON') = 114,
  'me6_cartas_ativas', (select count(*) from public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id where c.is_active),
  'regressao_precondicoes', (
    select jsonb_object_agg(t.num, jsonb_build_object(
             'livres', (select count(*) from public.physical_card pc join public.card_variant cv on cv.id = pc.card_variant_id
                         join (public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id) on c.id = cv.card_id
                         where c.is_active and c.collector_number = t.num
                           and not exists (select 1 from public.collection_allocation ca where ca.physical_card_id = pc.id)),
             'em_outra_colecao', (select count(*) from public.physical_card pc join public.card_variant cv on cv.id = pc.card_variant_id
                         join (public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id) on c.id = cv.card_id
                         join public.collection_allocation ca on ca.physical_card_id = pc.id
                         where c.is_active and c.collector_number = t.num),
             'pokedex_com_posicao', (select count(distinct col.id) from public.collection col
                         join public.collection_reference cr on cr.collection_id = col.id and cr.reference_kind = 'POKEDEX'
                         join public.collection_pokedex_reference cpr on cpr.collection_reference_id = cr.id
                         join public.pokedex_position pp on pp.pokedex_id = cpr.pokedex_id
                         join public.pokemon_species ps on ps.id = pp.species_id and ps.national_dex_number = t.dex
                         where col.lifecycle_status = 'ACTIVE' and col.mode = 'REFERENCE_BASED'
                           and exists (select 1 from public.inventory i join public.physical_card pc on pc.inventory_id = i.id
                                        join public.card_variant cv on cv.id = pc.card_variant_id
                                        join (public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id) on c.id = cv.card_id
                                        where i.owner_user_id = col.owner_user_id and c.collector_number = t.num))))
    from (values ('057', 31), ('063', 491)) as t(num, dex)),
  'plano_integro', m.linhas = 114 and m.nums = 114 and m.plano_md5 = '14f6450e16323edd6236e171bd6a0e74',
  'plano_cartas_unicas', m.cartas_ok = 114,
  'plano_especies_existem', m.especies_ok = 114,
  'nomes_conferem', jsonb_array_length(m.divergentes) = 0,
  'equivalencias_exatas', m.equivalencias = 2 and jsonb_array_length(p.eq) = 2,
  'nomes_divergentes', m.divergentes,
  'sem_pokemon_fora_do_plano', not exists (select 1 from public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id where c.is_active and cc.code = 'POKEMON'
                                  and not exists (select 1 from jsonb_array_elements(p.plan) e where e->>0 = c.collector_number)),
  'me6_sem_especie', not exists (select 1 from public.card_primary_species x join public.card c on c.id = x.card_id
                                   join public.card_set s on s.id = c.card_set_id where s.code = 'ME6'),
  'writer_presente', to_regprocedure('public.admin_resolve_card_primary_species(uuid, uuid, jsonb)') is not null,
  'leituras_pokedex_presentes',
    to_regprocedure('public.get_my_pokedex_link_candidates(uuid, uuid, text, text, integer, integer)') is not null
    and to_regprocedure('public.get_my_pokedex_positions(uuid, text, text, integer, integer)') is not null,
  'admin_presente', exists (select 1 from public.admin_user a where a.id = 'fe316458-49dd-44e1-aac0-f4b7604ef8f2'::uuid),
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
) as me6_pre
from (select '[["001",214,"Heracross"],["002",283,"Surskit"],["003",284,"Masquerain"],["004",331,"Cacnea"],["005",332,"Cacturne"],["006",415,"Combee"],["007",416,"Vespiquen"],["008",492,"Shaymin"],["009",640,"Virizion"],["010",767,"Wimpod"],["011",768,"Mega Golisopod ex"],["012",906,"Sprigatito"],["013",907,"Floragato"],["014",908,"Meowscarada ex"],["015",928,"Smoliv"],["016",929,"Dolliv"],["017",930,"Arboliva"],["018",58,"Growlithe"],["019",59,"Arcanine"],["020",126,"Magmar"],["021",467,"Magmortar"],["022",324,"Torkoal"],["023",479,"Heat Rotom ex"],["024",631,"Heatmor"],["025",226,"Mantine"],["026",382,"Kyogre"],["027",592,"Frillish"],["028",593,"Jellicent"],["029",746,"Wishiwashi ex"],["030",125,"Electabuzz"],["031",466,"Electivire"],["032",135,"Jolteon"],["033",243,"Raikou ex"],["034",479,"Rotom"],["035",642,"Thundurus"],["036",871,"Pincurchin"],["037",921,"Pawmi"],["038",922,"Pawmo"],["039",923,"Pawmot"],["040",940,"Wattrel"],["041",941,"Kilowattrel"],["042",1008,"Miraidon"],["043",96,"Drowzee"],["044",97,"Hypno"],["045",487,"Giratina"],["046",622,"Golett"],["047",623,"Mega Golurk ex"],["048",905,"Enamorus"],["049",27,"Sandshrew"],["050",28,"Sandslash"],["051",95,"Onix"],["052",208,"Steelix"],["053",383,"Groudon"],["054",645,"Landorus"],["055",29,"Nidoran♀"],["056",30,"Nidorina"],["057",31,"Nidoqueen"],["058",167,"Spinarak"],["059",168,"Ariados"],["060",302,"Sableye"],["061",318,"Carvanha"],["062",319,"Sharpedo"],["063",491,"Darkrai"],["064",509,"Purrloin"],["065",510,"Liepard"],["066",570,"Zorua"],["067",571,"Zoroark ex"],["068",686,"Inkay"],["069",687,"Mega Malamar ex"],["070",877,"Morpeko"],["071",893,"Zarude"],["072",621,"Druddigon"],["073",782,"Jangmo-o"],["074",783,"Hakamo-o"],["075",784,"Kommo-o"],["076",967,"Cyclizar"],["077",128,"Tauros"],["078",133,"Eevee"],["079",225,"Delibird"],["080",298,"Azurill"],["081",333,"Swablu"],["082",334,"Altaria"],["083",352,"Kecleon"],["084",384,"Mega Rayquaza ex"],["085",641,"Tornadus"],["086",661,"Fletchling"],["087",662,"Fletchinder"],["088",663,"Talonflame ex"],["104",284,"Masquerain"],["105",906,"Sprigatito"],["106",58,"Growlithe"],["107",467,"Magmortar"],["108",466,"Electivire"],["109",871,"Pincurchin"],["110",905,"Enamorus"],["111",383,"Groudon"],["112",570,"Zorua"],["113",686,"Inkay"],["114",133,"Eevee"],["115",298,"Azurill"],["116",334,"Altaria"],["117",352,"Kecleon"],["118",768,"Mega Golisopod ex"],["119",479,"Heat Rotom ex"],["120",746,"Wishiwashi ex"],["121",243,"Raikou ex"],["122",623,"Mega Golurk ex"],["123",687,"Mega Malamar ex"],["124",663,"Talonflame ex"],["135",768,"Mega Golisopod ex"],["136",243,"Raikou ex"],["137",623,"Mega Golurk ex"],["138",384,"Mega Rayquaza ex"],["141",384,"Mega Rayquaza ex"]]'::jsonb as plan, '[["023","Rotom Calor ex","Heat Rotom ex",479],["119","Rotom Calor ex","Heat Rotom ex",479]]'::jsonb as eq) p
cross join lateral (
  select count(*) as linhas,
         count(distinct e->>0) as nums,
         count(*) filter (where k.n = 1) as cartas_ok,
         count(ps.id) as especies_ok,
         coalesce(jsonb_agg(jsonb_build_array(e->>0, k.cname, e->>2) order by e->>0)
                    filter (where k.n = 1 and regexp_replace(lower(k.cname), '[[:space:].:''’-]', '', 'g') <> regexp_replace(lower(e->>2), '[[:space:].:''’-]', '', 'g')
                              and not exists (select 1 from jsonb_array_elements(p.eq) q where q->>0 = e->>0 and q->>1 = k.cname and q->>2 = e->>2 and (q->>3)::int = (e->>1)::int)),
                  '[]'::jsonb) as divergentes,
         count(*) filter (where k.n = 1 and regexp_replace(lower(k.cname), '[[:space:].:''’-]', '', 'g') <> regexp_replace(lower(e->>2), '[[:space:].:''’-]', '', 'g')
                            and exists (select 1 from jsonb_array_elements(p.eq) q where q->>0 = e->>0 and q->>1 = k.cname and q->>2 = e->>2 and (q->>3)::int = (e->>1)::int)) as equivalencias,
         md5(string_agg((e->>0) || ':' || (e->>1), ',' order by (e->>0) collate "C")) as plano_md5
  from jsonb_array_elements(p.plan) e
  left join lateral (select count(*) as n, min(c.name) as cname from public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id
                      where c.is_active and cc.code = 'POKEMON' and c.collector_number = e->>0) k on true
  left join public.pokemon_species ps on ps.national_dex_number = (e->>1)::int
) m;
