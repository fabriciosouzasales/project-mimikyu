/*
CI-01B-2 / Gate 5B-C — ATIVIDADE (recuperação após resultado desconhecido do WRITE), SOMENTE LEITURA (um SELECT,
modo gate). PROPOSTA — NÃO EXECUTADA. PASS = nenhum backend com o texto do WRITE, em qualquer estado (inclusive
idle in transaction), e visibilidade suficiente das consultas alheias. Não devolve texto de consulta nem usuário.
*/

select jsonb_build_object(
  'executor', current_user,
  'barreira_5389_modo', (select s.mode from public.v1_13_barrier_state s where s.id = 1),
  'identidades_5389', (select count(*) from public.v1_13_barrier_identity),
  'atividade_visivel', coalesce((select rl.rolsuper from pg_catalog.pg_roles rl where rl.rolname = current_user) or pg_has_role(current_user, 'pg_read_all_stats', 'member'), false),
  'consultas_ocultas', (select count(*) from pg_catalog.pg_stat_activity a where a.pid <> pg_backend_pid() and a.backend_type = 'client backend' and a.query = '<insufficient privilege>'),
  'sem_consulta_oculta', coalesce(not exists (select 1 from pg_catalog.pg_stat_activity a where a.pid <> pg_backend_pid() and a.backend_type = 'client backend' and a.query = '<insufficient privilege>'), false),
  'backends_do_write', (select count(*) from pg_catalog.pg_stat_activity a where a.pid <> pg_backend_pid() and (a.query like '%WRITE: encerramento administrativo da conta TEST%' or a.query like '%do $closeout$%')),
  'sem_backend_do_write', coalesce(not exists (select 1 from pg_catalog.pg_stat_activity a where a.pid <> pg_backend_pid() and (a.query like '%WRITE: encerramento administrativo da conta TEST%' or a.query like '%do $closeout$%')), false),
  'ociosos_em_transacao', (select count(*) from pg_catalog.pg_stat_activity a where a.pid <> pg_backend_pid() and a.state like 'idle in transaction%')
) as ci01b2_closeout_activity;
