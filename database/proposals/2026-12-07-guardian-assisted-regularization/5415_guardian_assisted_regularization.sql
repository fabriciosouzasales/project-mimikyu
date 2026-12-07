/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5415 - Regularização assistida de contas existentes de menores (vínculo do responsável)
Versão......: 1.0 (2026-12-07, rodada A — PROPOSTA, NÃO EXECUTADA). Gerada por build_5415.py (não editar).
Contrato....: CI-01 §18 (decisões do proprietário: preservar e regularizar as contas existentes de menores,
              condicionado à revisão jurídica; cadastro novo de menores de 17 fechado; convites indisponíveis
              para menores de 12; colecionismo privado preservado; Rede 18+, CEP e coleção pública como na 5414).
Escopo......: (1) platform_guardian_consent + platform_guardian_active/platform_invites_allowed (internas);
              (2) platform_guardian_regularization_open() = false — nenhum registro real antes da revisão
              jurídica; (3) funções do suporte: consultar, registrar e revogar vínculo (só administradores);
              (4) platform_status_for (5413): vínculo ativo dispensa GUARDIAN_REQUIRED / UNDER_MINIMUM_AGE e
              libera o colecionismo privado; capacidades restritas inalteradas; (5) invite_collection_member e
              respond_collection_invite: corpo canônico + guarda de convites para menores de 12.
Fora........: cadastro de novos usuários (inalterado), painel de responsáveis, supervisão, automações.
================================================================
*/
begin;

set local lock_timeout = '5s';

-- Regularização assistida: fechada até a revisão jurídica (confirmação por e-mail, comprovação do responsável,
-- retenção e ajustes dos documentos). Abrir exige nova migration revisada. Revogar continua sempre possível.
create function public.platform_guardian_regularization_open()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select false
$fn$;

-- Vínculo/consentimento do responsável legal, registrado pelo suporte a partir de confirmação escrita
-- (procedimento assistido). Só o necessário: identificação do responsável, relação, versão do termo, data da
-- confirmação e referência do pedido. Nenhum documento é guardado. Histórico preservado: revogar não apaga.
create table public.platform_guardian_consent (
  id                bigint      generated always as identity,
  minor_user_id     uuid        not null,
  guardian_name     text        not null,
  guardian_email    text        not null,
  relationship      text        not null,
  scope             text        not null,
  document_version  text        not null,
  method            text        not null default 'ASSISTED_EMAIL',
  confirmed_on      date        not null,
  request_reference text        not null,
  recorded_by       uuid        null,
  recorded_at       timestamptz not null default now(),
  revoked_at        timestamptz null,
  revoked_by        uuid        null,
  revoke_reason     text        null,
  constraint pk_platform_guardian_consent primary key (id),
  constraint fk_platform_guardian_consent_minor foreign key (minor_user_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_platform_guardian_consent_recorded_by foreign key (recorded_by)
    references auth.users (id) on update restrict on delete set null,
  constraint fk_platform_guardian_consent_revoked_by foreign key (revoked_by)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_platform_guardian_consent_name check (char_length(guardian_name) between 2 and 120 and guardian_name = btrim(guardian_name)),
  constraint chk_platform_guardian_consent_email check (char_length(guardian_email) <= 254 and guardian_email = lower(btrim(guardian_email)) and guardian_email ~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$'),
  constraint chk_platform_guardian_consent_relationship check (relationship in ('MOTHER', 'FATHER', 'LEGAL_GUARDIAN')),
  constraint chk_platform_guardian_consent_scope check (scope in ('CHILD_CONSENT', 'TEEN_LINK')),
  constraint chk_platform_guardian_consent_version check (document_version ~ '^[A-Za-z0-9._-]{1,32}$'),
  constraint chk_platform_guardian_consent_method check (method in ('ASSISTED_EMAIL')),
  constraint chk_platform_guardian_consent_reference check (char_length(request_reference) between 3 and 200),
  constraint chk_platform_guardian_consent_revoked check (
    (revoked_at is null) = (revoke_reason is null)
    and (revoke_reason is null or char_length(revoke_reason) between 10 and 500)
  )
);

create unique index uq_platform_guardian_consent_active
  on public.platform_guardian_consent (minor_user_id) where revoked_at is null;

alter table public.platform_guardian_consent enable row level security;

revoke all on table public.platform_guardian_consent from public;
revoke all on table public.platform_guardian_consent from anon;
revoke all on table public.platform_guardian_consent from authenticated;
revoke all on sequence public.platform_guardian_consent_id_seq from public;
revoke all on sequence public.platform_guardian_consent_id_seq from anon;
revoke all on sequence public.platform_guardian_consent_id_seq from authenticated;

create function public.platform_guardian_active(p_uid uuid)
returns boolean
language sql
stable
set search_path = ''
as $fn$
  select exists (select 1 from public.platform_guardian_consent g where g.minor_user_id = p_uid and g.revoked_at is null)
$fn$;

-- Convites de colaboração indisponíveis para menores de 12 anos (com ou sem consentimento do responsável).
create function public.platform_invites_allowed(p_uid uuid)
returns boolean
language sql
stable
set search_path = ''
as $fn$
  select coalesce((select public.platform_age_band(public.platform_age_years(p.birth_year, p.birth_month, current_date))
                     from public.user_age_profile p where p.user_id = p_uid), 'UNKNOWN') <> 'UNDER_12'
$fn$;

-- public.platform_status_for(uuid): corpo canônico executado + trechos 5415.
create or replace function public.platform_status_for(p_uid uuid)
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
  v_guardian boolean := false;
begin
  select * into a from public.user_age_profile p where p.user_id = p_uid;
  if found then
    v_band := public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date));
  else
    v_missing := v_missing || 'AGE_MISSING'::text;
  end if;
  -- 5415: vínculo/consentimento do responsável registrado pelo suporte (regularização assistida).
  v_guardian := public.platform_guardian_active(p_uid);
  if v_band = 'UNDER_12' and not v_guardian then
    v_missing := v_missing || 'UNDER_MINIMUM_AGE'::text;
  elsif v_band = 'TEEN_12_16' and not v_guardian then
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
      'collection',     v_band in ('UNKNOWN', 'MINOR_17', 'ADULT') or v_guardian,
      'location',       v_band = 'ADULT',
      'public_sharing', v_band = 'ADULT',
      'network',        v_band = 'ADULT',
      'invites',        v_band <> 'UNDER_12'),
    'guardian_linked', v_guardian,
    'minor_signup_open', public.platform_minor_signup_open()
  );
end
$fn$;

-- public.invite_collection_member(uuid, text, text): corpo canônico executado + trechos 5415.
create or replace FUNCTION public.invite_collection_member(
    p_collection_id UUID,
    p_username TEXT,
    p_role TEXT DEFAULT 'VIEWER'
)
RETURNS JSONB
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_user        UUID := auth.uid();
    v_lifecycle   TEXT;
    v_username    TEXT := lower(btrim(coalesce(p_username, '')));
    v_role        TEXT := upper(btrim(coalesce(p_role, 'VIEWER')));
    v_target      UUID;
    v_display     TEXT;
    v_existing    public.collection_membership%ROWTYPE;
    v_count       INTEGER;
    v_id          UUID;
BEGIN
    IF v_user IS NULL THEN
        RAISE EXCEPTION 'NOT_AUTHENTICATED' USING ERRCODE = '28000';
    END IF;

    IF left(v_username, 1) = '@' THEN
        v_username := substr(v_username, 2);
    END IF;
    IF v_username !~ '^[a-z0-9_]{3,20}$' THEN
        RAISE EXCEPTION 'INVALID_USERNAME' USING ERRCODE = '22023';
    END IF;
    IF v_role NOT IN ('VIEWER', 'EDITOR') THEN
        RAISE EXCEPTION 'INVALID_ROLE' USING ERRCODE = '22023';
    END IF;
    IF v_role = 'EDITOR' THEN PERFORM public.v1_13_assert_capability(); END IF;  -- G1 (D-E1)

    SELECT c.lifecycle_status INTO v_lifecycle
    FROM public.collection c
    WHERE c.id = p_collection_id
      AND c.owner_user_id = v_user
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'COLLECTION_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;
    IF v_lifecycle <> 'ACTIVE' THEN
        RAISE EXCEPTION 'COLLECTION_ARCHIVED' USING ERRCODE = '55000';
    END IF;

    SELECT up.id, up.display_name INTO v_target, v_display
    FROM public.user_profile up
    WHERE up.username = v_username;

    IF v_target IS NULL THEN
        RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;
    IF v_target = v_user THEN
        RAISE EXCEPTION 'CANNOT_INVITE_SELF' USING ERRCODE = '22023';
    END IF;
    -- 5415: convites indisponíveis para menores de 12 anos (quem convida ou é convidado). O convidado
    -- menor de 12 é tratado como inexistente, para não revelar a idade de ninguém.
    IF NOT public.platform_invites_allowed(v_user) THEN
        RAISE EXCEPTION 'INVITES_UNAVAILABLE' USING ERRCODE = '42501';
    END IF;
    IF NOT public.platform_invites_allowed(v_target) THEN
        RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    SELECT * INTO v_existing
    FROM public.collection_membership m
    WHERE m.collection_id = p_collection_id
      AND m.user_id = v_target
    FOR UPDATE;

    IF FOUND THEN
        IF v_existing.status = 'ACTIVE' THEN
            RAISE EXCEPTION 'ALREADY_MEMBER' USING ERRCODE = '23505';
        ELSIF v_existing.status = 'PENDING' THEN
            IF v_existing.role IS DISTINCT FROM v_role THEN
                RAISE EXCEPTION 'INVITE_PENDING_ROLE_IMMUTABLE' USING ERRCODE = '55000',
                    HINT = 'Cancele o convite pendente e convide novamente com o outro papel.';
            END IF;
            RETURN jsonb_build_object(
                'outcome', 'ALREADY_PENDING',
                'membership_id', v_existing.id,
                'username', v_username,
                'display_name', v_display,
                'status', 'PENDING',
                'role', v_existing.role
            );
        END IF;
    END IF;

    SELECT count(*) INTO v_count
    FROM public.collection_membership m
    WHERE m.collection_id = p_collection_id
      AND m.status IN ('PENDING', 'ACTIVE');
    IF v_count >= 50 THEN
        RAISE EXCEPTION 'MEMBER_LIMIT' USING ERRCODE = '54000';
    END IF;

    IF v_existing.id IS NOT NULL THEN
        IF v_existing.role IS NOT DISTINCT FROM v_role THEN
            -- DECLINED → PENDING, mesmo papel: mesma linha (V1-12).
            UPDATE public.collection_membership m
            SET status = 'PENDING',
                responded_at = NULL,
                invited_by = v_user,
                invited_at = now()
            WHERE m.id = v_existing.id
              AND m.status = 'DECLINED'
            RETURNING m.id INTO v_id;
        ELSE
            -- DECLINED → convite NOVO com outro papel: id novo, o antigo deixa de existir.
            DELETE FROM public.collection_membership m
            WHERE m.id = v_existing.id
              AND m.status = 'DECLINED';
            INSERT INTO public.collection_membership (collection_id, user_id, role, status, invited_by)
            VALUES (p_collection_id, v_target, v_role, 'PENDING', v_user)
            RETURNING id INTO v_id;
        END IF;
        IF v_id IS NULL THEN
            RAISE EXCEPTION 'INVITE_STATE_CHANGED' USING ERRCODE = '40001';
        END IF;
        RETURN jsonb_build_object(
            'outcome', 'REINVITED',
            'membership_id', v_id,
            'username', v_username,
            'display_name', v_display,
            'status', 'PENDING',
            'role', v_role
        );
    END IF;

    INSERT INTO public.collection_membership (collection_id, user_id, role, status, invited_by)
    VALUES (p_collection_id, v_target, v_role, 'PENDING', v_user)
    ON CONFLICT (collection_id, user_id) DO NOTHING
    RETURNING id INTO v_id;

    IF v_id IS NULL THEN
        -- Corrida residual (a trava da coleção já serializa convites): só
        -- devolve ALREADY_PENDING se o que ficou gravado for exatamente o pedido.
        SELECT * INTO v_existing FROM public.collection_membership m
        WHERE m.collection_id = p_collection_id AND m.user_id = v_target;
        IF v_existing.status = 'PENDING' AND v_existing.role = v_role THEN
            RETURN jsonb_build_object('outcome', 'ALREADY_PENDING', 'membership_id', v_existing.id,
                'username', v_username, 'display_name', v_display, 'status', 'PENDING', 'role', v_role);
        END IF;
        RAISE EXCEPTION 'INVITE_STATE_CHANGED' USING ERRCODE = '40001';
    END IF;

    RETURN jsonb_build_object(
        'outcome', 'INVITED',
        'membership_id', v_id,
        'username', v_username,
        'display_name', v_display,
        'status', 'PENDING',
        'role', v_role
    );
END;
$$;

-- public.respond_collection_invite(uuid, boolean): corpo canônico executado + trechos 5415.
CREATE OR REPLACE FUNCTION public.respond_collection_invite(
    p_membership_id UUID,
    p_accept BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_user    UUID := auth.uid();
    v_target  TEXT := CASE WHEN p_accept THEN 'ACTIVE' ELSE 'DECLINED' END;
    v_row     public.collection_membership%ROWTYPE;
BEGIN
    IF v_user IS NULL THEN
        RAISE EXCEPTION 'NOT_AUTHENTICATED' USING ERRCODE = '28000';
    END IF;
    IF p_accept IS NULL THEN
        RAISE EXCEPTION 'INVALID_RESPONSE' USING ERRCODE = '22023';
    END IF;
    -- 5415: menor de 12 anos não aceita convites (recusar continua livre).
    IF p_accept AND NOT public.platform_invites_allowed(v_user) THEN
        RAISE EXCEPTION 'INVITES_UNAVAILABLE' USING ERRCODE = '42501';
    END IF;

    UPDATE public.collection_membership m
    SET status = v_target,
        responded_at = now()
    WHERE m.id = p_membership_id
      AND m.user_id = v_user
      AND m.status = 'PENDING'
    RETURNING * INTO v_row;

    IF FOUND THEN
        RETURN jsonb_build_object('outcome', v_target, 'membership_id', v_row.id, 'collection_id', v_row.collection_id);
    END IF;

    SELECT * INTO v_row
    FROM public.collection_membership m
    WHERE m.id = p_membership_id
      AND m.user_id = v_user;

    IF FOUND AND v_row.status = v_target THEN
        RETURN jsonb_build_object('outcome', 'UNCHANGED', 'membership_id', v_row.id, 'collection_id', v_row.collection_id);
    END IF;

    RAISE EXCEPTION 'INVITE_NOT_FOUND' USING ERRCODE = 'P0002';
END;
$$;

-- Consulta do suporte: faixa etária e vínculo ativo de uma conta, por nome de usuário. Só administradores.
create function public.admin_get_user_guardian_status(p_username text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_uid   uuid;
  v_name  text;
  a       public.user_age_profile%rowtype;
  g       public.platform_guardian_consent%rowtype;
begin
  if auth.uid() is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.is_admin() then
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;
  select up.id, up.display_name into v_uid, v_name
    from public.user_profile up where up.username = lower(btrim(coalesce(p_username, '')));
  if v_uid is null then
    raise exception 'USER_NOT_FOUND' using errcode = '22023';
  end if;
  select * into a from public.user_age_profile p where p.user_id = v_uid;
  select * into g from public.platform_guardian_consent c where c.minor_user_id = v_uid and c.revoked_at is null;
  return jsonb_build_object(
    'user_id', v_uid,
    'username', lower(btrim(p_username)),
    'display_name', v_name,
    'age', jsonb_build_object(
      'declared', a.user_id is not null,
      'birth_year', a.birth_year,
      'birth_month', a.birth_month,
      'source', a.source,
      'band', public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date))),
    'guardian', case when g.id is null then null else jsonb_build_object(
      'guardian_name', g.guardian_name,
      'guardian_email', g.guardian_email,
      'relationship', g.relationship,
      'scope', g.scope,
      'document_version', g.document_version,
      'confirmed_on', g.confirmed_on,
      'request_reference', g.request_reference,
      'recorded_at', g.recorded_at) end,
    'history', (select count(*) from public.platform_guardian_consent c where c.minor_user_id = v_uid),
    'regularization_open', public.platform_guardian_regularization_open()
  );
end
$fn$;

-- Registro do vínculo/consentimento do responsável (regularização assistida). Só administradores, só com a
-- regularização aberta, só para conta com faixa registrada UNDER_12 (consentimento específico, LGPD art. 14 §1)
-- ou TEEN_12_16 (vínculo, Lei 15.211/2025 art. 24). O escopo vem da faixa, nunca do formulário.
create function public.admin_record_guardian_consent(
  p_minor_user_id     uuid,
  p_guardian_name     text,
  p_guardian_email    text,
  p_relationship      text,
  p_document_version  text,
  p_confirmed_on      date,
  p_request_reference text
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_actor uuid := auth.uid();
  v_band  text;
  v_email text := lower(btrim(coalesce(p_guardian_email, '')));
  v_name  text := btrim(coalesce(p_guardian_name, ''));
  v_ref   text := btrim(coalesce(p_request_reference, ''));
  v_minor_email text;
  v_id    bigint;
begin
  if v_actor is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.is_admin() then
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;
  if not public.platform_guardian_regularization_open() then
    raise exception 'REGULARIZATION_CLOSED' using errcode = '55000';
  end if;
  select lower(u.email) into v_minor_email from auth.users u where u.id = p_minor_user_id;
  if not found then
    raise exception 'USER_NOT_FOUND' using errcode = '22023';
  end if;
  select public.platform_age_band(public.platform_age_years(p.birth_year, p.birth_month, current_date)) into v_band
    from public.user_age_profile p where p.user_id = p_minor_user_id;
  if v_band is null then
    raise exception 'AGE_MISSING' using errcode = '55000';
  end if;
  if v_band not in ('UNDER_12', 'TEEN_12_16') then
    raise exception 'GUARDIAN_NOT_REQUIRED' using errcode = '22023';
  end if;
  if char_length(v_name) not between 2 and 120 then
    raise exception 'INVALID_GUARDIAN_NAME' using errcode = '22023';
  end if;
  if char_length(v_email) > 254 or v_email !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$' then
    raise exception 'INVALID_GUARDIAN_EMAIL' using errcode = '22023';
  end if;
  if v_email = v_minor_email then
    raise exception 'GUARDIAN_EMAIL_IS_ACCOUNT' using errcode = '22023';
  end if;
  if p_relationship is null or p_relationship not in ('MOTHER', 'FATHER', 'LEGAL_GUARDIAN') then
    raise exception 'INVALID_RELATIONSHIP' using errcode = '22023';
  end if;
  if p_document_version is null or p_document_version !~ '^[A-Za-z0-9._-]{1,32}$' then
    raise exception 'INVALID_DOCUMENT_VERSION' using errcode = '22023';
  end if;
  if p_confirmed_on is null or p_confirmed_on > current_date then
    raise exception 'INVALID_CONFIRMATION_DATE' using errcode = '22023';
  end if;
  if char_length(v_ref) not between 3 and 200 then
    raise exception 'INVALID_REQUEST_REFERENCE' using errcode = '22023';
  end if;
  if public.platform_guardian_active(p_minor_user_id) then
    raise exception 'GUARDIAN_ALREADY_ACTIVE' using errcode = '55000';
  end if;
  insert into public.platform_guardian_consent
    (minor_user_id, guardian_name, guardian_email, relationship, scope, document_version, confirmed_on, request_reference, recorded_by)
  values
    (p_minor_user_id, v_name, v_email, p_relationship,
     case when v_band = 'UNDER_12' then 'CHILD_CONSENT' else 'TEEN_LINK' end,
     p_document_version, p_confirmed_on, v_ref, v_actor)
  returning id into v_id;
  return jsonb_build_object('id', v_id, 'scope', case when v_band = 'UNDER_12' then 'CHILD_CONSENT' else 'TEEN_LINK' end);
end
$fn$;

-- Revogação (pedido do responsável ou do suporte). Sempre disponível; a conta volta ao bloqueio da faixa.
create function public.admin_revoke_guardian_consent(p_minor_user_id uuid, p_reason text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_actor  uuid := auth.uid();
  v_reason text := btrim(coalesce(p_reason, ''));
  v_id     bigint;
begin
  if v_actor is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.is_admin() then
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;
  if char_length(v_reason) not between 10 and 500 then
    raise exception 'INVALID_REASON' using errcode = '22023';
  end if;
  update public.platform_guardian_consent c
     set revoked_at = now(), revoked_by = v_actor, revoke_reason = v_reason
   where c.minor_user_id = p_minor_user_id and c.revoked_at is null
  returning c.id into v_id;
  if v_id is null then
    raise exception 'GUARDIAN_NOT_FOUND' using errcode = '22023';
  end if;
  return jsonb_build_object('id', v_id, 'revoked', true);
end
$fn$;

revoke all on function public.platform_guardian_regularization_open() from public;
revoke all on function public.platform_guardian_regularization_open() from anon;
revoke all on function public.platform_guardian_regularization_open() from authenticated;
revoke all on function public.platform_guardian_active(uuid) from public;
revoke all on function public.platform_guardian_active(uuid) from anon;
revoke all on function public.platform_guardian_active(uuid) from authenticated;
revoke all on function public.platform_invites_allowed(uuid) from public;
revoke all on function public.platform_invites_allowed(uuid) from anon;
revoke all on function public.platform_invites_allowed(uuid) from authenticated;
revoke all on function public.admin_get_user_guardian_status(text) from public;
revoke all on function public.admin_get_user_guardian_status(text) from anon;
grant execute on function public.admin_get_user_guardian_status(text) to authenticated;
revoke all on function public.admin_record_guardian_consent(uuid, text, text, text, text, date, text) from public;
revoke all on function public.admin_record_guardian_consent(uuid, text, text, text, text, date, text) from anon;
grant execute on function public.admin_record_guardian_consent(uuid, text, text, text, text, date, text) to authenticated;
revoke all on function public.admin_revoke_guardian_consent(uuid, text) from public;
revoke all on function public.admin_revoke_guardian_consent(uuid, text) from anon;
grant execute on function public.admin_revoke_guardian_consent(uuid, text) to authenticated;

do $chk$
begin
  if not (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.platform_guardian_consent'::regclass) then
    raise exception '5415: RLS ausente';
  end if;
  if exists (select 1 from pg_catalog.pg_policies p where p.schemaname = 'public' and p.tablename = 'platform_guardian_consent') then
    raise exception '5415: política inesperada';
  end if;
  if exists (select 1 from public.platform_guardian_consent) then
    raise exception '5415: dado inesperado após a criação';
  end if;
  if public.platform_guardian_regularization_open() then
    raise exception '5415: regularização aberta';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
