/*
================================================================
Projeto.....: Project Mimikyu
Query.......: 5900 - Validação funcional e de isolamento das leituras da P9-2 (5403, 5404)
Versão......: 1.2 (2026-12-02, correção operacional: modo write no manifesto, transação somente
              leitura imposta pelo banco, critério de PASS pelo verificador; 1.1: auditoria P9-2A —
              isolamento nos dois sentidos, paginação nas duas ordens, espécie sem itens, ordem
              inválida; 1.0: rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Executar só pelo executor (P92_VALIDATION_MANIFEST.txt),
              depois da 5403/5404 confirmadas, com autorização expressa.
Canal.......: modo WRITE no manifesto (com --yes) só porque o executor v1.4 aceita em read/gate apenas
              um SELECT único — este arquivo é um bloco DO (precedentes 5898 e 5899). Nada é gravado,
              em três camadas: (1) a PRIMEIRA instrução é SET TRANSACTION READ ONLY, conferida logo em
              seguida e de novo antes da sentinela (qualquer INSERT/UPDATE/DELETE/DDL/nextval na mesma
              transação falharia com 25006, inclusive dentro de função SECURITY DEFINER); (2) o bloco
              só lê e usa set_config local à transação para simular identidades (as DUAS configurações
              lidas por auth.uid() — request.jwt.claim.sub tem precedência sobre request.jwt.claims —
              conferindo auth.uid() depois de cada troca, lição B1 da P8-H); (3) termina SEMPRE em
              exceção, que desfaz a transação inteira.
Alvo........: o titular com mais exemplares de espécie resolvida; a espécie com mais itens dele; um
              segundo titular real (se houver) e uma identidade fictícia sem acervo. Nenhum id ou dado
              de usuário é impresso — só contagens.
Resultado...: o executor v1.4 NÃO reconhece sentinela: TODO erro vira "STOP: erro no passo 2" (exit 2),
              inclusive o esperado — ele nunca declara PASS por engano. PASS é decidido DEPOIS, sobre
              o registro run-…, pelo verificador verify_p92_5900_result.py (README §5): identidade do
              projeto e do manifesto, hashes, gate do passo 1, passo 2 com exit ≠ 0, stdout vazio,
              UMA resposta "unexpected status 400" da Management API cujo JSON tem só "message" =
              "Failed to run sql query: ERROR:  P92OK: 5900 PASS itens=… exemplares=… livres=…
              alocados=… ms=… <estado>" + só linhas CONTEXT de RAISE, contadores coerentes e nenhum
              outro erro. Outro SQLSTATE (P0001 "5900 FAIL n", 22023, 28000, 25006, 42xxx...) ou
              exit 0 = FAIL; resposta desconhecida, truncada ou ambígua = INDETERMINADO. A sentinela
              é o ÚNICO uso de P92OK no texto e é a última instrução do bloco.
Cobre.......: 1 contagens = contagem direta (itens, exemplares, livres, alocados) e livre + alocado =
              total por item; todo item devolvido existe no acervo do titular; 2 paginação nas duas
              ordens (páginas de 1 somam os totais, sem repetir item), página além do fim e espécie
              sem itens vazias;
              3 5404 = espécie da carta; carta sem espécie e variante inexistente → nada;
              4 entradas inválidas → 22023; 5 sem identidade → 28000; 6 identidade fictícia → acervo
              vazio (5404 continua catálogo); 7 segundo titular real → só o acervo dele.
Não cobre...: chamada pelo PostgREST com JWT real (a interface prova na P9-2B) e concorrência.
================================================================
*/

do $v$
declare
  v_owner   uuid;
  v_inv     uuid;
  v_dex     integer;
  v_sp      uuid;
  v_other   uuid;
  v_oinv    uuid;
  v_ghost   uuid := gen_random_uuid();
  v_items   bigint; v_copies bigint; v_free bigint; v_alloc bigint;
  f_items   bigint; f_copies bigint; f_free bigint; f_alloc bigint;
  v_rows    integer; v_bad integer; v_seen integer; v_sum bigint;
  v_var     uuid; v_novar uuid; v_n integer;
  v_state   text;
  t0        timestamptz; v_ms numeric;
begin
  -- 0. Somente leitura imposta pelo banco, antes de qualquer leitura. Dentro do bloco (e não antes
  -- do DO) porque assim vale qualquer que seja a forma como a Management API envia o arquivo; ligar
  -- o modo somente leitura é sempre permitido no meio da transação. Conferido logo em seguida: se
  -- não pegou, FAIL antes de qualquer outra coisa.
  set transaction read only;
  if current_setting('transaction_read_only') <> 'on' then
    raise exception '5900 FAIL 0: transação não ficou somente leitura';
  end if;
  if current_user <> 'postgres' then
    raise exception '5900 FAIL 0: executor diferente de postgres';
  end if;
  if to_regprocedure('public.get_my_species_inventory_items(integer, integer, integer, text)') is null
     or to_regprocedure('public.get_card_variant_species(uuid)') is null then
    raise exception '5900 FAIL 0: 5403/5404 ausentes';
  end if;
  if coalesce(current_setting('request.jwt.claims', true), '') <> '' or coalesce(current_setting('request.jwt.claim.sub', true), '') <> '' then
    raise exception '5900 FAIL 0: sessão já com identidade';
  end if;

  -- Alvo: titular com mais exemplares de espécie resolvida e a espécie com mais itens dele.
  select i.owner_user_id, i.id into v_owner, v_inv
  from public.inventory i
  join public.physical_card pc on pc.inventory_id = i.id
  join public.card_variant cv on cv.id = pc.card_variant_id
  join public.card_primary_species cps on cps.card_id = cv.card_id
  group by i.owner_user_id, i.id
  order by count(*) desc, i.id
  limit 1;
  if v_owner is null then
    raise exception '5900 FAIL 0: nenhum acervo com espécie resolvida';
  end if;
  select s.national_dex_number, s.id into v_dex, v_sp
  from public.physical_card pc
  join public.card_variant cv on cv.id = pc.card_variant_id
  join public.card_primary_species cps on cps.card_id = cv.card_id
  join public.pokemon_species s on s.id = cps.pokemon_species_id
  where pc.inventory_id = v_inv
  group by s.national_dex_number, s.id
  order by count(distinct (pc.card_variant_id, pc.language_id)) desc, s.national_dex_number
  limit 1;

  -- Contagem direta (fonte independente, como dono do banco).
  select count(*), coalesce(sum(n), 0), coalesce(sum(fr), 0), coalesce(sum(al), 0)
    into v_items, v_copies, v_free, v_alloc
  from (select count(*) n, count(*) filter (where ca.id is null) fr, count(*) filter (where ca.id is not null) al
        from public.physical_card pc
        join public.card_variant cv on cv.id = pc.card_variant_id
        join public.card_primary_species cps on cps.card_id = cv.card_id and cps.pokemon_species_id = v_sp
        left join public.collection_allocation ca on ca.physical_card_id = pc.id
        where pc.inventory_id = v_inv
        group by pc.card_variant_id, pc.language_id) g;

  -- Identidade: titular.
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  if auth.uid() is distinct from v_owner then
    raise exception '5900 FAIL 1: auth.uid() não assumiu o titular';
  end if;

  -- 1. Contagens e coerência por item (uma página com tudo).
  t0 := clock_timestamp();
  select count(*), count(*) filter (where r.copies_free + r.copies_allocated <> r.copies_total or r.copies_total < 1),
         max(r.items_total), max(r.copies_sum), max(r.free_sum), max(r.allocated_sum)
    into v_rows, v_bad, f_items, f_copies, f_free, f_alloc
  from public.get_my_species_inventory_items(v_dex, 60, 0) r;
  v_ms := round(extract(epoch from clock_timestamp() - t0) * 1000, 1);
  if v_bad <> 0 then
    raise exception '5900 FAIL 1: livre + alocado <> total em % item(ns)', v_bad;
  end if;
  if f_items <> v_items or f_copies <> v_copies or f_free <> v_free or f_alloc <> v_alloc or f_free + f_alloc <> f_copies then
    raise exception '5900 FAIL 1: totais divergem da contagem direta';
  end if;
  if v_rows <> least(v_items, 60) then
    raise exception '5900 FAIL 1: linhas da página (%) <> min(itens, 60)', v_rows;
  end if;
  -- 1b. Todo item devolvido é do acervo do titular (variante + idioma).
  if exists (select 1 from public.get_my_species_inventory_items(v_dex, 60, 0) r
             where not exists (select 1 from public.physical_card pc join public.language l on l.id = pc.language_id
                               where pc.inventory_id = v_inv and pc.card_variant_id = r.card_variant_id and l.code = r.language_code)) then
    raise exception '5900 FAIL 1: item fora do acervo do titular';
  end if;

  -- 2. Paginação nas duas ordens: páginas de 1 item somam os totais, sem repetir item.
  foreach v_state in array array['SET_NUMBER', 'RECENT'] loop
    select count(*), count(distinct (r.card_variant_id, r.language_code)), coalesce(sum(r.copies_total), 0)
      into v_rows, v_seen, v_sum
    from generate_series(0, least(v_items, 60)::integer - 1) k
    cross join lateral public.get_my_species_inventory_items(v_dex, 1, k, v_state) r;
    if v_rows <> least(v_items, 60) or v_seen <> v_rows or (v_items <= 60 and v_sum <> v_copies) then
      raise exception '5900 FAIL 2: paginação incoerente (%)', v_state;
    end if;
  end loop;
  if exists (select 1 from public.get_my_species_inventory_items(v_dex, 60, 10000)) then
    raise exception '5900 FAIL 2: página além do fim não está vazia';
  end if;
  -- 2b. Espécie sem nenhum item do titular → nada (e sem erro).
  select s.national_dex_number into v_n
  from public.pokemon_species s
  where not exists (select 1 from public.card_primary_species cps
                    join public.card_variant cv on cv.card_id = cps.card_id
                    join public.physical_card pc on pc.card_variant_id = cv.id and pc.inventory_id = v_inv
                    where cps.pokemon_species_id = s.id)
  order by s.national_dex_number limit 1;
  if v_n is not null and exists (select 1 from public.get_my_species_inventory_items(v_n, 60, 0)) then
    raise exception '5900 FAIL 2: espécie sem itens devolveu linhas';
  end if;

  -- 3. 5404: espécie da carta; carta sem espécie e variante inexistente → nada.
  select r.card_variant_id into v_var from public.get_my_species_inventory_items(v_dex, 1, 0) r;
  select count(*) into v_n from public.get_card_variant_species(v_var) s where s.national_dex_number = v_dex;
  if v_n <> 1 then
    raise exception '5900 FAIL 3: 5404 não devolveu a espécie do item';
  end if;
  select cv.id into v_novar
  from public.card_variant cv
  where not exists (select 1 from public.card_primary_species cps where cps.card_id = cv.card_id)
  order by cv.id limit 1;
  if v_novar is not null and exists (select 1 from public.get_card_variant_species(v_novar)) then
    raise exception '5900 FAIL 3: 5404 inventou espécie para carta sem correspondência';
  end if;
  if exists (select 1 from public.get_card_variant_species(gen_random_uuid())) then
    raise exception '5900 FAIL 3: 5404 respondeu para variante inexistente';
  end if;

  -- 4. Entradas inválidas → 22023.
  begin
    perform 1 from public.get_my_species_inventory_items(0, 12, 0);
    raise exception '5900 FAIL 4: espécie 0 aceita';
  exception when sqlstate '22023' then null;
  end;
  begin
    perform 1 from public.get_my_species_inventory_items(v_dex, 61, 0);
    raise exception '5900 FAIL 4: limite 61 aceito';
  exception when sqlstate '22023' then null;
  end;
  begin
    perform 1 from public.get_card_variant_species(null);
    raise exception '5900 FAIL 4: variante nula aceita';
  exception when sqlstate '22023' then null;
  end;
  begin
    perform 1 from public.get_my_species_inventory_items(v_dex, 12, 0, 'NAME');
    raise exception '5900 FAIL 4: ordem inválida aceita';
  exception when sqlstate '22023' then null;
  end;

  -- 6. Identidade fictícia, sem acervo: 5403 vazia; 5404 continua catálogo.
  perform set_config('request.jwt.claim.sub', v_ghost::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_ghost, 'role', 'authenticated')::text, true);
  if auth.uid() is distinct from v_ghost then
    raise exception '5900 FAIL 6: auth.uid() não assumiu a identidade fictícia';
  end if;
  if exists (select 1 from public.get_my_species_inventory_items(v_dex, 60, 0)) then
    raise exception '5900 FAIL 6: identidade sem acervo viu itens';
  end if;
  if not exists (select 1 from public.get_card_variant_species(v_var)) then
    raise exception '5900 FAIL 6: 5404 depende de acervo';
  end if;

  -- 7. Segundo titular real (se houver): só o acervo dele.
  select i.owner_user_id, i.id into v_other, v_oinv
  from public.inventory i where i.owner_user_id <> v_owner order by i.id limit 1;
  v_state := 'sem segundo titular';
  if v_other is not null then
    perform set_config('request.jwt.claim.sub', v_other::text, true);
    perform set_config('request.jwt.claims', json_build_object('sub', v_other, 'role', 'authenticated')::text, true);
    if auth.uid() is distinct from v_other then
      raise exception '5900 FAIL 7: auth.uid() não assumiu o segundo titular';
    end if;
    select count(*) into v_n
    from public.get_my_species_inventory_items(v_dex, 60, 0) r
    where not exists (select 1 from public.physical_card pc
                      where pc.inventory_id = v_oinv and pc.card_variant_id = r.card_variant_id);
    if v_n <> 0 then
      raise exception '5900 FAIL 7: segundo titular viu item fora do acervo dele';
    end if;
    select coalesce(max(r.copies_sum), 0) into f_copies from public.get_my_species_inventory_items(v_dex, 60, 0) r;
    select count(*) into v_sum
    from public.physical_card pc
    join public.card_variant cv on cv.id = pc.card_variant_id
    join public.card_primary_species cps on cps.card_id = cv.card_id and cps.pokemon_species_id = v_sp
    where pc.inventory_id = v_oinv;
    if f_copies <> v_sum then
      raise exception '5900 FAIL 7: totais do segundo titular divergem do acervo dele';
    end if;
    v_state := 'segundo titular testado';
  end if;

  -- 5. Sem identidade → 28000.
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if auth.uid() is not null then
    raise exception '5900 FAIL 5: identidade não foi limpa';
  end if;
  begin
    perform 1 from public.get_my_species_inventory_items(v_dex, 12, 0);
    raise exception '5900 FAIL 5: 5403 sem identidade respondeu';
  exception when sqlstate '28000' then null;
  end;
  begin
    perform 1 from public.get_card_variant_species(v_var);
    raise exception '5900 FAIL 5: 5404 sem identidade respondeu';
  exception when sqlstate '28000' then null;
  end;

  if current_setting('transaction_read_only') <> 'on' then
    raise exception '5900 FAIL 8: transação deixou de ser somente leitura';
  end if;
  raise exception '5900 PASS itens=% exemplares=% livres=% alocados=% ms=% %', v_items, v_copies, v_free, v_alloc, v_ms, v_state
    using errcode = 'P92OK';
end
$v$;
