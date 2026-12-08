"""CI-02A — gera CI02A_POST_readonly.sql (com o md5 de cada corpo de função da 5419) e CI02A_MANIFEST.txt.

Determinístico: lê 5419_create_trade_availability_foundation.sql e CI02A_PRE_readonly.sql desta pasta.
Executar a partir desta pasta:  python build_ci02a.py
"""

from __future__ import annotations

import hashlib
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
MIGRATION = HERE / "5419_create_trade_availability_foundation.sql"
PRE = HERE / "CI02A_PRE_readonly.sql"
POST = HERE / "CI02A_POST_readonly.sql"
MANIFEST = HERE / "CI02A_MANIFEST.txt"
REL = r"database\proposals\2026-12-07-ci-02a-trade-availability"

# assinatura (regprocedure) → (é do titular?, nome curto)
FUNCTIONS: dict[str, bool] = {
    "public.set_my_trade_classification(uuid[], text)": True,
    "public.get_my_trade_overview()": True,
    "public.get_my_trade_candidates(text, uuid, integer)": True,
    "public.get_my_trade_classified(text, uuid, integer)": True,
    "public.get_my_trade_states(uuid[])": True,
    "public.get_my_trade_revocations(integer)": True,
    "public.dismiss_my_trade_revocations(uuid[])": True,
    "public.trade_availability_guard()": False,
    "public.trade_availability_revoke_on_organize()": False,
    "public.trade_copy_flags(uuid)": False,
    "public.trade_candidates(uuid, text)": False,
}

# pg_trigger.tgtype: bit 1 = por linha, 2 = BEFORE, 4 = INSERT, 8 = DELETE, 16 = UPDATE, 32 = TRUNCATE, 64 = INSTEAD.
# nome → (tabela, função, tgtype exato, argumento do gatilho ou None, com tabela de transição NEW?)
TRIGGERS = {
    "trg_trade_availability_guard": ("public.trade_availability", "public.trade_availability_guard()", 1 | 2 | 4 | 16, None, False),
    "trg_trade_revoke_on_allocation_insert": ("public.collection_allocation", "public.trade_availability_revoke_on_organize()", 4, "COLLECTION", True),
    "trg_trade_revoke_on_allocation_update": ("public.collection_allocation", "public.trade_availability_revoke_on_organize()", 16, "COLLECTION", True),
    "trg_trade_revoke_on_slot_insert": ("public.collection_layout_slot_assignment", "public.trade_availability_revoke_on_organize()", 4, "BINDER", True),
    "trg_trade_revoke_on_slot_update": ("public.collection_layout_slot_assignment", "public.trade_availability_revoke_on_organize()", 16, "BINDER", True),
}


def function_bodies(sql: str) -> dict[str, str]:
    """nome da função → prosrc (texto entre `as $fn$` e `$fn$;`, exatamente como o PostgreSQL o guarda)."""
    bodies: dict[str, str] = {}
    for m in re.finditer(r"create function (public\.[a-z_]+)\((.*?)\)\s*\nreturns.*?\nas \$fn\$(.*?)\$fn\$;", sql, re.S):
        bodies[m.group(1)] = m.group(3)
    return bodies


def md5(text: str) -> str:
    return hashlib.md5(text.encode("utf-8")).hexdigest()


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build_post(sql: str) -> str:
    bodies = function_bodies(sql)
    names = {sig.split("(")[0] for sig in FUNCTIONS}
    missing = names - set(bodies)
    if missing:
        raise SystemExit(f"corpos não encontrados na 5419: {sorted(missing)}")
    body_checks = "\n    and ".join(
        f"(select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = to_regprocedure('{sig}')) = '{md5(bodies[sig.split('(')[0]])}'"
        for sig in FUNCTIONS
    )
    titular = [s for s, own in FUNCTIONS.items() if own]
    internal = [s for s, own in FUNCTIONS.items() if not own]
    titular_list = ", ".join(f"to_regprocedure('{s}')" for s in titular)
    internal_list = ", ".join(f"to_regprocedure('{s}')" for s in internal)
    def trigger_check(name: str, tab: str, fn: str, tgtype: int, arg: str | None, newtable: bool) -> str:
        args = (
            f"t.tgnargs = 1 and t.tgargs = convert_to('{arg}', 'UTF8') || '\\x00'::bytea"
            if arg else "t.tgnargs = 0"
        )
        trans = "t.tgnewtable is not null and t.tgoldtable is null" if newtable else "t.tgnewtable is null and t.tgoldtable is null"
        return (
            f"exists (select 1 from pg_catalog.pg_trigger t where t.tgname = '{name}' and t.tgrelid = '{tab}'::regclass"
            f" and t.tgfoid = to_regprocedure('{fn}') and t.tgtype = {tgtype} and t.tgenabled = 'O'"
            f" and {args} and {trans} and t.tgattr = ''::int2vector)"
        )

    trigger_checks = "\n    and ".join(trigger_check(n, *spec) for n, spec in TRIGGERS.items())
    return f"""/*
5419 — POST, SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_ci02a.py (não editar).
Todo booleano do topo precisa ser true; as chaves *_md5 precisam ser iguais às do PRE.
*/

select jsonb_build_object(
  'executor', current_user,
  'tabelas_com_rls_sem_politica',
    (select count(*) from pg_catalog.pg_class c
      where c.oid in (to_regclass('public.trade_availability'), to_regclass('public.trade_availability_revocation'))
        and c.relrowsecurity) = 2
    and not exists (select 1 from pg_catalog.pg_policy p
                     where p.polrelid in (to_regclass('public.trade_availability'), to_regclass('public.trade_availability_revocation'))),
  'tabelas_sem_privilegio_cliente',
    not has_table_privilege('anon', 'public.trade_availability', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
    and not has_table_privilege('authenticated', 'public.trade_availability', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
    and not has_table_privilege('anon', 'public.trade_availability_revocation', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
    and not has_table_privilege('authenticated', 'public.trade_availability_revocation', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER'),
  'cascata_com_o_exemplar',
    (select count(*) from pg_catalog.pg_constraint k
      where k.contype = 'f' and k.confrelid = 'public.physical_card'::regclass and k.confdeltype = 'c'
        and k.conrelid in (to_regclass('public.trade_availability'), to_regclass('public.trade_availability_revocation'))) = 2,
  'funcoes_do_titular',
    (select count(*) from pg_catalog.pg_proc q
      where q.oid in ({titular_list})
        and q.prosecdef and q.proconfig @> array['search_path=""']
        and has_function_privilege('authenticated', q.oid, 'EXECUTE')
        and not has_function_privilege('anon', q.oid, 'EXECUTE')) = {len(titular)},
  'funcoes_internas_fechadas',
    (select count(*) from pg_catalog.pg_proc q
      where q.oid in ({internal_list})
        and q.proconfig @> array['search_path=""']
        and not has_function_privilege('authenticated', q.oid, 'EXECUTE')
        and not has_function_privilege('anon', q.oid, 'EXECUTE')) = {len(internal)},
  'corpos_conferem',
    {body_checks},
  'gatilhos',
    {trigger_checks},
  'sem_gatilho_novo_no_exemplar',
    not exists (select 1 from pg_catalog.pg_trigger t where t.tgrelid = 'public.physical_card'::regclass
                 and not t.tgisinternal and t.tgname like 'trg\\_trade\\_%'),
  'sem_dados',
    not exists (select 1 from public.trade_availability) and not exists (select 1 from public.trade_availability_revocation),
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true),
  'gatilhos_organizacao_md5', md5(coalesce((
    select string_agg(t.tgrelid::regclass::text || '/' || t.tgname || '/' || t.tgenabled::text, ',' order by t.tgrelid::regclass::text, t.tgname)
      from pg_catalog.pg_trigger t
     where t.tgrelid in ('public.collection_allocation'::regclass, 'public.collection_layout_slot_assignment'::regclass)
       and not t.tgisinternal and t.tgname not like 'trg\\_trade\\_%'), '')),
  'gatilhos_exemplar_md5', md5(coalesce((
    select string_agg(t.tgname || '/' || t.tgenabled::text, ',' order by t.tgname)
      from pg_catalog.pg_trigger t
     where t.tgrelid = 'public.physical_card'::regclass and not t.tgisinternal), '')),
  'exemplares', (select count(*) from public.physical_card),
  'alocacoes', (select count(*) from public.collection_allocation),
  'bolsos_ocupados', (select count(*) from public.collection_layout_slot_assignment)
) as ci02a_post;
"""


def main() -> None:
    sql = MIGRATION.read_text(encoding="utf-8")
    if "\r" in sql:
        raise SystemExit("5419 com CRLF: o prosrc no banco não teria o mesmo md5 do arquivo — normalizar para LF")
    POST.write_text(build_post(sql), encoding="utf-8", newline="\n")
    lines = [
        "# CI-02A / 5419 — fundação da disponibilidade de exemplares (STD-005 §3, executor v1.4). passo|arquivo|sha256|modo",
        f"1|{REL}\\{PRE.name}|{sha256(PRE)}|gate",
        f"2|{REL}\\{MIGRATION.name}|{sha256(MIGRATION)}|write",
        f"3|{REL}\\{POST.name}|{sha256(POST)}|gate",
    ]
    MANIFEST.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"POST e manifesto gerados; manifesto sha256 {sha256(MANIFEST)}")


if __name__ == "__main__":
    main()
