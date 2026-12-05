/*
CI-01A — ROLLBACK de 5408 e 5407 (proposto; só com autorização). Recusa se houver localização
cadastrada (dado pessoal: a remoção do dado do usuário não é efeito colateral de rollback).
*/

begin;

do $guard$
begin
  if to_regclass('public.collector_location') is not null
     and exists (select 1 from public.collector_location) then
    raise exception 'ROLLBACK CI-01A recusado: existem localizações cadastradas';
  end if;
end
$guard$;

drop function if exists public.clear_my_collector_location();
drop function if exists public.set_my_collector_location(integer, integer, text, text);
drop function if exists public.get_my_collector_location();
drop table if exists public.collector_location;
drop table if exists public.geo_br_municipality;
drop table if exists public.geo_br_federative_unit;

do $chk$
begin
  if to_regclass('public.collector_location') is not null
     or to_regclass('public.geo_br_municipality') is not null
     or to_regclass('public.geo_br_federative_unit') is not null then
    raise exception 'ROLLBACK CI-01A: objeto ainda existe';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
