/*
================================================================
Projeto.....: Project Mimikyu
Query.......: R5401 - Reversão da fundação da P8-H (remove tabelas e funções da 5401)
Status......: PROPOSTA — NÃO EXECUTADA. Só com autorização específica e com a 5401 confirmada.
Condições...: (1) o agendamento da 5402 NÃO existe (pausar antes com ROLLBACK_5402.sql);
              (2) NÃO há histórico gravado (fotografias, cobertura e execuções vazias).
              Com histórico, esta reversão RECUSA: apagar histórico real é irreversível e exige
              decisão própria do proprietário e um artefato específico — nunca este arquivo.
Efeito......: a P8-H deixa de existir no banco. R2-F, 5188, 5201, P8-A, P8-B e P7 não dependem
              destes objetos. Depois que a interface da P8-H for publicada, reverter tira do ar o
              bloco "Minha evolução" e a página de evolução.
================================================================
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if exists (select 1 from cron.job j where j.command like '%capture_pokedex_progress%') then
    raise exception 'PRECHECK R5401: agendamento ainda existe — executar ROLLBACK_5402.sql antes';
  end if;
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)')) is distinct from 'd48b7caba9c674c48fcf5de2790449a4'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_pokedex_progress(boolean)')) is distinct from '8e58debd709352e6c662605094c44864'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_pokedex_progress_history(uuid)')) is distinct from 'a3bb4e5c72519a4116a5e9eb4484be46' then
    raise exception 'PRECHECK R5401: funções ausentes ou divergentes';
  end if;
  if exists (select 1 from public.pokedex_progress_snapshot)
     or exists (select 1 from public.pokedex_progress_coverage)
     or exists (select 1 from public.pokedex_progress_capture_run) then
    raise exception 'PRECHECK R5401: há histórico gravado — reversão recusada (decisão própria do proprietário)';
  end if;
  if exists (select 1 from pg_catalog.pg_depend d
             where d.refobjid in (to_regclass('public.pokedex_progress_snapshot'), to_regclass('public.pokedex_progress_coverage'),
                                  to_regclass('public.pokedex_progress_snapshot_generation'), to_regclass('public.pokedex_progress_capture_run'))
               and d.classid = 'pg_catalog.pg_rewrite'::regclass) then
    raise exception 'PRECHECK R5401: há visão dependente das tabelas';
  end if;
end;
$pre$;

drop function public.get_my_pokedex_progress_history(uuid);
drop function internal.capture_pokedex_progress(boolean);
drop function internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean);
drop table public.pokedex_progress_snapshot_generation;
drop table public.pokedex_progress_snapshot;
drop table public.pokedex_progress_coverage;
drop table public.pokedex_progress_capture_run;

do $post$
begin
  if to_regclass('public.pokedex_progress_capture_run') is not null or to_regclass('public.pokedex_progress_snapshot') is not null
     or to_regclass('public.pokedex_progress_snapshot_generation') is not null or to_regclass('public.pokedex_progress_coverage') is not null
     or to_regprocedure('internal.capture_pokedex_progress_collection(uuid, date, uuid, boolean)') is not null
     or to_regprocedure('internal.capture_pokedex_progress(boolean)') is not null
     or to_regprocedure('public.get_my_pokedex_progress_history(uuid)') is not null then
    raise exception 'POSTCHECK R5401: objeto ainda existe';
  end if;
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.capture_collection_completion(boolean)')) is distinct from '827139f6dfad0549c0ffd505b120e2b8'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_collection_completion_history(uuid)')) is distinct from '1cfb2bff78014099c283862a7e720062' then
    raise exception 'POSTCHECK R5401: R2-F alterado';
  end if;
end;
$post$;

commit;
