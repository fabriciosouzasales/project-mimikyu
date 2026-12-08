"""CI-02A — verificação estática do pacote 5419 (sem banco), com testes de mutação dos controles críticos.

Executar a partir desta pasta:  python static_check_ci02a.py
Saída: uma linha por verificação (PASS/FAIL), depois as mutações (cada uma precisa ser DETECTADA).
"""

from __future__ import annotations

import hashlib
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_ci02a  # noqa: E402

MIG = (HERE / "5419_create_trade_availability_foundation.sql").read_text(encoding="utf-8")
PRE = (HERE / "CI02A_PRE_readonly.sql").read_text(encoding="utf-8")
POST = (HERE / "CI02A_POST_readonly.sql").read_text(encoding="utf-8")
RB = (HERE / "ROLLBACK_5419.sql").read_text(encoding="utf-8")
HARNESS = (HERE / "5905_validate_ci02a_trade_availability_HARNESS.sql").read_text(encoding="utf-8")
MANIFEST = (HERE / "CI02A_MANIFEST.txt").read_text(encoding="utf-8")

TITULAR = [
    "set_my_trade_classification", "get_my_trade_overview", "get_my_trade_candidates", "get_my_trade_classified",
    "get_my_trade_states", "get_my_trade_revocations", "dismiss_my_trade_revocations",
]
INTERNAL = ["trade_availability_guard", "trade_availability_revoke_on_organize", "trade_copy_flags", "trade_candidates"]
TABLES = ["trade_availability", "trade_availability_revocation"]
P7_TRIGGERS = {
    "trg_trade_revoke_on_allocation_insert": ("insert", "collection_allocation", "COLLECTION"),
    "trg_trade_revoke_on_allocation_update": ("update", "collection_allocation", "COLLECTION"),
    "trg_trade_revoke_on_slot_insert": ("insert", "collection_layout_slot_assignment", "BINDER"),
    "trg_trade_revoke_on_slot_update": ("update", "collection_layout_slot_assignment", "BINDER"),
}


def strip_comments(sql: str) -> str:
    sql = re.sub(r"/\*.*?\*/", "", sql, flags=re.S)
    return re.sub(r"--[^\n]*", "", sql)


def function_block(sql: str, name: str) -> str:
    m = re.search(rf"create function public\.{name}\(.*?\n\$fn\$;", sql, re.S)
    return m.group(0) if m else ""


def checks(mig_raw: str) -> list[tuple[str, bool, str]]:
    mig = strip_comments(mig_raw)
    out: list[tuple[str, bool, str]] = []

    def add(cid: str, ok: bool, detail: str) -> None:
        out.append((cid, bool(ok), detail))

    add("S01", "PROPOSTA — NÃO EXECUTADA" in mig_raw and mig.strip().startswith("begin;") and mig.strip().endswith("commit;")
        and "set local lock_timeout" in mig, "transação única, proposta não executada, lock_timeout")
    add("S02", all(f"alter table public.{t} enable row level security;" in mig for t in TABLES)
        and "create policy" not in mig.lower(), "RLS ligada nas duas tabelas, nenhuma política")
    add("S03", all(f"revoke all on table public.{t} from {r};" in mig for t in TABLES for r in ("public", "anon", "authenticated"))
        and not re.search(r"grant\s+[^;]*\s+on\s+table", mig, re.I), "tabelas sem privilégio para clientes")
    blocks = {n: function_block(mig, n) for n in TITULAR + INTERNAL}
    add("S04", all(blocks.values()) and all("set search_path = ''" in b for b in blocks.values())
        and mig.count("create function public.") == len(TITULAR) + len(INTERNAL), "11 funções, todas com search_path vazio")
    add("S05", all("security definer" in blocks[n] and "auth.uid()" in blocks[n] and "'NOT_AUTHENTICATED' using errcode = '28000'" in blocks[n]
                   for n in TITULAR)
        and all(re.search(rf"grant execute on function public\.{n}\([^)]*\) to authenticated;", mig) for n in TITULAR)
        and all(re.search(rf"revoke all on function public\.{n}\([^)]*\) from public, anon;", mig) for n in TITULAR),
        "titular: definer, identidade obrigatória, EXECUTE só para authenticated")
    add("S06", all(re.search(rf"revoke all on function public\.{n}\([^)]*\) from public, anon, authenticated;", mig) for n in INTERNAL)
        and not any(re.search(rf"grant [^;]* function public\.{n}\(", mig) for n in INTERNAL), "funções internas fechadas")
    add("S07", "service_role" not in mig and "security invoker" not in mig.lower() and not re.search(r"\b(drop|truncate)\b", mig, re.I),
        "sem service_role, sem invoker, sem DROP/TRUNCATE")

    setb = blocks["set_my_trade_classification"]
    mk = setb.split("if p_action = 'MAKE_AVAILABLE' then", 2)
    make_branch = mk[2].split("elsif p_action = 'WITHDRAW'")[0] if len(mk) == 3 else ""
    add("E01", "perform public.platform_require_adult(v_uid);" in setb.split("select array_agg(distinct x)")[0],
        "disponibilizar exige adulto (antes de qualquer escrita)")
    q_part = make_branch.split("with q as (", 1)[-1].split("), ins as (", 1)[0] if "with q as (" in make_branch else ""
    add("E02", all(s in q_part for s in ("public.collection_allocation a where a.physical_card_id = x.id) as coll",
                                         "public.collection_layout_slot_assignment s where s.physical_card_id = x.id) as bind",
                                         "t.physical_card_id = x.id and t.state = 'NOT_NEGOTIABLE') as prot",
                                         "t.physical_card_id = x.id and t.state = 'AVAILABLE') as avail"))
        and "       where not q.prot and not q.coll and not q.bind and not q.avail\n" in make_branch,
        "elegibilidade: sem coleção, sem fichário, sem proteção, sem marcação")
    add("E03", "order by pc.id" in setb and "for update" in setb and "v_locked <> cardinality(v_ids)" in setb
        and "pc.inventory_id = v_inv" in setb, "trava em ordem de id; lote todo ou nada na titularidade")
    add("E04", all("cardinality(p_physical_card_ids) > 500" in blocks[n] for n in
                   ("set_my_trade_classification", "get_my_trade_states", "dismiss_my_trade_revocations"))
        and all("p_limit > 500" in blocks[n] for n in ("get_my_trade_candidates", "get_my_trade_classified", "get_my_trade_revocations")),
        "lotes e páginas limitados a 500")
    tail = setb.split("elsif p_action = 'PROTECT' then", 1)
    protect_branch, _, unprotect_branch = (tail[1] if len(tail) == 2 else "").partition("\n  else")
    add("E05", "where t.state = 'AVAILABLE'" in protect_branch and "t.state = 'NOT_NEGOTIABLE'" in unprotect_branch
        and "delete from public.trade_availability t" in unprotect_branch,
        "PROTECT só sobrescreve AVAILABLE; UNPROTECT só remove proteção")
    add("E08", all(f in setb for f in ("ineligible_protected  integer", "ineligible_collection integer", "ineligible_binder     integer",
                                       "where not q.prot and not q.coll and not q.bind and not q.avail",
                                       "select (select count(*) from ins)::integer,",
                                       "(count(*) filter (where not q.prot and not q.coll and q.bind))::integer",
                                       "v_ineligible := v_in_prot + v_in_coll + v_in_bind;",
                                       "or v_changed + v_unchanged + v_ineligible <> cardinality(v_ids) then",
                                       "raise exception 'TRADE_COUNT_MISMATCH'",
                                       "return query select cardinality(v_ids), v_changed, v_unchanged, v_ineligible, v_in_prot, v_in_coll, v_in_bind;"))
        and setb.count("v_unchanged := cardinality(v_ids) - v_changed;") == 3
        and "count(*) filter (where q.prot)" in make_branch and "into v_in_prot" not in make_branch.split("with q as (", 1)[0],
        "lote: classificação, gravação e contagem num só comando; motivos por exemplar; invariante das contagens")
    guard = blocks["trade_availability_guard"]
    add("E06", "for update" in guard and "'TRADE_NOT_ELIGIBLE'" in guard and "'TRADE_PROTECTED'" in guard
        and "old.state = 'NOT_NEGOTIABLE' and new.state = 'AVAILABLE'" in guard
        and "before insert or update on public.trade_availability" in mig, "gatilho de integridade com trava e recusas")
    add("E07", "constraint chk_trade_availability_state check (state in ('AVAILABLE', 'NOT_NEGOTIABLE'))" in mig
        and "constraint pk_trade_availability primary key (physical_card_id)" in mig,
        "uma linha por exemplar: disponibilidade e proteção exclusivas")

    rev = blocks["trade_availability_revoke_on_organize"]
    trig_ok = all(re.search(rf"create trigger {n}\s+after {ev} on public\.{tab}\s+referencing new table as new_rows\s+"
                            rf"for each statement execute function public\.trade_availability_revoke_on_organize\('{why}'\);", mig)
                  for n, (ev, tab, why) in P7_TRIGGERS.items())
    add("P01", trig_ok, "P7: INSERT e UPDATE em alocação e bolso, por instrução, qualquer escritor")
    add("P02", "where t.state = 'AVAILABLE'" in rev and "insert into public.trade_availability " not in rev
        and "insert into public.trade_availability_revocation" in rev,
        "P7 retira só AVAILABLE, nunca grava disponibilidade, registra aviso")
    add("P03", not re.search(r"after delete on public\.(collection_allocation|collection_layout_slot_assignment)", mig)
        and mig.count("insert into public.trade_availability (") == 1,
        "sem restauração: nenhum gatilho de desvinculação; só a RPC disponibiliza")
    add("P04", all(f"constraint fk_{t}_card foreign key (physical_card_id)\n    references public.physical_card (id) on update restrict on delete cascade" in mig
                   for t in TABLES), "sair do acervo apaga classificação e aviso")
    add("P05", not re.search(r"on public\.physical_card\b", mig) and "network_participation" not in mig
        and "network_discovery_open() " not in mig.replace("public.network_discovery_open()", ""),
        "nenhum gatilho em physical_card; Rede não é tocada nem aberta")

    cand = blocks["trade_candidates"]
    add("K01", "window w as (partition by f.card_variant_id, f.language_id)" in cand
        and "row_number() over (partition by f.card_variant_id, f.language_id, f.is_free" in cand and "p_strategy = 'ALL_FREE'" in cand
        and "p_strategy = 'KEEP_ONE' and (g.n_preserved > 0 or g.free_rank > 1)" in cand and "where g.is_free" in cand
        and "order by f.condition_order, f.created_at, f.physical_card_id" in cand,
        "estratégias: grupo variante + idioma; só livres; KEEP_ONE mantém o de melhor condição")
    add("K02", all("where i.owner_user_id = v_uid" in blocks[n] for n in TITULAR if n != "get_my_trade_overview")
        and "where i.owner_user_id = v_uid" in blocks["get_my_trade_overview"],
        "toda leitura/escrita parte do inventário de auth.uid()")
    return out


def package_checks() -> list[tuple[str, bool, str]]:
    out: list[tuple[str, bool, str]] = []
    expected_post = build_ci02a.build_post(MIG)
    out.append(("M01", expected_post == POST, "POST gerado confere com os corpos da 5419 (md5 de cada função)"))
    sha = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in HERE.glob("*.sql")}
    lines = [ln for ln in MANIFEST.splitlines() if ln and not ln.startswith("#")]
    ok = len(lines) == 3 and all(ln.split("|")[2] == sha[ln.split("|")[1].split("\\")[-1]] for ln in lines) \
        and [ln.split("|")[3] for ln in lines] == ["gate", "write", "gate"]
    out.append(("M02", ok, "manifesto: PRE gate → 5419 write → POST gate, sha256 conferem"))
    out.append(("M03", "\r" not in MIG and "\r" not in POST and "\r" not in PRE, "LF em todos os arquivos executáveis"))
    pre_keys = set(re.findall(r"'([a-z_]+_md5)'", PRE))
    post_keys = set(re.findall(r"'([a-z_]+_md5)'", POST))
    out.append(("M04", pre_keys == post_keys == {"gatilhos_organizacao_md5", "gatilhos_exemplar_md5"}
                and re.search(r"'gatilhos_organizacao_md5'.*?\) as ci02a_pre", PRE, re.S) is not None,
                "PRE e POST com as mesmas chaves *_md5 (gatilhos preexistentes intocados)"))
    rb = strip_comments(RB)
    dropped = set(re.findall(r"drop function public\.([a-z_]+)\(", rb)) | set(re.findall(r"drop table public\.([a-z_]+);", rb)) \
        | set(re.findall(r"drop trigger ([a-z_]+) on", rb))
    out.append(("M05", dropped == set(TITULAR + INTERNAL + TABLES + list(P7_TRIGGERS)) and "DESCARTAR_CLASSIFICACOES" in rb,
                "ROLLBACK remove exatamente o que a 5419 cria; recusa descartar classificações sem confirmação"))
    p7_ok = all(
        re.search(rf"t\.tgname = '{n}' and t\.tgrelid = 'public\.{tab}'::regclass and t\.tgfoid = "
                  rf"to_regprocedure\('public\.trade_availability_revoke_on_organize\(\)'\) and t\.tgtype = {4 if ev == 'insert' else 16}"
                  rf" and t\.tgenabled = 'O' and t\.tgnargs = 1 and t\.tgargs = convert_to\('{why}', 'UTF8'\)", POST)
        and "t.tgnewtable is not null" in POST
        for n, (ev, tab, why) in P7_TRIGGERS.items())
    out.append(("M07", p7_ok and "t.tgtype = 23" in POST,
                "POST confere tabela, eventos (tgtype exato), função, motivo (tgargs), tabela de transição e estado dos 5 gatilhos"))
    ids = re.findall(r"'id','([^']+)'", HARNESS)
    normal = [i for i in ids if i not in ("F.1", "X.1")]
    exp = re.search(r"v_expected integer := (\d+);", HARNESS)
    out.append(("M06", len(ids) == len(set(ids)) and exp is not None and int(exp.group(1)) == len(normal)
                and f"GATE esperado: {len(normal)}/{len(normal)} PASS" in HARNESS
                and "raise exception 'MS905'" in HARNESS and "b_counts = e_counts" in HARNESS
                and "r.requested_count <> r.changed_count + r.unchanged_count + r.ineligible_count" in HARNESS
                and "'terms_version', v_terms, 'privacy_version', v_privacy" in HARNESS
                and "d.status = 'PUBLISHED'" in HARNESS and "update public.platform_legal" not in HARNESS,
                f"harness 5905: {len(normal)} verificações únicas, desfeito no próprio bloco, resíduo zero"))
    return out


MUTATIONS: list[tuple[str, str, str]] = [
    ("P7 retira também protegidos", "where t.state = 'AVAILABLE'\n       and t.physical_card_id in", "where true\n       and t.physical_card_id in"),
    ("sem gatilho de bolso por UPDATE", "create trigger trg_trade_revoke_on_slot_update", "create trigger trg_trade_revoke_on_slot_upd"),
    ("restauração ao desvincular", "-- ---------------------------------------------------------------- leituras internas",
     "create trigger trg_x after delete on public.collection_allocation for each row execute function public.f();\n-- ---------------------------------------------------------------- leituras internas"),
    ("disponibilizar sem exigir adulto", "    perform public.platform_require_adult(v_uid);\n", ""),
    ("elegibilidade ignora coleção", "where not q.prot and not q.coll and not q.bind and not q.avail",
     "where not q.prot and not q.bind and not q.avail"),
    ("proteção removida ao disponibilizar", "where not q.prot and not q.coll and not q.bind and not q.avail",
     "where not q.coll and not q.bind and not q.avail"),
    ("RLS desligada", "alter table public.trade_availability enable row level security;", ""),
    ("política aberta", "alter table public.trade_availability_revocation enable row level security;",
     "alter table public.trade_availability_revocation enable row level security;\ncreate policy p on public.trade_availability for select using (true);"),
    ("leitura direta liberada", "revoke all on table public.trade_availability from authenticated;", "grant select on table public.trade_availability to authenticated;"),
    ("lote sem limite", "if cardinality(p_physical_card_ids) > 500 then\n    raise exception 'BATCH_TOO_LARGE' using errcode = '22023';\n  end if;\n  if p_action",
     "if p_action"),
    ("sem trava de titularidade", "             for update) as locked;", ") as locked;"),
    ("guarda aceita protegido → disponível", "old.state = 'NOT_NEGOTIABLE' and new.state = 'AVAILABLE'", "false"),
    ("órfão ao sair do acervo", "references public.physical_card (id) on update restrict on delete cascade,\n  constraint fk_trade_availability_inventory",
     "references public.physical_card (id) on update restrict on delete restrict,\n  constraint fk_trade_availability_inventory"),
    ("função do titular invoker", "create function public.get_my_trade_states(p_physical_card_ids uuid[])\nreturns table (\n  physical_card_id uuid,\n  state            text,\n  blocked_by       text\n)\nlanguage plpgsql\nsecurity definer",
     "create function public.get_my_trade_states(p_physical_card_ids uuid[])\nreturns table (\n  physical_card_id uuid,\n  state            text,\n  blocked_by       text\n)\nlanguage plpgsql"),
    ("KEEP_ONE vira ALL_FREE", "(g.n_preserved > 0 or g.free_rank > 1)", "(true)"),
    ("candidato fora do grupo canônico", "partition by f.card_variant_id, f.language_id)", "partition by f.card_variant_id)"),
    ("gatilho no exemplar", "-- ---------------------------------------------------------------- leituras internas",
     "create trigger trg_trade_pc after update on public.physical_card for each row execute function public.f();\n-- ---------------------------------------------------------------- leituras internas"),
    ("motivo de inelegível perdido", "(count(*) filter (where not q.prot and not q.coll and q.bind))::integer", "0"),
    ("total de inelegíveis presumido", "v_ineligible := v_in_prot + v_in_coll + v_in_bind;", "v_ineligible := 0;"),
    ("sem invariante das contagens", "raise exception 'TRADE_COUNT_MISMATCH'", "raise notice 'TRADE_COUNT_MISMATCH'"),
    ("inalterado derivado por subtração", "return query select cardinality(v_ids), v_changed, v_unchanged,",
     "return query select cardinality(v_ids), v_changed, cardinality(v_ids) - v_changed - v_ineligible,"),
    ("gravação fora da leitura única", "       where not q.prot and not q.coll and not q.bind and not q.avail",
     "       where not exists (select 1 from public.collection_allocation a where a.physical_card_id = q.id)"),
    ("interna exposta", "revoke all on function public.trade_candidates(uuid, text) from public, anon, authenticated;",
     "grant execute on function public.trade_candidates(uuid, text) to authenticated;"),
]


def main() -> int:
    results = checks(MIG) + package_checks()
    fails = 0
    for cid, ok, detail in results:
        print(f"{'PASS' if ok else 'FAIL'} {cid} {detail}")
        fails += 0 if ok else 1
    undetected = 0
    for name, old, new in MUTATIONS:
        if old not in MIG:
            print(f"MUTAÇÃO INVÁLIDA (trecho não encontrado): {name}")
            undetected += 1
            continue
        failed = [cid for cid, ok, _ in checks(MIG.replace(old, new, 1)) if not ok]
        print(f"{'DETECTADA' if failed else 'NÃO DETECTADA'} mutação '{name}' → {','.join(failed) or '-'}")
        undetected += 0 if failed else 1
    print(f"\nverificações: {len(results) - fails}/{len(results)} PASS; mutações detectadas: {len(MUTATIONS) - undetected}/{len(MUTATIONS)}")
    return 0 if fails == 0 and undetected == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
