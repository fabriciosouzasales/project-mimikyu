# F1-A1 — Provas de prontidão (DASH-V1-F1-A1-GATES-02, 2026-12-04)

**Somente leitura.** Nenhum arquivo deste diretório escreve no banco, cria objeto ou abre a barreira. Contrato: `docs/domain-modeling/dashboard/dashboard-product-contract.md` §37 (provas anteriores em §§34–36).

| Arquivo | O que é | sha256 |
|---|---|---|
| `F1A1_asof_replica_3989.sql` | Réplica temporal da 3989 (+ `get_cards_pricing_summary` + `pricing_latest_manual_price`) em CTEs, com filtro de conhecimento `created_at ≤ t`. Usada em §36.1 (38.253/38.253 sem divergência) | `c091f786…ac13f0` |
| `F1A1_gen_harness.py` | Gera o harness: a mesma réplica aplicada a mundos sintéticos em `VALUES`, com expectativas escritas à mão a partir do contrato | `6f544cfe…e858` |
| `F1A1_harness_edge_cases.sql` | Harness gerado (`BEGIN READ ONLY … COMMIT`), 22 asserções | `79dce6fe…17d7` |

Execução: 2026-12-05 ~02h UTC, no LIVE, transação somente leitura, sem tocar em tabela nenhuma (o harness só lê CTEs). Resultado: **22/22 PASS**. Funções de referência: `get_card_variants_pricing_summary` md5 `e253fcc5613bbef1181c6564b56f5b8a` (= `2026-11-06-r1b-pricing-performance/3989_…`), `get_cards_pricing_summary` `7bc92ffacc3773ee92a25dba46e1fe39`, `pricing_latest_manual_price` `c7611dc8e0bf8271f2358b3d67c6892f`.

**Não é** o pacote da F1-A1: não há migration, gatilho, job nem rollback aqui. A função implementada na rodada A deverá passar o mesmo harness (adaptado para chamá-la) antes de qualquer execução.
