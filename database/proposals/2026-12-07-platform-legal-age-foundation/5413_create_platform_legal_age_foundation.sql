/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5413 - Fundação dos documentos gerais e do perfil etário (cadastro geral)
Versão......: 1.1 (2026-12-07, rodada A — PROPOSTA, NÃO EXECUTADA; 1.1: cadastro aberto a 17 anos)
Status......: Executar só pelo executor STD-005 (PLAT_MANIFEST.txt): PRE (gate) → 5413 → POST (gate),
              com autorização expressa. ATENÇÃO À ORDEM: publicar antes a versão web que envia
              birth_year/birth_month no cadastro (depois desta migration, cadastro sem esses dados é recusado).
Contrato....: docs/domain-modeling/connections/ci-01-collector-profile-contract.md §18 (política etária
              aprovada; documentos gerais separados da Rede).
Objetivo....: (1) documentos gerais da plataforma (Termos Gerais de Uso = aceite; Política de privacidade =
              ciência), versionados, com registro por titular e histórico append-only. A migration NÃO
              publica nenhum texto: sem versão publicada nada é exigido nem registrável.
              (2) perfil etário mínimo: só mês e ano de nascimento (sem dia, sem documento). A idade é contada
              como se o aniversário fosse no último dia do mês: a faixa só muda no 1º dia do mês seguinte,
              nunca antes da data efetiva. Faixas: UNDER_12 | TEEN_12_16 | MINOR_17 | ADULT | UNKNOWN.
              Declaração do titular uma única vez; correção só pelo suporte (admin), com motivo registrado.
              (3) cadastro: gatilho em auth.users exige mês/ano válidos, recusa menores de 12 e — enquanto
              platform_minor_signup_open() = false — recusa 12–16 anos (vínculo parental pendente); 17 e 18+ cadastram.
              Com documentos publicados, exige o aceite das versões vigentes no próprio cadastro.
Fora........: vínculo com responsável (pendente de definição e revisão jurídica); aplicação das restrições
              etárias em localização, compartilhamento público e Rede (pacote seguinte); exclusão de contas.
Acesso......: seis tabelas com RLS ligada, NENHUMA política e nenhum privilégio para anon/authenticated.
              Funções do titular SECURITY DEFINER, search_path vazio, auth.uid() obrigatório, só a linha do
              próprio titular. get_published_platform_documents() também para anon (versões publicadas são
              públicas e o formulário de cadastro precisa delas). Funções internas sem EXECUTE para a API.
Contrato....:
  get_published_platform_documents()                        → jsonb {purpose: version}
  get_my_platform_status()                                  → jsonb (faixa, documentos, pendências, recursos)
  declare_my_birth_month(p_year, p_month)                   → primeira declaração (uma vez)
  accept_my_platform_documents(p_terms_version, p_privacy_version) → aceite + ciência nas versões vigentes
  admin_correct_user_birth_month(p_user_id, p_year, p_month, p_reason) → correção comprovada (admin)
Erros.......: 28000 NOT_AUTHENTICATED; 42501 NOT_AUTHORIZED; 22023 INVALID_BIRTH_MONTH | UNDER_MINIMUM_AGE |
              DOCUMENT_VERSION_MISMATCH | INVALID_REASON | USER_NOT_FOUND; 55000 AGE_ALREADY_DECLARED |
              DOCUMENT_UNAVAILABLE. Cadastro: BIRTH_MONTH_REQUIRED | INVALID_BIRTH_MONTH | UNDER_MINIMUM_AGE |
              MINOR_SIGNUP_CLOSED | LEGAL_ACCEPTANCE_REQUIRED (o formulário valida antes; isto é a garantia).
================================================================
*/
begin;

set local lock_timeout = '5s';

-- ---------------------------------------------------------------- regras puras (internas, imutáveis)

-- Idade em anos completos em p_on, contando o aniversário no último dia do mês de nascimento.
create function public.platform_age_years(p_year integer, p_month integer, p_on date)
returns integer
language sql
immutable
set search_path = ''
as $fn$
  select case
           when p_year is null or p_month is null or p_on is null or p_month < 1 or p_month > 12 then null
           else floor(((extract(year from p_on)::integer * 12 + extract(month from p_on)::integer)
                       - (p_year * 12 + p_month) - 1) / 12.0)::integer
         end
$fn$;

create function public.platform_age_band(p_age integer)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case
           when p_age is null then 'UNKNOWN'
           when p_age < 12 then 'UNDER_12'
           when p_age <= 16 then 'TEEN_12_16'
           when p_age = 17 then 'MINOR_17'
           else 'ADULT'
         end
$fn$;

-- Problema na declaração (null = válida). Ano entre 1900 e o ano corrente; mês 1..12; idade >= 0; >= 12 anos.
create function public.platform_birth_issue(p_year integer, p_month integer, p_on date)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case
           when p_year is null or p_month is null then 'BIRTH_MONTH_REQUIRED'
           when p_month < 1 or p_month > 12 or p_year < 1900 or p_year > extract(year from p_on)::integer
             or (p_year * 12 + p_month) > (extract(year from p_on)::integer * 12 + extract(month from p_on)::integer)
             then 'INVALID_BIRTH_MONTH'
           when public.platform_age_years(p_year, p_month, p_on) < 12 then 'UNDER_MINIMUM_AGE'
           else null
         end
$fn$;

-- Cadastro de 12–16 anos (exige vínculo com responsável): fechado até o fluxo parental existir. Abrir exige nova
-- migration revisada. 17 anos não exige vínculo e cadastra com as proteções da faixa.
create function public.platform_minor_signup_open()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select false
$fn$;

-- ---------------------------------------------------------------- tabelas

create table public.platform_legal_document (
  purpose        text        not null,
  version        text        not null,
  status         text        not null default 'DRAFT',
  content_sha256 text        null,
  published_at   timestamptz null,
  retired_at     timestamptz null,
  created_at     timestamptz not null default now(),
  constraint pk_platform_legal_document primary key (purpose, version),
  constraint chk_platform_legal_document_purpose check (purpose in ('GENERAL_TERMS', 'PRIVACY_POLICY')),
  constraint chk_platform_legal_document_version check (version ~ '^[A-Za-z0-9._-]{1,32}$'),
  constraint chk_platform_legal_document_status check (
    status in ('DRAFT', 'PUBLISHED', 'RETIRED')
    and (status = 'DRAFT') = (published_at is null)
    and (status = 'RETIRED') = (retired_at is not null)
  ),
  constraint chk_platform_legal_document_sha check (content_sha256 is null or content_sha256 ~ '^[0-9a-f]{64}$')
);

create unique index uq_platform_legal_document_published
  on public.platform_legal_document (purpose) where status = 'PUBLISHED';

create table public.platform_legal_acceptance (
  user_id     uuid        not null,
  purpose     text        not null,
  version     text        not null,
  accepted_at timestamptz not null default now(),
  constraint pk_platform_legal_acceptance primary key (user_id, purpose),
  constraint fk_platform_legal_acceptance_user foreign key (user_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_platform_legal_acceptance_document foreign key (purpose, version)
    references public.platform_legal_document (purpose, version) on update restrict on delete restrict
);

create table public.platform_legal_event (
  id          bigint      generated always as identity,
  user_id     uuid        not null,
  purpose     text        not null,
  version     text        not null,
  action      text        not null,
  source      text        not null,
  recorded_at timestamptz not null default now(),
  constraint pk_platform_legal_event primary key (id),
  constraint fk_platform_legal_event_user foreign key (user_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint chk_platform_legal_event_purpose check (purpose in ('GENERAL_TERMS', 'PRIVACY_POLICY')),
  constraint chk_platform_legal_event_action check (action in ('ACCEPTED')),
  constraint chk_platform_legal_event_source check (source in ('SIGNUP', 'USER'))
);

create index ix_platform_legal_event_user on public.platform_legal_event (user_id, recorded_at);

create table public.user_age_profile (
  user_id     uuid        not null,
  birth_year  smallint    not null,
  birth_month smallint    not null,
  source      text        not null,
  declared_at timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint pk_user_age_profile primary key (user_id),
  constraint fk_user_age_profile_user foreign key (user_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint chk_user_age_profile_month check (birth_month between 1 and 12),
  constraint chk_user_age_profile_year check (birth_year between 1900 and 2100),
  constraint chk_user_age_profile_source check (source in ('SIGNUP', 'USER', 'SUPPORT'))
);

create table public.user_age_event (
  id          bigint      generated always as identity,
  user_id     uuid        not null,
  birth_year  smallint    not null,
  birth_month smallint    not null,
  action      text        not null,
  source      text        not null,
  actor_id    uuid        null,
  reason      text        null,
  recorded_at timestamptz not null default now(),
  constraint pk_user_age_event primary key (id),
  constraint fk_user_age_event_user foreign key (user_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_user_age_event_actor foreign key (actor_id)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_user_age_event_action check (action in ('DECLARED', 'CORRECTED')),
  constraint chk_user_age_event_source check (source in ('SIGNUP', 'USER', 'SUPPORT')),
  constraint chk_user_age_event_reason check (
    (source = 'SUPPORT') = (reason is not null) and (reason is null or char_length(reason) between 10 and 500)
  )
);

create index ix_user_age_event_user on public.user_age_event (user_id, recorded_at);

alter table public.platform_legal_document enable row level security;
alter table public.platform_legal_acceptance enable row level security;
alter table public.platform_legal_event enable row level security;
alter table public.user_age_profile enable row level security;
alter table public.user_age_event enable row level security;

revoke all on table public.platform_legal_document from public;
revoke all on table public.platform_legal_document from anon;
revoke all on table public.platform_legal_document from authenticated;
revoke all on table public.platform_legal_acceptance from public;
revoke all on table public.platform_legal_acceptance from anon;
revoke all on table public.platform_legal_acceptance from authenticated;
revoke all on table public.platform_legal_event from public;
revoke all on table public.platform_legal_event from anon;
revoke all on table public.platform_legal_event from authenticated;
revoke all on table public.user_age_profile from public;
revoke all on table public.user_age_profile from anon;
revoke all on table public.user_age_profile from authenticated;
revoke all on table public.user_age_event from public;
revoke all on table public.user_age_event from anon;
revoke all on table public.user_age_event from authenticated;
revoke all on sequence public.platform_legal_event_id_seq from public;
revoke all on sequence public.platform_legal_event_id_seq from anon;
revoke all on sequence public.platform_legal_event_id_seq from authenticated;
revoke all on sequence public.user_age_event_id_seq from public;
revoke all on sequence public.user_age_event_id_seq from anon;
revoke all on sequence public.user_age_event_id_seq from authenticated;

-- ---------------------------------------------------------------- estado (interna)

create function public.platform_status_for(p_uid uuid)
returns jsonb
language plpgsql
stable
set search_path = ''
as $fn$
declare
  a         public.user_age_profile%rowtype;
  v_band    text := 'UNKNOWN';
  v_docs    jsonb;
  v_acc     jsonb;
  v_missing text[] := array[]::text[];
  v_purpose text;
  v_pub     text;
begin
  select * into a from public.user_age_profile p where p.user_id = p_uid;
  if found then
    v_band := public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date));
  else
    v_missing := v_missing || 'AGE_MISSING'::text;
  end if;
  if v_band = 'UNDER_12' then
    v_missing := v_missing || 'UNDER_MINIMUM_AGE'::text;
  elsif v_band = 'TEEN_12_16' then
    v_missing := v_missing || 'GUARDIAN_REQUIRED'::text;
  end if;

  v_docs := coalesce((select jsonb_object_agg(d.purpose, d.version)
                        from public.platform_legal_document d where d.status = 'PUBLISHED'), '{}'::jsonb);
  v_acc := coalesce((select jsonb_object_agg(c.purpose, jsonb_build_object(
                              'version', c.version,
                              'accepted_at', c.accepted_at,
                              'current', (v_docs ->> c.purpose) is not distinct from c.version))
                       from public.platform_legal_acceptance c where c.user_id = p_uid), '{}'::jsonb);
  foreach v_purpose in array array['GENERAL_TERMS', 'PRIVACY_POLICY'] loop
    v_pub := v_docs ->> v_purpose;
    if v_pub is null then
      v_missing := v_missing || (v_purpose || '_UNAVAILABLE')::text;
    elsif (v_acc -> v_purpose ->> 'version') is distinct from v_pub then
      v_missing := v_missing || (v_purpose || '_MISSING')::text;
    end if;
  end loop;

  return jsonb_build_object(
    'age', jsonb_build_object(
      'declared',    a.user_id is not null,
      'birth_year',  a.birth_year,
      'birth_month', a.birth_month,
      'band',        v_band,
      'source',      a.source),
    'documents',   v_docs,
    'acceptances', v_acc,
    'missing',     to_jsonb(v_missing),
    -- Restritivo por padrão: faixa desconhecida não libera recursos restritos a adultos.
    'capabilities', jsonb_build_object(
      'collection',     v_band in ('UNKNOWN', 'MINOR_17', 'ADULT'),
      'location',       v_band = 'ADULT',
      'public_sharing', v_band = 'ADULT',
      'network',        v_band = 'ADULT'),
    'minor_signup_open', public.platform_minor_signup_open()
  );
end
$fn$;

-- ---------------------------------------------------------------- funções do titular

create function public.get_published_platform_documents()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $fn$
  select coalesce((select jsonb_object_agg(d.purpose, d.version)
                     from public.platform_legal_document d where d.status = 'PUBLISHED'), '{}'::jsonb)
$fn$;

create function public.get_my_platform_status()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  return public.platform_status_for(v_uid);
end
$fn$;

create function public.declare_my_birth_month(p_year integer, p_month integer)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid   uuid := auth.uid();
  v_issue text;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  v_issue := public.platform_birth_issue(p_year, p_month, current_date);
  if v_issue is not null then
    raise exception '%', case when v_issue = 'BIRTH_MONTH_REQUIRED' then 'INVALID_BIRTH_MONTH' else v_issue end
      using errcode = '22023';
  end if;
  insert into public.user_age_profile as p (user_id, birth_year, birth_month, source)
  values (v_uid, p_year, p_month, 'USER')
  on conflict on constraint pk_user_age_profile do nothing;
  if not found then
    raise exception 'AGE_ALREADY_DECLARED' using errcode = '55000';
  end if;
  insert into public.user_age_event (user_id, birth_year, birth_month, action, source)
  values (v_uid, p_year, p_month, 'DECLARED', 'USER');
  return public.platform_status_for(v_uid);
end
$fn$;

create function public.accept_my_platform_documents(p_terms_version text, p_privacy_version text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid     uuid := auth.uid();
  v_terms   text;
  v_privacy text;
  v_n       integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  select d.version into v_terms from public.platform_legal_document d where d.purpose = 'GENERAL_TERMS' and d.status = 'PUBLISHED';
  select d.version into v_privacy from public.platform_legal_document d where d.purpose = 'PRIVACY_POLICY' and d.status = 'PUBLISHED';
  if v_terms is null or v_privacy is null then
    raise exception 'DOCUMENT_UNAVAILABLE' using errcode = '55000';
  end if;
  if p_terms_version is distinct from v_terms or p_privacy_version is distinct from v_privacy then
    raise exception 'DOCUMENT_VERSION_MISMATCH' using errcode = '22023';
  end if;

  insert into public.platform_legal_acceptance as c (user_id, purpose, version, accepted_at)
  values (v_uid, 'GENERAL_TERMS', v_terms, now())
  on conflict on constraint pk_platform_legal_acceptance do update
     set version = excluded.version, accepted_at = excluded.accepted_at
   where c.version is distinct from excluded.version;
  get diagnostics v_n = row_count;
  if v_n > 0 then
    insert into public.platform_legal_event (user_id, purpose, version, action, source)
    values (v_uid, 'GENERAL_TERMS', v_terms, 'ACCEPTED', 'USER');
  end if;

  insert into public.platform_legal_acceptance as c (user_id, purpose, version, accepted_at)
  values (v_uid, 'PRIVACY_POLICY', v_privacy, now())
  on conflict on constraint pk_platform_legal_acceptance do update
     set version = excluded.version, accepted_at = excluded.accepted_at
   where c.version is distinct from excluded.version;
  get diagnostics v_n = row_count;
  if v_n > 0 then
    insert into public.platform_legal_event (user_id, purpose, version, action, source)
    values (v_uid, 'PRIVACY_POLICY', v_privacy, 'ACCEPTED', 'USER');
  end if;

  return public.platform_status_for(v_uid);
end
$fn$;

-- Correção comprovada da faixa (contestação atendida pelo suporte). Só administradores; motivo obrigatório.
create function public.admin_correct_user_birth_month(p_user_id uuid, p_year integer, p_month integer, p_reason text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_actor  uuid := auth.uid();
  v_issue  text;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  if v_actor is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.is_admin() then
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;
  if not exists (select 1 from auth.users u where u.id = p_user_id) then
    raise exception 'USER_NOT_FOUND' using errcode = '22023';
  end if;
  v_issue := public.platform_birth_issue(p_year, p_month, current_date);
  -- Menor de 12 comprovado pode ser registrado (a conta passa a UNDER_MINIMUM_AGE); só a forma é recusada.
  if v_issue in ('BIRTH_MONTH_REQUIRED', 'INVALID_BIRTH_MONTH') then
    raise exception 'INVALID_BIRTH_MONTH' using errcode = '22023';
  end if;
  if v_reason is null or char_length(v_reason) not between 10 and 500 then
    raise exception 'INVALID_REASON' using errcode = '22023';
  end if;
  insert into public.user_age_profile as p (user_id, birth_year, birth_month, source)
  values (p_user_id, p_year, p_month, 'SUPPORT')
  on conflict on constraint pk_user_age_profile do update
     set birth_year = excluded.birth_year, birth_month = excluded.birth_month,
         source = 'SUPPORT', updated_at = now();
  insert into public.user_age_event (user_id, birth_year, birth_month, action, source, actor_id, reason)
  values (p_user_id, p_year, p_month, 'CORRECTED', 'SUPPORT', v_actor, v_reason);
  return jsonb_build_object('band', public.platform_age_band(public.platform_age_years(p_year, p_month, current_date)));
end
$fn$;

-- ---------------------------------------------------------------- cadastro (gatilho em auth.users)

-- raw_user_meta_data é dado não confiável: revalidado aqui. Qualquer recusa cancela o cadastro inteiro
-- (mesma conduta de handle_new_user, 1020). Nenhum dado é gravado para cadastros recusados.
create function public.platform_record_signup()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_meta    jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_year    integer;
  v_month   integer;
  v_issue   text;
  v_band    text;
  v_purpose text;
  v_pub     text;
  v_key     text;
begin
  if coalesce(v_meta ->> 'birth_year', '') ~ '^[0-9]{4}$' then
    v_year := (v_meta ->> 'birth_year')::integer;
  end if;
  if coalesce(v_meta ->> 'birth_month', '') ~ '^[0-9]{1,2}$' then
    v_month := (v_meta ->> 'birth_month')::integer;
  end if;
  v_issue := public.platform_birth_issue(v_year, v_month, current_date);
  if v_issue is not null then
    raise exception '%', v_issue using errcode = '22023';
  end if;
  v_band := public.platform_age_band(public.platform_age_years(v_year, v_month, current_date));
  if v_band = 'TEEN_12_16' and not public.platform_minor_signup_open() then
    raise exception 'MINOR_SIGNUP_CLOSED' using errcode = '22023';
  end if;

  insert into public.user_age_profile (user_id, birth_year, birth_month, source)
  values (new.id, v_year, v_month, 'SIGNUP');
  insert into public.user_age_event (user_id, birth_year, birth_month, action, source)
  values (new.id, v_year, v_month, 'DECLARED', 'SIGNUP');

  -- Documentos publicados exigem o aceite da versão vigente no próprio cadastro.
  foreach v_purpose in array array['GENERAL_TERMS', 'PRIVACY_POLICY'] loop
    select d.version into v_pub from public.platform_legal_document d where d.purpose = v_purpose and d.status = 'PUBLISHED';
    if v_pub is not null then
      v_key := case v_purpose when 'GENERAL_TERMS' then 'terms_version' else 'privacy_version' end;
      if (v_meta ->> v_key) is distinct from v_pub then
        raise exception 'LEGAL_ACCEPTANCE_REQUIRED' using errcode = '22023';
      end if;
      insert into public.platform_legal_acceptance (user_id, purpose, version) values (new.id, v_purpose, v_pub);
      insert into public.platform_legal_event (user_id, purpose, version, action, source)
      values (new.id, v_purpose, v_pub, 'ACCEPTED', 'SIGNUP');
    end if;
  end loop;

  return new;
end
$fn$;

create trigger on_auth_user_created_platform
  after insert on auth.users
  for each row execute function public.platform_record_signup();

-- ---------------------------------------------------------------- privilégios

revoke all on function public.platform_age_years(integer, integer, date) from public;
revoke all on function public.platform_age_years(integer, integer, date) from anon;
revoke all on function public.platform_age_years(integer, integer, date) from authenticated;
revoke all on function public.platform_age_band(integer) from public;
revoke all on function public.platform_age_band(integer) from anon;
revoke all on function public.platform_age_band(integer) from authenticated;
revoke all on function public.platform_birth_issue(integer, integer, date) from public;
revoke all on function public.platform_birth_issue(integer, integer, date) from anon;
revoke all on function public.platform_birth_issue(integer, integer, date) from authenticated;
revoke all on function public.platform_minor_signup_open() from public;
revoke all on function public.platform_minor_signup_open() from anon;
revoke all on function public.platform_minor_signup_open() from authenticated;
revoke all on function public.platform_status_for(uuid) from public;
revoke all on function public.platform_status_for(uuid) from anon;
revoke all on function public.platform_status_for(uuid) from authenticated;
revoke all on function public.platform_record_signup() from public;
revoke all on function public.platform_record_signup() from anon;
revoke all on function public.platform_record_signup() from authenticated;
revoke all on function public.get_published_platform_documents() from public;
grant execute on function public.get_published_platform_documents() to anon;
grant execute on function public.get_published_platform_documents() to authenticated;
revoke all on function public.get_my_platform_status() from public;
revoke all on function public.get_my_platform_status() from anon;
grant execute on function public.get_my_platform_status() to authenticated;
revoke all on function public.declare_my_birth_month(integer, integer) from public;
revoke all on function public.declare_my_birth_month(integer, integer) from anon;
grant execute on function public.declare_my_birth_month(integer, integer) to authenticated;
revoke all on function public.accept_my_platform_documents(text, text) from public;
revoke all on function public.accept_my_platform_documents(text, text) from anon;
grant execute on function public.accept_my_platform_documents(text, text) to authenticated;
revoke all on function public.admin_correct_user_birth_month(uuid, integer, integer, text) from public;
revoke all on function public.admin_correct_user_birth_month(uuid, integer, integer, text) from anon;
grant execute on function public.admin_correct_user_birth_month(uuid, integer, integer, text) to authenticated;

-- ---------------------------------------------------------------- postcheck interno

do $chk$
begin
  if (select count(*) from pg_catalog.pg_class c
       where c.oid in ('public.platform_legal_document'::regclass, 'public.platform_legal_acceptance'::regclass, 'public.platform_legal_event'::regclass, 'public.user_age_profile'::regclass, 'public.user_age_event'::regclass)
         and c.relrowsecurity) <> 5 then
    raise exception '5413: RLS ausente';
  end if;
  if exists (select 1 from pg_catalog.pg_policies p where p.schemaname = 'public' and p.tablename in ('platform_legal_document', 'platform_legal_acceptance', 'platform_legal_event', 'user_age_profile', 'user_age_event')) then
    raise exception '5413: política inesperada';
  end if;
  if (select count(*) from pg_catalog.pg_proc p
       where p.oid in (to_regprocedure('public.get_published_platform_documents()'), to_regprocedure('public.get_my_platform_status()'), to_regprocedure('public.declare_my_birth_month(integer, integer)'), to_regprocedure('public.accept_my_platform_documents(text, text)'), to_regprocedure('public.admin_correct_user_birth_month(uuid, integer, integer, text)'), to_regprocedure('public.platform_record_signup()'))
         and p.prosecdef and p.proconfig = array['search_path=""']) <> 6 then
    raise exception '5413: função privilegiada sem SECURITY DEFINER/search_path';
  end if;
  if exists (select 1 from pg_catalog.pg_proc p
              where p.oid in (to_regprocedure('public.platform_age_years(integer, integer, date)'), to_regprocedure('public.platform_age_band(integer)'), to_regprocedure('public.platform_birth_issue(integer, integer, date)'), to_regprocedure('public.platform_minor_signup_open()'), to_regprocedure('public.platform_status_for(uuid)'))
                and (p.prosecdef or p.proconfig is distinct from array['search_path=""'])) then
    raise exception '5413: função interna com privilégio elevado ou search_path aberto';
  end if;
  if exists (select 1 from public.platform_legal_document) or exists (select 1 from public.platform_legal_acceptance)
     or exists (select 1 from public.user_age_profile) then
    raise exception '5413: dado inesperado após a criação';
  end if;
  if public.platform_minor_signup_open() then
    raise exception '5413: cadastro de menores aberto';
  end if;
  if public.platform_age_years(2010, 3, date '2022-03-31') <> 11 or public.platform_age_years(2010, 3, date '2022-04-01') <> 12 then
    raise exception '5413: regra do aniversário divergente';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
