"""CI-01B-1 — gerador determinístico do pacote da fundação da Rede de Conexão Inteligente.

Gera, a partir deste arquivo e de web/lib/network/network-vectors.json (mesmos vetores dos testes TS):
  5409_create_network_participation_foundation.sql   participação, apelido, autorizações versionadas, funções do titular
  CI01B1_PRE_readonly.sql / CI01B1_POST_readonly.sql gates (um SELECT cada)
  5903_validate_ci01b1_network_foundation.sql        validação em transação somente leitura (sentinela C1BOK)
  ROLLBACK_5409.sql
  CI01B1_MANIFEST.txt / CI01B1_VALIDATION_MANIFEST.txt
Executar a partir desta pasta: python build_ci01b1.py   (conferir: python static_check_ci01b1.py)
"""
import hashlib
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
REL = "database\\proposals\\2026-12-05-ci-01b-1-network-foundation\\"
VECTORS = os.path.join(REPO, "web", "lib", "network", "network-vectors.json")

# Mesmos valores de web/lib/network/network-core.ts (conferidos pelo static check).
ACCENTED = "ÀÁÂÃÄÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝàáâãäçèéêëìíîïñòóôõöùúûüýÿ"
ACCENT_PLAIN = "AAAAACEEEEIIIINOOOOOUUUUYaaaaaceeeeiiiinooooouuuuyy"
# Termos reservados (na forma da chave). Bloqueiam quando o apelido INTEIRO ou uma de suas PALAVRAS
# (separadas por espaço, ponto, sublinhado, hífen ou mudança minúscula→maiúscula) é o termo; a marca
# "mmkyu" bloqueia em qualquer posição. "Badminton" passa; "Admin Ash", "AdminAsh" e "Ad.min" não.
RESERVED_KEYS = ["mmkyu", "admin", "administrador", "moderador", "moderacao", "suporte", "oficiai", "staff", "sistema"]
BRAND_KEY = "mmkyu"
LOWER = "a-z0-9àáâãäçèéêëìíîïñòóôõöùúûüýÿ"
UPPER = "A-ZÀÁÂÃÄÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝ"
LETTER = "A-Za-z" + ACCENTED
PURPOSES = ["TERMS_OF_USE", "PRIVACY_POLICY", "AGE_DECLARATION", "WISHLIST_MATCHING", "SHOW_NEIGHBORHOOD", "SHOW_PHOTO"]
REQUIRED = PURPOSES[:3]
REACHES = ["NEIGHBORHOOD", "CITY", "REGION", "STATE"]

OWNER_FUNCS = [
    "public.get_my_network_status()",
    "public.save_my_network_profile(text, text)",
    "public.grant_my_network_consent(text, text)",
    "public.revoke_my_network_consent(text)",
    "public.activate_my_network_participation()",
    "public.pause_my_network_participation()",
    "public.resume_my_network_participation()",
    "public.leave_my_network_participation()",
]
INTERNAL_FUNCS = [
    "public.network_nickname_normalize(text)",
    "public.network_nickname_key(text)",
    "public.network_nickname_issue(text)",
    "public.network_missing_requirements(boolean, boolean, text, text, text[], text[])",
    "public.network_derived_status(text, text[])",
    "public.network_effective_reach(text, text, boolean)",
    "public.network_transition(text, text)",
    "public.network_discovery_open()",
    "public.network_status_for(uuid)",
    "public.network_apply(uuid, text)",
]
TABLES = ["network_consent_document", "network_participation", "network_consent", "network_consent_event"]


def q(s):
    return "'" + s.replace("'", "''") + "'"


def arr(xs):
    return "array[" + ", ".join(q(x) for x in xs) + "]::text[]" if xs else "'{}'::text[]"


def lit(v):
    return "null::text" if v is None else q(v)


def in_list(xs):
    return "(" + ", ".join(q(x) for x in xs) + ")"


HEADER = """/*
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
"""


def build_5409():
    L = LETTER
    reserved = "array[" + ", ".join(q(k) for k in RESERVED_KEYS) + "]::text[]"
    return HEADER + f"""begin;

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
                                     {q(ACCENTED)},
                                     {q(ACCENT_PLAIN)})),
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
  if v_n !~ '^[{L}0-9]([{L}0-9 ._-]*[{L}0-9])?$' or v_n ~ '[ ._-]{{2,}}' then
    return 'NICKNAME_CHARACTERS';
  end if;
  if v_n !~ '[{L}]' then
    return 'NICKNAME_NO_LETTER';
  end if;
  if v_n ~ '[0-9]{{6,}}' then
    return 'NICKNAME_DIGITS';
  end if;
  v_key := public.network_nickname_key(v_n);
  if v_key = any ({reserved})
     or position({q(BRAND_KEY)} in v_key) > 0
     or exists (select 1
                  from unnest(regexp_split_to_array(regexp_replace(v_n, '([{LOWER}])([{UPPER}])', '\\1 \\2', 'g'), '[ ._-]+')) t(w)
                 where public.network_nickname_key(t.w) = any ({reserved})) then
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
  v text[] := '{{}}';
  p text;
begin
  if not coalesce(p_email_confirmed, false) then v := v || 'EMAIL_NOT_CONFIRMED'::text; end if;
  if not coalesce(p_has_location, false) then v := v || 'LOCATION_MISSING'::text; end if;
  if p_nickname is null or btrim(p_nickname) = '' then v := v || 'NICKNAME_MISSING'::text; end if;
  if p_reach is null then v := v || 'REACH_MISSING'::text; end if;
  foreach p in array {arr(REQUIRED)} loop
    if not (p = any (coalesce(p_published, '{{}}'))) then
      v := v || (p || '_UNAVAILABLE');
    elsif not (p = any (coalesce(p_granted, '{{}}'))) then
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
           when p_persisted in ('ACTIVE', 'PAUSED') and cardinality(coalesce(p_missing, '{{}}')) > 0 then 'REQUIRES_ATTENTION'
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
  constraint chk_network_consent_document_purpose check (purpose in {in_list(PURPOSES)}),
  constraint chk_network_consent_document_version check (version ~ '^[A-Za-z0-9._-]{{1,32}}$'),
  constraint chk_network_consent_document_status check (
    status in ('DRAFT', 'PUBLISHED', 'RETIRED')
    and (status = 'DRAFT') = (published_at is null)
    and (status = 'RETIRED') = (retired_at is not null)
  ),
  constraint chk_network_consent_document_sha check (content_sha256 is null or content_sha256 ~ '^[0-9a-f]{{64}}$')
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
  constraint chk_network_participation_reach check (reach in {in_list(REACHES)}),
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
  constraint chk_network_consent_event_purpose check (purpose in {in_list(PURPOSES)}),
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
                                     from public.network_consent_document d where d.status = 'PUBLISHED'), '{{}}'::jsonb),
    'consents',          coalesce((select jsonb_object_agg(c.purpose, jsonb_build_object(
                                            'version', c.version,
                                            'granted_at', c.granted_at,
                                            'current', c.purpose = any (v_granted)))
                                     from public.network_consent c where c.user_id = p_uid), '{{}}'::jsonb),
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
  if p_reach is null or p_reach not in {in_list(REACHES)} then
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
  if p_purpose is null or p_purpose not in {in_list(PURPOSES)} then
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
  if p_purpose is null or p_purpose not in {in_list(PURPOSES)} then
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

""" + "".join(
        f"revoke all on function {f} from public;\nrevoke all on function {f} from anon;\nrevoke all on function {f} from authenticated;\n"
        for f in INTERNAL_FUNCS
    ) + "".join(
        f"revoke all on function {f} from public;\nrevoke all on function {f} from anon;\ngrant execute on function {f} to authenticated;\n"
        for f in OWNER_FUNCS
    ) + f"""
-- ---------------------------------------------------------------- postcheck interno (V09)

do $chk$
begin
  if (select count(*) from pg_catalog.pg_class c
       where c.oid in ({", ".join(f"'public.{t}'::regclass" for t in TABLES)})
         and c.relrowsecurity) <> 4 then
    raise exception 'CI-01B-1 5409: RLS ausente';
  end if;
  if exists (select 1 from pg_catalog.pg_policies p where p.schemaname = 'public' and p.tablename in {in_list(TABLES)}) then
    raise exception 'CI-01B-1 5409: política inesperada';
  end if;
  if (select count(*) from pg_catalog.pg_proc p
       where p.oid in ({", ".join(f"to_regprocedure('{f}')" for f in OWNER_FUNCS)})
         and p.prosecdef and p.proconfig = array['search_path=""']) <> 8 then
    raise exception 'CI-01B-1 5409: função do titular sem SECURITY DEFINER/search_path';
  end if;
  if exists (select 1 from pg_catalog.pg_proc p
              where p.oid in ({", ".join(f"to_regprocedure('{f}')" for f in INTERNAL_FUNCS)})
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
"""


PRE = """/*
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
  'nfc_disponivel',     normalize(U&'e\\0301', NFC) = U&'\\00E9',
  'pode_criar',         pg_catalog.has_schema_privilege(current_user, 'public', 'CREATE')
) as ci01b1_pre;
"""


def build_post():
    owner = ", ".join(f"to_regprocedure('{f}')" for f in OWNER_FUNCS)
    internal = ", ".join(f"to_regprocedure('{f}')" for f in INTERNAL_FUNCS)
    tables = ", ".join(f"'public.{t}'::regclass" for t in TABLES)
    deny_tables = "\n                            and ".join(
        f"not pg_catalog.has_table_privilege('{role}', 'public.{t}', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')"
        for t in TABLES for role in ("anon", "authenticated"))
    owner_exec = "\n                            and ".join(
        f"pg_catalog.has_function_privilege('authenticated', '{f}', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', '{f}', 'EXECUTE')"
        for f in OWNER_FUNCS)
    internal_exec = "\n                            and ".join(
        f"not pg_catalog.has_function_privilege('authenticated', '{f}', 'EXECUTE') and not pg_catalog.has_function_privilege('anon', '{f}', 'EXECUTE')"
        for f in INTERNAL_FUNCS)
    return f"""/*
CI-01B-1 — POST SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Tabelas fechadas; funções do titular seguras; internas sem EXECUTE para clientes; nenhuma participação;
nenhum texto publicado; descoberta fechada; só as funções previstas citam a participação.
*/

select jsonb_build_object(
  'executor',               current_user,
  'tabelas_rls',            (select count(*) from pg_catalog.pg_class c where c.oid in ({tables}) and c.relrowsecurity) = 4
                            and not exists (select 1 from pg_catalog.pg_policies p
                                             where p.schemaname = 'public' and p.tablename in {in_list(TABLES)}),
  'tabelas_fechadas',       {deny_tables},
  'funcoes_titular_seguras', (select count(*) from pg_catalog.pg_proc p
                               where p.oid in ({owner}) and p.prosecdef and p.proconfig = array['search_path=""']) = 8,
  'funcoes_internas_comuns', (select count(*) from pg_catalog.pg_proc p
                               where p.oid in ({internal}) and not p.prosecdef and p.proconfig = array['search_path=""']) = 10,
  'execucao_titular',       {owner_exec},
  'execucao_interna',       {internal_exec},
  'sem_participacao',       not exists (select 1 from public.network_participation)
                            and not exists (select 1 from public.network_consent)
                            and not exists (select 1 from public.network_consent_event),
  'sem_texto_publicado',    not exists (select 1 from public.network_consent_document),
  'descoberta_fechada',     not public.network_discovery_open(),
  'dependentes_previstos',  (select count(*) from pg_catalog.pg_proc p
                              join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                             where n.nspname = 'public' and p.prosrc like '%network_participation%') = 4,
  'localizacao_intacta',    (select count(*) from pg_catalog.pg_proc p
                              where p.oid in (to_regprocedure('public.get_my_collector_location()'),
                                              to_regprocedure('public.set_my_collector_location(integer, integer, text, text)'),
                                              to_regprocedure('public.clear_my_collector_location()'))) = 3
                            and not pg_catalog.has_table_privilege('authenticated', 'public.collector_location', 'SELECT')
) as ci01b1_post;
"""


def build_5903():
    v = json.load(open(VECTORS, encoding="utf-8"))
    lines = []
    for x in v["nickname"]:
        lines.append(
            f"  if public.network_nickname_normalize({q(x['input'])}) is distinct from {q(x['normalized'])}\n"
            f"     or public.network_nickname_key({q(x['input'])}) is distinct from {q(x['key'])}\n"
            f"     or public.network_nickname_issue({q(x['input'])}) is distinct from {lit(x['issue'])} then\n"
            f"    raise exception '5903 FAIL 1: apelido %', {q(x['input'])};\n"
            f"  end if;\n  v_checks := v_checks + 1;\n")
    for i, x in enumerate(v["missing"]):
        lines.append(
            f"  if public.network_missing_requirements({'true' if x['emailConfirmed'] else 'false'}, {'true' if x['hasLocation'] else 'false'}, "
            f"{lit(x['nickname'])}, {lit(x['reach'])}, {arr(x['published'])}, {arr(x['granted'])}) is distinct from {arr(x['expected'])} then\n"
            f"    raise exception '5903 FAIL 2: requisitos caso {i}';\n  end if;\n  v_checks := v_checks + 1;\n")
    for i, x in enumerate(v["derived"]):
        lines.append(
            f"  if public.network_derived_status({lit(x['persisted'])}, {arr(x['missing'])}) is distinct from {q(x['expected'])} then\n"
            f"    raise exception '5903 FAIL 3: estado derivado caso {i}';\n  end if;\n  v_checks := v_checks + 1;\n")
    for i, x in enumerate(v["reach"]):
        lines.append(
            f"  if public.network_effective_reach({q(x['reach'])}, {lit(x['postal'])}, {'true' if x['show'] else 'false'}) is distinct from {q(x['expected'])} then\n"
            f"    raise exception '5903 FAIL 4: alcance caso {i}';\n  end if;\n  v_checks := v_checks + 1;\n")
    for x in v["transition"]:
        lines.append(
            f"  if public.network_transition({lit(x['current'])}, {q(x['action'])}) is distinct from {lit(x['expected'])} then\n"
            f"    raise exception '5903 FAIL 5: transição % %', {lit(x['current'])}, {q(x['action'])};\n  end if;\n  v_checks := v_checks + 1;\n")
    vector_block = "".join(lines)
    n_vectors = sum(len(v[k]) for k in ("nickname", "missing", "derived", "reach", "transition"))

    no_identity = "".join(
        f"  begin\n    perform {call};\n    raise exception '5903 FAIL 6: {name} sem identidade';\n"
        f"  exception when sqlstate '28000' then v_checks := v_checks + 1;\n  end;\n"
        for name, call in [
            ("status", "public.get_my_network_status()"),
            ("perfil", "public.save_my_network_profile('Treinador', 'CITY')"),
            ("autorizar", "public.grant_my_network_consent('TERMS_OF_USE', 'v1')"),
            ("revogar", "public.revoke_my_network_consent('TERMS_OF_USE')"),
            ("ativar", "public.activate_my_network_participation()"),
            ("pausar", "public.pause_my_network_participation()"),
            ("retomar", "public.resume_my_network_participation()"),
            ("sair", "public.leave_my_network_participation()"),
        ])

    expected_errors = [
        ("NICKNAME_LENGTH", "public.save_my_network_profile('Ab', 'CITY')"),
        ("NICKNAME_CHARACTERS", "public.save_my_network_profile('ash@mail', 'CITY')"),
        ("NICKNAME_NO_LETTER", "public.save_my_network_profile('123', 'CITY')"),
        ("NICKNAME_DIGITS", "public.save_my_network_profile('Ash 829999999', 'CITY')"),
        ("NICKNAME_RESERVED", "public.save_my_network_profile('MMKYU Oficial', 'CITY')"),
        ("INVALID_REACH", "public.save_my_network_profile('Treinador', 'WORLD')"),
        ("INVALID_REACH", "public.save_my_network_profile('Treinador', null)"),
        ("INVALID_PURPOSE", "public.grant_my_network_consent('MARKETING', 'v1')"),
        ("INVALID_PURPOSE", "public.revoke_my_network_consent('MARKETING')"),
        ("PARTICIPATION_NOT_STARTED", "public.grant_my_network_consent('TERMS_OF_USE', 'v1')"),
        ("PARTICIPATION_NOT_STARTED", "public.activate_my_network_participation()"),
        ("PARTICIPATION_NOT_STARTED", "public.pause_my_network_participation()"),
        ("PARTICIPATION_NOT_STARTED", "public.resume_my_network_participation()"),
    ]
    errors = "".join(
        f"  begin\n    perform {call};\n    raise exception '5903 FAIL 8: aceito %', {q(call)};\n"
        f"  exception when sqlstate '22023' or sqlstate '55000' then\n"
        f"    get stacked diagnostics v_msg = message_text;\n"
        f"    if v_msg <> {q(code)} then raise exception '5903 FAIL 8: esperado %, obtido %', {q(code)}, v_msg; end if;\n"
        f"    v_checks := v_checks + 1;\n  end;\n"
        for code, call in expected_errors)

    deny = " or\n     ".join(
        [f"pg_catalog.has_table_privilege('{r}', 'public.{t}', 'SELECT')" for t in TABLES for r in ("anon", "authenticated")]
        + [f"pg_catalog.has_function_privilege('anon', '{f}', 'EXECUTE')" for f in OWNER_FUNCS]
        + [f"pg_catalog.has_function_privilege('authenticated', '{f}', 'EXECUTE')" for f in INTERNAL_FUNCS])

    return f"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5903 - Validação das regras, do acesso e do isolamento da fundação da rede (CI-01B-1)
Versão......: 1.1 (2026-12-05, CI-01B-1-PREDEPLOY-CORRECTION-01: vetores de apelido revistos)
Status......: PROPOSTA — NÃO EXECUTADA. Só depois da 5409 confirmada, pelo executor
              (CI01B1_VALIDATION_MANIFEST.txt), com autorização expressa.
Canal.......: modo WRITE no manifesto só porque o executor v1.4 aceita em gate/read apenas um SELECT
              único. Nada é gravado: a primeira instrução é SET TRANSACTION READ ONLY (conferida); só
              identidades fictícias por set_config local; termina SEMPRE em exceção. Sem conta de teste.
Resultado...: PASS = erro com SQLSTATE C1BOK e texto "5903 PASS"; qualquer outro erro = FAIL.
Cobre.......: 1–5 regras puras no banco com os MESMOS {n_vectors} vetores dos testes TS (apelido, requisitos,
              estado derivado, alcance efetivo, tabela de transições); 6 sem identidade → 28000 nas oito
              funções; 7 identidade fictícia → NOT_PARTICIPANT, descoberta fechada, requisitos de e-mail,
              localização e textos; 8 erros de entrada e de estado com o código certo antes de qualquer
              escrita; 9 sair e revogar sem registro = nada a fazer; 10 entrada válida chega à gravação
              (barrada só pelo modo somente leitura, 25006); 11 privilégios.
Não cobre...: gravação real (apelido duplicado, troca a cada 30 dias, ativação com textos publicados,
              pausa, saída com revogação), concorrência e leitura pelo PostgREST com JWT real — ficam para a
              homologação autorizada do CI-01B-3 com a conta do proprietário.
================================================================
*/

do $v$
declare
  v_ghost  uuid := gen_random_uuid();
  v_msg    text;
  v_status jsonb;
  v_checks integer := 0;
begin
  set transaction read only;
  if current_setting('transaction_read_only') <> 'on' then
    raise exception '5903 FAIL 0: transação não ficou somente leitura';
  end if;
  if to_regprocedure('public.get_my_network_status()') is null then
    raise exception '5903 FAIL 0: 5409 ausente';
  end if;

  -- 1–5. regras puras (vetores compartilhados com web/lib/network/network-vectors.json)
{vector_block}
  -- 6. sem identidade
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '', true);
{no_identity}
  -- 7. identidade fictícia (sem conta, sem localização)
  perform set_config('request.jwt.claim.sub', v_ghost::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_ghost, 'role', 'authenticated')::text, true);
  if auth.uid() is distinct from v_ghost then
    raise exception '5903 FAIL 7: auth.uid() não assumiu a identidade fictícia';
  end if;
  v_status := public.get_my_network_status();
  if v_status ->> 'status' <> 'NOT_PARTICIPANT'
     or (v_status ->> 'discovery_open')::boolean
     or (v_status ->> 'eligible')::boolean
     or not (v_status -> 'missing') ? 'EMAIL_NOT_CONFIRMED'
     or not (v_status -> 'missing') ? 'LOCATION_MISSING'
     or not (v_status -> 'missing') ? 'NICKNAME_MISSING'
     or v_status -> 'consents' <> '{{}}'::jsonb then
    raise exception '5903 FAIL 7: estado inesperado %', v_status;
  end if;
  v_checks := v_checks + 1;

  -- 8. erros de entrada e de estado (antes de qualquer escrita)
{errors}
  -- 9. sem registro: sair e revogar não fazem nada
  if public.leave_my_network_participation() ->> 'status' <> 'NOT_PARTICIPANT'
     or public.revoke_my_network_consent('WISHLIST_MATCHING') ->> 'status' <> 'NOT_PARTICIPANT' then
    raise exception '5903 FAIL 9: saída ou revogação sem registro alterou o estado';
  end if;
  v_checks := v_checks + 1;

  -- 10. entrada válida chega à gravação (barrada pelo modo somente leitura)
  begin
    perform public.save_my_network_profile('  Treinador   Ruivo ', 'CITY');
    raise exception '5903 FAIL 10: gravação aceita em transação somente leitura';
  exception when sqlstate '25006' then v_checks := v_checks + 1;
  end;

  -- 11. privilégios
  if {deny} then
    raise exception '5903 FAIL 11: privilégio indevido';
  end if;
  if public.network_discovery_open() then
    raise exception '5903 FAIL 11: descoberta aberta';
  end if;
  v_checks := v_checks + 1;

  raise exception '5903 PASS verificacoes=%', v_checks using errcode = 'C1BOK';
end
$v$;
"""


ROLLBACK = """/*
CI-01B-1 — ROLLBACK da 5409 (proposto; só com autorização). Recusa se houver qualquer participação,
autorização, histórico ou texto cadastrado (dado do usuário e trilha de consentimento não são apagados
como efeito colateral de rollback). Não toca na 5408.
*/

begin;

do $guard$
begin
  if to_regclass('public.network_participation') is not null
     and (exists (select 1 from public.network_participation)
          or exists (select 1 from public.network_consent)
          or exists (select 1 from public.network_consent_event)
          or exists (select 1 from public.network_consent_document)) then
    raise exception 'ROLLBACK CI-01B-1 recusado: existem dados da rede';
  end if;
end
$guard$;

""" + "".join(f"drop function if exists {f};\n" for f in OWNER_FUNCS) + """drop function if exists public.network_apply(uuid, text);
drop function if exists public.network_status_for(uuid);
drop table if exists public.network_consent_event;
drop table if exists public.network_consent;
drop table if exists public.network_participation;
drop table if exists public.network_consent_document;
""" + "".join(f"drop function if exists {f};\n" for f in INTERNAL_FUNCS[:8]) + """
do $chk$
begin
  if to_regclass('public.network_participation') is not null
     or to_regclass('public.network_consent_document') is not null
     or to_regprocedure('public.network_nickname_issue(text)') is not null
     or to_regprocedure('public.get_my_network_status()') is not null then
    raise exception 'ROLLBACK CI-01B-1: objeto ainda existe';
  end if;
  if to_regclass('public.collector_location') is null then
    raise exception 'ROLLBACK CI-01B-1: 5408 afetada';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
"""


def sha(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def write(name, text):
    p = os.path.join(HERE, name)
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    return p


def main():
    write("5409_create_network_participation_foundation.sql", build_5409())
    write("CI01B1_PRE_readonly.sql", PRE)
    write("CI01B1_POST_readonly.sql", build_post())
    write("5903_validate_ci01b1_network_foundation.sql", build_5903())
    write("ROLLBACK_5409.sql", ROLLBACK)
    steps = [("CI01B1_PRE_readonly.sql", "gate"), ("5409_create_network_participation_foundation.sql", "write"),
             ("CI01B1_POST_readonly.sql", "gate")]
    man = ["# CI-01B-1 / 5409 — fundação da Rede de Conexão Inteligente (STD-005 §3, v1.4). passo|arquivo|sha256|modo"]
    for i, (n, m) in enumerate(steps, 1):
        man.append(f"{i}|{REL}{n}|{sha(os.path.join(HERE, n))}|{m}")
    write("CI01B1_MANIFEST.txt", "\n".join(man) + "\n")
    val = ["# CI-01B-1 / 5903 — validação em transação somente leitura (sentinela C1BOK). Modo write só porque o executor v1.4 aceita em gate/read apenas um SELECT único. passo|arquivo|sha256|modo",
           f"1|{REL}CI01B1_POST_readonly.sql|{sha(os.path.join(HERE, 'CI01B1_POST_readonly.sql'))}|gate",
           f"2|{REL}5903_validate_ci01b1_network_foundation.sql|{sha(os.path.join(HERE, '5903_validate_ci01b1_network_foundation.sql'))}|write"]
    write("CI01B1_VALIDATION_MANIFEST.txt", "\n".join(val) + "\n")
    print("ok")


if __name__ == "__main__":
    main()
