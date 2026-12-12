"""CI-OPEN-02 / 5429 — abertura da Rede de Conexão Inteligente aos usuários existentes (pacote único).

Lê os textos canônicos (web/content/legal), RECUSA se houver informação não confirmada ([[CONFIRMAR…]]) ou
marca de rascunho, calcula o sha256 de cada arquivo e gera, de uma vez e de forma determinística:

  - web/lib/legal/published.generated.ts — registro do site (trava dupla): as três versões 2026-12 já publicadas
    (inalteradas) + Termos e Política 2026-12.2 + autorização WISHLIST_MATCHING 2026-12;
  - 5429_open_network.sql — migration única: aposenta Termos e Política 2026-12 (RETIRED, sem apagar nada),
    publica 2026-12.2 e WISHLIST_MATCHING com o mesmo sha256 do site e redefine SÓ as duas portas homologadas
    network_discovery_open() e network_conversations_open() para true. network_connection_suspended() fica false;
  - gates somente leitura (PRE, POST, estados ABERTA / FECHADA / SUSPENSA);
  - reversão operacional (ROLLBACK_5429_close_network.sql) e interrupção emergencial
    (EMERGENCY_suspend_interactions.sql / EMERGENCY_resume_interactions.sql), cada uma com o seu manifesto;
  - manifestos STD-005 e PACKAGE_SHA256SUMS.txt.

Site e banco saem do mesmo cálculo. Executar nesta pasta:  python -B build_5429.py
Conferir sem gravar (gerador determinístico + controles do pacote):  python -B build_5429.py --check
"""
import hashlib
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
PKG = "database\\proposals\\2026-12-12-ci-open-02-network-opening"
CONTENT = os.path.join(REPO, "web", "content", "legal")
GENERATED = os.path.join(REPO, "web", "lib", "legal", "published.generated.ts")
MARKERS = ("[[CONFIRMAR", "RASCUNHO", "MINUTA", "NÃO PUBLICADO")

# Já publicados pela 5418 (LIVE, run-20261207T233534Z): sha256 fixos — o texto não pode ter mudado.
PUBLISHED_5418 = {
    ("TERMS_OF_USE", "2026-12"): ("rede-termos-2026-12.md", "182a72065a0400d3e45124f52330686e26574a17c9aaac412b15b15277211374"),
    ("PRIVACY_POLICY", "2026-12"): ("privacidade-2026-12.md", "5e3b9853908faabac49d386967a2ec5b936300fd0fddbbeaaaa7eea75e3f0cfd"),
    ("AGE_DECLARATION", "2026-12"): ("rede-maioridade-2026-12.md", "71c400114d9e91d4f27a3320c9dd6af605aebe71653fb6c95a77f104b7aa7ca8"),
}
# Publicados por esta migration.
NEW = [
    ("TERMS_OF_USE", "2026-12.2", "rede-termos-2026-12.2.md"),
    ("PRIVACY_POLICY", "2026-12.2", "privacidade-2026-12.2.md"),
    ("WISHLIST_MATCHING", "2026-12", "rede-lista-desejos-2026-12.md"),
]
RETIRED = [("TERMS_OF_USE", "2026-12"), ("PRIVACY_POLICY", "2026-12")]
PORTAS = ("network_discovery_open", "network_conversations_open", "network_connection_suspended")


def sha_bytes(b):
    return hashlib.sha256(b).hexdigest()


def read(name):
    with open(os.path.join(CONTENT, name), "rb") as f:
        return f.read()


def load_docs():
    errors = []
    for (p, v), (name, sha) in PUBLISHED_5418.items():
        if sha_bytes(read(name)) != sha:
            errors.append(f"{name}: texto publicado em 2026-12 foi alterado (sha256 diverge do LIVE)")
    new = []
    for p, v, name in NEW:
        raw = read(name)
        text = raw.decode("utf-8")
        for m in MARKERS:
            if m in text:
                errors.append(f"{name}: contém '{m}'")
        if f"Versão {v}." not in text:
            errors.append(f"{name}: cabeçalho sem 'Versão {v}.'")
        if re.search(r"descoberta (está|ainda está) fechada|quando a descoberta for aberta", text, re.I):
            errors.append(f"{name}: texto contradiz a Rede aberta")
        new.append({"purpose": p, "version": v, "file": name, "sha": sha_bytes(raw)})
    return new, errors


def generated_ts(new):
    rows = [f'  "{name}": "{sha}",' for (_, _), (name, sha) in PUBLISHED_5418.items()]
    rows += [f'  "{d["file"]}": "{d["sha"]}",' for d in new]
    return (
        "// GERADO por database/proposals/2026-12-12-ci-open-02-network-opening/build_5429.py — não editar.\n"
        "// (Até a CI-OPEN-02, gerado pelo build_5418.py.) Arquivo canônico (web/content/legal) → sha256 publicado.\n"
        "// As versões 2026-12 continuam aqui (endereço estável); a vigente é sempre a PUBLISHED no banco.\n\n"
        "export const PUBLISHED_LEGAL_SHA256: Readonly<Record<string, string>> = {\n" + "\n".join(rows) + "\n};\n"
    )


# ---------------------------------------------------------------- expressões comuns dos gates (sem $)
def published_exact(pairs):
    return " and ".join(
        f"exists (select 1 from public.network_consent_document d where d.purpose = '{p}' and d.version = '{v}' "
        f"and d.status = 'PUBLISHED' and d.content_sha256 = '{s}')" for p, v, s in pairs)


def retired_exact(pairs):
    return " and ".join(
        f"exists (select 1 from public.network_consent_document d where d.purpose = '{p}' and d.version = '{v}' "
        f"and d.status = 'RETIRED' and d.retired_at is not null and d.content_sha256 = '{s}')" for p, v, s in pairs)


PORTA_OIDS = ", ".join(f"to_regprocedure('public.{f}()')" for f in PORTAS)
COMMON = f"""  'executor', current_user,
  'portas_existem', (select count(*) from pg_proc p where p.oid in ({PORTA_OIDS})) = 3,
  'portas_fechadas_aos_clientes', not has_function_privilege('authenticated', 'public.network_discovery_open()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.network_discovery_open()', 'EXECUTE')
      and not has_function_privilege('authenticated', 'public.network_conversations_open()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.network_conversations_open()', 'EXECUTE')
      and not has_function_privilege('authenticated', 'public.network_connection_suspended()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.network_connection_suspended()', 'EXECUTE'),
  'portas_imutaveis_sem_argumentos', (select count(*) from pg_proc p where p.oid in ({PORTA_OIDS})
      and p.provolatile = 'i' and p.pronargs = 0 and p.prorettype = 'boolean'::regtype and not p.prosecdef
      and p.proconfig = array['search_path=""']) = 3,
  'funcoes_md5', (select md5(string_agg(p.oid::regprocedure::text || ':' || md5(p.prosrc) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid::regprocedure::text))
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname not in ('network_discovery_open', 'network_conversations_open', 'network_connection_suspended')),
  'portas_acl_md5', (select md5(string_agg(coalesce(p.proacl::text, '-'), ',' order by p.proname)) from pg_proc p where p.oid in ({PORTA_OIDS})),
  'participacoes_md5', md5(coalesce((select string_agg(p.user_id::text || '/' || p.status, ',' order by p.user_id) from public.network_participation p), '')),
  'consentimentos_md5', md5(coalesce((select string_agg(c.user_id::text || '/' || c.purpose || '/' || c.version || '/' || c.granted_at::text, ',' order by c.user_id, c.purpose) from public.network_consent c), '')),
  'eventos_consentimento_md5', md5(coalesce((select string_agg(e.user_id::text || '/' || e.purpose || '/' || e.version || '/' || e.action, ',' order by e.user_id, e.purpose, e.version, e.action) from public.network_consent_event e), '')),
  'participantes', (select count(*) from public.network_participation),
  'participantes_ativos', (select count(*) from public.network_participation p where p.status = 'ACTIVE'),
  'ativos_com_exemplar_disponivel', (select count(distinct p.user_id) from public.network_participation p
      join public.inventory i on i.owner_user_id = p.user_id
      join public.trade_availability t on t.inventory_id = i.id and t.state = 'AVAILABLE'
     where p.status in ('ACTIVE', 'PAUSED'))"""


def gate(title, name, body):
    return f"""/*
CI-OPEN-02 / 5429 — {title}. SOMENTE LEITURA (um SELECT, modo gate). Gerado por build_5429.py (não editar).
*/

select jsonb_build_object(
{COMMON},
{body}
) as {name};
"""


def pre_sql():
    old = [(p, v, s) for (p, v), (_, s) in PUBLISHED_5418.items()]
    return gate("PRE da abertura: estado homologado antes da 5429", "rede_open_pre", f"""  'descoberta_fechada', coalesce(not public.network_discovery_open(), false),
  'conversas_fechadas', coalesce(not public.network_conversations_open(), false),
  'suspensao_global_desligada', coalesce(not public.network_connection_suspended(), false),
  'documentos_2026_12_publicados_com_hash', {published_exact(old)},
  'so_os_tres_documentos_2026_12', (select count(*) from public.network_consent_document) = 3,
  'sem_autorizacao_lista_de_desejos', not exists (select 1 from public.network_consent c where c.purpose = 'WISHLIST_MATCHING'),
  'migration_5428_presente', to_regclass('public.network_decision') is not null and to_regclass('public.network_reviewer') is not null""")


def post_sql(new):
    old_age = [("AGE_DECLARATION", "2026-12", PUBLISHED_5418[("AGE_DECLARATION", "2026-12")][1])]
    newp = [(d["purpose"], d["version"], d["sha"]) for d in new]
    ret = [(p, v, PUBLISHED_5418[(p, v)][1]) for p, v in RETIRED]
    return gate("POST da abertura: documentos publicados e portas abertas", "rede_open_post", f"""  'descoberta_aberta', coalesce(public.network_discovery_open(), false),
  'conversas_abertas', coalesce(public.network_conversations_open(), false),
  'suspensao_global_desligada', coalesce(not public.network_connection_suspended(), false),
  'novos_documentos_publicados_com_hash', {published_exact(newp)},
  'declaracao_2026_12_mantida', {published_exact(old_age)},
  'termos_e_politica_2026_12_aposentados_sem_apagar', {retired_exact(ret)},
  'so_seis_documentos', (select count(*) from public.network_consent_document) = 6,
  'um_publicado_por_finalidade', (select count(*) from public.network_consent_document d where d.status = 'PUBLISHED') = 4,
  'sem_autorizacao_lista_de_desejos', not exists (select 1 from public.network_consent c where c.purpose = 'WISHLIST_MATCHING'),
  'ninguem_ativo_sem_novo_aceite', not exists (select 1 from public.network_participation p
      where public.network_status_for(p.user_id) ->> 'status' = 'ACTIVE'
        and not exists (select 1 from public.network_consent c where c.user_id = p.user_id and c.purpose = 'TERMS_OF_USE' and c.version = '2026-12.2'))""")


def state_sql(kind):
    want = {"open": (True, True, False), "closed": (False, False, False), "suspended": (True, True, True)}[kind]
    label = {"open": "Rede ABERTA", "closed": "Rede FECHADA (portas da 5429 revertidas)", "suspended": "Rede SUSPENSA (emergência)"}[kind]

    def exp(fn, val):
        return f"coalesce(public.{fn}(), {'false' if val else 'true'}) = {'true' if val else 'false'}"
    return gate(f"estado esperado: {label}", f"rede_estado_{kind}", f"""  'descoberta_{'aberta' if want[0] else 'fechada'}', {exp('network_discovery_open', want[0])},
  'conversas_{'abertas' if want[1] else 'fechadas'}', {exp('network_conversations_open', want[1])},
  'suspensao_global_{'ligada' if want[2] else 'desligada'}', {exp('network_connection_suspended', want[2])}""")


def porta(fn, value, comment):
    return f"""-- {comment}
create or replace function public.{fn}()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select {'true' if value else 'false'}
$fn$;
"""


def acl_check(label):
    lines = [f"  if has_function_privilege('{r}', 'public.{f}()', 'EXECUTE') then raise exception '{label}: {f} executável por {r}'; end if;"
             for f in PORTAS for r in ("anon", "authenticated")]
    return "\n".join(lines)


def header(title, what):
    return f"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: {title}
Versão......: 1.0 (CI-OPEN-02, rodada A — PROPOSTA, NÃO EXECUTADA). Gerada por build_5429.py (não editar).
{what}
================================================================
*/
begin;

set local lock_timeout = '5s';
"""


def migration(new):
    vals = ",\n  ".join(f"('{d['purpose']}', '{d['version']}', 'PUBLISHED', '{d['sha']}', now())" for d in new)
    old_rows = " or ".join(f"(d.purpose = '{p}' and d.version = '{v}' and d.status = 'PUBLISHED' and d.content_sha256 = '{s}')"
                           for (p, v), (_, s) in PUBLISHED_5418.items())
    new_rows = " or ".join(f"(d.purpose = '{d['purpose']}' and d.version = '{d['version']}' and d.status = 'PUBLISHED' and d.content_sha256 = '{d['sha']}')" for d in new)
    retired = " or ".join(f"(d.purpose = '{p}' and d.version = '{v}')" for p, v in RETIRED)
    return header("5429 - Abertura da Rede de Conexão Inteligente aos usuários existentes", """Contrato....: CI-01 §21 (abertura) + §21.2 (WISHLIST_MATCHING). Pacote CI-OPEN-02.
Escopo......: (1) Termos e Política 2026-12 → RETIRED (nada apagado; aceites e eventos históricos preservados);
              (2) Termos e Política 2026-12.2 e a autorização opcional WISHLIST_MATCHING 2026-12 → PUBLISHED, com o
              sha256 do site (web/lib/legal/published.generated.ts); quem participa fica em "requer atenção" até
              registrar os novos textos (network_status_for, 5409/5428 — inalterada);
              (3) network_discovery_open() e network_conversations_open() → true (mesma assinatura, volatilidade,
              search_path e privilégios). network_connection_suspended() NÃO muda (false).
Não altera..: nenhuma outra função, tabela, política, privilégio, participação ou autorização.
Pré-requisito: site com o registro gerado por build_5429.py já implantado (README, §3).""") + f"""
do $pre$
begin
  if coalesce(public.network_discovery_open(), true) or coalesce(public.network_conversations_open(), true) then
    raise exception '5429: portas já abertas; nada alterado';
  end if;
  if coalesce(public.network_connection_suspended(), true) then
    raise exception '5429: suspensão global ligada; nada alterado';
  end if;
  if (select count(*) from public.network_consent_document) <> 3
     or (select count(*) from public.network_consent_document d where {old_rows}) <> 3 then
    raise exception '5429: documentos da Rede diferentes dos publicados pela 5418; nada alterado';
  end if;
{acl_check('5429 PRE')}
end
$pre$;

update public.network_consent_document d
   set status = 'RETIRED', retired_at = now()
 where d.status = 'PUBLISHED' and ({retired});

insert into public.network_consent_document (purpose, version, status, content_sha256, published_at) values
  {vals};

{porta('network_discovery_open', True, 'Porta da descoberta (5409): aberta pela CI-OPEN-02. Só muda por migration.')}
{porta('network_conversations_open', True, 'Porta das conversas reais (5425): aberta pela CI-OPEN-02, com os novos Termos e Política publicados. Só muda por migration.')}
do $chk$
begin
  if not public.network_discovery_open() or not public.network_conversations_open() or public.network_connection_suspended() then
    raise exception '5429: portas em estado inesperado';
  end if;
  if (select count(*) from public.network_consent_document d where {new_rows}) <> 3
     or (select count(*) from public.network_consent_document d where d.status = 'RETIRED' and ({retired})) <> 2
     or (select count(*) from public.network_consent_document d where d.status = 'PUBLISHED') <> 4
     or (select count(*) from public.network_consent_document) <> 6 then
    raise exception '5429: publicação divergente';
  end if;
{acl_check('5429 POST')}
end
$chk$;

commit;
"""


def rollback_close():
    return header("ROLLBACK 5429 - fechar a Rede (reversão operacional das portas)", """Uso........: só com autorização expressa, pelo manifesto CI_OPEN_CLOSE_MANIFEST.txt (gates antes e depois).
Efeito.....: network_discovery_open() e network_conversations_open() → false (estado homologado anterior). Novas
              buscas, solicitações, aceites e mensagens param; históricos e leituras seguem as regras homologadas.
Mantém.....: documentos publicados, aceites, autorizações, conexões, conversas e dados — nada é apagado. Para só
              interromper interações por incidente, preferir EMERGENCY_suspend_interactions.sql.""") + f"""
do $pre$
begin
  if not coalesce(public.network_discovery_open(), false) or not coalesce(public.network_conversations_open(), false) then
    raise exception 'ROLLBACK 5429: a Rede não está aberta; nada alterado';
  end if;
end
$pre$;

{porta('network_discovery_open', False, 'Porta da descoberta (5409): fechada pela reversão da 5429. Só muda por migration.')}
{porta('network_conversations_open', False, 'Porta das conversas reais (5425): fechada pela reversão da 5429. Só muda por migration.')}
do $chk$
begin
  if public.network_discovery_open() or public.network_conversations_open() then
    raise exception 'ROLLBACK 5429: portas não fecharam';
  end if;
{acl_check('ROLLBACK 5429')}
end
$chk$;

commit;
"""


def emergency(suspend):
    verb = "suspender" if suspend else "retomar"
    return header(f"EMERGÊNCIA - {verb} novas interações da Rede (network_connection_suspended → {'true' if suspend else 'false'})",
                  f"""Uso........: incidente grave, com autorização do proprietário, pelo manifesto CI_OPEN_{'SUSPEND' if suspend else 'RESUME'}_MANIFEST.txt.
Efeito.....: {'bloqueia envio e aceite de solicitações e envio de mensagens (controle homologado da 5424/5425); leitura, histórico, bloqueio, denúncia e moderação continuam.' if suspend else 'devolve o estado normal da Rede aberta.'}
Mantém.....: portas de descoberta e conversas, documentos, aceites e dados; nada é apagado.""") + f"""
do $pre$
begin
  if coalesce(public.network_connection_suspended(), {'true' if suspend else 'false'}) = {'true' if suspend else 'false'} then
    raise exception 'EMERGÊNCIA: suspensão já está {'ligada' if suspend else 'desligada'}; nada alterado';
  end if;
end
$pre$;

{porta('network_connection_suspended', suspend, 'Suspensão administrativa global da Rede (5424): ' + ('LIGADA por incidente (CI-OPEN-02, procedimento de emergência).' if suspend else 'desligada (estado normal).') + ' Só muda por migration.')}
do $chk$
begin
  if public.network_connection_suspended() is distinct from {'true' if suspend else 'false'} then
    raise exception 'EMERGÊNCIA: estado inesperado';
  end if;
{acl_check('EMERGÊNCIA')}
end
$chk$;

commit;
"""


FILES = {
    "pre": "CI_OPEN_PRE_readonly.sql",
    "mig": "5429_open_network.sql",
    "post": "CI_OPEN_POST_readonly.sql",
    "open": "CI_OPEN_STATE_OPEN_readonly.sql",
    "closed": "CI_OPEN_STATE_CLOSED_readonly.sql",
    "suspended": "CI_OPEN_STATE_SUSPENDED_readonly.sql",
    "close": "ROLLBACK_5429_close_network.sql",
    "suspend": "EMERGENCY_suspend_interactions.sql",
    "resume": "EMERGENCY_resume_interactions.sql",
}
MANIFESTS = {
    "CI_OPEN_MANIFEST.txt": ("CI-OPEN-02 / 5429 — abertura da Rede (documentos + portas)", [("pre", "gate"), ("mig", "write"), ("post", "gate")]),
    "CI_OPEN_CLOSE_MANIFEST.txt": ("CI-OPEN-02 — reversão operacional: fechar a Rede (só com autorização expressa)", [("open", "gate"), ("close", "write"), ("closed", "gate")]),
    "CI_OPEN_SUSPEND_MANIFEST.txt": ("CI-OPEN-02 — emergência: suspender novas interações", [("open", "gate"), ("suspend", "write"), ("suspended", "gate")]),
    "CI_OPEN_RESUME_MANIFEST.txt": ("CI-OPEN-02 — emergência: retomar interações", [("suspended", "gate"), ("resume", "write"), ("open", "gate")]),
}


def build():
    new, errors = load_docs()
    if errors:
        return None, errors
    out = {
        GENERATED: generated_ts(new),
        FILES["pre"]: pre_sql(),
        FILES["mig"]: migration(new),
        FILES["post"]: post_sql(new),
        FILES["open"]: state_sql("open"),
        FILES["closed"]: state_sql("closed"),
        FILES["suspended"]: state_sql("suspended"),
        FILES["close"]: rollback_close(),
        FILES["suspend"]: emergency(True),
        FILES["resume"]: emergency(False),
    }
    for mname, (title, steps) in MANIFESTS.items():
        lines = [f"# {title} (STD-005 §3, executor v1.4). passo|arquivo|sha256|modo"]
        for i, (key, mode) in enumerate(steps, 1):
            lines.append(f"{i}|{PKG}\\{FILES[key]}|{sha_bytes(out[FILES[key]].encode('utf-8'))}|{mode}")
        out[mname] = "\n".join(lines) + "\n"
    return (out, new), []


def controls(out):
    """Controles do pacote (sem banco): gates só leitura, escrita restrita às portas e aos documentos."""
    e = []
    for k in ("pre", "post", "open", "closed", "suspended"):
        s = out[FILES[k]]
        body = re.sub(r"/\*.*?\*/", "", s, flags=re.S)
        if "$" in s or body.count(";") != 1 or not body.strip().lower().startswith("select"):
            e.append(f"{FILES[k]}: gate deve ser um único SELECT, sem $")
        if re.search(r"(?i)\b(insert|update|delete|create|alter|drop|grant|revoke|truncate|set)\b", body):
            e.append(f"{FILES[k]}: gate com escrita")
    for k, allowed in (("mig", {"network_discovery_open", "network_conversations_open"}),
                       ("close", {"network_discovery_open", "network_conversations_open"}),
                       ("suspend", {"network_connection_suspended"}), ("resume", {"network_connection_suspended"})):
        s = out[FILES[k]]
        fns = set(re.findall(r"create or replace function public\.(\w+)\(", s))
        if fns != allowed:
            e.append(f"{FILES[k]}: redefine {sorted(fns)} (permitido {sorted(allowed)})")
        if re.search(r"(?i)\b(drop|alter|grant|revoke|truncate|delete)\b", re.sub(r"/\*.*?\*/", "", s, flags=re.S)):
            e.append(f"{FILES[k]}: comando não permitido")
        if not s.rstrip().endswith("commit;") or "\nbegin;\n" not in s:
            e.append(f"{FILES[k]}: transação única ausente")
    mig = out[FILES["mig"]]
    writes = re.findall(r"(?i)\b(insert into|update)\s+([\w.]+)", re.sub(r"/\*.*?\*/", "", mig, flags=re.S))
    if {t for _, t in writes} != {"public.network_consent_document"}:
        e.append(f"5429 escreve fora de network_consent_document: {writes}")
    if "network_connection_suspended()\nreturns" in mig:
        e.append("5429 não pode redefinir a suspensão global")
    if "select true" not in mig or mig.count("select true") != 2:
        e.append("5429 deve abrir exatamente as duas portas")
    return e


def main():
    built, errors = build()
    if errors:
        print("RECUSADO:")
        for x in errors:
            print("  -", x)
        print("Nada gerado.")
        sys.exit(2)
    out, new = built
    errs = controls(out)
    if errs:
        print("CONTROLES REPROVADOS:")
        for x in errs:
            print("  -", x)
        sys.exit(3)
    check = "--check" in sys.argv
    diverge = []
    for path, text in out.items():
        full = path if os.path.isabs(path) else os.path.join(HERE, path)
        if check:
            try:
                with open(full, encoding="utf-8", newline="") as f:
                    if f.read() != text:
                        diverge.append(path)
            except FileNotFoundError:
                diverge.append(path)
        else:
            with open(full, "w", encoding="utf-8", newline="\n") as f:
                f.write(text)
    sums_path = os.path.join(HERE, "PACKAGE_SHA256SUMS.txt")
    names = sorted(n for n in os.listdir(HERE) if os.path.isfile(os.path.join(HERE, n)) and n != "PACKAGE_SHA256SUMS.txt")
    sums = []
    for n in names:
        content = out[n].encode("utf-8") if n in out else open(os.path.join(HERE, n), "rb").read()
        sums.append(f"{sha_bytes(content)}  {n}")
    sums.append(f"{sha_bytes(out[GENERATED].encode('utf-8'))}  ../../../web/lib/legal/published.generated.ts")
    for _, _, name in NEW:
        sums.append(f"{sha_bytes(read(name))}  ../../../web/content/legal/{name}")
    sums_text = "\n".join(sums) + "\n"
    if check:
        try:
            with open(sums_path, encoding="utf-8", newline="") as f:
                if f.read() != sums_text:
                    diverge.append("PACKAGE_SHA256SUMS.txt")
        except FileNotFoundError:
            diverge.append("PACKAGE_SHA256SUMS.txt")
    else:
        with open(sums_path, "w", encoding="utf-8", newline="\n") as f:
            f.write(sums_text)
    if check:
        print("CHECK:", "FAIL — divergem do gerador: " + ", ".join(os.path.basename(d) for d in diverge) if diverge else "PASS (arquivos = gerador; controles do pacote PASS)")
        sys.exit(1 if diverge else 0)
    for d in new:
        print(d["purpose"], d["version"], d["file"], d["sha"])
    for m in MANIFESTS:
        print(m, sha_bytes(out[m].encode("utf-8")))
        print(out[m], end="")


if __name__ == "__main__":
    main()
