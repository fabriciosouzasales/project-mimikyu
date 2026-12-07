# CI-01B-2 — Reconferência do CEP e fundação da distância aproximada — rodada A

**Estado: PROPOSTA — NÃO EXECUTADA no LIVE.** Implantação só com autorização (STD-005: executor por arquivo). Depende de 5407, 5408 e 5409. Contrato: `docs/domain-modeling/connections/ci-01-collector-profile-contract.md` §16 (RF-CI-GEO-01).

## 1. Conteúdo

| Artefato | O que faz |
|---|---|
| `5410_create_postal_check_and_geo_distance.sql` | `collector_postal_check` (última consulta + janela de 24 h), `geo_br_municipality_point` (vazia), `svc_begin/finish_collector_postal_check` (só `service_role`, compare-and-set), regras puras de distância e de consulta, `network_distance_between` (interna) |
| `CI01B2_PRE_readonly.sql` / `CI01B2_POST_readonly.sql` | gates (um SELECT) |
| `5904_validate_ci01b2_geo.sql` | validação somente leitura, sentinela `C1COK`, 42 verificações |
| `ROLLBACK_5410.sql` | recusa com dados; não toca em 5407/5408/5409 |
| `source/Get-IbgeMunicipalityCentroids.ps1` | coleta o retrato do IBGE (centroide, área, retângulo) para a carga 5411 |
| `build_ci01b2.py` / `static_check_ci01b2.py` | geração determinística (inclui a 5411 quando o retrato existir) e verificação estática |
| `supabase/functions/confirm-collector-postal-code/` | Edge Function da reconferência (não implantada) |

## 2. Implantação controlada (proposta)

| Etapa | Manifesto | Passos | PASS |
|---|---|---|---|
| 1 | `CI01B2_MANIFEST.txt` (sha256 `431e52ed8a320be2dc0955a7aa744e1dc3ab7adee6a31e7ef5dbf7c209978691`) | PRE → 5410 → POST | todos os booleanos true |
| 2 | `CI01B2_VALIDATION_MANIFEST.txt` (executado: sha256 `b8b4cbb66d98ff39c6ed4c460e095b1f5299bc0d8078a889c8142bb38ed0b988`; versão sanitizada no repositório `901949b1…6068`, não executada — §14) | POST → 5904 (antes da 5411 e do deploy da Edge Function: o POST exige as tabelas vazias) | `C1COK: 5904 PASS verificacoes=42` |
| 3 | `CI01B2_POINTS_MANIFEST.txt` (sha256 `f8d8fe83a7217a400f48e1015e76473db5eab8dfe9db4644345339c286e0a292`) | PRE → 5411 → POST | 5.570 pontos; somas de coordenadas, área e retângulo; caso Maceió × Arapiraca; exceção sem ponto e sem distância |
| 4 | — | deploy da Edge Function + `MMKYU_POSTAL_RECHECK=on` | caso real com a conta do proprietário |

## 3. Pendências

- **Retrato do IBGE coletado** pelo proprietário em 2026-12-06T04:26:40Z (§5) e reconciliado; 5411 gerada offline, não executada.
- **Precisão por CEP:** sem fonte validada e licenciada para a V1 (contrato §16.3, decisão D-18).
- **Não executado:** nenhuma linha em PostgreSQL (sem banco local, por regra; LIVE não autorizado).

## 4. Verificação offline (rodada A)

- `python static_check_ci01b2.py`: 99 verificações + 12 mutações na rodada A; versão atual 135 + 17, 0 falhas (§5).
- `web/lib/network/geo-core.test.ts`: 6/6, com os mesmos vetores (`geo-vectors.json`, 34 casos: 10 de distância e 24 de consulta) da 5904.
- `supabase/functions/confirm-collector-postal-code/handler.test.ts`: 6/6 (Node, sem Deno).
- Gerador da 5411: testes de reconciliação em `test_build_ci01b2.py` (§5).

## 5. Coleta do IBGE, reconciliação e exceção (CI-01B-2-IBGE-COVERAGE-CORRECTION-01)

**Regras de reconciliação** (coletor e gerador, código a código, contra a referência canônica `database/proposals/2026-12-05-ci-01a-collector-location/source/ibge_municipios_2026-12-05.csv`, 5.571 localidades): para se houver código desconhecido (excedente), repetido, fora da UF consultada ou da UF da referência, valor não numérico ou não finito, centroide fora do Brasil ou do próprio retângulo, área não positiva, exceção presente na coleta, ou ausência diferente da lista `source/ibge_coverage_exceptions.csv`. Sem contagem fixa, sem modo parcial, sem exceção implícita. O gerador também exige o relatório de procedência com o mesmo hash do CSV.

**Exceção autorizada (única):** `5101837 — Boa Esperança do Norte (MT)`. Ausente da malha devolvida pela API (padrão, sem período). Sem coordenada fabricada nem herdada; a localidade continua no cadastro e na rede; distância indisponível (`REFERENCE_MISSING`); município, região e estado seguem válidos (são códigos, não coordenadas). Para remover: quando a fonte oficial trouxer o município, apagar a linha da lista e coletar de novo (o coletor e o gerador param se a exceção aparecer na coleta).

**Procedência** (`source/ibge_centroides_relatorio.json`):
- Fonte: IBGE, API de malhas v3, `https://servicodados.ibge.gov.br/api/v3/malhas/estados/{UF}/metadados?intrarregiao=municipio`, sem `periodo` (malha padrão da API).
- Consulta: 2026-12-06T04:26:40Z, pelo proprietário. **Edição da malha: não informada pela API.**
- Total coletado 5.570 de 5.571; por UF igual à referência, exceto MT (141 de 142); ausentes = [5101837]; excedentes = nenhum.
- `ibge_centroides_municipios.csv` sha256 `6a2b0b957ba32c583def8f2377cfe89f21e5c7e13992c7777659bc3e9b551cdd`; referência sha256 `85b9ee8d…3d1d`; lista de exceções sha256 `bab6bd94…85d5`.
- **Limitação:** a referência de Sorriso (5107925) e Nova Ubiratã (5106240) pode refletir a divisão anterior à criação de Boa Esperança do Norte; não é necessariamente a malha territorial atual.
- 38 dos 38.990 valores numéricos estão escritos com 17 dígitos (comportamento do formato "R" do PowerShell 5.1, ex.: `-55.681399999999996`); representam exatamente o mesmo número de ponto flutuante do valor publicado (`-55.6814`), sem perda nem alteração.

**5411 (gerada offline, NÃO executada):** 5.570 linhas, nenhuma para a exceção; dentro da transação confere contagem, ausência de ponto da exceção e a soma exata de latitude + longitude arredondadas a 4 casas (`-349241.6064`). PRE/POST próprios, `ROLLBACK_5411.sql` (remove só a referência, nenhum dado de usuário). Hashes: 5411 `3c4f606d…cb3a`, PRE `e3216bb3…7936`, POST `342ca963…7970` (reforçado na §6; a versão `9208efa8…c265` está invalidada), rollback `dc7b1321…e95c`. A 5410 e os manifestos dela não mudaram.

**Verificação:** `python -m unittest test_build_ci01b2` 16/16 (cobertura completa, ausência autorizada e não autorizada, excedente, repetido, coordenada inválida e não finita, fora do retângulo, fora do Brasil, UF divergente, coleta parcial, exceção removida após atualização da fonte, relatório divergente, 5411 sem linha da exceção); `python static_check_ci01b2.py` 135 verificações + 17 mutações, 0 falhas.

## 6. Correções pós-auditoria (CI-01B-2-PREDEPLOY-CORRECTION-01)

Parecer independente STD-005: PASS COM RESSALVAS (0 P0/P1). Corrigidos P2-1 a P2-4; P2-5 (tamanho da 5411, ~713 KB; falha seria atômica) e P2-6 (finish que falha depois da consulta) **aceitos** — o P2-6 fica coberto pela reserva: a tentativa já foi contada e, sem resultado em 5 min, vale como indisponível.

- **C1 — limite rígido (P2-1):** `svc_begin_collector_postal_check` passa a ser VOLATILE e **reserva** a tentativa: trava a localização e a linha de controle do titular (mesma ordem na `svc_finish`), decide com a janela vista sob trava e conta a tentativa (`result = 'PENDING'`) antes da consulta externa. Máximo de 5 tentativas em 24 h (**janela fixa nesta versão; substituída pela janela móvel na §7**). Chamada concorrente durante uma reserva recebe `IN_PROGRESS` sem consumir cota; reserva sem resultado há mais de 5 min conta como indisponível (nova tentativa após 6 h). Falha antes da reserva (begin com erro) não consome cota: a transação é desfeita. `svc_finish` só grava o resultado da reserva pendente com os mesmos valores (`NO_RESERVATION` caso contrário) e não mexe na contagem.
- **C2 — minimização (P2-2):** gatilho `trg_collector_location_forget_postal_check` (AFTER DELETE ou UPDATE de CEP/município em `collector_location`) apaga CEP, município, resultado e data da tentativa; fica só a janela de contagem, sem dado de localização (o limite não é contornado apagando e recriando a localização). Nova localização começa sem tentativa associada. A 5408 não é redefinida; sair da rede (5409) não mexe nisso. Rollback da 5410 só recusa se houver tentativa com CEP guardado.
- **C3 — 5904 (P2-3):** as asserções de motivo e de booleanos usam `is distinct from` (nulo ou ausente falha). Vetores de reserva (+5) → **35 verificações**.
- **C4 — POST da 5411 (P2-4):** além de contagem, exceção sem ponto e soma das coordenadas: códigos íntegros (UF), soma exata da área (3 casas) e dos quatro limites do retângulo (4 casas), **caso Maceió × Arapiraca lido da tabela** (esperado 104,985 km e incerteza 23,222 km, calculados por haversine com R = 6371,0088 km sobre as coordenadas da própria coleta; tolerância ±0,5 km) e **referência ausente para 5101837** pela mesma função de distância.
- **Inalterados:** 5411 (`3c4f606d…cb3a`), PRE da 5411, rollback da 5411, coleta e relatório do IBGE, lista de exceções, 5409.
- **Hashes desta rodada: SUPERADOS pela §7** (5410 `db618370…`, POST `0b546d87…`, 5904 `3595b8e1…`, ROLLBACK_5410 `f5e8a0d0…` não são mais vigentes; o POST da 5411 `342ca963…` continua vigente).
- **Invalidados:** `CI01B2_MANIFEST.txt` `eace6c81…de56a`, `CI01B2_VALIDATION_MANIFEST.txt` `0d3ceacd…91c2`, `CI01B2_POINTS_MANIFEST.txt` `8b5b0888…0806`.
- **Verificação:** static check 145 + 21 mutações, 0 falhas; reconciliação 19/19; TS 1610/1610 (inclui modelo da reserva serializada: a sexta tentativa é negada); Edge Function 6/6. **Concorrência real, gatilho e reserva não foram provados em PostgreSQL** (sem banco local): pendentes da homologação.

## 7. Janela móvel de 24 h (CI-01B-2-ROLLING-WINDOW-CORRECTION-01)

Reconferência independente das correções da §6: PASS COM RESSALVAS, com um P2 — a janela era **fixa** (contada a partir da 1ª tentativa, até 9 consultas em 24 h móveis). Decisão do proprietário: alternativa B, **janela móvel**.

- **Regra:** no máximo **5 tentativas autorizadas por titular em qualquer intervalo móvel de 24 h**. Na decisão contam só as tentativas iniciadas há **menos** de 24 h (`p_now - t < interval '24 hours'`); uma tentativa com exatamente 24 h já não conta. Ex.: 1 em t0 e 4 em t0 + 23h55 → em t0 + 24h só a primeira expira e cabe **uma** nova tentativa.
- **Representação:** `collector_postal_check.attempts timestamptz[]` (instantes das tentativas, no máximo 5 por restrição da tabela, sem nulos), no lugar de `window_started_at`/`window_count`. A reserva poda os instantes com 24 h ou mais (mesma regra da decisão) e acrescenta o de agora; nenhum job é necessário — instantes antigos nunca entram na conta e são descartados na próxima reserva. Sem CEP ou município na janela.
- **Inalterado:** reserva atômica sob as mesmas travas (localização → controle), `IN_PROGRESS` por 5 min, reserva sem resultado e indisponibilidade com nova tentativa em 6 h, `svc_finish` vinculado à reserva pendente, gatilho de esquecimento (apaga CEP, município e resultado; mantém só os instantes), privilégios, Edge Function, 5411, POST da 5411, coleta e exceção 5101837, 5409.
- **5904:** vetores da janela móvel (24 casos de consulta, incluindo o limite exato de 24 h, 23h59, 23h55, tentativas distribuídas, tudo expirado e localização recriada) e as duas asserções de `distance_km` agora nulo-seguras → **42 verificações**.
- **Hashes vigentes:** `CI01B2_MANIFEST.txt` `431e52ed8a320be2dc0955a7aa744e1dc3ab7adee6a31e7ef5dbf7c209978691`; `CI01B2_VALIDATION_MANIFEST.txt` `b8b4cbb66d98ff39c6ed4c460e095b1f5299bc0d8078a889c8142bb38ed0b988` (executado no Gate 2; substituído no repositório pela versão sanitizada, §14); `CI01B2_POINTS_MANIFEST.txt` `f8d8fe83a7217a400f48e1015e76473db5eab8dfe9db4644345339c286e0a292` (inalterado); 5410 `96477db4dced65d56819ca8dab234ab1c274976c33fbf968b7e199ded9f61dfd`; 5904 `6d98a6213254eabc7f2155101749feb4b8022b27b5c9da865eb76e2cd7ddc2d1` (executada; sanitizada `65f4c3da…`, §14); PRE `9bf51872e1d9ffe60ec508858ee9ef406e25200cae85e6e5e73fbc3cfcfefcdf` (inalterado); POST `4046f16c9f5d7a9e145bcecf4bde28c37745a1fd56917e3511e3775001c885d0`; ROLLBACK_5410 `7c82b9af6820275fd5d0aecc03213cd14e67fd3ce86b824cb2a9f4111df970ff`.
- **Invalidados:** `CI01B2_MANIFEST.txt` `a6869fb8…0328` e `CI01B2_VALIDATION_MANIFEST.txt` `1e90f813…574a` (e os da rodada anterior, §6).
- **Verificação:** static check 147 + 23 mutações, 0 falhas; reconciliação 19/19; TS 1616/1616 (inclui o modelo t0 / t0 + 23h55 / t0 + 24h, sexta tentativa negada, reserva em andamento e falha do ViaCEP); Edge Function 6/6. **Concorrência real, reserva e gatilho não foram provados em PostgreSQL** (sem banco local): pendentes da homologação.

## 8. Retenção e preparação do Gate 1 (CI-01B-2-GATE1-PREPARATION-01)

- **Retenção (P2-2, opção 1 aprovada):** até 5 instantes de tentativa por titular, sem CEP nem município; vencidos (24 h ou mais) não contam, mas só são removidos fisicamente na próxima reserva ou na exclusão da conta — não há eliminação automática após 24 h. CEP, município e resultado somem na hora ao apagar ou alterar a localização. Reavaliar com a política de privacidade antes da abertura pública da rede. Sem mudança de SQL nem de manifestos.
- **Preflight do Gate 1:** projeto `qjfutqujxrbzgrtkpgkg`; `CI01B2_MANIFEST.txt` = `431e52ed…8691`; PRE, 5410 e POST conferem com o manifesto e com a regeneração; sem trava `lock-431e52ed…` (nunca executado); 5409 intacta; 5408 e 5409 implantadas pelo papel `postgres` (mesmo papel do executor), logo o gatilho roda com o dono das tabelas novas. A ausência da 5410 no LIVE e a descoberta fechada são conferidas pelo próprio PRE.

## 9. Gate 1 — 5410 no LIVE

- Execução `run-20261206T160644Z` (executor v1.4, papel `postgres`, CLI `supabase@3.2.0`), 2026-12-06 16:06:44–16:07:00 UTC, manifesto `CI01B2_MANIFEST.txt` `431e52ed8a320be2dc0955a7aa744e1dc3ab7adee6a31e7ef5dbf7c209978691`.
- PRE exit 0, gate PASS (objetos ausentes, dependências, service_role, descoberta fechada, pode criar); 5410 (`96477db4…`) exit 0; POST exit 0, gate PASS (11 booleanos true: tabelas com RLS, fechadas e vazias, serviço seguro e só para service_role, internas sem clientes, gatilho de esquecimento ativo, descoberta fechada, funções do titular intactas).
- **Resultado: Gate 1 PASS.** Sem desvio. Pendentes, cada um com autorização: Gate 2 (5904, antes da 5411), Gate da 5411, deploy da Edge Function, `MMKYU_POSTAL_RECHECK=on`; cópia canônica da 5410 no fechamento.

## 10. Gate 2 — validação 5904 no LIVE

- Execução `run-20261206T160936Z` (executor v1.4, papel `postgres`, CLI `supabase@3.2.0`), 2026-12-06 16:09:36–16:09:44 UTC, manifesto `CI01B2_VALIDATION_MANIFEST.txt` `b8b4cbb66d98ff39c6ed4c460e095b1f5299bc0d8078a889c8142bb38ed0b988`.
- POST exit 0, gate PASS (11 booleanos true, tabelas vazias); 5904 (`6d98a621…`) exit 1 com `ERROR: C1COK: 5904 PASS verificacoes=42` — sentinela esperada; transação somente leitura desfeita pela própria exceção; nenhum rollback complementar.
- **Resultado: Gate 2 PASS.** Demonstrado no banco: regras de distância (10 casos), política de consulta com janela móvel e reserva (24 casos), serviço com titular fictício (sem localização: nada reservado nem gravado; argumentos inválidos recusados), distância entre titulares não participantes sem exibição, privilégios e descoberta fechada. **Não demonstrado** (pendente de homologação): reserva e gravação reais, gatilho de esquecimento, concorrência e Edge Function.

## 11. Gate 3 — carga 5411 no LIVE

- Execução `run-20261206T161231Z` (executor v1.4, papel `postgres`, CLI `supabase@3.2.0`), 2026-12-06 16:12:31–16:12:46 UTC, manifesto `CI01B2_POINTS_MANIFEST.txt` `f8d8fe83a7217a400f48e1015e76473db5eab8dfe9db4644345339c286e0a292`.
- PRE exit 0, gate PASS (5410 instalada, referência vazia, 5.571 municípios, descoberta fechada); 5411 (`3c4f606d…cb3a`, ~713 KB, arquivo único) exit 0; POST exit 0, gate PASS: contagem 5.570, códigos íntegros, somas de coordenadas, área e retângulos, fonte única, exceção 5101837 sem ponto e com referência ausente, caso Maceió × Arapiraca dentro da tolerância (104,985 km / 23,222 km ± 0,5 km), tabela fechada a clientes, descoberta fechada.
- **Resultado: Gate 3 PASS.** Sem desvio. Limitação: a referência é municipal (estimativa entre localidades, não distância entre residências; mesma cidade nunca vira distância numérica).
- Pendentes, cada um com autorização: deploy da Edge Function `confirm-collector-postal-code`; `MMKYU_POSTAL_RECHECK=on` com publicação da web; homologação comportamental; cópias canônicas da 5410 e da 5411 e commit no fechamento.

## 12. Gate 4 — Edge Function `confirm-collector-postal-code` no LIVE

- **Procedimento:** deploy pela CLI do Supabase (`npx supabase@3.2.0 functions deploy confirm-collector-postal-code --project-ref qjfutqujxrbzgrtkpgkg`), executado pelo proprietário com o `supabase/config.toml` do repositório (só esta função; `verify_jwt = true`). Uma tentativa anterior pelo conector do Supabase falhou na validação de parâmetros antes do envio; confirmado em seguida que nada havia sido implantado.
- **Publicado:** id `528ad509-afa9-4a6a-90cf-a280a5b5bd52`, versão 1, ACTIVE, `verify_jwt = true`, `ezbr_sha256` `f63a6a16cf2b116754ecbbe2ce7acbcea07af82f34fcc7d66ae5db3ce4f29bb3`, criada em 2026-12-06 (timestamp 1796573783865). Arquivos publicados (`index.ts`, `handler.ts`, `deno.json`) com conteúdo igual ao do repositório (sha256 locais: index `eece0b30…`, handler `dc05d497…`, deno.json `4f886e33…`).
- **Outras funções:** as 14 já existentes mantêm versão e data de atualização.
- **Sem login:** `POST` sem credencial devolve **401** (conferido pelo proprietário com `curl.exe`); nada é consultado nem gravado.
- **Segurança revisada antes do deploy:** titular só pelo JWT (`auth.getUser()`), sem id no corpo; `service_role` só no ambiente da função; respostas sem CEP, coordenadas, credenciais ou dados de terceiros; nenhum log; recusas da reserva repassadas como `checked: false` + motivo; ViaCEP com tempo-limite e indisponibilidade tratada; mesmo modelo de autenticação das funções de importação já em produção (`verify_jwt = true` + `SUPABASE_ANON_KEY` + JWT do usuário).
- **Inalterado:** `MMKYU_POSTAL_RECHECK` não definido em nenhum ambiente conhecido e o gatilho da web ainda não publicado (só local), logo a função não é chamada pela aplicação; descoberta fechada (Gates 1–3).
- **Resultado: Gate 4 PASS.** Observação: os comentários de cabeçalho de `index.ts`/`handler.ts` ainda dizem "Não implantada" e "5 consultas em 24 h" (sem efeito no comportamento); atualizar junto com o próximo ajuste de código, não isoladamente.

## 13. Publicação inativa (CI-01B-2-GATE5A-INACTIVE-WEB-RELEASE-01)

- **Estado:** Gates 1–4 PASS; **reconferência automática desativada** (`MMKYU_POSTAL_RECHECK` ausente = desligada: `saveLocationAction` não chama a função nem consome tentativa); **homologação real pendente**. Distância municipal só como capacidade interna (descoberta fechada); mesmo município sem estimativa em km; exceção `5101837` preservada; D-18 pendente.
- **Cópias canônicas** (bytes idênticos aos executados): `database/schema/5410_create_postal_check_and_geo_distance.sql` `96477db4dced65d56819ca8dab234ab1c274976c33fbf968b7e199ded9f61dfd`; `database/schema/5411_load_ibge_municipality_points.sql` `3c4f606df8de5523631ecefceafcbd629ba4bdbc46024e910fd55a07987ecb3a`. 5904 e artefatos de gate permanecem só neste pacote.
- **Edge Function:** os comentários de cabeçalho de `index.ts` e `handler.ts` foram atualizados no repositório (sem mudança de código); a versão publicada (v1, `ezbr_sha256` `f63a6a16…9bb3`) difere do repositório **só nesses comentários**. Sem novo deploy (desnecessário).

## 14. Sanitização de dado pessoal nos casos de teste (CI-01B-2-GATE5A-INACTIVE-WEB-RELEASE-01)

- **Motivo:** os casos de teste da reconferência usavam, por engano do agente, o CEP real do proprietário (e CEPs vizinhos derivados dele). O valor não é reproduzido aqui. Ele nunca entrou no histórico do git.
- **Correção (decisão do proprietário):** substituído por CEPs públicos e neutros da Av. Paulista (`01310100`, `01310000`, `01310101`–`01310107`; e `0131010` como CEP inválido de 7 dígitos) em `web/lib/network/geo-vectors.json`, `web/lib/network/geo-core.test.ts`, `supabase/functions/confirm-collector-postal-code/handler.test.ts` e `build_ci01b2.py`; a 5904 e o manifesto de validação foram regenerados a partir deles. A semântica dos casos é a mesma (igualdade e diferença entre os CEPs preservadas; o inválido continua com 7 dígitos); o município de referência dos casos não mudou.
- **Artefato HISTÓRICO (executado no LIVE):** Gate 2 `run-20261206T160936Z`, manifesto `CI01B2_VALIDATION_MANIFEST.txt` `b8b4cbb66d98ff39c6ed4c460e095b1f5299bc0d8078a889c8142bb38ed0b988`, 5904 `6d98a6213254eabc7f2155101749feb4b8022b27b5c9da865eb76e2cd7ddc2d1`, sentinela `C1COK: 5904 PASS verificacoes=42`. Esse arquivo **não é versionado** (continha o dado pessoal); a prova da execução é o hash, o identificador e o registro do executor fora do repositório.
- **Artefato SANITIZADO (versionado, NÃO executado no LIVE):** 5904 `65f4c3da8a73e525e5358cd4040e3e1cdda6623beb7acd074cb9f587c6a81fe9`, manifesto `901949b1cdd78640a0fdac9c508ecc8f57b5bde4dce9725d55160b4703e76068`. Difere do executado **só nos literais de CEP dos casos de teste**; mesma estrutura e mesmas 42 verificações. Não deve ser apresentado como o arquivo executado; uma eventual reexecução exige autorização própria.
- **Inalterados:** 5410, 5411, PRE/POST da 5410, artefatos da 5411, dados do IBGE e lista de exceções; manifestos `431e52ed…8691` (5410) e `f8d8fe83…a292` (5411).
- **Verificação:** busca em todos os arquivos do repositório (exceto `.git`, `node_modules` e `.next`) sem ocorrência do CEP; static check 147 + 23, 0 falhas; reconciliação 19/19; testes da distância e da Edge Function 12/12.

## 15. Preparação da homologação (CI-01B-2-GATE5B-HOMOLOGATION-PREP-01) — PLANO, NADA EXECUTADO

- **Retrato somente leitura:** `homologation/CI01B2_HOMOLOG_STATE_readonly.sql` `d94a043332d4f8a573120f715b0cd8eb66e042941acd5296a0477f1692d43ee6`, manifestos `homologation/CI01B2_HOMOLOG_BEFORE_MANIFEST.txt` `6a8ec4560735b231624fe361406d741c7717fd6282bae2384dae9139284c1590` e `homologation/CI01B2_HOMOLOG_AFTER_MANIFEST.txt` `424f00d41cffa86fe39a310924bad7d1daac5b5518b327a1d2158ee4e7e908e3` (um SELECT, modo gate; dois manifestos porque a trava do executor é por manifesto). Devolve só contagens e invariantes (limite de 5 em 24 h, nenhum CEP sem localização, descoberta fechada, 5.570 pontos); nenhum CEP, município, id ou token. Rodar antes e depois de cada passo, cada vez com autorização.
- **Gate 5B-B (preparado em CI-01B-2-GATE5B-B-CONTROLLED-TEST-01):** inspeção confirmou que salvar valores idênticos percorre o caminho previsto — o servidor consulta o ViaCEP uma vez, `set_my_collector_location` não altera a linha (`where … is distinct from`) nem o status, o trigger de esquecimento não dispara e `after()` chama a função **uma** vez por envio (botão desabilitado durante o salvamento; o formulário não consulta o CEP já salvo). A UI não mostra o status de confirmação: o estado antes/depois vem do retrato agregado. Resultado registrado abaixo só depois da execução.
- **Grupo A (não invasivo, já coberto):** 5904 (42 verificações), testes `geo-core` e handler (12), static check 147 + 23, chamada sem login → 401, flag ausente na Production.
- **Grupo B (uma consulta real, 1 tentativa):** titular, app local (`npm run dev`) com `MMKYU_POSTAL_RECHECK=on` só no `.env.local`, salvar a localização **sem alterar valores**; nenhum token copiado. Production segue desligada.
- **Grupo C (limite, concorrência, troca/exclusão de localização, ViaCEP indisponível):** só com conta de teste dedicada criada pelo proprietário, autorização TEST específica (STD-005 §6) e limpeza verificada.
- **Gate 5C (religar a reconferência na Production):** B e C com PASS, retrato antes/depois coerente, logs da função sem 5xx inesperado e sem CEP, conta de teste removida, desligamento = remover a variável e publicar de novo.

## 16. Gate 5B-B — primeira reconferência autenticada (PASS, 2026-12-06)

- **Execução:** proprietário, conta própria, app local com `MMKYU_POSTAL_RECHECK=on` só no `web/.env.local`; localização salva uma vez sem alterar valores; variável removida depois (conferido: ausente no `.env.local`). Production não foi alterada; a ausência da variável lá foi confirmada pelo proprietário antes da rodada e **deve ser reconferida antes de qualquer ativação**.
- **Retratos (somente leitura, executor STD-005):** ANTES `run-20261206T174951Z` (manifesto `6a8ec456…1590`, PASS); DEPOIS `run-20261206T180534Z` (manifesto `424f00d4…08e3`, PASS); SQL `d94a0433…3ee6` nos dois.

| Indicador | ANTES | DEPOIS |
|---|---|---|
| localizações / confirmadas | 1 / 0 | 1 / 1 |
| controles / com tentativa | 0 / 0 | 1 / 1 |
| tentativas em 24 h / máximo | 0 / 0 | 1 / 1 |
| resultados | — | CONFIRMED: 1 |
| limite respeitado · sem CEP órfão · descoberta fechada · 5.570 pontos | true | true |
| participações | 0 | 0 |

- **Chamada real (logs da Edge Function, só horário, método, status e versão):** uma única invocação desde a implantação, `POST 200` em 2026-12-06 18:04:24 UTC, v1, 1.282 ms; nenhum erro; a URL registrada não contém CEP; a função não grava logs próprios.
- **Provado no LIVE:** identificação pelo JWT, reserva (UNVERIFIED → tentativa contada), consulta ao ViaCEP, conclusão e confirmação por compare-and-set (UNVERIFIED → CONFIRMED), sem alterar a localização.
- **Limites da evidência:** o retrato é agregado (vale para o titular porque havia uma única localização); a preservação dos campos da localização é garantida pelo código (`where … is distinct from`), não comparada campo a campo; só o caminho feliz foi exercido. A conta do proprietário, agora CONFIRMED, não serve mais para os casos do 5B-C.

## 17. Gate 5B-C — plano de homologação crítica (PREPARADO, revisado em CI-01B-2-GATE5B-C-PLAN-REVIEW-01; NÃO EXECUTADO)

**Escopo LIVE reduzido:** pela interface, a função só é chamada quando o ViaCEP acabou de confirmar o mesmo município no salvamento. MISMATCH, NOT_FOUND e UNAVAILABLE só ocorreriam se o ViaCEP mudasse entre as duas consultas; provocá-los exigiria chamar a função com token copiado (proibido). Ficam **cobertos por teste, sem prova LIVE**; o mesmo vale para a expiração de PENDING (exige falha entre reserva e conclusão).

**Achado da revisão — exclusão da conta:** o cadastro cria `inventory` automaticamente (gatilho `on_auth_user_created_inventory`, 5002) e `inventory.owner_user_id` usa `on delete restrict` (5000). Excluir a conta TEST pelo painel **falharia**. A limpeza do 5B-C passa a ser a remoção da localização; a conta TEST fica dormente (perfil e inventário vazios, controle só com instantes). Excluí-la exige pacote próprio, fora deste gate. Fora do escopo, registrado como pendência: hoje nenhuma conta com inventário pode ser excluída sem intervenção no banco.

| # | Cenário | Evidência existente | Prova LIVE | Critério de PASS |
|---|---|---|---|---|
| 1 | Limite de 5 na janela móvel | 5904 (política, 6ª negada, apagar/recriar mantém o limite); modelo `geo-core` | R1–R6 | S2: tentativas TEST = 5 e `max_tentativas_24h` = 5; R6 chega à função e não reserva |
| 2 | Concorrência | modelo; trava `FOR UPDATE` (static check) | R2 em duas abas | S1: tentativas TEST = 4 (o par conta 1); sobreposição real só pelos logs — sem sobreposição, "sem duplicidade" PASS e contenção real PENDENTE |
| 3 | Exclusão apaga o CEP do controle | 5904 só confere privilégio | D1 (controle tem CEP4) | S1: `controles` = base + 1, `controles_com_tentativa` = base, `sem_cep_orfao` |
| 4 | Exclusão/recriação não zera a cota | 5904 (política) | D1 → R5 → R6 | S2: R5 conta (5ª); R6 negada |
| 5 | Troca de CEP apaga o CEP do controle | idem 3 | R6 (troca com limite atingido: nada repõe) | S2: `controles_com_tentativa` = base; localização TEST não confirmada |
| 6 | Limpeza | — | D2 | S3: localizações = base; controle TEST só com instantes; `sem_cep_orfao` |
| 7 | PENDING, MISMATCH, NOT_FOUND, UNAVAILABLE | handler.test, 5904 | não | coberto por teste, sem prova LIVE |

**Sequência (conta TEST em janela anônima ou perfil separado; app local com `MMKYU_POSTAL_RECHECK=on` só no `.env.local`, servidor reiniciado depois de editar; ≥ 10 s entre passos; anotar o minuto UTC de cada passo):**

1. S0.
2. Conferir na sessão TEST que Configurações → Localização está vazia (senão STOP: sessão errada).
3. R1: cadastrar CEP1.
4. R2: abrir Editar nas duas abas, digitar CEP2 nas duas, esperar a conferência, clicar Salvar na A e na B em até 1 s.
5. R3: CEP3. R4: CEP4.
6. D1: Remover localização.
7. S1. Divergência → STOP.
8. R5: cadastrar CEP5. R6: trocar para CEP6.
9. S2. Divergência → STOP.
10. Remover a flag, parar o servidor. D2: Remover localização.
11. S3. Leitura dos logs da função (método, status, duração, horário).

**Orçamento:** 6 a 7 chamadas à função (R2 pode gerar 1 ou 2); **5 reservas**; até 5 consultas ao ViaCEP pela função (mais as do próprio salvamento). Nenhuma repetição: passo que falhar não é refeito.

**Valores esperados** (`o` = tentativas do proprietário na janela, lidas no S0; não atravessar 2026-12-07 18:04 UTC entre S0 e S3, quando `o` cai de 1 para 0):

| | localizações | confirmadas | controles | com tentativa | tentativas 24 h | máx. |
|---|---|---|---|---|---|---|
| S0 | 1 | 1 | 1 | 1 | o | o |
| S1 | 1 | 1 | 2 | 1 | o + 4 | 4 |
| S2 | 2 | 1 | 2 | 1 | o + 5 | 5 |
| S3 | 1 | 1 | 2 | 1 | o + 5 | 5 |

Em todos: `limite_respeitado`, `sem_cep_orfao`, `descoberta_fechada`, `referencia_municipal` true e `participacoes` = 0.

**Retratos (mesmo SQL `d94a0433…3ee6`, um manifesto por execução):** S0 `4618df0b327766391259d9762cd9942614a04d8eef8542eb50b7ccf218c086e0`; S1 `06f2b9ddc3275045f3b90e1d500d2df1813a9ac7e316640734826a9a4320849b`; S2 `4f6cb9b0a32742299891f3dd197e8d121c60b23e8f74bbea18ebef79c5fa9701`; S3 `271d6c2cabd38a09adce416c6173aea0c0bfd9ad76b9b865d717a1bba2c94ed9`; SX (reserva, só após STOP) `90cc397bf76d371db16d0fab801a87bc79e35b73fc637a23f5a7b5f54b010624`.

**Conta TEST (criada pelo proprietário):** e-mail sob controle do proprietário, fora do repositório; nome de usuário e exibição não pessoais; usada em sessão separada da conta real; 6 CEPs públicos de um mesmo município, conferidos pela busca do formulário; só ações de localização — nenhuma carta, coleção, contêiner, favorito, desejo ou participação na Rede. Não é identidade TEST da barreira da V1-13 (`identidades_teste` permanece 0); a autorização segue o modelo do STD-005 §6 (identidades, janela, roteiro).

**STOP (remover a flag, parar o servidor, não repetir, retrato SX):** gate reprovado; retrato diferente do esperado; qualquer 401 ou 5xx nos logs; localização pré-existente na sessão TEST; mais de 7 chamadas; CEP em qualquer saída; ação feita na conta errada.

## 18. Encerramento da conta TEST (CI-01B-2-GATE5B-C-TEST-ACCOUNT-CLOSEOUT-01) — ANÁLISE, NADA EXECUTADO

**Decisão do proprietário:** nenhuma conta TEST é criada no LIVE sem procedimento de encerramento seguro e verificável; conta dormente não é limpeza.

**Bloqueio (leitura do esquema):** todo cadastro cria `user_profile` (`handle_new_user`, 1020; `on delete cascade`) e `inventory` (`on_auth_user_created_inventory`, 5002). `inventory.owner_user_id` é `on delete restrict` (5000): excluir a conta falha enquanto o inventário existir. O inventário, por sua vez, só é removível sem `physical_card` e `storage_container` (`restrict`); `internal.f1_*` cai em cascata. Também impedem a exclusão (`restrict`): `collection`, `collection_master_set_scope`, `bulk_operation`, `collection_creation_request`, `collection_master_set_finish`, `storage_container_creation_request`. O resto cai em cascata ou vira nulo. Vale para **qualquer** conta, inclusive reais. O único roteiro existente é o da F1-A1 (README §"Eliminação": remover exemplares → remover inventário → cascata), sem pacote executável para a conta.

**Alternativas:** A (encerramento administrativo, transação única) — recomendada; B (identidade existente) — não há identidade de homologação registrada (`identidades_teste` = 0) e contas de terceiros não podem ser usadas; C (fora do LIVE) — vedada pela regra de não usar banco descartável; D (dormente) — só como contingência após falha de A, com prazo de 7 dias, antes de qualquer ativação da captura da F1, responsável o proprietário.

**Procedimento A (pacote próprio, rodada A antes de criar a conta):** conta TEST com nome de usuário fixo e não pessoal (`homolog_ci01b2`), que é o identificador do pacote — sem id ou e-mail no repositório. PRE (gate): exatamente uma conta com esse nome, criada na janela autorizada, sem papel administrativo, fora da barreira da V1-13, sem localização (D2 feito), sem participação, zero linhas nas tabelas `restrict` e em `physical_card`, `storage_container` e `internal.f1_*` do seu inventário; base do proprietário intacta. WRITE (uma transação): repete as guardas com trava, remove o inventário e a conta em `auth.users`, confere uma linha em cada, e varre pelo catálogo **toda** chave estrangeira para `auth.users` e `inventory` sem resíduo daquele titular; qualquer falha desfaz tudo. POST (gate): nome ausente, nenhum inventário ou controle sem titular, contas = PRE − 1, localização e controle do proprietário intactos, descoberta fechada, barreira CLOSED. Falha parcial não existe (transação única); falha total → STOP, conta dormente sob D, novo diagnóstico.

**Impacto no 5B-C:** sequência e contagens inalteradas; manifestos S0–S3/SX continuam válidos (mesmo SQL, nenhum executado). Fluxo final: … D2 → S3 → encerramento (PRE → WRITE → POST). A conta TEST visita só Configurações (evita criar dados fora da localização).

## 19. Pacote de encerramento da conta TEST (A01 + CORRECTION-01 + FINAL-CORRECTION-01) — NADA EXECUTADO

Pasta `homologation/closeout/`. Procedimento **excepcional e limitado ao Gate 5B-C**: não é mecanismo de exclusão de contas. Rastreabilidade: 1ª auditoria independente (A01) FAIL — P1-1, P2-1 a P2-6, P3 → `CI-01B-2-GATE5B-C-CLOSEOUT-CORRECTION-01`; 2ª auditoria (`…-REAUDIT-02`) PASS-WITH-CONDITIONS — N1 (static check não cobria defeitos semânticos do gerador, 14 de 18 mutações novas passavam) e N2 (recuperação podia registrar ROLLBACK prematuro), P2; N3–N6 P3 → `CI-01B-2-GATE5B-C-CLOSEOUT-FINAL-CORRECTION-01` corrige N1, N2 e N3; N4–N6 permanecem P3. Aguarda checagem final independente.

**Exclusão em `auth.users`:** a documentação do Supabase admite excluir usuários diretamente (SQL) ou pelo painel/Admin API; falha se a conta for dona de objetos no Storage; o JWT emitido continua válido até expirar; a exclusão por SQL não gera registro em `auth.audit_log_entries`. Pelo painel falharia (inventário `restrict`) e não seria atômica; por isso SQL numa transação única pelo executor STD-005.

**Identificação inequívoca, sem dado pessoal no repositório:** marcador `homolog_ci01b2` (único e imutável por gatilho) + impressão digital SHA-256 do UUID devolvida pelo IDENT + o UUID que o proprietário copia do painel, informado ao `bind` sem eco e sem gravação (o bind para se a impressão divergir) + janela de criação (máx. 7 dias, conferida contra o instante devolvido pelo IDENT) + fecho de dependências igual ao do IDENT. PRE e WRITE revalidam; o WRITE sob trava (perfil → conta → inventário) e `select … into strict`.

**Fecho de dependências (P1-1, P2-3):** consulta recursiva no catálogo a partir de `auth.users` e `public.inventory`, seguindo só arestas CASCADE (as demais são folhas), com ciclos detectados e chaves compostas; inclui os gatilhos de usuário com evento DELETE nas tabelas que a exclusão remove. O IDENT devolve a lista (nomes de tabela/coluna) e a impressão MD5 (ordem `C`); o bind exige **toda** entrada na `ALLOWLIST` versionada (cada uma justificada; esquema `auth` por lista fechada de tabelas do GoTrue) e recalcula a impressão; o PRE e o WRITE exigem a mesma impressão. Aresta, tabela `auth` ou gatilho novo → STOP e emenda auditada da lista. No WRITE, cada caminho do fecho é contado a partir do titular (junções por todas as colunas da chave); só arestas PROPRIOS podem ter linhas (perfil, inventário, controle do CEP e as tabelas de autenticação do GoTrue). Derivado das migrations: 36 arestas públicas/internas, 3 de 2ª camada (`binder_activity_item`, `collection_membership_epoch`, `network_consent`), 3 gatilhos de exclusão.

**Contrato:**

| Etapa | O que faz | Resultado possível |
|---|---|---|
| IDENT (gate) | candidato único, impressão, instantes de criação e último login, fecho, 15 guardas (inclui Storage completo e sessões), 3 invariantes globais, visibilidade total (superusuário ou BYPASSRLS), leitura de todas as tabelas do fecho e das guardas, privilégios | PASS ou STOP (nada muda) |
| bind (local) | valida a saída do IDENT, a lista, a janela, a saída declarada da sessão TEST; gera `bound/` (fora do git): PRE/WRITE/POST, manifestos CLOSE e VERIFY_1/VERIFY_2, `BIND_RECORD.json` (hashes, janela, impressões; sem UUID) | arquivos ou STOP |
| PRE (gate) | tudo do IDENT + impressão autorizada + janela + tokens expirados (`now() ≥ saída + validade do JWT + 5 min`) + fecho igual; devolve `outros_md5` e `fecho_md5` | PASS ou STOP (nada muda) |
| WRITE (transação `REPEATABLE READ`) | confere modelo, isolamento, visibilidade, tokens → trava → revalida identidade, fecho, guardas e invariantes → varre todos os caminhos → captura contas e estado dos demais titulares → remove inventário (id + titular) e conta (id), uma linha cada → resíduo zero nas arestas diretas e direto, invariantes → contas = antes − 1 e estado dos demais **idêntico no mesmo instantâneo** | COMMIT ou ROLLBACK integral |
| POST (gate) | ausência da conta e de qualquer resíduo (perfil, inventário, controle, localização, sessões, Storage), invariantes globais; o executor compara `outros_md5`/`fecho_md5` com o PRE | evidência; **não desfaz nada** |

**Estados do resultado e recuperação (P2-1, P2-6; N2 da 2ª auditoria; texto final em CI-01B-2-GATE5B-C-CLOSEOUT-PREFLIGHT-01):**

Regra: o resultado do WRITE só é conhecido quando o executor recebeu a resposta do banco. Qualquer outro caso é **COMMIT INDETERMINADO** — a CLI pode cair enquanto o servidor continua (até o `statement_timeout` de 120 s) e confirma. Nunca repetir o WRITE; nunca presumir ROLLBACK por perda de conexão.

| Estado | Como se reconhece | Conduta |
|---|---|---|
| ROLLBACK comprovado | `run.json` presente, WRITE com saída diferente de 0 **e** a mensagem `CLOSEOUT STOP: …` recebida do banco (exceção do próprio bloco, anterior ao `commit`), POST não executado | nada foi gravado; diagnóstico; nova tentativa só com novo bind, nova autorização e manifesto novo |
| COMMIT confirmado | WRITE `exit 0` (`CLOSEOUT OK`) e POST PASS | encerramento concluído |
| COMMIT confirmado com POST reprovado ou não executado (caso C) | WRITE `exit 0`; POST com `titular_ausente = true` e outra chave falsa, `outros_md5` diferente, erro, ou POST não executado | exclusão confirmada pela resposta do banco; rodar VERIFY_1 (somente leitura) para registrar o estado; diagnóstico; nunca repetir o WRITE |
| COMMIT INDETERMINADO | executor interrompido; `run.json` ausente; WRITE com erro que **não** seja `CLOSEOUT STOP` (rede, timeout, conexão encerrada, erro no COMMIT) | procedimento de término abaixo; até ele concluir, o estado é INCONCLUSIVO |

**Procedimento de término (só para COMMIT INDETERMINADO), nesta ordem, tudo somente leitura:**

1. Aguardar **≥ 5 min** — precaução, não prova de término.
2. Prova local: nenhum processo remanescente da execução (`npx`, `node`, `supabase`) no Gerenciador de Tarefas do proprietário.
3. Prova no banco: **ATIVIDADE_1** (`CLOSEOUT_ACTIVITY_readonly.sql`, manifesto `CLOSEOUT_ACTIVITY_1_MANIFEST.txt`) com PASS — `atividade_visivel` (superusuário ou `pg_read_all_stats`), `sem_consulta_oculta` e `sem_backend_do_write` (nenhum backend com o texto do WRITE em **qualquer** estado, inclusive `idle in transaction`). Os marcadores procurados estão nos primeiros 1024 bytes do WRITE (título do cabeçalho e `do $closeout$`).
4. Sinal auxiliar, quando acessível: os logs do painel (Postgres) no horário da execução. Não é exigido; se não houver registro, a decisão segue os passos 2–3.
5. **VERIFY_1** (somente leitura) depois das provas 2–3.
6. Aguardar mais ≥ 5 min; **ATIVIDADE_2** (PASS) e **VERIFY_2**.

| Leitura | Classificação |
|---|---|
| VERIFY com `titular_ausente`, `marcador_livre` e todos os resíduos verdadeiros (em qualquer das duas leituras, desde que a seguinte não contradiga) | **exclusão concluída** (COMMIT), com evidência documental incompleta da execução |
| Caso A — VERIFY_1 com a conta presente e VERIFY_2 com a conta ausente e sem resíduos | **exclusão concluída** (o WRITE terminou entre as leituras); registrar |
| Caso B — VERIFY_1 com a conta ausente e VERIFY_2 com a conta presente | **anomalia — STOP**; diagnóstico administrativo; nada é executado |
| Caso D — VERIFY_1 e VERIFY_2 com conta e inventário presentes, **com** provas 2 e 3 (ATIVIDADE_1 e ATIVIDADE_2 PASS e nenhum processo local) | **ROLLBACK comprovado** (a transação original terminou sem confirmar) |
| Caso D sem prova de término — conta e inventário presentes, mas falta a prova 2 ou alguma ATIVIDADE não deu PASS (`atividade_visivel` falso, consulta oculta, backend do WRITE encontrado, ou erro) | **INCONCLUSIVO**; diagnóstico administrativo; nada é executado |
| qualquer outra combinação (conta ausente com resíduo, inventário ausente com conta presente, erro no VERIFY) | **INCONCLUSIVO / anomalia**: parar; diagnóstico administrativo |

Limitação: os logs da API de gerenciamento do Supabase (por onde a CLI executa) não estão acessíveis ao projeto; a prova de término no banco é a ATIVIDADE. Sem ela, nunca ROLLBACK. Se o WRITE for disparado de novo por engano: a trava do manifesto CLOSE impede a reexecução; com manifesto novo, o PRE reprova (marcador ausente ou impressão divergente) e o próprio WRITE para em `conta TEST ausente ou ambigua`.

**Sondagem prévia do LIVE (antes de criar a conta TEST).** v1 (`CLOSEOUT_PROBE_readonly.sql` `5b5251ba…db51`, manifesto `e7267ac0…5019`) **executada** em `run-20261207T012121Z`: **STOP**, mantida intacta como evidência histórica. Achados (defeitos do pacote, não do LIVE): (1) exigia a barreira 5389 CLOSED, mas OPEN é o estado canônico da V1-13 desde 2026-11-27 (G5) — o executor força CLOSED/0 nas chaves `barreira`/`identidades_teste`, então os gates passaram a usar `barreira_5389_modo`/`identidades_5389` informativas (precedente F1-A1, G-V02); a conta TEST continua obrigatoriamente fora da barreira (`fora_da_barreira` e aresta ZERO) e a descoberta da Rede, obrigatoriamente fechada; (2) `collection_master_set_scope` foi aposentada pela 5197 e saiu da lista, da guarda `sem_colecoes` e das colunas exigidas (`collection_master_set_finish` segue guardada); (3) 13 dependências do catálogo LIVE não inventariadas (o inventário lia só `database/schema/`; estavam em `database/migrations/`, em `proposals/` ou no GoTrue) entraram na lista, **todas ZERO**: `auth.mfa_recovery_code_sets` (2), `auth.mfa_recovery_codes`, `auth.oauth_authorizations`, `auth.oauth_consents`, `auth.scim_users` (SET NULL), `auth.webauthn_challenges`, `auth.webauthn_credentials`, `public.pokedex_species_favorite`, `public.pricing_admin_action_log`/`pricing_manual_price`/`pricing_refresh_policy` (SET NULL), `public.v1_13_barrier_identity`. Lista PROPRIOS inalterada (10 entradas, congelada no static check). Positivos já observados: `papel_bypassrls = sim`, `visibilidade_total`, `pode_excluir_conta`, `catalogo_visivel`, `fecho_legivel`, `raiz_simples`, `marcador_disponivel`, `marcador_nao_reservado`, `f1_sem_captura_ativa` verdadeiros; 58 arestas no fecho.

**Sondagem v2 (`CLOSEOUT_PROBE_2_readonly.sql`, `build_probe.py`; não executada):** mesmo conteúdo da v1 com as três correções. Um SELECT somente leitura, sem parâmetro, sem depender da conta; só booleanos, contagens e nomes técnicos. Confere papel (`papel_superusuario`/`papel_bypassrls` como texto; `visibilidade_total`), `pode_excluir_conta`, catálogo visível, fecho legível e com raiz simples, **fecho real × lista** (`fecho_autorizado`, `fecho_minimo`, `fecho_fora_da_lista`, `lista_nao_presente`, `fecho_md5`), tabelas `auth.oauth*`/`webauthn*`, colunas usadas pelos modelos, leitura das tabelas, marcador livre e não reservado, mais de uma conta, captura F1 inativa, barreira 5389 (informativa), descoberta fechada.

| Resultado | Critério | Leitura |
|---|---|---|
| **PASS** | gate aprovado (todos os booleanos verdadeiros; `executor = postgres`) | nenhuma incompatibilidade conhecida |
| **STOP** | falso em `visibilidade_total`, `pode_excluir_conta`, `fecho_autorizado` (ver `fecho_fora_da_lista`), `fecho_minimo`, `colunas_presentes` (ver `colunas_ausentes`), `marcador_disponivel`, `marcador_nao_reservado`, `mais_de_uma_conta`, `f1_sem_captura_ativa` ou `descoberta_fechada` | impedimento concreto: não criar a conta |
| **INCONCLUSIVE** | falso em `catalogo_visivel`, `fecho_legivel`, `tabelas_legiveis` (ver `tabelas_sem_leitura`), `raiz_simples`; ou erro de execução | requisito não verificável: não criar a conta |

Informativos: `barreira_5389_modo`, `identidades_5389`, `papel_*`, `fecho_arestas`, `fecho_md5`, `lista_nao_presente`, `auth_tabelas_oauth_webauthn`.

PASS **não** comprova: compilação dos modelos de encerramento, DELETE real em `auth.users`, atomicidade e rollback efetivos, ausência de corrida, viabilidade futura se o catálogo mudar, nem o encerramento depois de ativada a captura F1. Verificação estática: `static_check_probe.py` — 54 verificações e 13 mutações, 0 falhas (somente leitura pela regra do executor, booleanos nunca nulos, barreira informativa e descoberta obrigatória, sem a tabela aposentada, lista autorizada idêntica à do pacote, nenhum dado de titular, sondagem v1 e pacote de encerramento intactos por hash). Hashes: sondagem v2 `52652d4b38cba0a3eacfd3b8bf23947e0c463ba2e9b55d86558d604fb55fae4a`, manifesto v2 `6bc46883532e51a519f42b2c0809ad08c54183fc70ebf6e0ac6924a70ace9f30`; atividade `b1a6dfb77452d8a7e1d0ea932221a7afc29be9e28aa3152a9acd5fa32f852d40`, manifestos 1 `78e88bf87de0e36f5f6d00e431deb1c1ea0b36e77ee6bc038977f191976029cc` e 2 `69bfdddef01edab690ea0158855a36272205c425cfa834cf5655957662e34eda`; `build_probe.py` `06dd2854774ba0155b001f16c0a8838ee9c6aefd2005821a25529b13d9f7be18`, `static_check_probe.py` `3bd683c911c53c76e70c2591d782c6419370250e4cf3863fe6d85fca1f3fc4c1`.

**Storage e concorrência (P2-5):** objetos, buckets e uploads multipartes não têm chave estrangeira para a conta; uma trava de linha não impede a criação concorrente, e repetir a consulta não fecha a janela. Mitigação: a conta TEST não usa Storage; a sessão TEST sai (logout) antes do IDENT; o IDENT, o PRE e o WRITE exigem zero sessões; o PRE e o WRITE exigem `now() ≥ saída declarada + validade do JWT (padrão 60 min, conferir no painel) + 5 min`, quando nenhum token da conta é mais aceito; o POST e o VERIFY conferem Storage residual. **Risco residual:** a saída é declarada pelo proprietário (o banco só confirma sessões zero e o último login anterior a ela); se a validade do JWT for maior que a informada, a janela reabre. Condição operacional da autorização: informar a validade real do JWT.

**Verificação offline:** `static_check_closeout.py` — 215 verificações e 71 mutações, 0 falhas (inclui barreira 5389 informativa, descoberta obrigatória, tabela aposentada ausente, lista PROPRIOS congelada e as 13 novas arestas como ZERO). Contra defeitos no próprio gerador (N1): **instantâneo auditado** (sha256) do DECLARE e de cada seção 0–8 do WRITE e de cada gate, escrito no static check e independente do gerador; linhas críticas escritas à mão (constantes iguais aos marcadores, laço interno da varredura, as duas raízes, varredura posterior, resíduo direto); proibição de `exception when`, `continue`, `exit`, `return`, `goto`, `commit`/`rollback` dentro do bloco; atribuições só em `v_sql`, `v_prev`, `v_caminhos` e uma vez em `v_contas`/`v_outros` (seção 5). As 14 mutações da 2ª auditoria, as 7 da 1ª e as anteriores são detectadas. Mudança legítima do WRITE ou dos gates exige atualizar o instantâneo na mesma rodada, com auditoria. N3: a chave do gatilho inclui `tgtype` e a função (esquema.nome); o corpo da função continua fora (P3). `test_build_closeout.py` — 12 testes, OK (inclui barreira 5389 OPEN aceita, gatilho recriado com outro tipo ou outra função → STOP no bind). Testes são textuais/estruturais e do gerador em Python; **não há demonstração comportamental em PostgreSQL**. **Não realizado:** validação de sintaxe e compilação PostgreSQL (sem parser nem banco local). **Só por inspeção:** estrutura transacional, `REPEATABLE READ`, travas, proteção das dependências e restrições de exclusão, procedimento de recuperação. **Não comprovado por execução:** compilação PostgreSQL; atomicidade e rollback reais; privilégio efetivo do papel no LIVE (a sondagem só lê os atributos); exclusão em `auth.users`; comportamento real da CLI quando interrompida; o fecho real no catálogo LIVE (até a sondagem). A primeira execução do IDENT pode exigir emenda da lista (especialmente `auth.oauth_*`/`webauthn_*`), por desenho.

**Lugar no Gate 5B-C:** S0 → R1 → R2 → R3 → R4 → D1 → S1 → R5 → R6 → S2 → D2 → S3 → logout da sessão TEST → IDENT → bind → (aguardar o "não antes de") → CLOSE (PRE → WRITE → POST). Manifestos S0–S3/SX inalterados.

**Hashes (sha256):** IDENT `d782b73e91f2cca9c6d6841dbd6ea943856b82c0f9879afc6d26dff825016b06`, manifesto IDENT `49ce851c6c85a4193ea0354b03fe4837f414c28b7cc8fd137820de3e63c4dcf0`, PRE `349ced1be2fb001f00f57ec7c82b1843b858a0701cb8cdc77a3fe5afb0c12d59`, WRITE `bbef9aa815c15fb35ba819677c79e963b35e0345aff5e2c1307c1ed140ca2797` (só a seção 3 mudou: guarda `sem_colecoes` sem a tabela aposentada), POST `ebcbebefe9f82dfd50dfb639cb9c4f23240e8f927c89e4801b4c3ea3824117bc`, gerador `a4ae0b8284c7d7df6ab83e3ec224d71984a5e4a247f5f4ef1800db85af36e884`, static check `cd8736267ce3b1fd0f6b2ff1a121a0ade5d96a9d594aefefa095399fb03239f1`, testes `04660fefa0f15462b9edb6fb6a5ae508aab9ffe264dabbafa0a4b297658594f9`.

**Pendências independentes (registradas, não implementadas):**
- **P1 — Encerramento de conta do colecionador:** requisito para o lançamento público; remoção segura (exemplares, contêineres, coleções, solicitações, histórico F1 com motivo `ACCOUNT_DELETION`, inventário, conta), preservação de terceiros, retenções legalmente justificadas documentadas, registro de auditoria da exclusão, revogação de tokens, evidência de resíduo zero, idempotência.
- **Privacidade — dado pessoal em migration versionada:** o cabeçalho de `database/schema/5002_create_inventory_provisioning_and_backfill.sql` contém e-mail e identificadores de uma pessoa usada em teste de 2026-08-31 (não reproduzidos aqui). Procedimento futuro, com autorização própria: inventariar ocorrências na árvore e no histórico (`git log -S`), verificar visibilidade do repositório remoto e cópias, decidir a forma de saneamento (a migration é registro histórico do executado) e só então avaliar reescrita de histórico.

## 20. Encerramento do CI-01B-2 e ativação controlada (CI-01B-2-CLOSEOUT-AND-ACTIVATION-PREP-01, decisão do proprietário)

**Decisões:** Gate 5B-B PASS é a homologação funcional suficiente; o **Gate 5B-C não será executado no LIVE** (dispensado por proporcionalidade). Os artefatos das §15–§19 (retratos S0–S3/SX, pacote de encerramento da conta TEST, sondagens v1/v2, ATIVIDADE) ficam como **histórico técnico**: nunca executados (exceto a sondagem v1, STOP) e **não** constituem funcionalidade homologada. A exclusão de contas vira o item **P1 — Encerramento de conta do colecionador**, anterior ao lançamento público, que reaproveitará esse material. Descoberta e participação na Rede seguem desativadas (`network_discovery_open()` = false; sem interface de adesão).

**Riscos aceitos (conhecidos, de baixo impacto, monitorados pela ativação):**

| # | Risco | Evidência que existe | Impacto se ocorrer |
|---|---|---|---|
| 1 | concorrência real (duas chamadas simultâneas) não exercida no LIVE | trava `FOR UPDATE`, modelo da reserva, 5904 | no máximo uma consulta extra ao ViaCEP; nunca confirmação indevida (compare-and-set) |
| 2 | limite de 5 e janela móvel não exercidos em linha real | 5904 (vetores da política), modelo `geo-core` | consultas a mais ou a menos para um titular; retrato mostra `limite_respeitado` |
| 3 | esquecimento do CEP na troca/exclusão não exercido em linha real | definição do gatilho, privilégios na 5904 | CEP antigo retido no controle; retrato mostra `sem_cep_orfao` |
| 4 | MISMATCH, NOT_FOUND, UNAVAILABLE e expiração de PENDING só em testes | handler.test, 5904 | resultado não confirmado; nada é gravado na localização |
| 5 | instantes das tentativas retidos após excluir a localização | decisão P2-2 (opção 1) | só horários, sem CEP; removidos na próxima reserva ou com a conta |
| 6 | contas não podem ser excluídas sem intervenção no banco | `inventory` com `on delete restrict` | P1 independente, antes do lançamento público |
| 7 | dependência do ViaCEP (disponibilidade e limites de uso) | timeout de 8 s, falha não bloqueia o salvamento | CEP fica não confirmado; nova tentativa depois de 6 h |
| 8 | dívida documental: migrations fora de `database/schema/`, 5389 só em `proposals/`, CLAUDE.md ainda diz barreira "CLOSED por padrão", dado pessoal no cabeçalho da 5002 | registrado nas §18–§19 | nenhum efeito funcional; saneamento em rodada própria |

**Procedimento de ativação controlada de `MMKYU_POSTAL_RECHECK` (Production):** reutiliza o SQL de retrato somente leitura `CI01B2_HOMOLOG_STATE_readonly.sql` (`d94a0433…3ee6`) com os manifestos já preparados e nunca executados (trava por manifesto; mesmo SQL): **T0** `CI01B2_HOMOLOG_C_S0_MANIFEST.txt` `4618df0b327766391259d9762cd9942614a04d8eef8542eb50b7ccf218c086e0`, **T+24 h** `CI01B2_HOMOLOG_C_S1_MANIFEST.txt` `06f2b9ddc3275045f3b90e1d500d2df1813a9ac7e316640734826a9a4320849b`, **T+7 d** `CI01B2_HOMOLOG_C_S2_MANIFEST.txt` `4f6cb9b0a32742299891f3dd197e8d121c60b23e8f74bbea18ebef79c5fa9701`, **reserva** `CI01B2_HOMOLOG_C_SX_MANIFEST.txt` `90cc397bf76d371db16d0fab801a87bc79e35b73fc637a23f5a7b5f54b010624` (os cabeçalhos citam o 5B-C por histórico; o conteúdo é o retrato agregado).

1. **T0, antes de ligar:** retrato T0 com PASS (todos os booleanos verdadeiros; registrar `localizacoes`, `localizacoes_confirmadas`, `controles`, `tentativas_24h`).
2. **Ligar:** Vercel → Project → Settings → Environment Variables → `MMKYU_POSTAL_RECHECK` = `on`, **somente Production** → Redeploy da última produção (sem mudança de código) → deploy Ready.
3. **Verificação inicial (D0):** logs da Edge Function `confirm-collector-postal-code` (método, status, horário; sem corpo): nenhum 5xx; chamadas só a partir de salvamentos reais. Nenhuma chamada forçada, nenhuma conta de teste.
4. **T+24 h:** retrato T+24 h com PASS e logs do período.
5. **T+7 d:** retrato T+7 d com PASS e logs do período → ativação considerada estável; registrar no log.

O monitoramento de 24 h e 7 d pode correr **em paralelo ao CI-01B-3**. Ausência de chamadas no período (nenhum colecionador salvou localização elegível) **não** é homologação operacional completa: registra-se como "sem tráfego", e a observação continua até haver chamadas reais.

**Desligar imediatamente** (remover a variável em Production e Redeploy, minutos; sem SQL, sem rollback de dados — confirmações já gravadas foram conferidas contra o ViaCEP e continuam válidas) se ocorrer: qualquer booleano falso no retrato (`limite_respeitado`, `sem_cep_orfao`, `descoberta_fechada`, `referencia_municipal`); `max_tentativas_24h` > 5; qualquer 500, ou 503 repetido (mais de 3 em 24 h); `participacoes` > 0 sem adesão publicada; relato de colecionador sobre salvamento da localização. Depois de desligar: retrato de reserva e diagnóstico.

