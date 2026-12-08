# CI-02B-1 — Leitura enriquecida dos exemplares para troca — 5420

**Estado: CI-02B-1 CONCLUÍDO (2026-12-08).** 5420 IMPLANTADA NO LIVE (`run-20261208T031859Z`: PRE PASS → 5420 exit 0 → POST PASS; manifesto `ff0bca28…`); cópia canônica `database/schema/5420_create_get_my_trade_copy_details.sql` (bytes idênticos, `e05338cb…`). **Validação funcional PASS:** harness 5906 v1.1 (`run-20261208T032114Z`, manifesto `8cfc3e03…`): gate inicial PASS, `C2BOK`, 12/12, `failed_count=0`, `trap_intact=true`, `duration_ms=296`, PostgreSQL 17.6, transação abortada pela sentinela; conferência posterior (`run-20261208T032146Z`, manifesto `a8b6289c…`) PASS — sem resíduo do ensaio. **`trade_5419_md5` = `b747e019192aed9fc9fe35e191afe142`** em todos os gates (PRE e POST da implantação, os dois passos da conferência posterior) e igual ao calculado do arquivo canônico da 5419: fundação CI-02A intacta. Próximo: CI-02B-2 — painel de classificação em massa. Nada executado no LIVE. Execução só com autorização expressa, pelo executor STD-005 (PRE → 5420 → POST), e depois o harness 5906 na moldura de transação abortada. Contrato: CI-01 §20 (decisões do CI-02B).

## Contrato

`get_my_trade_copy_details(p_physical_card_ids uuid[])` — recebe até 500 ids de exemplares (a página que a 5419 devolveu) e devolve **uma linha por exemplar do titular**, ordenada por id:

| Campo | Origem |
|---|---|
| `physical_card_id` | o exemplar (identidade física preservada; nada é agrupado no banco) |
| `card_id`, `card_name`, `collector_number`, `collector_total`, `collector_order` | carta |
| `card_set_code`, `card_set_name`, `card_set_release_date`, `card_set_release_order` | Set (ordem canônica para a interface agrupar) |
| `card_variant_id`, `variant_label`, `is_default_variant` | variante; rótulo "acabamento · tiragem · contexto", igual à 5163 |
| `language_code`, `condition_code` | do exemplar |
| `image_path_pt`, `image_path_en` | frente primária ativa, igual à 4032 (`search_cards`) |

- **Fonte única:** candidatos, estratégias, classificação, avisos e paginação continuam na 5419 (`get_my_trade_candidates`, `get_my_trade_classified`, `get_my_trade_revocations`, `get_my_trade_states`, `get_my_trade_overview`). A 5420 não lê `trade_availability`, alocação, fichário nem Rede — só identifica os ids que recebe.
- **Agrupamento:** feito pela interface, pela chave canônica variante + idioma (a mesma da 5419 e de "Cartas repetidas"); cada grupo mantém a lista dos seus exemplares (desmarcar e proteger agem sobre exemplares reais). Sem incompatibilidade entre agrupamento, paginação e identidade: a paginação é da 5419, por exemplar.
- **Escala:** 5.000 exemplares = ~10 páginas da 5419 + ~10 chamadas da 5420 (até 500 cada).
- **Privacidade:** SECURITY DEFINER, `search_path` vazio, estável, `auth.uid()` obrigatório; só exemplares do inventário do titular — id alheio ou inexistente não aparece, sem erro. EXECUTE só para `authenticated`.
- **Erros:** 28000 `NOT_AUTHENTICATED`; 22023 `INVALID_BATCH`, `BATCH_TOO_LARGE`.

## Arquivos (sha256)

| Arquivo | sha256 |
|---|---|
| `5420_create_get_my_trade_copy_details.sql` | `e05338cbb25185352ea3b46f24d84a0087177999356070470ce26319ca05e1a4` |
| `CI02B1_PRE_readonly.sql` | `283ff3836cbacd8a39bffb0510bb60036544db47010c7eb243815fc3e0f1dc65` |
| `CI02B1_POST_readonly.sql` (gerado) | `9b145cdfb473d279061398006c9a94d20409974865a0d5951040d3c06d714a34` |
| **`CI02B1_MANIFEST.txt`** (PRE → 5420 → POST) | `ff0bca283b29d87dde945dc84dc7c8ff5f7e6a80824ee26e4fedd62a853717e9` |
| `ROLLBACK_5420.sql` (fora do manifesto) | `57e14b1a6cc5c971dee348e31d58df73dd1a05b86d8055eecf5d998627adeeea` |
| `5906_validate_ci02b1_trade_copy_details_HARNESS.sql` | `c82a7241a25c604eb9c9afd27b8dd5431334de1683680a5d899838b921dc132d` |
| `5906_RUN_ci02b1_harness_rollback_MGMTAPI.sql` (gerado) | `a3632d507a79dfa84d65b00dc95b7bc3667d20526d75fa25806059bfa0761fb7` |
| **`CI02B1_HARNESS_MANIFEST.txt`** (POST → RUN) | `8cfc3e03827fff75b78299ddb24f5e57d5af4ca2a956e6003e53b2db896dd9ef` |
| `CI02B1_HARNESS_AFTER_readonly.sql` (ausência de resíduo do ensaio) | `8e8cca5984ab67d148fa4e09a886c24375722d5d2e89ffaa75d3ac8df6562584` |
| **`CI02B1_HARNESS_AFTER_MANIFEST.txt`** (POST → ausência de resíduo) | `a8b6289c7cefdc4ece6288d26fd0013ad139f0bc82df6a6672d16d4e7bd5ac3e` |
| `build_ci02b1.py` | `53b3534235e5081cc6a60b5d246b1e4fe397e3735b1d8fa741f9a6a1425e6bc1` |
| `static_check_ci02b1.py` | `5131c0e7f7e83ccbd14180210821a3515b7035f6d575dad47750de72e0381d99` |

`python build_ci02b1.py` regenera POST, RUN e manifestos. A moldura do harness é a do 5905 (lida de `../2026-12-07-ci-02a-trade-availability/build_5905_run.py`, executada no LIVE em `run-20261208T021410Z`), trocando só nome da validação, total esperado (12), SQLSTATE (`C2BOK`/`C2BNO`) e o precheck (5419 **e** 5420 presentes).

## Gates

- **PRE:** 5420 ausente; 5419 presente; tabelas de catálogo; descoberta fechada; `trade_5419_md5` (md5 dos corpos de todas as funções da 5419).
- **POST:** função definer/estável/`search_path` vazio, só `authenticated`; sem sobrecarga; corpo com o md5 do arquivo; descoberta fechada; `trade_5419_md5` igual ao do PRE (5419 intacta).
- **Rollback:** remove só a função; nenhum dado.
- **Conferência posterior do harness:** POST (5420 intacta) → `CI02B1_HARNESS_AFTER_readonly.sql`: nenhum usuário `wh906…@example.invalid`, inventário, exemplar, classificação ou aviso deles, nem expansão `TD_…`/"TD Harness …", Set "TD Set …" ou carta "TD K1" do ensaio; `trade_5419_md5` repetido e comparado pelo executor com o do POST da mesma execução (comparar também, à mão, com o POST da implantação).
- **Ressalva aceita (LOW 4):** `trade_5419_md5` cobre só os corpos das funções da 5419, não permissões nem configurações.

## Verificação

- **Executado (offline):** `static_check_ci02b1.py` 16/16 PASS, 10/10 mutações detectadas (sem filtro de titular, segunda fonte de elegibilidade, lote sem limite, sem identidade, exposta a anon, invoker, agrupamento que perde o exemplar, imagens trocadas de idioma, colunas de imagem trocadas, escrita na leitura); PRE e POST passam na regra de somente leitura do executor; `static_check_ci02a.py` continua 29/29 e 23/23.
- **Harness 5906 (preparado, não executado):** 12 verificações — estrutura, sem identidade, identificação completa por exemplar, dois exemplares iguais não se fundem, titularidade (alheio/inexistente omitidos; B não vê A), lote, integração com a 5419 (paginação limite 2 + identificação = todos os candidatos; KEEP_ONE com a identidade exata x2; classificados), só leitura, resíduo zero.
- **Não executado:** nenhuma compilação PostgreSQL (sem ambiente isolado).
