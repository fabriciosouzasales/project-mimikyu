"""Cadastro geral / 5413 — gera o POST (com os vetores etários compartilhados com o TS) e o manifesto.
Executar nesta pasta: python -B build_plat.py
"""
import hashlib
import json
import os

import build_5414 as b14

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
VECTORS = os.path.join(REPO, "web", "lib", "platform", "age-vectors.json")
PKG = "database\\proposals\\2026-12-07-platform-legal-age-foundation"
TABLES = ["platform_legal_document", "platform_legal_acceptance", "platform_legal_event", "user_age_profile", "user_age_event"]
OWNER_FNS = {
    "get_my_platform_status()": False,
    "declare_my_birth_month(integer, integer)": False,
    "accept_my_platform_documents(text, text)": False,
    "admin_correct_user_birth_month(uuid, integer, integer, text)": False,
    "get_published_platform_documents()": True,  # anon também
}
INTERNAL_FNS = ["platform_age_years(integer, integer, date)", "platform_age_band(integer)", "platform_birth_issue(integer, integer, date)",
                "platform_minor_signup_open()", "platform_status_for(uuid)", "platform_record_signup()"]


def sql_lit(v):
    return "null::integer" if v is None else str(int(v))


def vectors():
    with open(VECTORS, encoding="utf-8") as f:
        return json.load(f)["age"]


def vector_check():
    parts = []
    for v in vectors():
        y, m, on = sql_lit(v["year"]), sql_lit(v["month"]), f"date '{v['on']}'"
        age = "is null" if v["age"] is None else f"= {int(v['age'])}"
        issue = "is null" if v["issue"] is None else f"= '{v['issue']}'"
        parts.append(f"public.platform_age_years({y}, {m}, {on}) {age}"
                     f" and public.platform_age_band(public.platform_age_years({y}, {m}, {on})) = '{v['band']}'"
                     f" and public.platform_birth_issue({y}, {m}, {on}) {issue}")
    return "coalesce(" + "\n    and ".join(parts) + ", false)"


def post_sql():
    rls = " and ".join(f"coalesce((select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.{t}'::regclass), false)" for t in TABLES)
    tabs = ", ".join(f"'{t}'" for t in TABLES)
    sec = " and ".join(f"coalesce((select p.prosecdef and p.proconfig = array['search_path=\"\"'] from pg_catalog.pg_proc p where p.oid = 'public.{f}'::regprocedure), false)"
                       for f in [*OWNER_FNS, "platform_record_signup()"])
    internal = " and ".join(f"coalesce((select not p.prosecdef and p.proconfig = array['search_path=\"\"'] from pg_catalog.pg_proc p where p.oid = 'public.{f}'::regprocedure), false)"
                            for f in INTERNAL_FNS if f != "platform_record_signup()")
    perms = []
    for f, anon in OWNER_FNS.items():
        perms.append(f"has_function_privilege('authenticated', 'public.{f}'::regprocedure, 'EXECUTE')")
        perms.append(("" if anon else "not ") + f"has_function_privilege('anon', 'public.{f}'::regprocedure, 'EXECUTE')")
    for f in INTERNAL_FNS:
        perms.append(f"not has_function_privilege('authenticated', 'public.{f}'::regprocedure, 'EXECUTE')")
        perms.append(f"not has_function_privilege('anon', 'public.{f}'::regprocedure, 'EXECUTE')")
    table_perms = " and ".join(f"not has_table_privilege('{r}', 'public.{t}'::regclass, 'SELECT') and not has_table_privilege('{r}', 'public.{t}'::regclass, 'INSERT')"
                               for t in TABLES for r in ("anon", "authenticated"))
    return f"""/*
Cadastro geral / 5413 + 5414 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_plat.py (não editar).
Só contagens, booleanos e impressões. Vetores etários: web/lib/platform/age-vectors.json.
*/

select jsonb_build_object(
  'executor', current_user,
  'rls_ligada', {rls},
  'sem_politicas', not exists (select 1 from pg_catalog.pg_policies p where p.schemaname = 'public' and p.tablename in ({tabs})),
  'funcoes_privilegiadas_seguras', {sec},
  'funcoes_internas_sem_privilegio', {internal},
  'permissoes_funcoes', {" and ".join(perms)},
  'tabelas_sem_acesso_direto', {table_perms},
  'gatilho_cadastro', coalesce((select t.tgenabled = 'O' from pg_catalog.pg_trigger t where t.tgrelid = 'auth.users'::regclass and t.tgname = 'on_auth_user_created_platform'), false),
  'gatilhos_auth_users', (select coalesce(string_agg(t.tgname, ',' order by t.tgname), '') from pg_catalog.pg_trigger t where t.tgrelid = 'auth.users'::regclass and not t.tgisinternal),
  'handle_new_user_md5', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.handle_new_user()'::regprocedure),
  'cadastro_de_menores_fechado', coalesce(not public.platform_minor_signup_open(), false),
  'nenhum_documento', not exists (select 1 from public.platform_legal_document),
  'documentos_publicados_vazio', coalesce(public.get_published_platform_documents() = '{{}}'::jsonb, false),
  'perfis_etarios', (select count(*) from public.user_age_profile),
  'aceites', (select count(*) from public.platform_legal_acceptance),
  'vetores_etarios', {vector_check()},
  'guardas_5414', {" and ".join(f"coalesce({fn_md5_expr(f['sig'])} = '{f['new_md5']}', false)" for f in b14.functions())},
  'guardas_mesma_seguranca', coalesce((select bool_and(p.prosecdef) from pg_catalog.pg_proc p where p.oid in ('public.set_my_collector_location(integer, integer, text, text)'::regprocedure, 'public.set_collection_visibility(uuid, text)'::regprocedure, 'public.save_my_network_profile(text, text)'::regprocedure, 'public.grant_my_network_consent(text, text)'::regprocedure)), false) and coalesce((select not p.prosecdef from pg_catalog.pg_proc p where p.oid = 'public.network_apply(uuid, text)'::regprocedure), false),
  'exige_adulto_interna', coalesce((select not p.prosecdef and p.proconfig = array['search_path=""'] from pg_catalog.pg_proc p where p.oid = 'public.platform_require_adult(uuid)'::regprocedure), false) and not has_function_privilege('authenticated', 'public.platform_require_adult(uuid)'::regprocedure, 'EXECUTE') and not has_function_privilege('anon', 'public.platform_require_adult(uuid)'::regprocedure, 'EXECUTE'),
  'sem_bloqueio_global', to_regprocedure('public.platform_pre_request()') is null and not exists (select 1 from pg_catalog.pg_roles r, unnest(coalesce(r.rolconfig, array[]::text[])) c(v) where r.rolname = 'authenticator' and c.v like 'pgrst.db_pre_request=%'),
  'contas', (select count(*) from auth.users),
  'perfis', (select count(*) from public.user_profile)
) as plat_post;
"""


def fn_md5_expr(sig):
    return f"(select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = '{sig}'::regprocedure)"


def pre_sql():
    canon = " and ".join(f"coalesce({fn_md5_expr(f['sig'])} = '{f['old_md5']}', false)" for f in b14.functions())
    return f"""/*
Cadastro geral / 5413 + 5414 — PRE, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_plat.py (não editar).
Só contagens, booleanos e impressões.
*/

select jsonb_build_object(
  'executor', current_user,
  'tabelas_ausentes', to_regclass('public.platform_legal_document') is null and to_regclass('public.platform_legal_acceptance') is null and to_regclass('public.platform_legal_event') is null and to_regclass('public.user_age_profile') is null and to_regclass('public.user_age_event') is null,
  'funcoes_ausentes', to_regprocedure('public.get_my_platform_status()') is null and to_regprocedure('public.platform_record_signup()') is null and to_regprocedure('public.get_published_platform_documents()') is null and to_regprocedure('public.platform_require_adult(uuid)') is null,
  'funcoes_canonicas_intactas', {canon},
  'gatilhos_auth_users', (select coalesce(string_agg(t.tgname, ',' order by t.tgname), '') from pg_catalog.pg_trigger t where t.tgrelid = 'auth.users'::regclass and not t.tgisinternal),
  'handle_new_user_md5', (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.handle_new_user()'::regprocedure),
  'is_admin_existe', to_regprocedure('public.is_admin()') is not null,
  'contas', (select count(*) from auth.users),
  'perfis', (select count(*) from public.user_profile)
) as plat_pre;
"""


def sha(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def write(name, text):
    with open(os.path.join(HERE, name), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


ROLLBACK_A = """/*
Cadastro geral / 5413 + 5414 — ROLLBACK A (interruptor; fora do manifesto; só com autorização expressa).
Remove SOMENTE o gatilho on_auth_user_created_platform: o cadastro volta a só handle_new_user. Não apaga nenhum
registro e não altera funções. Usar se o cadastro falhar depois da execução, ou se a web for revertida para uma
versão sem mês e ano.
Gerado por build_plat.py (não editar).
*/
begin;

set local lock_timeout = '5s';

drop trigger if exists on_auth_user_created_platform on auth.users;

commit;
"""


def rollback_b():
    return """/*
Cadastro geral / 5413 + 5414 — ROLLBACK B (remoção completa; fora do manifesto; só com autorização expressa).
Aplicar depois do ROLLBACK A. Restaura os corpos canônicos das cinco funções guardadas (5307, 5408, 5409,
5412) e remove funções e tabelas da 5413/5414 — SÓ se não houver nenhum registro de idade, aceite ou
documento: com dados, PARA sem apagar nada (transação desfeita); decidir a retenção antes.
O gatilho também é removido aqui (idempotente). Gerado por build_plat.py (não editar).
*/
begin;

set local lock_timeout = '5s';

drop trigger if exists on_auth_user_created_platform on auth.users;

do $rb$
begin
  if exists (select 1 from public.user_age_profile) or exists (select 1 from public.user_age_event)
     or exists (select 1 from public.platform_legal_acceptance) or exists (select 1 from public.platform_legal_event)
     or exists (select 1 from public.platform_legal_document) then
    raise exception 'ROLLBACK 5413/5414: há registros de idade, aceite ou documento; nada foi removido (transação desfeita). Decidir a retenção antes.';
  end if;
end
$rb$;
""" + b14.rollback_b_functions() + """drop function public.platform_require_adult(uuid);
drop function public.admin_correct_user_birth_month(uuid, integer, integer, text);
drop function public.accept_my_platform_documents(text, text);
drop function public.declare_my_birth_month(integer, integer);
drop function public.get_my_platform_status();
drop function public.get_published_platform_documents();
drop function public.platform_record_signup();
drop function public.platform_status_for(uuid);
drop table public.user_age_event;
drop table public.user_age_profile;
drop table public.platform_legal_event;
drop table public.platform_legal_acceptance;
drop table public.platform_legal_document;
drop function public.platform_minor_signup_open();
drop function public.platform_birth_issue(integer, integer, date);
drop function public.platform_age_band(integer);
drop function public.platform_age_years(integer, integer, date);

notify pgrst, 'reload schema';

commit;
"""


STEPS = [("PLAT_PRE_readonly.sql", "gate"), ("5413_create_platform_legal_age_foundation.sql", "write"),
         ("5414_enforce_platform_age_restrictions.sql", "write"), ("PLAT_POST_readonly.sql", "gate")]


def main():
    write("PLAT_PRE_readonly.sql", pre_sql())
    write("5414_enforce_platform_age_restrictions.sql", b14.migration())
    write("PLAT_POST_readonly.sql", post_sql())
    write("ROLLBACK_5413_A_gatilho.sql", ROLLBACK_A)
    write("ROLLBACK_5413_B_objetos.sql", rollback_b())
    steps = STEPS
    lines = ["# Cadastro geral / 5413 + 5414 — documentos gerais, perfil etário e restrições no servidor (STD-005 §3, executor v1.4). passo|arquivo|sha256|modo"]
    for i, (n, mode) in enumerate(steps, 1):
        lines.append(f"{i}|{PKG}\\{n}|{sha(os.path.join(HERE, n))}|{mode}")
    with open(os.path.join(HERE, "PLAT_MANIFEST.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print("\n".join(lines))
    print("manifesto", sha(os.path.join(HERE, "PLAT_MANIFEST.txt")))


if __name__ == "__main__":
    main()
