/*
CI-01B-2 — ROLLBACK da 5410 (proposto; só com autorização; Edge Function desligada). Exige a 5411 desfeita
antes (recusa se a referência municipal tiver linhas) e recusa se houver consulta com CEP guardado (dado do
usuário); linhas só com a janela de contagem (sem dado de localização) são descartadas com a tabela.
Confirmações já gravadas em collector_location permanecem (o titular as perde ao mudar CEP/município).
*/

begin;

do $guard$
begin
  if exists (select 1 from public.geo_br_municipality_point)
     or exists (select 1 from public.collector_postal_check c where c.postal_code is not null) then
    raise exception 'ROLLBACK CI-01B-2 recusado: existem dados (referência municipal ou consulta de CEP com valores)';
  end if;
end
$guard$;

drop trigger if exists trg_collector_location_forget_postal_check on public.collector_location;
drop function if exists public.collector_postal_check_forget();

drop function if exists public.network_distance_between(uuid, uuid);
drop function if exists public.svc_finish_collector_postal_check(uuid, text, integer, text);
drop function if exists public.svc_begin_collector_postal_check(uuid);
drop function if exists public.collector_postal_check_due(boolean, text, text, integer, text, integer, text, timestamptz, timestamptz[], timestamptz);
drop function if exists public.network_distance_band(jsonb);
drop function if exists public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision);
drop function if exists public.network_geo_uncertainty_km(double precision);
drop function if exists public.network_haversine_km(double precision, double precision, double precision, double precision);
drop table if exists public.collector_postal_check;
drop table if exists public.geo_br_municipality_point;

do $chk$
begin
  if to_regclass('public.geo_br_municipality_point') is not null
     or to_regclass('public.collector_postal_check') is not null
     or to_regprocedure('public.svc_begin_collector_postal_check(uuid)') is not null then
    raise exception 'ROLLBACK CI-01B-2: objeto ainda existe';
  end if;
  if to_regclass('public.collector_location') is null or to_regprocedure('public.network_status_for(uuid)') is null then
    raise exception 'ROLLBACK CI-01B-2: 5408/5409 afetadas';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
