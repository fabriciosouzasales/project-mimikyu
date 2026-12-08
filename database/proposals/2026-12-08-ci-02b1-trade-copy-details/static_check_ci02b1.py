"""CI-02B-1 — verificação estática do pacote 5420 (sem banco), com testes de mutação.
Executar a partir desta pasta:  python static_check_ci02b1.py
"""

from __future__ import annotations

import hashlib
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_ci02b1  # noqa: E402

MIG = (HERE / "5420_create_get_my_trade_copy_details.sql").read_text(encoding="utf-8")
PRE = (HERE / "CI02B1_PRE_readonly.sql").read_text(encoding="utf-8")
POST = (HERE / "CI02B1_POST_readonly.sql").read_text(encoding="utf-8")
RB = (HERE / "ROLLBACK_5420.sql").read_text(encoding="utf-8")
HARNESS = (HERE / "5906_validate_ci02b1_trade_copy_details_HARNESS.sql").read_text(encoding="utf-8")
RUN = (HERE / "5906_RUN_ci02b1_harness_rollback_MGMTAPI.sql").read_text(encoding="utf-8")
AFTER = (HERE / "CI02B1_HARNESS_AFTER_readonly.sql").read_text(encoding="utf-8")
FORBIDDEN = r"(?i)\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|lock|comment|copy|call|do|execute|vacuum|analyze|refresh|reindex|cluster|set_config|nextval|setval|pg_terminate_backend|pg_cancel_backend|dblink)\b"


def strip(sql: str) -> str:
    sql = re.sub(r"/\*.*?\*/", " ", sql, flags=re.S)
    return re.sub(r"--[^\n]*", " ", sql)


def read_only_gate(sql: str) -> bool:
    s = re.sub(r"'(?:[^']|'')*'", "''", strip(sql)).strip()
    return bool(re.match(r"(?i)^select\b", s)) and s.count(";") == 1 and s.endswith(";") and "$" not in s \
        and not re.search(FORBIDDEN, s)


def body(sql: str) -> str:
    m = re.search(r"\nas \$fn\$(.*?)\$fn\$;", sql, re.S)
    return m.group(1) if m else ""


def checks(mig_raw: str) -> list[tuple[str, bool, str]]:
    mig = strip(mig_raw)
    b = body(mig_raw)
    out = []
    add = lambda cid, ok, d: out.append((cid, bool(ok), d))  # noqa: E731
    add("S01", "PROPOSTA — NÃO EXECUTADA" in mig_raw and mig.strip().startswith("begin;") and mig.strip().endswith("commit;"),
        "transação única, proposta não executada")
    add("S02", mig.count("create function public.") == 1 and not re.search(r"(?i)\b(create|alter|drop)\s+(table|trigger|policy|index)\b", mig)
        and not re.search(r"(?i)\b(insert|update|delete)\b", b), "só uma função; nenhuma tabela, gatilho, índice ou escrita")
    add("S03", "security definer\nstable\nset search_path = ''" in mig and "revoke all on function public.get_my_trade_copy_details(uuid[]) from public, anon;" in mig
        and "grant execute on function public.get_my_trade_copy_details(uuid[]) to authenticated;" in mig
        and "service_role" not in mig and "security invoker" not in mig.lower(), "definer, estável, search_path vazio, EXECUTE só authenticated")
    add("S04", "  if v_uid is null then\n    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';" in b and "where i.owner_user_id = v_uid" in b
        and "pc.id = any (p_physical_card_ids) and pc.inventory_id = v_inv" in b, "só exemplares do inventário de auth.uid()")
    add("S05", "cardinality(p_physical_card_ids) > 500" in b and "array_position(p_physical_card_ids, null)" in b
        and "array_ndims(p_physical_card_ids) <> 1" in b, "lote limitado a 500, sem nulo, unidimensional")
    add("S06", not re.search(r"trade_availability|collection_allocation|slot_assignment|trade_candidates|network_", b),
        "não lê classificação, organização nem Rede: a 5419 é a fonte única de elegibilidade")
    add("S07", "order by m.id" in b and "select m.id, c.id" in b and "from mine m" in b,
        "uma linha por exemplar físico, ordem estável por id")
    add("S08", "nullif(concat_ws(' · ', vt.name, pp.name, ec.name), '')" in b and "cat.code = 'CARD_FRONT' and ca.is_primary and ca.is_active" in b
        and "max(ca.storage_path) filter (where l.code = 'pt-BR') as path_pt" in b
        and "max(ca.storage_path) filter (where l.code = 'en') as path_en" in b
        and "f.path_pt::text, f.path_en::text" in b
        and re.search(r"image_path_pt\s+text,\s*\n\s*image_path_en\s+text", mig_raw) is not None,
        "rótulo da variante como 5163; imagem pt-BR → image_path_pt e en → image_path_en (mesma ordem na saída)")
    return out


def package_checks() -> list[tuple[str, bool, str]]:
    out = []
    out.append(("M01", build_ci02b1.build_post(MIG) == POST, "POST gerado confere (md5 do corpo da 5420)"))
    out.append(("M02", read_only_gate(PRE) and read_only_gate(POST) and read_only_gate(AFTER), "PRE, POST e conferência posterior: um SELECT somente leitura (regra do executor)"))
    out.append(("M03", set(re.findall(r"'([a-z0-9_]+_md5)'", PRE)) == set(re.findall(r"'([a-z0-9_]+_md5)'", POST))
                == set(re.findall(r"'([a-z0-9_]+_md5)'", AFTER)) == {"trade_5419_md5"},
                "PRE e POST com a mesma chave *_md5: corpos da 5419 intactos"))
    ok = True
    for name in ("CI02B1_MANIFEST.txt", "CI02B1_HARNESS_MANIFEST.txt", "CI02B1_HARNESS_AFTER_MANIFEST.txt"):
        for ln in (HERE / name).read_text(encoding="utf-8").splitlines():
            if ln and not ln.startswith("#"):
                f = ln.split("|")[1].split("\\")[-1]
                ok &= hashlib.sha256((HERE / f).read_bytes()).hexdigest() == ln.split("|")[2]
    out.append(("M04", ok, "os três manifestos conferem com os arquivos"))
    rb = strip(RB)
    out.append(("M05", re.findall(r"drop function ([^;]+);", rb) == ["public.get_my_trade_copy_details(uuid[])"]
                and not re.search(r"(?i)\b(delete|update|truncate|drop\s+table)\b", rb), "ROLLBACK remove só a função"))
    ids = re.findall(r"'id','([^']+)'", HARNESS)
    normal = [i for i in ids if i not in ("F.1", "X.1")]
    exp = re.search(r"v_expected integer := (\d+);", HARNESS)
    out.append(("M06", len(ids) == len(set(ids)) and exp and int(exp.group(1)) == len(normal) == build_ci02b1.EXPECTED
                and f"GATE esperado: {len(normal)}/{len(normal)} PASS" in HARNESS and HARNESS in RUN
                and RUN.count("raise exception using") == 1 and "C2BOK" in RUN and "wh_5905" not in RUN,
                f"harness 5906 ({len(normal)} verificações) integral na moldura, sentinela única C2BOK/C2BNO"))
    after_lines = [ln for ln in (HERE / "CI02B1_HARNESS_AFTER_MANIFEST.txt").read_text(encoding="utf-8").splitlines() if ln and not ln.startswith("#")]
    out.append(("M08", [ln.split("|")[1].split("\\")[-1] for ln in after_lines] == ["CI02B1_POST_readonly.sql", "CI02B1_HARNESS_AFTER_readonly.sql"]
                and all(k in AFTER for k in ("'sem_usuarios_ensaio'", "'sem_inventarios_ensaio'", "'sem_exemplares_ensaio'",
                                             "'sem_classificacoes_ensaio'", "'sem_catalogo_ensaio'"))
                and "like 'wh906%@example.invalid'" in AFTER and "e.code like 'TD\\_%' and e.name like 'TD Harness %'" in AFTER
                and all(p in HARNESS for p in ("'wh906' || u.t", "'@example.invalid'", "'TD_' || upper(v_sfx)", "'TD Harness ' || v_sfx",
                                                "'TD' || upper(v_sfx)", "'TD Set ' || v_sfx", "'TD K1'"))
                and "jsonb_build_object('id','4.2','ok', v_ids2 = array[x2] and n = 1," in HARNESS,
                "conferência posterior: POST → ausência de resíduo pelos identificadores do ensaio (os mesmos do harness); 4.2 com identidade exata"))
    out.append(("M07", "\r" not in MIG + PRE + POST + RUN, "LF em todos os arquivos executáveis"))
    return out


MUTATIONS = [
    ("sem filtro de titular", " and pc.inventory_id = v_inv", ""),
    ("segunda fonte de elegibilidade", "      from public.physical_card pc\n", "      from public.physical_card pc join public.trade_availability ta on ta.physical_card_id = pc.id\n"),
    ("lote sem limite", "  if cardinality(p_physical_card_ids) > 500 then", "  if false then"),
    ("sem identidade obrigatória", "  if v_uid is null then", "  if false then"),
    ("exposta a anon", "revoke all on function public.get_my_trade_copy_details(uuid[]) from public, anon;", "grant execute on function public.get_my_trade_copy_details(uuid[]) to anon;"),
    ("invoker", "security definer\nstable", "stable"),
    ("agrupa e perde o exemplar", "   order by m.id;", "   group by 1 order by 1;"),
    ("imagens trocadas de idioma", "filter (where l.code = 'pt-BR') as path_pt", "filter (where l.code = 'en') as path_pt"),
    ("colunas de imagem trocadas na saída", "f.path_pt::text, f.path_en::text", "f.path_en::text, f.path_pt::text"),
    ("escrita na leitura", "  return query\n  with mine as (", "  delete from public.trade_availability_revocation;\n  return query\n  with mine as ("),
]


def main() -> int:
    res = checks(MIG) + package_checks()
    fails = sum(0 if ok else 1 for _, ok, _ in res)
    for cid, ok, d in res:
        print(f"{'PASS' if ok else 'FAIL'} {cid} {d}")
    und = 0
    for name, a, b in MUTATIONS:
        if a not in MIG:
            print(f"MUTAÇÃO INVÁLIDA: {name}"); und += 1; continue
        failed = [cid for cid, ok, _ in checks(MIG.replace(a, b, 1)) if not ok]
        print(f"{'DETECTADA' if failed else 'NÃO DETECTADA'} mutação '{name}' → {','.join(failed) or '-'}")
        und += 0 if failed else 1
    print(f"\nverificações: {len(res) - fails}/{len(res)} PASS; mutações detectadas: {len(MUTATIONS) - und}/{len(MUTATIONS)}")
    return 0 if fails == 0 and und == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
