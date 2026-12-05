/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5902 - Validação funcional e de isolamento da localização do colecionador (CI-01A)
Versão......: 1.0 (2026-12-05, CI-01A-IMPLEMENTATION-01, rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Só depois de 5407/5408 confirmadas, pelo executor
              (CI01A_VALIDATION_MANIFEST.txt), com autorização expressa.
Canal.......: modo WRITE no manifesto só porque o executor v1.4 aceita em gate/read apenas um SELECT
              único (precedentes 5898/5899/5900). Nada é gravado: a primeira instrução do bloco é
              SET TRANSACTION READ ONLY (conferida); o bloco só simula identidades fictícias por
              set_config local; termina SEMPRE em exceção. Sem conta de teste, sem dado de usuário real.
Resultado...: PASS = erro com SQLSTATE C1AOK e texto "5902 PASS"; qualquer outro erro = FAIL.
Cobre.......: 1 sem identidade → 28000 nas três funções; 2 identidade fictícia → leitura vazia;
              3 entradas inválidas → 22023 com o código certo (UF, município, UF × município, bairro,
              CEP); 4 entrada válida chega à gravação (barrada só pelo modo somente leitura, 25006);
              5 privilégios: anon e authenticated sem acesso direto à tabela; anon sem EXECUTE.
Não cobre...: gravação real e leitura pelo PostgREST com JWT real (homologação pela interface, com a
              conta do proprietário), concorrência.
================================================================
*/

do $v$
declare
  v_ghost uuid := gen_random_uuid();
  v_code  text;
  v_msg   text;
  v_n     integer;
  v_sp    integer;
  v_rj    integer;
  v_checks integer := 0;
begin
  set transaction read only;
  if current_setting('transaction_read_only') <> 'on' then
    raise exception '5902 FAIL 0: transação não ficou somente leitura';
  end if;
  if to_regprocedure('public.set_my_collector_location(integer, integer, text, text)') is null then
    raise exception '5902 FAIL 0: 5408 ausente';
  end if;
  select m.code into v_sp from public.geo_br_municipality m where m.federative_unit_code = 35 and m.name = 'São Paulo';
  select m.code into v_rj from public.geo_br_municipality m where m.federative_unit_code = 33 and m.name = 'Rio de Janeiro';
  if v_sp is distinct from 3550308 or v_rj is distinct from 3304557 then
    raise exception '5902 FAIL 0: referência sem as capitais esperadas';
  end if;

  -- 1. sem identidade
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '', true);
  begin
    perform * from public.get_my_collector_location();
    raise exception '5902 FAIL 1: leitura sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;
  begin
    perform * from public.set_my_collector_location(35, v_sp, 'Bela Vista', '01310-100');
    raise exception '5902 FAIL 1: gravação sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;
  begin
    perform public.clear_my_collector_location();
    raise exception '5902 FAIL 1: remoção sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;

  -- 2. identidade fictícia
  perform set_config('request.jwt.claim.sub', v_ghost::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_ghost, 'role', 'authenticated')::text, true);
  if auth.uid() is distinct from v_ghost then
    raise exception '5902 FAIL 2: auth.uid() não assumiu a identidade fictícia';
  end if;
  select count(*) into v_n from public.get_my_collector_location();
  if v_n <> 0 then raise exception '5902 FAIL 2: identidade fictícia com localização'; end if;
  v_checks := v_checks + 1;

  -- 3. entradas inválidas
  for v_code, v_msg in
    select * from (values
      ('INVALID_STATE',               'uf=99'),
      ('INVALID_MUNICIPALITY',        'mun=1'),
      ('MUNICIPALITY_STATE_MISMATCH', 'rj-em-sp'),
      ('INVALID_NEIGHBORHOOD',        'vazio'),
      ('INVALID_NEIGHBORHOOD',        'um-char'),
      ('INVALID_NEIGHBORHOOD',        'so-digitos'),
      ('INVALID_NEIGHBORHOOD',        'tag'),
      ('INVALID_POSTAL_CODE',         'curto'),
      ('INVALID_POSTAL_CODE',         'zeros'),
      ('INVALID_POSTAL_CODE',         'letras')
    ) t(c, m)
  loop
    begin
      case v_msg
        when 'uf=99'      then perform * from public.set_my_collector_location(99, v_sp, 'Bela Vista', '01310100');
        when 'mun=1'      then perform * from public.set_my_collector_location(35, 1, 'Bela Vista', '01310100');
        when 'rj-em-sp'   then perform * from public.set_my_collector_location(35, v_rj, 'Bela Vista', '01310100');
        when 'vazio'      then perform * from public.set_my_collector_location(35, v_sp, '   ', '01310100');
        when 'um-char'    then perform * from public.set_my_collector_location(35, v_sp, 'A', '01310100');
        when 'so-digitos' then perform * from public.set_my_collector_location(35, v_sp, '12345', '01310100');
        when 'tag'        then perform * from public.set_my_collector_location(35, v_sp, 'Centro<b>', '01310100');
        when 'curto'      then perform * from public.set_my_collector_location(35, v_sp, 'Bela Vista', '0131010');
        when 'zeros'      then perform * from public.set_my_collector_location(35, v_sp, 'Bela Vista', '00000-000');
        when 'letras'     then perform * from public.set_my_collector_location(35, v_sp, 'Bela Vista', 'abc01310100');
      end case;
      raise exception '5902 FAIL 3: % aceito', v_msg;
    exception when sqlstate '22023' then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> v_code then raise exception '5902 FAIL 3: esperado %, obtido %', v_code, v_msg; end if;
      v_checks := v_checks + 1;
    end;
  end loop;

  -- 4. entrada válida chega à gravação (barrada pelo modo somente leitura)
  begin
    perform * from public.set_my_collector_location(35, v_sp, '  Bela   Vista ', ' 01310-100 ');
    raise exception '5902 FAIL 4: gravação aceita em transação somente leitura';
  exception when sqlstate '25006' then v_checks := v_checks + 1;
  end;

  -- 5. privilégios
  if pg_catalog.has_table_privilege('authenticated', 'public.collector_location', 'SELECT')
     or pg_catalog.has_table_privilege('anon', 'public.collector_location', 'SELECT')
     or pg_catalog.has_table_privilege('anon', 'public.geo_br_municipality', 'SELECT')
     or pg_catalog.has_function_privilege('anon', 'public.get_my_collector_location()', 'EXECUTE') then
    raise exception '5902 FAIL 5: privilégio indevido';
  end if;
  v_checks := v_checks + 1;

  raise exception '5902 PASS verificacoes=%', v_checks using errcode = 'C1AOK';
end
$v$;
