/*
CI-01B-2 / 5411 — POST SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Contagem, códigos íntegros, somas de conferência (coordenadas, área, retângulo), exceções sem ponto,
caso de referência Maceió × Arapiraca lido da tabela (esperado 104.985 km ± 0.5, incerteza 23.222 km ± 0.5,
calculado da própria coleta), referência ausente para a exceção, tabela ainda fechada a clientes.
*/

select jsonb_build_object(
  'executor',            current_user,
  'contagem',            (select count(*) from public.geo_br_municipality_point) = 5570,
  'codigos_integros',    (select count(*) from public.geo_br_municipality_point p
                           join public.geo_br_municipality m on m.code = p.municipality_code
                          where p.municipality_code / 100000 = m.federative_unit_code) = 5570,
  'soma_conferencia',    (select sum(round(p.latitude::numeric, 4) + round(p.longitude::numeric, 4)) from public.geo_br_municipality_point p) = -349241.6064,
  'soma_area',           (select sum(round(p.area_km2::numeric, 3)) from public.geo_br_municipality_point p) = 8497331.902,
  'soma_retangulo',      (select sum(round(p.bbox_min_lat::numeric, 4) + round(p.bbox_max_lat::numeric, 4)
                                   + round(p.bbox_min_lon::numeric, 4) + round(p.bbox_max_lon::numeric, 4))
                            from public.geo_br_municipality_point p) = -698467.5417,
  'excecoes_sem_ponto',  not exists (select 1 from public.geo_br_municipality_point p where p.municipality_code in (5101837)),
  'fonte_unica',         not exists (select 1 from public.geo_br_municipality_point p where p.source <> 'IBGE_MALHAS_V3_CENTROIDE'),
  'distancia_referencia', (select abs((e ->> 'distance_km')::numeric - 104.985) <= 0.5
                                  and abs((e ->> 'uncertainty_km')::numeric - 23.222) <= 0.5
                                  and e ->> 'relation' = 'DISTINCT_MUNICIPALITIES'
                                  and e ->> 'precision' = 'MUNICIPALITY'
                             from (select public.network_distance_classify(a.municipality_code, a.latitude, a.longitude, a.area_km2,
                                                                           b.municipality_code, b.latitude, b.longitude, b.area_km2) as e
                                     from public.geo_br_municipality_point a, public.geo_br_municipality_point b
                                    where a.municipality_code = 2704302 and b.municipality_code = 2700300) x) is true,
  'excecao_sem_distancia', (select public.network_distance_classify(m.code, p.latitude, p.longitude, p.area_km2,
                                    r.municipality_code, r.latitude, r.longitude, r.area_km2) ->> 'reason'
                            from public.geo_br_municipality m
                            left join public.geo_br_municipality_point p on p.municipality_code = m.code
                            join public.geo_br_municipality_point r on r.municipality_code = 2704302
                           where m.code = 5101837) is not distinct from 'REFERENCE_MISSING',
  'tabela_fechada',      not pg_catalog.has_table_privilege('authenticated', 'public.geo_br_municipality_point', 'SELECT')
                         and not pg_catalog.has_table_privilege('anon', 'public.geo_br_municipality_point', 'SELECT'),
  'descoberta_fechada',  not public.network_discovery_open()
) as ci01b2_points_post;
