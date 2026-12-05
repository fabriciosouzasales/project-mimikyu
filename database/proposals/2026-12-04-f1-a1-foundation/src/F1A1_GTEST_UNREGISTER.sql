/*
F1-A1 — G-TEST: REMOVE a identidade de teste depois da limpeza. Volta ao estado de 0 identidades.
*/

begin;
set local lock_timeout = '3s';

delete from public.v1_13_barrier_identity b where b.note = 'F1-A1 G-TEST';

do $post$
begin
  if exists (select 1 from public.v1_13_barrier_identity)
     or (select b.mode from public.v1_13_barrier_state b limit 1) <> 'OPEN' then
    raise exception 'POSTCHECK G-TEST: identidade remanescente ou modo divergente';
  end if;
end;
$post$;

commit;
