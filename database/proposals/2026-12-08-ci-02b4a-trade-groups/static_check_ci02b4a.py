"""CI-02B-4a — verificação estática do pacote 5421 (sem banco), com testes de mutação.
Executar a partir desta pasta:  python static_check_ci02b4a.py
"""

from __future__ import annotations

import hashlib
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_ci02b4a  # noqa: E402

MIG = (HERE / "5421_create_trade_group_reads.sql").read_text(encoding="utf-8")
PRE = (HERE / "CI02B4A_PRE_readonly.sql").read_text(encoding="utf-8")
POST = (HERE / "CI02B4A_POST_readonly.sql").read_text(encoding="utf-8")
RB = (HERE / "ROLLBACK_5421.sql").read_text(encoding="utf-8")
HARNESS = (HERE / "5907_validate_ci02b4a_trade_groups_HARNESS.sql").read_text(encoding="utf-8")
RUN = (HERE / "5907_RUN_ci02b4a_harness_rollback_MGMTAPI.sql").read_text(encoding="utf-8")
AFTER = (HERE / "CI02B4A_HARNESS_AFTER_readonly.sql").read_text(encoding="utf-8")
FORBIDDEN = r"(?i)\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|lock|comment|copy|call|do|execute|vacuum|analyze|refresh|reindex|cluster|set_config|nextval|setval|pg_terminate_backend|pg_cancel_backend|dblink)\b"
G = "public.get_my_trade_groups(text, text, uuid, text, text, text[], integer, integer)"
F = "public.get_my_trade_group_facets(text)"


def strip(sql: str) -> str:
    sql = re.sub(r"/\*.*?\*/", " ", sql, flags=re.S)
    return re.sub(r"--[^\n]*", " ", sql)


def read_only_gate(sql: str) -> bool:
    s = re.sub(r"'(?:[^']|'')*'", "''", strip(sql)).strip()
    return bool(re.match(r"(?i)^select\b", s)) and s.count(";") == 1 and s.endswith(";") and "$" not in s \
        and not re.search(FORBIDDEN, s)


def bodies(sql: str) -> tuple[str, str]:
    g = re.search(r"create function public\.get_my_trade_groups\(.*?\nas \$fn\$(.*?)\$fn\$;", sql, re.S)
    f = re.search(r"create function public\.get_my_trade_group_facets\(.*?\nas \$fn\$(.*?)\$fn\$;", sql, re.S)
    return (g.group(1) if g else ""), (f.group(1) if f else "")


def checks(mig_raw: str) -> list[tuple[str, bool, str]]:
    mig = strip(mig_raw)
    bg, bf = bodies(mig_raw)
    both = bg + bf
    out = []
    add = lambda cid, ok, d: out.append((cid, bool(ok), d))  # noqa: E731
    add("S01", "PROPOSTA — NÃO EXECUTADA" in mig_raw and mig.strip().startswith("begin;") and mig.strip().endswith("commit;"),
        "transação única, proposta não executada")
    add("S02", mig.count("create function public.") == 2 and not re.search(r"(?i)\b(create|alter|drop)\s+(table|trigger|policy|index|view)\b", mig)
        and not re.search(r"(?i)\b(insert|update|delete|truncate)\b", both) and "set_my_trade_classification" not in both,
        "só duas funções de leitura; nenhuma tabela, índice, gatilho ou escrita")
    add("S03", mig.count("security definer\nstable\nset search_path = ''") == 2
        and f"revoke all on function {G} from public, anon;" in mig and f"grant execute on function {G} to authenticated;" in mig
        and f"revoke all on function {F} from public, anon;" in mig and f"grant execute on function {F} to authenticated;" in mig
        and "service_role" not in mig and "security invoker" not in mig.lower() and " to anon" not in mig,
        "definer, estáveis, search_path vazio, EXECUTE só authenticated")
    add("S04", all(b.count("  if v_uid is null then\n    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';") == 1
                   and "select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;" in b
                   and "join public.physical_card pc on pc.id = t.physical_card_id and pc.inventory_id = v_inv" in b
                   and "where t.inventory_id = v_inv and t.state = p_state" in b for b in (bg, bf)),
        "só o inventário de auth.uid(), pela classificação e pelo exemplar")
    add("S05", all("p_state is null or p_state not in ('AVAILABLE', 'NOT_NEGOTIABLE')" in b and "from public.trade_availability t" in b
                   for b in (bg, bf))
        and not re.search(r"collection_allocation|slot_assignment|trade_candidates|get_my_trade_states|platform_|network_|birth_", both),
        "estado lido da 5419 (trade_availability), sem recalcular elegibilidade, idade ou Rede")
    add("S06", "     where v_conds is null or m.cond = any (v_conds)\n  ), agg as (" in bg and "      from cp\n" in bg
        and re.search(r"join grp g on g\.variant_id = m\.variant_id and g\.lang_id = m\.lang_id\n\s+where v_conds", bg) is not None,
        "condição filtrada por exemplar ANTES de agrupar (cp → agg)")
    add("S07", "p_limit not between 1 and 100 or p_offset is null or p_offset not between 0 and 100000" in bg
        and "     limit p_limit offset p_offset\n" in bg
        and "s.v_default desc, s.v_order, s.variant_id, s.lang_code, s.lang_id) as pos" in bg and "   order by p.pos;" in bg,
        "página limitada (1..100) e ordem total estável (termina na chave do grupo)")
    add("S08", re.search(r"\), tot as \(\n.*?\n\s+from sel s\n\s+\), page as", bg, re.S) is not None and "   cross join tot t" in bg,
        "totais do conjunto filtrado inteiro (sel), não da página")
    add("S09", "jsonb_build_object('physical_card_id', x.copy_id, 'condition_code', x.cond, 'classified_at', x.cls_at)" in bg
        and "       from cp x\n" in bg and "      where x.variant_id = p.variant_id and x.lang_id = p.lang_id\n   ) l\n" in bg
        and "count(*)::integer as n_state from mine m group by m.variant_id, m.lang_id" in bg,
        "cada grupo da página lista os ids dos exemplares físicos filtrados (cp) e a contagem no estado")
    add("S13", re.search(r"\), agg as \(\n(?:.*\n){0,2}\s+select cp\.variant_id, cp\.lang_id, count\(\*\)::integer as n\n\s+from cp\n\s+group by", bg) is not None
        and bg.count("jsonb_agg(") == 1,
        "JSON dos exemplares só para os grupos da página (agg só conta)")
    add("S10", both.count("join public.rarity r on r.id = c.rarity_id") == 2
        and "nullif(concat_ws(' · ', vt.name, pp.name, ec.name), '')" in bg
        and "cat.code = 'CARD_FRONT' and ca.is_primary and ca.is_active" in bg and "ca.card_id in (select p.c_id from page p)" in bg
        and "max(ca.storage_path) filter (where l.code = 'pt-BR') as path_pt" in bg
        and "f.path_pt::text, f.path_en::text" in bg,
        "raridade canônica (card.rarity_id); rótulo e imagem como a 5420, só das cartas da página")
    add("S11", "  if length(v_q) > 100 then\n    raise exception 'INVALID_SEARCH'" in bg
        and bg.count("'\\', '\\\\'), '%', '\\%'), '_', '\\_')") == 3 and bg.count("escape '\\'") == 4,
        "busca limitada a 100 caracteres, curingas do usuário escapados")
    add("S12", "array_ndims(p_conditions) <> 1 or cardinality(p_conditions) > 12" in bg
        and "where not exists (select 1 from public.card_condition cc where cc.code = upper(btrim(x.code)))" in bg,
        "condições validadas contra card_condition (sem nulo, unidimensional, até 12)")
    return out


def package_checks() -> list[tuple[str, bool, str]]:
    out = []
    out.append(("M01", build_ci02b4a.build_post(MIG) == POST, "POST gerado confere (md5 dos dois corpos da 5421)"))
    out.append(("M02", read_only_gate(PRE) and read_only_gate(POST) and read_only_gate(AFTER), "PRE, POST e conferência posterior: um SELECT somente leitura (regra do executor)"))
    keys = lambda s: set(re.findall(r"'([a-z0-9_]+_md5)'", s))  # noqa: E731
    out.append(("M03", keys(PRE) == keys(POST) == keys(AFTER) == {"trade_5419_md5", "trade_5420_md5"}
                and all("p.proname not in ('get_my_trade_copy_details', 'get_my_trade_groups', 'get_my_trade_group_facets')" in s
                        for s in (PRE, POST, AFTER))
                and "'770805c82bdb7a98e7a3e167e7266026'" in PRE and "'770805c82bdb7a98e7a3e167e7266026'" in POST
                and "= 'b747e019192aed9fc9fe35e191afe142'," in PRE and "= 'b747e019192aed9fc9fe35e191afe142'," in POST,
                "PRE, POST e conferência posterior com as mesmas chaves *_md5 (5419 e 5420 intactas; 5420 pelo corpo do LIVE)"))
    ok = True
    for name in ("CI02B4A_MANIFEST.txt", "CI02B4A_HARNESS_MANIFEST.txt", "CI02B4A_HARNESS_AFTER_MANIFEST.txt"):
        for ln in (HERE / name).read_text(encoding="utf-8").splitlines():
            if ln and not ln.startswith("#"):
                f = ln.split("|")[1].split("\\")[-1]
                ok &= hashlib.sha256((HERE / f).read_bytes()).hexdigest() == ln.split("|")[2]
    out.append(("M04", ok, "os três manifestos conferem com os arquivos"))
    rb = strip(RB)
    out.append(("M05", re.findall(r"drop function ([^;]+);", rb) == [G, F]
                and not re.search(r"(?i)\b(delete|update|truncate|drop\s+table)\b", rb), "ROLLBACK remove só as duas funções"))
    ids = re.findall(r"'id','([^']+)'", HARNESS)
    normal = [i for i in ids if i not in ("F.1", "X.1")]
    exp = re.search(r"v_expected integer := (\d+);", HARNESS)
    out.append(("M06", len(ids) == len(set(ids)) and exp and int(exp.group(1)) == len(normal) == build_ci02b4a.EXPECTED
                and f"GATE esperado: {len(normal)}/{len(normal)} PASS" in HARNESS and HARNESS in RUN
                and RUN.count("raise exception using") == 1 and "C4AOK" in RUN and "wh_5905" not in RUN and "wh_5906" not in RUN,
                f"harness 5907 ({len(normal)} verificações) integral na moldura, sentinela única C4AOK/C4ANO"))
    out.append(("M07", "\r" not in MIG + PRE + POST + RUN + AFTER + RB, "LF em todos os arquivos executáveis"))
    after_lines = [ln for ln in (HERE / "CI02B4A_HARNESS_AFTER_MANIFEST.txt").read_text(encoding="utf-8").splitlines() if ln and not ln.startswith("#")]
    out.append(("M08", [ln.split("|")[1].split("\\")[-1] for ln in after_lines] == ["CI02B4A_POST_readonly.sql", "CI02B4A_HARNESS_AFTER_readonly.sql"]
                and "like 'wh907%@example.invalid'" in AFTER and "e.code like 'TD\\_%' and e.name like 'TD Harness %'" in AFTER
                and "c.name like 'TD %' and cs.name like 'TD Set %'" in AFTER
                and all(p in HARNESS for p in ("'wh907' || u.t", "'@example.invalid'", "'TD_' || upper(v_sfx)", "'TD Harness ' || v_sfx",
                                                "'TD' || upper(v_sfx)", "'TD Set ' || v_sfx", "'TD Pikáchu'", "'TD Eevee'", "'TD V ' || translate(g::text", "'TD Ditto'")),
                "conferência posterior procura os mesmos identificadores que o harness cria"))
    out.append(("M09", "set_my_trade_classification" in HARNESS and "insert into public.trade_availability" not in HARNESS,
                "harness classifica só pela ação expressa da 5419 (nunca grava a tabela direto)"))
    return out


MUTATIONS = [
    ("sem filtro de titular na classificação", "     where t.inventory_id = v_inv and t.state = p_state\n  ), grp as (", "     where t.state = p_state\n  ), grp as ("),
    ("estado ignorado", "     where t.inventory_id = v_inv and t.state = p_state\n  ), grp as (", "     where t.inventory_id = v_inv\n  ), grp as ("),
    ("sem identidade obrigatória", "  if v_uid is null then", "  if false then"),
    ("elegibilidade recalculada", "      from public.trade_availability t\n      join public.physical_card pc on pc.id = t.physical_card_id and pc.inventory_id = v_inv\n     where t.inventory_id = v_inv and t.state = p_state\n  ), grp",
     "      from public.trade_availability t\n      join public.physical_card pc on pc.id = t.physical_card_id and pc.inventory_id = v_inv\n     where t.inventory_id = v_inv and t.state = p_state\n       and not exists (select 1 from public.collection_allocation a where a.physical_card_id = pc.id)\n  ), grp"),
    ("condição filtrada depois de agrupar", "     where v_conds is null or m.cond = any (v_conds)\n  ), agg as (", "  ), agg as ("),
    ("totais só da página", "      from sel s\n  ), page as (", "      from (select * from sel limit p_limit) s\n  ), page as ("),
    ("página sem limite", "p_limit not between 1 and 100", "p_limit < 1"),
    ("ordem sem desempate pela chave", "s.v_default desc, s.v_order, s.variant_id, s.lang_code, s.lang_id) as pos", "s.v_default desc, s.v_order) as pos"),
    ("exemplar sem identidade", "jsonb_build_object('physical_card_id', x.copy_id,", "jsonb_build_object('copy', x.copy_id,"),
    ("lista sem o filtro de condição", "       from cp x\n", "       from mine x\n"),
    ("JSON de todos os grupos", "    select cp.variant_id, cp.lang_id, count(*)::integer as n\n", "    select cp.variant_id, cp.lang_id, count(*)::integer as n, jsonb_agg(cp.copy_id) as j\n"),
    ("raridade inferida", "      join public.rarity r on r.id = c.rarity_id\n      join public.language lg on lg.id = k.lang_id\n      left join", "      left join public.rarity r on r.code = 'COMMON'\n      join public.language lg on lg.id = k.lang_id\n      left join"),
    ("curingas sem escape", "v_like_nm := '%' || replace(replace(replace(lower(extensions.unaccent(v_q)), '\\', '\\\\'), '%', '\\%'), '_', '\\_') || '%';", "v_like_nm := '%' || lower(extensions.unaccent(v_q)) || '%';"),
    ("busca sem limite", "  if length(v_q) > 100 then", "  if false then"),
    ("exposta a anon", f"revoke all on function {G} from public, anon;", f"grant execute on function {G} to anon;"),
    ("invoker", "security definer\nstable", "stable"),
    ("escrita na leitura", "  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;\n\n  return query", "  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;\n  delete from public.trade_availability_revocation;\n\n  return query"),
    ("condição sem validação", "where not exists (select 1 from public.card_condition cc where cc.code = upper(btrim(x.code)))", "where false"),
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
