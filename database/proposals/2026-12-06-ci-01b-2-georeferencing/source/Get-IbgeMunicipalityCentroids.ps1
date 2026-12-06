<#
.SYNOPSIS
  CI-01B-2 — coleta o retrato da referência municipal do IBGE (centroide, área e retângulo envolvente)
  para a carga 5411, reconciliando código a código com a referência canônica do MMKYU. Só leitura de
  API pública; não toca no banco.

.DESCRIPTION
  Fonte: IBGE, API de malhas v3, metadados por UF com divisão municipal (sem parâmetro "periodo": a
  API devolve a malha padrão e NÃO informa a edição):
    https://servicodados.ibge.gov.br/api/v3/malhas/estados/{UF}/metadados?intrarregiao=municipio
  Uma chamada por UF (27), com pausa entre elas.

  Reconciliação (CI-01B-2-IBGE-COVERAGE-CORRECTION-01) contra
    database\proposals\2026-12-05-ci-01a-collector-location\source\ibge_municipios_2026-12-05.csv
  e a lista de exceções autorizadas (ibge_coverage_exceptions.csv, nesta pasta). PARA, sem gravar nada,
  se houver: código desconhecido (excedente), código repetido, código fora da UF consultada ou da UF
  da referência, valor não numérico ou não finito, centroide fora do Brasil ou do próprio retângulo,
  área não positiva, exceção presente na coleta, ou ausência que não esteja exatamente na lista.

  Saídas (nesta pasta, UTF-8 sem BOM, LF):
    ibge_centroides_municipios.csv  code,latitude,longitude,area_km2,bbox_*,collected_on — ordenado
    ibge_centroides_relatorio.json  procedência: fonte, URL, parâmetros, data/hora UTC, edição (não
                                    informada), contagem por UF, total, ausentes, excedentes, exceções
                                    aceitas e SHA-256 do CSV e da referência
  Depois: python build_ci01b2.py (gera a 5411) e python static_check_ci01b2.py.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File database\proposals\2026-12-06-ci-01b-2-georeferencing\source\Get-IbgeMunicipalityCentroids.ps1
#>
[CmdletBinding()]
param([int]$PausaMs = 400)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

$inv = [Globalization.CultureInfo]::InvariantCulture
$utf8 = New-Object Text.UTF8Encoding($false)
$ufs = 11,12,13,14,15,16,17,21,22,23,24,25,26,27,28,29,31,32,33,35,41,42,43,50,51,52,53
$urlModelo = 'https://servicodados.ibge.gov.br/api/v3/malhas/estados/{UF}/metadados?intrarregiao=municipio'
$consultaUtc = (Get-Date).ToUniversalTime()
$hoje = $consultaUtc.ToString('yyyy-MM-dd')

$refPath = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\2026-12-05-ci-01a-collector-location\source\ibge_municipios_2026-12-05.csv'))
$excPath = Join-Path $PSScriptRoot 'ibge_coverage_exceptions.csv'

# ---- referência canônica (fonte da 5407) e exceções autorizadas
$ref = @{}
foreach ($r in (Import-Csv -LiteralPath $refPath -Encoding UTF8)) {
  $c = [int]$r.municipio_id
  if ($ref.ContainsKey($c)) { throw "referência com código repetido: $c" }
  $ref[$c] = [int]$r.uf_id
}
$excecoes = @{}
foreach ($e in (Import-Csv -LiteralPath $excPath -Encoding UTF8)) {
  $c = [int]$e.code
  if (-not $ref.ContainsKey($c)) { throw "exceção fora da referência: $c" }
  if ($excecoes.ContainsKey($c)) { throw "exceção repetida: $c" }
  $excecoes[$c] = $e
}

function Num($x, $code, $campo) {
  $d = 0.0
  if (-not [double]::TryParse([string]::Format($inv, '{0}', $x), [Globalization.NumberStyles]::Float, $inv, [ref]$d)) { throw "valor não numérico: $code $campo" }
  if ([double]::IsNaN($d) -or [double]::IsInfinity($d)) { throw "valor não finito: $code $campo" }
  return $d
}
function N([double]$x) { $x.ToString('R', $inv) }

$linhas = New-Object 'System.Collections.Generic.SortedDictionary[int,string]'
$porUf = [ordered]@{}

foreach ($uf in $ufs) {
  $url = $urlModelo.Replace('{UF}', [string]$uf)
  $itens = Invoke-RestMethod -Uri $url -Method Get -TimeoutSec 60
  $n = 0
  foreach ($m in $itens) {
    $code = [int]$m.id
    if ($linhas.ContainsKey($code)) { throw "código repetido: $code" }
    if (-not $ref.ContainsKey($code)) { throw "código excedente (fora da referência): $code" }
    if ([int][math]::Floor($code / 100000) -ne $uf -or $ref[$code] -ne $uf) { throw "UF divergente: $code (consulta $uf)" }
    $lat = Num $m.centroide.latitude $code 'latitude'
    $lon = Num $m.centroide.longitude $code 'longitude'
    $area = Num $m.area.dimensao $code 'area'
    $v = $m.'regiao-limitrofe'
    $la0 = Num $v[0].latitude $code 'bbox'; $la1 = Num $v[1].latitude $code 'bbox'
    $lo0 = Num $v[0].longitude $code 'bbox'; $lo1 = Num $v[1].longitude $code 'bbox'
    $minLat = [math]::Min($la0, $la1); $maxLat = [math]::Max($la0, $la1)
    $minLon = [math]::Min($lo0, $lo1); $maxLon = [math]::Max($lo0, $lo1)
    if ($lat -lt -34 -or $lat -gt 6 -or $lon -lt -74 -or $lon -gt -28) { throw "centroide fora do Brasil: $code" }
    if ($area -le 0) { throw "área inválida: $code" }
    if ($lat -lt $minLat -or $lat -gt $maxLat -or $lon -lt $minLon -or $lon -gt $maxLon) { throw "centroide fora do retângulo: $code" }
    $linhas[$code] = ('{0},{1},{2},{3},{4},{5},{6},{7},{8}' -f $code, (N $lat), (N $lon), (N $area), (N $minLat), (N $maxLat), (N $minLon), (N $maxLon), $hoje)
    $n++
  }
  $porUf[[string]$uf] = $n
  Start-Sleep -Milliseconds $PausaMs
}

# ---- reconciliação integral por código
$presentesExcecao = @($excecoes.Keys | Where-Object { $linhas.ContainsKey($_) } | Sort-Object)
if ($presentesExcecao.Count -gt 0) { throw "exceção presente na coleta (atualizar a lista): $($presentesExcecao -join ', ')" }
$ausentes = @($ref.Keys | Where-Object { -not $linhas.ContainsKey($_) } | Sort-Object)
$autorizadas = @($excecoes.Keys | Sort-Object)
if (($ausentes -join ',') -ne ($autorizadas -join ',')) {
  throw "ausências não autorizadas: ausentes=[$($ausentes -join ', ')] autorizadas=[$($autorizadas -join ', ')]"
}

# ---- gravação: CSV e relatório de procedência
$saida = Join-Path $PSScriptRoot 'ibge_centroides_municipios.csv'
$texto = "code,latitude,longitude,area_km2,bbox_min_lat,bbox_max_lat,bbox_min_lon,bbox_max_lon,collected_on`n" + (($linhas.Values) -join "`n") + "`n"
[IO.File]::WriteAllText($saida, $texto, $utf8)
$shaCsv = (Get-FileHash -LiteralPath $saida -Algorithm SHA256).Hash.ToLowerInvariant()

$relatorio = [ordered]@{
  source            = 'IBGE — API de malhas v3 (servicodados.ibge.gov.br)'
  endpoint_template = $urlModelo
  parameters        = [ordered]@{ intrarregiao = 'municipio'; periodo = 'não informado (padrão da API)' }
  queried_at_utc    = $consultaUtc.ToString('yyyy-MM-ddTHH:mm:ssZ')
  malha_edition     = $null
  edition_note      = 'A API não informa a edição da malha devolvida. Ela pode refletir divisão territorial anterior a desmembramentos recentes (ex.: Sorriso e Nova Ubiratã antes de Boa Esperança do Norte).'
  per_uf            = $porUf
  total             = $linhas.Count
  reference_total   = $ref.Count
  missing           = @($ausentes | ForEach-Object { [ordered]@{ code = $_; name = $excecoes[$_].name; uf = $excecoes[$_].uf } })
  excess            = @()
  exceptions_accepted = @($autorizadas | ForEach-Object { [ordered]@{ code = $_; reason = $excecoes[$_].reason } })
  csv_file          = 'ibge_centroides_municipios.csv'
  csv_sha256        = $shaCsv
  reference_file    = 'database/proposals/2026-12-05-ci-01a-collector-location/source/ibge_municipios_2026-12-05.csv'
  reference_sha256  = (Get-FileHash -LiteralPath $refPath -Algorithm SHA256).Hash.ToLowerInvariant()
  exceptions_sha256 = (Get-FileHash -LiteralPath $excPath -Algorithm SHA256).Hash.ToLowerInvariant()
}
$relPath = Join-Path $PSScriptRoot 'ibge_centroides_relatorio.json'
[IO.File]::WriteAllText($relPath, (($relatorio | ConvertTo-Json -Depth 6) -replace "`r`n", "`n") + "`n", $utf8)

Write-Host ("OK: {0} de {1} localidades; ausências autorizadas: {2}" -f $linhas.Count, $ref.Count, ($autorizadas -join ', '))
Write-Host ("CSV SHA-256: {0}" -f $shaCsv)
Write-Host ("Relatório: {0}" -f $relPath)
