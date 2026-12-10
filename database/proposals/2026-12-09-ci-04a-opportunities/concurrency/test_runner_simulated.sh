#!/usr/bin/env bash
# CI-04a OPS-02 — testes CONTROLADOS do run_concurrency_lab.sh SEM PostgreSQL.
#
# Um psql FALSO (gerado num diretório temporário e posto à frente no PATH) responde a cada sessão pelo nome gravado
# na primeira linha do arquivo (-- @q <nome>), segundo regras "regex<TAB>rc<TAB>atraso_s<TAB>saída". Isso valida só
# a LÓGICA do roteiro (códigos de saída, classes de falha, completude, evidências, encerramento de processos).
# NÃO prova nada sobre a 5422 nem sobre concorrência real: o caso "PASS" aqui é PASS da simulação, não PASS dinâmico.
#
# Uso: bash test_runner_simulated.sh   → imprime um resultado por caso e "SIMULACAO PASS" ou "SIMULACAO FAIL".
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
RUNNER="$HERE/run_concurrency_lab.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/bin"

cat > "$WORK/bin/psql" <<'FAKE'
#!/usr/bin/env bash
# psql falso: só aceita a forma usada pelo roteiro (conninfo, -X -q -t -A -v ON_ERROR_STOP=1 -f arquivo).
conn="$1"; shift; file=""
while (($#)); do [[ $1 == -f ]] && { file="$2"; shift; }; shift; done
printf '%s\n' "$conn" >> "$FAKE_LOG"
[[ $conn == *"dbname=mmkyu_lab_ci04a "* ]] || { echo "fake: dbname fora do laboratório" >&2; exit 2; }
name=$(sed -n '1s/^-- @q //p' "$file")
grep -q 'LAB_GUARD' "$file" || { echo "fake: arquivo sem guarda" >&2; exit 3; }
for need in "pg_control_system()" "'${LAB_EXPECT_SYSTEM_IDENTIFIER:-x}'" "'${LAB_EXPECT_POSTMASTER_START:-x}'" "'${LAB_EXPECT_DB_MARKER:-x}'"; do
  grep -qF -- "$need" "$file" || { echo "fake: guarda sem $need" >&2; exit 3; }
done
[[ -n ${FAKE_OTHER_INSTANCE:-} ]] && { echo "ERROR:  LAB_GUARD: banco mmkyu_lab_ci04a ou instância fora do laboratório desta execução" >&2; exit 3; }
while IFS=$'\t' read -r re rc delay out; do
  [[ -z $re || $re == \#* ]] && continue
  if [[ $name =~ $re ]]; then
    [[ $delay != 0 ]] && sleep "$delay"
    if [[ $rc == 0 ]]; then [[ $out == "-" ]] || printf '%b\n' "$out"
    elif [[ $out == "-" ]]; then echo "ERROR:  simulated (rc $rc)" >&2
    else printf 'ERROR:  %b\n' "$out" >&2; fi
    exit "$rc"
  fi
done < "$FAKE_RULES"
echo "fake: sem regra para '$name'" >&2
exit 3
FAKE
chmod +x "$WORK/bin/psql"

IDENT_ENV="LAB_EXPECT_SYSTEM_IDENTIFIER=7412345678901234567 LAB_EXPECT_POSTMASTER_START=1796864527.083175 LAB_EXPECT_DB_MARKER=ci04a-lab-run:0123456789abcdef0123456789abcdef"
U1=11111111-1111-1111-1111-111111111111; U2=22222222-2222-2222-2222-222222222222
U3=33333333-3333-3333-3333-333333333333; U4=44444444-4444-4444-4444-444444444444
U5=55555555-5555-5555-5555-555555555555
OKs() { local i o=""; for i in $(seq 1 "$1"); do o+="OK\\n"; done; printf '%s' "$o"; }
REP() { local i o=""; for i in $(seq 1 "$2"); do o+="$1\\n"; done; printf '%s' "$o"; }
BASE_RULES=$(cat <<EOF
_db\$	0	0	mmkyu_lab_ci04a
_version\$	0	0	170006
_users_vazio\$	0	0	1
_ativos[01]\$	0	0	0
_p5422\$	0	0	1
_fixture_C1\$	0	0	-
_id_viewer\$	0	0	$U1
_id_entry\$	0	0	$U2
_id_variant\$	0	0	$U3
_owners\$	0	0	40
_reset\$	0	0	-
^ctl[0-9]+_S0_poll_A\$	0	0	1
^ctl[0-9]+_S0_poll_B\$	0	0	1
^S0_A\$	0	3	OK\n
^S0_B\$	0	3.6	OK
_s0_n\$	0	0	2
^S1_a\$	0	0	$(OKs 5)$(REP RATE_LIMITED 3)
^S1_b\$	0	0	$(OKs 5)$(REP RATE_LIMITED 3)
_s1_n\$	0	0	10
_s2_carga\$	0	0	-
^S2_a\$	0	0	$(OKs 3)$(REP DAILY_LIMIT 2)
^S2_b\$	0	0	$(OKs 2)$(REP DAILY_LIMIT 3)
_s2_n\$	0	0	100
_s3_carga\$	0	0	-
^S3_[ab]\$	0	0	OK
_s3_n\$	0	0	25
_s4_core\$	0	0	OK
_s4_n[01]\$	0	0	1
_s4_refs\$	0	0	$U4\n$U5
^S4_[ab]\$	0	0	OK
_s4_h\$	0	0	2
_s4_r\$	0	0	7
^cleanup[0-9]+_(reset|C9)\$	0	0	-
^cleanup[0-9]+_verify\$	0	0	1
EOF
)

PASSES=0; FAILS=0
run_case() {  # $1 id, $2 código esperado, $3 trecho esperado no veredito, $4 regras extras (prioritárias), env extra em $5
  local id="$1" want="$2" frag="$3" extra="$4" envs="${5:-}" d rc verdict leftovers
  d="$WORK/$id"; mkdir -p "$d"
  printf '%s\n%s\n' "$extra" "$BASE_RULES" > "$d/rules.tsv"
  : > "$d/conn.log"
  ( cd "$d" && env -u LAB_DSN -u PGPASSWORD PATH="$WORK/bin:$PATH" FAKE_RULES="$d/rules.tsv" FAKE_LOG="$d/conn.log" \
      LAB_EVIDENCE_DIR="$d/ev" LAB_SESSION_TIMEOUT="${TO:-20}" ${NOIDENT:-$IDENT_ENV} $envs bash "$RUNNER" > "$d/stdout" 2> "$d/stderr" )
  rc=$?
  # recusa antes de criar a pasta de evidências (ex.: LAB_DSN) só tem a mensagem no stderr
  verdict=$(cat "$d/ev/verdict.tsv" 2> /dev/null || tail -1 "$d/stderr")
  leftovers=$(pgrep -f "$WORK/bin/psql" | wc -l | tr -d ' ')
  local ok=1 why=""
  [[ $rc == "$want" ]] || { ok=0; why+=" rc=$rc"; }
  [[ $verdict == *"$frag"* ]] || { ok=0; why+=" veredito='$verdict'"; }
  [[ $leftovers == 0 ]] || { ok=0; why+=" processos_restantes=$leftovers"; }
  if [[ -f $d/ev/SHA256SUMS ]]; then (cd "$d/ev" && sha256sum -c --quiet SHA256SUMS) || { ok=0; why+=" SHA256SUMS"; }; fi
  if grep -qv 'dbname=mmkyu_lab_ci04a ' "$d/conn.log"; then ok=0; why+=" conexão_fora_do_lab"; fi
  if ((ok)); then PASSES=$((PASSES + 1)); echo "  PASS $id (rc $rc: ${verdict//$'\t'/ · })"
  else FAILS=$((FAILS + 1)); echo "  FAIL $id:$why"; sed 's/^/      /' "$d/stderr" | tail -5; fi
}

echo "Simulação do run_concurrency_lab.sh (psql falso; NÃO é execução PostgreSQL)"
run_case T01_caminho_feliz              0 "29/29"               ""
run_case T02_conexao_falha_S1b          3 "S1_b: CONNECTION"    "^S1_b\$	2	0	-"
run_case T03_erro_sql_S2a               3 "S2_a: SQL_ERROR"     "^S2_a\$	3	0	-"
TO=5 run_case T04_timeout_S3b           3 "S3_b: TIMEOUT"       "^S3_b\$	0	30	OK"
run_case T05_divergencia_S1             1 "divergente"          "_s1_n\$	0	0	11"
run_case T06_guarda_isolamento          2 "guarda de isolamento" "_db\$	3	0	LAB_GUARD: banco postgres"
run_case T07_banco_errado               2 "não é mmkyu_lab_ci04a" "_db\$	0	0	postgres"
run_case T08_host_nao_local             2 "não é loopback"      "" "LAB_HOST=10.0.0.5"
run_case T08b_localhost_ambiguo         2 "localhost é ambíguo" "" "LAB_HOST=localhost"
NOIDENT="LAB_X=1" run_case T08c_sem_identidade_da_instancia 2 "LAB_EXPECT_SYSTEM_IDENTIFIER ausente" ""
run_case T08d_marcador_invalido         2 "LAB_EXPECT_DB_MARKER ausente ou inválido" "" "LAB_EXPECT_DB_MARKER=ci04a-lab-run:xyz"
run_case T09_dsn_livre_recusado         2 "LAB_DSN não é aceito" "" "LAB_DSN=postgresql://x@h/postgres"
run_case T10_resposta_incompleta        1 "divergente"          "^S1_a\$	0	0	$(OKs 5)$(REP RATE_LIMITED 2)"
run_case T11_status_ambiguo             1 "divergente"          "^S1_a\$	0	0	$(OKs 5)$(REP RATE_LIMITED 2)WEIRD"
run_case T12_B_nao_bloqueada            1 "divergente"          "^ctl[0-9]+_S0_poll_B\$	0	0	0"
run_case T13_A_sem_trava                3 "nunca foi observada" "^ctl[0-9]+_S0_poll_A\$	0	0	0"
run_case T14_sessao_ativa_no_servidor   3 "ainda ativas no servidor" "_ativos1\$	0	0	1"
run_case T15_auth_users_nao_vazio       2 "auth.users não está vazio" "_users_vazio\$	0	0	0"
run_case T16_limpeza_falha              3 "limpeza não confirmada" "^cleanup[0-9]+_C9\$	3	0	-"
run_case T17_nao_pg17                   2 "não é PostgreSQL 17" "_version\$	0	0	160004"
run_case T18_psql_fatal                 3 "PSQL_FATAL"          "_s3_carga\$	1	0	-"
run_case T19_fixture_incompleto         3 "fixture incompleto"  "_owners\$	0	0	39"
run_case T20_senha_no_ambiente          2 "PGPASSWORD"          "" "PGPASSWORD=x"
run_case T21b_outra_instancia_local     2 "guarda de isolamento" "" "FAKE_OTHER_INSTANCE=1"
run_case T21_cenario_B_sem_espera_real  1 "divergente"          "^S0_B\$	0	0.2	OK"

# T22: interrupção no meio do S0 — processos paralelos encerrados, limpeza tentada, STOP (nunca PASS).
d="$WORK/T22"; mkdir -p "$d"; printf '%s\n' "$BASE_RULES" > "$d/rules.tsv"; : > "$d/conn.log"
( cd "$d" && exec env -u LAB_DSN -u PGPASSWORD PATH="$WORK/bin:$PATH" FAKE_RULES="$d/rules.tsv" FAKE_LOG="$d/conn.log" \
    LAB_EVIDENCE_DIR="$d/ev" $IDENT_ENV bash "$RUNNER" > "$d/stdout" 2> "$d/stderr" ) &
RP=$!
for _ in $(seq 1 50); do [[ -f $d/ev/sessions/S0_B.sql ]] && break; sleep 0.1; done
kill -TERM "$RP"; wait "$RP"; rc=$?
sleep 0.5
left=$(pgrep -f "$WORK/bin/psql" | wc -l | tr -d ' ')
v=$(cat "$d/ev/verdict.tsv" 2> /dev/null)
if [[ $rc == 3 && $v == *"interrompido"* && $left == 0 ]] && ls "$d/ev/sessions/" | grep -q '^cleanup1_C9.meta$'; then
  PASSES=$((PASSES + 1)); echo "  PASS T22_interrupcao (rc 3, sessões paralelas encerradas, limpeza executada)"
else
  FAILS=$((FAILS + 1)); echo "  FAIL T22_interrupcao: rc=$rc veredito='$v' processos=$left"
fi

echo "casos: $((PASSES + FAILS)) · PASS $PASSES · FAIL $FAILS"
if ((FAILS)); then echo "SIMULACAO FAIL"; exit 1; fi
echo "SIMULACAO PASS (lógica do roteiro; não é prova PostgreSQL)"
