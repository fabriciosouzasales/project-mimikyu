#!/usr/bin/env bash
# CI-04a LAB-03/04/05 — testes CONTROLADOS do condutor run_lab.sh SEM PostgreSQL.
#
# Um psql FALSO (Python, posto à frente no PATH) simula UMA instância PostgreSQL: identidade (system_identifier e
# início do postmaster), o banco mmkyu_lab_ci04a com OID e comentário (marcador), e avalia as guardas de instância e de
# propriedade que o condutor envia em cada sessão. Gates saem com JSON válido gerado pelo esquema do próprio
# lab_gate_check.py; a sentinela do harness é emitida. Falhas são injetadas por FAKE_FAULT="<chave>:<modo>".
# O roteiro de concorrência é substituído, numa CÓPIA do pacote, por um retorno fixo (FAKE_CONC_RC).
# Valida só a LÓGICA do condutor (parada, propriedade, identidade, limpeza, evidências). Não é PostgreSQL.
#
# Uso: bash test_run_lab_simulated.sh   → "SIMULACAO PASS" ou "SIMULACAO FAIL".
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC_PKG="$(cd "$HERE/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/bin"
SYSID=7412345678901234567
START=1796864527.083175

# --- cópia do pacote com o roteiro de concorrência simulado -----------------------------------------------------
PKG="$WORK/pkg"
mkdir -p "$PKG"
(cd "$SRC_PKG" && find . -type f -not -path '*/__pycache__/*' -print0 | xargs -0 -I{} cp --parents {} "$PKG/")
RUNNER="$PKG/concurrency/run_concurrency_lab.sh"
{ head -1 "$RUNNER"
  echo 'if [[ -n ${FAKE_CONC_RC:-} ]]; then mkdir -p "$LAB_EVIDENCE_DIR"; echo "simulado $FAKE_CONC_RC" > "$LAB_EVIDENCE_DIR/verdict.tsv"; exit "$FAKE_CONC_RC"; fi'
  tail -n +2 "$RUNNER"; } > "$RUNNER.new" && mv "$RUNNER.new" "$RUNNER"
(cd "$PKG" && find . -type f ! -name PACKAGE_SHA256SUMS.txt -not -path '*/__pycache__/*' | sed 's#^\./##' | LC_ALL=C sort \
  | xargs sha256sum > PACKAGE_SHA256SUMS.txt)
SUMS_SHA=$(sha256sum "$PKG/PACKAGE_SHA256SUMS.txt" | cut -d' ' -f1)

# --- psql falso (uma instância simulada) ------------------------------------------------------------------------
cat > "$WORK/bin/psql" <<'FAKE'
#!/usr/bin/env python3
import json, os, re, sys, time
sys.dont_write_bytecode = True  # não deixa __pycache__ no pacote ao importar o verificador
st = os.environ["FAKE_STATE"]
args = sys.argv[1:]
conn, rest, acts, i = args[0], args[1:], [], 0
while i < len(rest):
    if rest[i] in ("-c", "-f"):
        acts.append((rest[i], rest[i + 1])); i += 2
    elif rest[i] == "-v":
        i += 2
    else:
        i += 1
db = re.search(r"dbname=(\S+)", conn).group(1)
srv = json.load(open(f"{st}/server.json"))
dbf = f"{st}/db.json"
def dbstate():
    return json.load(open(dbf)) if os.path.exists(dbf) else None
def log(line, name="conn.log"):
    with open(f"{st}/{name}", "a") as fh:
        fh.write(line + "\n")
fault = os.environ.get("FAKE_FAULT", "")
fkey, _, fmode = fault.partition(":")
if db == "mmkyu_lab_ci04a" and dbstate() is None:
    print('psql: error: FATAL:  database "mmkyu_lab_ci04a" does not exist', file=sys.stderr); sys.exit(2)
def key_of(kind, text):
    if kind == "-f": return os.path.basename(text)
    if "LAB_INSTANCE" in text: return "guarda"
    if "@@T9" in text: return "harness"
    if "system_identifier::text ||" in text: return "instancia"
    if text.startswith("show server_version_num"): return "versao"
    if text.startswith("create database"): return "create"
    if text.startswith("comment on database"): return "comment"
    if text.startswith("drop database"): return "drop"
    if "shobj_description(d.oid" in text: return "propriedade"
    if "count(*) from pg_catalog.pg_database" in text: return "existe"
    if "current_database()" in text: return "atual"
    return "desconhecido"
def fail(msg, kind):
    print(f"ERROR:  {msg}", file=sys.stderr); sys.exit(1 if kind == "-c" else 3)
def gate(kind):
    sys.path.insert(0, os.path.join(os.environ["FAKE_PKG"], "lab"))
    import lab_gate_check as G
    g = G._valid(kind)
    if hit and fmode == "missingkey": g.pop(sorted(k for k in g if k != "executor")[0])
    if hit and fmode == "md5": g = {k: ("f" * 32 if k == "exemplares_md5" else v) for k, v in g.items()}
    if hit and fmode == "false": g[next(k for k, t in G.SCHEMAS[kind].items() if t == "bool")] = False
    print(json.dumps(g))
if acts:
    log(f"{db}|{key_of(*acts[0])}", "invoc.log")
for kind, text in acts:
    key = key_of(kind, text)
    log(f"{db}|{key}")
    hit = key == fkey
    if hit and fmode.startswith("rc="):
        print("ERROR:  simulado", file=sys.stderr); sys.exit(int(fmode[3:]))
    if hit and fmode.startswith("sleep="): time.sleep(float(fmode[6:]))
    if hit and fmode == "empty": continue
    if hit and fmode == "swap":      # terceiro troca o banco no meio do ensaio
        json.dump({"oid": 99999, "marker": "terceiro"}, open(dbf, "w"))
    if hit and fmode == "restart":   # instância reiniciada/redirecionada no meio do ensaio
        srv["start"] = "1796999999.000001"; json.dump(srv, open(f"{st}/server.json", "w"))
    d = dbstate()
    if key == "guarda":
        sysid = re.search(r"pg_control_system\(\) c\) is distinct from '(\d+)'", text).group(1)
        start = re.search(r"::text is distinct from '([0-9.]+)'", text).group(1)
        wantdb = re.search(r"current_database\(\) <> '([a-z0-9_]+)'", text).group(1)
        m = re.search(r"is distinct from '(ci04a-lab-run:[0-9a-f]+)'", text)
        if sysid != srv["sysid"] or start != srv["start"] or wantdb != db or (m and (d is None or d["marker"] != m.group(1))):
            fail("LAB_INSTANCE: guarda recusou (instância, banco ou marcador)", kind)
    elif key == "instancia":
        print(f'{srv["sysid"]}|{srv["start"]}')
    elif key == "versao":
        print("160004" if hit else "170006")
    elif key == "existe":
        print(1 if d else 0)
    elif key == "create":
        if hit and fmode == "race":  # outro processo cria o homônimo entre a verificação e o CREATE
            json.dump({"oid": 99999, "marker": "terceiro"}, open(dbf, "w"))
        if dbstate():
            fail('database "mmkyu_lab_ci04a" already exists', kind)
        json.dump({"oid": 16384, "marker": ""}, open(dbf, "w"))
    elif key == "comment":
        if hit and fmode == "fail": fail("comentário simulado falhou", kind)
        mk = re.search(r"is '([^']*)'", text).group(1)
        d["marker"] = mk; json.dump(d, open(dbf, "w"))
    elif key == "propriedade":
        if d: print(f'{d["oid"]}|{d["marker"]}')
    elif key == "drop":
        if hit: fail("drop simulado falhou", kind)
        log(f'{d["oid"] if d else "-"}|{d["marker"] if d else "-"}', "drops.log")
        if os.path.exists(dbf): os.remove(dbf)
    elif key == "atual":
        print(db)
    elif key == "L2_reference_check.sql": gate("l2")
    elif key == "CI04A_PRE_readonly.sql": gate("pre")
    elif key == "CI04A_POST_readonly.sql": gate("post")
    elif key == "harness":
        if hit and fmode == "c4mno":
            fail('C4MNO: MS_C4M REPROVADO {"ok": false}', kind)
        if hit and fmode == "commit":
            print("COMMIT"); continue
        print('ERROR:  C4MOK: MS_C4M APROVADO {"ok": true, "txid": 7, "total": 44, "passes": 44, "gate": "PASS", '
              '"failed_count": 0, "failed": [], "failed_truncated": false, "x1": [], "trap_intact": true, '
              '"duration_ms": 900, "server_version_num": 170006}', file=sys.stderr)
        print("LOCATION:  exec_stmt_raise, pl_exec.c:3911", file=sys.stderr); sys.exit(1)
sys.exit(0)
FAKE
chmod +x "$WORK/bin/psql"

make_meta() {  # $1 dir, $2 conteúdo extra no M1
  mkdir -p "$1"
  printf 'CREATE TABLE public.t (id integer);\n%s' "${2:-}" > "$1/live_schema_public.sql"
  for t in on_auth_user_created on_auth_user_created_inventory on_auth_user_created_platform; do
    echo "CREATE TRIGGER $t AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.f();"; done > "$1/auth_users_triggers.sql"
  echo 'pgcrypto|1.3|extensions' > "$1/extensions.txt"; echo 170006 > "$1/server_version_num.txt"
}
db_state() {  # absent | terceiro | unmarked | own
  local f="$1/state/db.json"
  [[ -f $f ]] || { echo absent; return; }
  python3 -c "import json,sys; d=json.load(open(sys.argv[1])); m=d['marker']; print('terceiro' if m=='terceiro' else 'unmarked' if m=='' else 'own' if m.startswith('ci04a-lab-run:') else 'outro')" "$f"
}

PASSES=0; FAILS=0
run_case() {  # $1 id, $2 rc, $3 trecho do veredito, $4 último passo L0–L7, $5 estado final do banco, $6 env extra
  local id="$1" want="$2" vstep="$3" last="$4" wantdb="$5" envs="${6:-}" d rc v ok=1 why="" lastrun got
  d="$WORK/$id"; mkdir -p "$d/state"
  printf '{"sysid": "%s", "start": "%s"}\n' "${SRV_SYSID:-$SYSID}" "$START" > "$d/state/server.json"
  make_meta "$d/in" "${META_EXTRA:-}"
  [[ -n ${PREEXIST:-} ]] && printf '{"oid": 99999, "marker": "terceiro"}\n' > "$d/state/db.json"
  ( cd "$d" && env -u PGPASSWORD PATH="$WORK/bin:$PATH" FAKE_STATE="$d/state" FAKE_PKG="$PKG" FAKE_FAULT="${FAULT:-}" \
      FAKE_CONC_RC="${CONC:-0}" LAB_EVIDENCE_DIR="$d/ev" LAB_PKG="$PKG" LAB_METADATA_DIR="$d/in" \
      LAB_EXPECT_SUMS_SHA256="${EXPECT:-$SUMS_SHA}" LAB_STEP_TIMEOUT="${TO:-60}" \
      ${NOIDENT:-LAB_EXPECT_SYSTEM_IDENTIFIER=$SYSID LAB_EXPECT_POSTMASTER_START=$START} $envs \
      bash "$PKG/lab/run_lab.sh" > "$d/stdout" 2> "$d/stderr" )
  rc=$?
  v=$(cat "$d/ev/verdict.tsv" 2> /dev/null || tail -1 "$d/stderr")
  lastrun=$(awk -F'\t' 'NR > 1 && $1 !~ /^L8_/ {x = $1} END {print x}' "$d/ev/steps.tsv" 2> /dev/null)
  got=$(db_state "$d")
  [[ $rc == "$want" ]] || { ok=0; why+=" rc=$rc"; }
  [[ $v == *"$vstep"* ]] || { ok=0; why+=" veredito='$v'"; }
  [[ $lastrun == "$last" ]] || { ok=0; why+=" último_passo=$lastrun (esperado $last)"; }
  [[ $got == "$wantdb" ]] || { ok=0; why+=" banco_final=$got (esperado $wantdb)"; }
  # LAB-04: nenhum DROP jamais atinge banco sem o marcador desta execução
  if [[ -f $d/state/drops.log ]] && grep -vq '|ci04a-lab-run:' "$d/state/drops.log"; then ok=0; why+=" DROP_DE_BANCO_ALHEIO"; fi
  if [[ -d $d/ev ]]; then
    for f in live_schema_public.sql auth_users_triggers.sql extensions.txt server_version_num.txt; do
      [[ -e $d/in/$f ]] && { ok=0; why+=" metadado_não_apagado:$f"; }
    done
    grep -rqs "CREATE TABLE public.t" "$d/ev" && { ok=0; why+=" metadado_copiado_para_evidencias"; }
    (cd "$d/ev" && sha256sum -c --quiet SHA256SUMS) || { ok=0; why+=" SHA256SUMS"; }
  fi
  if [[ -f $d/state/conn.log ]] && grep -vE '^(mmkyu_lab_ci04a|postgres)\|' "$d/state/conn.log" | grep -q .; then
    ok=0; why+=" conexão_a_banco_não_permitido"; fi
  # LAB-05: toda sessão começa pela guarda de instância, exceto a própria identificação (L0_instancia/L8_instancia)
  if [[ -f $d/state/invoc.log ]] && grep -vE '\|(guarda|instancia)$' "$d/state/invoc.log" | grep -q .; then
    ok=0; why+=" sessão_sem_guarda"; fi
  if ((ok)); then PASSES=$((PASSES + 1)); echo "  PASS $id (rc $rc · banco $got · ${v//$'\t'/ · })"
  else FAILS=$((FAILS + 1)); echo "  FAIL $id:$why"; tail -3 "$d/stderr" | sed 's/^/      /'; fi
}

echo "Simulação do run_lab.sh (psql falso; NÃO é execução PostgreSQL)"
run_case D01_caminho_feliz 0 "removido e ausência confirmada" L7_gate_inicio absent
EXPECT=$(printf '0%.0s' {1..64}) run_case D02_inventario_divergente 3 L0_sums_hash L0_sums_hash absent
FAULT="versao:x" run_case D03_servidor_nao_17 3 L0_versao L0_versao absent
META_EXTRA=$'COPY public.t (id) FROM stdin;\n' run_case D04_metadado_com_dados 3 L1_varredura L1_varredura absent
META_EXTRA=$'COMMENT ON TABLE public.t IS \'x@example.com\';\n' run_case D05_metadado_revisao_pendente 3 L1_varredura L1_varredura absent
PREEXIST=1 run_case D06_banco_preexistente 2 "PRESERVADO" L2_banco_ausente terceiro
FAULT="live_schema_public.sql:rc=3" run_case D07_erro_carga_esquema 3 "removido e ausência confirmada" L2_esquema absent
FAULT="L2_reference_check.sql:missingkey" run_case D08_gate_L2_sem_chave 3 L2_gate L2_gate absent
FAULT="L2_reference_check.sql:empty" run_case D09_gate_L2_vazio 3 L2_gate L2_gate absent
FAULT="5422_create_wishlist_opportunity_foundation.sql:rc=3" run_case D10_erro_5422 3 L3_5422 L3_5422 absent
FAULT="CI04A_PRE_readonly.sql:md5" run_case D11_md5_divergente 3 L3_gate L3_gate absent
FAULT="harness:c4mno" run_case D12_harness_reprovado 3 L4_gate L4_gate absent
FAULT="harness:commit" run_case D13_harness_sem_sentinela 3 L4_harness L4_harness absent
FAULT="CI04A_PRE_readonly.sql:false" run_case D14_gate_pre_falso 3 L3_gate L3_gate absent
CONC=1 run_case D15_concorrencia_falha 3 L6_concorrencia L6_concorrencia absent
FAULT="ROLLBACK_5422.sql:rc=3" run_case D16_erro_rollback 3 L7_rollback L7_rollback absent
FAULT="drop:x" run_case D17_drop_falha 3 "drop falhou" L7_gate_inicio own
run_case D18_host_remoto 2 "não é loopback" "" absent "LAB_HOST=10.1.2.3"
run_case D18b_localhost_ambiguo 2 "localhost é ambíguo" "" absent "LAB_HOST=localhost"
TO=30 FAULT="5422_create_wishlist_opportunity_foundation.sql:sleep=40" run_case D19_timeout 3 "TIMEOUT" L3_5422 absent
run_case D20_senha_no_ambiente 2 "PGPASSWORD" "" absent "PGPASSWORD=x"
CONC=2 run_case D21_concorrencia_recusada 3 L6_concorrencia L6_concorrencia absent
# --- LAB-04: propriedade do banco
FAULT="create:rc=1" run_case D23_create_falha 3 L2_createdb L2_createdb absent
FAULT="create:race" run_case D24_criacao_concorrente_homonimo 3 "PRESERVADO" L2_createdb terceiro
FAULT="comment:fail" run_case D25_create_sem_marcador 3 "PRESERVADO" L2_createdb unmarked
FAULT="CI04A_POST_readonly.sql:swap" run_case D26_banco_trocado_por_terceiro 3 "PRESERVADO" L4_gate terceiro
# --- LAB-05: identidade da instância
PREEXIST=1 SRV_SYSID=7499999999999999999 run_case D27_outra_instancia_local 2 "instância PostgreSQL desconhecida" L0_instancia terceiro
FAULT="instancia:rc=2" run_case D28_falha_identificacao 3 "falha na identificação" L0_instancia absent
FAULT="instancia:empty" run_case D29_identificacao_ambigua 3 "ambígua ou incompleta" L0_instancia absent
FAULT="CI04A_PRE_readonly.sql:restart" run_case D30_instancia_trocada_no_meio 3 "instância não confirmada no L8" L3_5422 own
NOIDENT="LAB_X=1" run_case D31_sem_identidade_esperada 2 "defina LAB_EXPECT_SYSTEM_IDENTIFIER" "" absent
run_case D32_identidade_malformada 2 "LAB_EXPECT_POSTMASTER_START inválido" "" absent "LAB_EXPECT_POSTMASTER_START=amanha"

# D22: sinal no meio do L3 → STOP, banco desta execução removido, metadado apagado, nenhum passo depois.
d="$WORK/D22"; mkdir -p "$d/state"; make_meta "$d/in"
printf '{"sysid": "%s", "start": "%s"}\n' "$SYSID" "$START" > "$d/state/server.json"
( cd "$d" && exec env -u PGPASSWORD PATH="$WORK/bin:$PATH" FAKE_STATE="$d/state" FAKE_PKG="$PKG" \
    FAKE_FAULT="5422_create_wishlist_opportunity_foundation.sql:sleep=30" FAKE_CONC_RC=0 LAB_EVIDENCE_DIR="$d/ev" \
    LAB_PKG="$PKG" LAB_METADATA_DIR="$d/in" LAB_EXPECT_SUMS_SHA256="$SUMS_SHA" \
    LAB_EXPECT_SYSTEM_IDENTIFIER="$SYSID" LAB_EXPECT_POSTMASTER_START="$START" bash "$PKG/lab/run_lab.sh" \
    > "$d/stdout" 2> "$d/stderr" ) &
RP=$!
for _ in $(seq 1 300); do grep -q '^L3_pre' "$d/ev/steps.tsv" 2> /dev/null && break; sleep 0.1; done
sleep 1; kill -TERM "$RP"; wait "$RP"; rc=$?
v=$(cat "$d/ev/verdict.tsv" 2> /dev/null)
if [[ $rc == 3 && $v == *interrompido* && $(db_state "$d") == absent && ! -e $d/in/live_schema_public.sql ]] \
   && ! grep -q '^L3_post' "$d/ev/steps.tsv"; then
  PASSES=$((PASSES + 1)); echo "  PASS D22_interrupcao (rc 3, banco desta execução removido, metadado apagado, sem passos depois)"
else FAILS=$((FAILS + 1)); echo "  FAIL D22_interrupcao: rc=$rc veredito='$v' banco=$(db_state "$d")"; fi
pkill -f "$WORK/bin/psql" 2> /dev/null || true

echo "casos: $((PASSES + FAILS)) · PASS $PASSES · FAIL $FAILS"
if ((FAILS)); then echo "SIMULACAO FAIL"; exit 1; fi
echo "SIMULACAO PASS (lógica do condutor; não é prova PostgreSQL)"
