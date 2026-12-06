/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5410 - Reconferência privilegiada do CEP e fundação da distância aproximada (CI-01B-2)
Versão......: 1.2 (2026-12-06, CI-01B-2-ROLLING-WINDOW-CORRECTION-01: janela móvel de 24 h por instantes
              das tentativas; 1.1: reserva atômica e esquecimento do CEP; 1.0: CI-01B-2-GEOREFERENCING-01)
Status......: PROPOSTA — NÃO EXECUTADA. Executar só pelo executor (CI01B2_MANIFEST.txt), com
              autorização expressa: PRE (gate) → 5410 → POST (gate). Depende de 5407, 5408 e 5409.
Autor.......: Fabrício Sales / Claude
Contrato....: docs/domain-modeling/connections/ci-01-collector-profile-contract.md §16 (RF-CI-GEO-01)
Objetivo....: (A) caminho PRIVILEGIADO para marcar o CEP como CONFIRMED: só service_role (Edge Function
              confirm-collector-postal-code) executa as duas funções svc_*. svc_begin RESERVA a tentativa
              de forma atômica (trava a localização e o controle do titular; limite RÍGIDO de 5 tentativas
              em qualquer janela MÓVEL de 24 h, contadas na reserva, mesmo que o serviço externo não
              responda); svc_finish
              só registra o resultado da reserva pendente e confirma por compare-and-set (CEP e município
              ainda os consultados e status UNVERIFIED). O titular continua sem poder gravar CONFIRMED.
              Divergente/inexistente exige correção; indisponível (ou reserva sem resultado há mais de
              5 min) tenta de novo após 6 h. Bairro nunca é conferido.
              Minimização: ao apagar a localização ou mudar CEP/município, um gatilho apaga o CEP, o
              município e o resultado guardados (fica só a janela de contagem, sem dado de localização).
              (B) estrutura da referência MUNICIPAL (ponto representativo + área + retângulo envolvente do
              IBGE) e funções internas de distância aproximada em linha reta. A tabela nasce VAZIA: a carga
              é a 5411, gerada só a partir do retrato coletado do IBGE (nenhum valor fabricado). Sem
              referência, a distância é indisponível. Mesmo município nunca vira 0 km (só teto aproximado).
              Precisão por CEP não existe na V1 (sem fonte validada e licenciada; decisão pendente).
Acesso......: duas tabelas novas com RLS, nenhuma política, nenhum privilégio para anon/authenticated.
              svc_* : SECURITY DEFINER, search_path vazio, EXECUTE só para service_role.
              Funções de distância e regras puras: sem EXECUTE para anon/authenticated (uso futuro só por
              funções do CI-04). network_distance_between só calcula para dois titulares com estado
              derivado ACTIVE (elegibilidade calculada, nunca o status gravado) e só marca exibição
              permitida se network_discovery_open() — hoje false.
Não altera..: 5407, 5408 (só a coluna postal_code_status/confirmed_at é escrita pela svc_finish, como
              previsto no contrato do CI-01A), 5409, user_profile, acervo, coleções, Lista de desejos.
================================================================
*/
begin;

set local lock_timeout = '5s';

-- ---------------------------------------------------------------- regras puras (internas, imutáveis)

create function public.network_haversine_km(
  p_lat_a double precision, p_lon_a double precision, p_lat_b double precision, p_lon_b double precision)
returns double precision
language sql
immutable
set search_path = ''
as $fn$
  select 2 * 6371.0088 * asin(least(1::double precision, sqrt(
           power(sin(radians(p_lat_b - p_lat_a) / 2), 2)
           + cos(radians(p_lat_a)) * cos(radians(p_lat_b)) * power(sin(radians(p_lon_b - p_lon_a) / 2), 2))))
$fn$;

-- Raio equivalente da área: incerteza de representar o município inteiro por um ponto.
create function public.network_geo_uncertainty_km(p_area_km2 double precision)
returns double precision
language sql
immutable
set search_path = ''
as $fn$
  select sqrt(p_area_km2 / pi())
$fn$;

create function public.network_distance_classify(
  p_code_a integer, p_lat_a double precision, p_lon_a double precision, p_area_a double precision,
  p_code_b integer, p_lat_b double precision, p_lon_b double precision, p_area_b double precision)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $fn$
declare
  v_d double precision;
  v_u double precision;
begin
  if p_code_a is null or p_code_b is null
     or p_lat_a is null or p_lon_a is null or p_area_a is null
     or p_lat_b is null or p_lon_b is null or p_area_b is null then
    return jsonb_build_object('available', false, 'reason', 'REFERENCE_MISSING');
  end if;
  if p_code_a = p_code_b then
    return jsonb_build_object(
      'available', true, 'relation', 'SAME_MUNICIPALITY', 'precision', 'MUNICIPALITY',
      'distance_km', null,
      'upper_bound_km', round((2 * public.network_geo_uncertainty_km(p_area_a))::numeric, 1),
      'confidence', 'LOW');
  end if;
  v_d := public.network_haversine_km(p_lat_a, p_lon_a, p_lat_b, p_lon_b);
  v_u := public.network_geo_uncertainty_km(p_area_a) + public.network_geo_uncertainty_km(p_area_b);
  return jsonb_build_object(
    'available', true, 'relation', 'DISTINCT_MUNICIPALITIES', 'precision', 'MUNICIPALITY',
    'distance_km', round(v_d::numeric, 1),
    'uncertainty_km', round(v_u::numeric, 1),
    'confidence', case when v_u >= v_d then 'LOW' else 'NORMAL' end);
end
$fn$;

-- Faixa para exibição futura (CI-04): nunca o número. Limiares propostos, revisáveis com D-16.
create function public.network_distance_band(p_estimate jsonb)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case
           when p_estimate is null or not coalesce((p_estimate ->> 'available')::boolean, false) then null
           when p_estimate ->> 'relation' = 'SAME_MUNICIPALITY' then 'SAME_CITY'
           when (p_estimate ->> 'distance_km')::numeric < 25 then 'UP_TO_25'
           when (p_estimate ->> 'distance_km')::numeric < 50 then 'UP_TO_50'
           when (p_estimate ->> 'distance_km')::numeric < 100 then 'UP_TO_100'
           when (p_estimate ->> 'distance_km')::numeric < 250 then 'UP_TO_250'
           else 'OVER_250'
         end
$fn$;

create function public.collector_postal_check_due(
  p_has_location           boolean,
  p_status                 text,
  p_postal_code            text,
  p_municipality_code      integer,
  p_last_postal_code       text,
  p_last_municipality_code integer,
  p_last_result            text,
  p_last_checked_at        timestamptz,
  p_attempts               timestamptz[],
  p_now                    timestamptz)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $fn$
begin
  if not coalesce(p_has_location, false) then
    return jsonb_build_object('due', false, 'reason', 'LOCATION_MISSING');
  end if;
  if p_status = 'CONFIRMED' then
    return jsonb_build_object('due', false, 'reason', 'ALREADY_CONFIRMED');
  end if;
  -- Janela MÓVEL: contam só as tentativas iniciadas nas 24 h anteriores a p_now (exatamente 24 h já
  -- não conta). Uma tentativa de t0 deixa de contar em t0 + 24 h; as demais continuam contando.
  if (select count(*) from unnest(coalesce(p_attempts, '{}'::timestamptz[])) a(t)
       where p_now - a.t < interval '24 hours') >= 5 then
    return jsonb_build_object('due', false, 'reason', 'DAILY_LIMIT');
  end if;
  if p_last_result is null then
    return jsonb_build_object('due', true, 'reason', 'FIRST_CHECK');
  end if;
  if p_last_postal_code is distinct from p_postal_code or p_last_municipality_code is distinct from p_municipality_code then
    return jsonb_build_object('due', true, 'reason', 'VALUES_CHANGED');
  end if;
  if p_last_result in ('MISMATCH', 'NOT_FOUND') then
    return jsonb_build_object('due', false, 'reason', 'NEEDS_CORRECTION');
  end if;
  if p_last_result = 'PENDING' and p_now - p_last_checked_at < interval '5 minutes' then
    return jsonb_build_object('due', false, 'reason', 'IN_PROGRESS');
  end if;
  -- Reserva sem resultado há mais de 5 min (falha depois da reserva) conta como indisponível.
  if p_last_result in ('UNAVAILABLE', 'PENDING') and p_now - p_last_checked_at < interval '6 hours' then
    return jsonb_build_object('due', false, 'reason', 'RETRY_LATER');
  end if;
  return jsonb_build_object('due', true, 'reason', 'RETRY');
end
$fn$;

-- ---------------------------------------------------------------- tabelas

-- Ponto representativo do município (centroide do IBGE, API de malhas v3), área e retângulo envolvente.
-- Nasce vazia; carga pela 5411 a partir do retrato coletado. Dado público, mas sem acesso direto de
-- clientes (o uso é interno; nada de coordenada sai para o navegador).
create table public.geo_br_municipality_point (
  municipality_code integer          not null,
  latitude          double precision not null,
  longitude         double precision not null,
  area_km2          double precision not null,
  bbox_min_lat      double precision not null,
  bbox_max_lat      double precision not null,
  bbox_min_lon      double precision not null,
  bbox_max_lon      double precision not null,
  source            text             not null,
  collected_on      date             not null,
  constraint pk_geo_br_municipality_point primary key (municipality_code),
  constraint fk_geo_br_municipality_point_municipality foreign key (municipality_code)
    references public.geo_br_municipality (code) on update restrict on delete restrict,
  constraint chk_geo_br_municipality_point_source check (source = 'IBGE_MALHAS_V3_CENTROIDE'),
  constraint chk_geo_br_municipality_point_brazil check (
    latitude between -34 and 6 and longitude between -74 and -28 and area_km2 > 0
  ),
  constraint chk_geo_br_municipality_point_bbox check (
    bbox_min_lat <= bbox_max_lat and bbox_min_lon <= bbox_max_lon
    and latitude between bbox_min_lat and bbox_max_lat
    and longitude between bbox_min_lon and bbox_max_lon
  )
);

-- Controle da consulta do CEP por titular: última tentativa (valores consultados, resultado, data) e os
-- instantes das tentativas das últimas 24 h (no máximo 5; janela móvel). Sem a resposta do serviço. Os
-- campos da tentativa ficam nulos depois que a localização é apagada ou muda (gatilho abaixo); os
-- instantes permanecem para o limite não ser contornado e são podados a cada nova reserva.
create table public.collector_postal_check (
  user_id           uuid        not null,
  postal_code       text        null,
  municipality_code integer     null,
  result            text        null,
  checked_at        timestamptz null,
  attempts          timestamptz[] not null default '{}',
  constraint pk_collector_postal_check primary key (user_id),
  constraint fk_collector_postal_check_user foreign key (user_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint chk_collector_postal_check_result check (result in ('PENDING', 'CONFIRMED', 'MISMATCH', 'NOT_FOUND', 'UNAVAILABLE')),
  constraint chk_collector_postal_check_postal_code check (postal_code ~ '^[0-9]{8}$'),
  constraint chk_collector_postal_check_attempt check (
    (postal_code is null) = (municipality_code is null)
    and (postal_code is null) = (result is null)
    and (postal_code is null) = (checked_at is null)
  ),
  constraint chk_collector_postal_check_attempts check (cardinality(attempts) <= 5 and array_position(attempts, null) is null)
);

-- Minimização (P2-2): apagar a localização ou mudar CEP/município esquece a tentativa anterior.
create function public.collector_postal_check_forget()
returns trigger
language plpgsql
set search_path = ''
as $fn$
begin
  if tg_op = 'DELETE'
     or (old.postal_code, old.municipality_code) is distinct from (new.postal_code, new.municipality_code) then
    update public.collector_postal_check c
       set postal_code = null, municipality_code = null, result = null, checked_at = null
     where c.user_id = old.user_id and c.postal_code is not null;
  end if;
  return null;
end
$fn$;

create trigger trg_collector_location_forget_postal_check
  after delete or update of postal_code, municipality_code on public.collector_location
  for each row execute function public.collector_postal_check_forget();

alter table public.geo_br_municipality_point enable row level security;
alter table public.collector_postal_check enable row level security;

revoke all on table public.geo_br_municipality_point from public;
revoke all on table public.geo_br_municipality_point from anon;
revoke all on table public.geo_br_municipality_point from authenticated;
revoke all on table public.collector_postal_check from public;
revoke all on table public.collector_postal_check from anon;
revoke all on table public.collector_postal_check from authenticated;

-- ---------------------------------------------------------------- reconferência privilegiada (service_role)

create function public.svc_begin_collector_postal_check(p_user_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_loc   record;
  v_chk   record;
  v_due   jsonb;
  v_fresh boolean;
  v_n     integer;
begin
  if p_user_id is null then
    raise exception 'INVALID_ARGUMENT' using errcode = '22023';
  end if;
  -- Sem localização: nada a consultar e nada reservado (leitura sem trava primeiro).
  if not exists (select 1 from public.collector_location l where l.user_id = p_user_id) then
    return jsonb_build_object('due', false, 'reason', 'LOCATION_MISSING');
  end if;
  -- Ordem de travas (igual à svc_finish): localização, depois controle. Chamadas concorrentes do mesmo
  -- titular esperam aqui; a decisão e a reserva acontecem com as duas linhas travadas.
  select l.postal_code, l.municipality_code, l.postal_code_status into v_loc
    from public.collector_location l where l.user_id = p_user_id for update;
  if not found then
    return jsonb_build_object('due', false, 'reason', 'LOCATION_MISSING');
  end if;
  insert into public.collector_postal_check (user_id)
  values (p_user_id)
  on conflict on constraint pk_collector_postal_check do nothing;
  get diagnostics v_n = row_count;
  v_fresh := v_n > 0;
  select c.postal_code, c.municipality_code, c.result, c.checked_at, c.attempts
    into v_chk
    from public.collector_postal_check c where c.user_id = p_user_id for update;
  -- Linha recém-criada nesta transação ainda não representa tentativa: janela vazia.
  v_due := public.collector_postal_check_due(
    true, v_loc.postal_code_status, v_loc.postal_code, v_loc.municipality_code,
    v_chk.postal_code, v_chk.municipality_code, v_chk.result, v_chk.checked_at,
    v_chk.attempts, now());
  if not (v_due ->> 'due')::boolean then
    if v_fresh then
      delete from public.collector_postal_check c where c.user_id = p_user_id;
    end if;
    return v_due;
  end if;
  -- Reserva: conta a tentativa agora (vale mesmo se o serviço externo não responder).
  update public.collector_postal_check c
     set postal_code = v_loc.postal_code, municipality_code = v_loc.municipality_code,
         result = 'PENDING', checked_at = now(),
         -- poda as tentativas com 24 h ou mais (mesma regra da decisão) e acrescenta esta reserva
         attempts = array(select a.t from unnest(c.attempts) a(t)
                           where now() - a.t < interval '24 hours' order by a.t) || now()
   where c.user_id = p_user_id;
  return v_due || jsonb_build_object('postal_code', v_loc.postal_code, 'municipality_code', v_loc.municipality_code);
end
$fn$;

create function public.svc_finish_collector_postal_check(
  p_user_id uuid, p_postal_code text, p_municipality_code integer, p_result text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_n      integer;
  v_status text;
begin
  if p_user_id is null or p_municipality_code is null
     or coalesce(p_postal_code, '') !~ '^[0-9]{8}$'
     or p_result is null or p_result not in ('CONFIRMED', 'MISMATCH', 'NOT_FOUND', 'UNAVAILABLE') then
    raise exception 'INVALID_ARGUMENT' using errcode = '22023';
  end if;
  -- Sem localização: nada a registrar (leitura sem trava primeiro).
  if not exists (select 1 from public.collector_location l where l.user_id = p_user_id) then
    return jsonb_build_object('applied', false, 'reason', 'LOCATION_MISSING');
  end if;
  perform 1 from public.collector_location l where l.user_id = p_user_id for update;
  if not found then
    return jsonb_build_object('applied', false, 'reason', 'LOCATION_MISSING');
  end if;
  -- Só registra o resultado da reserva pendente com os mesmos valores (sem reserva, nada é gravado).
  update public.collector_postal_check c
     set result = p_result, checked_at = now()
   where c.user_id = p_user_id
     and c.result = 'PENDING'
     and c.postal_code = p_postal_code
     and c.municipality_code = p_municipality_code;
  get diagnostics v_n = row_count;
  if v_n = 0 then
    return jsonb_build_object('applied', false, 'reason', 'NO_RESERVATION');
  end if;

  v_n := 0;
  if p_result = 'CONFIRMED' then
    -- compare-and-set: só confirma o que foi consultado e ainda está gravado.
    update public.collector_location l
       set postal_code_status = 'CONFIRMED', postal_code_confirmed_at = now()
     where l.user_id = p_user_id
       and l.postal_code = p_postal_code
       and l.municipality_code = p_municipality_code
       and l.postal_code_status = 'UNVERIFIED';
    get diagnostics v_n = row_count;
  end if;
  select l.postal_code_status into v_status from public.collector_location l where l.user_id = p_user_id;
  return jsonb_build_object(
    'applied', v_n > 0,
    'result', p_result,
    'status', v_status,
    'reason', case when p_result = 'CONFIRMED' and v_n = 0 and v_status <> 'CONFIRMED' then 'STALE' end);
end
$fn$;

-- ---------------------------------------------------------------- distância entre titulares (interna)

create function public.network_distance_between(p_user_a uuid, p_user_b uuid)
returns jsonb
language plpgsql
stable
set search_path = ''
as $fn$
declare
  v_code_a integer;
  v_code_b integer;
  v_pa     public.geo_br_municipality_point%rowtype;
  v_pb     public.geo_br_municipality_point%rowtype;
  v_est    jsonb;
  v_show   boolean;
begin
  if p_user_a is null or p_user_b is null or p_user_a = p_user_b then
    return jsonb_build_object('available', false, 'reason', 'INVALID_PAIR', 'display_allowed', false);
  end if;
  -- Elegibilidade CALCULADA (estado derivado), nunca o status gravado.
  if public.network_status_for(p_user_a) ->> 'status' is distinct from 'ACTIVE'
     or public.network_status_for(p_user_b) ->> 'status' is distinct from 'ACTIVE' then
    return jsonb_build_object('available', false, 'reason', 'NOT_PARTICIPATING', 'display_allowed', false);
  end if;
  select l.municipality_code into v_code_a from public.collector_location l where l.user_id = p_user_a;
  select l.municipality_code into v_code_b from public.collector_location l where l.user_id = p_user_b;
  if v_code_a is null or v_code_b is null then
    return jsonb_build_object('available', false, 'reason', 'LOCATION_MISSING', 'display_allowed', false);
  end if;
  select * into v_pa from public.geo_br_municipality_point p where p.municipality_code = v_code_a;
  select * into v_pb from public.geo_br_municipality_point p where p.municipality_code = v_code_b;
  v_est := public.network_distance_classify(
    v_code_a, v_pa.latitude, v_pa.longitude, v_pa.area_km2,
    v_code_b, v_pb.latitude, v_pb.longitude, v_pb.area_km2);
  v_show := public.network_discovery_open() and coalesce((v_est ->> 'available')::boolean, false);
  return v_est || jsonb_build_object(
    'display_allowed', v_show,
    'display_band', case when v_show then public.network_distance_band(v_est) end);
end
$fn$;

-- ---------------------------------------------------------------- privilégios

revoke all on function public.network_haversine_km(double precision, double precision, double precision, double precision) from public;
revoke all on function public.network_haversine_km(double precision, double precision, double precision, double precision) from anon;
revoke all on function public.network_haversine_km(double precision, double precision, double precision, double precision) from authenticated;
revoke all on function public.network_geo_uncertainty_km(double precision) from public;
revoke all on function public.network_geo_uncertainty_km(double precision) from anon;
revoke all on function public.network_geo_uncertainty_km(double precision) from authenticated;
revoke all on function public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision) from public;
revoke all on function public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision) from anon;
revoke all on function public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision) from authenticated;
revoke all on function public.network_distance_band(jsonb) from public;
revoke all on function public.network_distance_band(jsonb) from anon;
revoke all on function public.network_distance_band(jsonb) from authenticated;
revoke all on function public.collector_postal_check_due(boolean, text, text, integer, text, integer, text, timestamptz, timestamptz[], timestamptz) from public;
revoke all on function public.collector_postal_check_due(boolean, text, text, integer, text, integer, text, timestamptz, timestamptz[], timestamptz) from anon;
revoke all on function public.collector_postal_check_due(boolean, text, text, integer, text, integer, text, timestamptz, timestamptz[], timestamptz) from authenticated;
revoke all on function public.network_distance_between(uuid, uuid) from public;
revoke all on function public.network_distance_between(uuid, uuid) from anon;
revoke all on function public.network_distance_between(uuid, uuid) from authenticated;
revoke all on function public.collector_postal_check_forget() from public;
revoke all on function public.collector_postal_check_forget() from anon;
revoke all on function public.collector_postal_check_forget() from authenticated;
revoke all on function public.svc_begin_collector_postal_check(uuid) from public;
revoke all on function public.svc_begin_collector_postal_check(uuid) from anon;
revoke all on function public.svc_begin_collector_postal_check(uuid) from authenticated;
grant execute on function public.svc_begin_collector_postal_check(uuid) to service_role;
revoke all on function public.svc_finish_collector_postal_check(uuid, text, integer, text) from public;
revoke all on function public.svc_finish_collector_postal_check(uuid, text, integer, text) from anon;
revoke all on function public.svc_finish_collector_postal_check(uuid, text, integer, text) from authenticated;
grant execute on function public.svc_finish_collector_postal_check(uuid, text, integer, text) to service_role;

-- ---------------------------------------------------------------- postcheck interno (V09)

do $chk$
begin
  if (select count(*) from pg_catalog.pg_class c
       where c.oid in ('public.geo_br_municipality_point'::regclass, 'public.collector_postal_check'::regclass)
         and c.relrowsecurity) <> 2
     or exists (select 1 from pg_catalog.pg_policies p
                 where p.schemaname = 'public' and p.tablename in ('geo_br_municipality_point', 'collector_postal_check')) then
    raise exception 'CI-01B-2 5410: RLS ou política inesperada';
  end if;
  if (select count(*) from pg_catalog.pg_proc p
       where p.oid in (to_regprocedure('public.svc_begin_collector_postal_check(uuid)'), to_regprocedure('public.svc_finish_collector_postal_check(uuid, text, integer, text)'))
         and p.prosecdef and p.proconfig = array['search_path=""']) <> 2 then
    raise exception 'CI-01B-2 5410: função de serviço sem SECURITY DEFINER/search_path';
  end if;
  if exists (select 1 from pg_catalog.pg_proc p
              where p.oid in (to_regprocedure('public.network_haversine_km(double precision, double precision, double precision, double precision)'), to_regprocedure('public.network_geo_uncertainty_km(double precision)'), to_regprocedure('public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision)'), to_regprocedure('public.network_distance_band(jsonb)'), to_regprocedure('public.collector_postal_check_due(boolean, text, text, integer, text, integer, text, timestamptz, timestamptz[], timestamptz)'), to_regprocedure('public.network_distance_between(uuid, uuid)'), to_regprocedure('public.collector_postal_check_forget()'))
                and (p.prosecdef or p.proconfig is distinct from array['search_path=""'])) then
    raise exception 'CI-01B-2 5410: função interna com privilégio elevado ou search_path aberto';
  end if;
  if exists (select 1 from public.geo_br_municipality_point) or exists (select 1 from public.collector_postal_check) then
    raise exception 'CI-01B-2 5410: dado inesperado após a criação';
  end if;
  if public.network_discovery_open() then
    raise exception 'CI-01B-2 5410: descoberta aberta';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
