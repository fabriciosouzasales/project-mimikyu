"""CI-01B-2 — verificação estática do pacote (sem banco) + testes de mutação dos controles críticos.
Executar nesta pasta: python static_check_ci01b2.py   (0 falhas = PASS; não substitui execução real).
"""
import hashlib
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
VECTORS = os.path.join(REPO, "web", "lib", "network", "geo-vectors.json")
TS_CORE = os.path.join(REPO, "web", "lib", "network", "geo-core.ts")
EDGE = os.path.join(REPO, "supabase", "functions", "confirm-collector-postal-code")

SVC = {
    "svc_begin_collector_postal_check": "public.svc_begin_collector_postal_check(uuid)",
    "svc_finish_collector_postal_check": "public.svc_finish_collector_postal_check(uuid, text, integer, text)",
}
INTERNAL = {
    "network_haversine_km": "public.network_haversine_km(double precision, double precision, double precision, double precision)",
    "network_geo_uncertainty_km": "public.network_geo_uncertainty_km(double precision)",
    "network_distance_classify": "public.network_distance_classify(integer, double precision, double precision, double precision, integer, double precision, double precision, double precision)",
    "network_distance_band": "public.network_distance_band(jsonb)",
    "collector_postal_check_due": "public.collector_postal_check_due(boolean, text, text, integer, text, integer, text, timestamptz, timestamptz[], timestamptz)",
    "network_distance_between": "public.network_distance_between(uuid, uuid)",
}
TABLES = ["geo_br_municipality_point", "collector_postal_check"]


def read(n):
    with open(os.path.join(HERE, n), encoding="utf-8") as f:
        return f.read()


def strip_comments(sql):
    sql = re.sub(r"/\*.*?\*/", "", sql, flags=re.S)
    return re.sub(r"--[^\n]*", "", sql)


def fn_bodies(sql):
    out = {}
    for m in re.finditer(r"create function public\.(\w+)\((.*?)\)\s*returns(.*?)\$fn\$(.*?)\$fn\$;", sql, flags=re.S):
        out[m.group(1)] = (m.group(3), m.group(4))
    return out


def checks_5410(sql):
    s = strip_comments(sql)
    r = []
    b = s.strip()
    r.append(("G1 transação", b.startswith("begin;") and b.endswith("commit;")))
    r.append(("G2 lock_timeout (V08)", "set local lock_timeout = '5s';" in s))
    for t in TABLES:
        r.append((f"G3 RLS {t}", f"alter table public.{t} enable row level security;" in s))
        r.append((f"G4 nenhuma política {t}", not re.search(rf"create policy[^;]*on public\.{t}\b", s)))
        r.append((f"G5 nenhum grant de tabela {t}", not re.search(rf"grant [^;]* on table public\.{t}\b", s)))
        for role in ("public", "anon", "authenticated"):
            r.append((f"G6 revoke {t} {role}", f"revoke all on table public.{t} from {role};" in s))
    bodies = fn_bodies(s)
    r.append(("G7 nove funções", len(bodies) == 9))
    for name, sig in SVC.items():
        head, body = bodies.get(name, ("", ""))
        r.append((f"S1 {name} security definer", "security definer" in head and "set search_path = ''" in head))
        for role in ("public", "anon", "authenticated"):
            r.append((f"S2 revoke {role} {name}", f"revoke all on function {sig} from {role};" in s))
        r.append((f"S3 só service_role {name}", f"grant execute on function {sig} to service_role;" in s
                  and not re.search(rf"grant execute on function {re.escape(sig)} to (anon|authenticated|public)", s)))
        r.append((f"S4 {name} valida argumentos", "raise exception 'INVALID_ARGUMENT' using errcode = '22023';" in body))
    fin = bodies.get("svc_finish_collector_postal_check", ("", ""))[1]
    r.append(("S5 confirmação por compare-and-set", re.search(
        r"update public\.collector_location l\s+set postal_code_status = 'CONFIRMED', postal_code_confirmed_at = now\(\)\s+"
        r"where l\.user_id = p_user_id\s+and l\.postal_code = p_postal_code\s+and l\.municipality_code = p_municipality_code\s+"
        r"and l\.postal_code_status = 'UNVERIFIED';", fin) is not None and "if p_result = 'CONFIRMED' then" in fin))
    beg = bodies.get("svc_begin_collector_postal_check", ("", ""))[1]
    guard = "if not exists (select 1 from public.collector_location l where l.user_id = p_user_id) then"

    def before(body, a, b):
        return a in body and b in body and body.index(a) < body.index(b)
    r.append(("S6 sem localização não grava nem trava", before(beg, guard, "for update") and before(fin, guard, "for update")
              and before(beg, guard, "insert into public.collector_postal_check")))
    r.append(("S7 janela móvel na reserva: poda e acrescenta", re.search(
        r"attempts = array\(select a\.t from unnest\(c\.attempts\) a\(t\)\s+where now\(\) - a\.t < interval '24 hours' order by a\.t\) \|\| now\(\)", beg) is not None))
    # C1 — reserva atômica e limite rígido
    r.append(("L1 reserva trava localização e depois o controle", before(beg, "from public.collector_location l where l.user_id = p_user_id for update",
                                                                         "from public.collector_postal_check c where c.user_id = p_user_id for update")))
    r.append(("L2 finish trava na mesma ordem", "perform 1 from public.collector_location l where l.user_id = p_user_id for update;" in fin))
    r.append(("L3 reserva conta antes da consulta externa", re.search(r"result = 'PENDING', checked_at = now\(\),.*?\|\| now\(\)\s+where c\.user_id = p_user_id;", beg, re.S) is not None))
    r.append(("L4 finish não conta e exige reserva", "attempts" not in fin and re.search(
        r"set result = p_result, checked_at = now\(\)\s+where c\.user_id = p_user_id\s+and c\.result = 'PENDING'\s+and c\.postal_code = p_postal_code\s+and c\.municipality_code = p_municipality_code;", fin) is not None
        and "'NO_RESERVATION'" in fin))
    r.append(("L5 no máximo 5 instantes guardados", "check (cardinality(attempts) <= 5 and array_position(attempts, null) is null)" in s))
    r.append(("L8 decisão pela janela móvel", re.search(r"if \(select count\(\*\) from unnest\(coalesce\(p_attempts, '\{\}'::timestamptz\[\]\)\) a\(t\)\s+where p_now - a\.t < interval '24 hours'\) >= 5 then\s+return jsonb_build_object\('due', false, 'reason', 'DAILY_LIMIT'\);", s) is not None))
    r.append(("L9 sem janela fixa", "window_started_at" not in s and "window_count" not in s))
    r.append(("L6 decisão com a janela vista sob trava", "v_due := public.collector_postal_check_due(" in beg and before(beg, "for update", "v_due := public.collector_postal_check_due(")))
    r.append(("L7 reserva pendente: em andamento e depois indisponível", "p_last_result = 'PENDING' and p_now - p_last_checked_at < interval '5 minutes'" in s
              and "p_last_result in ('UNAVAILABLE', 'PENDING') and p_now - p_last_checked_at < interval '6 hours'" in s))
    # C2 — minimização
    forget = bodies.get("collector_postal_check_forget", ("", ""))[1]
    r.append(("M1 gatilho de esquecimento", "after delete or update of postal_code, municipality_code on public.collector_location" in s
              and "for each row execute function public.collector_postal_check_forget();" in s))
    r.append(("M2 esquece CEP, município e resultado", "set postal_code = null, municipality_code = null, result = null, checked_at = null" in forget
              and "tg_op = 'DELETE'" in forget and "is distinct from (new.postal_code, new.municipality_code)" in forget))
    r.append(("M3 tentativa tudo ou nada", "(postal_code is null) = (municipality_code is null)" in s and "(postal_code is null) = (checked_at is null)" in s))
    writers = [n for n, (_, bd) in bodies.items() if "'CONFIRMED', postal_code_confirmed_at" in bd]
    r.append(("S8 só svc_finish confirma CEP", writers == ["svc_finish_collector_postal_check"]))
    r.append(("S9 CI-01A e CI-01B-1 intocados", not re.search(r"create or replace|alter table public\.(collector_location|geo_br_municipality|geo_br_federative_unit|network_participation|network_consent\w*)\b|drop (table|function)", s)))
    r.append(("S10 bairro nunca conferido", "neighborhood" not in s))
    for name, sig in INTERNAL.items():
        head = bodies.get(name, ("", ""))[0]
        r.append((f"I1 {name} sem definer", "security definer" not in head and "set search_path = ''" in head))
        for role in ("public", "anon", "authenticated"):
            r.append((f"I2 revoke {role} {name}", f"revoke all on function {sig} from {role};" in s))
        r.append((f"I3 sem grant {name}", f"grant execute on function {sig}" not in s))
    between = bodies.get("network_distance_between", ("", ""))[1]
    r.append(("D1 só elegibilidade calculada", between.count("->> 'status' is distinct from 'ACTIVE'") == 2 and "network_participation" not in between))
    r.append(("D2 exibição só com descoberta aberta", "v_show := public.network_discovery_open() and" in between
              and "'display_band', case when v_show then public.network_distance_band(v_est) end" in between))
    r.append(("D3 nada de coordenada no retorno", not re.search(r"'(latitude|longitude|lat|lon|postal_code)'", between)))
    cls = bodies.get("network_distance_classify", ("", ""))[1]
    r.append(("D4 mesmo município sem zero", re.search(r"if p_code_a = p_code_b then.*?'distance_km', null", cls, re.S) is not None))
    r.append(("D5 sem referência não inventa", "return jsonb_build_object('available', false, 'reason', 'REFERENCE_MISSING');" in cls))
    r.append(("D6 tabela de referência nasce vazia", "insert into public.geo_br_municipality_point" not in s))
    r.append(("D7 centroide dentro do retângulo", "latitude between bbox_min_lat and bbox_max_lat" in s and "longitude between bbox_min_lon and bbox_max_lon" in s))
    r.append(("D8 fonte única declarada", "check (source = 'IBGE_MALHAS_V3_CENTROIDE')" in s))
    r.append(("G8 postcheck interno (V09)", "do $chk$" in s and "network_discovery_open() then" in s))
    r.append(("G9 sem URL/chave (V13)", not re.search(r"https?://|supabase\.co|eyJ[A-Za-z0-9_-]{10,}", sql)))
    r.append(("G10 um comentário de bloco (V11)", sql.count("/*") == 1 and sql.count("*/") == 1 and sql.lstrip().startswith("/*")))
    return r


def checks_constants(sql):
    """Mesmas constantes no SQL e no TypeScript."""
    s = strip_comments(sql)
    ts = open(TS_CORE, encoding="utf-8").read()
    r = []
    r.append(("C1 raio da Terra", "2 * 6371.0088 * asin" in s and "EARTH_RADIUS_KM = 6371.0088" in ts))
    r.append(("C2 limite e janela", re.search(r"interval '24 hours'\) >= 5 then", s) is not None and "POSTAL_CHECK_DAILY_LIMIT = 5" in ts
              and "POSTAL_CHECK_WINDOW_MS = 24 * 3600_000" in ts and "now - t < POSTAL_CHECK_WINDOW_MS" in ts))
    r.append(("C3 nova tentativa", "p_now - p_last_checked_at < interval '6 hours'" in s and "POSTAL_CHECK_RETRY_HOURS = 6" in ts))
    thresholds = re.findall(r"\(p_estimate ->> 'distance_km'\)::numeric < (\d+)", s)
    ts_thr = re.findall(r"if \(d < (\d+)\) return", ts)
    r.append(("C4 limiares das faixas", thresholds == ["25", "50", "100", "250"] and ts_thr == thresholds))
    r.append(("C5 incerteza pela área", "sqrt(p_area_km2 / pi())" in s and "Math.sqrt(areaKm2 / Math.PI)" in ts))
    return r


def single_select(sql):
    s = strip_comments(sql).strip()
    body = re.sub(r"'(?:[^']|'')*'", "''", s)
    return (s.lower().startswith("select") and body.count(";") == 1 and body.endswith(";")
            and not re.search(r"\b(insert|update|delete|alter|create|drop|grant|revoke|truncate)\b", body.lower()))


def checks_gates():
    pre, post = read("CI01B2_PRE_readonly.sql"), read("CI01B2_POST_readonly.sql")
    return [
        ("P1 PRE um SELECT (V12)", single_select(pre)),
        ("P2 POST um SELECT (V12)", single_select(post)),
        ("P3 PRE dependências e descoberta", "'dependencias'" in pre and "'descoberta_fechada'" in pre),
        ("P4 POST serviço só service_role", "'execucao_servico'" in post and "has_function_privilege('service_role'" in post),
        ("P5 POST tabelas fechadas e vazias", "'tabelas_fechadas'" in post and "'tabelas_vazias'" in post),
        ("P6 POST CI-01A/CI-01B-1 intactos", "'titular_intacto'" in post),
    ]


def checks_validation(sql):
    s = strip_comments(sql)
    v = json.load(open(VECTORS, encoding="utf-8"))
    n = len(v["classify"]) + len(v["due"])
    return [
        ("V1 somente leitura primeiro", re.search(r"begin\s+set transaction read only;", s) is not None),
        ("V2 sentinela única e final", s.count("C1COK") == 1 and re.search(r"using errcode = 'C1COK';\s*end\s*\$v\$;\s*$", s) is not None),
        ("V3 sem escrita direta", not re.search(r"\b(insert\s+into|update|delete\s+from)\s+public\.", s)),
        ("V4 todos os vetores no banco", len(re.findall(r"raise exception '5904 FAIL [12]:", s)) == n),
    ]


def checks_edge():
    h = open(os.path.join(EDGE, "handler.ts"), encoding="utf-8").read()
    i = open(os.path.join(EDGE, "index.ts"), encoding="utf-8").read()
    cfg = open(os.path.join(REPO, "supabase", "config.toml"), encoding="utf-8").read()
    return [
        ("F1 titular pelo JWT, nunca pelo corpo", "req.json" not in i and "auth.getUser()" in i and "userIdFromRequest" in h),
        ("F2 RPCs certas", 'admin.rpc("svc_begin_collector_postal_check"' in i and 'admin.rpc("svc_finish_collector_postal_check"' in i),
        ("F3 resposta sem CEP", "postal_code" not in re.sub(r"begin\.postal_code|postal_code\?:", "", h.split("export async function handleConfirmPostalCode")[1]).split("return { status: 200, body: { checked: true")[1].split("}")[0]),
        ("F4 verify_jwt ligado", re.search(r"\[functions\.confirm-collector-postal-code\]\s+enabled = true\s+verify_jwt = true", cfg) is not None),
        ("F5 tempo-limite no ViaCEP", "VIACEP_TIMEOUT_MS" in i and "AbortController" in i),
    ]


def checks_rollback():
    s = strip_comments(read("ROLLBACK_5410.sql"))
    return [
        ("R1 rollback recusa com dados", "raise exception 'ROLLBACK CI-01B-2 recusado" in s),
        ("R2 rollback não toca em 5408/5409", not re.search(r"drop (?!trigger if exists trg_collector_location_forget_postal_check on public\.collector_location)[^;]*(collector_location|network_participation|network_status_for|geo_br_municipality\b)", s)),
        ("R3 rollback em transação", s.strip().startswith("begin;") and s.strip().endswith("commit;")),
    ]


AUTHORIZED_EXCEPTIONS = {5101837}  # CI-01B-2-IBGE-COVERAGE-CORRECTION-01; mudar só por decisão do proprietário


def checks_coverage(build_src, ps_src):
    """Reconciliação por código no gerador e no coletor; exceções explícitas; procedência."""
    import csv as _csv
    r = []
    with open(os.path.join(HERE, "source", "ibge_coverage_exceptions.csv"), encoding="utf-8", newline="") as f:
        exc = [row for row in _csv.DictReader(f)]
    r.append(("K1 exceções = lista autorizada", {int(x["code"]) for x in exc} == AUTHORIZED_EXCEPTIONS
              and len(exc) == len(AUTHORIZED_EXCEPTIONS) and all(x["reason"].strip() for x in exc)))
    for frag, name in [("código excedente (fora da referência)", "excedente"), ("código repetido", "repetido"),
                       ("UF divergente", "UF"), ("centroide fora do Brasil", "Brasil"),
                       ("centroide fora do retângulo do município", "retângulo"), ("valor não finito", "finito"),
                       ("exceção presente na coleta", "exceção presente"), ("ausências não autorizadas", "ausências")]:
        r.append((f"K2 gerador recusa {name}", f'raise CoverageError(f"{frag}' in build_src))
    r.append(("K3 gerador sem modo parcial", "allow_partial" not in build_src and "--allow-partial" not in build_src))
    r.append(("K4 gerador exige relatório de procedência", "rep = verify_report(points, rows, exceptions)" in build_src))
    for frag, name in [('throw "código excedente (fora da referência)', "excedente"), ('throw "código repetido', "repetido"),
                       ('throw "UF divergente', "UF"), ('throw "centroide fora do Brasil', "Brasil"),
                       ('throw "centroide fora do retângulo', "retângulo"), ('throw "exceção presente na coleta', "exceção presente"),
                       ('throw "ausências não autorizadas', "ausências")]:
        r.append((f"K5 coletor recusa {name}", frag in ps_src))
    r.append(("K6 coletor compara com a referência canônica", "ibge_municipios_2026-12-05.csv" in ps_src and "ibge_coverage_exceptions.csv" in ps_src))
    for field in ("source", "endpoint_template", "parameters", "queried_at_utc", "malha_edition", "edition_note", "per_uf",
                  "total", "missing", "excess", "exceptions_accepted", "csv_sha256", "reference_sha256"):
        r.append((f"K7 procedência: {field}", re.search(rf"^\s+{field}\s+=", ps_src, re.M) is not None))
    r.append(("K8 coletor sem contagem fixa", "5571" not in ps_src.replace("5571 ", "")))
    import subprocess
    res = subprocess.run([sys.executable, "-B", "-m", "unittest", "-q", "test_build_ci01b2"], cwd=HERE, capture_output=True, text=True)
    r.append(("K9 testes da reconciliação", res.returncode == 0))
    pts = os.path.join(HERE, "5411_load_ibge_municipality_points.sql")
    if os.path.exists(pts):
        sql = open(pts, encoding="utf-8").read()
        r.append(("K10 5411 sem linha de exceção", all(f"({c}," not in sql for c in AUTHORIZED_EXCEPTIONS)))
    return r


def checks_manifest():
    r = []
    mans = ["CI01B2_MANIFEST.txt", "CI01B2_VALIDATION_MANIFEST.txt"]
    if os.path.exists(os.path.join(HERE, "CI01B2_POINTS_MANIFEST.txt")):
        mans.append("CI01B2_POINTS_MANIFEST.txt")
    for man in mans:
        ok = True
        lines = [ln for ln in read(man).splitlines() if ln.strip() and not ln.startswith("#")]
        for line in lines:
            _, path, h, mode = line.split("|")
            p = os.path.join(HERE, path.split("\\")[-1])
            ok &= os.path.exists(p) and hashlib.sha256(open(p, "rb").read()).hexdigest() == h and mode in ("gate", "write")
        ok &= lines[0].endswith("|gate")
        r.append((f"M1 hashes e gates {man}", ok))
    return r


MUTATIONS = [
    ("5410", "alter table public.collector_postal_check enable row level security;", "", "G3"),
    ("5410", "grant execute on function public.svc_finish_collector_postal_check(uuid, text, integer, text) to service_role;",
     "grant execute on function public.svc_finish_collector_postal_check(uuid, text, integer, text) to authenticated;", "S3"),
    ("5410", "       and l.postal_code = p_postal_code\n", "", "S5"),
    ("5410", "       and l.postal_code_status = 'UNVERIFIED';", "       ;", "S5"),
    ("5410", "revoke all on function public.network_distance_between(uuid, uuid) from authenticated;",
     "grant execute on function public.network_distance_between(uuid, uuid) to authenticated;", "I"),
    ("5410", "  v_show := public.network_discovery_open() and", "  v_show := true and", "D2"),
    ("5410", "      'distance_km', null,", "      'distance_km', 0,", "D4"),
    ("5410", "interval '24 hours') >= 5 then", "interval '24 hours') >= 50 then", "C2"),
    ("5410", "       where p_now - a.t < interval '24 hours') >= 5 then", "       where p_now - a.t <= interval '24 hours') >= 5 then", "L8"),
    ("5410", "                           where now() - a.t < interval '24 hours' order by a.t) || now()", "                           order by a.t) || now()", "S7"),
    ("5410", "  if public.network_status_for(p_user_a) ->> 'status' is distinct from 'ACTIVE'", "  if false", "D1"),
    ("5410", "    and latitude between bbox_min_lat and bbox_max_lat\n", "", "D7"),
    ("5410", "set local lock_timeout = '5s';", "", "G2"),
    ("5410", "check (cardinality(attempts) <= 5 and array_position(attempts, null) is null)", "check (array_position(attempts, null) is null)", "L5"),
    ("5410", "    from public.collector_postal_check c where c.user_id = p_user_id for update;", "    from public.collector_postal_check c where c.user_id = p_user_id;", "L1"),
    ("5410", "     and c.result = 'PENDING'\n", "", "L4"),
    ("5410", "  after delete or update of postal_code, municipality_code on public.collector_location", "  after update of postal_code, municipality_code on public.collector_location", "M1"),
    ("5904", "set transaction read only;", "", "V1"),
    ("build", 'raise CoverageError(f"ausências não autorizadas', 'print(f"ausências não autorizadas', "K2"),
    ("build", 'raise CoverageError(f"código excedente (fora da referência)', 'print(f"código excedente (fora da referência)', "K2"),
    ("build", "        rep = verify_report(points, rows, exceptions)\n", "        rep = {}\n", "K4"),
    ("ps", 'throw "ausências não autorizadas', 'Write-Warning "ausências não autorizadas', "K5"),
    ("ps", "  csv_sha256        = $shaCsv", "  csv_hash = $shaCsv", "K7"),
]


def main():
    s5410, s5904 = read("5410_create_postal_check_and_geo_distance.sql"), read("5904_validate_ci01b2_geo.sql")
    sbuild = read("build_ci01b2.py")
    sps = open(os.path.join(HERE, "source", "Get-IbgeMunicipalityCentroids.ps1"), encoding="utf-8-sig").read()
    results = (checks_5410(s5410) + checks_constants(s5410) + checks_gates() + checks_validation(s5904)
               + checks_edge() + checks_rollback() + checks_manifest() + checks_coverage(sbuild, sps))
    fails = [n for n, ok in results if not ok]
    for n, ok in results:
        print(("PASS " if ok else "FAIL ") + n)
    src = {"5410": s5410, "5904": s5904, "build": sbuild, "ps": sps}
    fn = {"5410": lambda t: checks_5410(t) + checks_constants(t), "5904": checks_validation,
          "build": lambda t: [x for x in checks_coverage(t, sps) if not x[0].startswith("K9")],
          "ps": lambda t: [x for x in checks_coverage(sbuild, t) if not x[0].startswith("K9")]}
    mfail = 0
    for target, old, new, prefix in MUTATIONS:
        if old not in src[target]:
            print(f"MUT-ERRO {prefix}: trecho não encontrado: {old[:50]!r}")
            mfail += 1
            continue
        caught = any(not ok for n, ok in fn[target](src[target].replace(old, new, 1)) if n.startswith(prefix))
        print(("MUT-PASS " if caught else "MUT-FAIL ") + f"{prefix} {old.strip()[:60]!r}")
        mfail += 0 if caught else 1
    print(f"\n{len(results)} verificações, {len(MUTATIONS)} mutações, {len(fails) + mfail} falha(s)")
    sys.exit(1 if fails or mfail else 0)


if __name__ == "__main__":
    main()
