"""CI-01B-3a — alcance "Todo o Brasil" (COUNTRY). Gera a 5412, o rollback, PRE/POST e o manifesto a partir
do texto CANÔNICO da 5409 (database/schema), para que a função recriada seja idêntica à implantada exceto
pela lista de alcances aceitos.

Executar nesta pasta: python -B build_ci01b3a.py
"""
import hashlib
import os

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SRC_5409 = os.path.join(REPO, "database", "schema", "5409_create_network_participation_foundation.sql")
REL = "database\\proposals\\2026-12-07-ci-01b-3a-country-reach\\"

OLD_LIST = "('NEIGHBORHOOD', 'CITY', 'REGION', 'STATE')"
NEW_LIST = "('NEIGHBORHOOD', 'CITY', 'REGION', 'STATE', 'COUNTRY')"
SIG = "public.save_my_network_profile(p_nickname text, p_reach text)"
CONSTRAINT = "chk_network_participation_reach"


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def write(name, text):
    with open(os.path.join(HERE, name), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def sha(name):
    with open(os.path.join(HERE, name), "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def save_block_5409():
    s = read(SRC_5409)
    i = s.index(f"create function {SIG}")
    j = s.index("$fn$;", i) + len("$fn$;")
    return s[i:j]


def body(block):
    return block[block.index("$fn$") + 4 : block.rindex("$fn$")]


def md5(text):
    return hashlib.md5(text.encode("utf-8")).hexdigest()


OLD_BLOCK = save_block_5409()
assert OLD_BLOCK.count(OLD_LIST) == 1, "lista de alcances da 5409 não encontrada exatamente uma vez"
NEW_BLOCK = OLD_BLOCK.replace(OLD_LIST, NEW_LIST)
OLD_BODY_MD5 = md5(body(OLD_BLOCK))
NEW_BODY_MD5 = md5(body(NEW_BLOCK))

# Estado dos perfis existentes (sem dado pessoal na saída: só a impressão), comparado PRE × POST pelo executor.
PERFIS_MD5 = (
    "(select md5(coalesce(string_agg(p.user_id::text || '/' || p.status || '/' || coalesce(p.reach, '-') || '/' || p.nickname_key,"
    " ',' order by p.user_id), '')) from public.network_participation p)"
)
FN = "'public.save_my_network_profile(text, text)'::regprocedure"


def migration():
    return f"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5412 - Alcance "Todo o Brasil" (COUNTRY) na participação da Rede
Versão......: 1.0 (2026-12-07, CI-01B-3a, rodada A — PROPOSTA, NÃO EXECUTADA)
Contrato....: CI-01 §15.1 D-03 (emenda: COUNTRY é o maior alcance; ordem bairro < cidade < região < estado <
              Brasil; entre dois participantes vale o menor — regra aplicada só no CI-04).
Escopo......: (1) amplia a restrição {CONSTRAINT} com 'COUNTRY'; (2) recria save_my_network_profile com o
              MESMO corpo da 5409, mudando só a lista de alcances aceitos (gerado pelo build_ci01b3a.py a partir
              de database/schema/5409). CREATE OR REPLACE preserva dono e permissões. Nada mais muda:
              network_effective_reach só trata o bairro; descoberta segue fechada; nenhum perfil é alterado.
Execução....: executor STD-005, manifesto CI01B3A_MANIFEST.txt (PRE → 5412 → POST).
================================================================
*/

begin;

set local lock_timeout = '5s';

-- (1) restrição: um único ALTER (sem janela sem restrição). Linhas existentes continuam válidas.
alter table public.network_participation
  drop constraint {CONSTRAINT},
  add constraint {CONSTRAINT} check (reach in {NEW_LIST});

-- (2) validação do titular: mesmo corpo da 5409, com 'COUNTRY' na lista aceita.
{NEW_BLOCK.replace("create function", "create or replace function", 1)}

commit;
"""


def rollback():
    return f"""/*
ROLLBACK da 5412 (CI-01B-3a). Só é seguro enquanto nenhum perfil usar 'COUNTRY': se houver, para sem alterar
nada (decisão do proprietário antes de qualquer mudança de perfil). Restaura a restrição e o corpo da 5409.
*/

begin;

set local lock_timeout = '5s';

do $rb$
begin
  if exists (select 1 from public.network_participation p where p.reach = 'COUNTRY') then
    raise exception 'ROLLBACK 5412 STOP: existem perfis com alcance COUNTRY';
  end if;
end
$rb$;

alter table public.network_participation
  drop constraint {CONSTRAINT},
  add constraint {CONSTRAINT} check (reach in {OLD_LIST});

{OLD_BLOCK.replace("create function", "create or replace function", 1)}

commit;
"""


def common():
    return [
        ("executor", "current_user"),
        ("descoberta_fechada", "coalesce(not public.network_discovery_open(), false)"),
        ("participacoes", "(select count(*) from public.network_participation)"),
        ("perfis_md5", PERFIS_MD5),
        ("seguranca_da_funcao", f"coalesce((select p.prosecdef and p.proconfig = array['search_path=\"\"'] from pg_catalog.pg_proc p where p.oid = {FN}), false)"),
        ("permissoes_da_funcao", f"coalesce(has_function_privilege('authenticated', {FN}, 'EXECUTE') and not has_function_privilege('anon', {FN}, 'EXECUTE'), false)"),
    ]


CONDEF = (
    "(select pg_catalog.pg_get_constraintdef(c.oid) from pg_catalog.pg_constraint c"
    f" where c.conrelid = 'public.network_participation'::regclass and c.conname = '{CONSTRAINT}')"
)


def gate(name, title, extra):
    pairs = common() + extra
    body_ = ",\n  ".join(f"'{k}', {v}" for k, v in pairs)
    return f"/*\nCI-01B-3a / 5412 — {title}, SOMENTE LEITURA (um SELECT, modo gate). Só contagens, booleanos e impressões.\n*/\n\nselect jsonb_build_object(\n  {body_}\n) as {name};\n"


def pre():
    return gate("ci01b3a_pre", "PRE", [
        ("restricao_5409", f"coalesce({CONDEF} like '%NEIGHBORHOOD%' and {CONDEF} like '%STATE%' and {CONDEF} not like '%COUNTRY%', false)"),
        ("funcao_5409_intacta", f"coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = {FN}) = '{OLD_BODY_MD5}', false)"),
        ("sem_country", "not exists (select 1 from public.network_participation p where p.reach = 'COUNTRY')"),
    ])


def post():
    return gate("ci01b3a_post", "POST", [
        ("restricao_com_country", f"coalesce({CONDEF} like '%NEIGHBORHOOD%' and {CONDEF} like '%CITY%' and {CONDEF} like '%REGION%' and {CONDEF} like '%STATE%' and {CONDEF} like '%COUNTRY%', false)"),
        ("restricao_validada", "coalesce((select c.convalidated from pg_catalog.pg_constraint c where c.conrelid = 'public.network_participation'::regclass"
                               f" and c.conname = '{CONSTRAINT}'), false)"),
        ("funcao_5412", f"coalesce((select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = {FN}) = '{NEW_BODY_MD5}', false)"),
        ("alcance_efetivo_country", "coalesce(public.network_effective_reach('COUNTRY', null::text, false) = 'COUNTRY', false)"),
    ])


def main():
    write("5412_add_country_network_reach.sql", migration())
    write("ROLLBACK_5412.sql", rollback())
    write("CI01B3A_PRE_readonly.sql", pre())
    write("CI01B3A_POST_readonly.sql", post())
    steps = [("CI01B3A_PRE_readonly.sql", "gate"), ("5412_add_country_network_reach.sql", "write"), ("CI01B3A_POST_readonly.sql", "gate")]
    lines = ["# CI-01B-3a / 5412 — alcance COUNTRY (STD-005 §3, executor v1.4). passo|arquivo|sha256|modo"]
    lines += [f"{i}|{REL}{n}|{sha(n)}|{m}" for i, (n, m) in enumerate(steps, 1)]
    write("CI01B3A_MANIFEST.txt", "\n".join(lines) + "\n")
    for n in ("5412_add_country_network_reach.sql", "ROLLBACK_5412.sql", "CI01B3A_PRE_readonly.sql", "CI01B3A_POST_readonly.sql", "CI01B3A_MANIFEST.txt"):
        print(n, sha(n))
    print("md5 corpo 5409:", OLD_BODY_MD5, "· md5 corpo 5412:", NEW_BODY_MD5)


if __name__ == "__main__":
    main()
