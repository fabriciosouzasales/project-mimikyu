/*
CI-01B-2 / 5411 — PRE SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
5410 instalada, referência municipal vazia, descoberta fechada.
*/

select jsonb_build_object(
  'executor',           current_user,
  'ci01b2_instalada',   to_regclass('public.geo_br_municipality_point') is not null
                        and to_regprocedure('public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision)') is not null,
  'referencia_vazia',   not exists (select 1 from public.geo_br_municipality_point),
  'municipios_5571',    (select count(*) from public.geo_br_municipality) = 5571,
  'descoberta_fechada', not public.network_discovery_open()
) as ci01b2_points_pre;
