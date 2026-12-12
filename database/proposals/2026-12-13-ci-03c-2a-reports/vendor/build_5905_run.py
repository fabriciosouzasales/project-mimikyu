"""CI-02A — gera a moldura de execução do harness 5905 para o executor STD-005 (canal `supabase db query --file`,
Management API: o texto inteiro é UMA transação implícita) e os dois manifestos da validação funcional.

Mesma moldura dos ensaios V1-13 (e1e2, variante MGMTAPI): T2 READ WRITE, T3 limites, T4 trava de COMMIT (FK adiada
violada: qualquer confirmação falha), T5 evidência, T6 precheck, T8 harness, T9 sentinela que SEMPRE aborta com
SQLSTATE C2AOK (aprovado) ou C2ANO (reprovado). Sem BEGIN, COMMIT, ROLLBACK, SET SESSION nem metacomandos.

Executar a partir desta pasta:  python build_5905_run.py
"""

from __future__ import annotations

import hashlib
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
REL = r"database\proposals\2026-12-07-ci-02a-trade-availability"
HARNESS = HERE / "5905_validate_ci02a_trade_availability_HARNESS.sql"
HARNESS_SHA = "1cdc41b952874c5dd8e2ab7d5381b956e6d6d96a9634e563ee6f330b7825b531"  # 5905 v1.2 (congelado)
POST = HERE / "CI02A_POST_readonly.sql"
POST_SHA = "47b6e6784852edc4e3e87431b9ef9feac30dbf46b658f74ac4505c01e4548763"
RUN = HERE / "5905_RUN_ci02a_harness_rollback_MGMTAPI.sql"
MANIFEST = HERE / "CI02A_HARNESS_MANIFEST.txt"
AFTER = HERE / "CI02A_HARNESS_AFTER_MANIFEST.txt"
EXPECTED = 36


def sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


HEADER = f"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5905_RUN_ci02a_harness_rollback_MGMTAPI.sql — validação funcional da 5419 (harness 5905 v1.2)
Status......: GERADO por build_5905_run.py — NÃO EDITAR À MÃO. NÃO EXECUTADO. Execução só com autorização
              expressa e específica, pelo executor STD-005 (CI02A_HARNESS_MANIFEST.txt, passo 2, modo write).
Canal.......: `supabase db query --file` (Management API): o texto inteiro é UMA transação IMPLÍCITA. Sem
              BEGIN/COMMIT/ROLLBACK/SET SESSION. A trava de COMMIT (T4) faz falhar qualquer confirmação; a
              sentinela (T9) SEMPRE aborta com SQLSTATE C2AOK (aprovado) ou C2ANO (reprovado): nada persiste.
              O executor registra "STOP: erro no passo 2" — comportamento PREVISTO (sentinela); o resultado
              está no stderr do passo 2.
Isolamento..: usuários, catálogo, coleção e fichário efêmeros do 5905 (criados e desfeitos dentro do próprio
              harness, resíduo conferido em 99.1); nenhuma conta, exemplar, coleção, fichário ou documento real
              é alterado; documentos gerais publicados só são LIDOS para o aceite canônico dos efêmeros.
Aprovação...: {EXPECTED} verificações PASS + GATE PASS + trava intacta + duração <= 60000 ms.
Fonte.......: 5905 v1.2 sha256 {HARNESS_SHA}
================================================================
*/
"""

FRAME_TOP = """
-- @@T2 esta transação escreve (só objetos efêmeros, desfeitos pela sentinela)
SET TRANSACTION READ WRITE;

-- @@T3 limites
SET LOCAL lock_timeout = '2s';
SET LOCAL statement_timeout = '60s';
SET LOCAL idle_in_transaction_session_timeout = '15s';

-- @@T4 trava de COMMIT
create temp table c2_trap_parent (id integer primary key) on commit drop;
create temp table c2_trap_child (
  parent_id integer not null
    constraint c2_trap_fk references c2_trap_parent (id) deferrable initially deferred
) on commit drop;
insert into c2_trap_child (parent_id) values (1);

-- @@T5 evidência
create temp table c2_evidence (seq integer, check_id text, status text, detail text) on commit drop;
create temp table c2_meta (k text primary key, v jsonb not null) on commit drop;

-- @@T6 precheck
do $t6$
declare
  v_ext  jsonb;
  v_long integer;
begin
  if pg_catalog.current_setting('transaction_read_only') <> 'off' then
    raise exception 'C2 T6: transação não está READ WRITE';
  end if;
  if pg_catalog.current_setting('session_replication_role') <> 'origin' then
    raise exception 'C2 T6: session_replication_role <> origin (gatilhos P7 estariam desligados)';
  end if;
  if pg_catalog.pg_is_in_recovery() then
    raise exception 'C2 T6: servidor em recuperação';
  end if;
  if current_user <> 'postgres' or session_user <> 'postgres' then
    raise exception 'C2 T6: executor deve ser postgres, sem SET ROLE';
  end if;
  if (select count(*) from pg_temp.c2_trap_child) <> 1
     or not exists (select 1 from pg_catalog.pg_constraint k
                    where k.conname = 'c2_trap_fk' and k.contype = 'f' and k.condeferrable and k.condeferred
                      and k.conrelid = 'pg_temp.c2_trap_child'::regclass) then
    raise exception 'C2 T6: trava de COMMIT ausente ou não adiada';
  end if;
  if to_regclass('public.trade_availability') is null
     or to_regprocedure('public.set_my_trade_classification(uuid[], text)') is null then
    raise exception 'C2 T6: 5419 ausente — RECUSAR';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('tabela', n.nspname || '.' || c.relname, 'gatilho', t.tgname)), '[]'::jsonb)
    into v_ext
  from pg_catalog.pg_trigger t
  join pg_catalog.pg_class c on c.oid = t.tgrelid
  join pg_catalog.pg_namespace n on n.oid = c.relnamespace
  join pg_catalog.pg_proc p on p.oid = t.tgfoid
  where not t.tgisinternal
    and n.nspname in ('public', 'auth', 'storage')
    and p.prosrc ~* '(net\\.|http_|pg_net|dblink|pg_notify|notify\\s)';
  if jsonb_array_length(v_ext) > 0 then
    raise exception 'C2 T6: gatilho com possível efeito externo: % — RECUSAR', v_ext;
  end if;
  select count(*) into v_long
  from pg_catalog.pg_locks l
  join pg_catalog.pg_stat_activity a on a.pid = l.pid
  where l.relation in (to_regclass('public.trade_availability'), to_regclass('public.trade_availability_revocation'),
                       to_regclass('public.collection_allocation'), to_regclass('public.collection_layout_slot_assignment'),
                       to_regclass('public.network_participation'))
    and l.pid <> pg_catalog.pg_backend_pid()
    and (a.xact_start is null or a.xact_start < pg_catalog.clock_timestamp() - interval '1 second');
  if v_long > 0 then
    raise exception 'C2 T6: % sessão(ões) com lock antigo nas tabelas do ensaio — RECUSAR', v_long;
  end if;
  insert into pg_temp.c2_meta (k, v) values
    ('t_start', to_jsonb(pg_catalog.clock_timestamp())),
    ('server_version_num', to_jsonb(pg_catalog.current_setting('server_version_num')::int));
end;
$t6$;

-- @@T8 harness 5905 v1.2 (texto integral, byte a byte)
"""

FRAME_BOTTOM = f"""
insert into pg_temp.c2_evidence (seq, check_id, status, detail)
  select seq, check_id, status, detail from pg_temp.wh_5905_validate();

-- @@T9 sentinela: SEMPRE aborta (nada persiste)
do $t9sentinel$
declare
  v_total integer; v_passes integer; v_gate text; v_failed jsonb; v_x1 jsonb; v_trap boolean; v_ms numeric; v_ok boolean;
begin
  select count(*) filter (where check_id <> 'GATE'),
         count(*) filter (where check_id <> 'GATE' and status = 'PASS'),
         max(status) filter (where check_id = 'GATE'),
         coalesce(jsonb_agg(check_id order by seq) filter (where check_id <> 'GATE' and status <> 'PASS'), '[]'::jsonb),
         coalesce(jsonb_agg(translate(left(detail, 80), '"\\', '') order by seq) filter (where check_id in ('F.1', 'X.1')), '[]'::jsonb)
    into v_total, v_passes, v_gate, v_failed, v_x1
  from pg_temp.c2_evidence;
  v_trap := (select count(*) from pg_temp.c2_trap_child) = 1;
  v_ms := round(extract(epoch from (pg_catalog.clock_timestamp()
           - (select (v #>> '{{}}')::timestamptz from pg_temp.c2_meta where k = 't_start'))) * 1000);
  v_ok := coalesce(v_total = {EXPECTED} and v_passes = {EXPECTED} and v_gate = 'PASS' and v_trap and v_ms <= 60000, false);
  raise exception using
    errcode = case when v_ok then 'C2AOK' else 'C2ANO' end,
    message = 'MS_C2A ' || case when v_ok then 'APROVADO ' else 'REPROVADO ' end || jsonb_build_object(
      'ok', v_ok, 'txid', pg_catalog.txid_current_if_assigned(), 'total', v_total, 'passes', v_passes, 'gate', v_gate,
      'failed_count', jsonb_array_length(v_failed),
      'failed', coalesce((select jsonb_agg(e.value order by e.ordinality) from jsonb_array_elements(v_failed) with ordinality e
                           where e.ordinality <= 10), '[]'::jsonb),
      'failed_truncated', jsonb_array_length(v_failed) > 10,
      'x1', coalesce((select jsonb_agg(e.value order by e.ordinality) from jsonb_array_elements(v_x1) with ordinality e
                       where e.ordinality <= 2), '[]'::jsonb),
      'trap_intact', v_trap, 'duration_ms', v_ms,
      'server_version_num', (select v from pg_temp.c2_meta where k = 'server_version_num'))::text;
end;
$t9sentinel$;

-- T10/T11 omitidos: a sentinela aborta a transação implícita; nada é executado depois dela.
"""


def main() -> None:
    if sha256(HARNESS) != HARNESS_SHA:
        raise SystemExit("5905 diferente do congelado (v1.2)")
    if sha256(POST) != POST_SHA:
        raise SystemExit("POST diferente do congelado")
    harness = HARNESS.read_text(encoding="utf-8")
    if "\r" in harness:
        raise SystemExit("5905 com CRLF")
    body = re.sub(r"/\*.*?\*/", "", harness, flags=re.S)
    if re.search(r"(?im)^\s*(begin|commit|rollback|start\s+transaction)\s*;", body):
        raise SystemExit("5905 contém controle de transação")
    run = HEADER + FRAME_TOP + harness + FRAME_BOTTOM
    for forbidden in (r"(?im)^\s*begin\s*;", r"(?im)^\s*commit\s*;", r"(?im)^\s*rollback\s*;", r"(?im)^\s*set\s+session\b", r"(?m)^\\"):
        if re.search(forbidden, re.sub(r"/\*.*?\*/", "", run, flags=re.S)):
            raise SystemExit(f"moldura com instrução proibida: {forbidden}")
    if run.count("raise exception using") != 1 or "C2AOK" not in run or "C2ANO" not in run:
        raise SystemExit("sentinela ausente ou duplicada")
    RUN.write_text(run, encoding="utf-8", newline="\n")
    MANIFEST.write_text("\n".join([
        "# CI-02A / harness 5905 — validação funcional (STD-005 §3, executor v1.4). Passo 2 termina SEMPRE em erro "
        "(sentinela): PASS = SQLSTATE C2AOK. passo|arquivo|sha256|modo",
        f"1|{REL}\\{POST.name}|{sha256(POST)}|gate",
        f"2|{REL}\\{RUN.name}|{sha256(RUN)}|write",
    ]) + "\n", encoding="utf-8", newline="\n")
    AFTER.write_text("\n".join([
        "# CI-02A / harness 5905 — conferência posterior de ausência de resíduo (POST de novo, somente leitura). "
        "passo|arquivo|sha256|modo",
        f"1|{REL}\\{POST.name}|{sha256(POST)}|gate",
    ]) + "\n", encoding="utf-8", newline="\n")
    for p in (RUN, MANIFEST, AFTER):
        print(f"{sha256(p)}  {p.name}")


if __name__ == "__main__":
    main()
