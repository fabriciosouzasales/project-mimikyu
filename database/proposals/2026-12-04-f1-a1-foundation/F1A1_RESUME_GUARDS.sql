/*
F1-A1 — RETOMADA depois de uma contenção: religa as guardas e REINICIA o histórico de posições
(f1_settings.activated_at = agora, na mesma transação e sob a mesma trava). Posições anteriores à
retomada deixam de ser reconstruíveis (F1_HISTORY_UNAVAILABLE) — nenhuma reconstrução atravessa o
período sem registro. Referências e competências já gravadas permanecem.
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if (select count(*) from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass
      and t.tgname in ('trg_f1_physical_card_exit', 'trg_f1_physical_card_identity_guard') and t.tgenabled = 'D') <> 2 then
    raise exception 'PRECHECK RETOMADA: guardas não estão contidas';
  end if;
end;
$pre$;

lock table public.physical_card in share row exclusive mode nowait;
alter table public.physical_card enable trigger trg_f1_physical_card_exit;
alter table public.physical_card enable trigger trg_f1_physical_card_identity_guard;
update internal.f1_settings set activated_at = clock_timestamp() where id = 1;

do $post$
begin
  if (select count(*) from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass
      and t.tgname in ('trg_f1_physical_card_exit', 'trg_f1_physical_card_identity_guard', 'trg_f1_physical_card_no_truncate') and t.tgenabled = 'O') <> 3 then
    raise exception 'POSTCHECK RETOMADA: guardas não religadas';
  end if;
end;
$post$;

commit;
