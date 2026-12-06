/*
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
Cobre.......: 1–2 regras puras no banco com os MESMOS 34 vetores dos testes TS (distância, faixa,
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
  v_e := public.network_distance_classify(2704302, -9.5224::double precision, -35.7114::double precision, 509.32::double precision, 2700300, -9.7493::double precision, -36.641::double precision, 345.655::double precision);
  if (v_e ->> 'available')::boolean is distinct from true
     or v_e ->> 'relation' is distinct from 'DISTINCT_MUNICIPALITIES'
     or v_e ->> 'confidence' is distinct from 'NORMAL'
     or (v_e ->> 'distance_km')::numeric is distinct from 105.0
     or (v_e ->> 'uncertainty_km')::numeric is distinct from 23.2
     or public.network_distance_band(v_e) is distinct from 'UP_TO_250' then
    raise exception '5904 FAIL 1: distância caso 0 %', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.network_distance_classify(2704302, -9.5224::double precision, -35.7114::double precision, 509.32::double precision, 2704708, -9.7153::double precision, -35.9096::double precision, 340.98::double precision);
  if (v_e ->> 'available')::boolean is distinct from true
     or v_e ->> 'relation' is distinct from 'DISTINCT_MUNICIPALITIES'
     or v_e ->> 'confidence' is distinct from 'NORMAL'
     or (v_e ->> 'distance_km')::numeric is distinct from 30.5
     or (v_e ->> 'uncertainty_km')::numeric is distinct from 23.2
     or public.network_distance_band(v_e) is distinct from 'UP_TO_50' then
    raise exception '5904 FAIL 1: distância caso 1 %', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.network_distance_classify(2704302, -9.5224::double precision, -35.7114::double precision, 509.32::double precision, 2708907, -9.5781::double precision, -35.8455::double precision, 41.268::double precision);
  if (v_e ->> 'available')::boolean is distinct from true
     or v_e ->> 'relation' is distinct from 'DISTINCT_MUNICIPALITIES'
     or v_e ->> 'confidence' is distinct from 'LOW'
     or (v_e ->> 'distance_km')::numeric is distinct from 16.0
     or (v_e ->> 'uncertainty_km')::numeric is distinct from 16.4
     or public.network_distance_band(v_e) is distinct from 'UP_TO_25' then
    raise exception '5904 FAIL 1: distância caso 2 %', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.network_distance_classify(2708907, -9.5781::double precision, -35.8455::double precision, 41.268::double precision, 2707701, -9.48::double precision, -35.8644::double precision, 293.816::double precision);
  if (v_e ->> 'available')::boolean is distinct from true
     or v_e ->> 'relation' is distinct from 'DISTINCT_MUNICIPALITIES'
     or v_e ->> 'confidence' is distinct from 'LOW'
     or (v_e ->> 'distance_km')::numeric is distinct from 11.1
     or (v_e ->> 'uncertainty_km')::numeric is distinct from 13.3
     or public.network_distance_band(v_e) is distinct from 'UP_TO_25' then
    raise exception '5904 FAIL 1: distância caso 3 %', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.network_distance_classify(2700300, -9.7493::double precision, -36.641::double precision, 345.655::double precision, 2707701, -9.48::double precision, -35.8644::double precision, 293.816::double precision);
  if (v_e ->> 'available')::boolean is distinct from true
     or v_e ->> 'relation' is distinct from 'DISTINCT_MUNICIPALITIES'
     or v_e ->> 'confidence' is distinct from 'NORMAL'
     or (v_e ->> 'distance_km')::numeric is distinct from 90.3
     or (v_e ->> 'uncertainty_km')::numeric is distinct from 20.2
     or public.network_distance_band(v_e) is distinct from 'UP_TO_100' then
    raise exception '5904 FAIL 1: distância caso 4 %', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.network_distance_classify(2704302, -9.5224::double precision, -35.7114::double precision, 509.32::double precision, 2704302, -9.5224::double precision, -35.7114::double precision, 509.32::double precision);
  if (v_e ->> 'available')::boolean is distinct from true
     or v_e ->> 'relation' is distinct from 'SAME_MUNICIPALITY'
     or v_e ->> 'confidence' is distinct from 'LOW'
     or v_e -> 'distance_km' is distinct from 'null'::jsonb
     or (v_e ->> 'upper_bound_km')::numeric is distinct from 25.5
     or public.network_distance_band(v_e) is distinct from 'SAME_CITY' then
    raise exception '5904 FAIL 1: distância caso 5 %', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.network_distance_classify(2708907, -9.5781::double precision, -35.8455::double precision, 41.268::double precision, 2708907, -9.5781::double precision, -35.8455::double precision, 41.268::double precision);
  if (v_e ->> 'available')::boolean is distinct from true
     or v_e ->> 'relation' is distinct from 'SAME_MUNICIPALITY'
     or v_e ->> 'confidence' is distinct from 'LOW'
     or v_e -> 'distance_km' is distinct from 'null'::jsonb
     or (v_e ->> 'upper_bound_km')::numeric is distinct from 7.2
     or public.network_distance_band(v_e) is distinct from 'SAME_CITY' then
    raise exception '5904 FAIL 1: distância caso 6 %', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.network_distance_classify(2704302, -9.5224::double precision, -35.7114::double precision, 509.32::double precision, null::integer, null::double precision, null::double precision, null::double precision);
  if (v_e ->> 'available')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'REFERENCE_MISSING'
     or public.network_distance_band(v_e) is distinct from null then
    raise exception '5904 FAIL 1: distância caso 7 %', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.network_distance_classify(null::integer, null::double precision, null::double precision, null::double precision, null::integer, null::double precision, null::double precision, null::double precision);
  if (v_e ->> 'available')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'REFERENCE_MISSING'
     or public.network_distance_band(v_e) is distinct from null then
    raise exception '5904 FAIL 1: distância caso 8 %', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.network_distance_classify(1, -23.5505::double precision, -46.6333::double precision, 1521.1::double precision, 2, -22.9068::double precision, -43.1729::double precision, 1200.3::double precision);
  if (v_e ->> 'available')::boolean is distinct from true
     or v_e ->> 'relation' is distinct from 'DISTINCT_MUNICIPALITIES'
     or v_e ->> 'confidence' is distinct from 'NORMAL'
     or (v_e ->> 'distance_km')::numeric is distinct from 360.7
     or (v_e ->> 'uncertainty_km')::numeric is distinct from 41.6
     or public.network_distance_band(v_e) is distinct from 'OVER_250' then
    raise exception '5904 FAIL 1: distância caso 9 %', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(false, null, null, null, null, null, null, null::timestamptz, '{}'::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'LOCATION_MISSING' then
    raise exception '5904 FAIL 2: consulta %: %', 'sem localização', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'CONFIRMED', '01310100', 2704302, null, null, null, null::timestamptz, '{}'::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'ALREADY_CONFIRMED' then
    raise exception '5904 FAIL 2: consulta %: %', 'já confirmado', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, null, null, null, null::timestamptz, '{}'::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from true
     or v_e ->> 'reason' is distinct from 'FIRST_CHECK' then
    raise exception '5904 FAIL 2: consulta %: %', 'primeira consulta', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '57000000', 2704302, 'NOT_FOUND', timestamptz '2026-12-06 00:00:00+00' + interval '99 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '5400 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5520 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5640 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5760 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5940 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'DAILY_LIMIT' then
    raise exception '5904 FAIL 2: consulta %: %', 'limite diário', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '57000000', 2704302, 'NOT_FOUND', timestamptz '2026-12-06 00:00:00+00' + interval '70 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '4200 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '4260 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '4320 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '4380 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '4440 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from true
     or v_e ->> 'reason' is distinct from 'VALUES_CHANGED' then
    raise exception '5904 FAIL 2: consulta %: %', 'janela expirada libera', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310000', 2704302, 'CONFIRMED', timestamptz '2026-12-06 00:00:00+00' + interval '99 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '5940 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from true
     or v_e ->> 'reason' is distinct from 'VALUES_CHANGED' then
    raise exception '5904 FAIL 2: consulta %: %', 'mudou CEP', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310100', 2700300, 'MISMATCH', timestamptz '2026-12-06 00:00:00+00' + interval '99 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '5940 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from true
     or v_e ->> 'reason' is distinct from 'VALUES_CHANGED' then
    raise exception '5904 FAIL 2: consulta %: %', 'mudou município', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310100', 2704302, 'MISMATCH', timestamptz '2026-12-06 00:00:00+00' + interval '10 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '600 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'NEEDS_CORRECTION' then
    raise exception '5904 FAIL 2: consulta %: %', 'divergente pede correção', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310100', 2704302, 'NOT_FOUND', timestamptz '2026-12-06 00:00:00+00' + interval '10 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '600 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'NEEDS_CORRECTION' then
    raise exception '5904 FAIL 2: consulta %: %', 'inexistente pede correção', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310100', 2704302, 'UNAVAILABLE', timestamptz '2026-12-06 00:00:00+00' + interval '96 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '5760 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'RETRY_LATER' then
    raise exception '5904 FAIL 2: consulta %: %', 'indisponível recente espera', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310100', 2704302, 'UNAVAILABLE', timestamptz '2026-12-06 00:00:00+00' + interval '94 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '5640 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from true
     or v_e ->> 'reason' is distinct from 'RETRY' then
    raise exception '5904 FAIL 2: consulta %: %', 'indisponível antigo tenta', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310100', 2704302, 'CONFIRMED', timestamptz '2026-12-06 00:00:00+00' + interval '10 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '600 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from true
     or v_e ->> 'reason' is distinct from 'RETRY' then
    raise exception '5904 FAIL 2: consulta %: %', 'confirmado antigo e status reiniciado', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310100', 2704302, 'PENDING', timestamptz '2026-12-06 00:00:00+00' + interval '99.95 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '5940 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'IN_PROGRESS' then
    raise exception '5904 FAIL 2: consulta %: %', 'reserva pendente recente', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310100', 2704302, 'PENDING', timestamptz '2026-12-06 00:00:00+00' + interval '99 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '5940 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'RETRY_LATER' then
    raise exception '5904 FAIL 2: consulta %: %', 'reserva pendente sem resultado conta como indisponível', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310100', 2704302, 'PENDING', timestamptz '2026-12-06 00:00:00+00' + interval '90 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '5400 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from true
     or v_e ->> 'reason' is distinct from 'RETRY' then
    raise exception '5904 FAIL 2: consulta %: %', 'reserva pendente antiga libera nova tentativa', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310000', 2704302, 'UNAVAILABLE', timestamptz '2026-12-06 00:00:00+00' + interval '99 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '4800 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5100 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5400 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5700 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5940 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'DAILY_LIMIT' then
    raise exception '5904 FAIL 2: consulta %: %', 'limite exato: quinta tentativa já usada', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310000', 2704302, 'UNAVAILABLE', timestamptz '2026-12-06 00:00:00+00' + interval '99 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '4800 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5100 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5400 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5940 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from true
     or v_e ->> 'reason' is distinct from 'VALUES_CHANGED' then
    raise exception '5904 FAIL 2: consulta %: %', 'quarta tentativa usada ainda permite a quinta', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, null, null, null, null::timestamptz, '{}'::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from true
     or v_e ->> 'reason' is distinct from 'FIRST_CHECK' then
    raise exception '5904 FAIL 2: consulta %: %', 'janela móvel: nenhuma tentativa na janela', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310000', 2704302, 'UNAVAILABLE', timestamptz '2026-12-06 00:00:00+00' + interval '99 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '4620 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5280 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5640 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5940 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5970 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'DAILY_LIMIT' then
    raise exception '5904 FAIL 2: consulta %: %', 'janela móvel: tentativas distribuídas nas últimas 24 h bloqueiam a sexta', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310000', 2704302, 'UNAVAILABLE', timestamptz '2026-12-06 00:00:00+00' + interval '99 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '4560 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5760 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5820 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5880 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5940 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from true
     or v_e ->> 'reason' is distinct from 'VALUES_CHANGED' then
    raise exception '5904 FAIL 2: consulta %: %', 'janela móvel: tentativa com exatamente 24 h já não conta', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310000', 2704302, 'UNAVAILABLE', timestamptz '2026-12-06 00:00:00+00' + interval '99 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '4561 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5760 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5820 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5880 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5940 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'DAILY_LIMIT' then
    raise exception '5904 FAIL 2: consulta %: %', 'janela móvel: tentativa com 23h59 ainda conta', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310000', 2704302, 'UNAVAILABLE', timestamptz '2026-12-06 00:00:00+00' + interval '99 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '4565 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '6000 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '6000 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '6000 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '6000 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'DAILY_LIMIT' then
    raise exception '5904 FAIL 2: consulta %: %', 'janela móvel: t0 + 23h55 ainda bloqueia', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, '01310000', 2704302, 'UNAVAILABLE', timestamptz '2026-12-06 00:00:00+00' + interval '99 hours', array[timestamptz '2026-12-06 00:00:00+00' + interval '3120 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '3180 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '4200 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '4440 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '4500 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from true
     or v_e ->> 'reason' is distinct from 'VALUES_CHANGED' then
    raise exception '5904 FAIL 2: consulta %: %', 'janela móvel: novo período com tudo expirado', v_e;
  end if;
  v_checks := v_checks + 1;
  v_e := public.collector_postal_check_due(true, 'UNVERIFIED', '01310100', 2704302, null, null, null, null::timestamptz, array[timestamptz '2026-12-06 00:00:00+00' + interval '5700 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5760 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5820 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5880 minutes', timestamptz '2026-12-06 00:00:00+00' + interval '5940 minutes']::timestamptz[], timestamptz '2026-12-06 00:00:00+00' + interval '100 hours');
  if (v_e ->> 'due')::boolean is distinct from false
     or v_e ->> 'reason' is distinct from 'DAILY_LIMIT' then
    raise exception '5904 FAIL 2: consulta %: %', 'janela móvel: localização apagada e recriada mantém o limite', v_e;
  end if;
  v_checks := v_checks + 1;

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
  if pg_catalog.has_table_privilege('anon', 'public.geo_br_municipality_point', 'SELECT') or
     pg_catalog.has_table_privilege('authenticated', 'public.geo_br_municipality_point', 'SELECT') or
     pg_catalog.has_table_privilege('anon', 'public.collector_postal_check', 'SELECT') or
     pg_catalog.has_table_privilege('authenticated', 'public.collector_postal_check', 'SELECT') or
     pg_catalog.has_function_privilege('anon', 'public.svc_begin_collector_postal_check(uuid)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.svc_begin_collector_postal_check(uuid)', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.svc_finish_collector_postal_check(uuid, text, integer, text)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.svc_finish_collector_postal_check(uuid, text, integer, text)', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.network_haversine_km(double precision, double precision, double precision, double precision)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_haversine_km(double precision, double precision, double precision, double precision)', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.network_geo_uncertainty_km(double precision)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_geo_uncertainty_km(double precision)', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision)', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.network_distance_band(jsonb)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_distance_band(jsonb)', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.collector_postal_check_due(boolean, text, text, integer, text, integer, text, timestamptz, timestamptz[], timestamptz)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.collector_postal_check_due(boolean, text, text, integer, text, integer, text, timestamptz, timestamptz[], timestamptz)', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.network_distance_between(uuid, uuid)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_distance_between(uuid, uuid)', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.collector_postal_check_forget()', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.collector_postal_check_forget()', 'EXECUTE') or
     not pg_catalog.has_function_privilege('service_role', 'public.svc_begin_collector_postal_check(uuid)', 'EXECUTE') or
     not pg_catalog.has_function_privilege('service_role', 'public.svc_finish_collector_postal_check(uuid, text, integer, text)', 'EXECUTE') then
    raise exception '5904 FAIL 5: privilégio indevido';
  end if;
  if public.network_discovery_open() then
    raise exception '5904 FAIL 5: descoberta aberta';
  end if;
  v_checks := v_checks + 1;

  raise exception '5904 PASS verificacoes=%', v_checks using errcode = 'C1COK';
end
$v$;
