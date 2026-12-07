/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5414 - Restrições etárias aplicadas no servidor (depende da 5413, mesmo manifesto)
Versão......: 1.1 (2026-12-07, rodada A — PROPOSTA, NÃO EXECUTADA; 1.1: sem bloqueio global da API).
              Gerada por build_5414.py (não editar).
Contrato....: CI-01 §18 (política etária: proteções pontuais por exposição — menores sem localização com
              CEP, coleção pública e Rede; colecionismo privado preservado para todas as faixas).
Escopo......: (1) platform_require_adult(uid): recusa AGE_RESTRICTED (42501) se a faixa não for ADULT.
              Chamada em set_my_collector_location, set_collection_visibility (só ao tornar PUBLIC),
              save_my_network_profile, grant_my_network_consent e network_apply (só na transição para
              ACTIVE: ativar/retomar). Cada função é recriada com o MESMO corpo canônico + a guarda.
              Remover localização, tornar PRIVATE, pausar e sair continuam livres. Nenhuma outra função,
              tabela ou configuração muda; não há bloqueio global da API.
================================================================
*/
begin;

set local lock_timeout = '5s';

-- Recusa recursos restritos a adultos (localização com CEP, coleção pública, Rede). Faixa desconhecida também
-- recusa: a conta declara mês e ano antes (tela "Antes de continuar"). Interna, sem EXECUTE para a API.
create function public.platform_require_adult(p_uid uuid)
returns void
language plpgsql
stable
set search_path = ''
as $fn$
declare
  v_band text;
begin
  select public.platform_age_band(public.platform_age_years(p.birth_year, p.birth_month, current_date)) into v_band
    from public.user_age_profile p where p.user_id = p_uid;
  if v_band is distinct from 'ADULT' then
    raise exception 'AGE_RESTRICTED' using errcode = '42501';
  end if;
end
$fn$;


-- public.set_my_collector_location(integer, integer, text, text): corpo canônico de 5408_create_collector_location.sql + guarda etária.
create or replace function public.set_my_collector_location(
  p_federative_unit_code integer,
  p_municipality_code    integer,
  p_neighborhood         text,
  p_postal_code          text
)
returns table (
  country_code            text,
  federative_unit_code    integer,
  federative_unit_acronym text,
  federative_unit_name    text,
  municipality_code       integer,
  municipality_name       text,
  neighborhood            text,
  postal_code             text,
  postal_code_status      text,
  updated_at              timestamptz
)
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_nb  text;
  v_cep text;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  perform public.platform_require_adult(v_uid);
  if p_federative_unit_code is null
     or not exists (select 1 from public.geo_br_federative_unit u where u.code = p_federative_unit_code) then
    raise exception 'INVALID_STATE' using errcode = '22023';
  end if;
  if p_municipality_code is null
     or not exists (select 1 from public.geo_br_municipality m where m.code = p_municipality_code) then
    raise exception 'INVALID_MUNICIPALITY' using errcode = '22023';
  end if;
  if not exists (select 1 from public.geo_br_municipality m
                  where m.code = p_municipality_code and m.federative_unit_code = p_federative_unit_code) then
    raise exception 'MUNICIPALITY_STATE_MISMATCH' using errcode = '22023';
  end if;

  v_nb := btrim(regexp_replace(coalesce(p_neighborhood, ''), '[[:space:]]+', ' ', 'g'));
  if char_length(v_nb) not between 2 and 80
     or v_nb !~ '[A-Za-zÀ-ÖØ-öø-ÿ]'
     or v_nb ~ '[[:cntrl:]<>{}\[\]\\@]' then
    raise exception 'INVALID_NEIGHBORHOOD' using errcode = '22023';
  end if;

  if coalesce(p_postal_code, '') !~ '^[[:space:]]*[0-9]{5}-?[0-9]{3}[[:space:]]*$' then
    raise exception 'INVALID_POSTAL_CODE' using errcode = '22023';
  end if;
  v_cep := regexp_replace(p_postal_code, '[^0-9]', '', 'g');
  if v_cep = '00000000' then
    raise exception 'INVALID_POSTAL_CODE' using errcode = '22023';
  end if;

  insert into public.collector_location as l
         (user_id, country_code, federative_unit_code, municipality_code, neighborhood, postal_code,
          postal_code_status, postal_code_confirmed_at)
  values (v_uid, 'BR', p_federative_unit_code::smallint, p_municipality_code, v_nb, v_cep, 'UNVERIFIED', null)
  on conflict on constraint pk_collector_location do update
     set federative_unit_code = excluded.federative_unit_code,
         municipality_code    = excluded.municipality_code,
         neighborhood         = excluded.neighborhood,
         postal_code          = excluded.postal_code,
         postal_code_status   = case when (l.postal_code, l.municipality_code) is distinct from (excluded.postal_code, excluded.municipality_code)
                                     then 'UNVERIFIED' else l.postal_code_status end,
         postal_code_confirmed_at = case when (l.postal_code, l.municipality_code) is distinct from (excluded.postal_code, excluded.municipality_code)
                                     then null else l.postal_code_confirmed_at end,
         updated_at           = now()
   where (l.federative_unit_code, l.municipality_code, l.neighborhood, l.postal_code)
         is distinct from
         (excluded.federative_unit_code, excluded.municipality_code, excluded.neighborhood, excluded.postal_code);

  return query
    select l.country_code, l.federative_unit_code::integer, u.acronym, u.name,
           l.municipality_code, m.name, l.neighborhood, l.postal_code, l.postal_code_status, l.updated_at
      from public.collector_location l
      join public.geo_br_municipality m on m.code = l.municipality_code
      join public.geo_br_federative_unit u on u.code = l.federative_unit_code
     where l.user_id = v_uid;
end
$fn$;

-- public.set_collection_visibility(uuid, text): corpo canônico de 5307_create_set_collection_visibility_function.sql + guarda etária.
CREATE OR REPLACE FUNCTION public.set_collection_visibility(
    p_collection_id UUID,
    p_visibility TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_user      UUID := auth.uid();
    v_target    TEXT := upper(btrim(coalesce(p_visibility, '')));
    v_current   TEXT;
    v_lifecycle TEXT;
BEGIN
    IF v_user IS NULL THEN
        RAISE EXCEPTION 'NOT_AUTHENTICATED' USING ERRCODE = '28000';
    END IF;
    IF v_target NOT IN ('PRIVATE', 'PUBLIC') THEN
        RAISE EXCEPTION 'INVALID_VISIBILITY' USING ERRCODE = '22023';
    END IF;
    IF v_target = 'PUBLIC' THEN
        PERFORM public.platform_require_adult(v_user);
    END IF;

    SELECT c.visibility, c.lifecycle_status INTO v_current, v_lifecycle
    FROM public.collection c
    WHERE c.id = p_collection_id
      AND c.owner_user_id = v_user
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'COLLECTION_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;
    IF v_current = v_target THEN
        RETURN jsonb_build_object('outcome', 'UNCHANGED', 'visibility', v_current);
    END IF;
    IF v_target = 'PUBLIC' AND v_lifecycle <> 'ACTIVE' THEN
        RAISE EXCEPTION 'COLLECTION_ARCHIVED' USING ERRCODE = '55000';
    END IF;

    UPDATE public.collection c
    SET visibility = v_target
    WHERE c.id = p_collection_id;

    RETURN jsonb_build_object('outcome', 'CHANGED', 'visibility', v_target);
END;
$$;

-- public.save_my_network_profile(text, text): corpo canônico de 5412_add_country_network_reach.sql + guarda etária.
create or replace function public.save_my_network_profile(p_nickname text, p_reach text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid   uuid := auth.uid();
  v_issue text;
  v_nick  text;
  v_key   text;
  r       public.network_participation%rowtype;
  v_con   text;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  perform public.platform_require_adult(v_uid);
  v_issue := public.network_nickname_issue(p_nickname);
  if v_issue is not null then
    raise exception '%', v_issue using errcode = '22023';
  end if;
  if p_reach is null or p_reach not in ('NEIGHBORHOOD', 'CITY', 'REGION', 'STATE', 'COUNTRY') then
    raise exception 'INVALID_REACH' using errcode = '22023';
  end if;
  v_nick := public.network_nickname_normalize(p_nickname);
  v_key := public.network_nickname_key(v_nick);

  -- Aviso antecipado: apelido já em uso por participação ativa ou pausada de outra pessoa. A garantia
  -- definitiva é o índice único (só ACTIVE/PAUSED), conferido de novo na ativação.
  if exists (select 1 from public.network_participation o
              where o.nickname_key = v_key and o.status in ('ACTIVE', 'PAUSED') and o.user_id <> v_uid) then
    raise exception 'NICKNAME_TAKEN' using errcode = '22023';
  end if;

  begin
    select * into r from public.network_participation p where p.user_id = v_uid for update;
    if not found then
      insert into public.network_participation (user_id, status, nickname, nickname_key, reach)
      values (v_uid, 'PREPARING', v_nick, v_key, p_reach);
    elsif r.status = 'LEFT' then
      update public.network_participation p
         set status = 'PREPARING', nickname = v_nick, nickname_key = v_key, reach = p_reach,
             nickname_changed_at = null, activated_at = null, paused_at = null, updated_at = now()
       where p.user_id = v_uid;
    else
      if v_key <> r.nickname_key and r.status in ('ACTIVE', 'PAUSED')
         and r.nickname_changed_at is not null and r.nickname_changed_at > now() - interval '30 days' then
        raise exception 'NICKNAME_CHANGE_TOO_SOON' using errcode = '55000';
      end if;
      update public.network_participation p
         set nickname = v_nick, nickname_key = v_key, reach = p_reach,
             nickname_changed_at = case when v_key <> r.nickname_key and r.status in ('ACTIVE', 'PAUSED')
                                        then now() else p.nickname_changed_at end,
             updated_at = now()
       where p.user_id = v_uid
         and (p.nickname, p.reach) is distinct from (v_nick, p_reach);
    end if;
  exception when unique_violation then
    get stacked diagnostics v_con = constraint_name;
    if v_con = 'uq_network_participation_nickname_key' then
      raise exception 'NICKNAME_TAKEN' using errcode = '22023';
    end if;
    raise;
  end;

  return public.network_status_for(v_uid);
end
$fn$;

-- public.grant_my_network_consent(text, text): corpo canônico de 5409_create_network_participation_foundation.sql + guarda etária.
create or replace function public.grant_my_network_consent(p_purpose text, p_version text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid    uuid := auth.uid();
  v_status text;
  v_cur    text;
  v_n      integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  perform public.platform_require_adult(v_uid);
  if p_purpose is null or p_purpose not in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION', 'WISHLIST_MATCHING', 'SHOW_NEIGHBORHOOD', 'SHOW_PHOTO') then
    raise exception 'INVALID_PURPOSE' using errcode = '22023';
  end if;
  select p.status into v_status from public.network_participation p where p.user_id = v_uid;
  if not found or v_status = 'LEFT' then
    raise exception 'PARTICIPATION_NOT_STARTED' using errcode = '55000';
  end if;
  select d.version into v_cur from public.network_consent_document d where d.purpose = p_purpose and d.status = 'PUBLISHED';
  if v_cur is null then
    raise exception 'DOCUMENT_UNAVAILABLE' using errcode = '55000';
  end if;
  if p_version is distinct from v_cur then
    raise exception 'DOCUMENT_VERSION_MISMATCH' using errcode = '22023';
  end if;

  perform 1 from public.network_participation p where p.user_id = v_uid and p.status <> 'LEFT' for update;
  if not found then
    raise exception 'PARTICIPATION_NOT_STARTED' using errcode = '55000';
  end if;
  insert into public.network_consent as c (user_id, purpose, version, granted_at)
  values (v_uid, p_purpose, v_cur, now())
  on conflict on constraint pk_network_consent do update
     set version = excluded.version, granted_at = excluded.granted_at
   where c.version is distinct from excluded.version;
  get diagnostics v_n = row_count;
  if v_n > 0 then
    insert into public.network_consent_event (user_id, purpose, version, action, reason)
    values (v_uid, p_purpose, v_cur, 'GRANTED', 'USER');
  end if;

  return public.network_status_for(v_uid);
end
$fn$;

-- public.network_apply(uuid, text): corpo canônico de 5409_create_network_participation_foundation.sql + guarda etária.
create or replace function public.network_apply(p_uid uuid, p_action text)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
declare
  v_current text;
  v_next    text;
  v_status  jsonb;
  v_con     text;
begin
  -- Leitura sem trava primeiro: titular sem registro recebe a resposta certa sem tentar escrever.
  select p.status into v_current from public.network_participation p where p.user_id = p_uid;
  if not found then
    if p_action = 'LEAVE' then
      return public.network_status_for(p_uid);
    end if;
    raise exception 'PARTICIPATION_NOT_STARTED' using errcode = '55000';
  end if;

  select p.status into v_current from public.network_participation p where p.user_id = p_uid for update;
  v_next := public.network_transition(v_current, p_action);
  if v_next is null then
    raise exception 'INVALID_TRANSITION' using errcode = '55000';
  end if;
  if v_next = v_current then
    return public.network_status_for(p_uid);
  end if;

  if v_next = 'ACTIVE' then
    perform public.platform_require_adult(p_uid);
    v_status := public.network_status_for(p_uid);
    if not (v_status ->> 'eligible')::boolean then
      raise exception 'NOT_ELIGIBLE' using errcode = '55000',
        detail = (select string_agg(x, ',') from jsonb_array_elements_text(v_status -> 'missing') t(x));
    end if;
    begin
      update public.network_participation p
         set status = 'ACTIVE', activated_at = coalesce(case when v_current = 'PREPARING' then now() end, p.activated_at, now()),
             paused_at = null, updated_at = now()
       where p.user_id = p_uid;
    exception when unique_violation then
      get stacked diagnostics v_con = constraint_name;
      if v_con = 'uq_network_participation_nickname_key' then
        raise exception 'NICKNAME_TAKEN' using errcode = '22023';
      end if;
      raise;
    end;
  elsif v_next = 'PAUSED' then
    update public.network_participation p
       set status = 'PAUSED', paused_at = now(), updated_at = now()
     where p.user_id = p_uid;
  elsif v_next = 'LEFT' then
    update public.network_participation p
       set status = 'LEFT', left_at = now(), paused_at = null, updated_at = now()
     where p.user_id = p_uid;
    with gone as (
      delete from public.network_consent c where c.user_id = p_uid returning c.purpose, c.version
    )
    insert into public.network_consent_event (user_id, purpose, version, action, reason)
    select p_uid, g.purpose, g.version, 'REVOKED', 'LEAVE' from gone g;
  end if;

  return public.network_status_for(p_uid);
end
$fn$;

revoke all on function public.platform_require_adult(uuid) from public;
revoke all on function public.platform_require_adult(uuid) from anon;
revoke all on function public.platform_require_adult(uuid) from authenticated;

notify pgrst, 'reload schema';

commit;
