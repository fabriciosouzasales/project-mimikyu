/*
F1-A1 — 5405: PRE SOMENTE LEITURA (um SELECT, modo gate). PASS = booleanos true.
V02 não aplicável (STD-005 §2: cada pacote escolhe as verificações que se aplicam): a F1-A1 não chama
nem depende da barreira 5389 (precedente P8-H; G-V02 aceito pelo proprietário). O modo e a contagem de
identidades são registrados só como informação, sem as chaves reservadas do executor. dependencias_md5 = retrato das funções de preço e do caminho de saída de
exemplar; deve ser igual em PRE e POST.
*/

select jsonb_build_object(
  'executor',                 current_user,
  'objetos_ausentes',         to_regclass('internal.f1_settings') is null and to_regclass('internal.f1_capture_run') is null and to_regclass('internal.f1_competence') is null and to_regclass('internal.f1_variant_reference') is null and to_regclass('internal.f1_physical_card_exit') is null and to_regclass('internal.f1_inventory_check') is null and to_regclass('internal.f1_history_floor') is null and to_regprocedure('internal.f1_capture(text)') is null,
  'job_ausente',              not exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture'),
  'precos_canonicos',         (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_card_variants_pricing_summary(uuid[])')) = 'e253fcc5613bbef1181c6564b56f5b8a' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_cards_pricing_summary(uuid[])')) = '7bc92ffacc3773ee92a25dba46e1fe39' and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.pricing_latest_manual_price(uuid, uuid)')) = 'c7611dc8e0bf8271f2358b3d67c6892f',
  'gatilhos_retrato',         (select string_agg(t.tgname, ',' order by t.tgname) from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass and not t.tgisinternal) = 'trg_guard_card_variant_active,trg_physical_card_binder_position_guard,trg_physical_card_set_updated_at',
  'service_role_truncate',    pg_catalog.has_table_privilege('service_role', 'public.physical_card', 'TRUNCATE'),
  'sem_delete_cliente',       not pg_catalog.has_table_privilege('authenticated', 'public.physical_card', 'DELETE') and not pg_catalog.has_table_privilege('service_role', 'public.physical_card', 'DELETE') and not pg_catalog.has_table_privilege('anon', 'public.physical_card', 'DELETE'),
  'dependencias_md5',         md5(coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_card_variants_pricing_summary(uuid[])')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_cards_pricing_summary(uuid[])')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.pricing_latest_manual_price(uuid, uuid)')), '') || coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.remove_my_physical_card(uuid)')), '')),
  'internal_sem_uso_cliente', not pg_catalog.has_schema_privilege('authenticated', 'internal', 'USAGE') and not pg_catalog.has_schema_privilege('anon', 'internal', 'USAGE') and not pg_catalog.has_schema_privilege('service_role', 'internal', 'USAGE'),
  'commit_timestamp_off',     pg_catalog.current_setting('track_commit_timestamp') = 'off',
  'cron_gmt',                 pg_catalog.current_setting('cron.timezone', true) = 'GMT' and exists (select 1 from pg_catalog.pg_extension where extname = 'pg_cron'),
  'le_atividade',             pg_catalog.pg_has_role(current_user, 'pg_read_all_stats', 'member'),
  'fuso_existe',              exists (select 1 from pg_catalog.pg_timezone_names where name = 'America/Sao_Paulo'),
  'pode_criar',               pg_catalog.has_schema_privilege(current_user, 'internal', 'CREATE'),
  'variantes',                (select count(*) from public.card_variant),
  'barreira_5389_modo',       (select b.mode from public.v1_13_barrier_state b limit 1),
  'identidades_registradas',  (select count(*) from public.v1_13_barrier_identity)::text
) as f1a1_pre;
