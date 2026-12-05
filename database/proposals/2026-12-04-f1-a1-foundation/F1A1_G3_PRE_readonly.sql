/*
F1-A1 — Gate 3, passo 1 (gate, um SELECT, sem efeito). Competência medível (o corte do dia anterior é
posterior à ativação), nada capturado, job ausente, rotina canônica e guardas ligadas. O limite de
duração do canal NÃO é conferido aqui: o servidor impõe statement_timeout = 2 min a toda sessão
(postgresql.conf) e o passo 2 o eleva só na própria transação.
*/

select jsonb_build_object(
  'executor',                  current_user,
  'statement_timeout_sessao',  pg_catalog.current_setting('statement_timeout'),
  'competencia_apos_ativacao', ((((pg_catalog.now() at time zone 'America/Sao_Paulo')::date)::timestamp) at time zone 'America/Sao_Paulo') > (select s.activated_at from internal.f1_settings s where s.id = 1),
  'nada_capturado',            not exists (select 1 from internal.f1_competence) and not exists (select 1 from internal.f1_variant_reference) and not exists (select 1 from internal.f1_capture_run),
  'job_ausente',               not exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture'),
  'rotina_canonica',           (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('internal.f1_capture(text)')) = '05140feed4abf75cac157a93e48db6d7',
  'guardas_ligadas',           (select count(*) = 3 from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass and t.tgname like 'trg_f1_%' and t.tgenabled = 'O')
) as f1a1_g3_pre;
