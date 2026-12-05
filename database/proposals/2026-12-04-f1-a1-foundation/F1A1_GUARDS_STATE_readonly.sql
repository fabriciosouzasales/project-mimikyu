/*
F1-A1 — ESTADO DAS GUARDAS (um SELECT, modo gate). Usado antes de contenção/retomada e no
acompanhamento. Informa, sem reprovar, se as guardas estão ligadas; reprova se a rotina divergir.
*/

select jsonb_build_object(
  'executor',            current_user,
  'rotina_canonica',     (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_capture(text)')) = '05140feed4abf75cac157a93e48db6d7',
  'truncate_recusado',   exists (select 1 from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass and t.tgname = 'trg_f1_physical_card_no_truncate' and t.tgenabled = 'O') and not pg_catalog.has_table_privilege('service_role', 'public.physical_card', 'TRUNCATE'),
  'guardas_ligadas',     (select count(*) from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass and t.tgname in ('trg_f1_physical_card_exit', 'trg_f1_physical_card_identity_guard') and t.tgenabled = 'O')::text,
  'ativacao',            (select s.activated_at from internal.f1_settings s where s.id = 1),
  'ultimas_execucoes',   (select coalesce(jsonb_agg(jsonb_build_object('dia', r.competence_day, 'status', r.status, 'codigo', r.error_code) order by r.started_at desc), '[]'::jsonb) from (select * from internal.f1_capture_run order by started_at desc limit 5) r)
) as f1a1_guards_state;
