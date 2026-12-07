/*
5415 — ROLLBACK (fora do manifesto; só com autorização expressa). Gerado por build_5415.py (não editar).
Restaura os corpos canônicos (5413 platform_status_for, 5369 protegida, 5304) e remove os objetos da 5415 —
SÓ se não houver nenhum vínculo registrado: com registros, PARA sem apagar nada (retenção pendente).
*/
begin;

set local lock_timeout = '5s';

do $rb$
begin
  if exists (select 1 from public.platform_guardian_consent) then
    raise exception 'ROLLBACK 5415: há vínculos registrados; nada foi removido. Decidir a retenção antes.';
  end if;
end
$rb$;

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

drop function public.admin_revoke_guardian_consent(uuid, text);
drop function public.admin_record_guardian_consent(uuid, text, text, text, text, date, text);
drop function public.admin_get_user_guardian_status(text);
drop function public.platform_invites_allowed(uuid);
drop function public.platform_guardian_active(uuid);
drop table public.platform_guardian_consent;
drop function public.platform_guardian_regularization_open();

notify pgrst, 'reload schema';

commit;
