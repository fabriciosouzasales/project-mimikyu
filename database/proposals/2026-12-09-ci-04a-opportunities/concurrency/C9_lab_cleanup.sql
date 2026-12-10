/*
CI-04a — prova de concorrência (MED-02). C9: remove o fixture do laboratório. NÃO EXECUTADO.
Recusa fora do banco mmkyu_lab_ci04a. Apaga só o que o C1 criou (ids guardados em lab_ci04a_ids). O laboratório é
descartável: se alguma dependência do esquema impedir a limpeza, recrie o banco mmkyu_lab_ci04a.
*/
do $lab$
begin
  if current_database() <> 'mmkyu_lab_ci04a' then
    raise exception 'LAB: banco % não é o laboratório — RECUSAR', current_database();
  end if;
  delete from public.card_wishlist_entry w where w.user_id = (select v from public.lab_ci04a_ids where k = 'viewer');
  delete from public.trade_availability t where t.inventory_id in (select iv.id from public.inventory iv
           where iv.owner_user_id in (select v from public.lab_ci04a_ids where k like 'owner%'));
  delete from public.physical_card pc where pc.card_variant_id = (select v from public.lab_ci04a_ids where k = 'variant');
  delete from public.inventory iv where iv.owner_user_id in (select v from public.lab_ci04a_ids where k like 'owner%' or k = 'viewer');
  delete from auth.users u where u.id in (select v from public.lab_ci04a_ids where k like 'owner%' or k = 'viewer');
  delete from public.card_variant cv where cv.id = (select v from public.lab_ci04a_ids where k = 'variant');
  delete from public.card c where c.id = (select v from public.lab_ci04a_ids where k = 'card');
  delete from public.card_set s where s.id = (select v from public.lab_ci04a_ids where k = 'set');
  delete from public.expansion e where e.id = (select v from public.lab_ci04a_ids where k = 'expansion');
  delete from public.network_consent_document d where d.purpose = 'WISHLIST_MATCHING' and d.version = 'LAB1';
  drop table public.lab_ci04a_ids;
end
$lab$;
