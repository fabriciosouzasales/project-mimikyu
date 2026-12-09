/*
ROLLBACK_2278 — desfaz SOMENTE as Primary Species gravadas pela operação 2278 na ME6. GERADO por build_me6.py.
NÃO EXECUTADO. Execução só com autorização expressa, pelo executor (ME6_ROLLBACK_MANIFEST.txt: POST → ROLLBACK → PRE).
Recusa (STOP, nada removido) se:
  - a ME6 não tiver exatamente 114 linhas, todas da operação 2278 e ainda iguais à evidência gravada
    (correção editorial posterior exige decisão, não rollback cego);
  - existir vínculo da Pokédex em exemplar ME6 criado depois da 2278 (dependeria da espécie).
Não toca exemplares, alocações, coleções, locais, vínculos ou catálogo. O registro de auditoria da 2278 em
catalog_admin_action_log permanece (histórico; não há ação de remoção homologada) — a prova do rollback é o
registro do executor e o PRE posterior (me6_sem_especie = true, chaves *_md5 iguais às do POST).
*/
do $r$
declare
  v_ok    integer;
  v_total integer;
  v_t0    timestamptz;
  v_dep   integer;
  v_del   integer;
begin
  select count(*) filter (where x.source_evidence->>'operation' = '2278'
                            and x.resolution_basis = 'EDITORIAL_RECONCILIATION'
                            and x.source_evidence->'national_dex_numbers' = jsonb_build_array(ps.national_dex_number)),
         count(*),
         min(x.created_at)
    into v_ok, v_total, v_t0
  from public.card_primary_species x
  join (public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id) on c.id = x.card_id
  join public.pokemon_species ps on ps.id = x.pokemon_species_id;
  if v_ok <> 114 or v_total <> 114 then
    raise exception 'RB_ESTADO_INESPERADO: % linhas 2278 íntegras de % na ME6', v_ok, v_total;
  end if;

  select count(*) into v_dep
  from public.collection_pokedex_position_assignment a
  join public.collection_allocation ca on ca.id = a.collection_allocation_id
  join public.physical_card pc on pc.id = ca.physical_card_id
  join public.card_variant cv on cv.id = pc.card_variant_id
  join (public.card c join public.card_set s on s.id = c.card_set_id and s.code = 'ME6' join public.card_category cc on cc.id = c.category_id) on c.id = cv.card_id
  where a.assigned_at >= v_t0;
  if v_dep > 0 then
    raise exception 'RB_VINCULOS_DEPENDENTES: % vínculo(s) da Pokédex com cartas ME6 após a 2278', v_dep;
  end if;

  delete from public.card_primary_species x
  using public.card c, public.card_set s
  where c.id = x.card_id and s.id = c.card_set_id and s.code = 'ME6'
    and x.source_evidence->>'operation' = '2278';
  get diagnostics v_del = row_count;
  if v_del <> 114 then
    raise exception 'RB_REMOCAO_PARCIAL: %', v_del;
  end if;
  raise notice 'ROLLBACK_2278_OK %', v_del;
end;
$r$;
