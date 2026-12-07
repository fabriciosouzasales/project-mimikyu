"""5415 — verificação estática proporcional + mutações (sem banco; não substitui a execução).
Executar nesta pasta: python -B static_check_5415.py
"""
import hashlib
import os
import re
import sys

import build_5415 as b

HERE = b.HERE
FORBIDDEN_RO = r"(?i)\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|lock|comment|copy|call|do|execute|vacuum|analyze|refresh|reindex|cluster|set_config|nextval|setval|pg_terminate_backend|pg_cancel_backend|dblink)\b"


def read(n):
    with open(os.path.join(HERE, n), encoding="utf-8") as f:
        return f.read()


def strip(sql):
    return re.sub(r"--[^\r\n]*", " ", re.sub(r"/\*[\s\S]*?\*/", " ", sql))


def readonly(sql):
    s = re.sub(r"'(?:[^']|'')*'", "''", strip(sql)).strip()
    return bool(re.match(r"(?i)^select\b", s)) and s.count(";") == 1 and s.endswith(";") and "$" not in s and not re.search(FORBIDDEN_RO, s)


def checks(f):
    r = []
    add = lambda n, ok: r.append((n, bool(ok)))
    mig, pre, post, rb = f["mig"], f["pre"], f["post"], f["rb"]
    m = strip(mig)
    st = [x.strip() for x in re.split(r";\s*\n", m) if x.strip()]
    add("5415: transação única com lock_timeout", st[0] == "begin" and st[1] == "set local lock_timeout = '5s'" and m.strip().endswith("commit;"))
    add("5415: arquivo = gerado dos textos canônicos", mig == b.migration())
    fns = b.functions()
    ok = True
    for fn in fns:
        ok = ok and (fn["head"] + fn["new"] + fn["delim"] + ";") in mig
    add("5415: três funções existentes = corpo canônico + trechos previstos", ok and len(fns) == 3)
    st_fn = fns[0]
    add("status: vínculo dispensa só GUARDIAN_REQUIRED/UNDER_MINIMUM_AGE e libera colecionismo",
        "if v_band = 'UNDER_12' and not v_guardian then" in st_fn["new"] and "elsif v_band = 'TEEN_12_16' and not v_guardian then" in st_fn["new"]
        and "v_band in ('UNKNOWN', 'MINOR_17', 'ADULT') or v_guardian," in st_fn["new"])
    add("status: capacidades restritas inalteradas (Rede, CEP, coleção pública só ADULT)",
        all(f"'{k}',{sp}v_band = 'ADULT'" in st_fn["new"] for k, sp in (("location", " " * 7), ("public_sharing", " "), ("network", " " * 8))))
    add("convite: menor de 12 não convida e é tratado como inexistente", b.INVITE_GUARD in fns[1]["new"] and "'USER_NOT_FOUND'" in b.INVITE_GUARD)
    add("resposta: menor de 12 não aceita; recusar continua livre", "IF p_accept AND NOT public.platform_invites_allowed(v_user) THEN" in fns[2]["new"])
    add("regularização fechada (false) até a revisão jurídica", re.search(r"platform_guardian_regularization_open\(\)\nreturns boolean[\s\S]*?select false\n\$fn\$", mig))
    rec = mig[mig.index("create function public.admin_record_guardian_consent("):]
    rec = rec[: rec.index("$fn$;")]
    add("registro: só admin, só com regularização aberta, só UNDER_12/TEEN_12_16, escopo pela faixa",
        "public.is_admin()" in rec and "REGULARIZATION_CLOSED" in rec and "v_band not in ('UNDER_12', 'TEEN_12_16')" in rec
        and "case when v_band = 'UNDER_12' then 'CHILD_CONSENT' else 'TEEN_LINK' end" in rec and "AGE_MISSING" in rec)
    rev = mig[mig.index("create function public.admin_revoke_guardian_consent("):]
    rev = rev[: rev.index("$fn$;")]
    add("revogação: só admin, motivo obrigatório, não depende da abertura, não apaga",
        "public.is_admin()" in rev and "INVALID_REASON" in rev and "regularization_open" not in rev and "delete" not in rev.lower())
    add("tabela: RLS, sem políticas, revoke para a API, um vínculo ativo por conta",
        "alter table public.platform_guardian_consent enable row level security;" in m
        and all(f"revoke all on table public.platform_guardian_consent from {x};" in m for x in ("public", "anon", "authenticated"))
        and "create policy" not in m.lower() and "where revoked_at is null;" in m)
    add("tabela: sem documento, CPF ou data de nascimento do responsável", not re.search(r"(?i)\b(cpf|rg|document_file|birth)\w*\s+(text|date|bytea)", mig[mig.index("create table"):mig.index("create unique index")]))
    grants = re.findall(r"grant execute on function public\.(\w+)\([^)]*\) to (\w+);", m)
    add("grants: só as três funções do suporte, só authenticated", sorted(grants) == sorted([(x.split("(")[0], "authenticated") for x in b.ADMIN]))
    add("internas sem EXECUTE para a API", all(f"revoke all on function public.{fn} from {x};" in m for fn in b.INTERNAL for x in ("public", "anon", "authenticated")))
    add("funções do suporte: security definer e search_path vazio",
        all(re.search(rf"create function public\.{fn.split('(')[0]}\([\s\S]*?security definer\nset search_path = ''", mig) for fn in b.ADMIN))
    add("nada além do previsto (sem alter table alheio, sem drop, sem insert fora das funções)",
        not re.search(r"(?i)\b(drop|truncate|alter\s+role|delete\s+from)\b", re.sub(r"\$(fn|\$)[\s\S]*?\$(fn|\$)", "", m))
        and len(re.findall(r"(?i)alter table", m)) == 1)
    add("cadastro de novos usuários intocado", "platform_record_signup" not in mig and not re.search(r"(?i)function public\.platform_minor_signup_open", mig))
    add("PRE e POST somente leitura e gerados", readonly(pre) and readonly(post) and pre == b.pre_sql() and post == b.post_sql())
    add("PRE confere os corpos executados no LIVE", all(fn["old_md5"] in pre for fn in fns) and "5a5ea20616ded5b1a8e8bfe0487743ff" in pre and "08f28dcd1bce04bcf50ad2077bddeaa7" in pre)
    add("gates comparam participações (membros_md5)", "'membros_md5'" in pre and "'membros_md5'" in post)
    rbs = strip(rb)
    add("rollback: para com vínculos e restaura os três corpos", "raise exception" in rbs and all((fn["head"] + fn["old"] + fn["delim"] + ";") in rb for fn in fns) and rb == b.rollback_sql())
    man = f["man"].strip().splitlines()[1:]
    okm = len(man) == 3
    for line, (n, mode) in zip(man, b.STEPS):
        p = line.split("|")
        okm = okm and p[1].endswith(n) and p[3] == mode and p[2] == hashlib.sha256(f["raw_" + n].encode("utf-8")).hexdigest()
    add("manifesto: três passos, hashes e modos", okm)
    return r


def load():
    names = {"mig": "5415_guardian_assisted_regularization.sql", "pre": "GUARD_PRE_readonly.sql", "post": "GUARD_POST_readonly.sql",
             "rb": "ROLLBACK_5415.sql", "man": "GUARD_MANIFEST.txt"}
    f = {k: read(v) for k, v in names.items()}
    for k, v in names.items():
        f["raw_" + v] = f[k]
    return f


MUTATIONS = [
    ("regularização aberta", "mig", "returns boolean\nlanguage sql\nimmutable\nset search_path = ''\nas $fn$\n  select false", "returns boolean\nlanguage sql\nimmutable\nset search_path = ''\nas $fn$\n  select true"),
    ("registro sem admin", "mig", "    raise exception 'NOT_AUTHORIZED' using errcode = '42501';\n  end if;\n  if not public.platform_guardian_regularization_open()", "  end if;\n  if not public.platform_guardian_regularization_open()"),
    ("vínculo libera Rede", "mig", "      'network',        v_band = 'ADULT',", "      'network',        v_band = 'ADULT' or v_guardian,"),
    ("convite sem guarda", "mig", "    IF NOT public.platform_invites_allowed(v_user) THEN\n        RAISE EXCEPTION 'INVITES_UNAVAILABLE' USING ERRCODE = '42501';\n    END IF;\n    IF NOT public.platform_invites_allowed(v_target)", "    IF NOT public.platform_invites_allowed(v_target)"),
    ("RLS removida", "mig", "alter table public.platform_guardian_consent enable row level security;\n", ""),
    ("grant a anon", "mig", "revoke all on function public.admin_record_guardian_consent(uuid, text, text, text, text, date, text) from anon;", "grant execute on function public.admin_record_guardian_consent(uuid, text, text, text, text, date, text) to anon;"),
    ("POST com escrita", "post", "select jsonb_build_object(", "delete from public.platform_guardian_consent; select jsonb_build_object("),
    ("rollback sem trava", "rb", "raise exception 'ROLLBACK 5415", "raise notice 'ROLLBACK 5415"),
    ("cadastro alterado", "mig", "notify pgrst, 'reload schema';", "create or replace function public.platform_minor_signup_open() returns boolean language sql as $x$ select true $x$;\nnotify pgrst, 'reload schema';"),
]


def main():
    base = load()
    res = checks(base)
    fails = [n for n, ok in res if not ok]
    for n, ok in res:
        print(("PASS " if ok else "FAIL ") + n)
    killed = 0
    for name, key, old, new in MUTATIONS:
        f = dict(base)
        if old not in f[key]:
            print("MUTAÇÃO INAPLICÁVEL", name)
            fails.append(name)
            continue
        f[key] = f[key].replace(old, new, 1)
        f["raw_" + {"mig": "5415_guardian_assisted_regularization.sql", "pre": "GUARD_PRE_readonly.sql", "post": "GUARD_POST_readonly.sql", "rb": "ROLLBACK_5415.sql", "man": "GUARD_MANIFEST.txt"}[key]] = f[key]
        if any(not ok for _, ok in checks(f)):
            killed += 1
        else:
            print("MUTAÇÃO SOBREVIVEU", name)
            fails.append(name)
    print(f"{len(res)} verificações, {killed}/{len(MUTATIONS)} mutações detectadas, {len(fails)} falhas")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
