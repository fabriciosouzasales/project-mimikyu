/*
CI-01B-2 — RETRATO DE HOMOLOGAÇÃO, SOMENTE LEITURA (um SELECT, modo gate). PROPOSTA — NÃO EXECUTADA.
Antes e depois de cada passo da homologação (Gate 5B/5C). Devolve só contagens agregadas e booleanos de
invariante: nenhum CEP, município, bairro, coordenada, identificador ou data de usuário.
PASS = todos os booleanos true (as contagens são evidência, comparadas entre o antes e o depois).
*/

select jsonb_build_object(
  'executor',                 current_user,
  'localizacoes',             (select count(*) from public.collector_location),
  'localizacoes_confirmadas', (select count(*) from public.collector_location l where l.postal_code_status = 'CONFIRMED'),
  'controles',                (select count(*) from public.collector_postal_check),
  'controles_com_tentativa',  (select count(*) from public.collector_postal_check c where c.result is not null),
  'resultados',               coalesce((select jsonb_object_agg(x.result, x.n)
                                          from (select c.result, count(*) as n from public.collector_postal_check c
                                                 where c.result is not null group by c.result) x), '{}'::jsonb),
  'tentativas_24h',           (select coalesce(sum((select count(*) from unnest(c.attempts) a(t) where now() - a.t < interval '24 hours')), 0)
                                 from public.collector_postal_check c),
  'max_tentativas_24h',       (select coalesce(max((select count(*) from unnest(c.attempts) a(t) where now() - a.t < interval '24 hours')), 0)
                                 from public.collector_postal_check c),
  'limite_respeitado',        not exists (select 1 from public.collector_postal_check c
                                           where (select count(*) from unnest(c.attempts) a(t) where now() - a.t < interval '24 hours') > 5),
  'sem_cep_orfao',            not exists (select 1 from public.collector_postal_check c
                                           where c.postal_code is not null
                                             and not exists (select 1 from public.collector_location l where l.user_id = c.user_id)),
  'participacoes',            (select count(*) from public.network_participation),
  'descoberta_fechada',       not public.network_discovery_open(),
  'referencia_municipal',     (select count(*) from public.geo_br_municipality_point) = 5570
) as ci01b2_homolog_state;
