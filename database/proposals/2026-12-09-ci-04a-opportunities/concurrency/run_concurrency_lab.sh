#!/usr/bin/env bash
# CI-04a — prova de concorrência REAL com sessões paralelas (MED-02), endurecida na OPS-02. NÃO EXECUTADO.
#
# Uso (dentro do container do laboratório):
#   LAB_EVIDENCE_DIR=/work/out/ci04a-lab/<carimbo>/L6 [LAB_HOST=127.0.0.1] [LAB_PORT=5432] [LAB_USER=postgres] \
#     bash run_concurrency_lab.sh
#   Senha: só por ~/.pgpass (ou PGPASSFILE). Nunca em argumento nem em variável de ambiente; nunca impressa.
#
# Isolamento: o banco é FIXO (mmkyu_lab_ci04a) e entra explicitamente em toda conexão. Não existe DSN livre
# (LAB_DSN é recusado). Host só loopback ou socket local. Variáveis libpq que poderiam desviar a conexão são
# removidas. Todo arquivo SQL enviado começa com uma guarda que aborta fora do laboratório (LAB_GUARD); C1 e C9
# têm a própria guarda. Exige auth.users vazio antes do fixture (laboratório sintético limpo).
# LAB-05 (identidade): endereço local NÃO prova isolamento. A guarda de TODA sessão também confere a instância
# (system_identifier e início do postmaster, obtidos por docker exec no container do laboratório) e o marcador de
# propriedade do banco criado pela execução (LAB_EXPECT_DB_MARKER). As três variáveis são obrigatórias; "localhost"
# é recusado por ser ambíguo (127.0.0.1 ou ::1).
#
# Cada sessão (controle ou paralela) gera em $LAB_EVIDENCE_DIR/sessions/: <nome>.sql, .out, .err e .meta (rc,
# classe, início e fim em ns). Classes: OK · CONNECTION (psql rc 2) · SQL_ERROR (rc 3) · ISOLATION (LAB_GUARD) ·
# TIMEOUT (rc 124/137) · PSQL_FATAL (rc 1) · UNKNOWN. Qualquer sessão obrigatória fora de OK é STOP.
#
# Códigos de saída: 0 CONCORRENCIA PASS · 1 FAIL (divergência de resultado) · 2 RECUSADO (pré-condição ou
#                   isolamento) · 3 STOP (conexão, erro SQL, timeout, resultado incompleto ou ambíguo, processo
#                   ativo, limpeza não confirmada ou interrupção).
# PASS exige: S0–S4 executados por completo (número exato de verificações por cenário, 29 no total), todas PASS,
# nenhuma sessão fora de OK, nenhum processo local nem sessão ci04a-lab ativa no servidor e limpeza confirmada.
# S0 prova a serialização observando no servidor (pg_locks/pg_stat_activity) a sessão B BLOQUEADA na trava
# consultiva enquanto A a segura — não basta a chamada existir no código.
set -uo pipefail
umask 077

readonly LAB_DB="mmkyu_lab_ci04a"
DIR="$(cd "$(dirname "$0")" && pwd)"; readonly DIR
readonly -a SCENARIOS=(S0 S1 S2 S3 S4)
declare -A EXPECTED_CHECKS=([S0]=6 [S1]=6 [S2]=6 [S3]=4 [S4]=7)
readonly TOTAL_CHECKS=29
SESSION_TIMEOUT="${LAB_SESSION_TIMEOUT:-60}"

FINALIZED=0
FIXTURE=0
VIEWER=""
EV=""
R=""
SEQ=0
CLEAN_N=0
CUR=""
declare -A PIDS=()

say() { printf '%s\n' "$*" >&2; [[ -n $EV && -d $EV ]] && printf '%s\n' "$*" >> "$EV/run.log"; return 0; }

# ---------------------------------------------------------------- saída única (nunca chamada em subshell)
kill_tree() {
  local p="$1" c
  for c in $(ps -o pid= --ppid "$p" 2>/dev/null); do kill_tree "$c"; done
  kill -TERM "$p" 2>/dev/null || true
}
finish() {  # $1 código, $2 mensagem
  local code="$1" msg="$2" n=0 p
  [[ $FINALIZED == 1 ]] && exit "$code"
  FINALIZED=1
  trap - EXIT INT TERM
  for p in "${PIDS[@]}"; do
    if kill -0 "$p" 2>/dev/null; then n=$((n + 1)); kill_tree "$p"; fi
  done
  if ((n > 0)); then
    say "STOP: $n sessão(ões) paralela(s) ainda ativa(s) foram encerradas à força"
    ((code <= 1)) && { code=3; msg="processos ativos no encerramento"; }
  fi
  if [[ $FIXTURE == 1 ]]; then
    if ! cleanup_fixture; then
      say "STOP: limpeza do fixture não confirmada — descartar o banco $LAB_DB (etapa L8 do roteiro)"
      ((code <= 1)) && { code=3; msg="limpeza não confirmada"; }
    fi
  fi
  case $code in
    0) say "CONCORRENCIA PASS ($msg)" ;;
    1) say "CONCORRENCIA FAIL: $msg" ;;
    2) say "CONCORRENCIA RECUSADA: $msg" ;;
    *) say "CONCORRENCIA STOP: $msg" ;;
  esac
  if [[ -n $EV && -d $EV ]]; then
    printf '%s\t%s\n' "$code" "$msg" > "$EV/verdict.tsv"
    (cd "$EV" && find . -type f ! -name SHA256SUMS -print0 | LC_ALL=C sort -z | xargs -0 sha256sum > SHA256SUMS)
  fi
  exit "$code"
}
trap 'finish 3 "interrompido (sinal)"' INT TERM
trap 'finish 3 "saída inesperada do roteiro"' EXIT

# ---------------------------------------------------------------- pré-condições locais
[[ -z ${LAB_DSN:-} ]] || finish 2 "LAB_DSN não é aceito: o banco é fixo ($LAB_DB); use LAB_HOST/LAB_PORT/LAB_USER"
[[ -n ${LAB_EVIDENCE_DIR:-} ]] || finish 2 "defina LAB_EVIDENCE_DIR (pasta nova para as evidências)"
[[ -e $LAB_EVIDENCE_DIR ]] && finish 2 "LAB_EVIDENCE_DIR já existe: evidências não são sobrescritas"
mkdir -p "$LAB_EVIDENCE_DIR/sessions" || finish 2 "não foi possível criar LAB_EVIDENCE_DIR"
EV="$(cd "$LAB_EVIDENCE_DIR" && pwd)"
printf 'cenario\tverificacao\tresultado\tobtido\tesperado\n' > "$EV/checks.tsv"
: > "$EV/ledger.tsv"

for cmd in psql timeout awk date ps sha256sum; do
  command -v "$cmd" > /dev/null 2>&1 || finish 2 "comando ausente: $cmd"
done
[[ "$(date +%s%N)" =~ ^[0-9]{19}$ ]] || finish 2 "date +%s%N sem nanossegundos (GNU date exigido)"
[[ $SESSION_TIMEOUT =~ ^[0-9]+$ ]] && ((SESSION_TIMEOUT >= 5 && SESSION_TIMEOUT <= 300)) \
  || finish 2 "LAB_SESSION_TIMEOUT fora de 5..300"

LAB_HOST="${LAB_HOST:-127.0.0.1}"; LAB_PORT="${LAB_PORT:-5432}"; LAB_USER="${LAB_USER:-postgres}"
case "$LAB_HOST" in
  127.0.0.1|::1|/*) ;;
  *) finish 2 "LAB_HOST '$LAB_HOST' não é loopback explícito nem socket local (localhost é ambíguo)" ;;
esac
[[ $LAB_PORT =~ ^[0-9]{2,5}$ ]] || finish 2 "LAB_PORT inválida"
[[ $LAB_USER =~ ^[a-z_][a-z0-9_]*$ ]] || finish 2 "LAB_USER inválido"
[[ -z ${PGPASSWORD:-} ]] || finish 2 "PGPASSWORD definida: use ~/.pgpass (a senha não vai para o ambiente)"
unset PGHOSTADDR PGSERVICE PGSERVICEFILE PGDATABASE PGOPTIONS PGTARGETSESSIONATTRS PGAPPNAME PGHOST PGPORT PGUSER
readonly CONN_BASE="host=$LAB_HOST port=$LAB_PORT user=$LAB_USER dbname=$LAB_DB connect_timeout=5"

[[ ${LAB_EXPECT_SYSTEM_IDENTIFIER:-} =~ ^[0-9]{10,20}$ ]] \
  || finish 2 "LAB_EXPECT_SYSTEM_IDENTIFIER ausente ou inválido (identidade da instância)"
[[ ${LAB_EXPECT_POSTMASTER_START:-} =~ ^[0-9]{9,11}(\.[0-9]{1,6})?$ ]] \
  || finish 2 "LAB_EXPECT_POSTMASTER_START ausente ou inválido (identidade da instância)"
[[ ${LAB_EXPECT_DB_MARKER:-} =~ ^ci04a-lab-run:[0-9a-f]{32}$ ]] \
  || finish 2 "LAB_EXPECT_DB_MARKER ausente ou inválido (propriedade do banco)"
readonly GUARD="do \$lab_guard\$ begin
  if current_database() <> '$LAB_DB'
     or (select c.system_identifier::text from pg_catalog.pg_control_system() c) is distinct from '$LAB_EXPECT_SYSTEM_IDENTIFIER'
     or extract(epoch from pg_catalog.pg_postmaster_start_time())::text is distinct from '$LAB_EXPECT_POSTMASTER_START'
     or pg_catalog.shobj_description((select d.oid from pg_catalog.pg_database d where d.datname = current_database()),
                                     'pg_database') is distinct from '$LAB_EXPECT_DB_MARKER' then
    raise exception 'LAB_GUARD: banco % ou instância fora do laboratório desta execução', current_database();
  end if;
end \$lab_guard\$;"

# ---------------------------------------------------------------- execução de sessões
run_sql() {  # $1 nome, $2 sql → .sql/.out/.err/.meta; nunca encerra o roteiro (pode rodar em segundo plano)
  local name="$1" sql="$2" f t0 t1 rc cls
  f="$EV/sessions/$name"
  printf -- '-- @q %s\n%s\n%s\n' "$name" "$GUARD" "$sql" > "$f.sql"
  t0=$(date +%s%N)
  timeout -k 5 "$SESSION_TIMEOUT" psql "$CONN_BASE application_name=ci04a-lab-$name" \
    -X -q -t -A -v ON_ERROR_STOP=1 -f "$f.sql" > "$f.out" 2> "$f.err"
  rc=$?
  t1=$(date +%s%N)
  case $rc in
    0) cls=OK ;;
    124|137) cls=TIMEOUT ;;
    2) cls=CONNECTION ;;
    3) if grep -q 'LAB_GUARD' "$f.err"; then cls=ISOLATION; else cls=SQL_ERROR; fi ;;
    1) cls=PSQL_FATAL ;;
    *) cls=UNKNOWN ;;
  esac
  printf 'rc=%s\nclass=%s\nt0=%s\nt1=%s\n' "$rc" "$cls" "$t0" "$t1" > "$f.meta"
  return 0
}
meta() { sed -n "s/^$2=//p" "$EV/sessions/$1.meta" 2> /dev/null; }
require_ok() {
  local cls
  [[ -f "$EV/sessions/$1.meta" ]] || finish 3 "sessão $1 sem registro (.meta ausente): resultado incompleto"
  cls=$(meta "$1" class)
  [[ $cls == OK ]] && return 0
  [[ $cls == ISOLATION ]] && finish 2 "sessão $1: guarda de isolamento disparou"
  finish 3 "sessão $1: $cls (rc $(meta "$1" rc)) — ver sessions/$1.err"
}
q() {  # consulta de controle síncrona: $1 rótulo, $2 sql → resultado em R (linhas não vazias)
  SEQ=$((SEQ + 1))
  local name; name=$(printf 'ctl%03d_%s' "$SEQ" "$1")
  run_sql "$name" "$2"
  require_ok "$name"
  R=$(grep -v '^$' "$EV/sessions/$name.out")
}
bg() { run_sql "$1" "$2" & PIDS[$1]=$!; }
join() {  # espera cada sessão INDIVIDUALMENTE e exige OK
  local n
  for n in "$@"; do
    [[ -n ${PIDS[$n]:-} ]] || finish 3 "sessão $n nunca foi iniciada"
    wait "${PIDS[$n]}"
    kill -0 "${PIDS[$n]}" 2> /dev/null && finish 3 "sessão $n ainda ativa após wait"
    require_ok "$n"
  done
}
lines() { grep -v '^$' "$EV/sessions/$1.out"; }
count_lines() { lines "$1" | wc -l | tr -d ' '; }
count_tok() { lines "$1" | grep -cx -- "$2"; }
invalid_tokens() {  # $1 regex dos status admitidos; demais: sessões
  local re="$1" s n=0; shift
  for s in "$@"; do n=$((n + $(lines "$s" | grep -cvxE -- "$re"))); done
  echo "$n"
}
check() {  # $1 id, $2 obtido, $3 esperado
  local r=PASS
  [[ "$2" == "$3" ]] || r=FAIL
  printf '%s\t%s\t%s\t%s\t%s\n' "$CUR" "$1" "$r" "$2" "$3" >> "$EV/checks.tsv"
  say "  $r $CUR $1 (obtido '$2', esperado '$3')"
}
scen_begin() { CUR="$1"; printf '%s\tBEGIN\t%s\n' "$1" "$(date +%s%N)" >> "$EV/ledger.tsv"; say "$1 — $2"; }
scen_end() {
  local n; n=$(awk -F'\t' -v s="$CUR" 'NR > 1 && $1 == s' "$EV/checks.tsv" | wc -l | tr -d ' ')
  printf '%s\tEND\t%s\t%s\n' "$CUR" "$(date +%s%N)" "$n" >> "$EV/ledger.tsv"
  [[ $n == "${EXPECTED_CHECKS[$CUR]}" ]] || finish 3 "$CUR: $n verificações registradas, esperado ${EXPECTED_CHECKS[$CUR]}"
}
poll() {  # $1 rótulo, $2 sql que devolve 1 quando a condição vale; até ~10 s → R = 1 ou 0
  local i
  for i in $(seq 1 50); do
    q "$1" "$2"
    [[ $R == 1 ]] && return 0
    sleep 0.2
  done
  R=0
}
reset_sql() {
  printf "delete from public.network_opportunity_query where viewer_id = '%s';
delete from public.network_opportunity_hidden where viewer_id = '%s';
delete from public.network_opportunity_reveal where viewer_id = '%s';
delete from public.network_opportunity_view where viewer_id = '%s';" "$1" "$1" "$1" "$1"
}
cleanup_fixture() {  # usada também por finish: não chama finish; cada tentativa tem nomes próprios
  CLEAN_N=$((CLEAN_N + 1))
  local c="cleanup${CLEAN_N}"
  if [[ -n $VIEWER ]]; then
    run_sql "${c}_reset" "$(reset_sql "$VIEWER")"
    [[ $(meta "${c}_reset" class) == OK ]] || return 1
  fi
  run_sql "${c}_C9" "$(cat "$DIR/C9_lab_cleanup.sql")"
  [[ $(meta "${c}_C9" class) == OK ]] || return 1
  run_sql "${c}_verify" "select (to_regclass('public.lab_ci04a_ids') is null
  and not exists (select 1 from public.network_opportunity_query)
  and not exists (select 1 from public.network_opportunity_reveal)
  and not exists (select 1 from public.network_opportunity_hidden)
  and not exists (select 1 from public.network_opportunity_view)
  and not exists (select 1 from auth.users))::int;"
  [[ $(meta "${c}_verify" class) == OK && "$(grep -v '^$' "$EV/sessions/${c}_verify.out")" == 1 ]] || return 1
  FIXTURE=0
  say "limpeza confirmada (fixture removido, tabelas da 5422 vazias, auth.users vazio)"
}

# ---------------------------------------------------------------- pré-condições no servidor
say "CI-04a concorrência — evidências em $EV"
q db 'select current_database();';                                  [[ $R == "$LAB_DB" ]] || finish 2 "banco conectado não é $LAB_DB"
q version 'select current_setting($v$server_version_num$v$);';     [[ $R =~ ^17[0-9]{4}$ ]] || finish 2 "servidor '$R' não é PostgreSQL 17"
q users_vazio 'select (not exists (select 1 from auth.users))::int;'
[[ $R == 1 ]] || finish 2 "auth.users não está vazio: não é um laboratório sintético limpo"
q ativos0 "select count(*) from pg_stat_activity where application_name like 'ci04a-lab-%' and pid <> pg_backend_pid();"
[[ $R == 0 ]] || finish 2 "há sessões ci04a-lab ativas antes do início"
q p5422 "select (to_regprocedure('public.network_opportunity_core(uuid, uuid, text[], text)') is not null)::int;"
[[ $R == 1 ]] || finish 2 "5422 ausente no laboratório"

FIXTURE=1   # a partir daqui a limpeza é obrigatória, inclusive em falha
q fixture_C1 "$(cat "$DIR/C1_lab_fixture.sql")"
UUID_RE='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
q id_viewer "select v from public.lab_ci04a_ids where k = 'viewer';";   [[ $R =~ $UUID_RE ]] || finish 3 "fixture incompleto (viewer)"; VIEWER=$R
q id_entry "select v from public.lab_ci04a_ids where k = 'entry';";     [[ $R =~ $UUID_RE ]] || finish 3 "fixture incompleto (entry)";  ENTRY=$R
q id_variant "select v from public.lab_ci04a_ids where k = 'variant';"; [[ $R =~ $UUID_RE ]] || finish 3 "fixture incompleto (variant)"; VARIANT=$R
q owners "select count(*) from public.lab_ci04a_ids where k like 'owner%';"; [[ $R == 40 ]] || finish 3 "fixture incompleto (donos: '$R')"
CORE="select public.network_opportunity_core('$VIEWER', '$ENTRY', null, 'QUERY') ->> 'status';"
NQ_SQL="select count(*) from public.network_opportunity_query where viewer_id = '$VIEWER';"
repeat_core() { local i; for i in $(seq 1 "$1"); do printf '%s\n' "$CORE"; done; }

# ---------------------------------------------------------------- S0 serialização real
scen_begin S0 "serialização: B fica bloqueada na trava consultiva enquanto A a segura"
q reset "$(reset_sql "$VIEWER")"
bg S0_A "begin;
$CORE
select pg_sleep(4);
commit;"
poll S0_poll_A "select (exists (select 1 from pg_locks l join pg_stat_activity a on a.pid = l.pid
  where l.locktype = 'advisory' and l.granted and a.application_name = 'ci04a-lab-S0_A'))::int;"
[[ $R == 1 ]] || finish 3 "S0: a sessão A nunca foi observada segurando a trava consultiva"
bg S0_B "$CORE"
poll S0_poll_B "select (exists (select 1 from pg_locks l join pg_stat_activity a on a.pid = l.pid
  where l.locktype = 'advisory' and not l.granted and a.application_name = 'ci04a-lab-S0_B'
    and a.wait_event_type = 'Lock' and a.wait_event = 'advisory'))::int;"
B_WAIT=$R
join S0_A S0_B
check "A aceita" "$(lines S0_A | head -1)" "OK"
check "B aceita" "$(lines S0_B | head -1)" "OK"
check "B observada bloqueada na trava consultiva" "$B_WAIT" "1"
check "B terminou depois de A" "$(( $(meta S0_B t1) >= $(meta S0_A t1) ))" "1"
check "B levou >= 2 s" "$(( $(meta S0_B t1) - $(meta S0_B t0) >= 2000000000 ))" "1"
q s0_n "$NQ_SQL"; check "consultas gravadas" "$R" "2"
scen_end

# ---------------------------------------------------------------- S1 10 por 60 s
scen_begin S1 "10 por 60 s: 2 sessões × 8 chamadas simultâneas"
q reset "$(reset_sql "$VIEWER")"
bg S1_a "$(repeat_core 8)"; bg S1_b "$(repeat_core 8)"; join S1_a S1_b
check "respostas da sessão a" "$(count_lines S1_a)" "8"
check "respostas da sessão b" "$(count_lines S1_b)" "8"
check "status fora de OK|RATE_LIMITED" "$(invalid_tokens 'OK|RATE_LIMITED' S1_a S1_b)" "0"
check "aceitas" "$(( $(count_tok S1_a OK) + $(count_tok S1_b OK) ))" "10"
check "recusadas" "$(( $(count_tok S1_a RATE_LIMITED) + $(count_tok S1_b RATE_LIMITED) ))" "6"
q s1_n "$NQ_SQL"; check "consultas gravadas" "$R" "10"
scen_end

# ---------------------------------------------------------------- S2 100 por 24 h
scen_begin S2 "100 por 24 h: 95 consultas de 2 min atrás + 2 sessões × 5 simultâneas"
q reset "$(reset_sql "$VIEWER")"
q s2_carga "insert into public.network_opportunity_query (viewer_id, card_variant_id, queried_at)
select '$VIEWER', '$VARIANT', clock_timestamp() - interval '2 minutes' from generate_series(1, 95);"
bg S2_a "$(repeat_core 5)"; bg S2_b "$(repeat_core 5)"; join S2_a S2_b
check "respostas da sessão a" "$(count_lines S2_a)" "5"
check "respostas da sessão b" "$(count_lines S2_b)" "5"
check "status fora de OK|DAILY_LIMIT" "$(invalid_tokens 'OK|DAILY_LIMIT' S2_a S2_b)" "0"
check "aceitas" "$(( $(count_tok S2_a OK) + $(count_tok S2_b OK) ))" "5"
check "recusadas" "$(( $(count_tok S2_a DAILY_LIMIT) + $(count_tok S2_b DAILY_LIMIT) ))" "5"
q s2_n "$NQ_SQL"; check "consultas gravadas" "$R" "100"
scen_end

# ---------------------------------------------------------------- S3 25 identidades
scen_begin S3 "25 identidades: 22 já reveladas (e ocultadas) + 2 sessões simultâneas"
q reset "$(reset_sql "$VIEWER")"
q s3_carga "insert into public.network_opportunity_reveal (viewer_id, card_variant_id, owner_id)
select '$VIEWER', '$VARIANT', v from public.lab_ci04a_ids where k like 'owner%' order by k limit 22;
insert into public.network_opportunity_hidden (viewer_id, card_variant_id, owner_id, nickname_snapshot)
select viewer_id, card_variant_id, owner_id, 'lab' from public.network_opportunity_reveal where viewer_id = '$VIEWER';"
bg S3_a "$CORE"; bg S3_b "$CORE"; join S3_a S3_b
check "respostas (a + b)" "$(( $(count_lines S3_a) + $(count_lines S3_b) ))" "2"
check "status fora de OK" "$(invalid_tokens 'OK' S3_a S3_b)" "0"
check "aceitas" "$(( $(count_tok S3_a OK) + $(count_tok S3_b OK) ))" "2"
q s3_n "select count(*) from public.network_opportunity_reveal where viewer_id = '$VIEWER'
  and last_revealed_at > clock_timestamp() - interval '24 hours';"
check "identidades na janela de 24 h" "$R" "25"
scen_end

# ---------------------------------------------------------------- S4 ocultações simultâneas
scen_begin S4 "ocultações simultâneas com reposição, sem consumir consulta"
q reset "$(reset_sql "$VIEWER")"
q s4_core "$CORE"; check "consulta inicial" "$R" "OK"
q s4_n0 "$NQ_SQL"; N0=$R
q s4_refs "select ref from public.network_opportunity_reveal where viewer_id = '$VIEWER' order by ref limit 2;"
mapfile -t REFS <<< "$R"
[[ -n $R ]] || REFS=()
check "duas referências reveladas" "${#REFS[@]}" "2"
((${#REFS[@]} == 2)) || finish 3 "S4: sem duas referências para ocultar"
bg S4_a "select public.network_opportunity_hide_core('$VIEWER', '$ENTRY', '${REFS[0]}') ->> 'status';"
bg S4_b "select public.network_opportunity_hide_core('$VIEWER', '$ENTRY', '${REFS[1]}') ->> 'status';"
join S4_a S4_b
check "ocultação a" "$(lines S4_a | head -1)" "OK"
check "ocultação b" "$(lines S4_b | head -1)" "OK"
q s4_h "select count(*) from public.network_opportunity_hidden where viewer_id = '$VIEWER';"; check "ocultados" "$R" "2"
q s4_r "select count(*) from public.network_opportunity_reveal where viewer_id = '$VIEWER';"; check "identidades (5 + 2 reposições)" "$R" "7"
q s4_n1 "$NQ_SQL"; check "consultas inalteradas" "$R" "$N0"
scen_end

# ---------------------------------------------------------------- conclusão
for s in "${SCENARIOS[@]}"; do
  grep -q "^$s	END	" "$EV/ledger.tsv" || finish 3 "cenário $s não concluído"
done
[[ -z "$(jobs -pr)" ]] || finish 3 "processos locais ainda ativos"
q ativos1 "select count(*) from pg_stat_activity where application_name like 'ci04a-lab-%' and pid <> pg_backend_pid();"
[[ $R == 0 ]] || finish 3 "sessões ci04a-lab ainda ativas no servidor ($R)"
NTOT=$(awk 'NR > 1' "$EV/checks.tsv" | wc -l | tr -d ' ')
NFAIL=$(awk -F'\t' 'NR > 1 && $3 != "PASS"' "$EV/checks.tsv" | wc -l | tr -d ' ')
[[ $NTOT == "$TOTAL_CHECKS" ]] || finish 3 "total de verificações $NTOT, esperado $TOTAL_CHECKS"
cleanup_fixture || finish 3 "limpeza não confirmada"
((NFAIL == 0)) || finish 1 "$NFAIL verificação(ões) divergente(s) — ver checks.tsv"
finish 0 "$TOTAL_CHECKS/$TOTAL_CHECKS verificações"
