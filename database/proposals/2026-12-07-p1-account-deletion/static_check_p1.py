"""P1 / 5417 — verificação estática proporcional + mutações (sem banco). Executar nesta pasta: python -B static_check_p1.py"""
import argparse
import hashlib
import os
import re
import sys

import build_p1 as b

FORBIDDEN_RO = r"(?i)\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|lock|comment|copy|call|do|execute|vacuum|analyze|refresh|reindex|cluster|set_config|nextval|setval|pg_terminate_backend|pg_cancel_backend|dblink)\b"
# Ordem segura derivada das dependências reais (LIVE, 2026-12-07): cada linha deve aparecer depois da anterior.
ORDER = [
    "update public.collection_master_set_finish f",
    "delete from public.collection_allocation a",
    "delete from public.physical_card p",
    "delete from public.collection_layout_guest g",
    "update public.collection_layout_slot s set locked = false",
    "delete from public.collection_layout_slot_assignment sa",
    "delete from public.collection_layout_slot_expected_content e",
    "delete from public.collection_layout_slot_image i",
    "delete from public.collection_layout_slot s",
    "delete from public.collection_layout_region_image ri",
    "delete from public.collection_layout_region rg",
    "delete from public.collection_layout_page pg",
    "delete from public.collection_layout l",
    "delete from public.collection_pokedex_position_primary_representative pr",
    "delete from public.collection c",
    "delete from public.collection_creation_request cr",
    "delete from public.storage_container_creation_request sr",
    "delete from public.storage_container sc",
    "delete from public.bulk_operation b",
    "delete from public.inventory i",
    "update public.platform_guardian_consent g",
    "update public.account_deletion_request d\n     set status = 'PURGED'",
]


def read(n):
    with open(os.path.join(b.HERE, n), encoding="utf-8") as f:
        return f.read()


def strip(s):
    return re.sub(r"--[^\r\n]*", " ", re.sub(r"/\*[\s\S]*?\*/", " ", s))


def readonly(sql):
    s = re.sub(r"'(?:[^']|'')*'", "''", strip(sql)).strip()
    return bool(re.match(r"(?i)^select\b", s)) and s.count(";") == 1 and s.endswith(";") and "$" not in s and not re.search(FORBIDDEN_RO, s)


def fn(mig, name):
    i = mig.index(f"create function public.{name}(")
    return mig[i: mig.index("$fn$;", i)]


def sample_binds():
    out = []
    for argv in (["bind", "--fase", "A", "--usuario", "exemplo_1", "--referencia", "pedido#1", "--pedido-em", "2026-12-07", "--operador", "Op", "--janela-token", "65"],
                 ["bind", "--fase", "B", "--pedido", "1", "--usuario", "exemplo_1", "--operador", "Op"],
                 ["bind", "--fase", "C", "--pedido", "1", "--operador", "Op"]):
        p = argparse.ArgumentParser()
        for k in ("--fase", "--usuario", "--referencia", "--pedido", "--operador"):
            p.add_argument(k)
        p.add_argument("--janela-token", dest="janela_token")
        p.add_argument("modo")
        p.add_argument("--pedido-em", dest="pedido_em")
        out.append(b.phase_files(p.parse_args(argv)))
    return out


def checks(f):
    r = []
    add = lambda n, ok: r.append((n, bool(ok)))
    mig = f["mig"]
    m = strip(mig)
    add("5417: transação única com lock_timeout", m.split()[0] == "begin;" and "set local lock_timeout = '5s';" in m and m.strip().endswith("commit;"))
    add("evidência do responsável: FK passa a SET NULL, com pseudônimo e prazo",
        "on update restrict on delete set null;" in mig and "add column minor_user_ref text null" in mig and "add column retain_until date null" in mig)
    add("pseudônimo declarado como NÃO anonimização", "NÃO é anonimização" in mig)
    names = re.findall(r"create function public\.(\w+)\(", mig)
    add("seis funções do operador", names == ["p1_user_ref", "p1_suspend_account", "p1_cancel_account_deletion", "p1_purge_account_data", "p1_complete_account_deletion", "p1_purge_expired_evidence"])
    add("nenhuma função security definer; search_path vazio em todas", "security definer" not in m.lower() and all("set search_path = ''" in fn(mig, n) for n in names))
    add("sem EXECUTE para anon/authenticated/service_role e sem grant", all(f"revoke all on function public.{x} from public, anon, authenticated, service_role;" in m for x in b.FUNCS) and "grant " not in m.lower())
    add("tabela com RLS e revoke para a API", "alter table public.account_deletion_request enable row level security;" in m
        and all(f"revoke all on table public.account_deletion_request from {x};" in m for x in ("public", "anon", "authenticated", "service_role")))
    sus = fn(mig, "p1_suspend_account")
    add("suspensão: bloqueia acesso, encerra sessões, recusa administrador e pedido aberto",
        "banned_until = 'infinity'" in sus and "delete from auth.sessions" in sus and "TARGET_IS_ADMIN" in sus and "REQUEST_ALREADY_OPEN" in sus)
    pur = fn(mig, "p1_purge_account_data")
    add("expurgo: exige suspensão, confirmação do usuário, acesso bloqueado e a janela registrada do token",
        "REQUEST_NOT_SUSPENDED" in pur and "USERNAME_MISMATCH" in pur and "ACCESS_NOT_BLOCKED" in pur and "r.suspended_at + make_interval(mins => r.token_window_minutes)" in pur)
    add("janela: mínimo 60 min, registrada no pedido, e documentação de que o JWT não é invalidado",
        "check (token_window_minutes between 60 and 10080)" in mig and "NÃO são invalidados" in mig and "INVALID_TOKEN_WINDOW" in sus)
    add("terceiros: só a inconsistência de local recusa (antes de qualquer escrita); acabamento alheio reatribuído ao dono",
        "THIRD_PARTY_INCONSISTENCY" in pur and pur.index("THIRD_PARTY_INCONSISTENCY") < pur.index("update public.collection_master_set_finish f")
        and "set adopted_by_user_id = c.owner_user_id" in pur and "c.owner_user_id <> v_uid" in pur and "THIRD_PARTY_REFERENCE" not in pur)
    add("terceiros: nunca apaga exemplar, coleção ou fichário de outra conta",
        "delete from public.physical_card p where p.inventory_id = v_inv;" in pur and "delete from public.collection c where c.owner_user_id = v_uid;" in pur
        and "delete from public.collection_layout l where l.id = any (v_lays);" in pur)
    add("terceiros: destrava só posições do titular", "update public.collection_layout_slot s set locked = false\n    from public.collection_layout_page pg\n   where s.page_id = pg.id and pg.layout_id = any (v_lays) and s.locked;" in pur)
    pos, ok = -1, True
    for s in ORDER:
        i = pur.find(s, pos + 1)
        ok = ok and i > pos
        pos = i if i >= 0 else pos
    add("expurgo: ordem segura derivada das dependências reais", ok)
    add("expurgo: não apaga dados pessoais em cascata (ficam para Authentication) nem toca em F1 diretamente",
        not re.search(r"delete from (public\.(user_profile|user_age_\w+|platform_legal_\w+|card_wishlist_entry|collection_membership)|internal\.)", pur))
    add("expurgo: só apaga terceiros? não — nenhum delete sem filtro do titular",
        all(re.search(r"any \((v_cols|v_lays|v_conts)\)|= v_uid|= v_inv|s\.user_id = v_uid|d\.id = p_request_id", stmt) for stmt in re.findall(r"(?:delete from|update) [^;]+;", pur)))
    com = fn(mig, "p1_complete_account_deletion")
    add("conclusão: exige Authentication e Storage vazios e sem resíduos", "AUTH_PENDING" in com and "STORAGE_PENDING" in com and "RESIDUAL_DATA" in com and "user_id = null" in com)
    add("cancelamento só antes do expurgo", "r.status <> 'SUSPENDED'" in fn(mig, "p1_cancel_account_deletion"))
    exp = fn(mig, "p1_purge_expired_evidence")
    add("descarte de evidências: só vencidas (prazo) ou vínculo encerrado há 12 meses", "g.retain_until < current_date" in exp and "interval '12 months'" in exp)
    add("PRE/POST da instalação somente leitura e gerados", readonly(f["pre"]) and readonly(f["post"]) and f["pre"] == b.install_pre() and f["post"] == b.install_post())
    add("rollback para com pedidos ou evidências encerradas e volta a CASCADE", "raise exception 'ROLLBACK 5417" in f["rb"] and "on delete cascade;" in f["rb"] and f["rb"] == b.ROLLBACK)
    man = f["man"].strip().splitlines()[1:]
    okm = len(man) == 3
    for line, (n, mode) in zip(man, b.INSTALL_STEPS):
        p = line.split("|")
        okm = okm and p[1].endswith(n) and p[3] == mode and p[2] == hashlib.sha256(f["raw_" + n].encode()).hexdigest()
    add("manifesto da instalação: três passos, hashes e modos", okm)
    binds = sample_binds()
    add("fases A/B/C: gates somente leitura; WRITE chama só a função da fase",
        all(readonly(pre) and readonly(post) for _, pre, _, post in binds)
        and "p1_suspend_account(" in binds[0][2] and "p1_purge_account_data(" in binds[1][2] and "p1_complete_account_deletion(" in binds[2][2]
        and all(len(re.findall(r"select public\.p1_", w)) == 1 for _, _, w, _ in binds))
    add("arquivos das fases ficam fora do git", "database/operations/account-deletion/bound/" in f["gitignore"])
    return r


NAMES = {"mig": "5417_account_deletion_procedure.sql", "pre": "P1_PRE_readonly.sql", "post": "P1_POST_readonly.sql", "rb": "ROLLBACK_5417.sql", "man": "P1_MANIFEST.txt"}
MUT = [
    ("apaga acabamento alheio", "mig", "  update public.collection_master_set_finish f\n     set adopted_by_user_id = c.owner_user_id", "  delete from public.collection_master_set_finish f where false;\n  update public.collection_master_set_finish f\n     set adopted_by_user_id = c.owner_user_id"),
    ("apaga coleção alheia", "mig", "  delete from public.collection c where c.owner_user_id = v_uid;", "  delete from public.collection c where c.id in (select a.collection_id from public.collection_allocation a);"),
    ("janela fixa", "mig", "  if now() < r.suspended_at + make_interval(mins => r.token_window_minutes) then", "  if now() < r.suspended_at + interval '1 minute' then"),
    ("ordem trocada", "mig", "  delete from public.collection_allocation a\n   where a.collection_id = any (v_cols)\n      or a.physical_card_id in (select p.id from public.physical_card p where p.inventory_id = v_inv);\n", ""),
    ("sem janela", "mig", "  if now() < r.suspended_at + make_interval(mins => r.token_window_minutes) then", "  if false then"),
    ("grant ao authenticated", "mig", "revoke all on function public.p1_purge_account_data(bigint, text, text) from public, anon, authenticated, service_role;", "grant execute on function public.p1_purge_account_data(bigint, text, text) to authenticated;"),
    ("evidência em cascata", "mig", "on update restrict on delete set null;", "on update restrict on delete cascade;"),
    ("conclusão sem Storage", "mig", "  if v_storage > 0 then", "  if false then"),
    ("apaga perfil direto", "mig", "  delete from public.bulk_operation b where b.owner_user_id = v_uid;", "  delete from public.user_profile up where up.id = v_uid;\n  delete from public.bulk_operation b where b.owner_user_id = v_uid;"),
    ("security definer", "mig", "create function public.p1_purge_account_data(p_request_id bigint, p_username_confirm text, p_operator text)\nreturns jsonb\nlanguage plpgsql\nvolatile\n", "create function public.p1_purge_account_data(p_request_id bigint, p_username_confirm text, p_operator text)\nreturns jsonb\nlanguage plpgsql\nvolatile\nsecurity definer\n"),
]


def main():
    f = {k: read(v) for k, v in NAMES.items()}
    for k, v in NAMES.items():
        f["raw_" + v] = f[k]
    with open(os.path.join(b.REPO, ".gitignore"), encoding="utf-8") as h:
        f["gitignore"] = h.read()
    res = checks(f)
    fails = [n for n, ok in res if not ok]
    for n, ok in res:
        print(("PASS " if ok else "FAIL ") + n)
    killed = 0
    for name, key, old, new in MUT:
        g = dict(f)
        if old not in g[key]:
            print("MUTAÇÃO INAPLICÁVEL", name)
            fails.append(name)
            continue
        g[key] = g[key].replace(old, new, 1)
        g["raw_" + NAMES[key]] = g[key]
        if any(not ok for _, ok in checks(g)):
            killed += 1
        else:
            print("MUTAÇÃO SOBREVIVEU", name)
            fails.append(name)
    print(f"{len(res)} verificações, {killed}/{len(MUT)} mutações detectadas, {len(fails)} falhas")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
