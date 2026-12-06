/*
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
