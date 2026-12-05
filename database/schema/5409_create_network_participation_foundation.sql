/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5409 - Fundação da Rede de Conexão Inteligente (participação, apelido, autorizações)
Versão......: 1.1 (2026-12-05, CI-01B-1-PREDEPLOY-CORRECTION-01: termo reservado por palavra, apelido
              reservado só por participação ativa/pausada; 1.0: CI-01B-1-FOUNDATION-IMPLEMENTATION-01)
Status......: PROPOSTA — NÃO EXECUTADA. Executar só pelo executor (CI01B1_MANIFEST.txt), com
              autorização expressa: PRE (gate) → 5409 → POST (gate). Depende de 5408 (CI-01A).
Autor.......: Fabrício Sales / Claude
Contrato....: docs/domain-modeling/connections/ci-01-collector-profile-contract.md §15 (D-03, D-06,
              D-07, D-13, D-14, D-16, D-17)
Objetivo....: representar a participação VOLUNTÁRIA na rede sem abrir descoberta. Ninguém entra
              automaticamente (a migration não cria nenhuma participação). Um registro de participação,
              mesmo ACTIVE, NÃO torna ninguém visível: não existe nenhuma função de leitura de terceiros
              e network_discovery_open() devolve false até CI-02, CI-03 e CI-04 homologados (mudar exige
              nova migration revisada).
Estados.....: persistidos PREPARING | ACTIVE | PAUSED | LEFT; derivados NOT_PARTICIPANT (sem registro) e
              REQUIRES_ATTENTION (ACTIVE/PAUSED com requisito faltando, recalculado a cada leitura).
Autorizações: uma por finalidade (TERMS_OF_USE, PRIVACY_POLICY, AGE_DECLARATION, WISHLIST_MATCHING,
              SHOW_NEIGHBORHOOD, SHOW_PHOTO), sempre na versão PUBLICADA vigente do texto
              (network_consent_document), com data; histórico append-only em network_consent_event.
              A migration NÃO publica nenhum texto (D-13: nenhum texto jurídico provisório): sem versão
              publicada, a ativação é impossível — a publicação é um passo próprio, revisado e autorizado.
Acesso......: quatro tabelas com RLS ligada, NENHUMA política e nenhum privilégio para anon/authenticated.
              Oito funções do titular (SECURITY DEFINER, search_path vazio, auth.uid() obrigatório, só a
              linha do próprio titular) para authenticated; dez funções internas sem EXECUTE para anon e
              authenticated. Elegibilidade recalculada no servidor em toda ativação/retomada.
Contrato....:
  get_my_network_status()                         → jsonb (estado, requisitos, autorizações, alcance)
  save_my_network_profile(p_nickname, p_reach)     → cria (PREPARING) ou atualiza apelido e alcance
  grant_my_network_consent(p_purpose, p_version)   → autoriza na versão publicada vigente (idempotente)
  revoke_my_network_consent(p_purpose)             → revoga (idempotente; não obriga sair da rede)
  activate_/pause_/resume_/leave_my_network_participation() → transições (idempotentes)
Erros.......: 28000 NOT_AUTHENTICATED; 22023 NICKNAME_LENGTH | NICKNAME_CHARACTERS | NICKNAME_NO_LETTER |
              NICKNAME_DIGITS | NICKNAME_RESERVED | NICKNAME_TAKEN | INVALID_REACH | INVALID_PURPOSE |
              DOCUMENT_VERSION_MISMATCH; 55000 NICKNAME_CHANGE_TOO_SOON | DOCUMENT_UNAVAILABLE |
              PARTICIPATION_NOT_STARTED | INVALID_TRANSITION | NOT_ELIGIBLE (DETAIL = requisitos, vírgula).
Apelido.....: D-17. NFC, espaços colapsados, 3–24 caracteres, letras (com acentos do português),
              dígitos, espaço, ponto, sublinhado e hífen, sem separador nas pontas nem repetido, ao menos
              uma letra, sem 6+ dígitos seguidos, sem termo reservado como apelido inteiro ou como palavra
              (a marca MMKYU em qualquer posição). Unicidade pela chave (sem acento, minúsculas, sem
              separadores, 0→o 1→i l→i 3→e 5→s) só entre participações ACTIVE/PAUSED: rascunho em
              PREPARING não reserva o apelido; conflito é avisado ao salvar e decidido na ativação. Troca livre
              em PREPARING; em ACTIVE/PAUSED, uma troca a cada 30 dias (mudar só maiúsculas/acentos que
              mantêm a chave não conta). Igual ao username é permitido (o CI-01B-3 avisa).
Alcance.....: D-03. NEIGHBORHOOD | CITY | REGION | STATE, padrão CITY. Bairro só vale com CEP CONFIRMED
              (CI-01B-2) e SHOW_NEIGHBORHOOD; senão o alcance efetivo é CITY. CEP não confirmado não
              bloqueia a ativação.
Saída.......: D-07/D-14. LEFT revoga todas as autorizações (histórico registrado), mantém apelido e
              alcance como rascunho privado (sem reservar o apelido) e NÃO toca na localização (5408),
              cartas, coleções, inventário ou Lista de desejos. Solicitações ainda não existem (CI-03).
================================================================
*/
begin;

set local lock_timeout = '5s';

-- ---------------------------------------------------------------- regras puras (internas, imutáveis)

create function public.network_nickname_normalize(p_value text)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select btrim(regexp_replace(normalize(coalesce(p_value, ''), NFC), '[[:space:]]+', ' ', 'g'))
$fn$;

create function public.network_nickname_key(p_value text)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select translate(
           translate(lower(translate(public.network_nickname_normalize(p_value),
                                     'ÀÁÂÃÄÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝàáâãäçèéêëìíîïñòóôõöùúûüýÿ',
                                     'AAAAACEEEEIIIINOOOOOUUUUYaaaaaceeeeiiiinooooouuuuyy')),
                     ' ._-', ''),
           '01l35', 'oiies')
$fn$;

create function public.network_nickname_issue(p_value text)
returns text
language plpgsql
immutable
set search_path = ''
as $fn$
declare
  v_n   text := public.network_nickname_normalize(p_value);
  v_key text;
begin
  if char_length(v_n) < 3 or char_length(v_n) > 24 then
    return 'NICKNAME_LENGTH';
  end if;
  if v_n !~ '^[A-Za-zÀÁÂÃÄÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝàáâãäçèéêëìíîïñòóôõöùúûüýÿ0-9]([A-Za-zÀÁÂÃÄÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝàáâãäçèéêëìíîïñòóôõöùúûüýÿ0-9 ._-]*[A-Za-zÀÁÂÃÄÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝàáâãäçèéêëìíîïñòóôõöùúûüýÿ0-9])?$' or v_n ~ '[ ._-]{2,}' then
    return 'NICKNAME_CHARACTERS';
  end if;
  if v_n !~ '[A-Za-zÀÁÂÃÄÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝàáâãäçèéêëìíîïñòóôõöùúûüýÿ]' then
    return 'NICKNAME_NO_LETTER';
  end if;
  if v_n ~ '[0-9]{6,}' then
    return 'NICKNAME_DIGITS';
  end if;
  v_key := public.network_nickname_key(v_n);
  if v_key = any (array['mmkyu', 'admin', 'administrador', 'moderador', 'moderacao', 'suporte', 'oficiai', 'staff', 'sistema']::text[])
     or position('mmkyu' in v_key) > 0
     or exists (select 1
                  from unnest(regexp_split_to_array(regexp_replace(v_n, '([a-z0-9àáâãäçèéêëìíîïñòóôõöùúûüýÿ])([A-ZÀÁÂÃÄÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝ])', '\1 \2', 'g'), '[ ._-]+')) t(w)
                 where public.network_nickname_key(t.w) = any (array['mmkyu', 'admin', 'administrador', 'moderador', 'moderacao', 'suporte', 'oficiai', 'staff', 'sistema']::text[])) then
    return 'NICKNAME_RESERVED';
  end if;
  return null;
end
$fn$;

create function public.network_missing_requirements(
  p_email_confirmed boolean,
  p_has_location    boolean,
  p_nickname        text,
  p_reach           text,
  p_published       text[],
  p_granted         text[]
)
returns text[]
language plpgsql
immutable
set search_path = ''
as $fn$
declare
  v text[] := '{}';
  p text;
begin
  if not coalesce(p_email_confirmed, false) then v := v || 'EMAIL_NOT_CONFIRMED'::text; end if;
  if not coalesce(p_has_location, false) then v := v || 'LOCATION_MISSING'::text; end if;
  if p_nickname is null or btrim(p_nickname) = '' then v := v || 'NICKNAME_MISSING'::text; end if;
  if p_reach is null then v := v || 'REACH_MISSING'::text; end if;
  foreach p in array array['TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION']::text[] loop
    if not (p = any (coalesce(p_published, '{}'))) then
      v := v || (p || '_UNAVAILABLE');
    elsif not (p = any (coalesce(p_granted, '{}'))) then
      v := v || (p || '_MISSING');
    end if;
  end loop;
  return v;
end
$fn$;

create function public.network_derived_status(p_persisted text, p_missing text[])
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case
           when p_persisted is null then 'NOT_PARTICIPANT'
           when p_persisted in ('ACTIVE', 'PAUSED') and cardinality(coalesce(p_missing, '{}')) > 0 then 'REQUIRES_ATTENTION'
           else p_persisted
         end
$fn$;

create function public.network_effective_reach(p_reach text, p_postal_status text, p_show_neighborhood boolean)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case
           when p_reach = 'NEIGHBORHOOD'
                and (p_postal_status is distinct from 'CONFIRMED' or not coalesce(p_show_neighborhood, false)) then 'CITY'
           else p_reach
         end
$fn$;

create function public.network_transition(p_current text, p_action text)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case
           when p_current is null then case when p_action = 'SAVE_PROFILE' then 'PREPARING' end
           when p_current = 'PREPARING' then case p_action when 'SAVE_PROFILE' then 'PREPARING'
                                                           when 'ACTIVATE' then 'ACTIVE'
                                                           when 'LEAVE' then 'LEFT' end
           when p_current = 'ACTIVE' then case p_action when 'PAUSE' then 'PAUSED'
                                                        when 'LEAVE' then 'LEFT'
                                                        when 'SAVE_PROFILE' then 'ACTIVE'
                                                        when 'ACTIVATE' then 'ACTIVE'
                                                        when 'RESUME' then 'ACTIVE' end
           when p_current = 'PAUSED' then case p_action when 'SAVE_PROFILE' then 'PAUSED'
                                                        when 'PAUSE' then 'PAUSED'
                                                        when 'RESUME' then 'ACTIVE'
                                                        when 'LEAVE' then 'LEFT' end
           when p_current = 'LEFT' then case p_action when 'SAVE_PROFILE' then 'PREPARING'
                                                      when 'LEAVE' then 'LEFT' end
         end
$fn$;

-- Trava de descoberta: enquanto false, nenhuma leitura de terceiros pode existir ou ser liberada.
-- Só muda por migration revisada, depois de CI-02, CI-03 e CI-04 homologados.
create function public.network_discovery_open()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select false
$fn$;

-- ---------------------------------------------------------------- tabelas

create table public.network_consent_document (
  purpose        text        not null,
  version        text        not null,
  status         text        not null default 'DRAFT',
  content_sha256 text        null,
  published_at   timestamptz null,
  retired_at     timestamptz null,
  created_at     timestamptz not null default now(),
  constraint pk_network_consent_document primary key (purpose, version),
  constraint chk_network_consent_document_purpose check (purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION', 'WISHLIST_MATCHING', 'SHOW_NEIGHBORHOOD', 'SHOW_PHOTO')),
  constraint chk_network_consent_document_version check (version ~ '^[A-Za-z0-9._-]{1,32}$'),
  constraint chk_network_consent_document_status check (
    status in ('DRAFT', 'PUBLISHED', 'RETIRED')
    and (status = 'DRAFT') = (published_at is null)
    and (status = 'RETIRED') = (retired_at is not null)
  ),
  constraint chk_network_consent_document_sha check (content_sha256 is null or content_sha256 ~ '^[0-9a-f]{64}$')
);

create unique index uq_network_consent_document_published
  on public.network_consent_document (purpose) where status = 'PUBLISHED';

create table public.network_participation (
  user_id             uuid        not null,
  status              text        not null default 'PREPARING',
  nickname            text        not null,
  nickname_key        text        not null,
  reach               text        not null default 'CITY',
  nickname_changed_at timestamptz null,
  activated_at        timestamptz null,
  paused_at           timestamptz null,
  left_at             timestamptz null,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  constraint pk_network_participation primary key (user_id),
  constraint fk_network_participation_user foreign key (user_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint chk_network_participation_status check (status in ('PREPARING', 'ACTIVE', 'PAUSED', 'LEFT')),
  constraint chk_network_participation_reach check (reach in ('NEIGHBORHOOD', 'CITY', 'REGION', 'STATE')),
  constraint chk_network_participation_nickname check (
    public.network_nickname_issue(nickname) is null
    and nickname = public.network_nickname_normalize(nickname)
    and nickname_key = public.network_nickname_key(nickname)
  ),
  constraint chk_network_participation_dates check (
    (status <> 'ACTIVE' or activated_at is not null)
    and (status <> 'PAUSED' or paused_at is not null)
    and (status <> 'LEFT' or left_at is not null)
  )
);

create unique index uq_network_participation_nickname_key
  on public.network_participation (nickname_key) where status in ('ACTIVE', 'PAUSED');

create table public.network_consent (
  user_id    uuid        not null,
  purpose    text        not null,
  version    text        not null,
  granted_at timestamptz not null default now(),
  constraint pk_network_consent primary key (user_id, purpose),
  constraint fk_network_consent_participation foreign key (user_id)
    references public.network_participation (user_id) on update restrict on delete cascade,
  constraint fk_network_consent_document foreign key (purpose, version)
    references public.network_consent_document (purpose, version) on update restrict on delete restrict
);

create table public.network_consent_event (
  id          bigint      generated always as identity,
  user_id     uuid        not null,
  purpose     text        not null,
  version     text        null,
  action      text        not null,
  reason      text        not null,
  recorded_at timestamptz not null default now(),
  constraint pk_network_consent_event primary key (id),
  constraint fk_network_consent_event_user foreign key (user_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint chk_network_consent_event_purpose check (purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION', 'WISHLIST_MATCHING', 'SHOW_NEIGHBORHOOD', 'SHOW_PHOTO')),
  constraint chk_network_consent_event_action check (action in ('GRANTED', 'REVOKED')),
  constraint chk_network_consent_event_reason check (reason in ('USER', 'LEAVE'))
);

create index ix_network_consent_event_user on public.network_consent_event (user_id, recorded_at);

alter table public.network_consent_document enable row level security;
alter table public.network_participation enable row level security;
alter table public.network_consent enable row level security;
alter table public.network_consent_event enable row level security;

revoke all on table public.network_consent_document from public;
revoke all on table public.network_consent_document from anon;
revoke all on table public.network_consent_document from authenticated;
revoke all on table public.network_participation from public;
revoke all on table public.network_participation from anon;
revoke all on table public.network_participation from authenticated;
revoke all on table public.network_consent from public;
revoke all on table public.network_consent from anon;
revoke all on table public.network_consent from authenticated;
revoke all on table public.network_consent_event from public;
revoke all on table public.network_consent_event from anon;
revoke all on table public.network_consent_event from authenticated;
revoke all on sequence public.network_consent_event_id_seq from public;
revoke all on sequence public.network_consent_event_id_seq from anon;
revoke all on sequence public.network_consent_event_id_seq from authenticated;

-- ---------------------------------------------------------------- leitura do estado (interna)

create function public.network_status_for(p_uid uuid)
returns jsonb
language plpgsql
stable
set search_path = ''
as $fn$
declare
  r           public.network_participation%rowtype;
  v_email     boolean;
  v_postal    text;
  v_has_loc   boolean;
  v_published text[];
  v_granted   text[];
  v_missing   text[];
begin
  select u.email_confirmed_at is not null into v_email from auth.users u where u.id = p_uid;
  select l.postal_code_status into v_postal from public.collector_location l where l.user_id = p_uid;
  v_has_loc := found;
  select * into r from public.network_participation p where p.user_id = p_uid;
  v_published := array(select d.purpose from public.network_consent_document d where d.status = 'PUBLISHED' order by d.purpose);
  v_granted := array(select c.purpose
                       from public.network_consent c
                       join public.network_consent_document d
                         on d.purpose = c.purpose and d.version = c.version and d.status = 'PUBLISHED'
                      where c.user_id = p_uid
                      order by c.purpose);
  v_missing := public.network_missing_requirements(coalesce(v_email, false), v_has_loc, r.nickname, r.reach, v_published, v_granted);
  return jsonb_build_object(
    'status',            public.network_derived_status(r.status, v_missing),
    'persisted_status',  r.status,
    'nickname',          r.nickname,
    'reach',             r.reach,
    'effective_reach',   case when r.reach is null then null
                              else public.network_effective_reach(r.reach, v_postal, 'SHOW_NEIGHBORHOOD' = any (v_granted)) end,
    'eligible',          cardinality(v_missing) = 0,
    'missing',           to_jsonb(v_missing),
    'documents',         coalesce((select jsonb_object_agg(d.purpose, d.version)
                                     from public.network_consent_document d where d.status = 'PUBLISHED'), '{}'::jsonb),
    'consents',          coalesce((select jsonb_object_agg(c.purpose, jsonb_build_object(
                                            'version', c.version,
                                            'granted_at', c.granted_at,
                                            'current', c.purpose = any (v_granted)))
                                     from public.network_consent c where c.user_id = p_uid), '{}'::jsonb),
    'email_confirmed',   coalesce(v_email, false),
    'has_location',      v_has_loc,
    'postal_code_status', v_postal,
    'nickname_change_available_at', case when r.status in ('ACTIVE', 'PAUSED') and r.nickname_changed_at is not null
                                         then r.nickname_changed_at + interval '30 days' end,
    'activated_at',      r.activated_at,
    'paused_at',         r.paused_at,
    'left_at',           r.left_at,
    'discovery_open',    public.network_discovery_open()
  );
end
$fn$;

-- ---------------------------------------------------------------- transições (interna)

create function public.network_apply(p_uid uuid, p_action text)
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

-- ---------------------------------------------------------------- funções do titular

create function public.get_my_network_status()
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
  return public.network_status_for(v_uid);
end
$fn$;

create function public.save_my_network_profile(p_nickname text, p_reach text)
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
  v_issue := public.network_nickname_issue(p_nickname);
  if v_issue is not null then
    raise exception '%', v_issue using errcode = '22023';
  end if;
  if p_reach is null or p_reach not in ('NEIGHBORHOOD', 'CITY', 'REGION', 'STATE') then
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

create function public.grant_my_network_consent(p_purpose text, p_version text)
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

create function public.revoke_my_network_consent(p_purpose text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_purpose is null or p_purpose not in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION', 'WISHLIST_MATCHING', 'SHOW_NEIGHBORHOOD', 'SHOW_PHOTO') then
    raise exception 'INVALID_PURPOSE' using errcode = '22023';
  end if;
  if exists (select 1 from public.network_consent c where c.user_id = v_uid and c.purpose = p_purpose) then
    with gone as (
      delete from public.network_consent c
       where c.user_id = v_uid and c.purpose = p_purpose
      returning c.purpose, c.version
    )
    insert into public.network_consent_event (user_id, purpose, version, action, reason)
    select v_uid, g.purpose, g.version, 'REVOKED', 'USER' from gone g;
  end if;
  return public.network_status_for(v_uid);
end
$fn$;

create function public.activate_my_network_participation()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  return public.network_apply(v_uid, 'ACTIVATE');
end
$fn$;

create function public.pause_my_network_participation()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  return public.network_apply(v_uid, 'PAUSE');
end
$fn$;

create function public.resume_my_network_participation()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  return public.network_apply(v_uid, 'RESUME');
end
$fn$;

create function public.leave_my_network_participation()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  return public.network_apply(v_uid, 'LEAVE');
end
$fn$;

-- ---------------------------------------------------------------- privilégios

revoke all on function public.network_nickname_normalize(text) from public;
revoke all on function public.network_nickname_normalize(text) from anon;
revoke all on function public.network_nickname_normalize(text) from authenticated;
revoke all on function public.network_nickname_key(text) from public;
revoke all on function public.network_nickname_key(text) from anon;
revoke all on function public.network_nickname_key(text) from authenticated;
revoke all on function public.network_nickname_issue(text) from public;
revoke all on function public.network_nickname_issue(text) from anon;
revoke all on function public.network_nickname_issue(text) from authenticated;
revoke all on function public.network_missing_requirements(boolean, boolean, text, text, text[], text[]) from public;
revoke all on function public.network_missing_requirements(boolean, boolean, text, text, text[], text[]) from anon;
revoke all on function public.network_missing_requirements(boolean, boolean, text, text, text[], text[]) from authenticated;
revoke all on function public.network_derived_status(text, text[]) from public;
revoke all on function public.network_derived_status(text, text[]) from anon;
revoke all on function public.network_derived_status(text, text[]) from authenticated;
revoke all on function public.network_effective_reach(text, text, boolean) from public;
revoke all on function public.network_effective_reach(text, text, boolean) from anon;
revoke all on function public.network_effective_reach(text, text, boolean) from authenticated;
revoke all on function public.network_transition(text, text) from public;
revoke all on function public.network_transition(text, text) from anon;
revoke all on function public.network_transition(text, text) from authenticated;
revoke all on function public.network_discovery_open() from public;
revoke all on function public.network_discovery_open() from anon;
revoke all on function public.network_discovery_open() from authenticated;
revoke all on function public.network_status_for(uuid) from public;
revoke all on function public.network_status_for(uuid) from anon;
revoke all on function public.network_status_for(uuid) from authenticated;
revoke all on function public.network_apply(uuid, text) from public;
revoke all on function public.network_apply(uuid, text) from anon;
revoke all on function public.network_apply(uuid, text) from authenticated;
revoke all on function public.get_my_network_status() from public;
revoke all on function public.get_my_network_status() from anon;
grant execute on function public.get_my_network_status() to authenticated;
revoke all on function public.save_my_network_profile(text, text) from public;
revoke all on function public.save_my_network_profile(text, text) from anon;
grant execute on function public.save_my_network_profile(text, text) to authenticated;
revoke all on function public.grant_my_network_consent(text, text) from public;
revoke all on function public.grant_my_network_consent(text, text) from anon;
grant execute on function public.grant_my_network_consent(text, text) to authenticated;
revoke all on function public.revoke_my_network_consent(text) from public;
revoke all on function public.revoke_my_network_consent(text) from anon;
grant execute on function public.revoke_my_network_consent(text) to authenticated;
revoke all on function public.activate_my_network_participation() from public;
revoke all on function public.activate_my_network_participation() from anon;
grant execute on function public.activate_my_network_participation() to authenticated;
revoke all on function public.pause_my_network_participation() from public;
revoke all on function public.pause_my_network_participation() from anon;
grant execute on function public.pause_my_network_participation() to authenticated;
revoke all on function public.resume_my_network_participation() from public;
revoke all on function public.resume_my_network_participation() from anon;
grant execute on function public.resume_my_network_participation() to authenticated;
revoke all on function public.leave_my_network_participation() from public;
revoke all on function public.leave_my_network_participation() from anon;
grant execute on function public.leave_my_network_participation() to authenticated;

-- ---------------------------------------------------------------- postcheck interno (V09)

do $chk$
begin
  if (select count(*) from pg_catalog.pg_class c
       where c.oid in ('public.network_consent_document'::regclass, 'public.network_participation'::regclass, 'public.network_consent'::regclass, 'public.network_consent_event'::regclass)
         and c.relrowsecurity) <> 4 then
    raise exception 'CI-01B-1 5409: RLS ausente';
  end if;
  if exists (select 1 from pg_catalog.pg_policies p where p.schemaname = 'public' and p.tablename in ('network_consent_document', 'network_participation', 'network_consent', 'network_consent_event')) then
    raise exception 'CI-01B-1 5409: política inesperada';
  end if;
  if (select count(*) from pg_catalog.pg_proc p
       where p.oid in (to_regprocedure('public.get_my_network_status()'), to_regprocedure('public.save_my_network_profile(text, text)'), to_regprocedure('public.grant_my_network_consent(text, text)'), to_regprocedure('public.revoke_my_network_consent(text)'), to_regprocedure('public.activate_my_network_participation()'), to_regprocedure('public.pause_my_network_participation()'), to_regprocedure('public.resume_my_network_participation()'), to_regprocedure('public.leave_my_network_participation()'))
         and p.prosecdef and p.proconfig = array['search_path=""']) <> 8 then
    raise exception 'CI-01B-1 5409: função do titular sem SECURITY DEFINER/search_path';
  end if;
  if exists (select 1 from pg_catalog.pg_proc p
              where p.oid in (to_regprocedure('public.network_nickname_normalize(text)'), to_regprocedure('public.network_nickname_key(text)'), to_regprocedure('public.network_nickname_issue(text)'), to_regprocedure('public.network_missing_requirements(boolean, boolean, text, text, text[], text[])'), to_regprocedure('public.network_derived_status(text, text[])'), to_regprocedure('public.network_effective_reach(text, text, boolean)'), to_regprocedure('public.network_transition(text, text)'), to_regprocedure('public.network_discovery_open()'), to_regprocedure('public.network_status_for(uuid)'), to_regprocedure('public.network_apply(uuid, text)'))
                and (p.prosecdef or p.proconfig is distinct from array['search_path=""'])) then
    raise exception 'CI-01B-1 5409: função interna com privilégio elevado ou search_path aberto';
  end if;
  if exists (select 1 from public.network_participation) or exists (select 1 from public.network_consent_document) then
    raise exception 'CI-01B-1 5409: dado inesperado após a criação';
  end if;
  if public.network_discovery_open() then
    raise exception 'CI-01B-1 5409: descoberta aberta';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
