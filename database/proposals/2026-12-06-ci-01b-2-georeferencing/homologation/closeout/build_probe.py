"""CI-01B-2 / Gate 5B-C — SONDAGEM prévia do LIVE, somente leitura (CI-01B-2-GATE5B-C-CLOSEOUT-PREFLIGHT-01).

Responde, ANTES de existir a conta TEST: há impedimento conhecido no LIVE que torne inviável encerrá-la?
Reusa os fragmentos auditados de build_closeout.py (fecho, visibilidade, privilégios, lista autorizada) sem
alterá-lo. Não depende de conta, não recebe parâmetro, não devolve dado de titular (só contagens, booleanos e
nomes técnicos de tabela/coluna/gatilho).

Executar nesta pasta: python -B build_probe.py   → CLOSEOUT_PROBE_readonly.sql e CLOSEOUT_PROBE_MANIFEST.txt
"""
import os
import re
import sys

import build_closeout as bc

HERE = os.path.dirname(os.path.abspath(__file__))
# v2 (CI-01B-2-CLOSEOUT-LIVE-COMPATIBILITY-CORRECTION-01). A v1 (CLOSEOUT_PROBE_readonly.sql / CLOSEOUT_PROBE_MANIFEST.txt)
# foi executada em run-20261207T012121Z (STOP) e fica intocada como evidência histórica.
PROBE = "CLOSEOUT_PROBE_2_readonly.sql"
MANIFEST = "CLOSEOUT_PROBE_2_MANIFEST.txt"
PROBE_V1 = {"CLOSEOUT_PROBE_readonly.sql": "5b5251ba1fc10c60ab8501a8c4228f72ea4bab6921d5663906ed337091eadb51",
            "CLOSEOUT_PROBE_MANIFEST.txt": "e7267ac09a76a23891ef7813e2bce348bc045831512c27bb5d31c8e74bc65019"}
ACTIVITY = "CLOSEOUT_ACTIVITY_readonly.sql"
ACTIVITY_MANIFESTS = ["CLOSEOUT_ACTIVITY_1_MANIFEST.txt", "CLOSEOUT_ACTIVITY_2_MANIFEST.txt"]


def required_columns():
    """Tabelas e colunas que IDENT/PRE/WRITE/POST usam diretamente (se faltar uma, o encerramento falha)."""
    cols = set()
    text = " ".join(e for _, e in bc.guards("U", "I")) + " " + " ".join(e for _, e in bc.GLOBAL_INVARIANTS)
    # análise por subconsulta: "from <tabela> <alias> where <condições>"
    for m in re.finditer(r"from ([a-z_0-9]+\.[a-z_0-9]+) (\w+) where (.*?)\)", text):
        t, a, cond = m.groups()
        for c in re.findall(rf"\b{a}\.([a-z_0-9]+)\b", cond):
            cols.add((t, c))
    extra = [
        ("auth.users", "id"), ("auth.users", "created_at"), ("auth.users", "last_sign_in_at"),
        ("public.user_profile", "id"), ("public.user_profile", "username"),
        ("public.inventory", "id"), ("public.inventory", "owner_user_id"),
        ("public.v1_13_barrier_state", "mode"), ("public.v1_13_barrier_state", "id"),
        ("public.collector_postal_check", "attempts"), ("public.collector_postal_check", "result"),
        ("public.collector_postal_check", "checked_at"), ("public.collector_postal_check", "municipality_code"),
    ]
    for t, c in extra:
        cols.add((t, c))
    for alias, table in (("l", "public.collector_location"), ("k", "public.collector_postal_check"), ("n", "public.network_participation")):
        for c in re.findall(rf"\b{alias}\.([a-z_0-9]+)\b", bc.outros("X")):
            cols.add((table, c))
    return sorted(cols)


def sql_array(items):
    return "array[" + ", ".join("'" + i.replace("'", "''") + "'" for i in items) + "]::text[]"


def probe_sql():
    allow = sql_array(sorted(bc.ALLOWLIST))
    minimo = sql_array(bc.MINIMO)
    cols = required_columns()
    values = ", ".join(f"('{t}', '{c}')" for t, c in cols)
    ausentes = (
        "(select coalesce(jsonb_agg(v.t || '.' || v.c order by v.t, v.c), '[]'::jsonb)"
        f" from (values {values}) v(t, c)"
        " where not exists (select 1 from pg_catalog.pg_attribute a"
        " where a.attrelid = to_regclass(v.t) and a.attname = v.c and a.attnum > 0 and not a.attisdropped))"
    )
    leitura = (
        "(select coalesce(jsonb_agg(v.t order by v.t), '[]'::jsonb) from (select distinct x.t from"
        f" (values {values}) x(t, c)) v where coalesce(not has_table_privilege(to_regclass(v.t)::oid, 'SELECT'), true))"
    )
    fecho_fora = f"(select coalesce(jsonb_agg(f.k order by f.k collate \"C\"), '[]'::jsonb) from {bc.FECHO_KEYS} f where not (f.k = any({allow})))"
    pairs = [
        ("executor", "current_user"),
        ("barreira_5389_modo", "(select s.mode from public.v1_13_barrier_state s where s.id = 1)"),
        ("identidades_5389", "(select count(*) from public.v1_13_barrier_identity)"),
        ("descoberta_fechada", "coalesce(not public.network_discovery_open(), false)"),
        # papel
        ("papel_superusuario", "(select case when rl.rolsuper then 'sim' else 'nao' end from pg_catalog.pg_roles rl where rl.rolname = current_user)"),
        ("papel_bypassrls", "(select case when rl.rolbypassrls then 'sim' else 'nao' end from pg_catalog.pg_roles rl where rl.rolname = current_user)"),
        ("visibilidade_total", bc.VISIBILIDADE),
        ("pode_excluir_conta", bc.PRIVS),
        # catálogo e fecho
        ("catalogo_visivel", "coalesce((select count(*) from pg_catalog.pg_constraint c where c.contype = 'f' and c.confrelid = 'auth.users'::regclass) > 0, false)"),
        ("fecho_legivel", bc.FECHO_LEGIVEL),
        ("raiz_simples", bc.RAIZ_SIMPLES),
        ("fecho_arestas", f"(select count(*) from {bc.FECHO_KEYS} f)"),
        ("fecho_md5", bc.FECHO_MD5),
        ("fecho_fora_da_lista", fecho_fora),
        ("fecho_autorizado", f"coalesce(not exists (select 1 from {bc.FECHO_KEYS} f where not (f.k = any({allow}))), false)"),
        ("fecho_minimo", f"coalesce((select count(*) from {bc.FECHO_KEYS} f where f.k = any({minimo})) = {len(bc.MINIMO)}, false)"),
        ("lista_nao_presente", f"(select coalesce(jsonb_agg(l.k order by l.k collate \"C\"), '[]'::jsonb) from unnest({allow}) l(k) where l.k not in (select f.k from {bc.FECHO_KEYS} f))"),
        ("auth_tabelas_oauth_webauthn", "(select coalesce(jsonb_agg(c.relname::text order by c.relname), '[]'::jsonb) from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace where n.nspname = 'auth' and c.relkind in ('r', 'p') and (c.relname like 'oauth%' or c.relname like 'webauthn%'))"),
        # estruturas que os modelos usam
        ("colunas_ausentes", ausentes),
        ("colunas_presentes", f"coalesce(jsonb_array_length({ausentes}) = 0, false)"),
        ("tabelas_sem_leitura", leitura),
        ("tabelas_legiveis", f"coalesce(jsonb_array_length({leitura}) = 0, false)"),
        # marcador da futura conta
        ("marcador_disponivel", f"coalesce(not exists (select 1 from public.user_profile p where p.username = '{bc.USERNAME}'), false)"),
        ("marcador_nao_reservado", f"coalesce(not exists (select 1 from public.reserved_username r2 where r2.username = '{bc.USERNAME}'), false)"),
        ("mais_de_uma_conta", "coalesce((select count(*) from auth.users) > 1, false)"),
        # F1 (encerramento só é possível com histórico F1 vazio para o inventário TEST)
        ("f1_sem_captura_ativa", "coalesce(not exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture' and j.active), false)"),
    ]
    body = ",\n  ".join(f"'{k}', {v}" for k, v in pairs)
    head = (
        "/*\n"
        "CI-01B-2 / Gate 5B-C — SONDAGEM v2 prévia do LIVE, SOMENTE LEITURA (um SELECT, modo gate). PROPOSTA — NÃO EXECUTADA.\n"
        "Barreira 5389 informativa (OPEN é o estado canônico da V1-13); descoberta da Rede obrigatoriamente fechada.\n"
        "Roda ANTES de existir a conta TEST; não recebe parâmetro; não devolve dado de titular (contagens, booleanos e\n"
        "nomes técnicos). PASS = nenhuma incompatibilidade conhecida. Booleanos falsos → STOP ou INCONCLUSIVE conforme\n"
        "README §19 (Sondagem). PASS não prova compilação dos modelos, DELETE real em auth.users, atomicidade, ausência\n"
        "de corrida, nem a viabilidade futura se o catálogo mudar ou a captura F1 for ativada.\n"
        "*/\n\n"
    )
    return head + "select jsonb_build_object(\n  " + body + "\n) as ci01b2_closeout_probe;\n"


def activity_sql():
    """Recuperação (N2): há backend do WRITE ainda vivo, em qualquer estado? Só contagens e booleanos; nenhum texto
    de consulta, usuário ou endereço sai daqui. Usado só quando o resultado do WRITE é desconhecido.
    Marcadores dentro dos primeiros 1024 bytes (track_activity_query_size padrão): o título do cabeçalho do WRITE
    (arquivo enviado inteiro) e o início do bloco (se a CLI enviar instrução por instrução)."""
    pairs = [
        ("executor", "current_user"),
        ("barreira_5389_modo", "(select s.mode from public.v1_13_barrier_state s where s.id = 1)"),
        ("identidades_5389", "(select count(*) from public.v1_13_barrier_identity)"),
        ("atividade_visivel", "coalesce((select rl.rolsuper from pg_catalog.pg_roles rl where rl.rolname = current_user)"
                              " or pg_has_role(current_user, 'pg_read_all_stats', 'member'), false)"),
        ("consultas_ocultas", "(select count(*) from pg_catalog.pg_stat_activity a where a.pid <> pg_backend_pid()"
                              " and a.backend_type = 'client backend' and a.query = '<insufficient privilege>')"),
        ("sem_consulta_oculta", "coalesce(not exists (select 1 from pg_catalog.pg_stat_activity a where a.pid <> pg_backend_pid()"
                                " and a.backend_type = 'client backend' and a.query = '<insufficient privilege>'), false)"),
        ("backends_do_write", "(select count(*) from pg_catalog.pg_stat_activity a where a.pid <> pg_backend_pid()"
                              " and (a.query like '%WRITE: encerramento administrativo da conta TEST%' or a.query like '%do $closeout$%'))"),
        ("sem_backend_do_write", "coalesce(not exists (select 1 from pg_catalog.pg_stat_activity a where a.pid <> pg_backend_pid()"
                                 " and (a.query like '%WRITE: encerramento administrativo da conta TEST%' or a.query like '%do $closeout$%')), false)"),
        ("ociosos_em_transacao", "(select count(*) from pg_catalog.pg_stat_activity a where a.pid <> pg_backend_pid()"
                                 " and a.state like 'idle in transaction%')"),
    ]
    body = ",\n  ".join(f"'{k}', {v}" for k, v in pairs)
    head = (
        "/*\n"
        "CI-01B-2 / Gate 5B-C — ATIVIDADE (recuperação após resultado desconhecido do WRITE), SOMENTE LEITURA (um SELECT,\n"
        "modo gate). PROPOSTA — NÃO EXECUTADA. PASS = nenhum backend com o texto do WRITE, em qualquer estado (inclusive\n"
        "idle in transaction), e visibilidade suficiente das consultas alheias. Não devolve texto de consulta nem usuário.\n"
        "*/\n\n"
    )
    return head + "select jsonb_build_object(\n  " + body + "\n) as ci01b2_closeout_activity;\n"


def main():
    with open(os.path.join(HERE, PROBE), "w", encoding="utf-8", newline="\n") as f:
        f.write(probe_sql())
    bc.manifest(os.path.join(HERE, MANIFEST),
                "CI-01B-2 / Gate 5B-C — SONDAGEM v2 prévia do LIVE, somente leitura (STD-005 §3). Antes de criar a conta TEST; execução única por autorização.",
                [(bc.REL + PROBE, "gate", os.path.join(HERE, PROBE))])
    with open(os.path.join(HERE, ACTIVITY), "w", encoding="utf-8", newline="\n") as f:
        f.write(activity_sql())
    for i, m in enumerate(ACTIVITY_MANIFESTS, 1):
        bc.manifest(os.path.join(HERE, m),
                    f"CI-01B-2 / Gate 5B-C — ATIVIDADE {i} (somente leitura): só após resultado desconhecido do WRITE, ≥ 5 min depois; nunca repetir o WRITE.",
                    [(bc.REL + ACTIVITY, "gate", os.path.join(HERE, ACTIVITY))])
    print("gerado:", PROBE, bc.sha_file(os.path.join(HERE, PROBE)))
    print("gerado:", ACTIVITY, bc.sha_file(os.path.join(HERE, ACTIVITY)))
    print("gerado:", MANIFEST, bc.sha_file(os.path.join(HERE, MANIFEST)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
