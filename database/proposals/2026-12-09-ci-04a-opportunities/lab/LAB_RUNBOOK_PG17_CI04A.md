# CI-04a — Roteiro de validação dinâmica em laboratório PostgreSQL 17

**Versão 4 (2026-12-09, `CI-04a-LAB-SAFETY-CLOSEOUT-01`). Estado: PREPARADO, NÃO EXECUTADO.**

- Execução só por Fabrício, na própria máquina, com autorização específica de cada etapa.
- A etapa L1 (metadado de esquema do LIVE) continua em **HOLD**.
- Versões anteriores (preservadas nos pacotes congelados):
  - v1 em `CI-04a-A01-v1.1-INDEPENDENT-AUDIT.zip` (`66a5b3a4…585868`);
  - v2 em `CI-04a-LAB-HARDENING-01-INDEPENDENT-AUDIT.zip` (`b3c50200…2b53`);
  - v3 em `CI-04a-LAB-READINESS-02-INDEPENDENT-AUDIT.zip` (`b7b8759c…c5a9`).
- Mudanças da v4:
  - **LAB-04 (propriedade do banco):** o banco só é considerado desta execução depois de `CREATE DATABASE` com sucesso, de gravar o marcador aleatório da execução e de ler OID + marcador na mesma sessão. O L8 só remove um `mmkyu_lab_ci04a` com esse marcador (e esse OID). Um banco de terceiros, pré-existente, criado em concorrência ou sem marcador é sempre PRESERVADO.
  - **LAB-05 (identidade da instância):** endereço local não basta.
    - `L0_instancia` compara `system_identifier` e início do postmaster com os valores lidos DENTRO do container por `docker exec`, um canal independente da porta TCP.
    - Depois disso, toda sessão administrativa e de teste (inclusive cada sessão paralela da concorrência) começa por uma guarda que repete essa conferência; as sessões de teste conferem também o marcador do banco.
    - `localhost` é recusado por ser ambíguo.
- Mudanças da v3:
  - **LAB-01:** varredura obrigatória do metadado (`lab/l1_metadata_scan.py`), com armazenamento e descarte definidos (§3–§5);
  - **LAB-02:** gates com esquema obrigatório de chaves e tipos (`lab/lab_gate_check.py`);
  - **LAB-03:** L0–L8 conduzidos por `lab/run_lab.sh`, com parada obrigatória em qualquer falha e limpeza controlada (§6). Os comandos manuais da v2 deixam de ser o caminho de execução.

## 0. Escopo

| Item | Valor |
|---|---|
| Objetivo | Produzir evidência PostgreSQL 17 da 5422 v1.1 antes de qualquer implantação: gates PRE/POST, harness 5909 (C4MOK 44/44), ausência de resíduo, concorrência real S0–S4 e rollback. |
| Banco | **Exatamente `mmkyu_lab_ci04a`**, criado do zero por esta execução e marcado com `ci04a-lab-run:<32 hex>` (comentário do banco). A base administrativa `postgres` só é usada para identidade, versão, existência, `create`, `comment` e `drop database` desse nome. Um `mmkyu_lab_ci04a` sem o marcador desta execução nunca é removido. |
| Instância | **Exatamente a do container `ci04a-lab`**, identificada por `system_identifier` + início do postmaster (§5.2). Qualquer outra, inclusive outro PostgreSQL local na mesma porta ou atrás de redirecionamento, é recusada. |
| Dados | **Sintéticos** (`lab/L2_synthetic_reference.sql`). Nenhuma linha do LIVE: nenhum colecionador, consentimento, localização, documento real ou credencial. |
| Fora do escopo | LIVE (exceto o metadado da §3, em HOLD), publicação do `WISHLIST_MATCHING`, abertura da descoberta, interface, CI-03 e CI-04b. |

## 1. Inventário de dependências

| # | Dependência | Origem | Conferência |
|---|---|---|---|
| D1 | Docker no Windows do Fabrício | host | `docker version` |
| D2 | Imagem `supabase/postgres:17.6.1.147` (PG 17.6; esquemas `auth` e `extensions`; papéis `anon`, `authenticated` e `service_role`) | Docker Hub | `docker image inspect` (registrar o digest) |
| D3 | Container **novo** `ci04a-lab`, porta só em loopback (`127.0.0.1:55433`), bind `C:\b12-pg17\ci04a` → `/work` | host | `docker port ci04a-lab` mostra só 127.0.0.1 |
| D4 | No ambiente do condutor: `psql` 17, `bash`, GNU `coreutils` (`timeout`, `date +%s%N`, `sha256sum`), `procps` (`ps`), `awk` | imagem | o próprio condutor recusa se faltar |
| D5 | **`python3` ≥ 3.8 no MESMO ambiente do condutor** (o veredito de cada gate é obrigatório). Se a imagem não tiver `python3`, o condutor roda num ambiente que tenha `psql` 17 e `python3` e acesse `127.0.0.1:55433`. | host ou container | o condutor recusa se faltar |
| D6 | Pacote CI-04a extraído **do ZIP auditado** | ZIP | `L0_sha256sum` e `L0_sums_hash` |
| D7 | Esquema compatível com o LIVE: metadado mínimo M1–M4 (§3) | LIVE, somente leitura | **HOLD**: autorização própria; `L1_varredura` |
| D8 | Dados de referência sintéticos | `lab/L2_synthetic_reference.sql` | `L2_check` + `L2_gate` |

### 1.1 Dados sintéticos: compatibilidade com os testes

| Quem lê | O que exige | Coberto por (seed) | Conferido em (gate `l2`) |
|---|---|---|---|
| PRE / POST | escala M:1…DMG:6; 3 documentos da Rede publicados; `WISHLIST_MATCHING` não publicado; descoberta fechada | `card_condition`; documentos `LAB1` | `escala_condicao`, `documentos_rede_publicados`, `wishlist_matching_nao_publicado`, `descoberta_fechada` |
| Harness 5909 F.1 | POKEMON, pt-BR, en, STANDARD, categoria POKEMON e uma carta existente; UF com 2 regiões imediatas, região com 2 municípios com ponto e uma segunda UF; GENERAL_TERMS e PRIVACY_POLICY publicados | catálogo mínimo, geografia fictícia `Lab …`, documentos da plataforma `LAB1` | `catalogo_minimo`, `geografia_f1`, `documentos_plataforma_publicados` |
| Harness / C1 (usuários) | `auth.users` com as colunas usadas e os gatilhos de cadastro | M2 | `colunas_auth_users`, `gatilhos_auth_users` |
| C1 / concorrência | `auth.users` vazio; nenhum dado de colecionador | banco novo | `sem_usuarios`, `sem_dados_de_colecionador`, `sem_fixture_residual` |

## 2. Operações que exigem permissão elevada

| Operação | Onde | Permissão | Por quê |
|---|---|---|---|
| Criar e remover o container, a porta e o bind | host | administrador do Docker | infraestrutura |
| `create`/`drop database mmkyu_lab_ci04a` | container | superusuário `postgres` local | banco descartável |
| Carga de M1/M2 (gatilhos em `auth.users`, funções SECURITY DEFINER), seed, harness, C1/C9 | container | superusuário `postgres` local | DDL em `auth`; escrita em `auth.users` |
| `pg_locks`/`pg_stat_activity` de outras sessões (S0) | container | superusuário ou `pg_read_all_stats` | observar o bloqueio real |
| **Metadado do LIVE (§3)** | LIVE | credencial somente leitura, informada por Fabrício via stdin | **HOLD**, autorização própria |

A senha local fica só em `~/.pgpass`. O condutor e o roteiro de concorrência recusam `PGPASSWORD`.

## 3. Metadado de produção: necessidade, campos mínimos e riscos (LAB-01; HOLD)

**Necessidade e ausência de alternativa sintética.**
- A 5422 depende de objetos do esquema vivo:
  - `network_status_for`, `network_effective_reach`, `network_distance_*`, `platform_age_*`;
  - `trade_availability`, `inventory`, `user_age_profile`, RLS e grants;
  - os gatilhos de cadastro em `auth.users`.
- Os PRE/POST comparam essas estruturas.
- Não há caminho comprovado de reconstrução a partir do repositório: PR-01 está pendente e `database/README.md` diz que os arquivos não são uma sequência aplicável.
- Stubs escritos à mão não provam compatibilidade.
- O `data.sql` local é antigo e contém dados: **não usar**.

**Campos mínimos (somente metadado):**

| Item | Arquivo | Comando (somente leitura) |
|---|---|---|
| M1 | `live_schema_public.sql` | `pg_dump --schema-only --schema=public --no-owner --no-publications --no-subscriptions --no-security-labels --no-tablespaces` |
| M2 | `auth_users_triggers.sql` | `select pg_get_triggerdef(oid) \|\| ';' from pg_trigger where tgrelid = 'auth.users'::regclass and not tgisinternal` |
| M3 | `extensions.txt` | `select extname \|\| '\|' \|\| extversion \|\| '\|' \|\| extnamespace::regnamespace from pg_extension` |
| M4 | `server_version_num.txt` | `show server_version_num` |

**`--schema-only` não garante ausência de segredo.** O DDL pode carregar:
- literais em corpo de função, default, policy ou comentário: URL de webhook, token, chave de API, e-mail de administrador, UUID de usuário fixo;
- parâmetros de função (`SET app.x = '…'`), `set_config`, chamadas a `vault`/`pgsodium`, `cron.schedule` e `net.http_*`;
- papéis com senha, servidores FDW, user mappings, assinaturas e publicações (estes são excluídos pelas opções, mas mesmo assim são verificados).

Por isso o metadado só é usado depois da varredura obrigatória (`lab/l1_metadata_scan.py`, passo `L1_varredura` do condutor).

| Classe | O que detecta | Efeito |
|---|---|---|
| **BLOQUEIO** | `COPY`, `INSERT INTO`, `setval`, fim de COPY; meta-comandos psql (exceto `\restrict`/`\unrestrict`); `CREATE/ALTER ROLE`, `PASSWORD '…'`; servidor FDW, user mapping, assinatura, publicação, `CONNECTION '…'`, `dblink_connect`; `ALTER DATABASE`/`SYSTEM`; visão materializada `WITH DATA`; objeto criado fora de `public`; JWT; chaves conhecidas (`sk_live`, `sb_secret`, `sbp_`, `ghp_`, AWS, Slack), chave privada PEM, URL com credencial, `Bearer`; M2 fora da forma `CREATE TRIGGER … ON auth.users … EXECUTE FUNCTION …;`; M3 fora de `nome\|versão\|esquema`; M4 diferente de 17xxxx; arquivo inesperado na pasta; **pasta dentro de um repositório git** | código 2 → STOP, sem aceite possível |
| **REVISÃO** | URL `http(s)`, e-mail, UUID literal, IP, literal opaco com 40+ caracteres, parâmetro com `key/secret/token/pass/jwt`, `vault`/`pgsodium`, `cron.*`, `net.http_*` | código 1 → STOP até Fabrício aceitar **cada item por id**, com justificativa, num arquivo de aceites **fora** da pasta do metadado (`LAB_L1_ACCEPT`) |
| **ESTRUTURA** | arquivo ausente, M1 sem `CREATE TABLE public.*`, M2 sem os 3 gatilhos de cadastro | código 3 → STOP |

O relatório `L1_scan.json` traz sha256, tamanho e linhas de cada arquivo, mais os achados com o valor **mascarado** (4 caracteres + comprimento). Nenhum valor encontrado é impresso por inteiro. O relatório fica nas evidências; o metadado, não.

> **A varredura não substitui a inspeção nem a autorização específica da exportação.** Ela detecta padrões conhecidos; não prova ausência de dado sensível em forma não prevista. Antes de usar M1–M4, Fabrício:
> - autoriza especificamente a exportação L1 (rodada própria);
> - inspeciona os arquivos exportados;
> - decide cada item de REVISÃO por id.
>
> Um resultado LIMPO só significa que nenhum padrão conhecido foi encontrado.

## 4. Armazenamento e descarte do metadado (LAB-01)

| Regra | Como é garantida |
|---|---|
| Local | `C:\b12-pg17\ci04a\in\` (`/work/in`), fora de qualquer repositório; a varredura **bloqueia** se encontrar `.git` na pasta ou em qualquer pasta acima |
| Conteúdo da pasta | só os 4 arquivos; qualquer outro é bloqueio |
| Nunca no repositório | a pasta não fica no repositório; o condutor nunca copia o metadado para as evidências (a simulação confere isso); o relatório só tem valores mascarados |
| Hashes | sha256 de M1–M4 em `L1_scan.json` (evidência preservada) |
| Descarte | O L8 do condutor apaga os 4 arquivos **sempre** (PASS, STOP, recusa ou sinal), confere a remoção e registra em `L8_metadado_apagado.txt`. Uma nova execução exige nova exportação e nova autorização. Se houver BLOQUEIO, o descarte é o do L8, imediatamente após o STOP. |
| Credencial do LIVE | Fabrício a digita via stdin no momento da exportação (padrão `extract_live_ro.sh`, pgpass em tmpfs); ela nunca vai para arquivo, argumento ou ambiente. O agente não executa L1. |

## 5. L0 (host) e L1 (HOLD)

### 5.1 Container

1. **Container novo, só em loopback:**
   ```
   docker run -d --name ci04a-lab -p 127.0.0.1:55433:5432 -v C:\b12-pg17\ci04a:/work --env-file C:\b12-pg17\ci04a-secret\pg.env supabase/postgres:17.6.1.147
   ```
   - `pg.env` contém só `POSTGRES_PASSWORD=<senha nova local>`, fora do bind.
   - Registrar o digest da imagem e a saída de `docker port ci04a-lab`.
   - Gravar `~/.pgpass` com `chmod 600`.
2. **Extrair o ZIP auditado** em `C:\b12-pg17\ci04a\pkg`. Anotar o sha256 de `PACKAGE_SHA256SUMS.txt` registrado no `FREEZE_RECORD.md`.

### 5.2 Identidade esperada da instância (LAB-05)

Ler **dentro** do container, pelo socket local, sem passar pela porta TCP:

```
docker exec ci04a-lab psql -U postgres -X -At -c "select system_identifier from pg_control_system()"
docker exec ci04a-lab psql -U postgres -X -At -c "select extract(epoch from pg_postmaster_start_time())::text"
```

- Os dois valores viram `LAB_EXPECT_SYSTEM_IDENTIFIER` e `LAB_EXPECT_POSTMASTER_START` e são registrados nas evidências.
- Se o container reiniciar, o início muda, as guardas passam a recusar e a execução para em STOP. Nesse caso, ler os valores de novo e começar outra execução.
- `LAB_HOST` deve ser `127.0.0.1`, `::1` ou um socket. `localhost` é recusado.
- `pg_control_system()` exige superusuário ou `pg_monitor`; o papel `postgres` do container atende.
3. **L1, somente com autorização própria:** exportar M1–M4 (§3) para `C:\b12-pg17\ci04a\in\`. Sem L1 autorizado, o condutor não passa de `L1_varredura`.

## 6. Condução L0–L8 (LAB-03): `lab/run_lab.sh`

```bash
LAB_EVIDENCE_DIR=/work/out/<AAAAMMDDTHHMMSSZ> LAB_PKG=/work/pkg/package LAB_METADATA_DIR=/work/in \
LAB_EXPECT_SUMS_SHA256=<sha256 do PACKAGE_SHA256SUMS.txt, do FREEZE_RECORD> \
LAB_EXPECT_SYSTEM_IDENTIFIER=<§5.2> LAB_EXPECT_POSTMASTER_START=<§5.2> LAB_HOST=127.0.0.1 \
[LAB_L1_ACCEPT=/work/in-decisao/aceites.txt] bash /work/pkg/package/lab/run_lab.sh; echo "exit=$?"
```

**Regras:**
- Cada passo tem código de saída **esperado**, conferido individualmente.
- Qualquer diferença (inclusive timeout) é STOP imediato, e nenhum passo seguinte roda.
- Todo gate só passa com o veredito PASS do verificador. Saída vazia, ilegível, com chave ausente ou inesperada, com tipo errado ou com md5 divergente é STOP.
- Evidências por passo: `.cmd`, `.out`, `.err` e `.rc`, mais `steps.tsv`, `run.log`, `verdict.tsv` e `SHA256SUMS`, sempre.
- **L8 roda sempre:**
  - remove o banco só se foi criado por esta execução e confirma a remoção;
  - apaga e confere o metadado;
  - a limpeza não confirmada vira STOP.

**Sequência (código esperado entre parênteses):**

| Etapa | Passos |
|---|---|
| L0 | `L0_sha256sum` (0, `sha256sum -c --strict`) → `L0_sums_hash` (0 e igual a `LAB_EXPECT_SUMS_SHA256`) → `L0_static_check` (0) → `L0_gate_selftest` (0) → `L0_scan_selftest` (0) → **`L0_instancia`** (identidade igual à esperada; desconhecida = RECUSADO, falha ou saída ambígua = STOP; nada é criado antes disso) → `L0_versao` (0 e `17xxxx`, já com guarda) |
| L1 | `L1_varredura` (0 = LIMPO) |
| L2 | `L2_banco_ausente` (0 e contagem 0, senão RECUSADO sem tocar o banco) → `L2_createdb` (0: guarda + `CREATE DATABASE` + `COMMENT` com o marcador + leitura de OID e marcador na mesma sessão; só então a execução passa a ser dona do banco) → `L2_banco_conferido` (`mmkyu_lab_ci04a`, com guarda de instância e de marcador) → `L2_esquema` (0, `-1`) → `L2_gatilhos_auth` (0, `-1`) → `L2_referencia` (0, `-1`) → `L2_check` (0) → `L2_gate` (0, tipo `l2`) |
| L3 | `L3_pre` (0) → `L3_5422` (0) → `L3_post` (0) → `L3_gate` (0, `pre`→`post`) |
| L4 | `L4_harness` (**1**: a sentinela sempre aborta; `-c` com o arquivo inteiro = uma transação implícita; 71.709 bytes, abaixo do limite de 128 KiB) → `L4_gate` (0, `--harness`: C4MOK 44/44, todas as chaves e tipos da sentinela) |
| L5 | `L5_post` (0) → `L5_gate` (0, `post`→`post`: vazias e md5 iguais) |
| L6 | `L6_concorrencia` (0 = `CONCORRENCIA PASS`, 29/29; garantias OPS-02 no README §14.2) → `L6_post` (0) → `L6_gate` (0) |
| L7 | `L7_post` (0) → `L7_rollback` (0) → `L7_pre` (0) → `L7_gate` (0, `post`→`pre`) → `L7_gate_inicio` (0, `pre` do L3 → `pre` do L7) |
| L8 | (instância nunca confirmada → nenhum banco tocado) `L8_instancia` (identidade de novo; divergente → NENHUM banco tocado, STOP) → `L8_propriedade` (OID + marcador) → **só se o marcador for o desta execução e o OID o registrado**: `drop database` + conferência de ausência; senão PRESERVADO (STOP se houve tentativa de criação) → descarte do metadado → `SHA256SUMS` |

**Códigos do condutor:** 0 LAB PASS · 2 RECUSADO · 3 STOP.

**L8 no host, depois do condutor (sempre):**
- compactar `$E` e registrar o sha256 do ZIP;
- `docker rm -f ci04a-lab`;
- apagar `C:\b12-pg17\ci04a-secret\pg.env`;
- conferir que `docker ps -a | grep ci04a-lab` não retorna nada e que `C:\b12-pg17\ci04a\in\` está vazia.

As evidências não entram no repositório antes da auditoria.

**Validação sem PostgreSQL:** `lab/test_run_lab_simulated.sh` usa um psql falso que simula uma instância (identidade, OID e marcador do banco, guardas). Cobre 33 casos, incluindo falha no CREATE, criação concorrente de homônimo, banco sem marcador, banco trocado por terceiro, outra instância local, falha ou ambiguidade na identificação, instância trocada no meio e o caminho feliz com o banco desta execução removido. `concurrency/test_runner_simulated.sh` cobre 26 casos. **Não é prova dinâmica.**

## 7. Critérios de STOP (nunca reexecutar, editar arquivo ou ajustar critério para passar)

| # | Situação | Passo |
|---|---|---|
| 1 | Inventário com falha, ou hash do inventário diferente do registro de congelamento | L0_sha256sum, L0_sums_hash |
| 2 | Static check ou autotestes fora de PASS | L0_static_check, L0_*_selftest |
| 3 | Servidor fora de 17.x; host fora de loopback explícito; banco com outro nome; banco já existente | L0_versao, L0, L2_banco_ausente/conferido |
| 3a | Instância desconhecida, identificação ausente, falha ou ambígua; guarda de instância ou de marcador recusando qualquer sessão; instância diferente no L8 | L0_instancia, qualquer passo, L8 |
| 3b | CREATE sem sucesso, criação concorrente de homônimo, marcador não gravado ou não lido; banco trocado durante o ensaio | L2_createdb, qualquer passo, L8 (banco PRESERVADO) |
| 4 | Metadado com BLOQUEIO, REVISÃO sem aceite ou estrutura incompleta; L1 sem autorização | L1_varredura |
| 5 | Erro na carga de M1/M2/seed, ou gate `l2` reprovado | L2_* |
| 6 | PRE/POST reprovado, chave ausente ou com tipo errado, ou md5 divergente | L3_gate, L5_gate, L6_gate, L7_gate* |
| 7 | Erro na 5422 ou no rollback | L3_5422, L7_rollback |
| 8 | Harness sem C4MOK 44/44, com chave da sentinela ausente, trava violada, mais de 60 s, outro erro ou sem sentinela | L4_harness, L4_gate |
| 9 | Concorrência com código diferente de 0 | L6_concorrencia |
| 10 | Timeout de qualquer passo; interrupção por sinal | qualquer |
| 11 | Limpeza L8 não confirmada (banco desta execução não removido, banco preservado após tentativa de criação, instância não confirmada ou metadado não apagado) | L8 |
| 12 | Qualquer sinal de dado real no laboratório | qualquer → STOP manual |

No STOP: preservar `$E` integralmente (o L8 já rodou) e levar as evidências à auditoria independente.

## 8. O que o laboratório prova e o que não prova

| Prova (com evidência) | Não prova |
|---|---|
| Compilação e semântica da 5422 v1.1 sobre o esquema atual (M1–M4) | Comportamento no LIVE (canal e permissões, na Rodada B) |
| Harness 5909: 44 verificações, incluindo A.1 (500 casos), G.4 e A.2 (D-31) | Desempenho representativo (harness 5910) |
| Serialização real e limites D-27 sob sessões paralelas (S0–S4) | Comportamento com a descoberta aberta |
| Rollback integral e ausência de resíduo | Dados reais (o laboratório é sintético por desenho) |
