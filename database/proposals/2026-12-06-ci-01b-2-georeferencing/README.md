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
