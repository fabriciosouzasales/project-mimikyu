"""5416 — abre a regularização assistida (gerador de migration, PRE, POST, rollback e manifesto).
Executar nesta pasta: python -B build_5416.py
"""
import hashlib
import os

HERE = os.path.dirname(os.path.abspath(__file__))
PKG = "database\\proposals\\2026-12-07-guardian-regularization-open"
OLD_BODY = "\n  select false\n"
NEW_BODY = "\n  select true\n"
OLD_MD5 = hashlib.md5(OLD_BODY.encode()).hexdigest()
NEW_MD5 = hashlib.md5(NEW_BODY.encode()).hexdigest()

FN = """create or replace function public.platform_guardian_regularization_open()
returns boolean
language sql
immutable
set search_path = ''
as $fn${body}$fn$;
"""

# Impressões comparadas entre PRE e POST pelo executor (chaves *_md5): nada além da abertura muda.
MD5_KEYS = """  'cadastro_md5', md5(coalesce((select p.prosrc from pg_catalog.pg_proc p where p.oid = 'public.platform_record_signup()'::regprocedure), '') || '|' || coalesce((select p.prosrc from pg_catalog.pg_proc p where p.oid = 'public.platform_minor_signup_open()'::regprocedure), '')),
  'restricoes_md5', md5(coalesce((select string_agg(md5(p.prosrc), ',' order by p.oid::regprocedure::text) from pg_catalog.pg_proc p where p.oid in ('public.platform_require_adult(uuid)'::regprocedure, 'public.set_my_collector_location(integer, integer, text, text)'::regprocedure, 'public.set_collection_visibility(uuid, text)'::regprocedure, 'public.save_my_network_profile(text, text)'::regprocedure, 'public.grant_my_network_consent(text, text)'::regprocedure, 'public.network_apply(uuid, text)'::regprocedure, 'public.platform_invites_allowed(uuid)'::regprocedure, 'public.invite_collection_member(uuid, text, text)'::regprocedure, 'public.respond_collection_invite(uuid, boolean)'::regprocedure, 'public.admin_record_guardian_consent(uuid, text, text, text, text, date, text)'::regprocedure, 'public.admin_revoke_guardian_consent(uuid, text)'::regprocedure, 'public.platform_status_for(uuid)'::regprocedure)), '')),
  'vinculos_md5', md5(coalesce((select string_agg(g.id::text || '/' || coalesce(g.revoked_at::text, '-'), ',' order by g.id) from public.platform_guardian_consent g), '')),
  'perfis_etarios_md5', md5(coalesce((select string_agg(p.user_id::text || '/' || p.birth_year || '/' || p.birth_month || '/' || p.source, ',' order by p.user_id) from public.user_age_profile p), '')),
"""


def migration():
    return f"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5416 - Abre a regularização assistida de contas existentes de menores (5415)
Versão......: 1.0 (2026-12-07, rodada A — PROPOSTA, NÃO EXECUTADA). Gerada por build_5416.py (não editar).
Decisão.....: proprietário, 2026-12-07 — dispensado o parecer jurídico formal prévio; a regularização segue
              o procedimento operacional documentado (informação clara ao responsável, confirmação expressa,
              verificação razoável da condição de responsável, registro rastreável). Não há afirmação de
              revisão jurídica externa nem de conformidade certificada.
Escopo......: só platform_guardian_regularization_open() passa a devolver true. Cadastro de novos usuários,
              5414 (Rede, CEP, coleção pública), convites para menores de 12, revogação e demais funções:
              inalterados. Nenhum vínculo é registrado pela migration.
================================================================
*/
begin;

set local lock_timeout = '5s';

{FN.format(body=NEW_BODY)}
notify pgrst, 'reload schema';

commit;
"""


def pre_sql():
    return f"""/*
5416 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_5416.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'fundacao_5415_presente', to_regclass('public.platform_guardian_consent') is not null and to_regprocedure('public.admin_record_guardian_consent(uuid, text, text, text, text, date, text)') is not null,
  'regularizacao_fechada', coalesce(not public.platform_guardian_regularization_open(), false),
  'funcao_5415_intacta', coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.platform_guardian_regularization_open()'::regprocedure) = '{OLD_MD5}', false),
  'sem_vinculos', not exists (select 1 from public.platform_guardian_consent),
{MD5_KEYS}  'contas', (select count(*) from auth.users)
) as open_pre;
"""


def post_sql():
    return f"""/*
5416 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_5416.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'regularizacao_aberta', coalesce(public.platform_guardian_regularization_open(), false),
  'funcao_5416', coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.platform_guardian_regularization_open()'::regprocedure) = '{NEW_MD5}', false),
  'sem_vinculos', not exists (select 1 from public.platform_guardian_consent),
  'cadastro_menores_fechado', coalesce(not public.platform_minor_signup_open(), false),
{MD5_KEYS}  'contas', (select count(*) from auth.users)
) as open_post;
"""


def rollback_sql():
    return f"""/*
5416 — ROLLBACK (fora do manifesto; só com autorização expressa). Fecha de novo a regularização.
Vínculos já registrados continuam válidos e revogáveis; nada é apagado. Gerado por build_5416.py (não editar).
*/
begin;

set local lock_timeout = '5s';

{FN.format(body=OLD_BODY)}
notify pgrst, 'reload schema';

commit;
"""


STEPS = [("OPEN_PRE_readonly.sql", "gate"), ("5416_open_guardian_regularization.sql", "write"), ("OPEN_POST_readonly.sql", "gate")]


def write(n, t):
    with open(os.path.join(HERE, n), "w", encoding="utf-8", newline="\n") as f:
        f.write(t)


def sha(n):
    with open(os.path.join(HERE, n), "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def main():
    write("OPEN_PRE_readonly.sql", pre_sql())
    write("5416_open_guardian_regularization.sql", migration())
    write("OPEN_POST_readonly.sql", post_sql())
    write("ROLLBACK_5416.sql", rollback_sql())
    lines = ["# 5416 — abre a regularização assistida (STD-005 §3, executor v1.4). passo|arquivo|sha256|modo"]
    for i, (n, m) in enumerate(STEPS, 1):
        lines.append(f"{i}|{PKG}\\{n}|{sha(n)}|{m}")
    write("OPEN_MANIFEST.txt", "\n".join(lines) + "\n")
    print("\n".join(lines))
    print("manifesto", sha("OPEN_MANIFEST.txt"))


if __name__ == "__main__":
    main()
