"""CI-01B-2 / Gate 5B-C — verificação estática da SONDAGEM prévia (somente leitura) + mutações.
Executar nesta pasta: python -B static_check_probe.py   (0 falhas = PASS; sem banco, sem compilação PostgreSQL).
"""
import hashlib
import os
import re
import sys

import build_closeout as bc
import build_probe as bp
import static_check_closeout as sc

HERE = os.path.dirname(os.path.abspath(__file__))
BOOL_KEYS = ["descoberta_fechada", "visibilidade_total", "pode_excluir_conta", "catalogo_visivel", "fecho_legivel", "raiz_simples",
             "fecho_autorizado", "fecho_minimo", "colunas_presentes", "tabelas_legiveis", "marcador_disponivel",
             "marcador_nao_reservado", "mais_de_uma_conta", "f1_sem_captura_ativa"]
NOT_EXISTS_KEYS = {"fecho_legivel", "raiz_simples"}  # nunca nulos
# Pacote de encerramento auditado: não pode mudar nesta rodada.
CLOSEOUT_HASHES = {
    "CLOSEOUT_IDENT_readonly.sql": "d782b73e91f2cca9c6d6841dbd6ea943856b82c0f9879afc6d26dff825016b06",
    "CLOSEOUT_IDENT_MANIFEST.txt": "49ce851c6c85a4193ea0354b03fe4837f414c28b7cc8fd137820de3e63c4dcf0",
    "CLOSEOUT_PRE_readonly.template.sql": "349ced1be2fb001f00f57ec7c82b1843b858a0701cb8cdc77a3fe5afb0c12d59",
    "CLOSEOUT_WRITE.template.sql": "bbef9aa815c15fb35ba819677c79e963b35e0345aff5e2c1307c1ed140ca2797",
    "CLOSEOUT_POST_readonly.template.sql": "ebcbebefe9f82dfd50dfb639cb9c4f23240e8f927c89e4801b4c3ea3824117bc",
    "build_closeout.py": "a4ae0b8284c7d7df6ab83e3ec224d71984a5e4a247f5f4ef1800db85af36e884",
    "static_check_closeout.py": "cd8736267ce3b1fd0f6b2ff1a121a0ade5d96a9d594aefefa095399fb03239f1",
    "test_build_closeout.py": "04660fefa0f15462b9edb6fb6a5ae508aab9ffe264dabbafa0a4b297658594f9",
}


def checks(sql):
    r = []

    def add(n, ok):
        r.append((n, bool(ok)))

    s = sc.no_literals(sc.strip(sql))
    add("SELECT único somente leitura (regra do executor)", sc.executor_readonly(sql))
    add("sem neutralizadores (true or, where false, ...)", re.search(sc.NEUTRALIZERS, s) is None)
    add("sem marcadores nem parâmetros", "<<" not in sql and "$" not in s)
    keys = sc.keys(sql)
    add("barreira 5389 informativa e descoberta fechada obrigatória",
        all(k in keys for k in ("executor", "barreira_5389_modo", "identidades_5389")) and not re.search(r"^\s*'(barreira|identidades_teste)',", sql, flags=re.M)
        and sc.key_expr(sql, "descoberta_fechada") == "coalesce(not public.network_discovery_open(), false)")
    add("sem a tabela aposentada pela 5197", "collection_master_set_scope" not in sql)
    for k in BOOL_KEYS:
        e = sc.key_expr(sql, k)
        add(f"booleano {k} presente e nunca nulo", e is not None and (e.startswith("coalesce(") and e.endswith("false)") or (k in NOT_EXISTS_KEYS and e.startswith("not exists"))))
    add("papel informado como texto (não reprova sozinho)", all((sc.key_expr(sql, k) or "").startswith("(select case when rl.") for k in ("papel_superusuario", "papel_bypassrls")))
    add("visibilidade = fragmento auditado", sc.key_expr(sql, "visibilidade_total") == bc.VISIBILIDADE)
    add("privilégios = fragmento auditado", sc.key_expr(sql, "pode_excluir_conta") == bc.PRIVS)
    add("fecho = fragmento auditado", sc.key_expr(sql, "fecho_md5") == bc.FECHO_MD5 and bc.FECHO_KEYS in (sc.key_expr(sql, "fecho_autorizado") or ""))
    lista = bp.sql_array(sorted(bc.ALLOWLIST))
    add("lista autorizada idêntica à do pacote", lista in (sc.key_expr(sql, "fecho_autorizado") or "") and lista in (sc.key_expr(sql, "fecho_fora_da_lista") or "")
        and lista in (sc.key_expr(sql, "lista_nao_presente") or "") and sql.count(lista) == 3)
    add("lista mínima idêntica à do pacote", bp.sql_array(bc.MINIMO) in (sc.key_expr(sql, "fecho_minimo") or ""))
    add("não depende da conta TEST (marcador só em not exists)",
        sql.count(f"'{bc.USERNAME}'") == 2 and all(f"not exists (select 1 from public.{t} " in sql for t in ("user_profile p", "reserved_username r2")))
    add("não devolve dado de titular", not re.search(r"(?i)\b(email|phone|raw_user_meta_data|encrypted_password|postal_code\s*,|neighborhood\s*,)", s.replace("('public.collector_location', 'postal_code')", ""))
        and not re.search(r"'[a-z_]+', \(select [a-z0-9_]+\.(id|user_id|username|owner_user_id)\b", sql))
    add("contas só como contagem", re.findall(r"from auth\.users\b[^)]*", s) == ["from auth.users) > 1, false"] or all("count(*)" in x or "> 1" in x for x in re.findall(r"select [^)]*from auth\.users", s)))
    add("colunas exigidas = as usadas pelos modelos", all(sql.count(f"('{t}', '{c}')") == 4 for t, c in bp.required_columns()))
    add("booleano f1_sem_captura_ativa exato", sc.key_expr(sql, "f1_sem_captura_ativa") == "coalesce(not exists (select 1 from cron.job j where j.jobname = 'f1-reference-daily-capture' and j.active), false)")
    add("F1: só leitura do agendamento", "from cron.job j where j.jobname = 'f1-reference-daily-capture' and j.active" in sql)
    return r


MUTATIONS = [
    ("'barreira_5389_modo', (select", "'barreira', (select", "barreira 5389 informativa"),
    ("'descoberta_fechada', coalesce(not public", "'descoberta_fechada', coalesce(true or not public", "barreira 5389 informativa e descoberta fechada"),
    ("('storage.objects', 'owner_id')", "('public.collection_master_set_scope', 'adopted_by_user_id'), ('storage.objects', 'owner_id')", "sem a tabela aposentada"),
    ("'visibilidade_total', coalesce(", "'visibilidade_total', true or coalesce(", "sem neutralizadores"),
    ("'fecho_autorizado', coalesce(", "'fecho_autorizado', (", "booleano fecho_autorizado"),
    ("'marcador_disponivel', coalesce(not exists", "'marcador_disponivel', coalesce(exists", "não depende da conta TEST"),
    ("'mais_de_uma_conta', coalesce(", "'uid', (select p.id from public.user_profile p limit 1),\n  'mais_de_uma_conta', coalesce(", "não devolve dado de titular"),
    ("'mais_de_uma_conta', coalesce(", "'contato', (select max(u.email) from auth.users u),\n  'mais_de_uma_conta', coalesce(", "não devolve dado de titular"),
    ("'auth.identities(user_id)>auth.users:c', ", "'auth.identities(user_id)>auth.users:c', 'auth.oauth_x(user_id)>auth.users:c', ", "lista autorizada idêntica"),
    ("'f1_sem_captura_ativa', coalesce(not exists", "'f1_sem_captura_ativa', coalesce(exists", "booleano f1_sem_captura_ativa"),
    (") as ci01b2_closeout_probe;", ") as ci01b2_closeout_probe from (select pg_advisory_lock(1)) q for update;", "SELECT único somente leitura"),
    ("('storage.objects', 'owner_id')", "('storage.objects', 'owner_x')", "colunas exigidas"),
    ("'papel_bypassrls', (select case", "'papel_bypassrls', coalesce((select rl.rolbypassrls from pg_catalog.pg_roles rl), false), 'x', (select case", "papel informado como texto"),
]


def main():
    with open(os.path.join(HERE, bp.PROBE), encoding="utf-8") as f:
        sql = f.read()
    res = [("sondagem idêntica ao gerador", sql == bp.probe_sql())]
    with open(os.path.join(HERE, bp.MANIFEST), encoding="utf-8") as f:
        man = f.read().splitlines()
    linha = man[1].split("|") if len(man) == 2 else []
    res.append(("manifesto: um passo gate, caminho e hash corretos",
                len(linha) == 4 and linha[0] == "1" and linha[1] == bc.REL + bp.PROBE and linha[3] == "gate"
                and linha[2] == hashlib.sha256(sql.encode("utf-8")).hexdigest()))
    for n, h in bp.PROBE_V1.items():
        with open(os.path.join(HERE, n), "rb") as f:
            res.append((f"sondagem v1 (executada, STOP) intacta: {n}", hashlib.sha256(f.read()).hexdigest() == h))
    for n, h in CLOSEOUT_HASHES.items():
        with open(os.path.join(HERE, n), "rb") as f:
            res.append((f"pacote de encerramento intacto: {n}", hashlib.sha256(f.read()).hexdigest() == h))
    res += checks(sql)
    # ---- ATIVIDADE (recuperação N2)
    with open(os.path.join(HERE, bp.ACTIVITY), encoding="utf-8") as f:
        act = f.read()
    res.append(("atividade: idêntica ao gerador", act == bp.activity_sql()))
    res.append(("atividade: SELECT único somente leitura", sc.executor_readonly(act)))
    hashes = set()
    for m in bp.ACTIVITY_MANIFESTS:
        with open(os.path.join(HERE, m), encoding="utf-8") as f:
            l = f.read().splitlines()
        ok = len(l) == 2 and l[1] == f"1|{bc.REL}{bp.ACTIVITY}|{hashlib.sha256(act.encode('utf-8')).hexdigest()}|gate"
        res.append((f"atividade: manifesto {m}", ok))
        with open(os.path.join(HERE, m), "rb") as f:
            hashes.add(hashlib.sha256(f.read()).hexdigest())
    res.append(("atividade: dois manifestos distintos (trava por manifesto)", len(hashes) == 2))
    res.append(("atividade: barreira 5389 informativa", not re.search(r"^\s*'(barreira|identidades_teste)',", act, flags=re.M) and "'barreira_5389_modo'," in act))
    for k in ("atividade_visivel", "sem_consulta_oculta", "sem_backend_do_write"):
        e = sc.key_expr(act, k)
        res.append((f"atividade: booleano {k} nunca nulo", e is not None and e.startswith("coalesce(") and e.endswith("false)")))
    res.append(("atividade: não devolve texto de consulta, usuário ou endereço",
                not re.search(r"'[a-z_]+', \(?\s*a\.(query|usename|client_addr|application_name)", act)
                and not re.search(r"\b(usename|client_addr|client_hostname)\b", act)))
    with open(os.path.join(HERE, "CLOSEOUT_WRITE.template.sql"), encoding="utf-8") as f:
        wr = f.read()
    marker = "WRITE: encerramento administrativo da conta TEST"
    res.append(("atividade: marcadores do WRITE nos primeiros 1024 bytes",
                0 <= wr.encode("utf-8").find(marker.encode("utf-8")) < 1024 - len(marker) and "do $closeout$" in wr
                and act.count(f"a.query like '%{marker}%'") == 2 and act.count("a.query like '%do $closeout$%'") == 2))
    fails = [n for n, ok in res if not ok]
    for n in fails:
        print("FALHA:", n)
    mfail = 0
    for old, new, name in MUTATIONS:
        if old not in sql:
            print("MUTAÇÃO INVÁLIDA:", name)
            mfail += 1
            continue
        caught = [n for n, ok in checks(sql.replace(old, new, 1)) if not ok and name in n]
        if not caught:
            print("MUTAÇÃO NÃO DETECTADA:", name)
            mfail += 1
    print("validação de sintaxe / compilação PostgreSQL: NÃO REALIZADA (sem parser nem banco local)")
    print(f"\n{len(res)} verificações, {len(MUTATIONS)} mutações, {len(fails) + mfail} falha(s)")
    return 1 if fails or mfail else 0


if __name__ == "__main__":
    sys.exit(main())
