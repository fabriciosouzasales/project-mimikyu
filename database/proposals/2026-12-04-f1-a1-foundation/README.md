# F1-A1 — Fundação do histórico patrimonial prospectivo (DASH-V1-F1-A1-BUILD-01 + RELEASE-READY-01, rodada A)

**Estado (2026-12-05): 5405 INSTALADA no LIVE (Gate 1 PASS); nenhuma captura; 5406 e job não criados.** Gate 0 PASS (H1/H2/H4 em leitura); Gate 2 adaptado PASS por leitura (5901 e H3 não executados por decisão do proprietário — sem conta de teste nem ambiente isolado); Gate 3 v1 STOP e invalidado; **Gate 3 v2 pronto, não executado** (`F1A1_GATE3_MANIFEST.txt` `83cf626b…550d`, a partir de 06/12 00:00, com autorização); Gates 4 e 5 não autorizados. Cópia canônica: `database/schema/5405_create_f1_patrimonial_foundation.sql` (bytes idênticos ao executado, sha256 `c9bb17c4…a367`). Protocolo de execução (gates 0–5, G-V02, G-TEST, Q-F8): `F1A1_RELEASE_PROTOCOL.md`. Estado consolidado: contrato §43.3. Contrato funcional: `docs/domain-modeling/dashboard/dashboard-product-contract.md` §§34–38. Provas anteriores: `../2026-12-04-f1-a1-gates/`.

## 1. Contrato de implantação

| Objeto | Esquema | Pessoal? | Eliminação |
|---|---|---|---|
| `f1_settings` (instante de ativação) | internal | não | — |
| `f1_capture_run` (execuções; contagens e códigos) | internal | não | 400 dias |
| `f1_competence` (CAPTURED ou GAP por dia) | internal | não | imutável |
| `f1_variant_reference` (referência por variante e competência) | internal | não | imutável |
| `f1_physical_card_exit` (saídas de exemplar) | internal | **sim** | cascata do inventário / `f1_purge_inventory_history` |
| `f1_inventory_check` (contagem + impressão da posição) | internal | **sim** | idem |
| `f1_history_floor` (marco de reinício) | internal | **sim** | cascata do inventário |

Funções (todas `internal`, `SECURITY DEFINER`, `search_path = ''`, sem EXECUTE para PUBLIC/anon/authenticated/service_role): `f1_reference_at(timestamptz, uuid[])` (regra da 3989 + filtro `created_at < instante`, **gerada do mesmo modelo** dos harnesses H1/H2/H4), `f1_rule_fingerprint()`, `f1_inventory_position(uuid, timestamptz)`, `f1_open_transactions(timestamptz)` (barreira), `f1_capture(text)` ('RUN' | 'DRY_RUN'), `f1_purge_inventory_history(uuid, text)`, e quatro funções de gatilho. Em `public.physical_card`: gatilho de saída (AFTER DELETE por instrução, mesma transação), guarda de identidade (BEFORE UPDATE de id, variante, idioma, inventário, `created_at`), TRUNCATE recusado; `REVOKE TRUNCATE` de `service_role`. **Nenhuma leitura de cliente; nenhuma tela.**

**Semântica:** competência D = dia civil de Brasília, corte 00:00 de D+1. Exemplar pertence a D se a transação que o criou começou antes do corte e foi confirmada; saída idem. **Não** é o estado confirmado à meia-noite (sem `track_commit_timestamp`); a diferença é limitada à duração das transações e é determinística. Preço conhecido = `created_at < corte`. Consistência: a rotina só lê depois que nenhuma transação iniciada antes do corte estiver aberta (`f1_open_transactions`), em **READ COMMITTED** com cada etapa numa instrução — `REPEATABLE READ` tiraria o snapshot antes da barreira e não resolve transações abertas.

## 2. Rotina `f1_capture('RUN')`

1. Janela: antes de 00:15 → `OUTSIDE_WINDOW`; a partir de 03:00 → fecha D como `GAP` (motivo = último estado) se não capturado.
2. Já capturado → `ALREADY_CAPTURED`. Trava consultiva ocupada → `SKIPPED_CONCURRENT`. Barreira não satisfeita → `BLOCKED_OPEN_TX` (nada gravado; nova tentativa em 15 min).
3. Subtransação: **A** (uma instrução) paridade `f1_reference_at('infinity')` × 3989 no mesmo snapshot, explicação de toda diferença entre corte e agora, agregados do corte → falha = `F1_PARITY_DIVERGENCE`, `F1_UNEXPLAINED_CHANGE`, `F1_CATALOG_MISMATCH`; **B** grava as referências do corte (+ marcação de estado alterado depois do corte) e confere contagem e soma com A (`F1_CAPTURE_UNSTABLE`); **C** verifica inventários com movimento no dia, nunca verificados ou há 7+ dias, e reconfere a verificação anterior (divergência = alerta `F1_INTEGRITY_DIVERGENCE`, não bloqueia a referência); registra `CAPTURED`.
4. Qualquer erro → subtransação desfeita (zero gravação parcial), execução `FAILED` com código; cancelamento por `statement_timeout` capturado à parte (`F1_CANCELED`), para a falha ficar registrada.
5. Guardas de inventário desligadas → `FAILED F1_GUARDS_DISABLED` antes de qualquer leitura.

## 3. Implantação controlada (cada etapa exige autorização própria; nenhuma avança sozinha)

| Etapa | Manifesto | Passos | Critério de sucesso | STOP |
|---|---|---|---|---|
| 0 — provas de leitura | `F1A1_READONLY_HARNESS_MANIFEST.txt` | H1, H2, H4 | H1 divergentes 0; H2 todas pass; H4 inexplicadas 0 | qualquer divergência |
| 1 — estruturas e proteções | `F1A1_MANIFEST.txt` | PRE → 5405 → POST | PRE/POST booleanos true; `dependencias_md5` igual | gate reprovado, 55P03 |
| 1b — validação desfeita (**dispensada pelo proprietário; não executada**) | `F1A1_VALIDATION_MANIFEST.txt` | estado G-TEST → 5901 | erro `F1OK0` (PASS); `F1 5901 BLOCKED` = sem identidade `F1-A1 G-TEST` | `F1 5901 FAIL …` |
| 1d — limpeza G-TEST | `F1A1_GTEST_CLOSE_MANIFEST.txt` | estado → limpeza → estado → remoção da identidade | zero resíduo, 0 identidades | resíduo |
| 1c — concorrência | `F1A1_H3_CONCURRENCY.md` | C1–C8 | todos conforme | qualquer caso fora |
| 1e — Gate 2 adaptado | — | leituras G2.1–G2.5 (protocolo §5) | todas conformes | divergência |
| 1f — Gate 3 v2 | `F1A1_GATE3_MANIFEST.txt` → `F1A1_GATE3_POST_MANIFEST.txt` | pré-condições → DRY_RUN em transação READ ONLY (sentinela `F1G3K`) → estado | protocolo §6 | protocolo §6 |
| 2 — captura controlada | `F1A1_ETAPA2_MANIFEST.txt` | DRY_RUN (gate) → uma captura entre 00:15 e 02:59 | DRY_RUN_OK, paridade 0, inexplicadas 0, duração < 10 min; depois `CAPTURED` | qualquer outro estado |
| 3 — agendamento desativado | `F1A1_SCHEDULE_MANIFEST.txt` | 5406 → POST_S | job existe e `active = false` | — |
| 4 — ativação | `F1A1_ACTIVATE_MANIFEST.txt` | POST_S → ativar | job ativo; 7 dias seguidos `CAPTURED` sem divergência de integridade | `FAILED`/`GAP` não explicado |

**Reversão operacional:** `F1A1_DEACTIVATE_JOB.sql` (sem perda). **Contenção** das guardas (defeito concreto): `F1A1_CONTAIN_MANIFEST.txt`; retomada com reinício do histórico: `F1A1_RESUME_MANIFEST.txt`. Estrutural: `ROLLBACK_5406.sql` → `ROLLBACK_5405.sql`, **só sem histórico**; restaura o TRUNCATE de `service_role` e remove as guardas (reintroduz o caminho sem registro — V10).

## 4. Eliminação e reinício (roteiro)

Pré-condições: pedido identificado, autorização escrita do proprietário, job fora de execução. Arquivo próprio a partir de `F1A1_PURGE_INVENTORY.sql` (marcadores substituídos), com sha256 no manifesto e **nunca versionado** (o id do inventário é dado pessoal). A função trava a captura, apaga verificações e saídas, grava o marco de reinício e confere zero linhas; falha desfaz tudo. Exclusão de conta: remover exemplares → remover inventário → cascata (as saídas geradas pela própria remoção somem juntas). Referências compartilhadas permanecem. Backups mantêm dados eliminados até expirarem; em restauração, reaplicar as eliminações registradas fora do repositório.

## 5. Gates (estado em 2026-12-05)

- **Defeito conhecido (não bloqueante):** `F1A1_READONLY_HARNESS_MANIFEST.txt` não é aceito pelo executor (H1/H2/H4 abrem transação própria e H1 usa `set_config`); as provas foram executadas pelo conector, em leitura.
- **G-TEST, 5901 e H3:** dispensados pelo proprietário (protocolo §5); o protocolo continua disponível.

- **G-V02:** exceção formal por STD-005 §2 (V02 não aplicável; ver protocolo §1), aceita pelo proprietário.
- **G-TEST:** protocolo pronto (identidade própria `F1-A1 G-TEST`, registro/limpeza/remoção); faltam a conta de teste e a autorização específica.
- **Q-F8:** política aprovada pelo proprietário com ressalvas (protocolo §3).

## 6. Evidências desta rodada (somente leitura, LIVE, 2026-12-05 UTC)

| Prova | Resultado |
|---|---|
| H2 — casos de borda (24 asserções, mesmo modelo da função) | **24/24 PASS** |
| H1 — paridade com a 3989, em 3 fatias (13.000 + 13.000 + 12.253) | **38.253 comparadas, 0 divergências**; 60–64 s por fatia; a instrução única do catálogo excedeu 2 min no canal do conector |
| H4 — liquidação da PTAX (fatia de 19.000) | 4.053 liquidadas, **0 inexplicadas**, 42,9 s |
| Static check | 55 verificações e 24 mutações, **0 falhas** (RELEASE-READY-01) |

Não executados nesta rodada: 5405, 5406, 5901, H3, DRY_RUN, captura, purge. *(Depois, em 2026-12-05: 5405 executada no Gate 1 — ver o estado no topo.)*

## 7. Arquivos (sha256)

Ver o inventário completo na seção "Hashes" do relatório da rodada e no `docs/log.md`; manifestos carregam o sha256 de cada passo. Gerar de novo: `python build_f1a1.py` (determinístico); conferir: `python static_check_f1a1.py`.
