"""CI-01B-2 — gerador determinístico do pacote de reconferência do CEP e distância aproximada.

Gera, a partir deste arquivo e de web/lib/network/geo-vectors.json (mesmos vetores dos testes TS):
  5410_create_postal_check_and_geo_distance.sql   reconferência privilegiada do CEP + estrutura de
                                                  referência municipal + funções de distância (internas)
  CI01B2_PRE_readonly.sql / CI01B2_POST_readonly.sql   gates (um SELECT cada)
  5904_validate_ci01b2_geo.sql                    validação em transação somente leitura (sentinela C1COK)
  ROLLBACK_5410.sql
  CI01B2_MANIFEST.txt / CI01B2_VALIDATION_MANIFEST.txt
Se existir source/ibge_centroides_municipios.csv (coletado por source/Get-IbgeMunicipalityCentroids.ps1,
com o relatório source/ibge_centroides_relatorio.json), reconcilia código a código com a referência
canônica e a lista de exceções autorizadas e gera 5411, PRE/POST, rollback e CI01B2_POINTS_MANIFEST.txt;
sem o arquivo, a carga fica pendente (nenhum valor é fabricado).
Executar a partir desta pasta: python build_ci01b2.py [--points <csv>] [--out <dir>]
(conferir: python static_check_ci01b2.py)
"""
import csv
import hashlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
REL = "database\\proposals\\2026-12-06-ci-01b-2-georeferencing\\"
VECTORS = os.path.join(REPO, "web", "lib", "network", "geo-vectors.json")
IBGE_MUNICIPALITIES = os.path.join(REPO, "database", "proposals", "2026-12-05-ci-01a-collector-location", "source", "ibge_municipios_2026-12-05.csv")
POINTS_CSV = os.path.join(HERE, "source", "ibge_centroides_municipios.csv")
EXPECTED_MUNICIPALITIES = 5571
RESULTS = ["CONFIRMED", "MISMATCH", "NOT_FOUND", "UNAVAILABLE"]

SVC_FUNCS = [
    "public.svc_begin_collector_postal_check(uuid)",
    "public.svc_finish_collector_postal_check(uuid, text, integer, text)",
]
INTERNAL_FUNCS = [
    "public.network_haversine_km(double precision, double precision, double precision, double precision)",
    "public.network_geo_uncertainty_km(double precision)",
    "public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision)",
    "public.network_distance_band(jsonb)",
    "public.collector_postal_check_due(boolean, text, text, integer, text, integer, text, timestamptz, timestamptz[], timestamptz)",
    "public.network_distance_between(uuid, uuid)",
    "public.collector_postal_check_forget()",
]
TABLES = ["geo_br_municipality_point", "collector_postal_check"]


def q(s):
    return "'" + str(s).replace("'", "''") + "'"


def lit(v):
    return "null" if v is None else q(v)


HEADER = """/*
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
"""


def build_5410():
    internal_revokes = "".join(
        f"revoke all on function {f} from public;\nrevoke all on function {f} from anon;\nrevoke all on function {f} from authenticated;\n"
        for f in INTERNAL_FUNCS)
    svc_grants = "".join(
        f"revoke all on function {f} from public;\nrevoke all on function {f} from anon;\nrevoke all on function {f} from authenticated;\ngrant execute on function {f} to service_role;\n"
        for f in SVC_FUNCS)
    table_revokes = "".join(
        f"revoke all on table public.{t} from {r};\n" for t in TABLES for r in ("public", "anon", "authenticated"))
    return HEADER + f"""begin;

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
  if (select count(*) from unnest(coalesce(p_attempts, '{{}}'::timestamptz[])) a(t)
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
  attempts          timestamptz[] not null default '{{}}',
  constraint pk_collector_postal_check primary key (user_id),
  constraint fk_collector_postal_check_user foreign key (user_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint chk_collector_postal_check_result check (result in ('PENDING', 'CONFIRMED', 'MISMATCH', 'NOT_FOUND', 'UNAVAILABLE')),
  constraint chk_collector_postal_check_postal_code check (postal_code ~ '^[0-9]{{8}}$'),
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

{table_revokes}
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
     or coalesce(p_postal_code, '') !~ '^[0-9]{{8}}$'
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

{internal_revokes}{svc_grants}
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
       where p.oid in ({", ".join(f"to_regprocedure('{f}')" for f in SVC_FUNCS)})
         and p.prosecdef and p.proconfig = array['search_path=""']) <> 2 then
    raise exception 'CI-01B-2 5410: função de serviço sem SECURITY DEFINER/search_path';
  end if;
  if exists (select 1 from pg_catalog.pg_proc p
              where p.oid in ({", ".join(f"to_regprocedure('{f}')" for f in INTERNAL_FUNCS)})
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
"""


PRE = """/*
CI-01B-2 — PRE SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Nada da 5410 existe; 5407, 5408 e 5409 presentes; descoberta fechada; papel pode criar.
*/

select jsonb_build_object(
  'executor',            current_user,
  'objetos_ausentes',    to_regclass('public.geo_br_municipality_point') is null
                         and to_regclass('public.collector_postal_check') is null
                         and to_regprocedure('public.svc_begin_collector_postal_check(uuid)') is null
                         and to_regprocedure('public.network_distance_between(uuid, uuid)') is null
                         and to_regprocedure('public.collector_postal_check_forget()') is null
                         and not exists (select 1 from pg_catalog.pg_trigger t
                                          where t.tgrelid = 'public.collector_location'::regclass and not t.tgisinternal),
  'dependencias',        to_regclass('public.geo_br_municipality') is not null
                         and to_regclass('public.collector_location') is not null
                         and to_regprocedure('public.network_status_for(uuid)') is not null
                         and to_regprocedure('public.network_discovery_open()') is not null,
  'service_role_existe', exists (select 1 from pg_catalog.pg_roles r where r.rolname = 'service_role'),
  'descoberta_fechada',  not public.network_discovery_open(),
  'pode_criar',          pg_catalog.has_schema_privilege(current_user, 'public', 'CREATE')
) as ci01b2_pre;
"""


def build_post():
    deny_tables = "\n                            and ".join(
        f"not pg_catalog.has_table_privilege('{r}', 'public.{t}', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')"
        for t in TABLES for r in ("anon", "authenticated"))
    svc_exec = "\n                            and ".join(
        f"pg_catalog.has_function_privilege('service_role', '{f}', 'EXECUTE') and not pg_catalog.has_function_privilege('authenticated', '{f}', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', '{f}', 'EXECUTE')"
        for f in SVC_FUNCS)
    internal_exec = "\n                            and ".join(
        f"not pg_catalog.has_function_privilege('authenticated', '{f}', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', '{f}', 'EXECUTE')"
        for f in INTERNAL_FUNCS)
    return f"""/*
CI-01B-2 — POST SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Tabelas fechadas e vazias; svc_* só para service_role; funções de distância sem EXECUTE para clientes;
descoberta fechada; 5408 e 5409 com as funções do titular intactas.
*/

select jsonb_build_object(
  'executor',              current_user,
  'tabelas_rls',           (select count(*) from pg_catalog.pg_class c
                             where c.oid in ('public.geo_br_municipality_point'::regclass, 'public.collector_postal_check'::regclass)
                               and c.relrowsecurity) = 2
                           and not exists (select 1 from pg_catalog.pg_policies p
                                            where p.schemaname = 'public' and p.tablename in ('geo_br_municipality_point', 'collector_postal_check')),
  'tabelas_fechadas',      {deny_tables},
  'tabelas_vazias',        not exists (select 1 from public.geo_br_municipality_point)
                           and not exists (select 1 from public.collector_postal_check),
  'servico_seguro',        (select count(*) from pg_catalog.pg_proc p
                             where p.oid in ({", ".join(f"to_regprocedure('{f}')" for f in SVC_FUNCS)})
                               and p.prosecdef and p.proconfig = array['search_path=""']) = 2,
  'execucao_servico',      {svc_exec},
  'execucao_interna',      {internal_exec},
  'internas_comuns',       (select count(*) from pg_catalog.pg_proc p
                             where p.oid in ({", ".join(f"to_regprocedure('{f}')" for f in INTERNAL_FUNCS)})
                               and not p.prosecdef and p.proconfig = array['search_path=""']) = {len(INTERNAL_FUNCS)},
  'gatilho_esquecimento',  (select count(*) from pg_catalog.pg_trigger t
                             where t.tgrelid = 'public.collector_location'::regclass and not t.tgisinternal
                               and t.tgname = 'trg_collector_location_forget_postal_check' and t.tgenabled = 'O'
                               and t.tgfoid = to_regprocedure('public.collector_postal_check_forget()')) = 1,
  'descoberta_fechada',    not public.network_discovery_open(),
  'titular_intacto',       (select count(*) from pg_catalog.pg_proc p
                             where p.oid in (to_regprocedure('public.set_my_collector_location(integer, integer, text, text)'),
                                             to_regprocedure('public.get_my_network_status()'),
                                             to_regprocedure('public.activate_my_network_participation()'))) = 3
                           and not pg_catalog.has_table_privilege('authenticated', 'public.collector_location', 'SELECT')
) as ci01b2_post;
"""


def build_5904():
    v = json.load(open(VECTORS, encoding="utf-8"))
    P = v["points"]
    lines = []

    def pt(k):
        if k is None:
            return "null::integer, null::double precision, null::double precision, null::double precision"
        p = P[k]
        return f"{p['municipalityCode']}, {p['latitude']}::double precision, {p['longitude']}::double precision, {p['areaKm2']}::double precision"

    for i, c in enumerate(v["classify"]):
        e = c["expected"]
        cond = [f"(v_e ->> 'available')::boolean is distinct from {'true' if e['available'] else 'false'}"]
        if not e["available"]:
            cond.append(f"v_e ->> 'reason' is distinct from {q(e['reason'])}")
        else:
            cond.append(f"v_e ->> 'relation' is distinct from {q(e['relation'])}")
            cond.append(f"v_e ->> 'confidence' is distinct from {q(e['confidence'])}")
            if e["relation"] == "SAME_MUNICIPALITY":
                cond.append("v_e -> 'distance_km' is distinct from 'null'::jsonb")
                cond.append(f"(v_e ->> 'upper_bound_km')::numeric is distinct from {e['upperBoundKm']}")
            else:
                cond.append(f"(v_e ->> 'distance_km')::numeric is distinct from {e['distanceKm']}")
                cond.append(f"(v_e ->> 'uncertainty_km')::numeric is distinct from {e['uncertaintyKm']}")
        cond.append(f"public.network_distance_band(v_e) is distinct from {lit(c['band'])}")
        lines.append(
            f"  v_e := public.network_distance_classify({pt(c['a'])}, {pt(c['b'])});\n"
            f"  if {chr(10).join(['     or ' + x if j else x for j, x in enumerate(cond)])} then\n"
            f"    raise exception '5904 FAIL 1: distância caso {i} %', v_e;\n  end if;\n  v_checks := v_checks + 1;\n")

    base = "timestamptz '2026-12-06 00:00:00+00'"

    def attempts(mins):
        if not mins:
            return "'{}'::timestamptz[]"
        return "array[" + ", ".join(f"{base} + interval '{m} minutes'" for m in mins) + "]::timestamptz[]"

    def ts(h):
        return "null::timestamptz" if h is None else f"{base} + interval '{h} hours'"

    for c in v["due"]:
        last = c["last"] or {}
        lines.append(
            f"  v_e := public.collector_postal_check_due({'true' if c['hasLocation'] else 'false'}, {lit(c['status'])}, "
            f"{lit(c['postalCode'])}, {c['municipalityCode'] if c['municipalityCode'] is not None else 'null'}, "
            f"{lit(last.get('postalCode'))}, {last.get('municipalityCode', 'null')}, {lit(last.get('result'))}, "
            f"{ts(last.get('checkedAtH'))}, {attempts(c['attemptsMin'])}, {ts(c['nowH'])});\n"
            f"  if (v_e ->> 'due')::boolean is distinct from {'true' if c['expected']['due'] else 'false'}\n"
            f"     or v_e ->> 'reason' is distinct from {q(c['expected']['reason'])} then\n"
            f"    raise exception '5904 FAIL 2: consulta %: %', {q(c['name'])}, v_e;\n  end if;\n  v_checks := v_checks + 1;\n")
    vector_block = "".join(lines)
    n_vec = len(v["classify"]) + len(v["due"])

    deny = " or\n     ".join(
        [f"pg_catalog.has_table_privilege('{r}', 'public.{t}', 'SELECT')" for t in TABLES for r in ("anon", "authenticated")]
        + [f"pg_catalog.has_function_privilege('{r}', '{f}', 'EXECUTE')" for f in SVC_FUNCS + INTERNAL_FUNCS for r in ("anon", "authenticated")]
        + [f"not pg_catalog.has_function_privilege('service_role', '{f}', 'EXECUTE')" for f in SVC_FUNCS])

    return f"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5904 - Validação da reconferência do CEP e da distância aproximada (CI-01B-2)
Versão......: 1.2 (2026-12-06, CI-01B-2-ROLLING-WINDOW-CORRECTION-01: vetores da janela móvel; asserções nulo-seguras)
Status......: PROPOSTA — NÃO EXECUTADA. Só depois da 5410 confirmada, pelo executor
              (CI01B2_VALIDATION_MANIFEST.txt), com autorização expressa.
Canal.......: modo WRITE no manifesto só porque o executor v1.4 aceita em gate/read apenas um SELECT
              único. Nada é gravado: a primeira instrução é SET TRANSACTION READ ONLY (conferida); só
              identificadores fictícios; termina SEMPRE em exceção. Sem conta de teste.
Resultado...: PASS = erro com SQLSTATE C1COK e texto "5904 PASS"; qualquer outro erro = FAIL.
Cobre.......: 1–2 regras puras no banco com os MESMOS {n_vec} vetores dos testes TS (distância, faixa,
              mesmo município sem zero, referência ausente; política de consulta do CEP); 3 serviço com
              titular fictício: begin = LOCATION_MISSING, finish sem localização não grava, argumentos
              inválidos → 22023; 4 distância entre titulares fictícios = NOT_PARTICIPATING sem exibição;
              5 privilégios (tabelas fechadas; svc_* só service_role; internas sem clientes).
Não cobre...: gravação real da confirmação (compare-and-set, janela de 24 h), Edge Function, carga da
              5411 e distância com participantes reais — homologação autorizada posterior.
================================================================
*/

do $v$
declare
  v_ghost  uuid := gen_random_uuid();
  v_ghost2 uuid := gen_random_uuid();
  v_e      jsonb;
  v_checks integer := 0;
begin
  set transaction read only;
  if current_setting('transaction_read_only') <> 'on' then
    raise exception '5904 FAIL 0: transação não ficou somente leitura';
  end if;
  if to_regprocedure('public.svc_finish_collector_postal_check(uuid, text, integer, text)') is null then
    raise exception '5904 FAIL 0: 5410 ausente';
  end if;

  -- 1–2. regras puras (vetores compartilhados com web/lib/network/geo-vectors.json)
{vector_block}
  -- 3. serviço com titular fictício (sem localização)
  v_e := public.svc_begin_collector_postal_check(v_ghost);
  if (v_e ->> 'due')::boolean is distinct from false or v_e ->> 'reason' is distinct from 'LOCATION_MISSING' or v_e ? 'postal_code' then
    raise exception '5904 FAIL 3: begin inesperado %', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.svc_finish_collector_postal_check(v_ghost, '01310100', 2704302, 'CONFIRMED');
  if (v_e ->> 'applied')::boolean is distinct from false or v_e ->> 'reason' is distinct from 'LOCATION_MISSING' then
    raise exception '5904 FAIL 3: finish inesperado %', v_e;
  end if;
  v_checks := v_checks + 1;
  begin
    perform public.svc_finish_collector_postal_check(v_ghost, '0131010', 2704302, 'CONFIRMED');
    raise exception '5904 FAIL 3: CEP inválido aceito';
  exception when sqlstate '22023' then v_checks := v_checks + 1;
  end;
  begin
    perform public.svc_finish_collector_postal_check(v_ghost, '01310100', 2704302, 'MAYBE');
    raise exception '5904 FAIL 3: resultado inválido aceito';
  exception when sqlstate '22023' then v_checks := v_checks + 1;
  end;
  begin
    perform public.svc_begin_collector_postal_check(null);
    raise exception '5904 FAIL 3: titular nulo aceito';
  exception when sqlstate '22023' then v_checks := v_checks + 1;
  end;

  -- 4. distância entre titulares fictícios: não participam, nada exibido
  v_e := public.network_distance_between(v_ghost, v_ghost2);
  if (v_e ->> 'available')::boolean is distinct from false or v_e ->> 'reason' is distinct from 'NOT_PARTICIPATING'
     or (v_e ->> 'display_allowed')::boolean is distinct from false then
    raise exception '5904 FAIL 4: distância inesperada %', v_e;
  end if;
  v_checks := v_checks + 1;
  if public.network_distance_between(v_ghost, v_ghost) ->> 'reason' is distinct from 'INVALID_PAIR' then
    raise exception '5904 FAIL 4: par inválido aceito';
  end if;
  v_checks := v_checks + 1;

  -- 5. privilégios
  if {deny} then
    raise exception '5904 FAIL 5: privilégio indevido';
  end if;
  if public.network_discovery_open() then
    raise exception '5904 FAIL 5: descoberta aberta';
  end if;
  v_checks := v_checks + 1;

  raise exception '5904 PASS verificacoes=%', v_checks using errcode = 'C1COK';
end
$v$;
"""


ROLLBACK = """/*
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
"""


# ---------------------------------------------------------------- carga da referência (5411)
#
# Reconciliação por código IBGE (CI-01B-2-IBGE-COVERAGE-CORRECTION-01): a coleta só é aceita se
# (1) não houver código desconhecido nem repetido, (2) cada código estiver na UF certa, (3) toda
# coordenada for numérica, finita, dentro do Brasil e com o centroide dentro do próprio retângulo, e
# (4) as ausências forem EXATAMENTE a lista de exceções autorizadas (source/ibge_coverage_exceptions.csv).
# Exceção presente na coleta também para (a lista precisa ser atualizada). Não há modo parcial.

import datetime
import math
from decimal import ROUND_HALF_UP, Decimal

EXCEPTIONS_CSV = os.path.join(HERE, "source", "ibge_coverage_exceptions.csv")
REPORT_JSON = os.path.join(HERE, "source", "ibge_centroides_relatorio.json")
POINT_COLUMNS = ["code", "latitude", "longitude", "area_km2", "bbox_min_lat", "bbox_max_lat", "bbox_min_lon", "bbox_max_lon", "collected_on"]


class CoverageError(Exception):
    pass


def load_reference(path=IBGE_MUNICIPALITIES):
    """Referência canônica (fonte da 5407): código → código da UF."""
    ref = {}
    with open(path, encoding="utf-8") as f:
        for row in csv.DictReader(f):
            code = int(row["municipio_id"])
            if code in ref:
                raise CoverageError(f"referência com código repetido: {code}")
            ref[code] = int(row["uf_id"])
    return ref


def load_exceptions(reference, path=EXCEPTIONS_CSV):
    """Exceções autorizadas: código → linha. Cada uma precisa existir na referência, na UF declarada."""
    out = {}
    with open(path, encoding="utf-8", newline="") as f:
        reader = csv.DictReader(f)
        if reader.fieldnames != ["code", "name", "uf", "reason", "added_on"]:
            raise CoverageError(f"lista de exceções com colunas inesperadas: {reader.fieldnames}")
        for row in reader:
            code = int(row["code"])
            if code not in reference:
                raise CoverageError(f"exceção fora da referência: {code}")
            if code in out:
                raise CoverageError(f"exceção repetida: {code}")
            if not row["reason"].strip():
                raise CoverageError(f"exceção sem motivo: {code}")
            out[code] = row
    return out


def _num(raw, code, col):
    try:
        x = float(raw)
    except (TypeError, ValueError):
        raise CoverageError(f"valor não numérico: {code} {col}={raw!r}")
    if not math.isfinite(x):
        raise CoverageError(f"valor não finito: {code} {col}")
    return x


def reconcile(points_path, reference, exceptions):
    """Lê a coleta e reconcilia com a referência. Devolve as linhas ordenadas; qualquer desvio para."""
    rows, seen = [], set()
    with open(points_path, encoding="utf-8", newline="") as f:
        reader = csv.DictReader(f)
        if reader.fieldnames != POINT_COLUMNS:
            raise CoverageError(f"colunas inesperadas: {reader.fieldnames}")
        for r in reader:
            try:
                code = int(r["code"])
            except (TypeError, ValueError):
                raise CoverageError(f"código inválido: {r['code']!r}")
            if code in seen:
                raise CoverageError(f"código repetido: {code}")
            seen.add(code)
            if code not in reference:
                raise CoverageError(f"código excedente (fora da referência): {code}")
            if code // 100000 != reference[code]:
                raise CoverageError(f"UF divergente: {code}")
            lat, lon, area = (_num(r[c], code, c) for c in ("latitude", "longitude", "area_km2"))
            b = [_num(r[c], code, c) for c in ("bbox_min_lat", "bbox_max_lat", "bbox_min_lon", "bbox_max_lon")]
            if not (-34 <= lat <= 6 and -74 <= lon <= -28):
                raise CoverageError(f"centroide fora do Brasil: {code}")
            if area <= 0:
                raise CoverageError(f"área inválida: {code}")
            if not (b[0] <= b[1] and b[2] <= b[3]):
                raise CoverageError(f"retângulo inválido: {code}")
            if not (b[0] <= lat <= b[1] and b[2] <= lon <= b[3]):
                raise CoverageError(f"centroide fora do retângulo do município: {code}")
            try:
                datetime.date.fromisoformat(r["collected_on"])
            except ValueError:
                raise CoverageError(f"data de coleta inválida: {code}")
            rows.append((code, r["latitude"], r["longitude"], r["area_km2"],
                         r["bbox_min_lat"], r["bbox_max_lat"], r["bbox_min_lon"], r["bbox_max_lon"], r["collected_on"]))
    stale = sorted(set(exceptions) & seen)
    if stale:
        raise CoverageError(f"exceção presente na coleta (remover da lista): {stale}")
    missing = sorted(set(reference) - seen)
    if missing != sorted(exceptions):
        raise CoverageError(f"ausências não autorizadas: ausentes={missing} autorizadas={sorted(exceptions)}")
    return sorted(rows)


def verify_report(points_path, rows, exceptions, report_path=REPORT_JSON):
    """Relatório de procedência do coletor: mesmo arquivo (hash), mesmo total, mesmas ausências, nenhum excedente."""
    if not os.path.exists(report_path):
        raise CoverageError("relatório de procedência ausente")
    with open(report_path, encoding="utf-8-sig") as f:
        rep = json.load(f)
    if rep.get("csv_sha256") != sha(points_path):
        raise CoverageError("relatório não corresponde ao arquivo coletado (hash)")
    if rep.get("total") != len(rows):
        raise CoverageError("relatório com total divergente")
    if sorted(int(m["code"]) for m in rep.get("missing", [])) != sorted(exceptions):
        raise CoverageError("relatório com ausências divergentes")
    if rep.get("excess"):
        raise CoverageError("relatório com excedentes")
    return rep


def coordinate_checksum(rows):
    """Soma exata de latitude + longitude arredondadas a 4 casas (mesma conta no banco, em numeric)."""
    q = Decimal("0.0001")
    return sum((Decimal(r[1]).quantize(q, ROUND_HALF_UP) + Decimal(r[2]).quantize(q, ROUND_HALF_UP)) for r in rows)


def build_5411(rows, exceptions, rep):
    checksum = coordinate_checksum(rows)
    excluded = ", ".join(str(c) for c in sorted(exceptions)) or "null"
    values = ",\n".join(f"  ({r[0]}, {r[1]}, {r[2]}, {r[3]}, {r[4]}, {r[5]}, {r[6]}, {r[7]}, 'IBGE_MALHAS_V3_CENTROIDE', date '{r[8]}')" for r in rows)
    exc_lines = "\n".join(f"              {c} — {exceptions[c]['name']} ({exceptions[c]['uf']}): sem linha (exceção autorizada)" for c in sorted(exceptions))
    return f"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5411 - Carga da referência municipal (centroide, área e retângulo do IBGE)
Status......: PROPOSTA — NÃO EXECUTADA. Gerada por build_ci01b2.py a partir de
              source/ibge_centroides_municipios.csv (sha256 {rep['csv_sha256']}), coletado em
              {rep['queried_at_utc']} (API de malhas v3, edição da malha não informada pela API).
Linhas......: {len(rows)} de {len(rows) + len(exceptions)} localidades da referência canônica.
Exceções....:
{exc_lines}
Conferência.: soma de latitude + longitude (4 casas) = {checksum}. Depende da 5410 (tabela vazia).
Limitação...: a malha devolvida pode refletir divisão territorial anterior a desmembramentos recentes
              (ex.: Sorriso e Nova Ubiratã antes de Boa Esperança do Norte); não é necessariamente a
              malha territorial atual.
================================================================
*/
begin;

set local lock_timeout = '5s';

insert into public.geo_br_municipality_point
  (municipality_code, latitude, longitude, area_km2, bbox_min_lat, bbox_max_lat, bbox_min_lon, bbox_max_lon, source, collected_on)
values
{values};

do $chk$
begin
  if (select count(*) from public.geo_br_municipality_point) <> {len(rows)} then
    raise exception 'CI-01B-2 5411: contagem divergente';
  end if;
  if exists (select 1 from public.geo_br_municipality_point p where p.municipality_code in ({excluded})) then
    raise exception 'CI-01B-2 5411: exceção com coordenada';
  end if;
  if (select sum(round(p.latitude::numeric, 4) + round(p.longitude::numeric, 4)) from public.geo_br_municipality_point p) <> {checksum} then
    raise exception 'CI-01B-2 5411: soma de conferência divergente';
  end if;
end
$chk$;

commit;
"""


POINTS_PRE = """/*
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
"""


def shape_checksums(rows):
    """Somas exatas da área (3 casas) e dos quatro limites do retângulo (4 casas), como no banco (numeric)."""
    q3, q4 = Decimal("0.001"), Decimal("0.0001")
    area = sum(Decimal(r[3]).quantize(q3, ROUND_HALF_UP) for r in rows)
    bbox = sum(sum(Decimal(r[k]).quantize(q4, ROUND_HALF_UP) for k in (4, 5, 6, 7)) for r in rows)
    return area, bbox


# Caso de referência pós-carga: Maceió (2704302) × Arapiraca (2700300), com as coordenadas da própria
# coleta. Esperado = haversine (R = 6371.0088 km) sobre esses valores: 104.985 km (exibido 105.0) e
# incerteza 23.222 km (exibida 23.2). Tolerância ±0.5 km: absorve só diferenças de arredondamento.
REFERENCE_PAIR = (2704302, 2700300)
REFERENCE_TOLERANCE_KM = Decimal("0.5")


def reference_expectation(rows):
    by = {r[0]: r for r in rows}
    a, bb = by.get(REFERENCE_PAIR[0]), by.get(REFERENCE_PAIR[1])
    if not a or not bb:
        raise CoverageError("caso de referência pós-carga ausente da coleta")
    la1, lo1, ar1, la2, lo2, ar2 = (float(x) for x in (a[1], a[2], a[3], bb[1], bb[2], bb[3]))
    p1, p2 = math.radians(la1), math.radians(la2)
    h = math.sin((p2 - p1) / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(math.radians(lo2 - lo1) / 2) ** 2
    d = 2 * 6371.0088 * math.asin(min(1.0, math.sqrt(h)))
    u = math.sqrt(ar1 / math.pi) + math.sqrt(ar2 / math.pi)
    return Decimal(str(round(d, 3))), Decimal(str(round(u, 3)))


def build_points_post(rows, exceptions):
    excluded = ", ".join(str(c) for c in sorted(exceptions)) or "null"
    area, bbox = shape_checksums(rows)
    d, u = reference_expectation(rows)
    tol = REFERENCE_TOLERANCE_KM
    exc = sorted(exceptions)[0] if exceptions else None
    missing_case = (f"""(select public.network_distance_classify(m.code, p.latitude, p.longitude, p.area_km2,
                                    r.municipality_code, r.latitude, r.longitude, r.area_km2) ->> 'reason'
                            from public.geo_br_municipality m
                            left join public.geo_br_municipality_point p on p.municipality_code = m.code
                            join public.geo_br_municipality_point r on r.municipality_code = {REFERENCE_PAIR[0]}
                           where m.code = {exc}) is not distinct from 'REFERENCE_MISSING'""" if exc else "true")
    return f"""/*
CI-01B-2 / 5411 — POST SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Contagem, códigos íntegros, somas de conferência (coordenadas, área, retângulo), exceções sem ponto,
caso de referência Maceió × Arapiraca lido da tabela (esperado {d} km ± {tol}, incerteza {u} km ± {tol},
calculado da própria coleta), referência ausente para a exceção, tabela ainda fechada a clientes.
*/

select jsonb_build_object(
  'executor',            current_user,
  'contagem',            (select count(*) from public.geo_br_municipality_point) = {len(rows)},
  'codigos_integros',    (select count(*) from public.geo_br_municipality_point p
                           join public.geo_br_municipality m on m.code = p.municipality_code
                          where p.municipality_code / 100000 = m.federative_unit_code) = {len(rows)},
  'soma_conferencia',    (select sum(round(p.latitude::numeric, 4) + round(p.longitude::numeric, 4)) from public.geo_br_municipality_point p) = {coordinate_checksum(rows)},
  'soma_area',           (select sum(round(p.area_km2::numeric, 3)) from public.geo_br_municipality_point p) = {area},
  'soma_retangulo',      (select sum(round(p.bbox_min_lat::numeric, 4) + round(p.bbox_max_lat::numeric, 4)
                                   + round(p.bbox_min_lon::numeric, 4) + round(p.bbox_max_lon::numeric, 4))
                            from public.geo_br_municipality_point p) = {bbox},
  'excecoes_sem_ponto',  not exists (select 1 from public.geo_br_municipality_point p where p.municipality_code in ({excluded})),
  'fonte_unica',         not exists (select 1 from public.geo_br_municipality_point p where p.source <> 'IBGE_MALHAS_V3_CENTROIDE'),
  'distancia_referencia', (select abs((e ->> 'distance_km')::numeric - {d}) <= {tol}
                                  and abs((e ->> 'uncertainty_km')::numeric - {u}) <= {tol}
                                  and e ->> 'relation' = 'DISTINCT_MUNICIPALITIES'
                                  and e ->> 'precision' = 'MUNICIPALITY'
                             from (select public.network_distance_classify(a.municipality_code, a.latitude, a.longitude, a.area_km2,
                                                                           b.municipality_code, b.latitude, b.longitude, b.area_km2) as e
                                     from public.geo_br_municipality_point a, public.geo_br_municipality_point b
                                    where a.municipality_code = {REFERENCE_PAIR[0]} and b.municipality_code = {REFERENCE_PAIR[1]}) x) is true,
  'excecao_sem_distancia', {missing_case},
  'tabela_fechada',      not pg_catalog.has_table_privilege('authenticated', 'public.geo_br_municipality_point', 'SELECT')
                         and not pg_catalog.has_table_privilege('anon', 'public.geo_br_municipality_point', 'SELECT'),
  'descoberta_fechada',  not public.network_discovery_open()
) as ci01b2_points_post;
"""


ROLLBACK_5411 = """/*
CI-01B-2 — ROLLBACK da 5411 (proposto; só com autorização). Remove só a referência municipal (dado
público de referência, nenhum dado de usuário). Não toca na 5410.
*/

begin;

delete from public.geo_br_municipality_point;

do $chk$
begin
  if exists (select 1 from public.geo_br_municipality_point) then
    raise exception 'ROLLBACK CI-01B-2 5411: referência ainda presente';
  end if;
end
$chk$;

commit;
"""


def sha(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def write(out, name, text):
    p = os.path.join(out, name)
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    return p


def main():
    args = sys.argv[1:]
    out = HERE
    points = POINTS_CSV
    if "--out" in args:
        out = args[args.index("--out") + 1]
    if "--points" in args:
        points = args[args.index("--points") + 1]
    write(out, "5410_create_postal_check_and_geo_distance.sql", build_5410())
    write(out, "CI01B2_PRE_readonly.sql", PRE)
    write(out, "CI01B2_POST_readonly.sql", build_post())
    write(out, "5904_validate_ci01b2_geo.sql", build_5904())
    write(out, "ROLLBACK_5410.sql", ROLLBACK)
    steps = [("CI01B2_PRE_readonly.sql", "gate"), ("5410_create_postal_check_and_geo_distance.sql", "write"), ("CI01B2_POST_readonly.sql", "gate")]
    man = ["# CI-01B-2 / 5410 — reconferência do CEP e fundação da distância (STD-005 §3, v1.4). passo|arquivo|sha256|modo"]
    for i, (n, m) in enumerate(steps, 1):
        man.append(f"{i}|{REL}{n}|{sha(os.path.join(out, n))}|{m}")
    write(out, "CI01B2_MANIFEST.txt", "\n".join(man) + "\n")
    val = ["# CI-01B-2 / 5904 — validação em transação somente leitura (sentinela C1COK). Modo write só porque o executor v1.4 aceita em gate/read apenas um SELECT único. passo|arquivo|sha256|modo",
           f"1|{REL}CI01B2_POST_readonly.sql|{sha(os.path.join(out, 'CI01B2_POST_readonly.sql'))}|gate",
           f"2|{REL}5904_validate_ci01b2_geo.sql|{sha(os.path.join(out, '5904_validate_ci01b2_geo.sql'))}|write"]
    write(out, "CI01B2_VALIDATION_MANIFEST.txt", "\n".join(val) + "\n")
    if os.path.exists(points):
        reference = load_reference()
        exceptions = load_exceptions(reference)
        rows = reconcile(points, reference, exceptions)
        rep = verify_report(points, rows, exceptions)
        write(out, "5411_load_ibge_municipality_points.sql", build_5411(rows, exceptions, rep))
        write(out, "CI01B2_POINTS_PRE_readonly.sql", POINTS_PRE)
        write(out, "CI01B2_POINTS_POST_readonly.sql", build_points_post(rows, exceptions))
        write(out, "ROLLBACK_5411.sql", ROLLBACK_5411)
        pts = ["# CI-01B-2 / 5411 — carga da referência municipal do IBGE (STD-005 §3, v1.4). passo|arquivo|sha256|modo"]
        for i, (n, m) in enumerate([("CI01B2_POINTS_PRE_readonly.sql", "gate"), ("5411_load_ibge_municipality_points.sql", "write"),
                                    ("CI01B2_POINTS_POST_readonly.sql", "gate")], 1):
            pts.append(f"{i}|{REL}{n}|{sha(os.path.join(out, n))}|{m}")
        write(out, "CI01B2_POINTS_MANIFEST.txt", "\n".join(pts) + "\n")
        print("5411 gerada:", len(rows), "linhas; exceções:", sorted(exceptions))
    else:
        print("5411 pendente: retrato do IBGE ainda não coletado (", os.path.relpath(points, HERE), ")")
    print("ok")


if __name__ == "__main__":
    main()
