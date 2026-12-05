/*
F1-A1 — CONTENÇÃO: desliga o registro de saídas e a guarda de identidade em physical_card, sem
apagar nada. Usar só diante de defeito concreto que bloqueie operação legítima do inventário, com
autorização própria. Mantém a recusa de TRUNCATE e o REVOKE de service_role. Enquanto contido, a
captura recusa (F1_GUARDS_DISABLED). Saídas ocorridas durante a contenção NÃO ficam registradas:
a retomada (F1A1_RESUME_GUARDS.sql) reinicia o histórico de posições no instante da retomada.
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if (select count(*) from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass
      and t.tgname in ('trg_f1_physical_card_exit', 'trg_f1_physical_card_identity_guard') and t.tgenabled = 'O') <> 2 then
    raise exception 'PRECHECK CONTENÇÃO: guardas ausentes ou já desligadas';
  end if;
end;
$pre$;

lock table public.physical_card in share row exclusive mode nowait;
alter table public.physical_card disable trigger trg_f1_physical_card_exit;
alter table public.physical_card disable trigger trg_f1_physical_card_identity_guard;

do $post$
begin
  if exists (select 1 from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass
             and t.tgname in ('trg_f1_physical_card_exit', 'trg_f1_physical_card_identity_guard') and t.tgenabled <> 'D')
     or not exists (select 1 from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass
                    and t.tgname = 'trg_f1_physical_card_no_truncate' and t.tgenabled = 'O') then
    raise exception 'POSTCHECK CONTENÇÃO: estado divergente';
  end if;
end;
$post$;

commit;
