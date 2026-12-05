/*
================================================================
Query.......: 5901 - F1-A1: validação funcional depois da 5405 (transação SEMPRE desfeita)
Status......: PROPOSTA — NÃO EXECUTADA. Escreve dentro de uma transação que termina obrigatoriamente
              em erro 'F1OK0' (sucesso) ou 'F1 5901 FAIL …' (falha): nada persiste. Exige uma
              identidade TEST registrada (STD-005 §6) com inventário próprio e autorização específica
              (identidades, janela, roteiro). Sem identidade TEST → 'F1 5901 BLOCKED'.
Cobre.......: V1 saída unitária, V2 saída em lote, V3 desfeita sem rastro, V4 identidade imutável,
              V5 condição/local continuam livres, V6 TRUNCATE recusado, V7 posição reconstruída,
              V8 referência imutável, V9 percurso DRY_RUN, V10 eliminação + marco de reinício.
================================================================
*/

begin;
set local lock_timeout = '5s';

do $h$
declare
  v_inv     uuid;
  v_variant uuid;
  v_lang    uuid;
  v_ids     uuid[];
  v_n       integer;
  v_r       jsonb;
  v_t0      timestamptz := pg_catalog.now();
  v_x       uuid;
begin
  if (select count(*) from public.v1_13_barrier_identity b where b.note = 'F1-A1 G-TEST') <> 1 then
    raise exception 'F1 5901 BLOCKED: identidade TEST da F1-A1 ausente ou ambígua';
  end if;
  select i.id into v_inv
  from public.v1_13_barrier_identity b
  join public.inventory i on i.owner_user_id = b.user_id
  where b.note = 'F1-A1 G-TEST';
  if v_inv is null then
    raise exception 'F1 5901 BLOCKED: identidade TEST da F1-A1 sem inventário';
  end if;
  select cv.id into v_variant from public.card_variant cv where cv.is_active order by cv.id limit 1;
  select l.id into v_lang from public.language l where l.is_active order by l.language_order limit 1;

  -- V1/V2: três exemplares novos; apagar um, depois dois numa instrução.
  with ins as (
    insert into public.physical_card (card_variant_id, language_id, inventory_id)
    select v_variant, v_lang, v_inv from pg_catalog.generate_series(1, 3)
    returning id)
  select pg_catalog.array_agg(id order by id) into v_ids from ins;
  delete from public.physical_card where id = v_ids[1];
  if (select count(*) from internal.f1_physical_card_exit e where e.physical_card_id = v_ids[1]
      and e.inventory_id = v_inv and e.card_variant_id = v_variant and e.language_id = v_lang
      and e.exited_at = v_t0 and e.entered_at = v_t0) <> 1 then
    raise exception 'F1 5901 FAIL V1: saída unitária não registrada como esperado';
  end if;
  delete from public.physical_card where id = any (v_ids[2:3]);
  if (select count(*) from internal.f1_physical_card_exit e where e.physical_card_id = any (v_ids[2:3])) <> 2 then
    raise exception 'F1 5901 FAIL V2: saída em lote incompleta';
  end if;

  -- V3: saída desfeita não deixa rastro.
  insert into public.physical_card (card_variant_id, language_id, inventory_id) values (v_variant, v_lang, v_inv)
  returning id into v_x;
  v_ids := v_ids || v_x;
  begin
    delete from public.physical_card where id = v_ids[4];
    raise exception using errcode = 'F1RB0', message = 'desfazer';
  exception when sqlstate 'F1RB0' then null;
  end;
  if exists (select 1 from internal.f1_physical_card_exit e where e.physical_card_id = v_ids[4]) then
    raise exception 'F1 5901 FAIL V3: saída desfeita deixou registro';
  end if;

  -- V4: identidade patrimonial imutável.
  begin
    update public.physical_card set created_at = created_at - interval '1 day' where id = v_ids[4];
    raise exception 'F1 5901 FAIL V4a: created_at alterado';
  exception when sqlstate '55000' then null;
  end;
  begin
    update public.physical_card set inventory_id = inventory_id where id = v_ids[4];
  exception when others then
    raise exception 'F1 5901 FAIL V4b: atualização sem mudança foi recusada';
  end;
  begin
    update public.physical_card set language_id = (select l.id from public.language l where l.id <> v_lang order by l.id limit 1) where id = v_ids[4];
    raise exception 'F1 5901 FAIL V4c: idioma alterado';
  exception when sqlstate '55000' then null;
  end;

  -- V5: condição continua livre.
  update public.physical_card set condition_code = 'NM' where id = v_ids[4];
  get diagnostics v_n = row_count;
  if v_n <> 1 then
    raise exception 'F1 5901 FAIL V5: atualização de condição recusada';
  end if;

  -- V6: TRUNCATE recusado — conferência estrutural (executar TRUNCATE exigiria ACCESS EXCLUSIVE na
  -- tabela quente do LIVE; a prova em execução fica para janela própria, ver README).
  if not exists (select 1 from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass
                 and t.tgname = 'trg_f1_physical_card_no_truncate' and (t.tgtype & 32) <> 0 and t.tgenabled = 'O')
     or pg_catalog.has_table_privilege('service_role', 'public.physical_card', 'TRUNCATE') then
    raise exception 'F1 5901 FAIL V6: proteção de TRUNCATE ausente';
  end if;

  -- V7: posição reconstruída — um instante depois do início desta transação inclui v_ids[4] e
  -- exclui v_ids[1..3] (entraram e saíram no mesmo instante de início).
  if not exists (select 1 from internal.f1_inventory_position(v_inv, v_t0 + interval '1 second') p where p.physical_card_id = v_ids[4])
     or exists (select 1 from internal.f1_inventory_position(v_inv, v_t0 + interval '1 second') p where p.physical_card_id = any (v_ids[1:3])) then
    raise exception 'F1 5901 FAIL V7: posição reconstruída divergente';
  end if;

  -- V8: referência imutável (linha fictícia de um dia sem competência real).
  set constraints all deferred;
  insert into internal.f1_competence (competence_day, status, cutoff_at, gap_reason) values (date '2000-01-01', 'GAP', timestamptz '2000-01-02 03:00Z', 'F1_5901');
  begin
    update internal.f1_competence set gap_reason = 'x' where competence_day = date '2000-01-01';
    raise exception 'F1 5901 FAIL V8: competência alterada';
  exception when sqlstate '55000' then null;
  end;

  -- V9: percurso completo sem escrita.
  v_r := internal.f1_capture('DRY_RUN');
  if (v_r ->> 'status') not in ('DRY_RUN_OK', 'ALREADY_CAPTURED', 'BLOCKED_OPEN_TX')
     or ((v_r ->> 'status') = 'DRY_RUN_OK' and ((v_r ->> 'parity_divergent')::integer <> 0 or (v_r ->> 'unexplained_changes')::integer <> 0)) then
    raise exception 'F1 5901 FAIL V9: DRY_RUN %', v_r;
  end if;

  -- V10: eliminação do histórico do inventário TEST e marco de reinício.
  v_r := internal.f1_purge_inventory_history(v_inv, 'OPERATOR_CORRECTION');
  if exists (select 1 from internal.f1_physical_card_exit e where e.inventory_id = v_inv)
     or exists (select 1 from internal.f1_inventory_check k where k.inventory_id = v_inv)
     or not exists (select 1 from internal.f1_history_floor f where f.inventory_id = v_inv) then
    raise exception 'F1 5901 FAIL V10a: eliminação incompleta';
  end if;
  begin
    perform 1 from internal.f1_inventory_position(v_inv, v_t0);
    raise exception 'F1 5901 FAIL V10b: posição anterior ao marco devolvida';
  exception when sqlstate 'P0001' then
    if sqlerrm <> 'F1_HISTORY_UNAVAILABLE' then raise; end if;
  end;

  raise exception using errcode = 'F1OK0', message = 'F1 5901 PASS (V1-V10) — transação desfeita';
end;
$h$;

rollback;
