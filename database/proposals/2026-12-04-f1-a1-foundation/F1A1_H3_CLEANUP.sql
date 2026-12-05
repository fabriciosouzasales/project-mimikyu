/*
F1-A1 — G-TEST: LIMPEZA depois do H3. Remove os exemplares criados no inventário de teste desde o
registro da identidade, elimina o histórico F1 desse inventário (saídas, verificações) e o marco de
reinício, e confere zero resíduo. Só toca o inventário da identidade 'F1-A1 G-TEST'.
*/

begin;
set local lock_timeout = '5s';

do $clean$
declare
  v_inv   uuid;
  v_since timestamptz;
begin
  select i.id, b.added_at into v_inv, v_since
  from public.v1_13_barrier_identity b join public.inventory i on i.owner_user_id = b.user_id
  where b.note = 'F1-A1 G-TEST';
  if v_inv is null then
    raise exception 'LIMPEZA H3: identidade de teste ausente';
  end if;
  delete from public.collection_allocation ca using public.physical_card pc
  where ca.physical_card_id = pc.id and pc.inventory_id = v_inv and pc.created_at >= v_since;
  delete from public.physical_card pc where pc.inventory_id = v_inv and pc.created_at >= v_since;
  perform internal.f1_purge_inventory_history(v_inv, 'OPERATOR_CORRECTION');
  delete from internal.f1_history_floor f where f.inventory_id = v_inv;
  if exists (select 1 from public.physical_card pc where pc.inventory_id = v_inv and pc.created_at >= v_since)
     or exists (select 1 from internal.f1_physical_card_exit e where e.inventory_id = v_inv)
     or exists (select 1 from internal.f1_inventory_check k where k.inventory_id = v_inv)
     or exists (select 1 from internal.f1_history_floor f where f.inventory_id = v_inv) then
    raise exception 'LIMPEZA H3: resíduo encontrado';
  end if;
end;
$clean$;

commit;
