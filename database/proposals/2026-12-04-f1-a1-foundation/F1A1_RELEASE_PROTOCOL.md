# F1-A1 — Protocolo de execução controlada (DASH-V1-F1-A1-RELEASE-READY-01, revisto em DASH-V1-F1-A1-GATE2-ADAPT-01)

Todos os passos usam o executor por arquivo (STD-005 §3, v1.4) com o manifesto indicado, sha256 auditado e confirmação digitada. **Um gate aprovado não autoriza o seguinte.** Nenhum passo foi executado.

## 1. G-V02 — exceção formal

- **Base:** STD-005 §2 — "Cada pacote escolhe as [verificações] que se aplicam e as cita pelo código"; precedente P8-H (PRE "sem chave de barreira").
- **Escopo exato:** V02 não se aplica à F1-A1 porque nenhum objeto do pacote chama `v1_13_assert_capability`, `v1_13_capability_open` ou depende do modo da barreira (static check S9). Os gates registram `barreira_5389_modo` e `identidades_registradas` só como **informação**, sem as chaves reservadas `barreira`/`identidades_teste` (S10).
- **Preservado:** V01, V03–V14 e o executor por arquivo. A barreira não é alterada.
- **Limite:** a exceção não cobre G-TEST: registrar uma identidade de teste muda a contagem lida por gates de **outros** pacotes (que reprovam com `identidades_teste ≠ 0`) — por isso G-TEST exige janela exclusiva.

## 2. G-TEST — protocolo mínimo (5901 e H3) — **DISPENSADO por decisão do proprietário (2026-12-05)**

**5901 — NÃO EXECUTADO por decisão do proprietário. H3 — NÃO EXECUTADO por decisão do proprietário.** Motivo: não serão criadas contas de teste nem ambientes isolados, e operações artificiais não serão executadas sobre inventários reais. Os arquivos abaixo ficam preservados (não executados, não aprovados); o Gate 2 foi substituído pela validação por leitura do §5.


| Item | Especificação |
|---|---|
| Identidade elegível | Conta criada pelo proprietário pelo cadastro normal do app, e-mail de teste próprio; inventário com **até 20** exemplares de teste incluídos pela interface; nenhum colecionador real, nenhum dado real reaproveitado |
| Habilitação | `F1A1_GTEST_REGISTER.sql` preenchido **fora do repositório** (id da conta), com sha256 citado na autorização; registra `note = 'F1-A1 G-TEST'`; não muda o modo da barreira (continua OPEN) |
| Isolamento | 5901 e H3 só tocam o inventário dessa identidade (filtro pela nota; ambiguidade → `BLOCKED`); 5901 sempre desfeito; H3 grava só no inventário de teste |
| Pré-condições | Gate 1 PASS; nenhuma outra execução de pacote na janela; `F1A1_GTEST_STATE_readonly.sql` com `uma_identidade_f1` e `nenhuma_outra_identidade` true |
| Roteiro | `F1A1_VALIDATION_MANIFEST.txt` (estado → 5901; PASS = erro exato `F1OK0 … PASS`, exit ≠ 0 de propósito, como a 5899); depois `F1A1_H3_CONCURRENCY.md` C1–C8 em duas sessões |
| Rollback / limpeza | `F1A1_GTEST_CLOSE_MANIFEST.txt`: estado → limpeza (exemplares criados desde o registro, histórico F1 e marco do inventário de teste) → estado → remoção da identidade |
| Evidência sem efeito persistente | Estado final: identidade removida (0), `barreira_5389_modo = OPEN`, nenhum histórico F1 do inventário de teste, `exemplares_teste` = valor anterior; saída bruta fora do repositório |
| Ainda necessário | Conta de teste criada; autorização específica (identidade, janela, roteiro); arquivo de registro preenchido com sha256 |

## 3. Q-F8 — política aprovada pelo proprietário (com ressalvas) e roteiro

Dados pessoais (saídas, verificações, marco) elimináveis por procedimento controlado; referências e competências preservadas; execuções agregadas por 400 dias; eliminação e reinício nunca reconstroem histórico apagado (`F1_HISTORY_UNAVAILABLE` antes do marco); backups e restauração seguem a eliminação. Contas inativas e conformidade jurídica integral ficam com o ciclo de vida da conta.

**Roteiro de eliminação (pedido do titular):** autorização escrita citando o pedido → arquivo próprio a partir de `F1A1_PURGE_INVENTORY.sql` (fora do repositório) → manifesto com gate `F1A1_GUARDS_STATE_readonly.sql` antes → execução → conferência (zero saídas e verificações do inventário; marco gravado) → registro do executor sem ids no repositório. **Restauração de backup:** antes de liberar o banco restaurado, reaplicar as eliminações registradas (lista mantida fora do repositório).

## 4. Gates

| Gate | Pré-condição | Procedimento | PASS | Evidência | STOP | Reversão / contenção |
|---|---|---|---|---|---|---|
| **0** Preflight e permissões | auditoria independente do pacote; static check 0 falhas | `F1A1_READONLY_HARNESS_MANIFEST.txt` (H1, H2, H4) + `F1A1_PRE_readonly.sql` | H1 divergentes 0; H2 todas pass; H4 inexplicadas 0; PRE booleanos true | registro do executor | qualquer divergência | — |
| **1** Objetos | Gate 0 PASS; autorização com sha256 do manifesto; janela fora de 00:00–03:00 | `F1A1_MANIFEST.txt` (PRE → 5405 → POST) | POST true; `dependencias_md5` igual ao PRE; `saidas_desde_ativacao` registrado | registro do executor; cópia canônica em `database/schema/` só depois | gate reprovado, erro de compilação, 55P03 | falha = nada persiste; sem histórico → `ROLLBACK_5405.sql`; com histórico → `F1A1_CONTAIN_MANIFEST.txt` |
| **2** 5901 + H3 | Gate 1 PASS; G-TEST habilitado (§2) | §2 | 5901 `F1OK0`; C1–C8 conforme; estado final sem resíduo | idem + saídas das sessões | `F1 5901 FAIL`, caso H3 fora, resíduo | limpeza §2; defeito → contenção e correção em nova rodada A |
| **3** DRY_RUN | ver §6 (Gate 3 v2) | `F1A1_GATE3_MANIFEST.txt` v2 | ver §6 | ver §6 | ver §6 | nenhuma escrita a reverter |
| **4** Captura controlada | Gate 3 PASS; janela 00:15–02:59 | `F1A1_ETAPA2_MANIFEST.txt` (DRY_RUN → captura) | `CAPTURED`; competência gravada; `inventories_divergent = 0`; `F1A1_GUARDS_STATE_readonly.sql` sem falha | idem | `FAILED`, `BLOCKED_OPEN_TX` repetido, divergência | referências imutáveis permanecem (não são pessoais); nova tentativa no dia seguinte |
| **5** Agendamento | Gate 4 PASS | `F1A1_SCHEDULE_MANIFEST.txt` (job **desativado**) → autorização própria → `F1A1_ACTIVATE_MANIFEST.txt` | job desativado igual ao arquivo; depois ativo; **7 fechamentos seguidos `CAPTURED`** sem divergência de integridade, conferidos por `F1A1_GUARDS_STATE_readonly.sql` | registros diários | `FAILED`/`GAP` sem causa | `F1A1_DEACTIVATE_JOB.sql` (sem perda) |

**Estado (2026-12-05):** Gate 0 PASS; **Gate 1 PASS** (registro `run-20261205T033148Z`: PRE, 5405 e POST aprovados, 03:31:48–03:32:01 UTC; executado às 00h31 de Brasília, dentro da faixa 00h–03h desaconselhada — sem efeito, pois não havia job nem captura); **Gate 2 substituído** pela validação por leitura (§5); Gate 3 preparado.

## 5. Gate 2 adaptado (somente leitura) e Gate 3 revisto

**Gate 2 adaptado — G2.1 a G2.5:** objetos, corpos (md5) e permissões; gatilhos e TRUNCATE; estado da captura; posição reconstruída em transação `READ ONLY` comparada com o inventário vivo (contagem, ids, variante, idioma, inventário, sem duplicação) e recusa de instante anterior à ativação; nenhuma escrita, nenhuma alteração da barreira, só contagens. Não substitui 5901/H3: comportamentos de escrita (registro de saída em lote, recusa de UPDATE/TRUNCATE, concorrência, eliminação) **não foram exercitados** — ficam como risco residual, observável em produção pelas verificações diárias e pelo estado das guardas.

**Gate 3 v1 (INVALIDADO em 2026-12-05 — manifesto `d1a6bbc3…`, STOP em `run-20261205T142558Z`; substituído pelo §6):**

| Item | Especificação |
|---|---|
| Pré-condição | competência a medir posterior à ativação: a ativação foi às 03:31:50 UTC de 05/12, então o DRY_RUN só mede a partir de **06/12** (antes devolveria `BEFORE_ACTIVATION`) |
| Manifesto | `F1A1_GATE3_MANIFEST.txt`: `F1A1_G3_CHANNEL_readonly.sql` (gate) → `F1A1_DRYRUN_readonly.sql` (gate) → `F1A1_GUARDS_STATE_readonly.sql` (gate) — nenhum passo de escrita |
| PASS | canal com `statement_timeout` 0 ou ≥ 7 min; `DRY_RUN_OK`; paridade 0; inexplicadas 0; catálogo completo; identidade limpa; **`dentro_de_6_min`**; **`sem_escrita_na_transacao`** (pg_stat_xact_user_tables = 0 depois da chamada); depois, nada capturado e guardas ligadas |
| STOP | qualquer booleano falso. Em especial `canal_comporta_7_min = false` (o canal do conector usado nas provas tem `statement_timeout = 2min`): o DRY_RUN nem começa e a medição exige decisão sobre o canal; `dentro_de_6_min = false` = FAIL com o `ms` medido, sem mudar o critério |
| Reversão | não há escrita a reverter |

**Irreversibilidade a considerar no Gate 1:** assim que existir a primeira saída real registrada, `ROLLBACK_5405.sql` recusa (há histórico). A contenção desliga as guardas sem apagar dados; a retomada reinicia o histórico (`activated_at`), sem reconstrução através do período sem registro.

## 6. Gate 3 v2 (F1-A1-GATE3-CORRECTION-01) — vigente

**Causas do STOP de `run-20261205T142558Z`:** (1) `competencia_apos_ativacao = false` — executado em 05/12, dia da ativação; a rotina mede a competência do dia anterior (04/12), cujo corte (00:00 de 05/12) é anterior à ativação (00:31:50 de 05/12) → `BEFORE_ACTIVATION`. (2) `canal_comporta_7_min = false` — `statement_timeout = 120000 ms` com origem `configuration file`: padrão do servidor para **toda** sessão (Management API, conector e pg_cron), não do executor.

**Competência:** a primeira competência elegível é **05/12** (fechamento das 23h59min59s de 05/12): o fechamento é uma posição no corte (00:00 de 06/12) mais os preços conhecidos antes dele; o corte é posterior à ativação, e as saídas entre ativação e corte estão registradas — nada anterior à ativação é necessário. Medível a partir de **06/12 00:00 (Brasília)**; o DRY_RUN não depende da janela; a captura real (Gate 4) da competência 05/12 só entre 00:15 e 02:59 de 06/12. Regra inalterada.

**Timeout:** o executor não tem opção de tempo e o gate só aceita um SELECT (A inviável); não há outro canal autorizado que devolva o resultado (B inviável: o job não está autorizado e não registra o retorno). Ajuste mínimo (C, precedente 5899): o DRY_RUN vira um passo *write* do executor **dentro de transação `READ ONLY`**, com `SET LOCAL statement_timeout = '8min'` (só na transação, sem parâmetro global) e sentinela `F1G3K`. Provado por leitura no canal da Management API: `SET LOCAL` vale (8min), a transação fica `read only` e o código de sentinela é aceito. O mesmo limite de 2 min afetaria a captura do Gate 4: `F1A1_ETAPA2_CAPTURE.sql` passa a usar `SET LOCAL statement_timeout = '10min'` (o mesmo do job). Risco: um limite do próprio serviço HTTP acima de 2 min não foi medido — se o pedido for cortado, o executor sai sem a sentinela = STOP.

| Item | Especificação |
|---|---|
| Manifesto | `F1A1_GATE3_MANIFEST.txt` v2: `F1A1_G3_PRE_readonly.sql` (gate) → `F1A1_G3_DRYRUN.sql` (write técnico, READ ONLY) |
| PASS | gate do passo 1 aprovado **e** passo 2 termina com o erro exato `F1G3K: F1 G3 PASS ms=… escritas=0 resultado=…` (exit ≠ 0 de propósito); depois `F1A1_GATE3_POST_MANIFEST.txt` aprovado (nada capturado, guardas ligadas) |
| STOP | qualquer booleano falso no passo 1; mensagem `F1 G3 FAIL …` (inclui `ms` ≥ 360000, paridade, inexplicadas, catálogo, identidade, escritas); qualquer outro erro (inclusive `cannot execute … in a read-only transaction` ou corte do canal) |
| Critério de duração | inalterado: < 6 min |
