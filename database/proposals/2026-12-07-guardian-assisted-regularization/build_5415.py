"""Regularização assistida de contas existentes de menores — 5415 (gerador).
Gera a migration, o PRE, o POST, o rollback e o manifesto a partir dos textos canônicos executados.
Funções existentes são recriadas com o MESMO corpo canônico mais trechos mínimos e conferidos.
Executar nesta pasta: python -B build_5415.py
"""
import hashlib
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
PKG = "database\\proposals\\2026-12-07-guardian-assisted-regularization"

SRC_STATUS = os.path.join(REPO, "database", "schema", "5413_create_platform_legal_age_foundation.sql")
SRC_INVITE = os.path.join(REPO, "database", "proposals", "2026-11-15-v1-13-e1e-security-evidence", "g1", "protected",
                          "5369_replace_invite_collection_member_with_role.sql")
SRC_RESPOND = os.path.join(REPO, "database", "schema", "5304_create_respond_collection_invite_function.sql")

# (fonte, assinatura para regprocedure, início do bloco, md5 do corpo executado no LIVE, trocas exatas)
STATUS_EDITS = [
    ("  v_pub     text;\nbegin\n", "  v_pub     text;\n  v_guardian boolean := false;\nbegin\n"),
    ("  if v_band = 'UNDER_12' then\n    v_missing := v_missing || 'UNDER_MINIMUM_AGE'::text;\n  elsif v_band = 'TEEN_12_16' then\n    v_missing := v_missing || 'GUARDIAN_REQUIRED'::text;\n  end if;\n",
     "  -- 5415: vínculo/consentimento do responsável registrado pelo suporte (regularização assistida).\n"
     "  v_guardian := public.platform_guardian_active(p_uid);\n"
     "  if v_band = 'UNDER_12' and not v_guardian then\n    v_missing := v_missing || 'UNDER_MINIMUM_AGE'::text;\n  elsif v_band = 'TEEN_12_16' and not v_guardian then\n    v_missing := v_missing || 'GUARDIAN_REQUIRED'::text;\n  end if;\n"),
    ("      'collection',     v_band in ('UNKNOWN', 'MINOR_17', 'ADULT'),\n",
     "      'collection',     v_band in ('UNKNOWN', 'MINOR_17', 'ADULT') or v_guardian,\n"),
    ("      'network',        v_band = 'ADULT'),\n",
     "      'network',        v_band = 'ADULT',\n      'invites',        v_band <> 'UNDER_12'),\n    'guardian_linked', v_guardian,\n"),
]
INVITE_ANCHOR = "        RAISE EXCEPTION 'CANNOT_INVITE_SELF' USING ERRCODE = '22023';\n    END IF;\n"
INVITE_GUARD = ("    -- 5415: convites indisponíveis para menores de 12 anos (quem convida ou é convidado). O convidado\n"
                "    -- menor de 12 é tratado como inexistente, para não revelar a idade de ninguém.\n"
                "    IF NOT public.platform_invites_allowed(v_user) THEN\n"
                "        RAISE EXCEPTION 'INVITES_UNAVAILABLE' USING ERRCODE = '42501';\n"
                "    END IF;\n"
                "    IF NOT public.platform_invites_allowed(v_target) THEN\n"
                "        RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';\n"
                "    END IF;\n")
RESPOND_ANCHOR = "        RAISE EXCEPTION 'INVALID_RESPONSE' USING ERRCODE = '22023';\n    END IF;\n"
RESPOND_GUARD = ("    -- 5415: menor de 12 anos não aceita convites (recusar continua livre).\n"
                 "    IF p_accept AND NOT public.platform_invites_allowed(v_user) THEN\n"
                 "        RAISE EXCEPTION 'INVITES_UNAVAILABLE' USING ERRCODE = '42501';\n"
                 "    END IF;\n")

FUNCS = [
    {"src": SRC_STATUS, "start": "create function public.platform_status_for(", "sig": "public.platform_status_for(uuid)", "live_md5": None,
     "edits": STATUS_EDITS},
    {"src": SRC_INVITE, "start": "CREATE FUNCTION public.invite_collection_member(", "sig": "public.invite_collection_member(uuid, text, text)",
     "live_md5": "5a5ea20616ded5b1a8e8bfe0487743ff", "edits": [(INVITE_ANCHOR, INVITE_ANCHOR + INVITE_GUARD)]},
    {"src": SRC_RESPOND, "start": "CREATE OR REPLACE FUNCTION public.respond_collection_invite(", "sig": "public.respond_collection_invite(uuid, boolean)",
     "live_md5": "08f28dcd1bce04bcf50ad2077bddeaa7", "edits": [(RESPOND_ANCHOR, RESPOND_ANCHOR + RESPOND_GUARD)]},
]


def md5(t):
    return hashlib.md5(t.encode("utf-8")).hexdigest()


def block(path, start):
    with open(path, encoding="utf-8") as f:
        s = f.read()
    i = s.index(start)
    m = re.compile(r"(?i)\bas (\$[a-z_]*\$)").search(s, i)
    delim = m.group(1)
    j = m.end()
    k = s.index(delim + ";", j)
    head = s[i:j]
    if not head.lower().startswith("create or replace"):
        head = "create or replace" + head[len("create"):]
    return head, s[j:k], delim


def functions():
    out = []
    for f in FUNCS:
        head, body, delim = block(f["src"], f["start"])
        new = body
        for a, b in f["edits"]:
            assert new.count(a) == 1, (f["sig"], a[:60])
            new = new.replace(a, b)
        live = f["live_md5"] or md5(body)
        assert md5(body) == live, (f["sig"], "canônico diverge do LIVE", md5(body))
        out.append({**f, "head": head, "old": body, "new": new, "delim": delim, "old_md5": md5(body), "new_md5": md5(new)})
    return out


NEW_OBJECTS = """-- Regularização assistida: fechada até a revisão jurídica (confirmação por e-mail, comprovação do responsável,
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
"""

ADMIN_FUNCS = """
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
"""

INTERNAL = ["platform_guardian_regularization_open()", "platform_guardian_active(uuid)", "platform_invites_allowed(uuid)"]
ADMIN = ["admin_get_user_guardian_status(text)", "admin_record_guardian_consent(uuid, text, text, text, text, date, text)",
         "admin_revoke_guardian_consent(uuid, text)"]


def migration():
    parts = ["""/*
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

""", NEW_OBJECTS]
    for f in functions():
        parts.append(f"\n-- {f['sig']}: corpo canônico executado + trechos 5415.\n")
        parts.append(f"{f['head']}{f['new']}{f['delim']};\n")
    parts.append(ADMIN_FUNCS)
    parts.append("\n")
    for fn in INTERNAL:
        for r in ("public", "anon", "authenticated"):
            parts.append(f"revoke all on function public.{fn} from {r};\n")
    for fn in ADMIN:
        parts.append(f"revoke all on function public.{fn} from public;\n")
        parts.append(f"revoke all on function public.{fn} from anon;\n")
        parts.append(f"grant execute on function public.{fn} to authenticated;\n")
    parts.append("""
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
""")
    return "".join(parts)


def fn_md5(sig):
    return f"(select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = '{sig}'::regprocedure)"


def pre_sql():
    canon = " and ".join(f"coalesce({fn_md5(f['sig'])} = '{f['old_md5']}', false)" for f in functions())
    return f"""/*
5415 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_5415.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'fundacao_5413_presente', to_regclass('public.user_age_profile') is not null and to_regprocedure('public.admin_correct_user_birth_month(uuid, integer, integer, text)') is not null,
  'objetos_5415_ausentes', to_regclass('public.platform_guardian_consent') is null and to_regprocedure('public.admin_record_guardian_consent(uuid, text, text, text, text, date, text)') is null,
  'funcoes_canonicas_intactas', {canon},
  'perfis_etarios', (select count(*) from public.user_age_profile),
  'membros_md5', (select md5(coalesce(string_agg(m.id::text || '/' || m.status, ',' order by m.id), '')) from public.collection_membership m)
) as guard_pre;
"""


def post_sql():
    new = " and ".join(f"coalesce({fn_md5(f['sig'])} = '{f['new_md5']}', false)" for f in functions())
    internal = " and ".join(f"not has_function_privilege('{r}', 'public.{fn}'::regprocedure, 'EXECUTE')" for fn in INTERNAL for r in ("anon", "authenticated"))
    admin = " and ".join(f"has_function_privilege('authenticated', 'public.{fn}'::regprocedure, 'EXECUTE') and not has_function_privilege('anon', 'public.{fn}'::regprocedure, 'EXECUTE')" for fn in ADMIN)
    secdef = " and ".join(f"coalesce((select p.prosecdef and p.proconfig = array['search_path=\"\"'] from pg_catalog.pg_proc p where p.oid = 'public.{fn}'::regprocedure), false)" for fn in ADMIN)
    return f"""/*
5415 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_5415.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'tabela_protegida', coalesce((select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.platform_guardian_consent'::regclass), false) and not exists (select 1 from pg_catalog.pg_policies p where p.schemaname = 'public' and p.tablename = 'platform_guardian_consent') and not has_table_privilege('authenticated', 'public.platform_guardian_consent'::regclass, 'SELECT') and not has_table_privilege('anon', 'public.platform_guardian_consent'::regclass, 'SELECT'),
  'sem_vinculos', not exists (select 1 from public.platform_guardian_consent),
  'regularizacao_fechada', coalesce(not public.platform_guardian_regularization_open(), false),
  'funcoes_5415', {new},
  'internas_sem_execute', {internal},
  'admin_permissoes', {admin},
  'admin_seguras', {secdef},
  'perfis_etarios', (select count(*) from public.user_age_profile),
  'membros_md5', (select md5(coalesce(string_agg(m.id::text || '/' || m.status, ',' order by m.id), '')) from public.collection_membership m)
) as guard_post;
"""


def rollback_sql():
    out = ["""/*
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
"""]
    for f in functions():
        out.append(f"\n{f['head']}{f['old']}{f['delim']};\n")
    out.append("""
drop function public.admin_revoke_guardian_consent(uuid, text);
drop function public.admin_record_guardian_consent(uuid, text, text, text, text, date, text);
drop function public.admin_get_user_guardian_status(text);
drop function public.platform_invites_allowed(uuid);
drop function public.platform_guardian_active(uuid);
drop table public.platform_guardian_consent;
drop function public.platform_guardian_regularization_open();

notify pgrst, 'reload schema';

commit;
""")
    return "".join(out)


STEPS = [("GUARD_PRE_readonly.sql", "gate"), ("5415_guardian_assisted_regularization.sql", "write"), ("GUARD_POST_readonly.sql", "gate")]


def write(name, text):
    with open(os.path.join(HERE, name), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def sha(name):
    with open(os.path.join(HERE, name), "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def main():
    write("GUARD_PRE_readonly.sql", pre_sql())
    write("5415_guardian_assisted_regularization.sql", migration())
    write("GUARD_POST_readonly.sql", post_sql())
    write("ROLLBACK_5415.sql", rollback_sql())
    lines = ["# 5415 — regularização assistida de contas existentes de menores (STD-005 §3, executor v1.4). passo|arquivo|sha256|modo"]
    for i, (n, mode) in enumerate(STEPS, 1):
        lines.append(f"{i}|{PKG}\\{n}|{sha(n)}|{mode}")
    write("GUARD_MANIFEST.txt", "\n".join(lines) + "\n")
    print("\n".join(lines))
    print("manifesto", sha("GUARD_MANIFEST.txt"))
    for f in functions():
        print(f["sig"], f["old_md5"], "->", f["new_md5"])


if __name__ == "__main__":
    main()
