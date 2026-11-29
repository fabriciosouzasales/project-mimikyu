#!/usr/bin/env python3
"""Pokédex P8-B — verificação estática MÍNIMA do pacote (fluxo de risco baixo).

Só o que é proporcional: integridade e hashes, manifestos, permissões declaradas, ausência de
credenciais e de artefatos obsoletos no caminho de execução. O COMPORTAMENTO das funções não é
simulado aqui: é provado pela validação 5898 no banco, na rodada de execução.
Executar nesta pasta depois de `python build_p8b.py`.
"""
import hashlib
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_p8b as B  # noqa: E402

MIG = B.MIGRATION_NAME
PRE, POST = "P8B_PRE_readonly.sql", "P8B_POST_readonly.sql"
RB, H = "ROLLBACK_5399_5400.sql", "5898_validate_pokedex_missing_by_situation.sql"
MAN, VMAN = "P8B_MANIFEST.txt", "P8B_VALIDATION_MANIFEST.txt"
EXPECTED = {MIG, PRE, POST, RB, H, MAN, VMAN, "README.md", "build_p8b.py", "static_check_p8b.py"}

KW = re.compile(r"(?i)\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|lock|comment|copy|call|do|execute|vacuum|analyze|refresh|reindex|cluster|set_config|nextval|setval|pg_terminate_backend|pg_cancel_backend|dblink)\b")
WRITE = re.compile(r"(?i)\b(insert|update|delete|merge|truncate|alter|drop|create|grant|revoke|copy|nextval|setval)\b")


def strip(sql):
    s = re.sub(r"/\*[\s\S]*?\*/", " ", sql)
    s = re.sub(r"--[^\r\n]*", " ", s)
    return re.sub(r"'(?:[^']|'')*'", "''", s)


def ro(sql):
    s = strip(sql).strip()
    return bool(re.match(r"(?i)^select\b", s)) and s.count(";") == 1 and s.endswith(";") and "$" not in s and not KW.search(s)


def bodies(mig):
    return re.findall(r"as \$fn\$([\s\S]*?)\$fn\$;", mig)


def manifest_ok(a, name, steps):
    rows = [l.split("|") for l in a[name].splitlines() if l and not l.startswith("#")]
    return [(r[1].split("\\")[-1], r[3]) for r in rows] == steps \
        and all(r[1].split("\\")[-1] in a and r[2] == hashlib.sha256(a[r[1].split("\\")[-1]].encode()).hexdigest() for r in rows)


def checks(a, names):
    R = []
    ck = lambda i, ok, d: R.append((i, bool(ok), d))
    mig = a[MIG]
    b = bodies(mig)

    # 1. Integridade e hashes
    ck("H1", len(b) == 2 and hashlib.md5(b[0].encode()).hexdigest() == B.MD5_5399 and hashlib.md5(b[1].encode()).hexdigest() == B.MD5_5400,
       "migration: dois corpos (5399, 5400) com os md5 do gerador")
    ck("H2", all(m in mig and m in a[POST] and m in a[RB] for m in (B.MD5_5399, B.MD5_5400)),
       "md5 conferidos no postcheck da migration, no POST e na reversão")
    ck("H3", B.MD5_5204 in mig and B.MD5_5211 in mig and B.MD5_5204 in a[PRE] and B.MD5_5211 in a[POST],
       "5204/5211 conferidas por md5 (intocadas) no PRE, na migration e no POST")

    # 2. Manifestos
    ck("M1", manifest_ok(a, MAN, [(PRE, "gate"), (MIG, "write"), (POST, "gate")]), "manifesto: PRE → migration única → POST, sha256 corretos")
    ck("M2", manifest_ok(a, VMAN, [(POST, "gate"), (H, "write")]), "manifesto de validação: POST → 5898, sha256 corretos")
    ck("M3", ro(a[PRE]) and ro(a[POST]) and "'barreira'" not in a[PRE] + a[POST]
       and "'dependencias_md5'" in a[PRE] and "'dependencias_md5'" in a[POST],
       "PRE e POST: um SELECT sem escrita; sem chave de barreira; dependencias_md5 comparada pelo executor")

    # 3. Unidade de implantação e permissões
    ck("U1", mig.count("begin;") == 1 and mig.count("commit;") == 1 and mig.count("create function") == 2
       and "create or replace" not in mig.lower()
       and mig.index("get_my_pokedex_missing_summary(\n") < mig.index("get_my_pokedex_missing_positions(\n"),
       "migration única e transacional, duas funções novas (create, não replace), 5399 antes da 5400")
    for sig in (B.SIG_5399, B.SIG_5400):
        e = re.escape(sig)
        ck("P1", re.search(rf"revoke all on function {e} from public, anon, service_role;", mig)
           and re.search(rf"grant execute on function {e} to authenticated;", mig)
           and not re.search(r"grant [^;]*to [^;]*(anon|public|service_role)", mig),
           f"{sig}: EXECUTE só para authenticated")
    ck("P2", "stable\nsecurity definer\nset search_path = ''" in mig and mig.count("security definer") == 2,
       "as duas funções: STABLE, SECURITY DEFINER, search_path vazio")
    code = strip(mig)
    ck("P3", not re.search(r"(?i)\b(insert|update|delete|truncate)\b", code)
       and not re.search(r"(?i)(alter|drop|comment on)\s+(function|table|policy)\s+(?!.*get_my_pokedex_missing)", code),
       "migration sem escrita de dados e sem alterar objeto existente")
    ck("R1", strip(a[RB]).count("drop function") == 2 and f"drop function {B.SIG_5399};" in a[RB]
       and f"drop function {B.SIG_5400};" in a[RB] and "create" not in strip(a[RB]).lower(),
       "reversão: remove só as duas funções novas, conferidas por md5")
    hs = strip(a[H])
    stmts = [x.strip() for x in re.split(r";\s*\n", re.sub(r"\$\$[\s\S]*?\$\$", "$$", hs)) if x.strip()]
    ck("V1", stmts and stmts[0].lower() == "set transaction isolation level repeatable read"
       and not re.search(r"(?i)\b(begin|commit|rollback|savepoint)\s*;", re.sub(r"\$\$[\s\S]*?\$\$", "", hs))
       and WRITE.search(hs) is None,
       "5898 v1.2: primeira instrução = SET TRANSACTION REPEATABLE READ; sem BEGIN/COMMIT/ROLLBACK; sem escrita")
    last = a[H].rstrip()
    ck("V2", a[H].count("P8BOK") == 2 and a[H].count("errcode = 'P8BOK'") == 1 and last.endswith("raise exception using errcode = 'P8BOK', message = '5898 PASS';\nend;\n$$;")
       and a[H].count("'5898 PASS'") == 1,
       "5898 v1.2: sentinela P8BOK única e terminal (última instrução), mensagem fixa")
    ck("V3", a[H].count("5898 FAIL") == 29 and "raise exception '5898 FAIL 14" in a[H] and "raise exception '5898 FAIL 13a" in a[H],
       "5898 v1.2: verificações 0–14 da v1.1 presentes")

    # PL/pgSQL encerra a condição de IF/ELSIF/WHILE no primeiro THEN/LOOP: CASE ali só entre parênteses (lição 5898 v1.2).
    bad_if = [l for l in re.sub(r"'(?:[^']|'')*'", "''", a[H]).splitlines()
              if re.match(r"(?i)^\s*(if|elsif|while)\b", l) and re.search(r"(?i)\bcase\b", l)
              and not re.search(r"(?i)\(\s*case\b", l)]
    ck("V4", not bad_if, f"5898: nenhuma condição de IF/ELSIF/WHILE com CASE sem parênteses ({len(bad_if)} encontrada(s))")

    # 4. Credenciais e caminhos
    live = re.compile(r"qjfutqujxrbzgrtkpgkg|supabase\.co|eyJ|sbp_|@[a-z0-9.-]+\.[a-z]{2,}|[A-Za-z]:\\\\Users", re.I)
    ck("S1", not any(live.search(re.sub(r"(?m)^#.*$", "", a[n])) for n in a), "sem projeto, URL, e-mail, credencial ou caminho privado")
    uuid = re.compile(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")
    ck("S2", not any(uuid.search(a[n].replace("00000000-0000-4000-8000-000000000000", "")) for n in (MIG, PRE, POST, RB, H)),
       "sem ids fixos de usuário ou coleção nos artefatos SQL")

    # 5. Artefatos obsoletos fora do caminho de execução
    ck("O1", set(names) == EXPECTED and not any(o in names for o in B.OBSOLETE),
       "pasta contém só os artefatos do pacote consolidado (nenhum resto da rodada A)")
    for n in (MIG, RB):
        head = a[n].split("*/", 1)[0]
        ck("O2", a[n].lstrip().startswith("/*") and head.count("/*") == 1 and head.endswith("================================================================\n"),
           f"{n}: um único comentário de cabeçalho, sem '*/' interno (lição 5388)")
    return R


def load():
    return {p.name: p.read_text(encoding="utf-8") for p in HERE.iterdir() if p.suffix in (".sql", ".txt")}


def names_on_disk():
    return {p.name for p in HERE.iterdir() if p.is_file()}


MUTATIONS = [
    ("md5 da 5400 alterado no POST", POST, B.MD5_5400, "0" * 32, "H2"),
    ("manifesto com hash errado", MAN, "|write", "0|write", "M1"),
    ("POST com escrita", POST, "select jsonb_build_object(", "select jsonb_build_object( 'x', (select nextval('s')),", "M3"),
    ("grant para anon", MIG, f"grant execute on function {B.SIG_5399} to authenticated;", f"grant execute on function {B.SIG_5399} to authenticated, anon;", "P1"),
    ("duas transações", MIG, "\ncommit;\n", "\ncommit;\nbegin;\ncommit;\n", "U1"),
    ("reversão derruba a 5204", RB, f"drop function {B.SIG_5399};", f"drop function {B.SIG_5399};\ndrop function {B.SIG_5204};", "R1"),
    ("harness com BEGIN explícito", H, "set transaction isolation level repeatable read;", "begin isolation level repeatable read;", "V1"),
    ("sentinela antes do fim", H, "-- 13. Sem sessão", "do $$ begin raise exception using errcode = 'P8BOK', message = '5898 PASS'; end; $$;\n-- 13. Sem sessão", "V2"),
    ("CASE sem parênteses no IF", H, "if v_5204 <> (case v_sit", "if v_5204 <> case v_sit", "V4"),
    ("verificação removida", H, "raise exception '5898 FAIL 14", "raise notice '5898 FAIL 14", "V3"),
    ("credencial no artefato", MIG, "begin;\n", "begin; -- eyJhbGciOi\n", "S1"),
]


def main():
    a, names = load(), names_on_disk()
    res = checks(a, names)
    for i, ok, d in res:
        print(f"{'PASS' if ok else 'FAIL'}  {i:<3} {d}")
    killed, lines = 0, []
    for name, f, old, new, target in MUTATIONS:
        m = dict(a)
        assert m[f].count(old) >= 1, (name, old)
        m[f] = m[f].replace(old, new, 1)
        dead = any(i == target and not ok for i, ok, _ in checks(m, names))
        killed += dead
        lines.append(f"      {'morta' if dead else 'VIVA '}  [{target}] {name}")
    obsolete_dead = any(i == "O1" and not ok for i, ok, _ in checks(a, names | {B.OBSOLETE[0]}))
    killed += obsolete_dead
    lines.append(f"      {'morta' if obsolete_dead else 'VIVA '}  [O1] artefato obsoleto da rodada A presente")
    total_mut = len(MUTATIONS) + 1
    mut_ok = killed == total_mut
    print(f"{'PASS' if mut_ok else 'FAIL'}  MUT {killed}/{total_mut} mutações reprovadas pelo controle-alvo")
    print("\n".join(lines))
    total, passed = len(res) + 1, sum(ok for _, ok, _ in res) + mut_ok
    print(f"\nSTATIC CHECK P8-B (mínimo): {passed}/{total} {'PASS' if passed == total else 'FAIL'}")
    return 0 if passed == total else 1


if __name__ == "__main__":
    sys.exit(main())
