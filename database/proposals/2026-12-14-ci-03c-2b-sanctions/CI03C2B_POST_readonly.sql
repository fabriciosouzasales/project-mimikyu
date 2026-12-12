/*
5428 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci03c2b.py (não editar).
Confere: dez tabelas privadas (catálogo de regras com 8 códigos e calendário com 39 dias não úteis; as outras
oito vazias — nenhum revisor, decisão, recurso, aviso ou preservação); 32 funções novas e 13 substituídas com os corpos exatos da migration;
públicas só para authenticated; internas e substituídas internas fechadas; SECURITY DEFINER só nas públicas; search_path
vazio; sem sobrecarga; gatilhos de imutabilidade; encerramento de caso com ACTION; identidades com SET NULL; retenção
agendada; suspensão global intacta; descoberta e conversas fechadas; WISHLIST_MATCHING não publicado; *_md5 iguais ao PRE.
*/

select jsonb_build_object(
  'executor', current_user,
  'aplicada', to_regclass('public.network_rule') is not null and to_regclass('public.network_reviewer') is not null and to_regclass('public.network_decision') is not null and to_regclass('public.network_decision_event') is not null and to_regclass('public.network_appeal') is not null and to_regclass('public.network_return_request') is not null and to_regclass('public.network_moderation_notice') is not null and to_regclass('public.network_evidence_hold') is not null and to_regclass('public.network_sanction_audit') is not null and to_regclass('public.network_business_holiday') is not null
    and to_regprocedure('public.network_append_only_guard()') is not null
    and to_regprocedure('public.network_decision_end(uuid)') is not null
    and to_regprocedure('public.network_decision_kind(uuid)') is not null
    and to_regprocedure('public.network_restriction_info(uuid)') is not null
    and to_regprocedure('public.network_restriction_active(uuid)') is not null
    and to_regprocedure('public.network_moderation_conflict(uuid, uuid)') is not null
    and to_regprocedure('public.network_reviewer_eligible(uuid, uuid, uuid)') is not null
    and to_regprocedure('public.network_review_access(uuid, uuid)') is not null
    and to_regprocedure('public.network_case_preserved(uuid, timestamptz)') is not null
    and to_regprocedure('public.network_sanction_notify(uuid, uuid, text)') is not null
    and to_regprocedure('public.network_sanction_log(uuid, uuid, uuid, uuid, text, text)') is not null
    and to_regprocedure('public.network_decision_lift_precautions(uuid, uuid, text)') is not null
    and to_regprocedure('public.network_sanction_purge()') is not null
    and to_regprocedure('public.network_business_due(timestamptz, integer)') is not null
    and to_regprocedure('public.network_public_text_issue(uuid, text)') is not null
    and to_regprocedure('public.network_text_norm(text)') is not null
    and to_regprocedure('public.network_terminate_participation(uuid)') is not null
    and to_regprocedure('public.moderation_decision_options(uuid)') is not null
    and to_regprocedure('public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)') is not null
    and to_regprocedure('public.moderation_list_reviews()') is not null
    and to_regprocedure('public.moderation_review_precaution(uuid, text, text)') is not null
    and to_regprocedure('public.moderation_review_appeal(uuid, text, text, text, text)') is not null
    and to_regprocedure('public.moderation_review_return(uuid, text, text, text)') is not null
    and to_regprocedure('public.moderation_hold_evidence(uuid, text, text, integer)') is not null
    and to_regprocedure('public.moderation_release_evidence_hold(uuid, text)') is not null
    and to_regprocedure('public.moderation_sanction_indicators()') is not null
    and to_regprocedure('public.admin_grant_appeal_reviewer(uuid, text)') is not null
    and to_regprocedure('public.admin_revoke_appeal_reviewer(uuid, text)') is not null
    and to_regprocedure('public.list_my_moderation_decisions()') is not null
    and to_regprocedure('public.file_my_appeal(uuid, text)') is not null
    and to_regprocedure('public.request_my_return(uuid, text)') is not null
    and to_regprocedure('public.mark_my_moderation_notices_read(uuid[])') is not null,
  'tabelas_privadas', (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_rule'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_rule')
    and not has_table_privilege('authenticated', 'public.network_rule', 'SELECT') and not has_table_privilege('authenticated', 'public.network_rule', 'INSERT')
    and not has_table_privilege('authenticated', 'public.network_rule', 'UPDATE') and not has_table_privilege('authenticated', 'public.network_rule', 'DELETE')
    and not has_table_privilege('anon', 'public.network_rule', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_reviewer'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_reviewer')
    and not has_table_privilege('authenticated', 'public.network_reviewer', 'SELECT') and not has_table_privilege('authenticated', 'public.network_reviewer', 'INSERT')
    and not has_table_privilege('authenticated', 'public.network_reviewer', 'UPDATE') and not has_table_privilege('authenticated', 'public.network_reviewer', 'DELETE')
    and not has_table_privilege('anon', 'public.network_reviewer', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_decision'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_decision')
    and not has_table_privilege('authenticated', 'public.network_decision', 'SELECT') and not has_table_privilege('authenticated', 'public.network_decision', 'INSERT')
    and not has_table_privilege('authenticated', 'public.network_decision', 'UPDATE') and not has_table_privilege('authenticated', 'public.network_decision', 'DELETE')
    and not has_table_privilege('anon', 'public.network_decision', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_decision_event'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_decision_event')
    and not has_table_privilege('authenticated', 'public.network_decision_event', 'SELECT') and not has_table_privilege('authenticated', 'public.network_decision_event', 'INSERT')
    and not has_table_privilege('authenticated', 'public.network_decision_event', 'UPDATE') and not has_table_privilege('authenticated', 'public.network_decision_event', 'DELETE')
    and not has_table_privilege('anon', 'public.network_decision_event', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_appeal'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_appeal')
    and not has_table_privilege('authenticated', 'public.network_appeal', 'SELECT') and not has_table_privilege('authenticated', 'public.network_appeal', 'INSERT')
    and not has_table_privilege('authenticated', 'public.network_appeal', 'UPDATE') and not has_table_privilege('authenticated', 'public.network_appeal', 'DELETE')
    and not has_table_privilege('anon', 'public.network_appeal', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_return_request'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_return_request')
    and not has_table_privilege('authenticated', 'public.network_return_request', 'SELECT') and not has_table_privilege('authenticated', 'public.network_return_request', 'INSERT')
    and not has_table_privilege('authenticated', 'public.network_return_request', 'UPDATE') and not has_table_privilege('authenticated', 'public.network_return_request', 'DELETE')
    and not has_table_privilege('anon', 'public.network_return_request', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_moderation_notice'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_moderation_notice')
    and not has_table_privilege('authenticated', 'public.network_moderation_notice', 'SELECT') and not has_table_privilege('authenticated', 'public.network_moderation_notice', 'INSERT')
    and not has_table_privilege('authenticated', 'public.network_moderation_notice', 'UPDATE') and not has_table_privilege('authenticated', 'public.network_moderation_notice', 'DELETE')
    and not has_table_privilege('anon', 'public.network_moderation_notice', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_evidence_hold'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_evidence_hold')
    and not has_table_privilege('authenticated', 'public.network_evidence_hold', 'SELECT') and not has_table_privilege('authenticated', 'public.network_evidence_hold', 'INSERT')
    and not has_table_privilege('authenticated', 'public.network_evidence_hold', 'UPDATE') and not has_table_privilege('authenticated', 'public.network_evidence_hold', 'DELETE')
    and not has_table_privilege('anon', 'public.network_evidence_hold', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_sanction_audit'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_sanction_audit')
    and not has_table_privilege('authenticated', 'public.network_sanction_audit', 'SELECT') and not has_table_privilege('authenticated', 'public.network_sanction_audit', 'INSERT')
    and not has_table_privilege('authenticated', 'public.network_sanction_audit', 'UPDATE') and not has_table_privilege('authenticated', 'public.network_sanction_audit', 'DELETE')
    and not has_table_privilege('anon', 'public.network_sanction_audit', 'SELECT')
    and (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = to_regclass('public.network_business_holiday'))
    and not exists (select 1 from pg_catalog.pg_policies po where po.schemaname = 'public' and po.tablename = 'network_business_holiday')
    and not has_table_privilege('authenticated', 'public.network_business_holiday', 'SELECT') and not has_table_privilege('authenticated', 'public.network_business_holiday', 'INSERT')
    and not has_table_privilege('authenticated', 'public.network_business_holiday', 'UPDATE') and not has_table_privilege('authenticated', 'public.network_business_holiday', 'DELETE')
    and not has_table_privilege('anon', 'public.network_business_holiday', 'SELECT'),
  'tabelas_vazias', not exists (select 1 from public.network_reviewer) and not exists (select 1 from public.network_decision) and not exists (select 1 from public.network_decision_event) and not exists (select 1 from public.network_appeal) and not exists (select 1 from public.network_return_request) and not exists (select 1 from public.network_moderation_notice) and not exists (select 1 from public.network_evidence_hold) and not exists (select 1 from public.network_sanction_audit),
  'catalogo_de_regras', (select count(*) from public.network_rule r where r.active and r.version = '2026-12') = 8
    and not exists (select 1 from public.network_rule r where cardinality(r.categories) = 0),
  'calendario_de_dias_nao_uteis', (select count(*) from public.network_business_holiday) = 39,
  'consentimento_com_moderacao', (select pg_catalog.pg_get_constraintdef(k.oid) from pg_catalog.pg_constraint k where k.conname = 'chk_network_consent_event_reason' and k.conrelid = 'public.network_consent_event'::regclass) like '%''USER''::text, ''LEAVE''::text, ''MODERATION''::text]%',
  'corpos_conferem', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_append_only_guard()')) = '022fdf1acdb824518264ecaff2e8c942'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_decision_end(uuid)')) = '1ff806b12efc583981c38f3482aee75f'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_decision_kind(uuid)')) = '7848c9a9485a386aa021140ff9337e51'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_restriction_info(uuid)')) = 'a9f0385da22a41b592c4d2149f64300b'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_restriction_active(uuid)')) = '3ed03dc61d05fee00f943329bf204682'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_moderation_conflict(uuid, uuid)')) = '9440a6a24d8d366c8e75aec93884397f'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_reviewer_eligible(uuid, uuid, uuid)')) = '03584c556282694e907e22d6f55cb07d'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_review_access(uuid, uuid)')) = 'ac2857375062e8f84d97fe6620616322'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_case_preserved(uuid, timestamptz)')) = '777f4522ba4cb184239c58ec9e52123c'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_sanction_notify(uuid, uuid, text)')) = '090dc3eb0c560c5341002177f0c50868'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_sanction_log(uuid, uuid, uuid, uuid, text, text)')) = 'b0dc8272fd266c77bace71e7591a0c46'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_decision_lift_precautions(uuid, uuid, text)')) = '3b748da7683d3279da2085e1662b7b3b'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_sanction_purge()')) = '9b7bcd79be773343e0725340edaa85d0'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_business_due(timestamptz, integer)')) = '5784ba54c46158b2508abf414921ae4d'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_public_text_issue(uuid, text)')) = 'e6a4be0e49d76a7f8b3564612522b4c2'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_text_norm(text)')) = '96475af1d5d3ec11bc1c9f7a55b460d3'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_terminate_participation(uuid)')) = '683c12c85348ff4f6fbd4f474467398b'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_decision_options(uuid)')) = '4f4dc883e4f5d22277aa8b33c1b3670d'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)')) = 'f792ca974d48824ac497e2ffd1627888'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_list_reviews()')) = '339aab53f8f012fc516f4944f6dd13cb'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_review_precaution(uuid, text, text)')) = 'cc67fb7c15863da2297696f178ef2eac'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_review_appeal(uuid, text, text, text, text)')) = '5a48a20acba14b6c5ba204f22ade965c'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_review_return(uuid, text, text, text)')) = '68827dc5f0d028299530e1754a33826e'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_hold_evidence(uuid, text, text, integer)')) = '1f7f5fad92eb078a4861fea337879064'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_release_evidence_hold(uuid, text)')) = 'c8ca635566190290c66f76bbcbb90351'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_sanction_indicators()')) = 'e81d1a93449137433b4822c7142d2f4d'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.admin_grant_appeal_reviewer(uuid, text)')) = 'ed113f7a1bc4e04594a3e02eed17649b'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.admin_revoke_appeal_reviewer(uuid, text)')) = 'cf454c765d2689d7ba95466ea6304549'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_moderation_decisions()')) = '9acfcae0157113529003ebdaf0e49061'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.file_my_appeal(uuid, text)')) = 'bc6e1ca7475bcdbe5c881e10f823842b'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.request_my_return(uuid, text)')) = '1424e4583eaabc4ff574ace1f747bb2a'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.mark_my_moderation_notices_read(uuid[])')) = 'e14b63ccad85fe73d6c8607a481a0187'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_status_for(uuid)')) = '01228f8b397254a363d7010ee11622ad'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_eligible_participants()')) = '919f89aeeca96ac53c95e80ade7b162e'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_status(public.network_connection_request, uuid)')) = '5f123e5ab04846b9b9ab7fd2e73dd2db'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_purge()')) = '132f3ca13f0b1d1477934efabeaff0b2'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_whoami()')) = '5f617223052895dab945465dee26174a'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_list_cases(text, integer, integer)')) = 'b5bcf96486e8741996965bba4abd2ecb'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_case(uuid, text)')) = '154d74cfc931d699ccd033d604d01146'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_start_review(uuid, text)')) = '35a52a8a7f40e4786491a85a9e2fe1d9'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_set_priority(uuid, text, text)')) = '91caeb58f6b041e8bed49156a4bf2bef'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_evidence(uuid, uuid, text)')) = 'eab8b86e6574af07abef7019883eb24e'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_reveal_reporter(uuid, uuid, text)')) = 'bbe27907028d622dd930a78ab284cae1'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_add_note(uuid, text)')) = '15eb3b37c0794619102f45534dfb3297'
    and (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_close_case(uuid, text)')) = 'c8a7c4dad6b6ebc45b547ccc77e22602',
  'publicas_so_authenticated', has_function_privilege('authenticated', 'public.moderation_decision_options(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_decision_options(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_decision_options(uuid)'))
    and has_function_privilege('authenticated', 'public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)'))
    and has_function_privilege('authenticated', 'public.moderation_list_reviews()', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_list_reviews()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_list_reviews()'))
    and has_function_privilege('authenticated', 'public.moderation_review_precaution(uuid, text, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_review_precaution(uuid, text, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_review_precaution(uuid, text, text)'))
    and has_function_privilege('authenticated', 'public.moderation_review_appeal(uuid, text, text, text, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_review_appeal(uuid, text, text, text, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_review_appeal(uuid, text, text, text, text)'))
    and has_function_privilege('authenticated', 'public.moderation_review_return(uuid, text, text, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_review_return(uuid, text, text, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_review_return(uuid, text, text, text)'))
    and has_function_privilege('authenticated', 'public.moderation_hold_evidence(uuid, text, text, integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_hold_evidence(uuid, text, text, integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_hold_evidence(uuid, text, text, integer)'))
    and has_function_privilege('authenticated', 'public.moderation_release_evidence_hold(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_release_evidence_hold(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_release_evidence_hold(uuid, text)'))
    and has_function_privilege('authenticated', 'public.moderation_sanction_indicators()', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_sanction_indicators()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_sanction_indicators()'))
    and has_function_privilege('authenticated', 'public.admin_grant_appeal_reviewer(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.admin_grant_appeal_reviewer(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.admin_grant_appeal_reviewer(uuid, text)'))
    and has_function_privilege('authenticated', 'public.admin_revoke_appeal_reviewer(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.admin_revoke_appeal_reviewer(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.admin_revoke_appeal_reviewer(uuid, text)'))
    and has_function_privilege('authenticated', 'public.list_my_moderation_decisions()', 'EXECUTE') and not has_function_privilege('anon', 'public.list_my_moderation_decisions()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_moderation_decisions()'))
    and has_function_privilege('authenticated', 'public.file_my_appeal(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.file_my_appeal(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.file_my_appeal(uuid, text)'))
    and has_function_privilege('authenticated', 'public.request_my_return(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.request_my_return(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.request_my_return(uuid, text)'))
    and has_function_privilege('authenticated', 'public.mark_my_moderation_notices_read(uuid[])', 'EXECUTE') and not has_function_privilege('anon', 'public.mark_my_moderation_notices_read(uuid[])', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.mark_my_moderation_notices_read(uuid[])'))
    and has_function_privilege('authenticated', 'public.moderation_whoami()', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_whoami()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_whoami()'))
    and has_function_privilege('authenticated', 'public.moderation_list_cases(text, integer, integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_list_cases(text, integer, integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_list_cases(text, integer, integer)'))
    and has_function_privilege('authenticated', 'public.moderation_get_case(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_get_case(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_case(uuid, text)'))
    and has_function_privilege('authenticated', 'public.moderation_start_review(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_start_review(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_start_review(uuid, text)'))
    and has_function_privilege('authenticated', 'public.moderation_set_priority(uuid, text, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_set_priority(uuid, text, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_set_priority(uuid, text, text)'))
    and has_function_privilege('authenticated', 'public.moderation_get_evidence(uuid, uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_get_evidence(uuid, uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_evidence(uuid, uuid, text)'))
    and has_function_privilege('authenticated', 'public.moderation_reveal_reporter(uuid, uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_reveal_reporter(uuid, uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_reveal_reporter(uuid, uuid, text)'))
    and has_function_privilege('authenticated', 'public.moderation_add_note(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_add_note(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_add_note(uuid, text)'))
    and has_function_privilege('authenticated', 'public.moderation_close_case(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.moderation_close_case(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_close_case(uuid, text)')),
  'internas_fechadas', not has_function_privilege('authenticated', 'public.network_append_only_guard()', 'EXECUTE') and not has_function_privilege('anon', 'public.network_append_only_guard()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_append_only_guard()'))
    and not has_function_privilege('authenticated', 'public.network_decision_end(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_decision_end(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_decision_end(uuid)'))
    and not has_function_privilege('authenticated', 'public.network_decision_kind(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_decision_kind(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_decision_kind(uuid)'))
    and not has_function_privilege('authenticated', 'public.network_restriction_info(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_restriction_info(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_restriction_info(uuid)'))
    and not has_function_privilege('authenticated', 'public.network_restriction_active(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_restriction_active(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_restriction_active(uuid)'))
    and not has_function_privilege('authenticated', 'public.network_moderation_conflict(uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_moderation_conflict(uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_moderation_conflict(uuid, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_reviewer_eligible(uuid, uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_reviewer_eligible(uuid, uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_reviewer_eligible(uuid, uuid, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_review_access(uuid, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_review_access(uuid, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_review_access(uuid, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_case_preserved(uuid, timestamptz)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_case_preserved(uuid, timestamptz)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_case_preserved(uuid, timestamptz)'))
    and not has_function_privilege('authenticated', 'public.network_sanction_notify(uuid, uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_sanction_notify(uuid, uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_sanction_notify(uuid, uuid, text)'))
    and not has_function_privilege('authenticated', 'public.network_sanction_log(uuid, uuid, uuid, uuid, text, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_sanction_log(uuid, uuid, uuid, uuid, text, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_sanction_log(uuid, uuid, uuid, uuid, text, text)'))
    and not has_function_privilege('authenticated', 'public.network_decision_lift_precautions(uuid, uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_decision_lift_precautions(uuid, uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_decision_lift_precautions(uuid, uuid, text)'))
    and not has_function_privilege('authenticated', 'public.network_sanction_purge()', 'EXECUTE') and not has_function_privilege('anon', 'public.network_sanction_purge()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_sanction_purge()'))
    and not has_function_privilege('authenticated', 'public.network_business_due(timestamptz, integer)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_business_due(timestamptz, integer)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_business_due(timestamptz, integer)'))
    and not has_function_privilege('authenticated', 'public.network_public_text_issue(uuid, text)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_public_text_issue(uuid, text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_public_text_issue(uuid, text)'))
    and not has_function_privilege('authenticated', 'public.network_text_norm(text)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_text_norm(text)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_text_norm(text)'))
    and not has_function_privilege('authenticated', 'public.network_terminate_participation(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_terminate_participation(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_terminate_participation(uuid)'))
    and not has_function_privilege('authenticated', 'public.network_status_for(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_status_for(uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_status_for(uuid)'))
    and not has_function_privilege('authenticated', 'public.network_eligible_participants()', 'EXECUTE') and not has_function_privilege('anon', 'public.network_eligible_participants()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_eligible_participants()'))
    and not has_function_privilege('authenticated', 'public.network_request_status(public.network_connection_request, uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.network_request_status(public.network_connection_request, uuid)', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_status(public.network_connection_request, uuid)'))
    and not has_function_privilege('authenticated', 'public.network_report_purge()', 'EXECUTE') and not has_function_privilege('anon', 'public.network_report_purge()', 'EXECUTE')
    and (select p.proacl is not null and not exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)
           from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_purge()')),
  'definer_so_publicas', (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_decision_options(uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_list_reviews()'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_review_precaution(uuid, text, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_review_appeal(uuid, text, text, text, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_review_return(uuid, text, text, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_hold_evidence(uuid, text, text, integer)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_release_evidence_hold(uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_sanction_indicators()'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.admin_grant_appeal_reviewer(uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.admin_revoke_appeal_reviewer(uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.list_my_moderation_decisions()'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.file_my_appeal(uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.request_my_return(uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.mark_my_moderation_notices_read(uuid[])'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_whoami()'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_list_cases(text, integer, integer)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_case(uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_start_review(uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_set_priority(uuid, text, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_get_evidence(uuid, uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_reveal_reporter(uuid, uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_add_note(uuid, text)'))
    and (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.moderation_close_case(uuid, text)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_append_only_guard()'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_decision_end(uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_decision_kind(uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_restriction_info(uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_restriction_active(uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_moderation_conflict(uuid, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_reviewer_eligible(uuid, uuid, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_review_access(uuid, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_case_preserved(uuid, timestamptz)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_sanction_notify(uuid, uuid, text)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_sanction_log(uuid, uuid, uuid, uuid, text, text)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_decision_lift_precautions(uuid, uuid, text)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_sanction_purge()'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_business_due(timestamptz, integer)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_public_text_issue(uuid, text)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_text_norm(text)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_terminate_participation(uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_status_for(uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_eligible_participants()'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_request_status(public.network_connection_request, uuid)'))
    and not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = to_regprocedure('public.network_report_purge()')),
  'search_path_vazio', (select count(*) from pg_catalog.pg_proc p
                          where p.oid in (to_regprocedure('public.network_append_only_guard()'), to_regprocedure('public.network_decision_end(uuid)'), to_regprocedure('public.network_decision_kind(uuid)'), to_regprocedure('public.network_restriction_info(uuid)'), to_regprocedure('public.network_restriction_active(uuid)'), to_regprocedure('public.network_moderation_conflict(uuid, uuid)'), to_regprocedure('public.network_reviewer_eligible(uuid, uuid, uuid)'), to_regprocedure('public.network_review_access(uuid, uuid)'), to_regprocedure('public.network_case_preserved(uuid, timestamptz)'), to_regprocedure('public.network_sanction_notify(uuid, uuid, text)'), to_regprocedure('public.network_sanction_log(uuid, uuid, uuid, uuid, text, text)'), to_regprocedure('public.network_decision_lift_precautions(uuid, uuid, text)'), to_regprocedure('public.network_sanction_purge()'), to_regprocedure('public.network_business_due(timestamptz, integer)'), to_regprocedure('public.network_public_text_issue(uuid, text)'), to_regprocedure('public.network_text_norm(text)'), to_regprocedure('public.network_terminate_participation(uuid)'), to_regprocedure('public.moderation_decision_options(uuid)'), to_regprocedure('public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)'), to_regprocedure('public.moderation_list_reviews()'), to_regprocedure('public.moderation_review_precaution(uuid, text, text)'), to_regprocedure('public.moderation_review_appeal(uuid, text, text, text, text)'), to_regprocedure('public.moderation_review_return(uuid, text, text, text)'), to_regprocedure('public.moderation_hold_evidence(uuid, text, text, integer)'), to_regprocedure('public.moderation_release_evidence_hold(uuid, text)'), to_regprocedure('public.moderation_sanction_indicators()'), to_regprocedure('public.admin_grant_appeal_reviewer(uuid, text)'), to_regprocedure('public.admin_revoke_appeal_reviewer(uuid, text)'), to_regprocedure('public.list_my_moderation_decisions()'), to_regprocedure('public.file_my_appeal(uuid, text)'), to_regprocedure('public.request_my_return(uuid, text)'), to_regprocedure('public.mark_my_moderation_notices_read(uuid[])'), to_regprocedure('public.network_status_for(uuid)'), to_regprocedure('public.network_eligible_participants()'), to_regprocedure('public.network_request_status(public.network_connection_request, uuid)'), to_regprocedure('public.network_report_purge()'), to_regprocedure('public.moderation_whoami()'), to_regprocedure('public.moderation_list_cases(text, integer, integer)'), to_regprocedure('public.moderation_get_case(uuid, text)'), to_regprocedure('public.moderation_start_review(uuid, text)'), to_regprocedure('public.moderation_set_priority(uuid, text, text)'), to_regprocedure('public.moderation_get_evidence(uuid, uuid, text)'), to_regprocedure('public.moderation_reveal_reporter(uuid, uuid, text)'), to_regprocedure('public.moderation_add_note(uuid, text)'), to_regprocedure('public.moderation_close_case(uuid, text)'))
                            and p.proconfig = array['search_path=""']) = 45,
  'sem_sobrecarga', (select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname in ('network_append_only_guard', 'network_decision_end', 'network_decision_kind', 'network_restriction_info', 'network_restriction_active', 'network_moderation_conflict', 'network_reviewer_eligible', 'network_review_access', 'network_case_preserved', 'network_sanction_notify', 'network_sanction_log', 'network_decision_lift_precautions', 'network_sanction_purge', 'network_business_due', 'network_public_text_issue', 'network_text_norm', 'network_terminate_participation', 'moderation_decision_options', 'moderation_decide', 'moderation_list_reviews', 'moderation_review_precaution', 'moderation_review_appeal', 'moderation_review_return', 'moderation_hold_evidence', 'moderation_release_evidence_hold', 'moderation_sanction_indicators', 'admin_grant_appeal_reviewer', 'admin_revoke_appeal_reviewer', 'list_my_moderation_decisions', 'file_my_appeal', 'request_my_return', 'mark_my_moderation_notices_read', 'network_status_for', 'network_eligible_participants', 'network_request_status', 'network_report_purge', 'moderation_whoami', 'moderation_list_cases', 'moderation_get_case', 'moderation_start_review', 'moderation_set_priority', 'moderation_get_evidence', 'moderation_reveal_reporter', 'moderation_add_note', 'moderation_close_case')) = 45,
  'imutabilidade', (select count(*) from pg_catalog.pg_trigger t
                      where not t.tgisinternal and t.tgfoid = to_regprocedure('public.network_append_only_guard()')
                        and t.tgrelid in ('public.network_decision'::regclass, 'public.network_decision_event'::regclass,
                                          'public.network_sanction_audit'::regclass)) = 3,
  'caso_com_acao', (select pg_catalog.pg_get_constraintdef(k.oid) from pg_catalog.pg_constraint k where k.conname = 'chk_network_case_closed' and k.conrelid = 'public.network_case'::regclass) like '%''NO_ACTION''::text, ''EXPIRED''::text, ''ACTION''::text]%',
  'identidades_sem_cascata', (select count(*) from pg_catalog.pg_constraint k
                                where k.contype = 'f' and k.confdeltype = 'n'
                                  and k.conname in ('fk_network_decision_subject', 'fk_network_decision_decided_by',
                                                    'fk_network_appeal_appellant', 'fk_network_appeal_reviewer')) = 4,
  'agendamento', (select count(*) from cron.job j where j.jobname = 'network-sanctions-daily-purge') = 1
    and exists (select 1 from cron.job j where j.jobname = 'network-sanctions-daily-purge' and j.schedule = '25 4 * * *' and j.active
                 and md5(j.command) = '09a5e677e9750b4f16927a10c49af22e'),
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'conversas_fechadas', not coalesce(public.network_conversations_open(), true),
  'suspensao_global_desligada', not coalesce(public.network_connection_suspended(), true),
  'wishlist_matching_nao_publicado', not exists (select 1 from public.network_consent_document d
                                                   where d.purpose = 'WISHLIST_MATCHING' and d.status = 'PUBLISHED'),
  'funcoes_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || md5(p.prosrc), ',' order by p.proname, md5(p.prosrc))
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('is_admin', 'network_apply', 'network_derived_status', 'network_missing_requirements', 'get_my_network_status', 'network_discovery_open', 'network_conversations_open', 'network_connection_suspended', 'network_conversation_view', 'network_message_send_core', 'network_opportunity_core', 'network_trade_cards_core', 'network_request_accept_core', 'network_request_left', 'list_my_messages', 'list_my_connection_requests', 'list_my_network_notifications', 'block_my_collector', 'network_is_moderator', 'network_moderation_log', 'network_report_create', 'report_message', 'report_collector', 'list_my_reports', 'moderation_indicators', 'admin_grant_network_moderator', 'admin_revoke_network_moderator')), '')),
  'acl_base_md5', md5(coalesce((
    select string_agg(p.proname::text || ':' || coalesce(p.proacl::text, ''), ',' order by p.proname, p.proacl::text)
      from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname in ('is_admin', 'network_apply', 'network_derived_status', 'network_missing_requirements', 'get_my_network_status', 'network_discovery_open', 'network_conversations_open', 'network_connection_suspended', 'network_conversation_view', 'network_message_send_core', 'network_opportunity_core', 'network_trade_cards_core', 'network_request_accept_core', 'network_request_left', 'list_my_messages', 'list_my_connection_requests', 'list_my_network_notifications', 'block_my_collector', 'network_is_moderator', 'network_moderation_log', 'network_report_create', 'report_message', 'report_collector', 'list_my_reports', 'moderation_indicators', 'admin_grant_network_moderator', 'admin_revoke_network_moderator', 'network_status_for', 'network_eligible_participants', 'network_request_status', 'network_report_purge', 'moderation_whoami', 'moderation_list_cases', 'moderation_get_case', 'moderation_start_review', 'moderation_set_priority', 'moderation_get_evidence', 'moderation_reveal_reporter', 'moderation_add_note', 'moderation_close_case')), '')
    || coalesce((select string_agg(c.relname::text || ':' || coalesce(c.relacl::text, '') || ':' || c.relrowsecurity::text, ',' order by c.relname)
      from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname in ('admin_user', 'network_moderator', 'network_moderator_event', 'network_case', 'network_report', 'network_participation', 'network_connection_request', 'network_connection', 'network_block')), '')),
  'tabelas_base_md5', md5(coalesce((select string_agg(x::text, ',' order by x::text) from public.admin_user x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_moderator x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_moderator_event x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_case x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_report x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_participation x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_connection_request x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_connection x), '') || coalesce((select string_agg(x::text, ',' order by x::text) from public.network_block x), ''))
) as ci03c2b_post;
