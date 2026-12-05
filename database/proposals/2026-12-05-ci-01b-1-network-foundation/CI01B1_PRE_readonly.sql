/*
CI-01B-1 — PRE SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Nada da 5409 existe; dependências do CI-01A e do Auth presentes; NFC disponível; papel pode criar.
*/

select jsonb_build_object(
  'executor',           current_user,
  'objetos_ausentes',   to_regclass('public.network_participation') is null
                        and to_regclass('public.network_consent') is null
                        and to_regclass('public.network_consent_event') is null
                        and to_regclass('public.network_consent_document') is null
                        and to_regprocedure('public.get_my_network_status()') is null
                        and to_regprocedure('public.network_status_for(uuid)') is null,
  'ci01a_presente',     to_regclass('public.collector_location') is not null
                        and exists (select 1 from pg_catalog.pg_attribute a
                                     where a.attrelid = 'public.collector_location'::regclass
                                       and a.attname = 'postal_code_status' and not a.attisdropped),
  'auth_disponivel',    to_regprocedure('auth.uid()') is not null
                        and exists (select 1 from pg_catalog.pg_attribute a
                                     where a.attrelid = 'auth.users'::regclass
                                       and a.attname = 'email_confirmed_at' and not a.attisdropped),
  'nfc_disponivel',     normalize(U&'e\0301', NFC) = U&'\00E9',
  'pode_criar',         pg_catalog.has_schema_privilege(current_user, 'public', 'CREATE')
) as ci01b1_pre;
