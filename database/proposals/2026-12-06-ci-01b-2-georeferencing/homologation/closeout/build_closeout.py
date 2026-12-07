"""CI-01B-2 / Gate 5B-C — encerramento administrativo da conta TEST (pacote excepcional, NÃO genérico).

Revisão CI-01B-2-GATE5B-C-CLOSEOUT-CORRECTION-01 (achados da auditoria independente):
  P1-1 fecho completo das cascatas (recursivo, com ciclos e chaves compostas) + gatilhos de exclusão,
       comparado a uma lista explícita (ALLOWLIST); P2-1 invariantes globais no PRE e prova dos demais
       titulares dentro do WRITE sob REPEATABLE READ; P2-3 esquema auth só pela lista; P2-4 visibilidade
       total (superusuário ou BYPASSRLS) e leitura de todas as relações do fecho; P2-5 Storage ampliado e
       condição de tokens expirados verificada no banco; P2-6 VERIFY em duas tentativas; P3 datas sem
       dependência de fuso, bind lendo a saída do IDENT, registro de hashes, arquivos fechados.

Modos:
  python build_closeout.py templates
  python build_closeout.py bind --ident <passo01.stdout.json do IDENT> --janela-inicio <UTC> --janela-fim <UTC>
                                --saida-utc <UTC do logout da sessão TEST> [--jwt-min 60]
      Pede o UUID da conta TEST (painel → Authentication → Users) sem eco e sem gravar; confere que a
      impressão digital dele é a devolvida pelo IDENT; confere o fecho do IDENT contra a ALLOWLIST; gera
      bound/ (fora do git) com PRE/WRITE/POST preenchidos, manifestos CLOSE, VERIFY_1, VERIFY_2 e BIND_RECORD.

Nenhum arquivo gerado contém UUID, e-mail ou outro dado pessoal.
"""
import argparse
import getpass
import hashlib
import json
import os
import re
import sys
from datetime import datetime, timedelta, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
REL = "database\\proposals\\2026-12-06-ci-01b-2-georeferencing\\homologation\\closeout\\"
USERNAME = "homolog_ci01b2"
PH_SHA = "<<TITULAR_SHA256>>"
PH_FECHO = "<<FECHO_MD5>>"
PH_INI = "<<JANELA_INICIO>>"
PH_FIM = "<<JANELA_FIM>>"
PH_NAO_ANTES = "<<NAO_ANTES>>"

# ------------------------------------------------------------------ lista explícita do fecho
# Chave de aresta: filho(colunas)>pai:ação (ação de ON DELETE do pg_constraint: c cascade, r restrict,
# a no action, n set null, d set default). Chave de gatilho: T:esquema.tabela:nome (gatilhos de usuário com
# evento DELETE nas tabelas alcançadas por cascata, com tgtype e função; 27 = linha+BEFORE+DELETE+UPDATE,
# 25 = linha+AFTER+DELETE+UPDATE). Política: PROPRIOS = pode ter linhas do próprio titular
# (removidas pela exclusão); ZERO = precisa ter zero linhas alcançáveis a partir do titular.
# Qualquer aresta ou gatilho do fecho que NÃO esteja aqui → STOP no bind (e o PRE/WRITE exigem a mesma
# impressão do fecho). Entradas ausentes do fecho real não são problema (são informadas no bind).
ALLOWLIST = {
    # --- raiz auth.users, esquema public (derivado das migrations 1000–6117)
    "public.user_profile(id)>auth.users:c": ("PROPRIOS", "perfil 1:1 do titular (1000)"),
    "public.inventory(owner_user_id)>auth.users:r": ("PROPRIOS", "inventário 1:1 (5000); removido explicitamente antes da conta"),
    "public.collector_postal_check(user_id)>auth.users:c": ("PROPRIOS", "controle do CEP do titular, só instantes após D2 (5410)"),
    "public.admin_user(id)>auth.users:c": ("ZERO", "papel administrativo — conta TEST não pode tê-lo (1050)"),
    "public.admin_user(granted_by)>auth.users:n": ("ZERO", "concessões feitas pelo titular (1050)"),
    "public.admin_action_log(actor_id)>auth.users:n": ("ZERO", "log administrativo (1070)"),
    "public.admin_action_log(target_user_id)>auth.users:n": ("ZERO", "log administrativo (1070)"),
    "public.catalog_admin_action_log(actor_id)>auth.users:n": ("ZERO", "log do catálogo (2010)"),
    "public.catalog_import_job(initiated_by)>auth.users:n": ("ZERO", "importação do catálogo (2060)"),
    "public.catalog_variant_import_job(initiated_by)>auth.users:n": ("ZERO", "importação de variantes (2136)"),
    "public.collection(owner_user_id)>auth.users:r": ("ZERO", "coleções (5030)"),
    "public.bulk_operation(owner_user_id)>auth.users:r": ("ZERO", "operações em lote (5142)"),
    "public.collection_creation_request(owner_user_id)>auth.users:r": ("ZERO", "solicitações de coleção (5166)"),
    "public.collection_master_set_finish(adopted_by_user_id)>auth.users:r": ("ZERO", "acabamento de master set (5184)"),
    "public.storage_container_creation_request(owner_user_id)>auth.users:r": ("ZERO", "solicitações de contêiner (5215)"),
    "public.binder_activity_event(owner_user_id)>auth.users:c": ("ZERO", "atividade do fichário (5267)"),
    "public.binder_activity_coverage(owner_user_id)>auth.users:c": ("ZERO", "cobertura de atividade (5267)"),
    "public.binder_activity_item(event_id)>public.binder_activity_event:c": ("ZERO", "2ª camada da atividade (5267)"),
    "public.collection_membership(user_id)>auth.users:c": ("ZERO", "participação em coleção (5300)"),
    "public.collection_membership(invited_by)>auth.users:c": ("ZERO", "convites feitos pelo titular (5300)"),
    "public.collection_membership_epoch(membership_id)>public.collection_membership:c": ("ZERO", "2ª camada da participação (5391)"),
    "public.card_favorite(user_id)>auth.users:c": ("ZERO", "favoritos (5335)"),
    "public.card_wishlist_entry(user_id)>auth.users:c": ("ZERO", "lista de desejos (5345)"),
    "public.collection_activity_event(owner_user_id)>auth.users:c": ("ZERO", "auditoria de coleção (5394)"),
    "public.collector_location(user_id)>auth.users:c": ("ZERO", "localização — removida no D2 (5408)"),
    "public.network_participation(user_id)>auth.users:c": ("ZERO", "Rede (5409)"),
    "public.network_consent(user_id)>public.network_participation:c": ("ZERO", "2ª camada da Rede (5409)"),
    "public.network_consent_event(user_id)>auth.users:c": ("ZERO", "eventos de consentimento (5409)"),
    "public.card_primary_species(resolved_by_user_id)>auth.users:n": ("ZERO", "curadoria de espécie (6112)"),
    "public.collection_pokedex_position_assignment(assigned_by_user_id)>auth.users:n": ("ZERO", "posição na Pokédex (6117)"),
    # --- dependências confirmadas pela sondagem LIVE run-20261207T012121Z (migrations/ e proposals/), todas ZERO
    "public.pokedex_species_favorite(user_id)>auth.users:c": ("ZERO", "favoritos da Pokédex (migrations/6136); conta TEST não favorita"),
    "public.pricing_admin_action_log(actor_id)>auth.users:n": ("ZERO", "log administrativo de preços (migrations/3937); SET NULL alteraria log alheio"),
    "public.pricing_manual_price(actor_id)>auth.users:n": ("ZERO", "preço manual (migrations/3967); SET NULL alteraria dado administrativo"),
    "public.pricing_refresh_policy(updated_by)>auth.users:n": ("ZERO", "política de atualização de preços (migrations/3937)"),
    "public.v1_13_barrier_identity(user_id)>auth.users:c": ("ZERO", "identidades da barreira 5389 (proposals/…/5389); conta TEST fora da barreira"),
    # --- raiz public.inventory
    "public.physical_card(inventory_id)>public.inventory:r": ("ZERO", "exemplares (5010)"),
    "public.storage_container(inventory_id)>public.inventory:r": ("ZERO", "contêineres (5020)"),
    "internal.f1_physical_card_exit(inventory_id)>public.inventory:c": ("ZERO", "histórico F1 (5405) — nunca tocar dado F1"),
    "internal.f1_inventory_check(inventory_id)>public.inventory:c": ("ZERO", "histórico F1 (5405)"),
    "internal.f1_history_floor(inventory_id)>public.inventory:c": ("ZERO", "histórico F1 (5405)"),
    # --- esquema auth (GoTrue): só dados de autenticação do próprio titular. Lista FECHADA: tabela auth
    # nova ou com ação diferente no fecho → STOP e emenda auditada desta lista.
    "auth.identities(user_id)>auth.users:c": ("PROPRIOS", "identidades de login do titular"),
    "auth.sessions(user_id)>auth.users:c": ("PROPRIOS", "sessões (zero exigido pela condição de saída)"),
    "auth.refresh_tokens(session_id)>auth.sessions:c": ("PROPRIOS", "tokens de renovação das sessões do titular"),
    "auth.mfa_amr_claims(session_id)>auth.sessions:c": ("PROPRIOS", "declarações de autenticação das sessões"),
    "auth.mfa_factors(user_id)>auth.users:c": ("PROPRIOS", "fatores de MFA do titular"),
    "auth.mfa_challenges(factor_id)>auth.mfa_factors:c": ("PROPRIOS", "desafios dos fatores do titular"),
    "auth.one_time_tokens(user_id)>auth.users:c": ("PROPRIOS", "tokens de uso único do titular"),
    # GoTrue, confirmadas pela sondagem LIVE; recursos que a conta TEST não usa → ZERO (linha presente = STOP)
    "auth.mfa_recovery_code_sets(user_id)>auth.users:c": ("ZERO", "códigos de recuperação de MFA; conta TEST sem MFA"),
    "auth.mfa_recovery_code_sets(mfa_factor_id)>auth.mfa_factors:c": ("ZERO", "códigos de recuperação por fator; conta TEST sem MFA"),
    "auth.mfa_recovery_codes(mfa_recovery_code_set_id)>auth.mfa_recovery_code_sets:c": ("ZERO", "códigos de recuperação; conta TEST sem MFA"),
    "auth.oauth_authorizations(user_id)>auth.users:c": ("ZERO", "autorizações OAuth; conta TEST sem OAuth"),
    "auth.oauth_consents(user_id)>auth.users:c": ("ZERO", "consentimentos OAuth; conta TEST sem OAuth"),
    "auth.scim_users(user_id)>auth.users:n": ("ZERO", "vínculo SCIM (SET NULL); conta TEST sem SCIM"),
    "auth.webauthn_challenges(user_id)>auth.users:c": ("ZERO", "desafios de passkey; conta TEST sem passkey"),
    "auth.webauthn_credentials(user_id)>auth.users:c": ("ZERO", "passkeys; conta TEST sem passkey"),
    # --- gatilhos com evento DELETE nas tabelas alcançadas por cascata
    "T:public.binder_activity_event:trg_bae_immutable:27:public.binder_activity_event_guard": ("ZERO", "imutabilidade (5267); não dispara: zero linhas"),
    "T:public.binder_activity_item:trg_bai_immutable:27:public.binder_activity_item_guard": ("ZERO", "imutabilidade (5267); não dispara: zero linhas"),
    "T:public.collector_location:trg_collector_location_forget_postal_check:25:public.collector_postal_check_forget": ("ZERO", "esquecimento do CEP (5410); não dispara: zero linhas"),
}
PROPRIOS = sorted(k for k, (p, _) in ALLOWLIST.items() if p == "PROPRIOS" and not k.startswith("T:"))
MINIMO = ["public.user_profile(id)>auth.users:c", "public.inventory(owner_user_id)>auth.users:r",
          "public.collector_postal_check(user_id)>auth.users:c"]

# ------------------------------------------------------------------ fragmentos SQL


def sha(expr):
    return f"encode(sha256(convert_to(({expr})::text, 'UTF8')), 'hex')"


ROOTS = "('auth.users'::regclass, 'public.inventory'::regclass)"

# Fecho de cascata a partir das duas raízes: toda FK cujo pai é raiz ou tabela alcançada por CASCADE.
# Segue só arestas 'c' (as demais são folhas que exigem zero linhas, ou PROPRIOS no caso do inventário);
# ciclo: a aresta entra, mas não é expandida. caminho = oids das restrições da raiz até a aresta.
CTE = (
    "with recursive a(con, filho, pai, acao, raiz, visitados, ciclo, caminho) as ("
    " select c.oid, c.conrelid, c.confrelid, c.confdeltype::text, c.confrelid, array[c.confrelid, c.conrelid]::oid[],"
    " c.conrelid = c.confrelid, array[c.oid]::oid[]"
    f" from pg_catalog.pg_constraint c where c.contype = 'f' and c.confrelid in {ROOTS}"
    " union all"
    " select c.oid, c.conrelid, c.confrelid, c.confdeltype::text, a.raiz, a.visitados || c.conrelid,"
    " c.conrelid = any(a.visitados), a.caminho || c.oid"
    " from a join pg_catalog.pg_constraint c on c.contype = 'f' and c.confrelid = a.filho"
    " where a.acao = 'c' and not a.ciclo)"
)
EDGE_KEY = (
    "(select cn.nspname::text || '.' || ct.relname::text || '('"
    " || (select string_agg(att.attname::text, ',' order by u.ord) from unnest(k.conkey) with ordinality u(n, ord)"
    " join pg_catalog.pg_attribute att on att.attrelid = k.conrelid and att.attnum = u.n)"
    " || ')>' || pn.nspname::text || '.' || pt.relname::text || ':' || k.confdeltype::text"
    " from pg_catalog.pg_constraint k"
    " join pg_catalog.pg_class ct on ct.oid = k.conrelid join pg_catalog.pg_namespace cn on cn.oid = ct.relnamespace"
    " join pg_catalog.pg_class pt on pt.oid = k.confrelid join pg_catalog.pg_namespace pn on pn.oid = pt.relnamespace"
    " where k.oid = a.con)"
)
# Tabelas cujas linhas a exclusão remove: as raízes e os filhos de arestas CASCADE.
CASCADE_TABLES = (
    f"(select rr.oid from pg_catalog.pg_class rr where rr.oid in {ROOTS}"
    f" union select a.filho from ({CTE} select a.filho from a where a.acao = 'c') a)"
)
# Chave do gatilho: tabela, nome, tipo/eventos (tgtype: bit 1 linha, 2 BEFORE, 8 DELETE, 16 UPDATE...) e função
# (esquema.nome): recriar com outro nível/evento ou trocar a função muda a impressão. O corpo da função não entra.
TRIGGER_KEYS = (
    "(select 'T:' || tn.nspname::text || '.' || tc.relname::text || ':' || tg.tgname::text"
    " || ':' || tg.tgtype::integer::text || ':' || fn.nspname::text || '.' || fp.proname::text as k"
    " from pg_catalog.pg_trigger tg join pg_catalog.pg_class tc on tc.oid = tg.tgrelid"
    " join pg_catalog.pg_namespace tn on tn.oid = tc.relnamespace"
    " join pg_catalog.pg_proc fp on fp.oid = tg.tgfoid join pg_catalog.pg_namespace fn on fn.oid = fp.pronamespace"
    f" where not tg.tgisinternal and (tg.tgtype::integer & 8) <> 0 and tg.tgrelid in {CASCADE_TABLES})"
)
FECHO_KEYS = f"(select distinct {EDGE_KEY} as k from ({CTE} select * from a) a union select t.k from {TRIGGER_KEYS} t)"
FECHO_MD5 = f"(select md5(coalesce(string_agg(f.k, ',' order by f.k collate \"C\"), '')) from {FECHO_KEYS} f)"
FECHO_LIST = f"(select coalesce(jsonb_agg(f.k order by f.k collate \"C\"), '[]'::jsonb) from {FECHO_KEYS} f)"
# Toda tabela do fecho legível pelo papel; arestas ligadas diretamente às raízes com uma coluna só.
FECHO_LEGIVEL = (
    f"not exists (select 1 from ({CTE} select a.filho from a) f where not has_table_privilege(f.filho, 'SELECT'))"
)
RAIZ_SIMPLES = (
    "not exists (select 1 from pg_catalog.pg_constraint c"
    f" where c.contype = 'f' and c.confrelid in {ROOTS} and cardinality(c.conkey) <> 1)"
)
VISIBILIDADE = "coalesce((select rl.rolsuper or rl.rolbypassrls from pg_catalog.pg_roles rl where rl.rolname = current_user), false)"
LEITURA_GUARDAS = (
    "coalesce(has_table_privilege('storage.objects', 'SELECT') and has_table_privilege('storage.buckets', 'SELECT')"
    " and has_table_privilege('storage.s3_multipart_uploads', 'SELECT') and has_table_privilege('auth.sessions', 'SELECT')"
    " and has_table_privilege('public.v1_13_barrier_identity', 'SELECT'), false)"
)
PRIVS = (
    "coalesce(has_table_privilege('auth.users', 'DELETE') and has_table_privilege('auth.users', 'UPDATE')"
    " and has_table_privilege('public.inventory', 'DELETE') and has_table_privilege('public.inventory', 'UPDATE')"
    " and has_table_privilege('public.user_profile', 'UPDATE'), false)"
)
GLOBAL_INVARIANTS = [
    ("sem_inventario_orfao", "not exists (select 1 from public.inventory i where not exists (select 1 from auth.users u where u.id = i.owner_user_id))"),
    ("sem_controle_orfao", "not exists (select 1 from public.collector_postal_check k where not exists (select 1 from auth.users u where u.id = k.user_id))"),
    ("sem_cep_orfao", "not exists (select 1 from public.collector_postal_check c where c.postal_code is not null and not exists (select 1 from public.collector_location l where l.user_id = c.user_id))"),
]


def ep(col):
    """Instante como segundos desde a época: texto sem dependência de fuso ou DateStyle."""
    return f"coalesce(extract(epoch from {col})::text, '-')"


def tx(col):
    return f"coalesce(({col})::text, '-')"


def outros(target):
    """Estado dos DEMAIS titulares (alvo excluído pela impressão digital), em texto determinístico."""
    loc = " || '/' || ".join([tx("l.user_id"), tx("l.country_code"), tx("l.federative_unit_code"), tx("l.municipality_code"),
                              tx("l.neighborhood"), tx("l.postal_code"), tx("l.postal_code_status"),
                              ep("l.postal_code_confirmed_at"), ep("l.created_at"), ep("l.updated_at")])
    chk = " || '/' || ".join([tx("k.user_id"), tx("k.postal_code"), tx("k.municipality_code"), tx("k.result"), ep("k.checked_at"),
                              "coalesce((select string_agg(extract(epoch from q.t)::text, ';' order by q.o) from unnest(k.attempts) with ordinality q(t, o)), '-')"])
    par = " || '/' || ".join([tx("n.user_id"), tx("n.status"), tx("n.nickname"), tx("n.nickname_key"), tx("n.reach"),
                              ep("n.nickname_changed_at"), ep("n.activated_at"), ep("n.paused_at"), ep("n.left_at"),
                              ep("n.created_at"), ep("n.updated_at")])
    parts = [
        f"(select md5(coalesce(string_agg(u.id::text, ',' order by u.id), '')) from auth.users u where {sha('u.id')} <> {target})",
        f"(select md5(coalesce(string_agg(p.id::text || '/' || p.username, ',' order by p.id), '')) from public.user_profile p where {sha('p.id')} <> {target})",
        f"(select md5(coalesce(string_agg(i.id::text || '/' || i.owner_user_id::text, ',' order by i.id), '')) from public.inventory i where {sha('i.owner_user_id')} <> {target})",
        f"(select md5(coalesce(string_agg({loc}, ',' order by l.user_id), '')) from public.collector_location l where {sha('l.user_id')} <> {target})",
        f"(select md5(coalesce(string_agg({chk}, ',' order by k.user_id), '')) from public.collector_postal_check k where {sha('k.user_id')} <> {target})",
        f"(select md5(coalesce(string_agg({par}, ',' order by n.user_id), '')) from public.network_participation n where {sha('n.user_id')} <> {target})",
    ]
    return "md5(concat_ws('#', " + ", ".join(parts) + "))"


def guards(u, inv):
    """Guardas sobre o titular (u) e o inventário (inv). Redundantes com a varredura do fecho, mas legíveis
    no gate (sem SQL dinâmico) e com nome no erro."""
    return [
        ("conta_existe", f"exists (select 1 from auth.users x where x.id = {u})"),
        ("inventario_unico", f"(select count(*) from public.inventory x where x.owner_user_id = {u}) = 1"),
        ("nao_administrador", f"not exists (select 1 from public.admin_user x where x.id = {u})"),
        ("fora_da_barreira", f"not exists (select 1 from public.v1_13_barrier_identity x where x.user_id = {u})"),
        ("sem_localizacao", f"not exists (select 1 from public.collector_location x where x.user_id = {u})"),
        ("sem_rede", f"not exists (select 1 from public.network_participation x where x.user_id = {u})"
                     f" and not exists (select 1 from public.network_consent x where x.user_id = {u})"
                     f" and not exists (select 1 from public.network_consent_event x where x.user_id = {u})"),
        ("sem_colecoes", f"not exists (select 1 from public.collection x where x.owner_user_id = {u})"
                         f" and not exists (select 1 from public.collection_membership x where x.user_id = {u} or x.invited_by = {u})"
                         f" and not exists (select 1 from public.collection_master_set_finish x where x.adopted_by_user_id = {u})"),
        ("sem_solicitacoes", f"not exists (select 1 from public.collection_creation_request x where x.owner_user_id = {u})"
                             f" and not exists (select 1 from public.storage_container_creation_request x where x.owner_user_id = {u})"
                             f" and not exists (select 1 from public.bulk_operation x where x.owner_user_id = {u})"),
        ("sem_exemplares", f"not exists (select 1 from public.physical_card x where x.inventory_id = {inv})"),
        ("sem_conteineres", f"not exists (select 1 from public.storage_container x where x.inventory_id = {inv})"),
        ("sem_historico_f1", f"not exists (select 1 from internal.f1_physical_card_exit x where x.inventory_id = {inv})"
                             f" and not exists (select 1 from internal.f1_inventory_check x where x.inventory_id = {inv})"
                             f" and not exists (select 1 from internal.f1_history_floor x where x.inventory_id = {inv})"),
        ("sem_favoritos_desejos", f"not exists (select 1 from public.card_favorite x where x.user_id = {u})"
                                  f" and not exists (select 1 from public.card_wishlist_entry x where x.user_id = {u})"),
        ("sem_atividade", f"not exists (select 1 from public.binder_activity_event x where x.owner_user_id = {u})"
                          f" and not exists (select 1 from public.binder_activity_coverage x where x.owner_user_id = {u})"
                          f" and not exists (select 1 from public.collection_activity_event x where x.owner_user_id = {u})"),
        ("sem_arquivos", f"not exists (select 1 from storage.objects x where x.owner = {u} or x.owner_id = ({u})::text)"
                         f" and not exists (select 1 from storage.buckets x where x.owner = {u} or x.owner_id = ({u})::text)"
                         f" and not exists (select 1 from storage.s3_multipart_uploads x where x.owner_id = ({u})::text)"),
        ("sem_sessoes", f"not exists (select 1 from auth.sessions x where x.user_id = {u})"),
    ]


COMMON_STATE = [
    ("executor", "current_user"),
    # Barreira 5389 (V1-13) é informativa: OPEN é o estado canônico de Production desde 2026-11-27 (G5). Nomes
    # diferentes de `barreira`/`identidades_teste` porque o executor exige CLOSED/0 nessas chaves (precedente
    # F1-A1, G-V02). O que importa aqui é a conta TEST fora da barreira (guarda fora_da_barreira).
    ("barreira_5389_modo", "(select s.mode from public.v1_13_barrier_state s where s.id = 1)"),
    ("identidades_5389", "(select count(*) from public.v1_13_barrier_identity)"),
    ("descoberta_fechada", "coalesce(not public.network_discovery_open(), false)"),
    ("visibilidade_total", VISIBILIDADE),
    ("leitura_guardas", LEITURA_GUARDAS),
    ("fecho_legivel", FECHO_LEGIVEL),
    ("raiz_simples", RAIZ_SIMPLES),
]

FROM_TARGET = (
    "from (select a.n, a.uid, (select i.id from public.inventory i where i.owner_user_id = a.uid) as inv"
    f" from (select (select count(*) from public.user_profile p where p.username = '{USERNAME}') as n,"
    f" (select p.id from public.user_profile p where p.username = '{USERNAME}') as uid) a) b"
)


def obj(pairs):
    body = ",\n  ".join(f"'{k}', {v}" for k, v in pairs)
    return f"jsonb_build_object(\n  {body}\n)"


def guard_pairs():
    return [(k, f"coalesce(b.uid is not null and b.inv is not null and ({e}), false)") for k, e in guards("b.uid", "b.inv")]


def header(title, lines):
    return "/*\n" + title + "\n" + "\n".join(lines) + "\n*/\n\n"


def ident_sql():
    pairs = COMMON_STATE + [
        ("candidato_unico", "coalesce(b.n = 1 and b.uid is not null, false)"),
        ("titular_sha256", f"case when b.n = 1 then {sha('b.uid')} end"),
        ("criada_em_epoch", "(select extract(epoch from x.created_at)::bigint from auth.users x where x.id = b.uid)"),
        ("ultimo_login_epoch", "(select extract(epoch from x.last_sign_in_at)::bigint from auth.users x where x.id = b.uid)"),
        ("contas", "(select count(*) from auth.users)"),
        ("mais_de_uma_conta", "coalesce((select count(*) from auth.users) > 1, false)"),
        ("fecho", FECHO_LIST),
        ("fecho_md5", FECHO_MD5),
        ("pode_excluir_conta", PRIVS),
    ] + GLOBAL_INVARIANTS + guard_pairs()
    return header(
        "CI-01B-2 / Gate 5B-C — IDENT: identificação da conta TEST, SOMENTE LEITURA (um SELECT, modo gate).",
        [
            f"Localiza a conta pelo marcador funcional '{USERNAME}' e devolve só a impressão digital SHA-256 do UUID, os",
            "instantes de criação e último login (segundos desde a época; conta de teste), as guardas, as invariantes globais",
            "e o FECHO de cascata (arestas e gatilhos de exclusão, nomes de tabela apenas). Nenhum UUID, e-mail ou dado de",
            "outro titular. PASS = todos os booleanos true. A saída (passo01.stdout.json) é a entrada do bind.",
        ],
    ) + "select " + obj(pairs) + " as ci01b2_closeout_ident\n" + FROM_TARGET + ";\n"


def pre_sql():
    pairs = COMMON_STATE + [
        ("candidato_unico", "coalesce(b.n = 1 and b.uid is not null, false)"),
        ("impressao_confere", f"coalesce({sha('b.uid')} = '{PH_SHA}', false)"),
        ("criada_na_janela", f"coalesce((select x.created_at >= timestamptz '{PH_INI}' and x.created_at < timestamptz '{PH_FIM}' from auth.users x where x.id = b.uid), false)"),
        ("tokens_expirados", f"coalesce(now() >= timestamptz '{PH_NAO_ANTES}', false)"),
        ("contas", "(select count(*) from auth.users)"),
        ("mais_de_uma_conta", "coalesce((select count(*) from auth.users) > 1, false)"),
        ("fecho_confere", f"coalesce({FECHO_MD5} = '{PH_FECHO}', false)"),
        ("pode_excluir_conta", PRIVS),
        ("outros_md5", outros(f"'{PH_SHA}'")),
        ("fecho_md5", FECHO_MD5),
    ] + GLOBAL_INVARIANTS + guard_pairs()
    return header(
        "CI-01B-2 / Gate 5B-C — PRE do encerramento, SOMENTE LEITURA (um SELECT, modo gate). MODELO: só executável preenchido por `build_closeout.py bind`.",
        [
            "Identidade (marcador + impressão autorizada + janela), tokens da sessão TEST expirados, fecho igual ao do",
            "IDENT, guardas, invariantes globais (antecipadas do POST: um POST não pode reprovar por estado anterior).",
            "Devolve `outros_md5` e `fecho_md5`, que o executor compara com o POST da mesma execução.",
        ],
    ) + "select " + obj(pairs) + " as ci01b2_closeout_pre\n" + FROM_TARGET + ";\n"


def post_sql():
    pairs = COMMON_STATE + [
        ("titular_ausente", f"not exists (select 1 from auth.users u where {sha('u.id')} = '{PH_SHA}')"),
        ("marcador_livre", f"not exists (select 1 from public.user_profile p where p.username = '{USERNAME}')"),
        ("sem_perfil_residual", f"not exists (select 1 from public.user_profile p where {sha('p.id')} = '{PH_SHA}')"),
        ("sem_inventario_residual", f"not exists (select 1 from public.inventory i where {sha('i.owner_user_id')} = '{PH_SHA}')"),
        ("sem_controle_residual", f"not exists (select 1 from public.collector_postal_check k where {sha('k.user_id')} = '{PH_SHA}')"),
        ("sem_localizacao_residual", f"not exists (select 1 from public.collector_location l where {sha('l.user_id')} = '{PH_SHA}')"),
        ("sem_sessoes_residuais", f"not exists (select 1 from auth.sessions s where {sha('s.user_id')} = '{PH_SHA}')"),
        ("sem_arquivos_residuais", f"not exists (select 1 from storage.objects o where {sha('o.owner')} = '{PH_SHA}' or {sha('o.owner_id')} = '{PH_SHA}')"
                                   f" and not exists (select 1 from storage.buckets o where {sha('o.owner')} = '{PH_SHA}' or {sha('o.owner_id')} = '{PH_SHA}')"
                                   f" and not exists (select 1 from storage.s3_multipart_uploads o where {sha('o.owner_id')} = '{PH_SHA}')"),
        ("contas", "(select count(*) from auth.users)"),
        ("localizacoes", "(select count(*) from public.collector_location)"),
        ("controles", "(select count(*) from public.collector_postal_check)"),
        ("outros_md5", outros(f"'{PH_SHA}'")),
        ("fecho_md5", FECHO_MD5),
    ] + GLOBAL_INVARIANTS
    return header(
        "CI-01B-2 / Gate 5B-C — POST do encerramento, SOMENTE LEITURA (um SELECT, modo gate). MODELO: só executável preenchido por `build_closeout.py bind`.",
        [
            "Evidência DEPOIS do COMMIT: não desfaz nada. Prova a ausência da conta e de resíduos (inclusive Storage e",
            "sessões), as invariantes globais e (pelo executor) `outros_md5`/`fecho_md5` iguais aos do PRE. Reprovação com",
            "`titular_ausente` = true significa COMMIT confirmado e POST reprovado: diagnóstico (README §19), nunca novo WRITE.",
            "Também é o arquivo do VERIFY (recuperação após interrupção).",
        ],
    ) + "select " + obj(pairs) + "\n  as ci01b2_closeout_post;\n"


def write_sql():
    g = guards("v_uid", "v_inv")
    checks = "\n".join(f"  if not ({e}) then\n    raise exception 'CLOSEOUT STOP: guarda {k}';\n  end if;" for k, e in g)
    inv_checks = "\n".join(f"  if not ({e}) then\n    raise exception 'CLOSEOUT STOP: invariante {k}';\n  end if;" for k, e in GLOBAL_INVARIANTS)
    proprios = "array[" + ", ".join(f"'{k}'" for k in PROPRIOS) + "]::text[]"
    outros_w = outros("v_sha")
    return header(
        "CI-01B-2 / Gate 5B-C — WRITE: encerramento administrativo da conta TEST (transação única, REPEATABLE READ). MODELO: só executável preenchido por `build_closeout.py bind`.",
        [
            "Escopo: exclusivamente a conta cuja impressão digital SHA-256 do UUID é a autorizada, com o marcador",
            f"'{USERNAME}', criada na janela autorizada, sem sessões e com tokens expirados. Não é mecanismo genérico.",
            "Ordem: confere o modelo e o papel → trava perfil → conta → inventário → revalida identidade, fecho e guardas →",
            "conta, para CADA caminho do fecho de cascata (recursivo, chaves compostas), as linhas alcançáveis a partir do",
            "titular (só arestas PROPRIOS podem ter linhas) → captura o estado dos demais titulares → remove o inventário",
            "(id + titular) e a conta (id) → confere zero resíduo nas arestas diretas, invariantes globais e estado dos",
            "demais titulares IDÊNTICO no mesmo instantâneo (REPEATABLE READ: qualquer diferença só pode ter vindo desta",
            "transação). Qualquer divergência lança exceção: nada é gravado. Sem CASCADE explícito, sem desligar gatilhos.",
        ],
    ) + f"""begin isolation level repeatable read;
set local lock_timeout = '5s';
set local statement_timeout = '120s';

do $closeout$
declare
  v_sha      constant text := '{PH_SHA}';
  v_fecho    constant text := '{PH_FECHO}';
  v_ini      constant timestamptz := timestamptz '{PH_INI}';
  v_fim      constant timestamptz := timestamptz '{PH_FIM}';
  v_nao_ant  constant timestamptz := timestamptz '{PH_NAO_ANTES}';
  v_proprios constant text[] := {proprios};
  v_uid      uuid;
  v_inv      uuid;
  v_n        bigint;
  v_caminhos bigint := 0;
  v_contas   bigint;
  v_outros   text;
  v_sql      text;
  v_on       text;
  v_tab      text;
  v_prev     text;
  r          record;
begin
  -- 0. modelo preenchido, papel com visibilidade total, condição de tokens
  if v_sha !~ '^[0-9a-f]{{64}}$' or v_fecho !~ '^[0-9a-f]{{32}}$' or v_fim <= v_ini then
    raise exception 'CLOSEOUT STOP: modelo nao preenchido';
  end if;
  if current_setting('transaction_isolation') <> 'repeatable read' then
    raise exception 'CLOSEOUT STOP: isolamento diferente de repeatable read';
  end if;
  if not {VISIBILIDADE} then
    raise exception 'CLOSEOUT STOP: papel sem visibilidade total (RLS)';
  end if;
  if now() < v_nao_ant then
    raise exception 'CLOSEOUT STOP: tokens da sessao TEST ainda podem estar validos';
  end if;

  -- 1. identidade: marcador único, impressão digital autorizada, janela; travas perfil → conta → inventário
  if (select count(*) from public.user_profile p where p.username = '{USERNAME}') <> 1 then
    raise exception 'CLOSEOUT STOP: conta TEST ausente ou ambigua';
  end if;
  select p.id into strict v_uid from public.user_profile p where p.username = '{USERNAME}' for update;
  if {sha('v_uid')} <> v_sha then
    raise exception 'CLOSEOUT STOP: impressao digital divergente';
  end if;
  perform 1 from auth.users u where u.id = v_uid and u.created_at >= v_ini and u.created_at < v_fim for update;
  if not found then
    raise exception 'CLOSEOUT STOP: conta fora da janela autorizada';
  end if;
  if (select count(*) from public.inventory i where i.owner_user_id = v_uid) <> 1 then
    raise exception 'CLOSEOUT STOP: inventario ausente ou duplicado';
  end if;
  select i.id into strict v_inv from public.inventory i where i.owner_user_id = v_uid for update;
  if (select count(*) from auth.users) <= 1 then
    raise exception 'CLOSEOUT STOP: unica conta do projeto';
  end if;

  -- 2. fecho de cascata e gatilhos iguais aos do IDENT/PRE; tabelas legíveis; arestas da raiz com uma coluna
  if {FECHO_MD5} <> v_fecho then
    raise exception 'CLOSEOUT STOP: fecho de dependencias mudou';
  end if;
  if not ({FECHO_LEGIVEL}) then
    raise exception 'CLOSEOUT STOP: tabela do fecho sem leitura';
  end if;
  if not ({RAIZ_SIMPLES}) then
    raise exception 'CLOSEOUT STOP: chave da raiz com varias colunas';
  end if;

  -- 3. guardas e invariantes globais (as mesmas do PRE), agora sob trava e no instantâneo da transação
{checks}
{inv_checks}

  -- 4. varredura de TODOS os caminhos do fecho: linhas alcançáveis a partir do titular
  for r in
    {CTE}
    select a.caminho, a.raiz, {EDGE_KEY} as k from a
  loop
    v_sql := format('select count(*) from %s r0', r.raiz::regclass);
    v_prev := 'r0';
    for i in 1 .. cardinality(r.caminho) loop
      select string_agg(format('t%s.%I = %s.%I', i, ca.attname, v_prev, pa.attname), ' and ' order by u.ord),
             min(c.conrelid::regclass::text)
        into v_on, v_tab
        from pg_catalog.pg_constraint c
        cross join lateral unnest(c.conkey, c.confkey) with ordinality as u(ck, pk, ord)
        join pg_catalog.pg_attribute ca on ca.attrelid = c.conrelid and ca.attnum = u.ck
        join pg_catalog.pg_attribute pa on pa.attrelid = c.confrelid and pa.attnum = u.pk
       where c.oid = r.caminho[i];
      if v_on is null or v_tab is null then
        raise exception 'CLOSEOUT STOP: caminho do fecho sem colunas';
      end if;
      v_sql := v_sql || format(' join %s t%s on %s', v_tab, i, v_on);
      v_prev := 't' || i;
    end loop;
    execute v_sql || ' where r0.id = $1'
       into v_n using case when r.raiz = 'auth.users'::regclass then v_uid else v_inv end;
    if v_n > 0 and not (r.k = any(v_proprios)) then
      raise exception 'CLOSEOUT STOP: linhas alcancaveis em aresta nao autorizada %', r.k;
    end if;
    v_caminhos := v_caminhos + 1;
  end loop;
  if v_caminhos < {len(MINIMO)} then
    raise exception 'CLOSEOUT STOP: fecho vazio';
  end if;

  -- 5. estado dos demais titulares e contagem de contas, no instantâneo da transação
  v_contas := (select count(*) from auth.users);
  v_outros := {outros_w};

  -- 6. exclusões explícitas, por identificador
  delete from public.inventory i where i.id = v_inv and i.owner_user_id = v_uid;
  get diagnostics v_n = row_count;
  if v_n <> 1 then
    raise exception 'CLOSEOUT STOP: inventario nao removido';
  end if;
  delete from auth.users u where u.id = v_uid;
  get diagnostics v_n = row_count;
  if v_n <> 1 then
    raise exception 'CLOSEOUT STOP: conta nao removida';
  end if;

  -- 7. resíduo zero nas arestas ligadas às raízes (as demais camadas dependem de linhas já removidas e são
  --    garantidas pelas próprias restrições: CASCADE remove, RESTRICT/NO ACTION aborta)
  for r in
    {CTE}
    select a.filho, a.raiz, (select att.attname::text from pg_catalog.pg_constraint k join pg_catalog.pg_attribute att
            on att.attrelid = k.conrelid and att.attnum = k.conkey[1] where k.oid = a.con) as col
      from a where cardinality(a.caminho) = 1
  loop
    execute format('select count(*) from %s where %I = $1', r.filho::regclass, r.col)
       into v_n using case when r.raiz = 'auth.users'::regclass then v_uid else v_inv end;
    if v_n <> 0 then
      raise exception 'CLOSEOUT STOP: residuo em %.%', r.filho::regclass, r.col;
    end if;
  end loop;
  if exists (select 1 from public.user_profile p where p.id = v_uid)
     or exists (select 1 from public.inventory i where i.id = v_inv)
     or exists (select 1 from public.collector_postal_check k where k.user_id = v_uid)
     or exists (select 1 from public.collector_location l where l.user_id = v_uid)
     or exists (select 1 from auth.sessions s where s.user_id = v_uid) then
    raise exception 'CLOSEOUT STOP: residuo direto';
  end if;
{inv_checks}

  -- 8. demais titulares intactos (mesmo instantâneo)
  if (select count(*) from auth.users) <> v_contas - 1 then
    raise exception 'CLOSEOUT STOP: contagem de contas inesperada';
  end if;
  if {outros_w} <> v_outros then
    raise exception 'CLOSEOUT STOP: estado de outros titulares mudou';
  end if;
  raise notice 'CLOSEOUT OK';
end
$closeout$;

commit;
"""


# ------------------------------------------------------------------ escrita

def write(path, text):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def sha_file(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def manifest(path, comment, steps):
    lines = [f"# {comment} passo|arquivo|sha256|modo"]
    for i, (name, mode, full) in enumerate(steps, 1):
        lines.append(f"{i}|{name}|{sha_file(full)}|{mode}")
    write(path, "\n".join(lines) + "\n")


def build_templates(out=HERE):
    files = {
        "CLOSEOUT_IDENT_readonly.sql": ident_sql(),
        "CLOSEOUT_PRE_readonly.template.sql": pre_sql(),
        "CLOSEOUT_WRITE.template.sql": write_sql(),
        "CLOSEOUT_POST_readonly.template.sql": post_sql(),
    }
    for n, t in files.items():
        write(os.path.join(out, n), t)
    manifest(os.path.join(out, "CLOSEOUT_IDENT_MANIFEST.txt"),
             "CI-01B-2 / Gate 5B-C — IDENT da conta TEST, somente leitura (STD-005 §3). Depois do S3, do logout da sessão TEST e antes do bind.",
             [(REL + "CLOSEOUT_IDENT_readonly.sql", "gate", os.path.join(out, "CLOSEOUT_IDENT_readonly.sql"))])
    return files


ISO = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?Z$")
UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")


def parse_utc(s):
    if not ISO.match(s or ""):
        raise ValueError("data: use AAAA-MM-DDTHH:MMZ (UTC)")
    fmt = "%Y-%m-%dT%H:%M:%SZ" if s.count(":") == 2 else "%Y-%m-%dT%H:%MZ"
    return datetime.strptime(s, fmt).replace(tzinfo=timezone.utc)


def sql_ts(t):
    return t.strftime("%Y-%m-%d %H:%M:%S+00")


def fecho_md5_py(keys):
    return hashlib.md5(",".join(sorted(keys)).encode("utf-8")).hexdigest()


def read_ident(path):
    """Lê passo01.stdout.json do IDENT (saída da CLI: lista com um objeto de uma coluna)."""
    with open(path, encoding="utf-8-sig") as f:
        rows = json.load(f)
    if not isinstance(rows, list) or len(rows) != 1 or len(rows[0]) != 1:
        raise ValueError("IDENT: formato inesperado")
    obj = next(iter(rows[0].values()))
    if isinstance(obj, str):
        obj = json.loads(obj)
    if not isinstance(obj, dict):
        raise ValueError("IDENT: objeto ausente")
    falsos = [k for k, v in obj.items() if isinstance(v, bool) and not v]
    if falsos:
        raise ValueError("IDENT reprovado: " + ", ".join(sorted(falsos)))
    if obj.get("descoberta_fechada") is not True:
        raise ValueError("IDENT: descoberta da Rede não está fechada")
    if "barreira" in obj or "identidades_teste" in obj or not isinstance(obj.get("barreira_5389_modo"), str):
        raise ValueError("IDENT: formato da barreira 5389 inesperado")
    return obj


def bind(ident_path, ini, fim, saida, uuid_text, jwt_min=60, out_dir=None, src=HERE, now=None):
    """Valida tudo antes de gravar qualquer arquivo. Devolve (caminhos, registro)."""
    obj = read_ident(ident_path)
    titular_sha, fecho, fmd5 = obj.get("titular_sha256"), obj.get("fecho"), obj.get("fecho_md5")
    if not re.fullmatch(r"[0-9a-f]{64}", titular_sha or ""):
        raise ValueError("IDENT: impressão digital inválida")
    if not re.fullmatch(r"[0-9a-f]{32}", fmd5 or "") or not isinstance(fecho, list) or not all(isinstance(k, str) for k in fecho):
        raise ValueError("IDENT: fecho inválido")
    if fecho_md5_py(fecho) != fmd5:
        raise ValueError("IDENT: impressão do fecho não confere com a lista (formatação/ordenação)")
    desconhecidas = sorted(set(fecho) - set(ALLOWLIST))
    if desconhecidas:
        raise ValueError("fecho com arestas/gatilhos fora da lista autorizada (emenda auditada necessária): " + "; ".join(desconhecidas))
    faltando = [k for k in MINIMO if k not in fecho]
    if faltando:
        raise ValueError("fecho sem as arestas mínimas esperadas: " + "; ".join(faltando))
    t0, t1, ts = parse_utc(ini), parse_utc(fim), parse_utc(saida)
    if t1 <= t0:
        raise ValueError("janela vazia")
    if (t1 - t0).days > 7:
        raise ValueError("janela maior que 7 dias")
    criada = obj.get("criada_em_epoch")
    if not isinstance(criada, int) or not (t0.timestamp() <= criada < t1.timestamp()):
        raise ValueError("criação da conta fora da janela autorizada")
    ultimo = obj.get("ultimo_login_epoch")
    if isinstance(ultimo, int) and ultimo > ts.timestamp():
        raise ValueError("último login posterior à saída declarada")
    if not isinstance(jwt_min, int) or not 5 <= jwt_min <= 1440:
        raise ValueError("validade do JWT fora de 5–1440 min")
    nao_antes = ts + timedelta(minutes=jwt_min + 5)
    u = (uuid_text or "").strip().lower()
    if not UUID.match(u):
        raise ValueError("UUID com formato inválido")
    if hashlib.sha256(u.encode("utf-8")).hexdigest() != titular_sha:
        raise ValueError("o UUID informado não corresponde à impressão digital do IDENT: STOP")
    out_dir = out_dir or os.path.join(src, "bound")
    os.makedirs(out_dir, exist_ok=True)
    subst = {PH_SHA: titular_sha, PH_FECHO: fmd5, PH_INI: sql_ts(t0), PH_FIM: sql_ts(t1), PH_NAO_ANTES: sql_ts(nao_antes)}
    paths = {}
    for tpl, name in [("CLOSEOUT_PRE_readonly.template.sql", "CLOSEOUT_PRE_readonly.sql"),
                      ("CLOSEOUT_WRITE.template.sql", "CLOSEOUT_WRITE.sql"),
                      ("CLOSEOUT_POST_readonly.template.sql", "CLOSEOUT_POST_readonly.sql")]:
        text = read(os.path.join(src, tpl))
        for k, v in subst.items():
            text = text.replace(k, v)
        if "<<" in text or u in text:
            raise ValueError(f"{name}: marcador restante ou UUID no arquivo")
        p = os.path.join(out_dir, name)
        write(p, text)
        paths[name] = p
    rel = REL + "bound\\"
    manifest(os.path.join(out_dir, "CLOSEOUT_CLOSE_MANIFEST.txt"),
             "CI-01B-2 / Gate 5B-C — ENCERRAMENTO da conta TEST: PRE → WRITE → POST (STD-005 §3). Execução única, autorização específica.",
             [(rel + "CLOSEOUT_PRE_readonly.sql", "gate", paths["CLOSEOUT_PRE_readonly.sql"]),
              (rel + "CLOSEOUT_WRITE.sql", "write", paths["CLOSEOUT_WRITE.sql"]),
              (rel + "CLOSEOUT_POST_readonly.sql", "gate", paths["CLOSEOUT_POST_readonly.sql"])])
    for n in (1, 2):
        manifest(os.path.join(out_dir, f"CLOSEOUT_VERIFY_{n}_MANIFEST.txt"),
                 f"CI-01B-2 / Gate 5B-C — VERIFY {n} (somente leitura): estado após o encerramento ou após interrupção. Nunca repetir o WRITE.",
                 [(rel + "CLOSEOUT_POST_readonly.sql", "gate", paths["CLOSEOUT_POST_readonly.sql"])])
    record = {
        "ident_stdout_sha256": sha_file(ident_path),
        "titular_sha256": titular_sha,
        "fecho_md5": fmd5,
        "fecho_arestas": len(fecho),
        "allowlist_nao_presentes": sorted(set(ALLOWLIST) - set(fecho)),
        "janela_utc": [sql_ts(t0), sql_ts(t1)],
        "saida_declarada_utc": sql_ts(ts),
        "close_nao_antes_utc": sql_ts(nao_antes),
        "arquivos": {n: sha_file(os.path.join(out_dir, n)) for n in sorted(os.listdir(out_dir)) if n != "BIND_RECORD.json"},
        "gerado_utc": sql_ts(now or datetime.now(timezone.utc)),
    }
    write(os.path.join(out_dir, "BIND_RECORD.json"), json.dumps(record, ensure_ascii=False, indent=2) + "\n")
    for p in os.listdir(out_dir):
        if u in read(os.path.join(out_dir, p)):
            raise ValueError("UUID encontrado em arquivo gerado")
    return paths, record


def main(argv):
    ap = argparse.ArgumentParser()
    sp = ap.add_subparsers(dest="cmd", required=True)
    sp.add_parser("templates")
    b = sp.add_parser("bind")
    b.add_argument("--ident", required=True)
    b.add_argument("--janela-inicio", required=True)
    b.add_argument("--janela-fim", required=True)
    b.add_argument("--saida-utc", required=True)
    b.add_argument("--jwt-min", type=int, default=60)
    a = ap.parse_args(argv)
    if a.cmd == "templates":
        for n in build_templates():
            print("gerado:", n)
        return 0
    uuid_text = getpass.getpass("UUID da conta TEST (painel → Authentication → Users; não é exibido nem gravado): ")
    try:
        paths, record = bind(a.ident, a.janela_inicio, a.janela_fim, a.saida_utc, uuid_text, a.jwt_min)
    except (ValueError, OSError, json.JSONDecodeError) as e:
        print("STOP:", e)
        return 1
    for n, h in record["arquivos"].items():
        print("gerado:", n, h)
    print("CLOSE não antes de:", record["close_nao_antes_utc"])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
