/*
5419 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci02a.py (não editar).
Todo booleano do topo precisa ser true; as chaves *_md5 precisam ser iguais às do PRE.
*/

select jsonb_build_object(
  'executor', current_user,
  'tabelas_com_rls_sem_politica',
    (select count(*) from pg_catalog.pg_class c
      where c.oid in (to_regclass('public.trade_availability'), to_regclass('public.trade_availability_revocation'))
        and c.relrowsecurity) = 2
    and not exists (select 1 from pg_catalog.pg_policy p
                     where p.polrelid in (to_regclass('public.trade_availability'), to_regclass('public.trade_availability_revocation'))),
  'tabelas_sem_privilegio_cliente',
    not has_table_privilege('anon', 'public.trade_availability', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
    and not has_table_privilege('authenticated', 'public.trade_availability', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
    and not has_table_privilege('anon', 'public.trade_availability_revocation', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
    and not has_table_privilege('authenticated', 'public.trade_availability_revocation', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER'),
  'cascata_com_o_exemplar',
    (select count(*) from pg_catalog.pg_constraint k
      where k.contype = 'f' and k.confrelid = 'public.physical_card'::regclass and k.confdeltype = 'c'
        and k.conrelid in (to_regclass('public.trade_availability'), to_regclass('public.trade_availability_revocation'))) = 2,
  'funcoes_do_titular',
    (select count(*) from pg_catalog.pg_proc q
      where q.oid in (to_regprocedure('public.set_my_trade_classification(uuid[], text)'), to_regprocedure('public.get_my_trade_overview()'), to_regprocedure('public.get_my_trade_candidates(text, uuid, integer)'), to_regprocedure('public.get_my_trade_classified(text, uuid, integer)'), to_regprocedure('public.get_my_trade_states(uuid[])'), to_regprocedure('public.get_my_trade_revocations(integer)'), to_regprocedure('public.dismiss_my_trade_revocations(uuid[])'))
        and q.prosecdef and q.proconfig @> array['search_path=""']
        and has_function_privilege('authenticated', q.oid, 'EXECUTE')
        and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 7,
  'funcoes_internas_fechadas',
    (select count(*) from pg_catalog.pg_proc q
      where q.oid in (to_regprocedure('public.trade_availability_guard()'), to_regprocedure('public.trade_availability_revoke_on_organize()'), to_regprocedure('public.trade_copy_flags(uuid)'), to_regprocedure('public.trade_candidates(uuid, text)'))
        and q.proconfig @> array['search_path=""']
        and not has_function_privilege('authenticated', q.oid, 'EXECUTE')
        and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 4,
  'corpos_conferem',
    (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.set_my_trade_classification(uuid[], text)')) = '19ed91916639c8b09a101af2a9e8aaaa'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_trade_overview()')) = 'cbd08e840026158fa62433ccd118c9b1'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_trade_candidates(text, uuid, integer)')) = '999301818144edec1f656482a431b1cc'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_trade_classified(text, uuid, integer)')) = '43ca9415f9ca7294b5541e4664ab7162'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_trade_states(uuid[])')) = '610b417caa84608354ce7578cc392d03'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_trade_revocations(integer)')) = '8123ae391bce2d726bed56a29493c5e2'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.dismiss_my_trade_revocations(uuid[])')) = '115b1dc9730ac7b7e312394307aab798'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.trade_availability_guard()')) = '58a39c96606c72d04eef3e99d5fc3644'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.trade_availability_revoke_on_organize()')) = '984bc1afd0d4c2d779235fb9db254415'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.trade_copy_flags(uuid)')) = '6e9839ffa7a8937358aa910783eacc89'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.trade_candidates(uuid, text)')) = 'd1da859b953a73e4dda8bd18204d8921',
  'gatilhos',
    exists (select 1 from pg_catalog.pg_trigger t where t.tgname = 'trg_trade_availability_guard' and t.tgrelid = 'public.trade_availability'::regclass and t.tgfoid = to_regprocedure('public.trade_availability_guard()') and t.tgtype = 23 and t.tgenabled = 'O' and t.tgnargs = 0 and t.tgnewtable is null and t.tgoldtable is null and t.tgattr = ''::int2vector)
    and exists (select 1 from pg_catalog.pg_trigger t where t.tgname = 'trg_trade_revoke_on_allocation_insert' and t.tgrelid = 'public.collection_allocation'::regclass and t.tgfoid = to_regprocedure('public.trade_availability_revoke_on_organize()') and t.tgtype = 4 and t.tgenabled = 'O' and t.tgnargs = 1 and t.tgargs = convert_to('COLLECTION', 'UTF8') || '\x00'::bytea and t.tgnewtable is not null and t.tgoldtable is null and t.tgattr = ''::int2vector)
    and exists (select 1 from pg_catalog.pg_trigger t where t.tgname = 'trg_trade_revoke_on_allocation_update' and t.tgrelid = 'public.collection_allocation'::regclass and t.tgfoid = to_regprocedure('public.trade_availability_revoke_on_organize()') and t.tgtype = 16 and t.tgenabled = 'O' and t.tgnargs = 1 and t.tgargs = convert_to('COLLECTION', 'UTF8') || '\x00'::bytea and t.tgnewtable is not null and t.tgoldtable is null and t.tgattr = ''::int2vector)
    and exists (select 1 from pg_catalog.pg_trigger t where t.tgname = 'trg_trade_revoke_on_slot_insert' and t.tgrelid = 'public.collection_layout_slot_assignment'::regclass and t.tgfoid = to_regprocedure('public.trade_availability_revoke_on_organize()') and t.tgtype = 4 and t.tgenabled = 'O' and t.tgnargs = 1 and t.tgargs = convert_to('BINDER', 'UTF8') || '\x00'::bytea and t.tgnewtable is not null and t.tgoldtable is null and t.tgattr = ''::int2vector)
    and exists (select 1 from pg_catalog.pg_trigger t where t.tgname = 'trg_trade_revoke_on_slot_update' and t.tgrelid = 'public.collection_layout_slot_assignment'::regclass and t.tgfoid = to_regprocedure('public.trade_availability_revoke_on_organize()') and t.tgtype = 16 and t.tgenabled = 'O' and t.tgnargs = 1 and t.tgargs = convert_to('BINDER', 'UTF8') || '\x00'::bytea and t.tgnewtable is not null and t.tgoldtable is null and t.tgattr = ''::int2vector),
  'sem_gatilho_novo_no_exemplar',
    not exists (select 1 from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass
                 and not t.tgisinternal and t.tgname like 'trg\_trade\_%'),
  'sem_dados',
    not exists (select 1 from public.trade_availability) and not exists (select 1 from public.trade_availability_revocation),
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
) as ci02a_post;
