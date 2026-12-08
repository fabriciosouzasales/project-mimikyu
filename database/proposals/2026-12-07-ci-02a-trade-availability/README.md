# CI-02A — Fundação da disponibilidade de exemplares — 5419

**Estado: CI-02A CONCLUÍDO (2026-12-08).** 5419 v1.2 IMPLANTADA NO LIVE (`run-20261208T015955Z`: PRE PASS → 5419 exit 0 → POST PASS; manifesto `72a40001…`); cópia canônica `database/schema/5419_create_trade_availability_foundation.sql` (bytes idênticos, `dd3086b9…`). **Validação funcional PASS:** harness 5905 v1.2 (`run-20261208T021410Z`, manifesto `7ad3a35a…`): gate inicial PASS, sentinela `C2AOK`, 36/36, `failed_count=0`, `trap_intact=true`, transação abortada pela sentinela; conferência posterior (`run-20261208T021637Z`, manifesto `52c07eb8…`) PASS — tabelas de troca vazias e gatilhos preexistentes intactos. Próximo incremento: CI-02B — interface de classificação em massa. Nada foi executado no LIVE; nenhuma conta ou exemplar real foi lido ou alterado. Execução só com autorização expressa, pelo executor STD-005 (PRE → 5419 → POST), depois de auditoria independente. Contrato: CI-01 §20 (premissas P1–P7 do CI-02, aprovadas pelo proprietário em 2026-12-07); C-53, C-54, C-101, D-15.

## 1. O que a 5419 cria

| Objeto | Papel |
|---|---|
| `trade_availability` | uma linha por exemplar classificado: `AVAILABLE` (disponível para troca) ou `NOT_NEGOTIABLE` (protegido); sem linha = sem marcação. Disponibilidade e proteção são exclusivas por construção (PK no exemplar). |
| `trade_availability_revocation` | aviso discreto da retirada automática (P7), motivo `COLLECTION` ou `BINDER`; um por exemplar. |
| `trg_trade_availability_guard` | BEFORE em `trade_availability`: trava o exemplar, recusa `AVAILABLE` para exemplar organizado ou fora de inventário e `NOT_NEGOTIABLE → AVAILABLE` direto (mesmo para escrita direta). |
| 4 gatilhos `trg_trade_revoke_on_*` | AFTER INSERT/UPDATE, **por instrução**, em `collection_allocation` e `collection_layout_slot_assignment`: retiram a disponibilidade de todo exemplar associado/alocado, qualquer que seja o escritor, e registram o aviso. Não há gatilho de desvinculação → nada é restaurado. |
| 7 funções do titular | `set_my_trade_classification`, `get_my_trade_overview`, `get_my_trade_candidates`, `get_my_trade_classified`, `get_my_trade_states`, `get_my_trade_revocations`, `dismiss_my_trade_revocations`. |
| 2 leituras internas | `trade_copy_flags`, `trade_candidates` (sem EXECUTE para clientes). |

Não muda: `physical_card` (nenhum gatilho novo; lista de gatilhos da F1 preservada e conferida pelo PRE/POST), inventário, coleções, fichários, completude, Rede, documentos ou contas. `network_discovery_open()` continua `false`.

## 2. Regras (P1–P7)

- **Elegível (P1):** exemplar do inventário do titular, sem alocação em coleção, sem bolso em fichário digital e sem proteção. Inelegíveis nunca são candidatos e, num lote, são contados como `ineligible_count` sem efeito.
- **Estratégias (P2):** `ALL_FREE` = todos os livres sem marcação (inclui cópia única). `KEEP_ONE` = os mesmos, menos um por grupo **variante + idioma** (definição canônica de "Cartas repetidas", R1-B/R1-G) quando nenhum exemplar do grupo já está preservado (coleção, fichário ou protegido); fica o de melhor condição, depois o mais antigo. Só candidatos: nada é disponibilizado sem a chamada expressa (P3).
- **Ações:** `MAKE_AVAILABLE` (exige adulto, 5414), `WITHDRAW`, `PROTECT` (vale para qualquer exemplar do acervo; sobrescreve `AVAILABLE`), `UNPROTECT` (volta a "sem marcação"; nunca disponibiliza). Proteção nunca é removida implicitamente (P5). Repetir = inalterado.
- **Lote (P4):** até 500 exemplares por chamada, todos do titular ou nenhum (lock em ordem de id, como a 5364); resultado com contagens reais `pedidos/alterados/inalterados/inelegíveis` e o motivo de cada inelegível (`ineligible_protected`, `ineligible_collection`, `ineligible_binder`, nessa precedência; somam o total). No `MAKE_AVAILABLE`, classificação, gravação e contagem saem de um único comando (a mesma leitura decide e conta; gravados = `RETURNING`); em toda ação, se as contagens não fecharem (negativas ou soma ≠ pedidos), `TRADE_COUNT_MISMATCH` desfaz a chamada inteira. Leituras paginadas por chave (`p_after`, até 500). 5.000 exemplares = ~10 leituras + ~10 escritas, sem depender da página da tela.
- **Revogação sem restauração (P7):** ver gatilhos acima; proteção não é afetada por organizar.
- **Rede (P6):** pausar e sair não tocam nestas tabelas (nenhuma referência a `network_participation`).
- **Saída do acervo:** `ON DELETE CASCADE` a partir do exemplar (classificação e aviso). `inventory_id` do exemplar é imutável (5405), então a titularidade de uma classificação nunca muda.

## 3. Concorrência

A guarda trava o exemplar com `FOR UPDATE`; toda inserção de alocação ou bolso toma `KEY SHARE` no mesmo exemplar (chave estrangeira). As duas travas conflitam: disponibilizar × organizar em paralelo serializam — ou a organização espera e o gatilho P7 retira a disponibilidade, ou a disponibilização espera e encontra o exemplar organizado. Impasse (deadlock) só é possível com o mesmo titular organizando e classificando os mesmos exemplares ao mesmo tempo em ordens opostas; o PostgreSQL aborta uma das transações e a integridade se mantém. **Prova com duas sessões: pendente** (limitação L2 do harness). Risco de impasse com escritores em lote fora da ordem de id (montagem/compartilhamento de fichário) aceito pelo proprietário (2026-12-07): a transação abortada é desfeita por inteiro.

## 4. Arquivos e hashes (sha256)

| Arquivo | sha256 |
|---|---|
| `5419_create_trade_availability_foundation.sql` | `dd3086b94a95370b63af9e1990a937f430ba5af41379f8ef3e4277fb37a8ddb7` |
| `CI02A_PRE_readonly.sql` | `7162a73f40cbdac43e61e185d1b3dcc5090e787ffd292e0288b0e7dd5200bfc0` |
| `CI02A_POST_readonly.sql` (gerado) | `47b6e6784852edc4e3e87431b9ef9feac30dbf46b658f74ac4505c01e4548763` |
| **`CI02A_MANIFEST.txt`** | `72a40001bc396eff9cb8be9fd419fd6db86905f0bacc20a9673ece79ae543517` |
| `CI02A_PRE_ONLY_MANIFEST.txt` (só o PRE; rodada LIVE Gate PRE) | `f4af830b0c19d82376bdbdae95dcc56f54886e9519ec50a92008a4cba6110c8f` |
| `ROLLBACK_5419.sql` (fora do manifesto) | `0ccc90f063a056fcea7287bcd7a007eb0f9ac49a552dd444204a3282ba771ab9` |
| `5905_validate_ci02a_trade_availability_HARNESS.sql` (fora do manifesto) | `1cdc41b952874c5dd8e2ab7d5381b956e6d6d96a9634e563ee6f330b7825b531` |
| `build_ci02a.py` | `8c23064a3a1980a715c783d2796b4aeb938730c11355a399b3e87e63cd62512d` |
| `static_check_ci02a.py` | `34866b4cb2c4584e18a1eb2578b8cd6ea930552499399274e288546da20384b8` |

`python build_ci02a.py` regenera o POST (md5 de cada corpo de função da 5419) e o manifesto.

## 5. Gates

- **PRE:** 5419 não aplicada; dependências 5409/5413/5414; escala de condição; guarda de identidade do exemplar (5405) ativa; unicidade do exemplar em alocação e bolso; descoberta fechada; `gatilhos_organizacao_md5` e `gatilhos_exemplar_md5`.
- **POST:** cada um dos 5 gatilhos conferido por tabela, `tgtype` exato (momento, nível e evento), função chamada, argumento (motivo `COLLECTION`/`BINDER` nos 4 de retirada), tabela de transição e estado ligado; RLS sem política e sem privilégio de cliente nas duas tabelas; cascata a partir do exemplar; 7 funções do titular (definer, `search_path` vazio, só `authenticated`) e 4 internas fechadas; corpos com o md5 do arquivo; 5 gatilhos ligados no tipo certo (guarda por linha, P7 por instrução); nenhum gatilho em `physical_card`; tabelas vazias; descoberta fechada; as duas chaves `*_md5` iguais às do PRE (gatilhos preexistentes intocados).
- **Rollback:** remove exatamente o que a 5419 cria; se já houver classificações de titulares, recusa sem a confirmação `mmkyu.rollback_5419 = DESCARTAR_CLASSIFICACOES`.

## 5.1 Gate PRE no LIVE

- `run-20261208T014522Z` (só o PRE): STOP com `42725 operator is not unique: text || "char"` — `pg_trigger.tgenabled` é do tipo interno `"char"`, sem operador `||` único com `text`. Corrigido com `tgenabled::text` nas duas impressões do PRE e do POST (5419 inalterada). PRE a repetir com `CI02A_PRE_ONLY_MANIFEST.txt`.

## 5.2 Implantação e validação funcional

- **Gate PRE:** `run-20261208T015408Z` PASS (após o STOP 42725 de `run-20261208T014522Z`).
- **5419 v1.2:** `run-20261208T015955Z` — passo 1 PRE PASS, passo 2 5419 exit 0, passo 3 POST PASS.
- **Harness 5905:** `run-20261208T021410Z` — `C2AOK`, 36/36 PASS, `failed_count=0`, `trap_intact=true` (abortado pela sentinela, nada persistiu); conferência posterior `run-20261208T021637Z` PASS. Preparação: `build_5905_run.py` gera `5905_RUN_ci02a_harness_rollback_MGMTAPI.sql` (`93de4a1da82e54d818d08e4e9d400028b08b5450357bae1e57655d4ddf4cc62c`) — moldura dos ensaios V1-13 (transação implícita única, trava de COMMIT, precheck, harness 5905 v1.2 integral, sentinela que sempre aborta com `C2AOK`/`C2ANO`). Manifestos: `CI02A_HARNESS_MANIFEST.txt` (`7ad3a35a55ca54b0dd8998d8766ac60df763a260a62bf3d577a1ef36326e1794`: POST gate → RUN write) e `CI02A_HARNESS_AFTER_MANIFEST.txt` (`52c07eb8a4afd496193a5e1bdeb474f038c6e0beb515dcf22b7e77894615835d`: POST de novo, ausência de resíduo).

## 6. Verificação

- **Executado (offline):** `static_check_ci02a.py` — **29/29 PASS, 23/23 mutações detectadas** (RLS, política, privilégio, limite de lote, trava de titularidade, exigência de adulto, elegibilidade por coleção e por proteção, P7 só sobre disponíveis, gatilho de bolso por UPDATE, ausência de restauração, cascata, `security definer`, estratégia `KEEP_ONE`, grupo canônico, gatilho em `physical_card`, interna exposta, guarda protegido → disponível, motivo e total de inelegíveis) + manifesto, POST e harness coerentes.
- **Não executado:** nenhuma compilação PostgreSQL (sem ambiente isolado, por regra). A 5419 não foi interpretada por um banco; erros de sintaxe só aparecem no PRE/5419 autorizados (transação única: falha = nada aplicado).
- **Harness 5905:** `run-20261208T021410Z` — `C2AOK`, 36/36 PASS, `failed_count=0`, `trap_intact=true` (abortado pela sentinela, nada persistiu); conferência posterior `run-20261208T021637Z` PASS. Preparação: 36 verificações com usuários, catálogo, coleção e fichário efêmeros, num bloco desfeito por exceção e com resíduo zero — titularidade e isolamento, elegibilidade, proteção e transições, lote misto e paginação, estratégias, P7 por RPC de coleção, por inserção direta e por fichário, ausência de restauração, avisos, remoção do acervo, pausar/sair da Rede. Confere em toda chamada os invariantes das contagens; os usuários efêmeros declaram, pelo cadastro canônico (5413), as versões dos documentos gerais publicados, se houver (nenhum documento alterado; sem dependência da ausência deles). Executar só sob o protocolo controlado dos harnesses V1-13 (transação READ WRITE terminada em ROLLBACK), com autorização específica.

## 7. Rodadas

- **A (esta):** contrato e artefatos. **B:** auditoria independente → execução autorizada do manifesto → harness 5905 sob protocolo → cópia canônica em `database/schema/`. **C:** commit e publicação. A interface (CI-02B) só depois da 5419 no LIVE.
