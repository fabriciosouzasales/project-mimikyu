/*
ROLLBACK 5405 — só ANTES de existir histórico (nenhuma referência, saída, verificação, competência
ou marco). Havendo histórico, RECUSA: a reversão apagaria dados que não podem ser reconstruídos;
nesse caso usar a reversão operacional (desativar o job) e decidir à parte.
Atenção (V10): devolve TRUNCATE de physical_card a service_role (estado anterior) e remove as guardas
de inventário — reintroduz o caminho de apagamento sem registro que a 5405 fechou.
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture') then
    raise exception 'PRECHECK R5405: job da 5406 ainda existe (executar ROLLBACK_5406 antes)';
  end if;
  if exists (select 1 from internal.f1_variant_reference) or exists (select 1 from internal.f1_competence)
     or exists (select 1 from internal.f1_physical_card_exit) or exists (select 1 from internal.f1_inventory_check)
     or exists (select 1 from internal.f1_history_floor) then
    raise exception 'PRECHECK R5405: há histórico gravado — reversão recusada';
  end if;
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_capture(text)')) is distinct from '05140feed4abf75cac157a93e48db6d7' then
    raise exception 'PRECHECK R5405: 5405 ausente ou divergente';
  end if;
end;
$pre$;

lock table public.physical_card in share row exclusive mode nowait;

drop trigger trg_f1_physical_card_exit on public.physical_card;
drop trigger trg_f1_physical_card_identity_guard on public.physical_card;
drop trigger trg_f1_physical_card_no_truncate on public.physical_card;
grant truncate on table public.physical_card to service_role;

drop function internal.f1_purge_inventory_history(uuid, text);
drop function internal.f1_capture(text);
drop function internal.f1_open_transactions(timestamptz);
drop table internal.f1_variant_reference;
drop table internal.f1_competence;
drop table internal.f1_physical_card_exit;
drop table internal.f1_inventory_check;
drop table internal.f1_history_floor;
drop table internal.f1_capture_run;
drop table internal.f1_settings;
drop function internal.f1_inventory_position(uuid, timestamptz);
drop function internal.f1_rule_fingerprint();
drop function internal.f1_reference_at(timestamptz, uuid[]);
drop function internal.f1_record_physical_card_exit();
drop function internal.f1_guard_physical_card_identity();
drop function internal.f1_refuse_truncate();
drop function internal.f1_refuse_mutation();

do $post$
begin
  if exists (select 1 from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace where n.nspname = 'internal' and c.relname like 'f1\_%')
     or exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace where n.nspname = 'internal' and p.proname like 'f1\_%')
     or (select string_agg(t.tgname, ',' order by t.tgname) from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass and not t.tgisinternal)
        is distinct from 'trg_guard_card_variant_active,trg_physical_card_binder_position_guard,trg_physical_card_set_updated_at'
     or not pg_catalog.has_table_privilege('service_role', 'public.physical_card', 'TRUNCATE') then
    raise exception 'POSTCHECK R5405: estado anterior não restaurado';
  end if;
end;
$post$;

commit;
