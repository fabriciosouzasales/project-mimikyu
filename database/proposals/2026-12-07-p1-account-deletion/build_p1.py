"""P1 — exclusão administrativa mínima (5417).

Modos:
  python -B build_p1.py install
      Gera PRE/POST da instalação, o rollback e o manifesto P1_MANIFEST.txt (PRE -> 5417 -> POST).
  python -B build_p1.py bind --fase A --usuario <username> --referencia "<ref>" --pedido-em AAAA-MM-DD --operador "<nome>" --janela-token <min>
  python -B build_p1.py bind --fase B --pedido <id> --usuario <username> --operador "<nome>"
  python -B build_p1.py bind --fase C --pedido <id> --operador "<nome>"
      Gera, em database/operations/account-deletion/bound/<pedido-ou-ref>-<fase>/ (FORA do git), o PRE (gate),
      o WRITE (chamada da função) e o POST (gate) da fase, e o manifesto; imprime o sha256 do manifesto para
      o executor. Nenhum arquivo do repositório contém dado do titular.
"""
import argparse
import hashlib
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
PKG = "database\\proposals\\2026-12-07-p1-account-deletion"
BOUND_REL = "database\\operations\\account-deletion\\bound"
FUNCS = ["p1_user_ref(uuid)", "p1_suspend_account(text, text, date, text, integer)", "p1_cancel_account_deletion(bigint, text, text)",
         "p1_purge_account_data(bigint, text, text)", "p1_complete_account_deletion(bigint, text)", "p1_purge_expired_evidence(text)"]
ROLES = ("anon", "authenticated", "service_role")


def sha(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


GUARD_MD5 = "  'evidencias_md5', md5(coalesce((select string_agg(g.id::text || '/' || coalesce(g.revoked_at::text, '-'), ',' order by g.id) from public.platform_guardian_consent g), '')),\n"


def install_pre():
    return f"""/*
P1 / 5417 — PRE da instalação, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_p1.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'objetos_ausentes', to_regclass('public.account_deletion_request') is null and to_regprocedure('public.p1_purge_account_data(bigint, text, text)') is null,
  'evidencia_5415_presente', to_regclass('public.platform_guardian_consent') is not null,
  'evidencia_ainda_em_cascata', coalesce((select c.confdeltype = 'c' from pg_catalog.pg_constraint c where c.conrelid = 'public.platform_guardian_consent'::regclass and c.conname = 'fk_platform_guardian_consent_minor'), false),
  'operador_ignora_rls', coalesce((select r.rolbypassrls from pg_catalog.pg_roles r where r.rolname = current_user), false),
{GUARD_MD5}  'contas', (select count(*) from auth.users)
) as p1_pre;
"""


def install_post():
    no_exec = " and ".join(f"not has_function_privilege('{r}', 'public.{f}'::regprocedure, 'EXECUTE')" for f in FUNCS for r in ROLES)
    plain = " and ".join(f"coalesce((select not p.prosecdef and p.proconfig = array['search_path=\"\"'] from pg_catalog.pg_proc p where p.oid = 'public.{f}'::regprocedure), false)" for f in FUNCS)
    return f"""/*
P1 / 5417 — POST da instalação, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_p1.py (não editar).
*/

select jsonb_build_object(
  'executor', current_user,
  'tabela_protegida', coalesce((select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.account_deletion_request'::regclass), false) and not exists (select 1 from pg_catalog.pg_policies p where p.schemaname = 'public' and p.tablename = 'account_deletion_request') and not has_table_privilege('authenticated', 'public.account_deletion_request'::regclass, 'SELECT') and not has_table_privilege('service_role', 'public.account_deletion_request'::regclass, 'SELECT'),
  'sem_pedidos', not exists (select 1 from public.account_deletion_request),
  'evidencia_sobrevive_a_conta', coalesce((select c.confdeltype = 'n' from pg_catalog.pg_constraint c where c.conrelid = 'public.platform_guardian_consent'::regclass and c.conname = 'fk_platform_guardian_consent_minor'), false),
  'funcoes_so_operador', {no_exec},
  'funcoes_sem_privilegio_elevado', {plain},
{GUARD_MD5}  'contas', (select count(*) from auth.users)
) as p1_post;
"""


ROLLBACK = """/*
P1 / 5417 — ROLLBACK (fora do manifesto; só com autorização expressa). Só sem pedidos e sem evidência já
desvinculada de conta; com dados, PARA sem alterar nada. Gerado por build_p1.py (não editar).
*/
begin;

set local lock_timeout = '5s';

do $rb$
begin
  if exists (select 1 from public.account_deletion_request)
     or exists (select 1 from public.platform_guardian_consent g where g.minor_user_id is null or g.minor_user_ref is not null) then
    raise exception 'ROLLBACK 5417: há pedidos ou evidências de contas encerradas; nada foi alterado.';
  end if;
end
$rb$;

drop function public.p1_purge_expired_evidence(text);
drop function public.p1_complete_account_deletion(bigint, text);
drop function public.p1_purge_account_data(bigint, text, text);
drop function public.p1_cancel_account_deletion(bigint, text, text);
drop function public.p1_suspend_account(text, text, date, text, integer);
drop function public.p1_user_ref(uuid);
drop table public.account_deletion_request;

alter table public.platform_guardian_consent drop constraint fk_platform_guardian_consent_minor;
alter table public.platform_guardian_consent
  drop constraint chk_platform_guardian_consent_subject,
  drop constraint chk_platform_guardian_consent_ref,
  drop column minor_user_ref,
  drop column account_closed_at,
  drop column retain_until,
  alter column minor_user_id set not null,
  add constraint fk_platform_guardian_consent_minor foreign key (minor_user_id)
    references auth.users (id) on update restrict on delete cascade;

notify pgrst, 'reload schema';

commit;
"""

INSTALL_STEPS = [("P1_PRE_readonly.sql", "gate"), ("5417_account_deletion_procedure.sql", "write"), ("P1_POST_readonly.sql", "gate")]


def install():
    write(os.path.join(HERE, "P1_PRE_readonly.sql"), install_pre())
    write(os.path.join(HERE, "P1_POST_readonly.sql"), install_post())
    write(os.path.join(HERE, "ROLLBACK_5417.sql"), ROLLBACK)
    lines = ["# P1 / 5417 — exclusão administrativa mínima (STD-005 §3, executor v1.4). passo|arquivo|sha256|modo"]
    for i, (n, m) in enumerate(INSTALL_STEPS, 1):
        lines.append(f"{i}|{PKG}\\{n}|{sha(os.path.join(HERE, n))}|{m}")
    write(os.path.join(HERE, "P1_MANIFEST.txt"), "\n".join(lines) + "\n")
    print("\n".join(lines))
    print("manifesto", sha(os.path.join(HERE, "P1_MANIFEST.txt")))


# ------------------------------------------------------------------ fases por conta (arquivos fora do git)

def lit(s):
    return "'" + s.replace("'", "''") + "'"


def check_text(value, name, lo, hi, pattern=None):
    if value is None or not (lo <= len(value.strip()) <= hi) or (pattern and not re.fullmatch(pattern, value)):
        sys.exit(f"parâmetro inválido: {name}")
    return value.strip()


def phase_files(a):
    if a.fase == "A":
        u = check_text(a.usuario, "--usuario", 3, 20, r"[a-z0-9_]{3,20}")
        ref = check_text(a.referencia, "--referencia", 3, 200)
        day = check_text(a.pedido_em, "--pedido-em", 10, 10, r"\d{4}-\d{2}-\d{2}")
        op = check_text(a.operador, "--operador", 2, 80)
        win = int(a.janela_token or 0)
        if not 60 <= win <= 10080:
            sys.exit("--janela-token: minutos ≥ validade do token de acesso do projeto (60 a 10080)")
        who = f"(select up.id from public.user_profile up where up.username = {lit(u)})"
        pre = f"""select jsonb_build_object(
  'executor', current_user,
  'conta_encontrada', exists (select 1 from public.user_profile up where up.username = {lit(u)}),
  'nao_administrador', not exists (select 1 from public.admin_user a where a.id = {who}),
  'sem_pedido_aberto', not exists (select 1 from public.account_deletion_request r where r.user_id = {who} and r.status in ('SUSPENDED', 'PURGED')),
  'alvo_md5', md5(coalesce({who}::text, ''))
) as fase_a_pre;
"""
        write_sql = f"""begin;
set local lock_timeout = '5s';
select public.p1_suspend_account({lit(u)}, {lit(ref)}, date {lit(day)}, {lit(op)}, {win});
commit;
"""
        post = f"""select jsonb_build_object(
  'executor', current_user,
  'pedido_suspenso', exists (select 1 from public.account_deletion_request r where r.user_id = {who} and r.status = 'SUSPENDED'),
  'acesso_bloqueado', coalesce((select u.banned_until > now() from auth.users u where u.id = {who}), false),
  'sem_sessoes', not exists (select 1 from auth.sessions s where s.user_id = {who}),
  'pedido_id', (select r.id from public.account_deletion_request r where r.user_id = {who} and r.status = 'SUSPENDED'),
  'alvo_md5', md5(coalesce({who}::text, ''))
) as fase_a_post;
"""
        tag = re.sub(r"[^A-Za-z0-9_-]", "_", ref)[:40] + "-A"
    else:
        pid = int(a.pedido)
        op = check_text(a.operador, "--operador", 2, 80)
        req = f"(select r.user_id from public.account_deletion_request r where r.id = {pid})"
        if a.fase == "B":
            u = check_text(a.usuario, "--usuario", 3, 20, r"[a-z0-9_]{3,20}")
            pre = f"""select jsonb_build_object(
  'executor', current_user,
  'pedido_suspenso', exists (select 1 from public.account_deletion_request r where r.id = {pid} and r.status = 'SUSPENDED'),
  'usuario_confere', exists (select 1 from public.user_profile up where up.id = {req} and up.username = {lit(u)}),
  'janela_cumprida', coalesce((select now() >= r.suspended_at + make_interval(mins => r.token_window_minutes) from public.account_deletion_request r where r.id = {pid}), false),
  'acesso_bloqueado', coalesce((select u.banned_until > now() from auth.users u where u.id = {req}), false),
  'colecoes', (select count(*) from public.collection c where c.owner_user_id = {req}),
  'exemplares', (select count(*) from public.physical_card p join public.inventory i on i.id = p.inventory_id where i.owner_user_id = {req}),
  'terceiros_acabamentos_a_reatribuir', (select count(*) from public.collection_master_set_finish f join public.collection c on c.id = f.collection_id where f.adopted_by_user_id = {req} and c.owner_user_id <> {req}),
  'alvo_md5', md5(coalesce({req}::text, ''))
) as fase_b_pre;
"""
            write_sql = f"""begin;
set local lock_timeout = '5s';
select public.p1_purge_account_data({pid}, {lit(u)}, {lit(op)});
commit;
"""
            post = f"""select jsonb_build_object(
  'executor', current_user,
  'pedido_expurgado', exists (select 1 from public.account_deletion_request r where r.id = {pid} and r.status = 'PURGED'),
  'sem_inventario', not exists (select 1 from public.inventory i where i.owner_user_id = {req}),
  'sem_colecoes', not exists (select 1 from public.collection c where c.owner_user_id = {req}),
  'acesso_bloqueado', coalesce((select u.banned_until > now() from auth.users u where u.id = {req}), false),
  'storage_pendente', (select count(*) from storage.objects o where o.owner = {req} or o.owner_id = {req}::text),
  'alvo_md5', md5(coalesce({req}::text, ''))
) as fase_b_post;
"""
        elif a.fase == "C":
            pre = f"""select jsonb_build_object(
  'executor', current_user,
  'pedido_expurgado', exists (select 1 from public.account_deletion_request r where r.id = {pid} and r.status = 'PURGED'),
  'auth_removida', not exists (select 1 from auth.users u where u.id = {req}),
  'storage_vazio', not exists (select 1 from storage.objects o where o.owner = {req} or o.owner_id = {req}::text)
) as fase_c_pre;
"""
            write_sql = f"""begin;
set local lock_timeout = '5s';
select public.p1_complete_account_deletion({pid}, {lit(op)});
commit;
"""
            post = f"""select jsonb_build_object(
  'executor', current_user,
  'pedido_concluido', exists (select 1 from public.account_deletion_request r where r.id = {pid} and r.status = 'COMPLETED' and r.user_id is null)
) as fase_c_post;
"""
        else:
            sys.exit("fase inválida")
        tag = f"pedido{pid}-{a.fase}"
    return tag, pre, write_sql, post


def bind(a):
    tag, pre, write_sql, post = phase_files(a)
    rel = f"{BOUND_REL}\\{tag}"
    absdir = os.path.join(REPO, *rel.split("\\"))
    files = [(f"{tag}_PRE_readonly.sql", pre, "gate"), (f"{tag}_WRITE.sql", write_sql, "write"), (f"{tag}_POST_readonly.sql", post, "gate")]
    lines = [f"# P1 — fase {a.fase} ({tag}). Gerado por build_p1.py bind; fora do git. passo|arquivo|sha256|modo"]
    for i, (n, text, mode) in enumerate(files, 1):
        write(os.path.join(absdir, n), f"/* P1 fase {a.fase} — {mode}. Gerado por build_p1.py (não editar). */\n\n" + text)
        lines.append(f"{i}|{rel}\\{n}|{sha(os.path.join(absdir, n))}|{mode}")
    write(os.path.join(absdir, "MANIFEST.txt"), "\n".join(lines) + "\n")
    print("\n".join(lines))
    print("manifesto", f"{rel}\\MANIFEST.txt", sha(os.path.join(absdir, "MANIFEST.txt")))


def main(argv=None):
    p = argparse.ArgumentParser()
    p.add_argument("modo", choices=["install", "bind"])
    p.add_argument("--fase", choices=["A", "B", "C"])
    p.add_argument("--usuario")
    p.add_argument("--referencia")
    p.add_argument("--pedido-em", dest="pedido_em")
    p.add_argument("--pedido")
    p.add_argument("--operador")
    p.add_argument("--janela-token", dest="janela_token")
    a = p.parse_args(argv)
    if a.modo == "install":
        install()
    else:
        bind(a)


if __name__ == "__main__":
    main()
