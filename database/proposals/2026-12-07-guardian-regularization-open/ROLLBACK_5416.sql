/*
5416 — ROLLBACK (fora do manifesto; só com autorização expressa). Fecha de novo a regularização.
Vínculos já registrados continuam válidos e revogáveis; nada é apagado. Gerado por build_5416.py (não editar).
*/
begin;

set local lock_timeout = '5s';

create or replace function public.platform_guardian_regularization_open()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select false
$fn$;

notify pgrst, 'reload schema';

commit;
