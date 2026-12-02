#!/usr/bin/env python3
"""Pokédex P8-H — gerador do pacote.

Lê os modelos em `src/`, calcula as constantes a partir dos ARQUIVOS CANÔNICOS do repositório
(5188, 5201, 5358, 5359 em database/schema/) e dos corpos das funções novas, substitui os marcadores
`__MD5_*__` e grava os arquivos executáveis na pasta do pacote, com os manifestos do executor
(STD-005 §3: passo|arquivo|sha256|modo).

Determinístico: rodar duas vezes produz bytes idênticos. Executar nesta pasta: `python build_p8h.py`.
"""
import hashlib
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
SRC = HERE / "src"
SCHEMA = HERE.parents[1] / "schema"
REL = "database\\proposals\\2026-11-30-p8-h-pokedex-progress-history\\"

MIGRATION = "5401_create_pokedex_progress_history.sql"
SCHEDULE = "5402_schedule_pokedex_progress_capture.sql"
HARNESS = "5899_validate_pokedex_progress_history.sql"
PRE, POST, POST_S = "P8H_PRE_readonly.sql", "P8H_POST_readonly.sql", "P8H_POST_SCHEDULE_readonly.sql"
N1, N2 = "P8H_N1_readonly.sql", "P8H_N2_readonly.sql"
RB1, RB2 = "ROLLBACK_5401.sql", "ROLLBACK_5402.sql"
GENERATED = [MIGRATION, SCHEDULE, HARNESS, PRE, POST, POST_S, N1, N2, RB1, RB2]

# Retrato conferido no LIVE em 2026-11-30 (somente leitura) — o gerador exige que os arquivos
# canônicos produzam exatamente estes valores (V03).
EXPECTED_CANONICAL = {
    "MD5_5188": "27ccf51208b270822f01fe5188de06a1",
    "MD5_5201": "64ba37698aad910c9fec176a80a4659c",
    "MD5_R2F_CAPTURE": "827139f6dfad0549c0ffd505b120e2b8",
    "MD5_R2F_READ": "1cfb2bff78014099c283862a7e720062",
    "MD5_R2F_JOB": "6b82e8d0501f1ac5f33bc34df381865c",
}


def md5(text):
    return hashlib.md5(text.encode("utf-8")).hexdigest()


def sha256(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def read(path):
    return path.read_text(encoding="utf-8")


def dollar_bodies(sql, tag=None):
    if tag:
        return re.findall(r"\$" + tag + r"\$([\s\S]*?)\$" + tag + r"\$", sql)
    return [m[1] for m in re.findall(r"\bAS\s+(\$[A-Za-z_]*\$)([\s\S]*?)\1", sql, flags=re.I)]


def canonical():
    b5188 = dollar_bodies(read(SCHEMA / "5188_update_collection_completion_summary_master_finish.sql"))
    b5201 = dollar_bodies(read(SCHEMA / "5201_create_get_my_pokedex_generation_options_function.sql"))
    b5358 = dollar_bodies(read(SCHEMA / "5358_create_collection_completion_history.sql"))
    job = dollar_bodies(read(SCHEMA / "5359_schedule_collection_completion_capture.sql"), "cron")
    assert len(b5188) == 1 and len(b5201) == 1 and len(b5358) == 2 and len(job) == 1, "canônicos com forma inesperada"
    got = {
        "MD5_5188": md5(b5188[0]),
        "MD5_5201": md5(b5201[0]),
        "MD5_R2F_CAPTURE": md5(b5358[0]),
        "MD5_R2F_READ": md5(b5358[1]),
        "MD5_R2F_JOB": md5(job[0]),
    }
    if got != EXPECTED_CANONICAL:
        raise SystemExit(f"STOP: canônicos do repositório divergem do retrato do LIVE: {got}")
    return got


def new_bodies(migration_src):
    fns = re.findall(r"create function ([\w.]+)\([\s\S]*?as \$fn\$([\s\S]*?)\$fn\$;", migration_src)
    names = [n for n, _ in fns]
    assert names == ["internal.capture_pokedex_progress_collection", "internal.capture_pokedex_progress",
                     "public.get_my_pokedex_progress_history"], names
    return {"MD5_WORKER": md5(fns[0][1]), "MD5_CAPTURE": md5(fns[1][1]), "MD5_READ": md5(fns[2][1])}


def constants():
    c = canonical()
    c.update(new_bodies(read(SRC / MIGRATION)))
    job = dollar_bodies(read(SRC / SCHEDULE), "cron")
    assert len(job) == 1
    c["MD5_P8H_JOB"] = md5(job[0])
    return c


def render(name, c):
    text = read(SRC / name)
    for k, v in c.items():
        text = text.replace(f"__{k}__", v)
    left = re.findall(r"__MD5_[A-Z0-9_]+__", text)
    assert not left, f"{name}: marcador sem valor {left}"
    return text


def manifest(title, steps, out):
    lines = [f"# {title} passo|arquivo|sha256|modo"]
    for i, (name, mode) in enumerate(steps, 1):
        lines.append(f"{i}|{REL}{name}|{sha256(out[name])}|{mode}")
    return "\n".join(lines) + "\n"


def build():
    c = constants()
    out = {name: render(name, c) for name in GENERATED}
    mans = {
        "P8H_MANIFEST.txt": manifest("Pokédex P8-H / 5401 — fundação (STD-005 §3, v1.4).",
                                     [(PRE, "gate"), (MIGRATION, "write"), (POST, "gate")], out),
        "P8H_VALIDATION_MANIFEST.txt": manifest("Pokédex P8-H / 5899 — validação (transação sempre desfeita; autorização própria).",
                                                [(POST, "gate"), (HARNESS, "write")], out),
        "P8H_SCHEDULE_MANIFEST.txt": manifest("Pokédex P8-H / 5402 — agendamento (só depois da 5899 PASS; autorização própria).",
                                              [(POST, "gate"), (SCHEDULE, "write"), (POST_S, "gate")], out),
        "P8H_N1_MANIFEST.txt": manifest("Pokédex P8-H / N1 — primeiro fechamento real (somente leitura).", [(N1, "gate")], out),
        "P8H_N2_MANIFEST.txt": manifest("Pokédex P8-H / N2 — segundo fechamento real (somente leitura).", [(N2, "gate")], out),
    }
    out.update(mans)
    return c, out


def main():
    c, out = build()
    for name, text in out.items():
        (HERE / name).write_text(text, encoding="utf-8", newline="\n")
    for k in sorted(c):
        print(f"{k} = {c[k]}")
    for name in sorted(out):
        print(f"{sha256(out[name])}  {name}")


if __name__ == "__main__":
    sys.exit(main())
