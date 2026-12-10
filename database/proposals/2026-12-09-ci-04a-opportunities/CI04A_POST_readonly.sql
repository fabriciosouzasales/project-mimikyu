/*
5422 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci04a.py (não editar).
Todo booleano do topo precisa ser true; as chaves *_md5 precisam ser iguais às do PRE (nada existente mudou).
'vazias': as quatro tabelas novas sem linhas (descoberta fechada; o harness desfaz tudo).
*/

select jsonb_build_object(
  'executor', current_user,
  'aplicada', (select count(*) from pg_catalog.pg_class c where c.oid in ('public.network_opportunity_query'::regclass, 'public.network_opportunity_reveal'::regclass, 'public.network_opportunity_hidden'::regclass, 'public.network_opportunity_view'::regclass)) = 4
    and to_regclass('public.ix_physical_card_card_variant') is not null
    and (select count(*) from pg_catalog.pg_proc q where q.oid in (to_regprocedure('public.get_my_wishlist_opportunities(uuid, text[])'), to_regprocedure('public.hide_my_wishlist_opportunity(uuid, uuid)'), to_regprocedure('public.unhide_my_wishlist_opportunity(uuid, uuid)'), to_regprocedure('public.list_my_hidden_wishlist_opportunities(uuid)'), to_regprocedure('public.network_reach_rank(text)'), to_regprocedure('public.network_band_rank(text)'), to_regprocedure('public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean)'), to_regprocedure('public.network_opportunity_blocked(uuid, uuid)'), to_regprocedure('public.network_eligible_participants()'), to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)'), to_regprocedure('public.network_opportunity_hide_core(uuid, uuid, uuid)'), to_regprocedure('public.network_opportunity_unhide_core(uuid, uuid, uuid)'), to_regprocedure('public.network_opportunity_hidden_core(uuid, uuid)'))) = 13,
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                      where n.nspname = 'public' and p.proname in ('get_my_wishlist_opportunities', 'hide_my_wishlist_opportunity', 'unhide_my_wishlist_opportunity', 'list_my_hidden_wishlist_opportunities', 'network_reach_rank', 'network_band_rank', 'network_pair_in_reach', 'network_opportunity_blocked', 'network_eligible_participants', 'network_opportunity_core', 'network_opportunity_hide_core', 'network_opportunity_unhide_core', 'network_opportunity_hidden_core')) = 13,
  'corpos_conferem', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.get_my_wishlist_opportunities(uuid, text[])')) = '0129b60bcd8dc1111ca321344e6dd119'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.hide_my_wishlist_opportunity(uuid, uuid)')) = 'cd6643fdad5e9eeb6c01ff4c262c1cea'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.unhide_my_wishlist_opportunity(uuid, uuid)')) = '79ff0deffb75988ef677253531a9ed42'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_hidden_wishlist_opportunities(uuid)')) = '693e57d984c37564f168077d515d17a9'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)')) = '54c8bbf63a54356687ecb6ef382ee1e3'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_opportunity_hide_core(uuid, uuid, uuid)')) = '5c45c9a093177070c360ad36e02090b2'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_eligible_participants()')) = 'e7aa8db3fb1ced70d5e19cd6a1d1d5a0'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_opportunity_blocked(uuid, uuid)')) = '1c0b95fc17b9b3f6469e454482cb4a49'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean)')) = '5510a0bb5163a9fff1aa27d3b3970870',
  'publicas_so_authenticated', (select count(*) from pg_catalog.pg_proc q
                                 where q.oid in (to_regprocedure('public.get_my_wishlist_opportunities(uuid, text[])'), to_regprocedure('public.hide_my_wishlist_opportunity(uuid, uuid)'), to_regprocedure('public.unhide_my_wishlist_opportunity(uuid, uuid)'), to_regprocedure('public.list_my_hidden_wishlist_opportunities(uuid)'))
                                   and q.prosecdef and q.proconfig @> array['search_path=""']
                                   and has_function_privilege('authenticated', q.oid, 'EXECUTE')
                                   and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 4,
  'internas_fechadas', (select count(*) from pg_catalog.pg_proc q
                         where q.oid in (to_regprocedure('public.network_reach_rank(text)'), to_regprocedure('public.network_band_rank(text)'), to_regprocedure('public.network_pair_in_reach(text, boolean, text, boolean, boolean, boolean, boolean, boolean)'), to_regprocedure('public.network_opportunity_blocked(uuid, uuid)'), to_regprocedure('public.network_eligible_participants()'), to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)'), to_regprocedure('public.network_opportunity_hide_core(uuid, uuid, uuid)'), to_regprocedure('public.network_opportunity_unhide_core(uuid, uuid, uuid)'), to_regprocedure('public.network_opportunity_hidden_core(uuid, uuid)'))
                           and not q.prosecdef and q.proconfig @> array['search_path=""']
                           and not has_function_privilege('authenticated', q.oid, 'EXECUTE')
                           and not has_function_privilege('anon', q.oid, 'EXECUTE')) = 9,
  'tabelas_fechadas', (select count(*) from pg_catalog.pg_class c
                        where c.oid in ('public.network_opportunity_query'::regclass, 'public.network_opportunity_reveal'::regclass, 'public.network_opportunity_hidden'::regclass, 'public.network_opportunity_view'::regclass) and c.relrowsecurity
                          and not has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
                          and not has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')) = 4
    and not exists (select 1 from pg_catalog.pg_policies p where p.schemaname = 'public' and p.tablename like 'network\_opportunity\_%'),
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'vazias', (select count(*) from public.network_opportunity_query) = 0
    and (select count(*) from public.network_opportunity_reveal) = 0
    and (select count(*) from public.network_opportunity_hidden) = 0
    and (select count(*) from public.network_opportunity_view) = 0,
  'funcoes_existentes_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and (p.proname like 'network\_%' or p.proname like '%trade%' or p.proname like '%wishlist%'
            or p.proname like 'platform\_age%')
       and p.proname not in ('get_my_wishlist_opportunities', 'hide_my_wishlist_opportunity', 'unhide_my_wishlist_opportunity', 'list_my_hidden_wishlist_opportunities', 'network_reach_rank', 'network_band_rank', 'network_pair_in_reach', 'network_opportunity_blocked', 'network_eligible_participants', 'network_opportunity_core', 'network_opportunity_hide_core', 'network_opportunity_unhide_core', 'network_opportunity_hidden_core')), '')),
  'dados_rede_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.network_participation x), '')
                     || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_consent x), '')
                     || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_consent_document x), '')
                     || coalesce((select string_agg(x::text, ',' order by x::text) from public.collector_location x), '')),
  'dados_troca_desejos_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.trade_availability x), '')
                     || coalesce((select string_agg(x::text, ',' order by x::text) from public.card_wishlist_entry x), '')),
  'exemplares_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.physical_card x), '')),
  'estrutura_existente_md5', md5(coalesce((
    select string_agg(t.k, ',' order by t.k) from (
      select 'col:' || a.attrelid::regclass::text || '.' || a.attname || ':' || format_type(a.atttypid, a.atttypmod)
             || ':' || a.attnotnull::text || ':' || coalesce(pg_catalog.pg_get_expr(ad.adbin, ad.adrelid), '') as k
        from pg_catalog.pg_attribute a
        left join pg_catalog.pg_attrdef ad on ad.adrelid = a.attrelid and ad.adnum = a.attnum
       where a.attrelid = any (array['public.physical_card'::regclass, 'public.trade_availability'::regclass, 'public.card_wishlist_entry'::regclass, 'public.inventory'::regclass, 'public.card_condition'::regclass, 'public.language'::regclass, 'public.network_participation'::regclass, 'public.network_consent'::regclass, 'public.network_consent_document'::regclass, 'public.collector_location'::regclass, 'public.user_age_profile'::regclass, 'public.geo_br_municipality'::regclass, 'public.geo_br_municipality_point'::regclass, 'public.geo_br_federative_unit'::regclass]) and a.attnum > 0 and not a.attisdropped
      union all
      select 'con:' || k.conrelid::regclass::text || '.' || k.conname || ':' || pg_catalog.pg_get_constraintdef(k.oid)
        from pg_catalog.pg_constraint k where k.conrelid = any (array['public.physical_card'::regclass, 'public.trade_availability'::regclass, 'public.card_wishlist_entry'::regclass, 'public.inventory'::regclass, 'public.card_condition'::regclass, 'public.language'::regclass, 'public.network_participation'::regclass, 'public.network_consent'::regclass, 'public.network_consent_document'::regclass, 'public.collector_location'::regclass, 'public.user_age_profile'::regclass, 'public.geo_br_municipality'::regclass, 'public.geo_br_municipality_point'::regclass, 'public.geo_br_federative_unit'::regclass])
      union all
      select 'trg:' || g.tgrelid::regclass::text || '.' || g.tgname || ':' || g.tgenabled::text || ':' || g.tgfoid::regproc::text
        from pg_catalog.pg_trigger g where g.tgrelid = any (array['public.physical_card'::regclass, 'public.trade_availability'::regclass, 'public.card_wishlist_entry'::regclass, 'public.inventory'::regclass, 'public.card_condition'::regclass, 'public.language'::regclass, 'public.network_participation'::regclass, 'public.network_consent'::regclass, 'public.network_consent_document'::regclass, 'public.collector_location'::regclass, 'public.user_age_profile'::regclass, 'public.geo_br_municipality'::regclass, 'public.geo_br_municipality_point'::regclass, 'public.geo_br_federative_unit'::regclass]) and not g.tgisinternal
      union all
      select 'idx:' || ix.indrelid::regclass::text || '.' || ix.indexrelid::regclass::text || ':' || pg_catalog.pg_get_indexdef(ix.indexrelid)
        from pg_catalog.pg_index ix
       where ix.indrelid = any (array['public.physical_card'::regclass, 'public.trade_availability'::regclass, 'public.card_wishlist_entry'::regclass, 'public.inventory'::regclass, 'public.card_condition'::regclass, 'public.language'::regclass, 'public.network_participation'::regclass, 'public.network_consent'::regclass, 'public.network_consent_document'::regclass, 'public.collector_location'::regclass, 'public.user_age_profile'::regclass, 'public.geo_br_municipality'::regclass, 'public.geo_br_municipality_point'::regclass, 'public.geo_br_federative_unit'::regclass]) and ix.indexrelid::regclass::text <> 'ix_physical_card_card_variant'
      union all
      select 'pol:' || po.tablename || '.' || po.policyname || ':' || po.cmd || ':' || coalesce(po.qual, '')
        from pg_catalog.pg_policies po
       where po.schemaname = 'public' and po.tablename in ('physical_card', 'trade_availability', 'card_wishlist_entry', 'inventory', 'card_condition', 'language', 'network_participation', 'network_consent', 'network_consent_document', 'collector_location', 'user_age_profile', 'geo_br_municipality', 'geo_br_municipality_point', 'geo_br_federative_unit')) t), ''))
) as ci04a_post;
