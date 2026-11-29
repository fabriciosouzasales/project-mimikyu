/*
================================================================
Projeto.....: Project Mimikyu
Query.......: R5399+R5400 - Reversão da migration única da P8-B (remove só as duas leituras novas)
Status......: PROPOSTA — NÃO EXECUTADA. Só com autorização específica e com a migration confirmada.
Efeito......: a P8-B deixa de ter dados (a P8-A, a P7 e a Collection não dependem destas funções).
              Depois que a interface da P8-B for publicada, reverter tira a página do ar.
================================================================
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_missing_summary(uuid)')) is distinct from '3cdcf4f15a15a3e77be8ec7b7127ef28'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)')) is distinct from '46175b6eb5e03da919cd23f02b16642a' then
    raise exception 'PRECHECK R-P8-B: 5399/5400 ausentes ou divergentes';
  end if;
end;
$pre$;

drop function public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer);
drop function public.get_my_pokedex_missing_summary(uuid);

do $post$
begin
  if to_regprocedure('public.get_my_pokedex_missing_summary(uuid)') is not null or to_regprocedure('public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)') is not null then
    raise exception 'POSTCHECK R-P8-B: função ainda existe';
  end if;
end;
$post$;

commit;
