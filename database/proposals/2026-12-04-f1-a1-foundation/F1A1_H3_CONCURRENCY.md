# F1-A1 — H3: roteiro de concorrência (NÃO EXECUTADO)

**Pré-condições (todas):** 5405 aplicada e POST PASS; identidade `note = 'F1-A1 G-TEST'` registrada (protocolo G-TEST em `F1A1_RELEASE_PROTOCOL.md` §2); autorização específica (identidade, janela, este roteiro); duas sessões `psql` persistentes (A e B) como `postgres` + observador; `lock_timeout = '5s'` nas duas. Todos os exemplares criados pertencem ao inventário de teste e são removidos no fim por `F1A1_GTEST_CLOSE_MANIFEST.txt`. Nenhum dado de outro colecionador é lido além de contagens.

O corte real (00:00) não é reproduzível sob demanda; o roteiro usa um **instante T** escolhido durante o teste e consulta `internal.f1_inventory_position(<inv>, T)` e `internal.f1_open_transactions(T)` — as mesmas funções que a rotina usa com o corte.

| # | Passos | Esperado | Critério de interrupção |
|---|---|---|---|
| C1 | A: `begin; insert` 1 exemplar (anotar `now()` = tA). Observador anota T = `clock_timestamp()` (T > tA). A: `commit` | posição(T) **contém** o exemplar (começou antes de T e confirmou); `f1_open_transactions(T)` = 1 **antes** do commit de A e 0 depois | qualquer outro resultado |
| C2 | Observador anota T. A: `begin; insert; commit` | posição(T) **não** contém | idem |
| C3 | A: `begin; insert` (tA < T); observador anota T; A: `rollback` | linha inexistente; posição(T) sem o exemplar; nenhuma saída | idem |
| C4 | A e B: `begin`; cada um `delete` de um exemplar diferente; commit em ordem inversa | duas linhas em `f1_physical_card_exit`, `exited_at` = início de cada transação; posição independente da ordem de commit | saída ausente ou duplicada |
| C5 | A: `begin; select 1;` (transação aberta, sem escrita). Observador anota T. Chamar `internal.f1_open_transactions(T)` | ≥ 1 (bloqueia a captura mesmo sem escrita) | 0 |
| C6 | A: `begin; insert` de 50 exemplares numa instrução; observador anota T; A: `commit` | posição(T) contém os 50 (mesmo `created_at`) | contagem ≠ 50 |
| C7 | A: `begin; delete` de 1 exemplar (tA); observador anota T; A: `commit` | posição(T) **não** contém (saiu em tA < T) | idem |
| C8 | B: `begin; delete` do mesmo exemplar que A acabou de apagar (A ainda aberto) → B espera; A `commit` | B apaga 0 linhas; uma única saída | duas saídas |

**Limpeza:** `F1A1_GTEST_CLOSE_MANIFEST.txt` (estado → `F1A1_H3_CLEANUP.sql` → estado → `F1A1_GTEST_UNREGISTER.sql`); conferir zero saídas, verificações e marco do inventário de teste e zero identidades. **Registro:** saída bruta das duas sessões fora do repositório; no README do pacote só PASS/FAIL por caso.
