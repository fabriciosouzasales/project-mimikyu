/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5903 - Validação das regras, do acesso e do isolamento da fundação da rede (CI-01B-1)
Versão......: 1.1 (2026-12-05, CI-01B-1-PREDEPLOY-CORRECTION-01: vetores de apelido revistos)
Status......: PROPOSTA — NÃO EXECUTADA. Só depois da 5409 confirmada, pelo executor
              (CI01B1_VALIDATION_MANIFEST.txt), com autorização expressa.
Canal.......: modo WRITE no manifesto só porque o executor v1.4 aceita em gate/read apenas um SELECT
              único. Nada é gravado: a primeira instrução é SET TRANSACTION READ ONLY (conferida); só
              identidades fictícias por set_config local; termina SEMPRE em exceção. Sem conta de teste.
Resultado...: PASS = erro com SQLSTATE C1BOK e texto "5903 PASS"; qualquer outro erro = FAIL.
Cobre.......: 1–5 regras puras no banco com os MESMOS 82 vetores dos testes TS (apelido, requisitos,
              estado derivado, alcance efetivo, tabela de transições); 6 sem identidade → 28000 nas oito
              funções; 7 identidade fictícia → NOT_PARTICIPANT, descoberta fechada, requisitos de e-mail,
              localização e textos; 8 erros de entrada e de estado com o código certo antes de qualquer
              escrita; 9 sair e revogar sem registro = nada a fazer; 10 entrada válida chega à gravação
              (barrada só pelo modo somente leitura, 25006); 11 privilégios.
Não cobre...: gravação real (apelido duplicado, troca a cada 30 dias, ativação com textos publicados,
              pausa, saída com revogação), concorrência e leitura pelo PostgREST com JWT real — ficam para a
              homologação autorizada do CI-01B-3 com a conta do proprietário.
================================================================
*/

do $v$
declare
  v_ghost  uuid := gen_random_uuid();
  v_msg    text;
  v_status jsonb;
  v_checks integer := 0;
begin
  set transaction read only;
  if current_setting('transaction_read_only') <> 'on' then
    raise exception '5903 FAIL 0: transação não ficou somente leitura';
  end if;
  if to_regprocedure('public.get_my_network_status()') is null then
    raise exception '5903 FAIL 0: 5409 ausente';
  end if;

  -- 1–5. regras puras (vetores compartilhados com web/lib/network/network-vectors.json)
  if public.network_nickname_normalize('Ash') is distinct from 'Ash'
     or public.network_nickname_key('Ash') is distinct from 'ash'
     or public.network_nickname_issue('Ash') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'Ash';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('  Treinador   Ruivo  ') is distinct from 'Treinador Ruivo'
     or public.network_nickname_key('  Treinador   Ruivo  ') is distinct from 'treinadorruivo'
     or public.network_nickname_issue('  Treinador   Ruivo  ') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', '  Treinador   Ruivo  ';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Ash.K') is distinct from 'Ash.K'
     or public.network_nickname_key('Ash.K') is distinct from 'ashk'
     or public.network_nickname_issue('Ash.K') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'Ash.K';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('A5HK') is distinct from 'A5HK'
     or public.network_nickname_key('A5HK') is distinct from 'ashk'
     or public.network_nickname_issue('A5HK') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'A5HK';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Mística_Lua') is distinct from 'Mística_Lua'
     or public.network_nickname_key('Mística_Lua') is distinct from 'misticaiua'
     or public.network_nickname_issue('Mística_Lua') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'Mística_Lua';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('João-123') is distinct from 'João-123'
     or public.network_nickname_key('João-123') is distinct from 'joaoi2e'
     or public.network_nickname_issue('João-123') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'João-123';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Ab') is distinct from 'Ab'
     or public.network_nickname_key('Ab') is distinct from 'ab'
     or public.network_nickname_issue('Ab') is distinct from 'NICKNAME_LENGTH' then
    raise exception '5903 FAIL 1: apelido %', 'Ab';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Abcdefghijklmnopqrstuvwxy') is distinct from 'Abcdefghijklmnopqrstuvwxy'
     or public.network_nickname_key('Abcdefghijklmnopqrstuvwxy') is distinct from 'abcdefghijkimnopqrstuvwxy'
     or public.network_nickname_issue('Abcdefghijklmnopqrstuvwxy') is distinct from 'NICKNAME_LENGTH' then
    raise exception '5903 FAIL 1: apelido %', 'Abcdefghijklmnopqrstuvwxy';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Abcdefghijklmnopqrstuvwx') is distinct from 'Abcdefghijklmnopqrstuvwx'
     or public.network_nickname_key('Abcdefghijklmnopqrstuvwx') is distinct from 'abcdefghijkimnopqrstuvwx'
     or public.network_nickname_issue('Abcdefghijklmnopqrstuvwx') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'Abcdefghijklmnopqrstuvwx';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('.Ash') is distinct from '.Ash'
     or public.network_nickname_key('.Ash') is distinct from 'ash'
     or public.network_nickname_issue('.Ash') is distinct from 'NICKNAME_CHARACTERS' then
    raise exception '5903 FAIL 1: apelido %', '.Ash';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Ash-') is distinct from 'Ash-'
     or public.network_nickname_key('Ash-') is distinct from 'ash'
     or public.network_nickname_issue('Ash-') is distinct from 'NICKNAME_CHARACTERS' then
    raise exception '5903 FAIL 1: apelido %', 'Ash-';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Ash..K') is distinct from 'Ash..K'
     or public.network_nickname_key('Ash..K') is distinct from 'ashk'
     or public.network_nickname_issue('Ash..K') is distinct from 'NICKNAME_CHARACTERS' then
    raise exception '5903 FAIL 1: apelido %', 'Ash..K';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('ash@mail') is distinct from 'ash@mail'
     or public.network_nickname_key('ash@mail') is distinct from 'ash@maii'
     or public.network_nickname_issue('ash@mail') is distinct from 'NICKNAME_CHARACTERS' then
    raise exception '5903 FAIL 1: apelido %', 'ash@mail';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Ash<b>') is distinct from 'Ash<b>'
     or public.network_nickname_key('Ash<b>') is distinct from 'ash<b>'
     or public.network_nickname_issue('Ash<b>') is distinct from 'NICKNAME_CHARACTERS' then
    raise exception '5903 FAIL 1: apelido %', 'Ash<b>';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Ásh😀') is distinct from 'Ásh😀'
     or public.network_nickname_key('Ásh😀') is distinct from 'ash😀'
     or public.network_nickname_issue('Ásh😀') is distinct from 'NICKNAME_CHARACTERS' then
    raise exception '5903 FAIL 1: apelido %', 'Ásh😀';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('123') is distinct from '123'
     or public.network_nickname_key('123') is distinct from 'i2e'
     or public.network_nickname_issue('123') is distinct from 'NICKNAME_NO_LETTER' then
    raise exception '5903 FAIL 1: apelido %', '123';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Ash 829999999') is distinct from 'Ash 829999999'
     or public.network_nickname_key('Ash 829999999') is distinct from 'ash829999999'
     or public.network_nickname_issue('Ash 829999999') is distinct from 'NICKNAME_DIGITS' then
    raise exception '5903 FAIL 1: apelido %', 'Ash 829999999';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Ash 82999') is distinct from 'Ash 82999'
     or public.network_nickname_key('Ash 82999') is distinct from 'ash82999'
     or public.network_nickname_issue('Ash 82999') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'Ash 82999';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('MMKYU Oficial') is distinct from 'MMKYU Oficial'
     or public.network_nickname_key('MMKYU Oficial') is distinct from 'mmkyuoficiai'
     or public.network_nickname_issue('MMKYU Oficial') is distinct from 'NICKNAME_RESERVED' then
    raise exception '5903 FAIL 1: apelido %', 'MMKYU Oficial';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Suporte') is distinct from 'Suporte'
     or public.network_nickname_key('Suporte') is distinct from 'suporte'
     or public.network_nickname_issue('Suporte') is distinct from 'NICKNAME_RESERVED' then
    raise exception '5903 FAIL 1: apelido %', 'Suporte';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Adm1n') is distinct from 'Adm1n'
     or public.network_nickname_key('Adm1n') is distinct from 'admin'
     or public.network_nickname_issue('Adm1n') is distinct from 'NICKNAME_RESERVED' then
    raise exception '5903 FAIL 1: apelido %', 'Adm1n';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('0fic1al') is distinct from '0fic1al'
     or public.network_nickname_key('0fic1al') is distinct from 'oficiai'
     or public.network_nickname_issue('0fic1al') is distinct from 'NICKNAME_RESERVED' then
    raise exception '5903 FAIL 1: apelido %', '0fic1al';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Moderação') is distinct from 'Moderação'
     or public.network_nickname_key('Moderação') is distinct from 'moderacao'
     or public.network_nickname_issue('Moderação') is distinct from 'NICKNAME_RESERVED' then
    raise exception '5903 FAIL 1: apelido %', 'Moderação';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('St4ff') is distinct from 'St4ff'
     or public.network_nickname_key('St4ff') is distinct from 'st4ff'
     or public.network_nickname_issue('St4ff') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'St4ff';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Badminton') is distinct from 'Badminton'
     or public.network_nickname_key('Badminton') is distinct from 'badminton'
     or public.network_nickname_issue('Badminton') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'Badminton';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('BadMinton') is distinct from 'BadMinton'
     or public.network_nickname_key('BadMinton') is distinct from 'badminton'
     or public.network_nickname_issue('BadMinton') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'BadMinton';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Sistemática') is distinct from 'Sistemática'
     or public.network_nickname_key('Sistemática') is distinct from 'sistematica'
     or public.network_nickname_issue('Sistemática') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'Sistemática';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Suportes') is distinct from 'Suportes'
     or public.network_nickname_key('Suportes') is distinct from 'suportes'
     or public.network_nickname_issue('Suportes') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'Suportes';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Staffordshire') is distinct from 'Staffordshire'
     or public.network_nickname_key('Staffordshire') is distinct from 'staffordshire'
     or public.network_nickname_issue('Staffordshire') is distinct from null::text then
    raise exception '5903 FAIL 1: apelido %', 'Staffordshire';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Admin Ash') is distinct from 'Admin Ash'
     or public.network_nickname_key('Admin Ash') is distinct from 'adminash'
     or public.network_nickname_issue('Admin Ash') is distinct from 'NICKNAME_RESERVED' then
    raise exception '5903 FAIL 1: apelido %', 'Admin Ash';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('AdminAsh') is distinct from 'AdminAsh'
     or public.network_nickname_key('AdminAsh') is distinct from 'adminash'
     or public.network_nickname_issue('AdminAsh') is distinct from 'NICKNAME_RESERVED' then
    raise exception '5903 FAIL 1: apelido %', 'AdminAsh';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Ad.min') is distinct from 'Ad.min'
     or public.network_nickname_key('Ad.min') is distinct from 'admin'
     or public.network_nickname_issue('Ad.min') is distinct from 'NICKNAME_RESERVED' then
    raise exception '5903 FAIL 1: apelido %', 'Ad.min';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Pikachu Oficial') is distinct from 'Pikachu Oficial'
     or public.network_nickname_key('Pikachu Oficial') is distinct from 'pikachuoficiai'
     or public.network_nickname_issue('Pikachu Oficial') is distinct from 'NICKNAME_RESERVED' then
    raise exception '5903 FAIL 1: apelido %', 'Pikachu Oficial';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('MMKYUfan') is distinct from 'MMKYUfan'
     or public.network_nickname_key('MMKYUfan') is distinct from 'mmkyufan'
     or public.network_nickname_issue('MMKYUfan') is distinct from 'NICKNAME_RESERVED' then
    raise exception '5903 FAIL 1: apelido %', 'MMKYUfan';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Ash Staff') is distinct from 'Ash Staff'
     or public.network_nickname_key('Ash Staff') is distinct from 'ashstaff'
     or public.network_nickname_issue('Ash Staff') is distinct from 'NICKNAME_RESERVED' then
    raise exception '5903 FAIL 1: apelido %', 'Ash Staff';
  end if;
  v_checks := v_checks + 1;
  if public.network_nickname_normalize('Administrador') is distinct from 'Administrador'
     or public.network_nickname_key('Administrador') is distinct from 'administrador'
     or public.network_nickname_issue('Administrador') is distinct from 'NICKNAME_RESERVED' then
    raise exception '5903 FAIL 1: apelido %', 'Administrador';
  end if;
  v_checks := v_checks + 1;
  if public.network_missing_requirements(true, true, 'Ash', 'CITY', array['TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION']::text[], array['TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION']::text[]) is distinct from '{}'::text[] then
    raise exception '5903 FAIL 2: requisitos caso 0';
  end if;
  v_checks := v_checks + 1;
  if public.network_missing_requirements(true, true, 'Ash', 'CITY', '{}'::text[], '{}'::text[]) is distinct from array['TERMS_OF_USE_UNAVAILABLE', 'PRIVACY_POLICY_UNAVAILABLE', 'AGE_DECLARATION_UNAVAILABLE']::text[] then
    raise exception '5903 FAIL 2: requisitos caso 1';
  end if;
  v_checks := v_checks + 1;
  if public.network_missing_requirements(false, false, null::text, null::text, array['TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION']::text[], '{}'::text[]) is distinct from array['EMAIL_NOT_CONFIRMED', 'LOCATION_MISSING', 'NICKNAME_MISSING', 'REACH_MISSING', 'TERMS_OF_USE_MISSING', 'PRIVACY_POLICY_MISSING', 'AGE_DECLARATION_MISSING']::text[] then
    raise exception '5903 FAIL 2: requisitos caso 2';
  end if;
  v_checks := v_checks + 1;
  if public.network_missing_requirements(true, true, 'Ash', 'CITY', array['TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION', 'WISHLIST_MATCHING']::text[], array['TERMS_OF_USE', 'AGE_DECLARATION']::text[]) is distinct from array['PRIVACY_POLICY_MISSING']::text[] then
    raise exception '5903 FAIL 2: requisitos caso 3';
  end if;
  v_checks := v_checks + 1;
  if public.network_missing_requirements(true, true, 'Ash', 'CITY', array['TERMS_OF_USE', 'PRIVACY_POLICY']::text[], array['TERMS_OF_USE', 'PRIVACY_POLICY', 'WISHLIST_MATCHING']::text[]) is distinct from array['AGE_DECLARATION_UNAVAILABLE']::text[] then
    raise exception '5903 FAIL 2: requisitos caso 4';
  end if;
  v_checks := v_checks + 1;
  if public.network_missing_requirements(false, true, 'Ash', 'STATE', array['TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION']::text[], array['TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION']::text[]) is distinct from array['EMAIL_NOT_CONFIRMED']::text[] then
    raise exception '5903 FAIL 2: requisitos caso 5';
  end if;
  v_checks := v_checks + 1;
  if public.network_derived_status(null::text, '{}'::text[]) is distinct from 'NOT_PARTICIPANT' then
    raise exception '5903 FAIL 3: estado derivado caso 0';
  end if;
  v_checks := v_checks + 1;
  if public.network_derived_status(null::text, array['LOCATION_MISSING']::text[]) is distinct from 'NOT_PARTICIPANT' then
    raise exception '5903 FAIL 3: estado derivado caso 1';
  end if;
  v_checks := v_checks + 1;
  if public.network_derived_status('PREPARING', array['TERMS_OF_USE_MISSING']::text[]) is distinct from 'PREPARING' then
    raise exception '5903 FAIL 3: estado derivado caso 2';
  end if;
  v_checks := v_checks + 1;
  if public.network_derived_status('ACTIVE', '{}'::text[]) is distinct from 'ACTIVE' then
    raise exception '5903 FAIL 3: estado derivado caso 3';
  end if;
  v_checks := v_checks + 1;
  if public.network_derived_status('ACTIVE', array['EMAIL_NOT_CONFIRMED']::text[]) is distinct from 'REQUIRES_ATTENTION' then
    raise exception '5903 FAIL 3: estado derivado caso 4';
  end if;
  v_checks := v_checks + 1;
  if public.network_derived_status('PAUSED', '{}'::text[]) is distinct from 'PAUSED' then
    raise exception '5903 FAIL 3: estado derivado caso 5';
  end if;
  v_checks := v_checks + 1;
  if public.network_derived_status('PAUSED', array['TERMS_OF_USE_MISSING']::text[]) is distinct from 'REQUIRES_ATTENTION' then
    raise exception '5903 FAIL 3: estado derivado caso 6';
  end if;
  v_checks := v_checks + 1;
  if public.network_derived_status('LEFT', array['TERMS_OF_USE_MISSING']::text[]) is distinct from 'LEFT' then
    raise exception '5903 FAIL 3: estado derivado caso 7';
  end if;
  v_checks := v_checks + 1;
  if public.network_effective_reach('NEIGHBORHOOD', 'CONFIRMED', true) is distinct from 'NEIGHBORHOOD' then
    raise exception '5903 FAIL 4: alcance caso 0';
  end if;
  v_checks := v_checks + 1;
  if public.network_effective_reach('NEIGHBORHOOD', 'UNVERIFIED', true) is distinct from 'CITY' then
    raise exception '5903 FAIL 4: alcance caso 1';
  end if;
  v_checks := v_checks + 1;
  if public.network_effective_reach('NEIGHBORHOOD', 'CONFIRMED', false) is distinct from 'CITY' then
    raise exception '5903 FAIL 4: alcance caso 2';
  end if;
  v_checks := v_checks + 1;
  if public.network_effective_reach('NEIGHBORHOOD', null::text, true) is distinct from 'CITY' then
    raise exception '5903 FAIL 4: alcance caso 3';
  end if;
  v_checks := v_checks + 1;
  if public.network_effective_reach('CITY', 'UNVERIFIED', false) is distinct from 'CITY' then
    raise exception '5903 FAIL 4: alcance caso 4';
  end if;
  v_checks := v_checks + 1;
  if public.network_effective_reach('REGION', 'UNVERIFIED', false) is distinct from 'REGION' then
    raise exception '5903 FAIL 4: alcance caso 5';
  end if;
  v_checks := v_checks + 1;
  if public.network_effective_reach('STATE', null::text, false) is distinct from 'STATE' then
    raise exception '5903 FAIL 4: alcance caso 6';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition(null::text, 'SAVE_PROFILE') is distinct from 'PREPARING' then
    raise exception '5903 FAIL 5: transição % %', null::text, 'SAVE_PROFILE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition(null::text, 'ACTIVATE') is distinct from null::text then
    raise exception '5903 FAIL 5: transição % %', null::text, 'ACTIVATE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition(null::text, 'PAUSE') is distinct from null::text then
    raise exception '5903 FAIL 5: transição % %', null::text, 'PAUSE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition(null::text, 'RESUME') is distinct from null::text then
    raise exception '5903 FAIL 5: transição % %', null::text, 'RESUME';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition(null::text, 'LEAVE') is distinct from null::text then
    raise exception '5903 FAIL 5: transição % %', null::text, 'LEAVE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('PREPARING', 'SAVE_PROFILE') is distinct from 'PREPARING' then
    raise exception '5903 FAIL 5: transição % %', 'PREPARING', 'SAVE_PROFILE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('PREPARING', 'ACTIVATE') is distinct from 'ACTIVE' then
    raise exception '5903 FAIL 5: transição % %', 'PREPARING', 'ACTIVATE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('PREPARING', 'PAUSE') is distinct from null::text then
    raise exception '5903 FAIL 5: transição % %', 'PREPARING', 'PAUSE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('PREPARING', 'RESUME') is distinct from null::text then
    raise exception '5903 FAIL 5: transição % %', 'PREPARING', 'RESUME';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('PREPARING', 'LEAVE') is distinct from 'LEFT' then
    raise exception '5903 FAIL 5: transição % %', 'PREPARING', 'LEAVE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('ACTIVE', 'SAVE_PROFILE') is distinct from 'ACTIVE' then
    raise exception '5903 FAIL 5: transição % %', 'ACTIVE', 'SAVE_PROFILE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('ACTIVE', 'ACTIVATE') is distinct from 'ACTIVE' then
    raise exception '5903 FAIL 5: transição % %', 'ACTIVE', 'ACTIVATE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('ACTIVE', 'PAUSE') is distinct from 'PAUSED' then
    raise exception '5903 FAIL 5: transição % %', 'ACTIVE', 'PAUSE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('ACTIVE', 'RESUME') is distinct from 'ACTIVE' then
    raise exception '5903 FAIL 5: transição % %', 'ACTIVE', 'RESUME';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('ACTIVE', 'LEAVE') is distinct from 'LEFT' then
    raise exception '5903 FAIL 5: transição % %', 'ACTIVE', 'LEAVE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('PAUSED', 'SAVE_PROFILE') is distinct from 'PAUSED' then
    raise exception '5903 FAIL 5: transição % %', 'PAUSED', 'SAVE_PROFILE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('PAUSED', 'ACTIVATE') is distinct from null::text then
    raise exception '5903 FAIL 5: transição % %', 'PAUSED', 'ACTIVATE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('PAUSED', 'PAUSE') is distinct from 'PAUSED' then
    raise exception '5903 FAIL 5: transição % %', 'PAUSED', 'PAUSE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('PAUSED', 'RESUME') is distinct from 'ACTIVE' then
    raise exception '5903 FAIL 5: transição % %', 'PAUSED', 'RESUME';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('PAUSED', 'LEAVE') is distinct from 'LEFT' then
    raise exception '5903 FAIL 5: transição % %', 'PAUSED', 'LEAVE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('LEFT', 'SAVE_PROFILE') is distinct from 'PREPARING' then
    raise exception '5903 FAIL 5: transição % %', 'LEFT', 'SAVE_PROFILE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('LEFT', 'ACTIVATE') is distinct from null::text then
    raise exception '5903 FAIL 5: transição % %', 'LEFT', 'ACTIVATE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('LEFT', 'PAUSE') is distinct from null::text then
    raise exception '5903 FAIL 5: transição % %', 'LEFT', 'PAUSE';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('LEFT', 'RESUME') is distinct from null::text then
    raise exception '5903 FAIL 5: transição % %', 'LEFT', 'RESUME';
  end if;
  v_checks := v_checks + 1;
  if public.network_transition('LEFT', 'LEAVE') is distinct from 'LEFT' then
    raise exception '5903 FAIL 5: transição % %', 'LEFT', 'LEAVE';
  end if;
  v_checks := v_checks + 1;

  -- 6. sem identidade
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '', true);
  begin
    perform public.get_my_network_status();
    raise exception '5903 FAIL 6: status sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;
  begin
    perform public.save_my_network_profile('Treinador', 'CITY');
    raise exception '5903 FAIL 6: perfil sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;
  begin
    perform public.grant_my_network_consent('TERMS_OF_USE', 'v1');
    raise exception '5903 FAIL 6: autorizar sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;
  begin
    perform public.revoke_my_network_consent('TERMS_OF_USE');
    raise exception '5903 FAIL 6: revogar sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;
  begin
    perform public.activate_my_network_participation();
    raise exception '5903 FAIL 6: ativar sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;
  begin
    perform public.pause_my_network_participation();
    raise exception '5903 FAIL 6: pausar sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;
  begin
    perform public.resume_my_network_participation();
    raise exception '5903 FAIL 6: retomar sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;
  begin
    perform public.leave_my_network_participation();
    raise exception '5903 FAIL 6: sair sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;

  -- 7. identidade fictícia (sem conta, sem localização)
  perform set_config('request.jwt.claim.sub', v_ghost::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_ghost, 'role', 'authenticated')::text, true);
  if auth.uid() is distinct from v_ghost then
    raise exception '5903 FAIL 7: auth.uid() não assumiu a identidade fictícia';
  end if;
  v_status := public.get_my_network_status();
  if v_status ->> 'status' <> 'NOT_PARTICIPANT'
     or (v_status ->> 'discovery_open')::boolean
     or (v_status ->> 'eligible')::boolean
     or not (v_status -> 'missing') ? 'EMAIL_NOT_CONFIRMED'
     or not (v_status -> 'missing') ? 'LOCATION_MISSING'
     or not (v_status -> 'missing') ? 'NICKNAME_MISSING'
     or v_status -> 'consents' <> '{}'::jsonb then
    raise exception '5903 FAIL 7: estado inesperado %', v_status;
  end if;
  v_checks := v_checks + 1;

  -- 8. erros de entrada e de estado (antes de qualquer escrita)
  begin
    perform public.save_my_network_profile('Ab', 'CITY');
    raise exception '5903 FAIL 8: aceito %', 'public.save_my_network_profile(''Ab'', ''CITY'')';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'NICKNAME_LENGTH' then raise exception '5903 FAIL 8: esperado %, obtido %', 'NICKNAME_LENGTH', v_msg; end if;
    v_checks := v_checks + 1;
  end;
  begin
    perform public.save_my_network_profile('ash@mail', 'CITY');
    raise exception '5903 FAIL 8: aceito %', 'public.save_my_network_profile(''ash@mail'', ''CITY'')';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'NICKNAME_CHARACTERS' then raise exception '5903 FAIL 8: esperado %, obtido %', 'NICKNAME_CHARACTERS', v_msg; end if;
    v_checks := v_checks + 1;
  end;
  begin
    perform public.save_my_network_profile('123', 'CITY');
    raise exception '5903 FAIL 8: aceito %', 'public.save_my_network_profile(''123'', ''CITY'')';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'NICKNAME_NO_LETTER' then raise exception '5903 FAIL 8: esperado %, obtido %', 'NICKNAME_NO_LETTER', v_msg; end if;
    v_checks := v_checks + 1;
  end;
  begin
    perform public.save_my_network_profile('Ash 829999999', 'CITY');
    raise exception '5903 FAIL 8: aceito %', 'public.save_my_network_profile(''Ash 829999999'', ''CITY'')';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'NICKNAME_DIGITS' then raise exception '5903 FAIL 8: esperado %, obtido %', 'NICKNAME_DIGITS', v_msg; end if;
    v_checks := v_checks + 1;
  end;
  begin
    perform public.save_my_network_profile('MMKYU Oficial', 'CITY');
    raise exception '5903 FAIL 8: aceito %', 'public.save_my_network_profile(''MMKYU Oficial'', ''CITY'')';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'NICKNAME_RESERVED' then raise exception '5903 FAIL 8: esperado %, obtido %', 'NICKNAME_RESERVED', v_msg; end if;
    v_checks := v_checks + 1;
  end;
  begin
    perform public.save_my_network_profile('Treinador', 'WORLD');
    raise exception '5903 FAIL 8: aceito %', 'public.save_my_network_profile(''Treinador'', ''WORLD'')';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'INVALID_REACH' then raise exception '5903 FAIL 8: esperado %, obtido %', 'INVALID_REACH', v_msg; end if;
    v_checks := v_checks + 1;
  end;
  begin
    perform public.save_my_network_profile('Treinador', null);
    raise exception '5903 FAIL 8: aceito %', 'public.save_my_network_profile(''Treinador'', null)';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'INVALID_REACH' then raise exception '5903 FAIL 8: esperado %, obtido %', 'INVALID_REACH', v_msg; end if;
    v_checks := v_checks + 1;
  end;
  begin
    perform public.grant_my_network_consent('MARKETING', 'v1');
    raise exception '5903 FAIL 8: aceito %', 'public.grant_my_network_consent(''MARKETING'', ''v1'')';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'INVALID_PURPOSE' then raise exception '5903 FAIL 8: esperado %, obtido %', 'INVALID_PURPOSE', v_msg; end if;
    v_checks := v_checks + 1;
  end;
  begin
    perform public.revoke_my_network_consent('MARKETING');
    raise exception '5903 FAIL 8: aceito %', 'public.revoke_my_network_consent(''MARKETING'')';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'INVALID_PURPOSE' then raise exception '5903 FAIL 8: esperado %, obtido %', 'INVALID_PURPOSE', v_msg; end if;
    v_checks := v_checks + 1;
  end;
  begin
    perform public.grant_my_network_consent('TERMS_OF_USE', 'v1');
    raise exception '5903 FAIL 8: aceito %', 'public.grant_my_network_consent(''TERMS_OF_USE'', ''v1'')';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'PARTICIPATION_NOT_STARTED' then raise exception '5903 FAIL 8: esperado %, obtido %', 'PARTICIPATION_NOT_STARTED', v_msg; end if;
    v_checks := v_checks + 1;
  end;
  begin
    perform public.activate_my_network_participation();
    raise exception '5903 FAIL 8: aceito %', 'public.activate_my_network_participation()';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'PARTICIPATION_NOT_STARTED' then raise exception '5903 FAIL 8: esperado %, obtido %', 'PARTICIPATION_NOT_STARTED', v_msg; end if;
    v_checks := v_checks + 1;
  end;
  begin
    perform public.pause_my_network_participation();
    raise exception '5903 FAIL 8: aceito %', 'public.pause_my_network_participation()';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'PARTICIPATION_NOT_STARTED' then raise exception '5903 FAIL 8: esperado %, obtido %', 'PARTICIPATION_NOT_STARTED', v_msg; end if;
    v_checks := v_checks + 1;
  end;
  begin
    perform public.resume_my_network_participation();
    raise exception '5903 FAIL 8: aceito %', 'public.resume_my_network_participation()';
  exception when sqlstate '22023' or sqlstate '55000' then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'PARTICIPATION_NOT_STARTED' then raise exception '5903 FAIL 8: esperado %, obtido %', 'PARTICIPATION_NOT_STARTED', v_msg; end if;
    v_checks := v_checks + 1;
  end;

  -- 9. sem registro: sair e revogar não fazem nada
  if public.leave_my_network_participation() ->> 'status' <> 'NOT_PARTICIPANT'
     or public.revoke_my_network_consent('WISHLIST_MATCHING') ->> 'status' <> 'NOT_PARTICIPANT' then
    raise exception '5903 FAIL 9: saída ou revogação sem registro alterou o estado';
  end if;
  v_checks := v_checks + 1;

  -- 10. entrada válida chega à gravação (barrada pelo modo somente leitura)
  begin
    perform public.save_my_network_profile('  Treinador   Ruivo ', 'CITY');
    raise exception '5903 FAIL 10: gravação aceita em transação somente leitura';
  exception when sqlstate '25006' then v_checks := v_checks + 1;
  end;

  -- 11. privilégios
  if pg_catalog.has_table_privilege('anon', 'public.network_consent_document', 'SELECT') or
     pg_catalog.has_table_privilege('authenticated', 'public.network_consent_document', 'SELECT') or
     pg_catalog.has_table_privilege('anon', 'public.network_participation', 'SELECT') or
     pg_catalog.has_table_privilege('authenticated', 'public.network_participation', 'SELECT') or
     pg_catalog.has_table_privilege('anon', 'public.network_consent', 'SELECT') or
     pg_catalog.has_table_privilege('authenticated', 'public.network_consent', 'SELECT') or
     pg_catalog.has_table_privilege('anon', 'public.network_consent_event', 'SELECT') or
     pg_catalog.has_table_privilege('authenticated', 'public.network_consent_event', 'SELECT') or
     pg_catalog.has_function_privilege('anon', 'public.get_my_network_status()', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.save_my_network_profile(text, text)', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.grant_my_network_consent(text, text)', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.revoke_my_network_consent(text)', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.activate_my_network_participation()', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.pause_my_network_participation()', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.resume_my_network_participation()', 'EXECUTE') or
     pg_catalog.has_function_privilege('anon', 'public.leave_my_network_participation()', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_nickname_normalize(text)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_nickname_key(text)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_nickname_issue(text)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_missing_requirements(boolean, boolean, text, text, text[], text[])', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_derived_status(text, text[])', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_effective_reach(text, text, boolean)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_transition(text, text)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_discovery_open()', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_status_for(uuid)', 'EXECUTE') or
     pg_catalog.has_function_privilege('authenticated', 'public.network_apply(uuid, text)', 'EXECUTE') then
    raise exception '5903 FAIL 11: privilégio indevido';
  end if;
  if public.network_discovery_open() then
    raise exception '5903 FAIL 11: descoberta aberta';
  end if;
  v_checks := v_checks + 1;

  raise exception '5903 PASS verificacoes=%', v_checks using errcode = 'C1BOK';
end
$v$;
