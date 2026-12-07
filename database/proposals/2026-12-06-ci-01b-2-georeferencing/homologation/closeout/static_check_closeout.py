"""CI-01B-2 / Gate 5B-C — verificação estática do pacote de encerramento da conta TEST + mutações.
Executar nesta pasta: python -B static_check_closeout.py   (0 falhas = PASS).

Categorias de cada verificação:
  TEXTUAL     — presença/igualdade de trecho exato gerado.
  ESTRUTURAL  — ordem, sequência de instruções, blocos balanceados, construções proibidas, coerência entre arquivos,
                regra de somente leitura do executor, lista autorizada.
Fora deste script: TESTE (test_build_closeout.py, executado em Python) e INSPEÇÃO (garantias que dependem do
comportamento do PostgreSQL, listadas em INSPECAO). NÃO há validação de sintaxe nem compilação PostgreSQL: não há
parser nem banco local (regra do projeto).
"""
import hashlib
import os
import re
import sys

import build_closeout as bc

HERE = os.path.dirname(os.path.abspath(__file__))
IDENT, PRE, POST, WRITE = ("CLOSEOUT_IDENT_readonly.sql", "CLOSEOUT_PRE_readonly.template.sql",
                           "CLOSEOUT_POST_readonly.template.sql", "CLOSEOUT_WRITE.template.sql")
GATES = [IDENT, PRE, POST]
FORBIDDEN_RO = r"(?i)\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|lock|comment|copy|call|do|execute|vacuum|analyze|refresh|reindex|cluster|set_config|nextval|setval|pg_terminate_backend|pg_cancel_backend|dblink)\b"
NEUTRALIZERS = r"(?i)\bwhere\s+false\b|\bif\s+false\b|\btrue\s+or\b|\bor\s+true\b|\band\s+false\b|\bwhen\s+false\b|\bwhere\s+true\b|\bif\s+true\b|\b1\s*=\s*1\b"

INSPECAO = [
    "Atomicidade: exceção dentro do DO desfaz toda a transação; o executor para no erro e não roda o POST.",
    "REPEATABLE READ: os dois cálculos de outros_md5 no WRITE usam o mesmo instantâneo; diferença só pode vir da própria transação.",
    "Travas FOR UPDATE em perfil, conta e inventário bloqueiam inserções com chave estrangeira para essas linhas até o fim.",
    "Cascatas de 2ª camada em diante: removidas pelo próprio PostgreSQL; RESTRICT/NO ACTION abortam a transação.",
    "Exclusão em auth.users pelo papel do executor é aceita pelo Supabase (documentação) — não executada aqui.",
    "Storage sem chave estrangeira: proteção operacional (sessões zero + tokens expirados) e resíduo verificado no POST/VERIFY.",
]


def strip(sql):
    sql = re.sub(r"/\*[\s\S]*?\*/", " ", sql)
    return re.sub(r"--[^\r\n]*", " ", sql)


def no_literals(sql):
    return re.sub(r"'(?:[^']|'')*'", "''", sql)


def executor_readonly(sql):
    s = no_literals(strip(sql)).strip()
    return (re.match(r"(?i)^select\b", s) is not None and s.count(";") == 1 and s.endswith(";")
            and "$" not in s and re.search(FORBIDDEN_RO, s) is None)


def keys(sql):
    return re.findall(r"^\s*'([a-z_0-9]+)',", sql, flags=re.M)


def key_expr(sql, key):
    m = re.search(rf"^\s*'{key}', (.*?)(,\n\s*'[a-z_0-9]+',|\n\))", sql, flags=re.M | re.S)
    return m.group(1).strip() if m else None


def balanced(body):
    """Parênteses e blocos PL/pgSQL (if/end if, loop/end loop) balanceados, linha a linha. Não é parser."""
    b = no_literals(strip(body))
    lines = [l.strip().lower() for l in b.splitlines()]
    ifs = sum(1 for l in lines if re.match(r"^if\b", l))
    end_ifs = sum(1 for l in lines if l == "end if;")
    loops = sum(1 for l in lines if re.search(r"(^|\s)loop$", l))
    end_loops = sum(1 for l in lines if l == "end loop;")
    return b.count("(") == b.count(")") and ifs == end_ifs and ifs > 0 and loops == end_loops == 3


# ---------------- instantâneo auditado (N1): independente do gerador. Mudança legítima no WRITE ou nos gates exige
# atualizar estes valores na mesma rodada, com nova auditoria. Seções do WRITE pelos marcadores "-- N." do bloco.
SNAPSHOT_WRITE = {
    "declare": "64436f6c41525add64fa4014d05cdbe7da201913b61ceaa258f7083b86c9b6ed",
    "secao_0": "471e6b8c2149c9cc5d1aed55ac08d254c3febec7ab6cb493b1e4876f23155a5e",
    "secao_1": "4f774cf5b3b65a179e160aa1e92a25402090f466b47d4feef67b156fb0a1bc5e",
    "secao_2": "ca66f315e0464a0e48be03b68f8b498467b97bcffc0da0ec33d8f10d64356b32",
    "secao_3": "2b24716cad3ebc8e1b9b94f57d234ed9e96fcda7f2a9261b83be23f477aa2337",
    "secao_4": "77220d78fda8ac387840dc318b7d7b7da76676bf11b989a420fdf0bac391d1f9",
    "secao_5": "c702bc028e1d6b880510e5cd27a4a9562b0f21ba0f9147b66eb2dcc903333166",
    "secao_6": "05698b5e8d0f1167c49f302fa6fed6d1dad6db875894fb80b95dc68f69501559",
    "secao_7": "b41fb0ee342c2b684aa692e9c1b5bdf66fd97d784be1a74bc3b4c34301ce17d5",
    "secao_8": "b41f72a12be3a5df84502ca097ab65123a5e0b161c5d78ebc9b37ac2c01b9055",
}
SNAPSHOT_GATES = {
    "CLOSEOUT_IDENT_readonly.sql": "d782b73e91f2cca9c6d6841dbd6ea943856b82c0f9879afc6d26dff825016b06",
    "CLOSEOUT_PRE_readonly.template.sql": "349ced1be2fb001f00f57ec7c82b1843b858a0701cb8cdc77a3fe5afb0c12d59",
    "CLOSEOUT_POST_readonly.template.sql": "ebcbebefe9f82dfd50dfb639cb9c4f23240e8f927c89e4801b4c3ea3824117bc",
}
# Linhas críticas escritas aqui à mão (não vêm do gerador).
PROPRIOS_AUDITADOS = [
    "auth.identities(user_id)>auth.users:c", "auth.mfa_amr_claims(session_id)>auth.sessions:c",
    "auth.mfa_challenges(factor_id)>auth.mfa_factors:c", "auth.mfa_factors(user_id)>auth.users:c",
    "auth.one_time_tokens(user_id)>auth.users:c", "auth.refresh_tokens(session_id)>auth.sessions:c",
    "auth.sessions(user_id)>auth.users:c", "public.collector_postal_check(user_id)>auth.users:c",
    "public.inventory(owner_user_id)>auth.users:r", "public.user_profile(id)>auth.users:c",
]
NOVAS_ZERO = [
    "auth.mfa_recovery_code_sets(mfa_factor_id)>auth.mfa_factors:c", "auth.mfa_recovery_code_sets(user_id)>auth.users:c",
    "auth.mfa_recovery_codes(mfa_recovery_code_set_id)>auth.mfa_recovery_code_sets:c", "auth.oauth_authorizations(user_id)>auth.users:c",
    "auth.oauth_consents(user_id)>auth.users:c", "auth.scim_users(user_id)>auth.users:n", "auth.webauthn_challenges(user_id)>auth.users:c",
    "auth.webauthn_credentials(user_id)>auth.users:c", "public.pokedex_species_favorite(user_id)>auth.users:c",
    "public.pricing_admin_action_log(actor_id)>auth.users:n", "public.pricing_manual_price(actor_id)>auth.users:n",
    "public.pricing_refresh_policy(updated_by)>auth.users:n", "public.v1_13_barrier_identity(user_id)>auth.users:c",
]
CONSTANTES = [
    "v_sha      constant text := '<<TITULAR_SHA256>>';",
    "v_fecho    constant text := '<<FECHO_MD5>>';",
    "v_ini      constant timestamptz := timestamptz '<<JANELA_INICIO>>';",
    "v_fim      constant timestamptz := timestamptz '<<JANELA_FIM>>';",
    "v_nao_ant  constant timestamptz := timestamptz '<<NAO_ANTES>>';",
]
LACO_INTERNO = [
    "    v_sql := format('select count(*) from %s r0', r.raiz::regclass);",
    "    v_prev := 'r0';",
    "    for i in 1 .. cardinality(r.caminho) loop",
    "      select string_agg(format('t%s.%I = %s.%I', i, ca.attname, v_prev, pa.attname), ' and ' order by u.ord),",
    "        join pg_catalog.pg_attribute ca on ca.attrelid = c.conrelid and ca.attnum = u.ck",
    "        join pg_catalog.pg_attribute pa on pa.attrelid = c.confrelid and pa.attnum = u.pk",
    "       where c.oid = r.caminho[i];",
    "      v_sql := v_sql || format(' join %s t%s on %s', v_tab, i, v_on);",
    "      v_prev := 't' || i;",
    "    execute v_sql || ' where r0.id = $1'",
    "       into v_n using case when r.raiz = 'auth.users'::regclass then v_uid else v_inv end;",
]
RESIDUO_DIRETO = [
    "  if exists (select 1 from public.user_profile p where p.id = v_uid)",
    "     or exists (select 1 from public.inventory i where i.id = v_inv)",
    "     or exists (select 1 from public.collector_postal_check k where k.user_id = v_uid)",
    "     or exists (select 1 from public.collector_location l where l.user_id = v_uid)",
    "     or exists (select 1 from auth.sessions s where s.user_id = v_uid) then",
]
ATRIBUICOES_PERMITIDAS = {"v_sql": None, "v_prev": None, "v_caminhos": 1, "v_contas": 1, "v_outros": 1}


def write_sections(w):
    body = w.split("do $closeout$\n", 1)[1].split("\n$closeout$;", 1)[0]
    decl, rest = body.split("\nbegin\n", 1)
    parts = re.split(r"(?m)^  -- (\d)\. ", rest)
    out = {"declare": decl}
    for i in range(1, len(parts), 2):
        out[f"secao_{parts[i]}"] = parts[i + 1]
    return out


GUARD_KEYS = [k for k, _ in bc.guards("u", "i")]
INV_KEYS = [k for k, _ in bc.GLOBAL_INVARIANTS]


def checks(f):
    r = []

    def add(cat, n, ok):
        r.append((cat, n, bool(ok)))

    ident, pre, post, wr = f[IDENT], f[PRE], f[POST], f[WRITE]
    w = strip(wr)

    # ---------------- gates
    for n in GATES:
        add("ESTRUTURAL", f"{n}: SELECT único somente leitura (regra do executor)", executor_readonly(f[n]))
        add("ESTRUTURAL", f"{n}: sem neutralizadores (where false, true or, ...)", re.search(NEUTRALIZERS, no_literals(strip(f[n]))) is None)
        for k in ("executor", "barreira_5389_modo", "identidades_5389", "descoberta_fechada", "visibilidade_total", "leitura_guardas", "fecho_legivel", "raiz_simples"):
            add("TEXTUAL", f"{n}: chave {k}", k in keys(f[n]))
        add("TEXTUAL", f"{n}: visibilidade total exigida (superusuário ou BYPASSRLS)", key_expr(f[n], "visibilidade_total") == bc.VISIBILIDADE)
        add("ESTRUTURAL", f"{n}: barreira 5389 informativa (sem as chaves que o executor força a CLOSED/0)",
            not re.search(r"^\s*'(barreira|identidades_teste)',", f[n], flags=re.M)
            and key_expr(f[n], "barreira_5389_modo") == "(select s.mode from public.v1_13_barrier_state s where s.id = 1)")
        add("TEXTUAL", f"{n}: descoberta da Rede obrigatoriamente fechada", key_expr(f[n], "descoberta_fechada") == "coalesce(not public.network_discovery_open(), false)")
        add("ESTRUTURAL", f"{n}: sem a tabela aposentada pela 5197", "collection_master_set_scope" not in f[n])
        for k, e in (("fecho_legivel", bc.FECHO_LEGIVEL), ("raiz_simples", bc.RAIZ_SIMPLES), ("leitura_guardas", bc.LEITURA_GUARDAS)):
            add("TEXTUAL", f"{n}: chave {k} exata", key_expr(f[n], k) == e)
        add("ESTRUTURAL", f"{n}: não devolve UUID, e-mail ou telefone",
            not re.search(r"'[a-z_]+', (b\.uid|a\.uid|b\.inv)\b", f[n]) and not re.search(r"(?i)\b(email|phone)\b", strip(f[n])))
        for k in INV_KEYS:
            add("TEXTUAL", f"{n}: invariante global {k}", key_expr(f[n], k) == dict(bc.GLOBAL_INVARIANTS)[k])
    add("TEXTUAL", "IDENT: só a impressão digital do titular", key_expr(ident, "titular_sha256") == f"case when b.n = 1 then {bc.sha('b.uid')} end")
    add("TEXTUAL", "IDENT: fecho completo (lista e impressão)", key_expr(ident, "fecho") == bc.FECHO_LIST and key_expr(ident, "fecho_md5") == bc.FECHO_MD5)
    for n in (IDENT, PRE):
        for k in GUARD_KEYS:
            e = key_expr(f[n], k)
            add("TEXTUAL", f"{n}: guarda {k} nulo-segura", e == f"coalesce(b.uid is not null and b.inv is not null and ({dict(bc.guards('b.uid', 'b.inv'))[k]}), false)")
        add("TEXTUAL", f"{n}: candidato único exigido", key_expr(f[n], "candidato_unico") == "coalesce(b.n = 1 and b.uid is not null, false)")
        add("TEXTUAL", f"{n}: privilégios de exclusão e trava", key_expr(f[n], "pode_excluir_conta") == bc.PRIVS)
        add("TEXTUAL", f"{n}: mais de uma conta", key_expr(f[n], "mais_de_uma_conta") == "coalesce((select count(*) from auth.users) > 1, false)")
    add("TEXTUAL", "PRE: impressão digital autorizada", key_expr(pre, "impressao_confere") == f"coalesce({bc.sha('b.uid')} = '{bc.PH_SHA}', false)")
    add("TEXTUAL", "PRE: criada_na_janela exata",
        key_expr(pre, "criada_na_janela") == f"coalesce((select x.created_at >= timestamptz '{bc.PH_INI}' and x.created_at < timestamptz '{bc.PH_FIM}' from auth.users x where x.id = b.uid), false)")
    add("TEXTUAL", "PRE: tokens expirados", key_expr(pre, "tokens_expirados") == f"coalesce(now() >= timestamptz '{bc.PH_NAO_ANTES}', false)")
    add("TEXTUAL", "PRE: fecho igual ao autorizado", key_expr(pre, "fecho_confere") == f"coalesce({bc.FECHO_MD5} = '{bc.PH_FECHO}', false)")
    add("ESTRUTURAL", "PRE/POST: outros_md5 idêntico e com o alvo excluído", key_expr(pre, "outros_md5") == key_expr(post, "outros_md5") == bc.outros(f"'{bc.PH_SHA}'")
        and bc.outros("X").count("<> X)") == 6)
    add("ESTRUTURAL", "PRE/POST: fecho_md5 idêntico (executor compara)", key_expr(pre, "fecho_md5") == key_expr(post, "fecho_md5") == bc.FECHO_MD5)
    add("ESTRUTURAL", "outros_md5 determinístico (instantes por epoch, sem texto de linha inteira)",
        "extract(epoch from" in bc.outros("X") and not re.search(r"\b[lkn]::text\b", bc.outros("X")))
    add("TEXTUAL", "POST: titular_ausente exato", key_expr(post, "titular_ausente") == f"not exists (select 1 from auth.users u where {bc.sha('u.id')} = '{bc.PH_SHA}')")
    for k in ("marcador_livre", "sem_perfil_residual", "sem_inventario_residual", "sem_controle_residual", "sem_localizacao_residual",
              "sem_sessoes_residuais", "sem_arquivos_residuais"):
        add("TEXTUAL", f"POST: {k}", k in keys(post))
    add("TEXTUAL", "POST: Storage completo (objetos, buckets, uploads multipartes)",
        all(t in (key_expr(post, "sem_arquivos_residuais") or "") for t in ("storage.objects", "storage.buckets", "storage.s3_multipart_uploads")))
    add("TEXTUAL", "guarda de Storage completa", all(t in dict(bc.guards("u", "i"))["sem_arquivos"] for t in ("storage.objects", "storage.buckets", "storage.s3_multipart_uploads")))
    add("ESTRUTURAL", "marcadores: IDENT sem; modelos com", "<<" not in ident
        and all(p in pre for p in (bc.PH_SHA, bc.PH_FECHO, bc.PH_INI, bc.PH_FIM, bc.PH_NAO_ANTES)) and bc.PH_SHA in post
        and all(p in wr for p in (bc.PH_SHA, bc.PH_FECHO, bc.PH_INI, bc.PH_FIM, bc.PH_NAO_ANTES)))

    # ---------------- fecho e lista autorizada
    add("ESTRUTURAL", "fecho recursivo: expande só CASCADE e para em ciclo", "where a.acao = 'c' and not a.ciclo)" in bc.CTE and "c.conrelid = any(a.visitados)" in bc.CTE)
    add("ESTRUTURAL", "fecho parte das duas raízes", bc.ROOTS == "('auth.users'::regclass, 'public.inventory'::regclass)" and f"c.confrelid in {bc.ROOTS}" in bc.CTE)
    add("ESTRUTURAL", "fecho inclui gatilhos de DELETE das tabelas removidas", "union select t.k from" in bc.FECHO_KEYS and "(tg.tgtype::integer & 8) <> 0" in bc.TRIGGER_KEYS and "not tg.tgisinternal" in bc.TRIGGER_KEYS)
    add("ESTRUTURAL", "fecho ordenado em C (igual ao Python)", 'collate "C"' in bc.FECHO_MD5)
    add("ESTRUTURAL", "lista: PROPRIOS do auth só em cascata", all(k.endswith(":c") for k, (p, _) in bc.ALLOWLIST.items() if k.startswith("auth.") and p == "PROPRIOS"))
    add("ESTRUTURAL", "lista: PROPRIOS congelada (10 entradas auditadas)", bc.PROPRIOS == PROPRIOS_AUDITADOS)
    add("ESTRUTURAL", "lista: as 13 dependências da sondagem LIVE como ZERO", all(bc.ALLOWLIST.get(k, ("", ""))[0] == "ZERO" for k in NOVAS_ZERO))
    add("ESTRUTURAL", "lista: sem a tabela aposentada pela 5197", not any("collection_master_set_scope" in k for k in bc.ALLOWLIST)
        and "collection_master_set_scope" not in " ".join(e for _, e in bc.guards("u", "i")))
    add("ESTRUTURAL", "lista: F1 sempre ZERO", all(p == "ZERO" for k, (p, _) in bc.ALLOWLIST.items() if "f1_" in k))
    add("ESTRUTURAL", "lista: PROPRIOS públicos = perfil, inventário, controle do CEP",
        sorted(k for k in bc.PROPRIOS if k.startswith("public.")) == sorted(bc.MINIMO))
    add("ESTRUTURAL", "lista: toda entrada justificada", all(j.strip() for _, j in bc.ALLOWLIST.values()))

    # ---------------- WRITE
    head = no_literals(strip(wr.split("do $closeout$")[0])).lower()
    outer = [s.strip() for s in head.split(";") if s.strip()]
    add("ESTRUTURAL", "WRITE: instruções externas exatas (begin RR, 2 set local, DO, commit)",
        outer == ["begin isolation level repeatable read", "set local lock_timeout = ''", "set local statement_timeout = ''"]
        and wr.rstrip().endswith("$closeout$;\n\ncommit;") and wr.count("do $closeout$") == 1 and wr.count("$closeout$;") == 1)
    body = w.split("do $closeout$")[1].split("$closeout$;")[0]
    first_stmt = body.split("\nbegin\n", 1)[1].strip().splitlines()[0].strip()
    add("ESTRUTURAL", "WRITE: primeira instrução do bloco é a conferência do modelo", first_stmt.startswith("if v_sha !~ '^[0-9a-f]{64}$'"))
    add("ESTRUTURAL", "WRITE: blocos if/loop e parênteses balanceados", balanced(body))
    add("ESTRUTURAL", "WRITE: sem neutralizadores", re.search(NEUTRALIZERS, no_literals(w)) is None)
    add("ESTRUTURAL", "WRITE: sem CASCADE, sem desligar gatilhos/restrições, sem DDL",
        not re.search(r"(?i)\bcascade\b|session_replication_role|disable\s+trigger|\balter\b|\bdrop\b|\btruncate\b|\bcreate\b|\bgrant\b", no_literals(w)))
    add("ESTRUTURAL", "WRITE: v_uid e v_inv só atribuídos por select into strict",
        not re.search(r"\bv_(uid|inv)\s*:=", w) and w.count("into strict v_uid") == 1 and w.count("into strict v_inv") == 1)
    add("TEXTUAL", "WRITE: isolamento conferido", "if current_setting('transaction_isolation') <> 'repeatable read' then" in w)
    add("TEXTUAL", "WRITE: visibilidade total conferida", f"if not {bc.VISIBILIDADE} then\n    raise exception 'CLOSEOUT STOP: papel sem visibilidade total (RLS)';" in w)
    add("TEXTUAL", "WRITE: modelo não preenchido recusado", "or v_fim <= v_ini then\n    raise exception 'CLOSEOUT STOP: modelo nao preenchido';" in w)
    add("TEXTUAL", "WRITE: tokens expirados conferidos", "if now() < v_nao_ant then\n    raise exception 'CLOSEOUT STOP: tokens da sessao TEST ainda podem estar validos';" in w)
    dels = re.findall(r"(?i)\bdelete\s+from\s+[^;]+;", w)
    first_del = w.find("delete from public.inventory")
    add("ESTRUTURAL", "WRITE: exatamente duas exclusões, por identificador",
        dels == ["delete from public.inventory i where i.id = v_inv and i.owner_user_id = v_uid;", "delete from auth.users u where u.id = v_uid;"])
    add("ESTRUTURAL", "WRITE: marcador único antes da trava",
        0 < w.find(f"if (select count(*) from public.user_profile p where p.username = '{bc.USERNAME}') <> 1 then") < w.find("into strict v_uid"))
    add("ESTRUTURAL", "WRITE: impressão digital conferida antes das exclusões",
        0 < w.find(f"if {bc.sha('v_uid')} <> v_sha then\n    raise exception 'CLOSEOUT STOP: impressao digital divergente';") < first_del)
    janela = "perform 1 from auth.users u where u.id = v_uid and u.created_at >= v_ini and u.created_at < v_fim for update;\n  if not found then\n    raise exception 'CLOSEOUT STOP: conta fora da janela autorizada';"
    add("ESTRUTURAL", "WRITE: janela conferida sob trava antes das exclusões", 0 < w.find(janela) < first_del)
    p1, p2, p3 = (w.find(f"where p.username = '{bc.USERNAME}' for update;"), w.find("u.created_at < v_fim for update;"), w.find("where i.owner_user_id = v_uid for update;"))
    add("ESTRUTURAL", "WRITE: travas perfil → conta → inventário antes das exclusões", 0 < p1 < p2 < p3 < first_del)
    add("ESTRUTURAL", "WRITE: fecho conferido antes das exclusões", 0 < w.find(f"if {bc.FECHO_MD5} <> v_fecho then") < first_del)
    add("ESTRUTURAL", "WRITE: tabelas do fecho legíveis e raiz simples", 0 < w.find(f"if not ({bc.FECHO_LEGIVEL}) then") < first_del and 0 < w.find(f"if not ({bc.RAIZ_SIMPLES}) then") < first_del)
    for k, e in bc.guards("v_uid", "v_inv"):
        add("ESTRUTURAL", f"WRITE: guarda {k} antes das exclusões", 0 < w.find(f"if not ({e}) then\n    raise exception 'CLOSEOUT STOP: guarda {k}';") < first_del)
    for k, e in bc.GLOBAL_INVARIANTS:
        pat = f"if not ({e}) then\n    raise exception 'CLOSEOUT STOP: invariante {k}';"
        add("ESTRUTURAL", f"WRITE: invariante {k} antes e depois das exclusões", w.count(pat) == 2 and 0 < w.find(pat) < first_del < w.rfind(pat))
    add("TEXTUAL", "WRITE: lista PROPRIOS = lista autorizada", "v_proprios constant text[] := array[" + ", ".join(f"'{k}'" for k in bc.PROPRIOS) + "]::text[];" in w)
    scan = (f"for r in\n    {bc.CTE}\n    select a.caminho, a.raiz, {bc.EDGE_KEY} as k from a\n  loop")
    add("ESTRUTURAL", "WRITE: varredura de TODOS os caminhos antes das exclusões", 0 < w.find(scan) < first_del)
    add("TEXTUAL", "WRITE: varredura amarra cada caminho ao titular", "execute v_sql || ' where r0.id = $1'\n       into v_n using case when r.raiz = 'auth.users'::regclass then v_uid else v_inv end;" in w)
    add("TEXTUAL", "WRITE: junção por todas as colunas da chave (compostas)", "cross join lateral unnest(c.conkey, c.confkey) with ordinality as u(ck, pk, ord)" in w)
    add("TEXTUAL", "WRITE: linhas só em arestas PROPRIOS", "if v_n > 0 and not (r.k = any(v_proprios)) then\n      raise exception" in w)
    add("TEXTUAL", "WRITE: fecho não vazio", f"if v_caminhos < {len(bc.MINIMO)} then" in w)
    add("ESTRUTURAL", "WRITE: estado anterior capturado antes das exclusões", 0 < w.find("v_outros := ") < first_del and 0 < w.find("v_contas := ") < first_del)
    add("ESTRUTURAL", "WRITE: inventário removido antes da conta", 0 < first_del < w.find("delete from auth.users u where u.id = v_uid;"))
    add("TEXTUAL", "WRITE: contagem de linhas do inventário", "delete from public.inventory i where i.id = v_inv and i.owner_user_id = v_uid;\n  get diagnostics v_n = row_count;\n  if v_n <> 1 then\n    raise exception 'CLOSEOUT STOP: inventario nao removido';" in w)
    add("TEXTUAL", "WRITE: contagem de linhas da conta", "delete from auth.users u where u.id = v_uid;\n  get diagnostics v_n = row_count;\n  if v_n <> 1 then\n    raise exception 'CLOSEOUT STOP: conta nao removida';" in w)
    after = w[w.find("delete from auth.users u where u.id = v_uid;"):]
    add("ESTRUTURAL", "WRITE: varredura DEPOIS nas arestas diretas, com o id certo",
        "from a where cardinality(a.caminho) = 1" in after
        and "execute format('select count(*) from %s where %I = $1', r.filho::regclass, r.col)\n       into v_n using case when r.raiz = 'auth.users'::regclass then v_uid else v_inv end;\n    if v_n <> 0 then" in after)
    add("TEXTUAL", "WRITE: resíduo direto (perfil, inventário, controle, localização, sessões)", "or exists (select 1 from auth.sessions s where s.user_id = v_uid) then\n    raise exception 'CLOSEOUT STOP: residuo direto';" in after)
    add("TEXTUAL", "WRITE: contas = antes − 1", "if (select count(*) from auth.users) <> v_contas - 1 then" in after)
    ow = bc.outros("v_sha")
    add("ESTRUTURAL", "WRITE: demais titulares no mesmo instantâneo (mesma expressão do PRE/POST)",
        f"v_outros := {ow};" in w and f"if {ow} <> v_outros then" in after and ow.replace("v_sha", f"'{bc.PH_SHA}'") == bc.outros(f"'{bc.PH_SHA}'"))
    add("ESTRUTURAL", "WRITE: mensagens sem identificador", not re.search(r"raise exception '[^']*%[^']*',\s*(v_uid|v_inv|v_sha)\b", w))
    add("TEXTUAL", "WRITE: única conta do projeto recusada", "raise exception 'CLOSEOUT STOP: unica conta do projeto';" in w)
    add("ESTRUTURAL", "WRITE: nenhum apelido 'r'/'at' em SQL embutido (conflito com variável r)", not re.search(r"pg_roles r\b|\bat\.attname", w))
    # ---------------- N1: regras semânticas independentes do gerador
    try:
        secs = write_sections(wr)
    except (IndexError, ValueError):
        secs = {}
    for k, h in SNAPSHOT_WRITE.items():
        add("ESTRUTURAL", f"WRITE: instantâneo auditado da {k}", k in secs and hashlib.sha256(secs[k].encode("utf-8")).hexdigest() == h)
    add("ESTRUTURAL", "WRITE: seções 0–8 todas presentes, nenhuma extra", sorted(secs) == sorted(SNAPSHOT_WRITE))
    for n, h in SNAPSHOT_GATES.items():
        add("ESTRUTURAL", f"{n}: instantâneo auditado", hashlib.sha256(f[n].encode("utf-8")).hexdigest() == h)
    decl = secs.get("declare", "")
    add("ESTRUTURAL", "WRITE: constantes iguais aos marcadores", all(c in decl.splitlines() or ("  " + c) in decl.splitlines() for c in CONSTANTES)
        and len(re.findall(r"\bconstant\b", decl)) == 6)
    corpo = no_literals(strip(w.split("do $closeout$", 1)[1].split("$closeout$;", 1)[0])).lower()
    add("ESTRUTURAL", "WRITE: sem exception/continue/exit/return/goto (nenhum atalho engole ou pula STOP)",
        not re.search(r"\bexception\s+when\b|\bcontinue\b|\bexit\b|\breturn\b|\bgoto\b|\bcommit\b|\brollback\b", corpo))
    atrib = re.findall(r"\b(v_[a-z_]+)\s*:=", corpo.split("\nbegin\n", 1)[1] if "\nbegin\n" in corpo else corpo)
    ok_atrib = all(a in ATRIBUICOES_PERMITIDAS for a in atrib) and all(
        lim is None or atrib.count(a) == lim for a, lim in ATRIBUICOES_PERMITIDAS.items())
    add("ESTRUTURAL", "WRITE: atribuições só nas variáveis de trabalho (v_fecho, v_sha, janela, contas e outros protegidos)", ok_atrib)
    sec4 = secs.get("secao_4", "")
    add("ESTRUTURAL", "WRITE: laço interno percorre todo o caminho, junção filho→pai",
        all(l in sec4.splitlines() for l in LACO_INTERNO))
    add("ESTRUTURAL", "WRITE: varredura percorre as duas raízes, sem filtro de raiz",
        "    select a.caminho, a.raiz, " in sec4 and " from a\n  loop" in sec4 and "a.raiz =" not in sec4.split(" from a\n  loop")[0].split("select a.caminho")[-1]
        and "'public.inventory'::regclass)" not in sec4.split("loop", 1)[-1])
    sec7 = secs.get("secao_7", "")
    add("ESTRUTURAL", "WRITE: varredura posterior em todas as arestas diretas das duas raízes",
        "      from a where cardinality(a.caminho) = 1\n  loop" in sec7
        and "       into v_n using case when r.raiz = 'auth.users'::regclass then v_uid else v_inv end;" in sec7)
    add("ESTRUTURAL", "WRITE: resíduo direto com o identificador certo", all(l in sec7.splitlines() for l in RESIDUO_DIRETO))
    sec5, sec8 = secs.get("secao_5", ""), secs.get("secao_8", "")
    add("ESTRUTURAL", "WRITE: contas e outros capturados só na seção 5 e comparados na 8",
        "v_contas := (select count(*) from auth.users);" in sec5 and "v_outros := " in sec5
        and "v_contas :=" not in wr.replace(sec5, "") and "v_outros :=" not in wr.replace(sec5, "")
        and "<> v_contas - 1 then" in sec8 and "<> v_outros then" in sec8)
    add("ESTRUTURAL", "fecho: chave do gatilho com tgtype e função (N3)",
        ident.count("|| ':' || tg.tgtype::integer::text || ':' || fn.nspname::text || '.' || fp.proname::text as k") == 2
        and ident.count("join pg_catalog.pg_proc fp on fp.oid = tg.tgfoid") == 2 and ident.count("from pg_catalog.pg_trigger tg") == 2)
    return r


M = [
    # (arquivo, trecho original, trecho mutado, nome da verificação que deve falhar)
    (WRITE, "  if {sha} <> v_sha then", "  if v_sha is null then", "WRITE: impressão digital conferida antes das exclusões"),
    (WRITE, "delete from auth.users u where u.id = v_uid;", "delete from auth.users u where u.id in (select p.id from public.user_profile p where p.username = 'homolog_ci01b2');", "WRITE: exatamente duas exclusões, por identificador"),
    (WRITE, "where i.id = v_inv and i.owner_user_id = v_uid;", "where i.owner_user_id = v_uid;", "WRITE: exatamente duas exclusões, por identificador"),
    (WRITE, "u.created_at < v_fim for update;", "u.created_at < v_fim;", "WRITE: janela conferida sob trava antes das exclusões"),
    (WRITE, "delete from public.inventory i where i.id = v_inv", "delete from public.inventory i cascade where i.id = v_inv", "WRITE: sem CASCADE, sem desligar gatilhos/restrições, sem DDL"),
    (WRITE, "    if v_n <> 0 then\n      raise exception 'CLOSEOUT STOP: residuo em", "    if v_n < 0 then\n      raise exception 'CLOSEOUT STOP: residuo em", "WRITE: varredura DEPOIS nas arestas diretas, com o id certo"),
    (WRITE, "raise exception 'CLOSEOUT STOP: guarda sem_exemplares';", "raise notice 'guarda sem_exemplares';", "WRITE: guarda sem_exemplares antes das exclusões"),
    (WRITE, "raise exception 'CLOSEOUT STOP: guarda nao_administrador';", "raise notice 'x';", "WRITE: guarda nao_administrador antes das exclusões"),
    (WRITE, "raise exception 'CLOSEOUT STOP: guarda sem_sessoes';", "raise notice 'x';", "WRITE: guarda sem_sessoes antes das exclusões"),
    (WRITE, "  if v_n <> 1 then\n    raise exception 'CLOSEOUT STOP: conta nao removida';", "  if v_n < 0 then\n    raise exception 'CLOSEOUT STOP: conta nao removida';", "WRITE: contagem de linhas da conta"),
    (WRITE, "if v_n > 0 and not (r.k = any(v_proprios)) then", "if v_n > 1000000 and not (r.k = any(v_proprios)) then", "WRITE: linhas só em arestas PROPRIOS"),
    (WRITE, "'public.user_profile(id)>auth.users:c']::text[];", "'public.user_profile(id)>auth.users:c', 'public.collection(owner_user_id)>auth.users:r']::text[];", "WRITE: lista PROPRIOS = lista autorizada"),
    (WRITE, "\ncommit;", "\n", "WRITE: instruções externas exatas (begin RR, 2 set local, DO, commit)"),
    (WRITE, "begin isolation level repeatable read;", "begin;", "WRITE: instruções externas exatas (begin RR, 2 set local, DO, commit)"),
    (WRITE, "if current_setting('transaction_isolation') <> 'repeatable read' then", "if current_setting('transaction_isolation') = 'x' then", "WRITE: isolamento conferido"),
    (WRITE, f"if (select count(*) from public.user_profile p where p.username = '{bc.USERNAME}') <> 1 then", "if (select count(*) from public.user_profile p) < 1 then", "WRITE: marcador único antes da trava"),
    (WRITE, "if (select count(*) from auth.users) <> v_contas - 1 then", "if (select count(*) from auth.users) < 0 then", "WRITE: contas = antes − 1"),
    (WRITE, "set local lock_timeout = '5s';", "set local session_replication_role = 'replica';", "WRITE: sem CASCADE, sem desligar gatilhos/restrições, sem DDL"),
    (WRITE, "raise exception 'CLOSEOUT STOP: modelo nao preenchido';", "raise notice 'modelo';", "WRITE: modelo não preenchido recusado"),
    (WRITE, "raise exception 'CLOSEOUT STOP: unica conta do projeto';", "raise notice 'x';", "WRITE: única conta do projeto recusada"),
    (WRITE, "if now() < v_nao_ant then", "if now() < v_ini then", "WRITE: tokens expirados conferidos"),
    (WRITE, "raise exception 'CLOSEOUT STOP: papel sem visibilidade total (RLS)';", "raise notice 'x';", "WRITE: visibilidade total conferida"),
    (WRITE, "if v_caminhos < 3 then", "if v_caminhos < 0 then", "WRITE: fecho não vazio"),
    (WRITE, "raise exception 'CLOSEOUT STOP: invariante sem_inventario_orfao';", "raise notice 'x';", "WRITE: invariante sem_inventario_orfao antes e depois das exclusões"),
    (WRITE, "  if {outros_v} <> v_outros then", "  if v_outros is null then", "WRITE: demais titulares no mesmo instantâneo (mesma expressão do PRE/POST)"),
    # ---- as sete mutações que a auditoria mostrou passarem
    (WRITE, "    if v_n <> 0 then", "    execute 'select 1' into v_n using v_inv;\n    if v_n <> 0 then", "WRITE: varredura DEPOIS nas arestas diretas, com o id certo"),
    (WRITE, "execute v_sql || ' where r0.id = $1'", "execute v_sql || ' where false and r0.id = $1'", "WRITE: varredura amarra cada caminho ao titular"),
    (WRITE, "  if not found then\n    raise exception 'CLOSEOUT STOP: conta fora da janela autorizada';", "  if false then\n    raise exception 'CLOSEOUT STOP: conta fora da janela autorizada';", "WRITE: janela conferida sob trava antes das exclusões"),
    (WRITE, "  -- 5. estado dos demais", "  v_inv := null;\n  -- 5. estado dos demais", "WRITE: v_uid e v_inv só atribuídos por select into strict"),
    (POST, "'titular_ausente', not exists", "'titular_ausente', true or not exists", "POST: titular_ausente exato"),
    (PRE, "'criada_na_janela', coalesce((select x.created_at", "'criada_na_janela', coalesce(true or (select x.created_at", "PRE: criada_na_janela exata"),
    (WRITE, "begin\n  -- 0. modelo preenchido", "begin\n  perform pg_sleep(0);\n  -- 0. modelo preenchido", "WRITE: primeira instrução do bloco é a conferência do modelo"),
    (WRITE, "then v_uid else v_inv end;\n    if v_n <> 0 then", "then v_inv else v_uid end;\n    if v_n <> 0 then", "WRITE: varredura DEPOIS nas arestas diretas, com o id certo"),
    (WRITE, "then v_uid else v_inv end;\n    if v_n > 0", "then v_inv else v_inv end;\n    if v_n > 0", "WRITE: varredura amarra cada caminho ao titular"),
    # ---- gates e fecho
    (PRE, "'impressao_confere', coalesce(", "'impressao_confere', (", "PRE: impressão digital autorizada"),
    (PRE, "'fecho_confere'", "'fecho_x'", "PRE: fecho igual ao autorizado"),
    (PRE, "'tokens_expirados', coalesce(now() >=", "'tokens_expirados', coalesce(now() <", "PRE: tokens expirados"),
    (PRE, "'sem_cep_orfao'", "'sem_cep_x'", "invariante global sem_cep_orfao"),
    (PRE, "coalesce(b.uid is not null and b.inv is not null and (not exists (select 1 from public.physical_card", "(b.uid is not null and b.inv is not null and (not exists (select 1 from public.physical_card", "guarda sem_exemplares nulo-segura"),
    (POST, f"from auth.users u where {bc.sha('u.id')} <> '{bc.PH_SHA}')", "from auth.users u)", "PRE/POST: outros_md5 idêntico e com o alvo excluído"),
    (POST, "'marcador_livre'", "'marcador_x'", "POST: marcador_livre"),
    (POST, "storage.s3_multipart_uploads o", "storage.objects o2", "POST: Storage completo (objetos, buckets, uploads multipartes)"),
    (IDENT, "'contas', (select count(*) from auth.users)", "'uid', b.uid,\n  'contas', (select count(*) from auth.users)", "não devolve UUID"),
    (IDENT, "'candidato_unico', coalesce(b.n = 1 and b.uid is not null, false)", "'candidato_unico', b.n >= 1", "candidato único exigido"),
    (IDENT, "'visibilidade_total', coalesce(", "'visibilidade_total', true or coalesce(", "sem neutralizadores"),
    (POST, "'contas', (select count(*) from auth.users)", "'contas', (select count(*) from auth.users where exists (select 1 from public.inventory i for update))", "SELECT único somente leitura"),
    (IDENT, "where a.acao = 'c' and not a.ciclo)", "where a.acao = 'x' and not a.ciclo)", "chave fecho_legivel exata"),
    (PRE, "'leitura_guardas', coalesce(has_table_privilege('storage.objects', 'SELECT') and ", "'leitura_guardas', coalesce(", "chave leitura_guardas exata"),
    # ---- N1: as 14 mutações da segunda auditoria
    (WRITE, "       where c.oid = r.caminho[i];", "       where c.oid = r.caminho[1];", "WRITE: laço interno percorre todo o caminho, junção filho→pai"),
    (WRITE, "format('t%s.%I = %s.%I', i, ca.attname, v_prev, pa.attname)", "format('t%s.%I = %s.%I', i, pa.attname, v_prev, ca.attname)", "WRITE: laço interno percorre todo o caminho, junção filho→pai"),
    (WRITE, "      v_prev := 't' || i;", "      v_prev := 'r0';", "WRITE: laço interno percorre todo o caminho, junção filho→pai"),
    (WRITE, "    for i in 1 .. cardinality(r.caminho) loop", "    for i in 1 .. 1 loop", "WRITE: laço interno percorre todo o caminho, junção filho→pai"),
    (WRITE, "    v_sql := format('select count(*) from %s r0', r.raiz::regclass);", "    v_sql := format('select count(*) from %s r0', 'public.inventory'::regclass);", "WRITE: varredura percorre as duas raízes, sem filtro de raiz"),
    (WRITE, "      from a where cardinality(a.caminho) = 1\n  loop", "      from a where cardinality(a.caminho) = 1 and a.raiz = 'public.inventory'::regclass\n  loop", "WRITE: varredura posterior em todas as arestas diretas das duas raízes"),
    (WRITE, "     or exists (select 1 from public.collector_location l where l.user_id = v_uid)", "     or exists (select 1 from public.collector_location l where l.user_id = v_inv)", "WRITE: resíduo direto com o identificador certo"),
    (WRITE, "  v_sha      constant text := '<<TITULAR_SHA256>>';", "  v_sha      text := (select encode(sha256(convert_to(p.id::text, 'UTF8')), 'hex') from public.user_profile p where p.username = 'homolog_ci01b2'); -- '<<TITULAR_SHA256>>'", "WRITE: constantes iguais aos marcadores"),
    (WRITE, "  v_fecho    constant text := '<<FECHO_MD5>>';", "  v_fecho    text := '<<FECHO_MD5>>';", "WRITE: constantes iguais aos marcadores"),
    (WRITE, "  -- 2. fecho de cascata", "  v_fecho := (select md5('x'));\n  -- 2. fecho de cascata", "WRITE: atribuições só nas variáveis de trabalho (v_fecho, v_sha, janela, contas e outros protegidos)"),
    (WRITE, "  v_ini      constant timestamptz := timestamptz '<<JANELA_INICIO>>';", "  v_ini      constant timestamptz := timestamptz '-infinity'; -- '<<JANELA_INICIO>>'", "WRITE: constantes iguais aos marcadores"),
    (WRITE, "  loop\n    v_sql := format(", "  loop\n    continue when r.raiz = 'auth.users'::regclass;\n    v_sql := format(", "WRITE: sem exception/continue/exit/return/goto (nenhum atalho engole ou pula STOP)"),
    (WRITE, "  raise notice 'CLOSEOUT OK';\nend\n", "  raise notice 'CLOSEOUT OK';\nexception when others then\n  raise notice 'erro ignorado';\nend\n", "WRITE: sem exception/continue/exit/return/goto (nenhum atalho engole ou pula STOP)"),
    (WRITE, "  -- 8. demais titulares intactos", "  v_contas := (select count(*) from auth.users) + 1;\n  -- 8. demais titulares intactos", "WRITE: contas e outros capturados só na seção 5 e comparados na 8"),
    (WRITE, "  -- 8. demais titulares intactos", "  v_outros := md5('');\n  -- 8. demais titulares intactos", "WRITE: contas e outros capturados só na seção 5 e comparados na 8"),
    # ---- instantâneo: qualquer alteração de seção
    (WRITE, "set local statement_timeout = '120s';", "set local statement_timeout = '120s';\nset local foo.bar = 'x';", "WRITE: instruções externas exatas (begin RR, 2 set local, DO, commit)"),
    (WRITE, "    raise exception 'CLOSEOUT STOP: tabela do fecho sem leitura';", "    raise notice 'tabela do fecho sem leitura';", "WRITE: instantâneo auditado da secao_2"),
    # ---- compatibilidade LIVE (sondagem run-20261207T012121Z)
    (IDENT, "'barreira_5389_modo', (select", "'barreira', (select", "barreira 5389 informativa"),
    (PRE, "'identidades_5389', (select", "'identidades_teste', (select", "barreira 5389 informativa"),
    (POST, "'descoberta_fechada', coalesce(not public.network_discovery_open(), false)", "'descoberta_fechada', coalesce(public.network_discovery_open() or true, false)", "descoberta da Rede obrigatoriamente fechada"),
    (IDENT, "and not exists (select 1 from public.collection_master_set_finish x", "and not exists (select 1 from public.collection_master_set_scope x where x.adopted_by_user_id = b.uid) and not exists (select 1 from public.collection_master_set_finish x", "sem a tabela aposentada pela 5197"),
    # ---- N3: gatilho identificado também por tgtype e função
    (IDENT, "|| ':' || tg.tgtype::integer::text || ':' || fn.nspname::text || '.' || fp.proname::text as k", " as k", "fecho: chave do gatilho com tgtype e função (N3)"),
    (PRE, "(tg.tgtype::integer & 8) <> 0", "(tg.tgtype::integer & 16) <> 0", "CLOSEOUT_PRE_readonly.template.sql: instantâneo auditado"),
]


def mutations():
    sha_line = bc.sha("v_uid")
    out = []
    for target, old, new, name in M:
        out.append((target, old.replace("{sha}", sha_line).replace("{outros_v}", bc.outros("v_sha")), new, name))
    return out


def load():
    res = {}
    for n in GATES + [WRITE]:
        with open(os.path.join(HERE, n), encoding="utf-8") as fh:
            res[n] = fh.read()
    return res


def main():
    files = load()
    gen = {IDENT: bc.ident_sql(), PRE: bc.pre_sql(), POST: bc.post_sql(), WRITE: bc.write_sql()}
    results = [("ESTRUTURAL", f"{n}: idêntico ao gerador", files[n] == gen[n]) for n in files]
    with open(os.path.join(HERE, "CLOSEOUT_IDENT_MANIFEST.txt"), encoding="utf-8") as fh:
        man = fh.read().splitlines()[1].split("|")
    with open(os.path.join(HERE, IDENT), "rb") as fh:
        results.append(("ESTRUTURAL", "manifesto IDENT: hash e modo", man[2] == hashlib.sha256(fh.read()).hexdigest() and man[3] == "gate"))
    with open(os.path.join(HERE, "..", "..", "..", "..", "..", "scripts", "v1-13", "Invoke-ReviewedSql.ps1"), encoding="utf-8") as fh:
        ps1 = fh.read()
    results += [
        ("TEXTUAL", "executor: compara *_md5 com o gate anterior (PRE × POST)", "diferente do gate anterior" in ps1 and "$gateAnterior = $g.objeto" in ps1),
        ("TEXTUAL", "executor: para no primeiro erro", "if ($exit -ne 0) {" in ps1 and "break" in ps1),
        ("TEXTUAL", "executor: barreira CLOSED e zero identidades TEST", "'barreira' -and $p.Value -ne 'CLOSED'" in ps1 and "identidades_teste" in ps1),
        ("TEXTUAL", "executor: escrita exige gate antes", "toda escrita precisa de um gate (PRE) antes" in ps1),
        ("TEXTUAL", "executor: gate e escrita no mesmo papel", "gate e write: papel da escrita" in ps1 or "no MESMO papel da escrita" in ps1),
    ]
    results += checks(files)
    fails = [n for _, n, ok in results if not ok]
    for n in fails:
        print("FALHA:", n)
    mfail = 0
    for target, old, new, name in mutations():
        if old not in files[target]:
            print("MUTAÇÃO INVÁLIDA (trecho ausente):", name, "|", old[:60])
            mfail += 1
            continue
        mutated = dict(files)
        mutated[target] = files[target].replace(old, new, 1)
        caught = [n for _, n, ok in checks(mutated) if not ok and name in n]
        if not caught:
            print("MUTAÇÃO NÃO DETECTADA:", name)
            mfail += 1
    cats = {}
    for c, _, _ in results:
        cats[c] = cats.get(c, 0) + 1
    print("\nverificações por categoria:", ", ".join(f"{k} {v}" for k, v in sorted(cats.items())))
    print("garantias só por INSPEÇÃO (não testadas):")
    for g in INSPECAO:
        print("  -", g)
    print("validação de sintaxe / compilação PostgreSQL: NÃO REALIZADA (sem parser nem banco local)")
    print(f"\n{len(results)} verificações, {len(M)} mutações, {len(fails) + mfail} falha(s)")
    return 1 if fails or mfail else 0


if __name__ == "__main__":
    sys.exit(main())
