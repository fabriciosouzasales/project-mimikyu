/*
ME6-SPECIES-RECOVERY-02 — DIAGNÓSTICO DA IMPORTAÇÃO, SOMENTE LEITURA (um SELECT, modo read). GERADO por build_me6.py.
Finalidade: (1) provar, pelos dados do job, se a ME6 chegou sem dexId e quantas cartas Pokémon o job gerou;
(2) listar todos os Sets com cobertura de Primary Species incompleta (mesma vulnerabilidade), com a fonte e o
número de linhas com dexId do job mais recente. Devolve só contagens, códigos e datas — nenhum dado de usuário.
*/
select jsonb_build_object(
  'executor', current_user,
  'somente_leitura', true,
  'leitura_enxerga_catalogo', (select count(*) from public.card c join public.card_set s on s.id = c.card_set_id where s.code = 'ME6') > 0,
  'me6_jobs', (
    select coalesce(jsonb_agg(jsonb_build_object(
             'job', j.id, 'source', j.source, 'status', j.status, 'external_set_id', j.external_set_id,
             'criado_em', j.created_at, 'total_rows', j.total_rows, 'inserted_rows', j.inserted_rows,
             'linhas', (select count(*) from public.catalog_import_row r where r.job_id = j.id),
             'linhas_com_chave_dexid', (select count(*) from public.catalog_import_row r where r.job_id = j.id and r.raw_data ? 'dexId'),
             'linhas_dexid_preenchido', (select count(*) from public.catalog_import_row r where r.job_id = j.id
                                           and jsonb_typeof(r.raw_data->'dexId') = 'array' and jsonb_array_length(r.raw_data->'dexId') > 0),
             'cartas_pokemon_resultantes', (select count(distinct r.resulting_card_id) from public.catalog_import_row r
                                              join public.card c on c.id = r.resulting_card_id
                                              join public.card_category cc on cc.id = c.category_id
                                             where r.job_id = j.id and cc.code = 'POKEMON'))
           order by j.created_at), '[]'::jsonb)
    from public.catalog_import_job j join public.card_set s on s.id = j.card_set_id where s.code = 'ME6'),
  'sets_incompletos', (
    select coalesce(jsonb_agg(jsonb_build_object(
             'set', q.code, 'pokemon', q.pokemon, 'com_especie', q.com_especie,
             'ultimo_job_source', (select j.source from public.catalog_import_job j where j.card_set_id = q.id order by j.created_at desc limit 1),
             'ultimo_job_dexid', (select count(*) from public.catalog_import_row r where r.job_id =
                                   (select j.id from public.catalog_import_job j where j.card_set_id = q.id order by j.created_at desc limit 1)
                                   and jsonb_typeof(r.raw_data->'dexId') = 'array' and jsonb_array_length(r.raw_data->'dexId') > 0))
           order by q.code), '[]'::jsonb)
    from (select s.id, s.code,
                 count(*) filter (where cc.code = 'POKEMON') as pokemon,
                 count(x.card_id) filter (where cc.code = 'POKEMON') as com_especie
            from public.card c join public.card_set s on s.id = c.card_set_id
            join public.card_category cc on cc.id = c.category_id
            left join public.card_primary_species x on x.card_id = c.id
           where c.is_active
           group by s.id, s.code) q
    where q.pokemon > q.com_especie),
  'sets_completos', (
    select count(*) from (select s.id from public.card c join public.card_set s on s.id = c.card_set_id
                            join public.card_category cc on cc.id = c.category_id
                            left join public.card_primary_species x on x.card_id = c.id
                           where c.is_active and cc.code = 'POKEMON'
                           group by s.id having count(*) = count(x.card_id)) z)
) as me6_diagnostico;
