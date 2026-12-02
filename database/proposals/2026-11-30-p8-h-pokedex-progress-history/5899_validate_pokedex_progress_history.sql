/*
================================================================
Projeto.....: Project Mimikyu
Query.......: 5899 - Validação funcional e de segurança da P8-H (5401), em transação sempre desfeita
Versão......: 1.1 (2026-11-30, correção B1 da auditoria independente: toda identidade simulada grava e
              limpa as DUAS configurações lidas por auth.uid() — request.jwt.claim.sub tem precedência
              sobre request.jwt.claims — e confere auth.uid() logo depois; 1.0: rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Executar só pelo executor (P8H_VALIDATION_MANIFEST.txt),
              depois da 5401 confirmada e ANTES da 5402, com autorização expressa.
Canal.......: a Management API roda o texto inteiro numa transação IMPLÍCITA (precedente 5898 v1.3);
              sem BEGIN/COMMIT. A sentinela final SEMPRE aborta: nada do que o texto grava persiste
              (fotografias, cobertura, execução OUTSIDE_WINDOW, ajustes de cenário).
Escreve e...: para exercitar mudança de objetivo, redução, situação arquivada e falha, o texto altera
desfaz        DENTRO da transação, como dono do banco: gerações do objetivo (pela 5203, como o titular),
              um vínculo de espécie (DELETE de uma atribuição), a situação da coleção e a flag de uma
              geração do catálogo. Tudo é desfeito pela sentinela. Enquanto roda (segundos), a linha da
              coleção e a da geração ficam travadas para escrita de outras sessões.
Quando......: fora da janela de captura (entre 03h15 e 23h50 de Brasília) e com as tabelas da P8-H
              vazias (antes da 5402). Fora disso → FAIL 0, nada é exercitado.
Alvo........: a coleção Pokédex ATIVA mais antiga; o titular só como claim de sessão; uma identidade
              fictícia para isolamento; o membro da coleção, se houver, para coleção compartilhada.
              Nenhum id ou dado de usuário é impresso.
Resultado...: PASS = o executor devolve exatamente o erro SQLSTATE P8HOK com a mensagem iniciada por
              "5899 PASS" (seguida só de tempos medidos). Qualquer outro erro ("5899 FAIL n", 42xxx...)
              ou nenhum erro = FAIL.
Não cobre...: duas sessões simultâneas (trava consultiva), janela 00h–03h real e execução pelo pg_cron:
              ficam para N1/N2 (P8H_N1/N2) e para o roteiro de observação do README.
================================================================
*/

set transaction isolation level repeatable read;

-- 0. Pré-condições e alvo (como dono do banco).
do $$
declare
  v_local timestamp := (clock_timestamp() at time zone 'America/Sao_Paulo');
  v_cid   uuid;
begin
  if current_user <> 'postgres' then
    raise exception '5899 FAIL 0: executor diferente de postgres';
  end if;
  if v_local::time < time '03:15' or v_local::time > time '23:50' then
    raise exception '5899 FAIL 0: executar entre 03h15 e 23h50 de Brasília';
  end if;
  if exists (select 1 from public.pokedex_progress_snapshot) or exists (select 1 from public.pokedex_progress_coverage)
     or exists (select 1 from public.pokedex_progress_capture_run) or exists (select 1 from public.pokedex_progress_snapshot_generation)
     or exists (select 1 from cron.job j where j.jobname = 'pokedex-progress-daily-capture') then
    raise exception '5899 FAIL 0: P8-H já tem histórico ou agendamento (validar antes da 5402)';
  end if;
  select c.id into v_cid
  from public.collection c
  join public.collection_reference cr on cr.collection_id = c.id and cr.reference_kind = 'POKEDEX'
  join public.collection_pokedex_reference cpr on cpr.collection_reference_id = cr.id
  where c.mode = 'REFERENCE_BASED' and c.completion_policy = 'REFERENCE_POSITION' and c.lifecycle_status = 'ACTIVE'
  order by c.created_at, c.id
  limit 1;
  if v_cid is null then
    raise exception '5899 FAIL 0: nenhuma coleção Pokédex ativa';
  end if;
  perform set_config('p8h.cid', v_cid::text, true);
  perform set_config('p8h.d0', (v_local::date - 40)::text, true);
  perform set_config('p8h.r2f', (select md5(string_agg(x, '|')) from (
      select (select count(*) from public.collection_completion_snapshot)::text
      union all select (select count(*) from public.collection_completion_coverage)::text
      union all select (select count(*) from public.collection_completion_capture_run)::text
      union all select coalesce((select max(k.covered_to)::text from public.collection_completion_coverage k), '')) z(x)), true);
  perform set_config('p8h.ms', '', true);
end;
$$;

-- 1. Rotina diária em modo sem escrita: alcança todas as coleções Pokédex, nada grava, identidade limpa.
do $$
declare
  j jsonb := internal.capture_pokedex_progress(true);
  v_n integer := (select count(*) from public.collection c
                  join public.collection_reference cr on cr.collection_id = c.id and cr.reference_kind = 'POKEDEX'
                  join public.collection_pokedex_reference cpr on cpr.collection_reference_id = cr.id
                  where c.mode = 'REFERENCE_BASED' and c.completion_policy = 'REFERENCE_POSITION');
begin
  if j->>'status' <> 'COMPLETED' or (j->>'expected')::int <> v_n or (j->>'processed')::int <> v_n or v_n = 0
     or (j->>'failed')::int <> 0 or (j->>'written')::int <> 0 or not (j->>'identity_clear')::boolean then
    raise exception '5899 FAIL 1: modo sem escrita %', j - 'run_id' - 'reference_day';
  end if;
  if exists (select 1 from public.pokedex_progress_snapshot) or exists (select 1 from public.pokedex_progress_coverage)
     or exists (select 1 from public.pokedex_progress_capture_run) then
    raise exception '5899 FAIL 1: modo sem escrita gravou';
  end if;
  perform set_config('p8h.ms', 'seco=' || (j->>'ms'), true);
end;
$$;

-- 2. Janela: fora de 00h–03h a rotina real só registra OUTSIDE_WINDOW (desfeito pela sentinela).
do $$
declare
  j jsonb := internal.capture_pokedex_progress(false);
begin
  if j->>'status' <> 'OUTSIDE_WINDOW'
     or exists (select 1 from public.pokedex_progress_snapshot) or exists (select 1 from public.pokedex_progress_coverage)
     or (select count(*) from public.pokedex_progress_capture_run where status = 'OUTSIDE_WINDOW') <> 1 then
    raise exception '5899 FAIL 2: janela de captura';
  end if;
end;
$$;

-- 3. Primeira fotografia = valor real (fonte independente) e vetor coerente com 5188/5201.
do $$
declare
  v_cid uuid := current_setting('p8h.cid')::uuid;
  d0 date := current_setting('p8h.d0')::date;
  v_out text;
  v_owner uuid;
  v_total integer; v_conq integer;
  v_c_total bigint; v_c_conq bigint; v_c_pct numeric;
  v_g integer; v_g_ok boolean;
  v_fp text;
  l record;
  t0 timestamptz := clock_timestamp();
begin
  v_out := internal.capture_pokedex_progress_collection(v_cid, d0, null, true);
  perform set_config('p8h.ms', current_setting('p8h.ms') || ' fechamento=' || round(extract(epoch from clock_timestamp() - t0) * 1000, 1), true);
  if v_out <> 'written' then
    raise exception '5899 FAIL 3a: primeiro fechamento = %', v_out;
  end if;
  if coalesce(current_setting('request.jwt.claims', true), '') <> '' or coalesce(current_setting('request.jwt.claim.sub', true), '') <> '' then
    raise exception '5899 FAIL 3b: identidade não foi limpa';
  end if;

  -- Fonte independente (SQL próprio, como dono do banco): escopo e espécies com vínculo.
  with t as (
    select cr.id as ref, cpr.pokedex_id, cpr.scope_kind
    from public.collection_reference cr
    join public.collection_pokedex_reference cpr on cpr.collection_reference_id = cr.id
    where cr.collection_id = v_cid and cr.reference_kind = 'POKEDEX'),
  scope as (
    select pp.id
    from t
    join public.pokedex_position pp on pp.pokedex_id = t.pokedex_id
    join public.pokemon_species sp on sp.id = pp.species_id
    where t.scope_kind = 'FULL_REFERENCE'
       or exists (select 1 from public.collection_pokedex_scope_generation g where g.collection_reference_id = t.ref and g.generation_id = sp.generation_id)),
  sat as (
    select distinct a.pokedex_position_id
    from public.collection_allocation ca
    join public.collection_pokedex_position_assignment a on a.collection_allocation_id = ca.id
    where ca.collection_id = v_cid)
  select (select count(*) from scope), (select count(*) from scope s join sat on sat.pokedex_position_id = s.id)
    into v_total, v_conq;

  select * into l from public.pokedex_progress_snapshot where collection_id = v_cid and reference_day = d0;
  if l.total_species <> v_total or l.conquered_species <> v_conq or not l.opens_coverage or l.run_id is not null
     or l.lifecycle_status <> 'ACTIVE' or l.captured_at is null then
    raise exception '5899 FAIL 3c: fotografia diferente do valor real';
  end if;
  if (select count(*) from public.pokedex_progress_coverage where collection_id = v_cid) <> 1
     or not exists (select 1 from public.pokedex_progress_coverage where collection_id = v_cid and covered_from = d0 and covered_to = d0) then
    raise exception '5899 FAIL 3d: cobertura inicial';
  end if;

  -- Canônicas (5188/5201) com a identidade do titular, como a interface leria.
  select c.owner_user_id into v_owner from public.collection c where c.id = v_cid;
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  if (select auth.uid()) is distinct from v_owner then
    raise exception '5899 FAIL 3i: identidade simulada do titular não vale para auth.uid()';
  end if;
  select r.total_positions, r.satisfied_positions, r.progress_percentage into v_c_total, v_c_conq, v_c_pct
  from public.collection_completion_summary(v_cid) r;
  select count(*), bool_and(exists (select 1 from public.pokedex_progress_snapshot_generation x
                                    where x.collection_id = v_cid and x.reference_day = d0 and x.generation_code = g.generation_code
                                      and x.generation_ordinal = g.generation_ordinal and x.species_count = g.species_count
                                      and x.conquered_count = g.satisfied_count and x.is_selected = g.is_selected))
    into v_g, v_g_ok
  from public.get_my_pokedex_generation_options(v_cid) g;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if (select auth.uid()) is not null then
    raise exception '5899 FAIL 3j: identidade simulada não foi limpa';
  end if;
  if l.total_species <> v_c_total or l.conquered_species <> v_c_conq or l.progress_percentage <> v_c_pct then
    raise exception '5899 FAIL 3e: fotografia diferente da 5188';
  end if;
  if v_g = 0 or not v_g_ok or (select count(*) from public.pokedex_progress_snapshot_generation where collection_id = v_cid and reference_day = d0) <> v_g then
    raise exception '5899 FAIL 3f: vetor por geração diferente da 5201';
  end if;
  if (select sum(species_count) filter (where is_selected) from public.pokedex_progress_snapshot_generation where collection_id = v_cid and reference_day = d0) <> l.total_species
     or (select sum(conquered_count) filter (where is_selected) from public.pokedex_progress_snapshot_generation where collection_id = v_cid and reference_day = d0) <> l.conquered_species then
    raise exception '5899 FAIL 3g: soma das gerações selecionadas diferente dos totais';
  end if;
  v_fp := md5(md5((select p.prosrc from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.collection_completion_summary(uuid)')))
              || ':' || md5((select p.prosrc from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_generation_options(uuid)'))));
  if l.rule_fingerprint <> v_fp then
    raise exception '5899 FAIL 3h: versão da regra';
  end if;
end;
$$;

-- 4. Nunca retroativo nem futuro; argumentos e alvo inválidos recusados.
do $$
declare
  v_cid uuid := current_setting('p8h.cid')::uuid;
  d0 date := current_setting('p8h.d0')::date;
  v_today date := (clock_timestamp() at time zone 'America/Sao_Paulo')::date;
  v_r2f uuid := (select c.id from public.collection c where c.completion_policy in ('STANDARD_SET', 'MASTER_SET') order by c.id limit 1);
  e text;
begin
  begin perform internal.capture_pokedex_progress_collection(v_cid, d0 - 1, null, true); e := 'ok'; exception when others then e := sqlerrm; end;
  if e <> 'P8H_RETROACTIVE_DAY' then raise exception '5899 FAIL 4a: dia anterior = %', e; end if;
  begin perform internal.capture_pokedex_progress_collection(v_cid, v_today, null, true); e := 'ok'; exception when others then e := sqlerrm; end;
  if e <> 'P8H_FUTURE_DAY' then raise exception '5899 FAIL 4b: dia corrente = %', e; end if;
  begin perform internal.capture_pokedex_progress_collection(v_cid, v_today + 3, null, false); e := 'ok'; exception when others then e := sqlerrm; end;
  if e <> 'P8H_FUTURE_DAY' then raise exception '5899 FAIL 4c: dia futuro = %', e; end if;
  begin perform internal.capture_pokedex_progress_collection(null, d0 + 1, null, true); e := 'ok'; exception when others then e := sqlstate; end;
  if e <> '22023' then raise exception '5899 FAIL 4d: argumento nulo = %', e; end if;
  begin perform internal.capture_pokedex_progress_collection(gen_random_uuid(), d0 + 1, null, true); e := 'ok'; exception when others then e := sqlerrm; end;
  if e <> 'P8H_NOT_POKEDEX' then raise exception '5899 FAIL 4e: coleção inexistente = %', e; end if;
  if v_r2f is not null then
    begin perform internal.capture_pokedex_progress_collection(v_r2f, d0 + 1, null, true); e := 'ok'; exception when others then e := sqlerrm; end;
    if e <> 'P8H_NOT_POKEDEX' then raise exception '5899 FAIL 4f: coleção de Set = %', e; end if;
  end if;
  if (select count(*) from public.pokedex_progress_snapshot) <> 1 or (select count(*) from public.pokedex_progress_coverage) <> 1 then
    raise exception '5899 FAIL 4g: recusa deixou escrita';
  end if;
end;
$$;

-- 5. Idempotência (mesmo dia) e 6. continuidade sem mudança (estende cobertura, sem fotografia).
do $$
declare
  v_cid uuid := current_setting('p8h.cid')::uuid;
  d0 date := current_setting('p8h.d0')::date;
  v_out text;
begin
  v_out := internal.capture_pokedex_progress_collection(v_cid, d0, null, true);
  if v_out <> 'skipped' or (select count(*) from public.pokedex_progress_snapshot) <> 1
     or (select count(*) from public.pokedex_progress_snapshot_generation where reference_day <> d0) <> 0 then
    raise exception '5899 FAIL 5: mesmo dia = %', v_out;
  end if;
  v_out := internal.capture_pokedex_progress_collection(v_cid, d0 + 1, null, true);
  if v_out <> 'processed' or (select count(*) from public.pokedex_progress_snapshot) <> 1
     or not exists (select 1 from public.pokedex_progress_coverage where collection_id = v_cid and covered_from = d0 and covered_to = d0 + 1)
     or (select count(*) from public.pokedex_progress_coverage) <> 1 then
    raise exception '5899 FAIL 6: continuidade = %', v_out;
  end if;
end;
$$;

-- 7. Lacuna e retomada: nova observação e novo intervalo; a lacuna nunca é preenchida depois.
do $$
declare
  v_cid uuid := current_setting('p8h.cid')::uuid;
  d0 date := current_setting('p8h.d0')::date;
  v_out text;
  e text;
  a record; b record;
begin
  v_out := internal.capture_pokedex_progress_collection(v_cid, d0 + 4, null, true);
  select * into a from public.pokedex_progress_snapshot where collection_id = v_cid and reference_day = d0;
  select * into b from public.pokedex_progress_snapshot where collection_id = v_cid and reference_day = d0 + 4;
  if v_out <> 'written' or not b.opens_coverage or b.total_species <> a.total_species or b.conquered_species <> a.conquered_species
     or (select count(*) from public.pokedex_progress_coverage where collection_id = v_cid) <> 2
     or not exists (select 1 from public.pokedex_progress_coverage where collection_id = v_cid and covered_from = d0 + 4 and covered_to = d0 + 4) then
    raise exception '5899 FAIL 7a: retomada = %', v_out;
  end if;
  begin perform internal.capture_pokedex_progress_collection(v_cid, d0 + 2, null, true); e := 'ok'; exception when others then e := sqlerrm; end;
  if e <> 'P8H_RETROACTIVE_DAY' then raise exception '5899 FAIL 7b: preenchimento da lacuna = %', e; end if;
end;
$$;

-- 8. Mudança de objetivo: remover e incluir de novo uma geração (pela 5203, como o titular).
do $$
declare
  v_cid uuid := current_setting('p8h.cid')::uuid;
  d0 date := current_setting('p8h.d0')::date;
  v_owner uuid := (select c.owner_user_id from public.collection c where c.id = v_cid);
  v_all text[];
  v_less text[];
  v_drop text;
  v_out text;
  p record; n record; gp record; gn record;
  v_kept_p bigint; v_kept_n bigint;
begin
  select array_agg(x.generation_code order by x.generation_ordinal) into v_all
  from public.pokedex_progress_snapshot_generation x where x.collection_id = v_cid and x.reference_day = d0 + 4 and x.is_selected;
  if coalesce(cardinality(v_all), 0) < 2 then
    raise exception '5899 FAIL 8a: objetivo com menos de duas gerações (cenário não exercitável)';
  end if;
  v_drop := v_all[cardinality(v_all)];
  v_less := v_all[1:cardinality(v_all) - 1];

  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  if (select auth.uid()) is distinct from v_owner then
    raise exception '5899 FAIL 8e: identidade simulada do titular não vale para auth.uid()';
  end if;
  perform 1 from public.set_my_pokedex_generations(v_cid, v_less);
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if (select auth.uid()) is not null then
    raise exception '5899 FAIL 8f: identidade simulada não foi limpa';
  end if;

  v_out := internal.capture_pokedex_progress_collection(v_cid, d0 + 5, null, true);
  select * into p from public.pokedex_progress_snapshot where collection_id = v_cid and reference_day = d0 + 4;
  select * into n from public.pokedex_progress_snapshot where collection_id = v_cid and reference_day = d0 + 5;
  select * into gp from public.pokedex_progress_snapshot_generation where collection_id = v_cid and reference_day = d0 + 4 and generation_code = v_drop;
  select * into gn from public.pokedex_progress_snapshot_generation where collection_id = v_cid and reference_day = d0 + 5 and generation_code = v_drop;
  if v_out <> 'written' or n.opens_coverage or not gp.is_selected or gn.is_selected
     or gn.species_count <> gp.species_count or gn.conquered_count <> gp.conquered_count
     or n.total_species <> p.total_species - gp.species_count or n.conquered_species <> p.conquered_species - gp.conquered_count then
    raise exception '5899 FAIL 8b: remoção de geração = %', v_out;
  end if;
  -- "Variação nas gerações mantidas" (selecionadas nas duas fotografias) = 0 neste cenário.
  select sum(conquered_count) into v_kept_p from public.pokedex_progress_snapshot_generation
  where collection_id = v_cid and reference_day = d0 + 4 and generation_code = any(v_less);
  select sum(conquered_count) into v_kept_n from public.pokedex_progress_snapshot_generation
  where collection_id = v_cid and reference_day = d0 + 5 and generation_code = any(v_less) and is_selected;
  if v_kept_p is distinct from v_kept_n then
    raise exception '5899 FAIL 8c: variação nas gerações mantidas deveria ser zero';
  end if;

  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  if (select auth.uid()) is distinct from v_owner then
    raise exception '5899 FAIL 8g: identidade simulada do titular não vale para auth.uid()';
  end if;
  perform 1 from public.set_my_pokedex_generations(v_cid, v_all);
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if (select auth.uid()) is not null then
    raise exception '5899 FAIL 8h: identidade simulada não foi limpa';
  end if;
  v_out := internal.capture_pokedex_progress_collection(v_cid, d0 + 6, null, true);
  select * into n from public.pokedex_progress_snapshot where collection_id = v_cid and reference_day = d0 + 6;
  if v_out <> 'written' or n.total_species <> p.total_species or n.conquered_species <> p.conquered_species
     or not (select x.is_selected from public.pokedex_progress_snapshot_generation x
             where x.collection_id = v_cid and x.reference_day = d0 + 6 and x.generation_code = v_drop) then
    raise exception '5899 FAIL 8d: inclusão de geração = %', v_out;
  end if;
end;
$$;

-- 9. Redução: um vínculo removido diminui as conquistadas; a fotografia registra só a mudança observada.
do $$
declare
  v_cid uuid := current_setting('p8h.cid')::uuid;
  d0 date := current_setting('p8h.d0')::date;
  v_alloc uuid;
  v_pos uuid;
  v_code text;
  v_out text;
  p record; n record;
begin
  select a.collection_allocation_id, a.pokedex_position_id into v_alloc, v_pos
  from public.collection_allocation ca
  join public.collection_pokedex_position_assignment a on a.collection_allocation_id = ca.id
  where ca.collection_id = v_cid
    and (select count(*) from public.collection_allocation ca2
         join public.collection_pokedex_position_assignment a2 on a2.collection_allocation_id = ca2.id
         where ca2.collection_id = v_cid and a2.pokedex_position_id = a.pokedex_position_id) = 1
  order by a.pokedex_position_id
  limit 1;
  if v_alloc is null then
    raise exception '5899 FAIL 9a: nenhum vínculo único para exercitar a redução';
  end if;
  select g.code::text into v_code
  from public.pokedex_position pp join public.pokemon_species s on s.id = pp.species_id join public.pokemon_generation g on g.id = s.generation_id
  where pp.id = v_pos;
  perform set_config('p8h.pos', v_pos::text, true);

  delete from public.collection_pokedex_position_assignment where collection_allocation_id = v_alloc;

  v_out := internal.capture_pokedex_progress_collection(v_cid, d0 + 7, null, true);
  select * into p from public.pokedex_progress_snapshot where collection_id = v_cid and reference_day = d0 + 6;
  select * into n from public.pokedex_progress_snapshot where collection_id = v_cid and reference_day = d0 + 7;
  if v_out <> 'written' or n.conquered_species <> p.conquered_species - 1 or n.total_species <> p.total_species
     or (select x.conquered_count from public.pokedex_progress_snapshot_generation x where x.collection_id = v_cid and x.reference_day = d0 + 7 and x.generation_code = v_code)
        <> (select x.conquered_count from public.pokedex_progress_snapshot_generation x where x.collection_id = v_cid and x.reference_day = d0 + 6 and x.generation_code = v_code) - 1 then
    raise exception '5899 FAIL 9b: redução = %', v_out;
  end if;
end;
$$;

-- 10. Último fechamento × agora; consultar o histórico não grava nada.
do $$
declare
  v_cid uuid := current_setting('p8h.cid')::uuid;
  d0 date := current_setting('p8h.d0')::date;
  v_owner uuid := (select c.owner_user_id from public.collection c where c.id = v_cid);
  v_alloc uuid;
  v_before integer := (select count(*) from public.pokedex_progress_snapshot) + (select count(*) from public.pokedex_progress_coverage);
  h jsonb;
  v_now bigint;
  t0 timestamptz;
  v_ms numeric;
begin
  select a.collection_allocation_id into v_alloc
  from public.collection_allocation ca
  join public.collection_pokedex_position_assignment a on a.collection_allocation_id = ca.id
  where ca.collection_id = v_cid and a.pokedex_position_id <> current_setting('p8h.pos')::uuid
    and (select count(*) from public.collection_allocation ca2
         join public.collection_pokedex_position_assignment a2 on a2.collection_allocation_id = ca2.id
         where ca2.collection_id = v_cid and a2.pokedex_position_id = a.pokedex_position_id) = 1
  order by a.pokedex_position_id
  limit 1;
  if v_alloc is null then
    raise exception '5899 FAIL 10a: nenhum segundo vínculo único';
  end if;
  delete from public.collection_pokedex_position_assignment where collection_allocation_id = v_alloc;

  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  if (select auth.uid()) is distinct from v_owner then
    raise exception '5899 FAIL 10f: identidade simulada do titular não vale para auth.uid()';
  end if;
  set local role authenticated;
  t0 := clock_timestamp();
  h := public.get_my_pokedex_progress_history(v_cid);
  v_ms := round(extract(epoch from clock_timestamp() - t0) * 1000, 1);
  select r.satisfied_positions into v_now from public.collection_completion_summary(v_cid) r;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if (select auth.uid()) is not null then
    raise exception '5899 FAIL 10g: identidade simulada não foi limpa';
  end if;
  perform set_config('p8h.ms', current_setting('p8h.ms') || ' leitura=' || v_ms, true);

  if (select count(*) from public.pokedex_progress_snapshot) + (select count(*) from public.pokedex_progress_coverage) <> v_before then
    raise exception '5899 FAIL 10b: a leitura gravou';
  end if;
  if (h->>'tracking_since')::date <> d0 or (h->>'last_covered_day')::date <> d0 + 7
     or jsonb_array_length(h->'coverage') <> 2 or jsonb_array_length(h->'snapshots') <> (select count(*) from public.pokedex_progress_snapshot)
     or ((h->'snapshots'->-1)->>'conquered')::bigint <> v_now + 1 then
    raise exception '5899 FAIL 10c: histórico x agora';
  end if;
  if exists (select 1 from jsonb_array_elements(h->'snapshots') s
             where jsonb_array_length(s->'generations') = 0
                or (select sum((g->>'species')::bigint) filter (where (g->>'selected')::boolean) from jsonb_array_elements(s->'generations') g) <> (s->>'total')::bigint
                or (select sum((g->>'conquered')::bigint) filter (where (g->>'selected')::boolean) from jsonb_array_elements(s->'generations') g) <> (s->>'conquered')::bigint) then
    raise exception '5899 FAIL 10d: fotografia lida com vetor incoerente';
  end if;

  if internal.capture_pokedex_progress_collection(v_cid, d0 + 8, null, true) <> 'written' then
    raise exception '5899 FAIL 10e: segunda redução não registrada';
  end if;
end;
$$;

-- 11. Versão da regra: sem mudança nada é gravado; versão diferente gera nova observação.
do $$
declare
  v_cid uuid := current_setting('p8h.cid')::uuid;
  d0 date := current_setting('p8h.d0')::date;
  v_out text;
  p record; n record;
begin
  v_out := internal.capture_pokedex_progress_collection(v_cid, d0 + 9, null, true);
  if v_out <> 'processed' or exists (select 1 from public.pokedex_progress_snapshot where reference_day = d0 + 9) then
    raise exception '5899 FAIL 11a: dia sem mudança gravou = %', v_out;
  end if;
  update public.pokedex_progress_snapshot set rule_fingerprint = md5('5899-outra-regra')
  where collection_id = v_cid and reference_day = d0 + 8;
  v_out := internal.capture_pokedex_progress_collection(v_cid, d0 + 10, null, true);
  select * into p from public.pokedex_progress_snapshot where collection_id = v_cid and reference_day = d0 + 8;
  select * into n from public.pokedex_progress_snapshot where collection_id = v_cid and reference_day = d0 + 10;
  if v_out <> 'written' or n.rule_fingerprint = p.rule_fingerprint or n.opens_coverage
     or n.total_species <> p.total_species or n.conquered_species <> p.conquered_species then
    raise exception '5899 FAIL 11b: mudança de regra = %', v_out;
  end if;
end;
$$;

-- 12. Falha de captura (vetor incoerente com a 5188): a coleção falha sem escrita, a rotina registra
--     o código e a identidade fica limpa; o dia vira lacuna e a retomada abre novo intervalo.
do $$
declare
  v_cid uuid := current_setting('p8h.cid')::uuid;
  d0 date := current_setting('p8h.d0')::date;
  v_gen text := (select x.generation_code from public.pokedex_progress_snapshot_generation x
                 where x.collection_id = v_cid and x.reference_day = d0 + 10 and x.is_selected and x.species_count > 0
                 order by x.generation_ordinal desc limit 1);
  v_snap integer;
  e text;
  j jsonb;
begin
  update public.pokemon_generation set is_active = false where code = v_gen;
  v_snap := (select count(*) from public.pokedex_progress_snapshot);
  begin perform internal.capture_pokedex_progress_collection(v_cid, d0 + 11, null, true); e := 'ok'; exception when others then e := sqlerrm; end;
  if e <> 'P8H_GENERATION_MISMATCH' or (select count(*) from public.pokedex_progress_snapshot) <> v_snap
     or exists (select 1 from public.pokedex_progress_coverage where collection_id = v_cid and covered_to >= d0 + 11) then
    raise exception '5899 FAIL 12a: falha deixou escrita ou não foi detectada = %', e;
  end if;
  j := internal.capture_pokedex_progress(true);
  if (j->>'failed')::int < 1 or j->>'last_error_code' <> 'P8H_GENERATION_MISMATCH' or j->>'status' = 'COMPLETED'
     or not (j->>'identity_clear')::boolean then
    raise exception '5899 FAIL 12b: rotina diante de falha %', j - 'run_id' - 'reference_day';
  end if;
  update public.pokemon_generation set is_active = true where code = v_gen;
  if internal.capture_pokedex_progress_collection(v_cid, d0 + 12, null, true) <> 'written'
     or not (select l.opens_coverage from public.pokedex_progress_snapshot l where l.collection_id = v_cid and l.reference_day = d0 + 12) then
    raise exception '5899 FAIL 12c: retomada depois da falha';
  end if;
  -- Mecanismo da limpeza em falha: configuração local gravada dentro de um bloco que falha é desfeita.
  begin
    perform set_config('request.jwt.claim.sub', gen_random_uuid()::text, true);
    perform set_config('request.jwt.claims', json_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
    raise exception 'p8h-falha-simulada';
  exception when others then null;
  end;
  if coalesce(current_setting('request.jwt.claims', true), '') <> '' or coalesce(current_setting('request.jwt.claim.sub', true), '') <> '' then
    raise exception '5899 FAIL 12d: identidade sobreviveu à falha';
  end if;
end;
$$;

-- 13. Coleção arquivada: o acompanhamento continua e a situação entra na fotografia.
do $$
declare
  v_cid uuid := current_setting('p8h.cid')::uuid;
  d0 date := current_setting('p8h.d0')::date;
  v_out text;
  p record; n record;
begin
  update public.collection set lifecycle_status = 'ARCHIVED', archived_at = now() where id = v_cid;
  v_out := internal.capture_pokedex_progress_collection(v_cid, d0 + 13, null, true);
  select * into p from public.pokedex_progress_snapshot where collection_id = v_cid and reference_day = d0 + 12;
  select * into n from public.pokedex_progress_snapshot where collection_id = v_cid and reference_day = d0 + 13;
  if v_out <> 'written' or n.lifecycle_status <> 'ARCHIVED' or n.total_species <> p.total_species or n.conquered_species <> p.conquered_species then
    raise exception '5899 FAIL 13: arquivada = %', v_out;
  end if;
end;
$$;

-- 14. Isolamento e permissões (identidades simuladas nas duas configurações lidas por auth.uid()).
do $$
declare
  v_cid uuid := current_setting('p8h.cid')::uuid;
  v_owner uuid := (select c.owner_user_id from public.collection c where c.id = v_cid);
  v_member uuid := (select m.user_id from public.collection_membership m where m.collection_id = v_cid and m.user_id <> v_owner order by m.id limit 1);
  v_other uuid := (select c.id from public.collection c where c.completion_policy in ('STANDARD_SET', 'MASTER_SET') order by c.id limit 1);
  v_other_owner uuid := (select c.owner_user_id from public.collection c where c.id = v_other);
  v_stranger uuid := gen_random_uuid();
  e text; m1 text; m2 text;
  h jsonb;
begin
  -- anon
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  set local role anon;
  begin perform public.get_my_pokedex_progress_history(v_cid); e := 'ok'; exception when others then e := sqlstate; end;
  if e <> '42501' then reset role; raise exception '5899 FAIL 14a: anon leu = %', e; end if;
  begin perform 1 from public.pokedex_progress_snapshot limit 1; e := 'ok'; exception when others then e := sqlstate; end;
  if e <> '42501' then reset role; raise exception '5899 FAIL 14b: anon leu tabela = %', e; end if;
  reset role;

  -- service_role
  set local role service_role;
  begin perform public.get_my_pokedex_progress_history(v_cid); e := 'ok'; exception when others then e := sqlstate; end;
  if e <> '42501' then reset role; raise exception '5899 FAIL 14c: service_role leu = %', e; end if;
  begin perform 1 from public.pokedex_progress_coverage limit 1; e := 'ok'; exception when others then e := sqlstate; end;
  if e <> '42501' then reset role; raise exception '5899 FAIL 14d: service_role leu tabela = %', e; end if;
  begin perform internal.capture_pokedex_progress(true); e := 'ok'; exception when others then e := sqlstate; end;
  if e <> '42501' then reset role; raise exception '5899 FAIL 14e: service_role executou a rotina = %', e; end if;
  reset role;

  -- authenticated sem identidade
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  if (select auth.uid()) is not null then
    raise exception '5899 FAIL 14s: sessão sem identidade tem auth.uid()';
  end if;
  set local role authenticated;
  begin perform public.get_my_pokedex_progress_history(v_cid); e := 'ok'; exception when others then e := sqlstate; end;
  reset role;
  if e <> '28000' then raise exception '5899 FAIL 14f: sem identidade = %', e; end if;

  -- outra conta (fictícia): resposta neutra e igual à de coleção inexistente; nada interno alcançável
  perform set_config('request.jwt.claim.sub', v_stranger::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_stranger, 'role', 'authenticated')::text, true);
  if (select auth.uid()) is distinct from v_stranger then
    raise exception '5899 FAIL 14o: identidade simulada não vale para auth.uid()';
  end if;
  set local role authenticated;
  begin perform public.get_my_pokedex_progress_history(v_cid); e := 'ok'; exception when others then e := sqlstate; m1 := sqlerrm; end;
  begin perform public.get_my_pokedex_progress_history(gen_random_uuid()); exception when others then m2 := sqlerrm; end;
  if e <> 'P0002' or m1 is distinct from m2 then reset role; raise exception '5899 FAIL 14g: outra conta = %', e; end if;
  begin perform public.get_my_pokedex_progress_history(null); e := 'ok'; exception when others then e := sqlstate; end;
  if e <> '22023' then reset role; raise exception '5899 FAIL 14h: argumento nulo = %', e; end if;
  begin perform 1 from public.pokedex_progress_snapshot_generation limit 1; e := 'ok'; exception when others then e := sqlstate; end;
  if e <> '42501' then reset role; raise exception '5899 FAIL 14i: tabela legível = %', e; end if;
  begin perform 1 from public.pokedex_progress_capture_run limit 1; e := 'ok'; exception when others then e := sqlstate; end;
  if e <> '42501' then reset role; raise exception '5899 FAIL 14j: execuções legíveis = %', e; end if;
  begin perform internal.capture_pokedex_progress_collection(v_cid, current_date - 1, null, false); e := 'ok'; exception when others then e := sqlstate; end;
  if e <> '42501' then reset role; raise exception '5899 FAIL 14k: rotina interna alcançável = %', e; end if;
  reset role;

  -- membro da coleção compartilhada (se existir): nada do histórico
  if v_member is not null then
    perform set_config('request.jwt.claim.sub', v_member::text, true);
    perform set_config('request.jwt.claims', json_build_object('sub', v_member, 'role', 'authenticated')::text, true);
    if (select auth.uid()) is distinct from v_member then
      raise exception '5899 FAIL 14p: identidade simulada não vale para auth.uid()';
    end if;
    set local role authenticated;
    begin perform public.get_my_pokedex_progress_history(v_cid); e := 'ok'; exception when others then e := sqlstate; end;
    reset role;
    if e <> 'P0002' then raise exception '5899 FAIL 14l: membro leu o histórico = %', e; end if;
  end if;

  -- titular de uma coleção de Set: a leitura da P8-H recusa outro tipo de coleção
  if v_other is not null then
    perform set_config('request.jwt.claim.sub', v_other_owner::text, true);
    perform set_config('request.jwt.claims', json_build_object('sub', v_other_owner, 'role', 'authenticated')::text, true);
    if (select auth.uid()) is distinct from v_other_owner then
      raise exception '5899 FAIL 14q: identidade simulada não vale para auth.uid()';
    end if;
    set local role authenticated;
    begin perform public.get_my_pokedex_progress_history(v_other); e := 'ok'; exception when others then e := sqlstate; end;
    reset role;
    if e <> 'P0002' then raise exception '5899 FAIL 14m: coleção de Set lida pela P8-H = %', e; end if;
  end if;

  -- titular (coleção arquivada no passo 13): lê
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  if (select auth.uid()) is distinct from v_owner then
    raise exception '5899 FAIL 14r: identidade simulada não vale para auth.uid()';
  end if;
  set local role authenticated;
  begin h := public.get_my_pokedex_progress_history(v_cid); e := 'ok'; exception when others then e := sqlstate; end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if (select auth.uid()) is not null then
    raise exception '5899 FAIL 14t: identidade simulada não foi limpa';
  end if;
  if e <> 'ok' or ((h->'snapshots'->-1)->>'lifecycle_status') <> 'ARCHIVED' then
    raise exception '5899 FAIL 14n: titular = %', e;
  end if;
  perform set_config('p8h.ms', current_setting('p8h.ms') || case when v_member is null then ' membro=ausente' else ' membro=testado' end, true);
end;
$$;

-- 15. Exclusão (catálogo) e preservação do R2-F.
do $$
begin
  if (select count(*) from pg_catalog.pg_constraint k where k.contype = 'f' and k.confdeltype = 'c'
      and ((k.conrelid in (to_regclass('public.pokedex_progress_snapshot'), to_regclass('public.pokedex_progress_coverage')) and k.confrelid = to_regclass('public.collection'))
        or (k.conrelid = to_regclass('public.pokedex_progress_snapshot_generation') and k.confrelid = to_regclass('public.pokedex_progress_snapshot')))) <> 3 then
    raise exception '5899 FAIL 15a: exclusão da coleção não leva o histórico';
  end if;
  if (select md5(string_agg(x, '|')) from (
        select (select count(*) from public.collection_completion_snapshot)::text
        union all select (select count(*) from public.collection_completion_coverage)::text
        union all select (select count(*) from public.collection_completion_capture_run)::text
        union all select coalesce((select max(k.covered_to)::text from public.collection_completion_coverage k), '')) z(x)) <> current_setting('p8h.r2f') then
    raise exception '5899 FAIL 15b: dados do R2-F mudaram';
  end if;
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_collection_completion(boolean)')) <> '827139f6dfad0549c0ffd505b120e2b8'
     or (select md5(j.command) from cron.job j where j.jobname = 'collection-completion-daily-capture') <> '6b82e8d0501f1ac5f33bc34df381865c' then
    raise exception '5899 FAIL 15c: R2-F alterado';
  end if;
  if coalesce(current_setting('request.jwt.claims', true), '') <> '' or coalesce(current_setting('request.jwt.claim.sub', true), '') <> '' then
    raise exception '5899 FAIL 15d: identidade residual';
  end if;
end;
$$;

-- 16. Sentinela final: só alcançada se tudo acima passou. Aborta SEMPRE a transação implícita.
do $$
begin
  raise exception using errcode = 'P8HOK', message = '5899 PASS ' || btrim(current_setting('p8h.ms'));
end;
$$;
