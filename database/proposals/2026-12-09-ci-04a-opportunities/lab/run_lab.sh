#!/usr/bin/env bash
# CI-04a LAB-03/04/05 — condutor do laboratório PostgreSQL 17 (L0 a L8), com parada obrigatória em qualquer falha.
# NÃO EXECUTADO. Só roda com a autorização da etapa laboratorial e com o metadado L1 já exportado (autorização própria).
#
# Uso (no ambiente que tem psql 17 e python3 ≥ 3.8, com acesso ao container do laboratório):
#   LAB_EVIDENCE_DIR=/work/out/<AAAAMMDDTHHMMSSZ>      pasta NOVA (nunca sobrescrita)
#   LAB_PKG=/work/pkg/package                          pacote extraído do ZIP auditado
#   LAB_METADATA_DIR=/work/in                          M1–M4 (fora de qualquer repositório git)
#   LAB_EXPECT_SUMS_SHA256=<64 hex>                    sha256 do PACKAGE_SHA256SUMS.txt (FREEZE_RECORD do ZIP)
#   LAB_EXPECT_SYSTEM_IDENTIFIER=<dígitos>             identidade da instância, obtida por docker exec (roteiro §5)
#   LAB_EXPECT_POSTMASTER_START=<epoch>                início do postmaster, obtido por docker exec (roteiro §5)
#   [LAB_L1_ACCEPT=/work/in-decisao/aceites.txt]       aceites de Fabrício para itens de REVISÃO do L1 (opcional)
#   [LAB_HOST=127.0.0.1] [LAB_PORT=5432] [LAB_USER=postgres] [LAB_STEP_TIMEOUT=900]
#   bash run_lab.sh
#   Senha só por ~/.pgpass; PGPASSWORD é recusada.
#
# Regras (LAB-03):
#   - cada passo tem código de saída ESPERADO, conferido individualmente; qualquer diferença = STOP imediato;
#   - todo gate só passa com veredito PASS do lab_gate_check.py (LAB-02) ou do l1_metadata_scan.py (LAB-01);
#   - nenhum passo roda depois de um STOP; evidências por passo, steps.tsv, verdict.tsv e SHA256SUMS sempre.
# Identidade da instância (LAB-05): endereço local não prova isolamento. L0_instancia compara system_identifier e
#   início do postmaster com os valores obtidos DENTRO do container (docker exec, canal independente da porta TCP);
#   desconhecida = RECUSADO, sem identificação = STOP. Depois disso, TODA conexão (administrativa e de teste) começa
#   com uma guarda que repete a conferência na própria sessão; as de teste conferem também o marcador do banco.
#   "localhost" é recusado (ambíguo: 127.0.0.1 ou ::1).
# Propriedade do banco (LAB-04): cada execução gera um marcador aleatório (ci04a-lab-run:<32 hex>). O banco só é
#   considerado desta execução quando, na MESMA sessão, CREATE DATABASE retornou sucesso, o COMMENT gravou o marcador e
#   a leitura devolveu OID + marcador. O L8 só remove mmkyu_lab_ci04a se, na instância confirmada, o marcador for o
#   desta execução (e o OID for o registrado, quando houver). Banco sem o marcador — pré-existente, criado por outro
#   processo, ou sem marcador por falha — é PRESERVADO, nunca removido.
# Códigos: 0 LAB PASS · 2 RECUSADO (pré-condição/instância) · 3 STOP (falha de passo, gate, limpeza, propriedade, sinal).
set -uo pipefail
umask 077

readonly LAB_DB="mmkyu_lab_ci04a"
readonly ADMIN_DB="postgres"
readonly META_FILES=(live_schema_public.sql auth_users_triggers.sql extensions.txt server_version_num.txt)
STEP_TIMEOUT="${LAB_STEP_TIMEOUT:-900}"
E=""
FINALIZED=0
IDENT_OK=0       # instância confirmada em L0_instancia (sem isso, nenhum banco é tocado)
CREATE_TRIED=0   # CREATE DATABASE foi enviado por esta execução
CREATED=0        # propriedade confirmada: create + marcador + OID lidos na mesma sessão
OWN_OID=""
L8_MSG=""
CUR="-"
CHILD=""

say() { printf '%s\n' "$*" >&2; [[ -n $E && -d $E ]] && printf '%s\n' "$*" >> "$E/run.log"; return 0; }

# ---------------------------------------------------------------- L8: encerramento único (sempre)
l8_database() {  # 0 = estado do banco resolvido; 1 = não confirmado (STOP)
  local row oid mark
  [[ $IDENT_OK == 1 ]] || { L8_MSG+="instância nunca confirmada: nenhum banco tocado. "; return 0; }
  if ! run_raw L8_instancia 0 60 psql "$CONN_ADMIN" -X -q -t -A -v ON_ERROR_STOP=1 -c "$IDENT_SQL" \
     || [[ "$(clean_out L8_instancia)" != "$EXPECT_IDENT" ]]; then
    L8_MSG+="instância não confirmada no L8: NENHUM banco tocado (inspecionar à mão). "
    [[ $CREATE_TRIED == 1 ]] && return 1
    return 0
  fi
  if ! run_raw L8_propriedade 0 60 "${ADMINQ[@]}" -c "$OWNER_SQL"; then
    L8_MSG+="propriedade não lida: nenhum banco removido. "; return 1
  fi
  row=$(clean_out L8_propriedade)
  if [[ -z $row ]]; then
    [[ $CREATED == 1 ]] && L8_MSG+="banco desta execução já ausente. "
    return 0
  fi
  oid=${row%%|*}; mark=${row#*|}
  if [[ $mark == "$MARKER" && ( -z $OWN_OID || $oid == "$OWN_OID" ) ]]; then
    run_raw L8_drop 0 120 "${ADMINQ[@]}" -c "drop database mmkyu_lab_ci04a with (force);" \
      || { L8_MSG+="drop falhou: remover o container (docker rm -f ci04a-lab). "; return 1; }
    run_raw L8_drop_conferido 0 60 "${ADMINQ[@]}" -c "select count(*) from pg_catalog.pg_database where datname = 'mmkyu_lab_ci04a';" \
      && [[ "$(clean_out L8_drop_conferido)" == 0 ]] \
      || { L8_MSG+="remoção não confirmada: remover o container. "; return 1; }
    CREATED=0
    L8_MSG+="banco desta execução (OID $oid, marcador conferido) removido e ausência confirmada. "
    return 0
  fi
  L8_MSG+="banco $LAB_DB SEM o marcador desta execução (OID $oid): PRESERVADO, não removido. "
  [[ $CREATE_TRIED == 1 ]] && { L8_MSG+="Houve tentativa de criação: inspecionar à mão. "; return 1; }
  return 0
}
l8_cleanup() {
  local ok=1 f
  l8_database || ok=0
  if [[ -n ${LAB_METADATA_DIR:-} && -d ${LAB_METADATA_DIR:-} ]]; then
    for f in "${META_FILES[@]}"; do rm -f -- "$LAB_METADATA_DIR/$f"; done
    for f in "${META_FILES[@]}"; do
      if [[ -e "$LAB_METADATA_DIR/$f" ]]; then ok=0; L8_MSG+="metadado $f não foi apagado. "; fi
    done
    printf 'metadado L1 apagado em %s (hashes em L1_scan.json, quando a varredura rodou)\n' "$(date -u +%FT%TZ)" \
      > "$E/L8_metadado_apagado.txt"
  fi
  return $((1 - ok))
}
kill_tree() {
  local p="$1" c
  for c in $(ps -o pid= --ppid "$p" 2> /dev/null); do kill_tree "$c"; done
  kill -TERM "$p" 2> /dev/null || true
}
finish() {  # $1 código, $2 mensagem
  local code="$1" msg="$2"
  [[ $FINALIZED == 1 ]] && exit "$code"
  FINALIZED=1
  trap - EXIT INT TERM
  if [[ -n $CHILD ]] && kill -0 "$CHILD" 2> /dev/null; then
    kill_tree "$CHILD"; wait "$CHILD" 2> /dev/null
    say "passo $CUR interrompido (processo encerrado)"
  fi
  CHILD=""
  if [[ -n $E && -d $E ]]; then
    if l8_cleanup; then msg="${msg}; L8 confirmado: ${L8_MSG:-nada a remover}"
    else code=3; msg="${msg}; L8 NÃO confirmado: ${L8_MSG}"; fi
  fi
  case $code in
    0) say "LAB PASS ($msg)" ;;
    2) say "LAB RECUSADO: $msg" ;;
    *) say "LAB STOP: $msg" ;;
  esac
  if [[ -n $E && -d $E ]]; then
    printf '%s\t%s\t%s\n' "$code" "$CUR" "$msg" > "$E/verdict.tsv"
    (cd "$E" && find . -type f ! -name SHA256SUMS -print0 | LC_ALL=C sort -z | xargs -0 sha256sum > SHA256SUMS)
  fi
  exit "$code"
}
trap 'finish 3 "interrompido (sinal)"' INT TERM
trap 'finish 3 "saída inesperada do condutor"' EXIT

# ---------------------------------------------------------------- execução de passos
run_raw() {  # $1 id, $2 rc esperado, $3 timeout s, resto: comando → 0 se rc == esperado (não encerra)
  local id="$1" want="$2" to="$3" rc t0 t1; shift 3
  printf '%q ' "$@" | sed -E 's/(password=)[^ ]*/\1***/g' > "$E/$id.cmd"
  t0=$(date +%s%N)
  # em segundo plano + wait: um sinal interrompe o wait na hora e o finish encerra a árvore do passo
  timeout -k 5 "$to" "$@" > "$E/$id.out" 2> "$E/$id.err" &
  CHILD=$!
  wait "$CHILD"
  rc=$?
  CHILD=""
  t1=$(date +%s%N)
  printf '%s\n' "$rc" > "$E/$id.rc"
  printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$want" "$rc" "$t0" "$t1" >> "$E/steps.tsv"
  [[ $rc == "$want" ]]
}
step() {  # como run_raw, mas qualquer diferença encerra (STOP) — nenhum passo seguinte roda
  local id="$1" want="$2"
  CUR="$id"
  say "[$id]"
  if ! run_raw "$@"; then
    local rc; rc=$(cat "$E/$id.rc")
    local why="código $rc, esperado $want"
    [[ $rc == 124 || $rc == 137 ]] && why="TIMEOUT ($rc)"
    grep -q 'LAB_INSTANCE' "$E/$id.err" 2> /dev/null && why="$why; guarda de instância/propriedade recusou a sessão"
    finish 3 "$id: $why — ver $id.err/$id.out"
  fi
}
clean_out() { tr -d '\r' < "$E/$1.out" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' | grep -v '^$'; }
expect_out() {  # $1 id já executado, $2 regex que a saída inteira precisa satisfazer
  local v; v=$(clean_out "$1")
  [[ $v =~ $2 ]] || finish 3 "$1: saída '$v' fora do esperado"
}

# ---------------------------------------------------------------- L0: pré-condições locais
[[ -n ${LAB_EVIDENCE_DIR:-} ]] || finish 2 "defina LAB_EVIDENCE_DIR"
[[ -e $LAB_EVIDENCE_DIR ]] && finish 2 "LAB_EVIDENCE_DIR já existe: evidências não são sobrescritas"
mkdir -p "$LAB_EVIDENCE_DIR" || finish 2 "não foi possível criar LAB_EVIDENCE_DIR"
E="$(cd "$LAB_EVIDENCE_DIR" && pwd)"
printf 'passo\trc_esperado\trc\tt0_ns\tt1_ns\n' > "$E/steps.tsv"
CUR=L0
for v in LAB_PKG LAB_METADATA_DIR LAB_EXPECT_SUMS_SHA256 LAB_EXPECT_SYSTEM_IDENTIFIER LAB_EXPECT_POSTMASTER_START; do
  [[ -n ${!v:-} ]] || finish 2 "defina $v"
done
[[ $LAB_EXPECT_SUMS_SHA256 =~ ^[0-9a-f]{64}$ ]] || finish 2 "LAB_EXPECT_SUMS_SHA256 inválido"
[[ $LAB_EXPECT_SYSTEM_IDENTIFIER =~ ^[0-9]{10,20}$ ]] || finish 2 "LAB_EXPECT_SYSTEM_IDENTIFIER inválido"
[[ $LAB_EXPECT_POSTMASTER_START =~ ^[0-9]{9,11}(\.[0-9]{1,6})?$ ]] || finish 2 "LAB_EXPECT_POSTMASTER_START inválido"
[[ -z ${PGPASSWORD:-} ]] || finish 2 "PGPASSWORD definida: use ~/.pgpass"
[[ $STEP_TIMEOUT =~ ^[0-9]+$ ]] && ((STEP_TIMEOUT >= 30 && STEP_TIMEOUT <= 3600)) || finish 2 "LAB_STEP_TIMEOUT fora de 30..3600"
for cmd in psql python3 timeout sha256sum awk date ps od; do command -v "$cmd" > /dev/null 2>&1 || finish 2 "comando ausente: $cmd"; done
PKG="$(cd "$LAB_PKG" 2> /dev/null && pwd)" || finish 2 "LAB_PKG inexistente"
META="$(cd "$LAB_METADATA_DIR" 2> /dev/null && pwd)" || finish 2 "LAB_METADATA_DIR inexistente"
case "$E/" in "$META/"*) finish 2 "as evidências não podem ficar dentro da pasta do metadado" ;; esac
LAB_HOST="${LAB_HOST:-127.0.0.1}"; LAB_PORT="${LAB_PORT:-5432}"; LAB_USER="${LAB_USER:-postgres}"
case "$LAB_HOST" in
  127.0.0.1|::1|/*) ;;
  *) finish 2 "LAB_HOST '$LAB_HOST' não é loopback explícito nem socket local (localhost é ambíguo)" ;;
esac
[[ $LAB_PORT =~ ^[0-9]{2,5}$ && $LAB_USER =~ ^[a-z_][a-z0-9_]*$ ]] || finish 2 "LAB_PORT/LAB_USER inválidos"
unset PGHOSTADDR PGSERVICE PGSERVICEFILE PGDATABASE PGOPTIONS PGTARGETSESSIONATTRS PGAPPNAME PGHOST PGPORT PGUSER
RUN_ID=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
[[ $RUN_ID =~ ^[0-9a-f]{32}$ ]] || finish 2 "não foi possível gerar o marcador da execução"
readonly MARKER="ci04a-lab-run:$RUN_ID"
printf '%s\n' "$MARKER" > "$E/marcador_execucao.txt"
readonly EXPECT_IDENT="$LAB_EXPECT_SYSTEM_IDENTIFIER|$LAB_EXPECT_POSTMASTER_START"
readonly IDENT_SQL="select c.system_identifier::text || '|' || extract(epoch from pg_catalog.pg_postmaster_start_time())::text
  from pg_catalog.pg_control_system() c;"
readonly INSTANCE_COND="(select c.system_identifier::text from pg_catalog.pg_control_system() c) is distinct from '$LAB_EXPECT_SYSTEM_IDENTIFIER'
     or extract(epoch from pg_catalog.pg_postmaster_start_time())::text is distinct from '$LAB_EXPECT_POSTMASTER_START'"
readonly GUARD_ADMIN="do \$lab_instance\$ begin
  if current_database() <> 'postgres' or $INSTANCE_COND then
    raise exception 'LAB_INSTANCE: sessão administrativa fora da instância do laboratório';
  end if;
end \$lab_instance\$;"
readonly GUARD_LAB="do \$lab_instance\$ begin
  if current_database() <> 'mmkyu_lab_ci04a' or $INSTANCE_COND
     or pg_catalog.shobj_description((select d.oid from pg_catalog.pg_database d where d.datname = current_database()),
                                     'pg_database') is distinct from '$MARKER' then
    raise exception 'LAB_INSTANCE: sessão de teste fora da instância ou do banco desta execução';
  end if;
end \$lab_instance\$;"
readonly OWNER_SQL="select d.oid::text || '|' || coalesce(pg_catalog.shobj_description(d.oid, 'pg_database'), '')
  from pg_catalog.pg_database d where d.datname = 'mmkyu_lab_ci04a';"
readonly CONN_BASE="host=$LAB_HOST port=$LAB_PORT user=$LAB_USER connect_timeout=5 application_name=ci04a-lab-driver"
readonly CONN_ADMIN="$CONN_BASE dbname=postgres"
readonly CONN_LAB="$CONN_BASE dbname=mmkyu_lab_ci04a"
ADMINQ=(psql "$CONN_ADMIN" -X -q -t -A -v ON_ERROR_STOP=1 -c "$GUARD_ADMIN")
PQ=(psql "$CONN_LAB" -X -v ON_ERROR_STOP=1 -c "$GUARD_LAB")
GQ=(psql "$CONN_LAB" -X -q -t -A -v ON_ERROR_STOP=1 -c "$GUARD_LAB")
GATE=(python3 -I -B "$PKG/lab/lab_gate_check.py")
say "CI-04a laboratório — evidências em $E — marcador $MARKER"

step L0_sha256sum 0 60 bash -c 'cd "$1" && sha256sum -c --strict PACKAGE_SHA256SUMS.txt' _ "$PKG"
step L0_sums_hash 0 30 sha256sum "$PKG/PACKAGE_SHA256SUMS.txt"
expect_out L0_sums_hash "^$LAB_EXPECT_SUMS_SHA256 "
step L0_static_check 0 300 python3 -I -B "$PKG/static_check_ci04a.py"
step L0_gate_selftest 0 60 "${GATE[@]}" --selftest
step L0_scan_selftest 0 60 python3 -I -B "$PKG/lab/l1_metadata_scan.py" --selftest

# ---------------------------------------------------------------- L0: identidade da instância (LAB-05)
CUR=L0_instancia
say "[L0_instancia]"
if ! run_raw L0_instancia 0 60 psql "$CONN_ADMIN" -X -q -t -A -v ON_ERROR_STOP=1 -c "$IDENT_SQL"; then
  finish 3 "L0_instancia: falha na identificação da instância (código $(cat "$E/L0_instancia.rc")) — nada criado"
fi
GOT_IDENT=$(clean_out L0_instancia)
[[ $GOT_IDENT =~ ^[0-9]+\|[0-9.]+$ ]] || finish 3 "L0_instancia: identificação ambígua ou incompleta ('$GOT_IDENT')"
[[ $GOT_IDENT == "$EXPECT_IDENT" ]] \
  || finish 2 "L0_instancia: instância PostgreSQL desconhecida ($GOT_IDENT ≠ esperado $EXPECT_IDENT) — nada tocado"
IDENT_OK=1
step L0_versao 0 60 "${ADMINQ[@]}" -c "show server_version_num;"
expect_out L0_versao '^17[0-9]{4}$'

# ---------------------------------------------------------------- L1: varredura do metadado (LAB-01)
ACC=()
[[ -n ${LAB_L1_ACCEPT:-} ]] && ACC=(--accept "$LAB_L1_ACCEPT")
step L1_varredura 0 300 python3 -I -B "$PKG/lab/l1_metadata_scan.py" --in "$META" --out "$E/L1_scan.json" "${ACC[@]}"

# ---------------------------------------------------------------- L2: banco novo (propriedade, LAB-04), esquema, referência
step L2_banco_ausente 0 60 "${ADMINQ[@]}" -c "select count(*) from pg_catalog.pg_database where datname = 'mmkyu_lab_ci04a';"
[[ "$(clean_out L2_banco_ausente)" == 0 ]] \
  || finish 2 "o banco $LAB_DB já existe: não é desta execução e não será tocado (inspecionar e descartar à mão)"
CREATE_TRIED=1   # CREATED só depois da prova de propriedade (abaixo)
step L2_createdb 0 120 "${ADMINQ[@]}" -c "create database mmkyu_lab_ci04a;" \
  -c "comment on database mmkyu_lab_ci04a is '$MARKER';" -c "$OWNER_SQL"
OWN_ROW=$(clean_out L2_createdb)
[[ $OWN_ROW =~ ^([0-9]+)\|(.*)$ && ${BASH_REMATCH[2]} == "$MARKER" ]] \
  || finish 3 "L2_createdb: propriedade não confirmada (leitura '$OWN_ROW')"
OWN_OID=${BASH_REMATCH[1]}
CREATED=1
printf 'oid=%s\nmarcador=%s\n' "$OWN_OID" "$MARKER" > "$E/L2_propriedade.txt"
step L2_banco_conferido 0 60 "${GQ[@]}" -c "select current_database();"
expect_out L2_banco_conferido "^$LAB_DB\$"
step L2_esquema 0 "$STEP_TIMEOUT" "${PQ[@]}" -1 -f "$META/live_schema_public.sql"
step L2_gatilhos_auth 0 120 "${PQ[@]}" -1 -f "$META/auth_users_triggers.sql"
step L2_referencia 0 120 "${PQ[@]}" -1 -f "$PKG/lab/L2_synthetic_reference.sql"
step L2_check 0 120 "${GQ[@]}" -f "$PKG/lab/L2_reference_check.sql"
step L2_gate 0 60 "${GATE[@]}" "l2:$E/L2_check.out"

# ---------------------------------------------------------------- L3: PRE → 5422 → POST
step L3_pre 0 120 "${GQ[@]}" -f "$PKG/CI04A_PRE_readonly.sql"
step L3_5422 0 "$STEP_TIMEOUT" "${PQ[@]}" -f "$PKG/5422_create_wishlist_opportunity_foundation.sql"
step L3_post 0 120 "${GQ[@]}" -f "$PKG/CI04A_POST_readonly.sql"
step L3_gate 0 60 "${GATE[@]}" "pre:$E/L3_pre.out" "post:$E/L3_post.out"

# ---------------------------------------------------------------- L4: harness 5909 (guarda; depois um comando único; a sentinela SEMPRE aborta → psql 1)
step L4_harness 1 120 psql "$CONN_LAB" -X -v ON_ERROR_STOP=1 -v VERBOSITY=verbose -c "$GUARD_LAB" \
  -c "$(cat "$PKG/5909_RUN_ci04a_harness_rollback_MGMTAPI.sql")"
step L4_gate 0 60 "${GATE[@]}" --harness "$E/L4_harness.err"

# ---------------------------------------------------------------- L5: resíduo
step L5_post 0 120 "${GQ[@]}" -f "$PKG/CI04A_POST_readonly.sql"
step L5_gate 0 60 "${GATE[@]}" "post:$E/L3_post.out" "post:$E/L5_post.out"

# ---------------------------------------------------------------- L6: concorrência real S0–S4 (guarda de instância e marcador em toda sessão)
step L6_concorrencia 0 "$STEP_TIMEOUT" env LAB_EVIDENCE_DIR="$E/L6" LAB_HOST="$LAB_HOST" LAB_PORT="$LAB_PORT" \
  LAB_USER="$LAB_USER" LAB_EXPECT_SYSTEM_IDENTIFIER="$LAB_EXPECT_SYSTEM_IDENTIFIER" \
  LAB_EXPECT_POSTMASTER_START="$LAB_EXPECT_POSTMASTER_START" LAB_EXPECT_DB_MARKER="$MARKER" \
  bash "$PKG/concurrency/run_concurrency_lab.sh"
step L6_post 0 120 "${GQ[@]}" -f "$PKG/CI04A_POST_readonly.sql"
step L6_gate 0 60 "${GATE[@]}" "post:$E/L5_post.out" "post:$E/L6_post.out"

# ---------------------------------------------------------------- L7: rollback
step L7_post 0 120 "${GQ[@]}" -f "$PKG/CI04A_POST_readonly.sql"
step L7_rollback 0 "$STEP_TIMEOUT" "${PQ[@]}" -f "$PKG/ROLLBACK_5422.sql"
step L7_pre 0 120 "${GQ[@]}" -f "$PKG/CI04A_PRE_readonly.sql"
step L7_gate 0 60 "${GATE[@]}" "post:$E/L7_post.out" "pre:$E/L7_pre.out"
step L7_gate_inicio 0 60 "${GATE[@]}" "pre:$E/L3_pre.out" "pre:$E/L7_pre.out"

CUR=L8
finish 0 "L0–L7 PASS"
