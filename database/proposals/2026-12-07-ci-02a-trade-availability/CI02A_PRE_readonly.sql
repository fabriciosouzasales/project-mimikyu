/*
5419 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Todo booleano do topo precisa ser true; as chaves *_md5
são comparadas pelo executor com o POST (gatilhos preexistentes de alocação, bolso e exemplar intocados).
*/

select jsonb_build_object(
  'executor', current_user,
  'nao_aplicada',
    to_regclass('public.trade_availability') is null
    and to_regclass('public.trade_availability_revocation') is null
    and not exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                     where n.nspname = 'public' and (p.proname like '%my\_trade\_%' or p.proname like 'trade\_%'))
    and not exists (select 1 from pg_catalog.pg_trigger t where t.tgname like 'trg\_trade\_%'),
  'dependencias',
    to_regprocedure('public.platform_require_adult(uuid)') is not null
    and to_regprocedure('public.platform_age_band(integer)') is not null
    and to_regprocedure('public.platform_age_years(integer, integer, date)') is not null
    and to_regprocedure('public.network_discovery_open()') is not null
    and to_regclass('public.user_age_profile') is not null,
  'escala_condicao',
    (select string_agg(c.code || ':' || c.condition_order, ',' order by c.condition_order) from public.card_condition c)
      = 'M:1,NM:2,LP:3,MP:4,HP:5,DMG:6',
  'identidade_exemplar_imutavel',
    exists (select 1 from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass
             and t.tgname = 'trg_f1_physical_card_identity_guard' and t.tgenabled = 'O'),
  'exemplar_unico_por_alocacao_e_bolso',
    exists (select 1 from pg_catalog.pg_constraint k where k.conrelid = 'public.collection_allocation'::regclass and k.contype = 'u'
             and k.conkey = array[(select a.attnum from pg_catalog.pg_attribute a where a.attrelid = 'public.collection_allocation'::regclass
                                     and a.attname = 'physical_card_id')]::int2[])
    and exists (select 1 from pg_catalog.pg_constraint k where k.conname = 'uq_collection_layout_slot_assignment_physical_card'
                 and k.conrelid = 'public.collection_layout_slot_assignment'::regclass and k.contype = 'u'),
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'gatilhos_organizacao_md5', md5(coalesce((
    select string_agg(t.tgrelid::regclass::text || '/' || t.tgname || '/' || t.tgenabled::text, ',' order by t.tgrelid::regclass::text, t.tgname)
      from pg_catalog.pg_trigger t
     where t.tgrelid in ('public.collection_allocation'::regclass, 'public.collection_layout_slot_assignment'::regclass)
       and not t.tgisinternal and t.tgname not like 'trg\_trade\_%'), '')),
  'gatilhos_exemplar_md5', md5(coalesce((
    select string_agg(t.tgname || '/' || t.tgenabled::text, ',' order by t.tgname)
      from pg_catalog.pg_trigger t
     where t.tgrelid = 'public.physical_card'::regclass and not t.tgisinternal), '')),
  'exemplares', (select count(*) from public.physical_card),
  'alocacoes', (select count(*) from public.collection_allocation),
  'bolsos_ocupados', (select count(*) from public.collection_layout_slot_assignment)
) as ci02a_pre;
