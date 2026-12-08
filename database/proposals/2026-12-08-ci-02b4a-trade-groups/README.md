# CI-02B-4a — Leitura paginada dos exemplares classificados — 5421

**Estado: FUNDAÇÃO 5421 IMPLANTADA E VALIDADA NO LIVE (2026-12-08).** Implantação `run-20261208T192249Z` (manifesto `9ac91ffa…`): PRE PASS (`ci02a_intacta` true, `trade_5419_md5` = `b747e019192aed9fc9fe35e191afe142`) → 5421 v1.1 exit 0 → POST PASS (funções, sem sobrecarga, corpos `6c1b829b…`/`39c70e46…`, 5420 intacta, descoberta fechada; `trade_5419_md5` e `trade_5420_md5` = `e9af8d994e8b9a7ca0fdf2fd8ca2f6e7` iguais ao PRE). Harness 5907 v1.1 `run-20261208T192421Z` (manifesto `1f70f28e…`): gate inicial PASS, `C4AOK`, 18/18, `failed_count=0`, `trap_intact=true`, `duration_ms=1736`, PostgreSQL 17.6 (`170006`), transação abortada pela sentinela. Conferência posterior `run-20261208T192614Z` (manifesto `58ab88fa…`): POST PASS → ausência de resíduo PASS, mesmas chaves md5. Cópia canônica `database/schema/5421_create_trade_group_reads.sql` (bytes idênticos, `f4a980e6…`). Auditoria independente antes da execução: sem BLOCKER/HIGH; M1–M5 corrigidos. Ressalvas aceitas: OFFSET sob alteração concorrente entre páginas (inerente; a interface relê após cada ação); lista de exemplares por grupo sem teto; custo O(exemplares classificados do titular) por chamada, medido só até 2.004 exemplares; rollback preparado fora de manifesto. **Próximo: interface CI-02B-4a — página Disponíveis para troca.**

**Cópia canônica:** a migration vai para `database/schema/5421_create_trade_group_reads.sql` (bytes idênticos) só depois do PASS no LIVE, como foi feito com a 5419 e a 5420 (CLAUDE.md: scripts entram em `database/schema/` só depois de confirmadamente executados).

## Contrato

### `get_my_trade_groups(p_state, p_search, p_card_set_id, p_language, p_rarity, p_conditions, p_limit, p_offset)`

| Parâmetro | Valor |
|---|---|
| `p_state` | `AVAILABLE` (Disponíveis para troca) ou `NOT_NEGOTIABLE` (Cartas protegidas). Obrigatório. |
| `p_search` | Nome ou número, até 100 caracteres. Mesma regra do painel CI-02B-2 (`lib/troca/trade.ts`, `groupMatches`): nome sem acento/caixa; número completo com ou sem `#`, zeros e total (`SWSH095`, `#swsh095/307`, `58/102`, `058`); número com letras também por início (`swsh09`); Set por início do código ou trecho do nome (sem `/`). Curingas do usuário são literais. |
| `p_card_set_id` | Card Set (uuid; o código só é único por expansão). |
| `p_language` | Código do idioma do exemplar (`pt-BR`, `en`, …). |
| `p_rarity` | Código canônico da raridade (`rarity.code`, caixa indiferente). |
| `p_conditions` | Códigos de `card_condition` (`M`, `NM`, `LP`, `MP`, `HP`, `DMG`); nulo ou vazio = todas. **Filtra por exemplar antes de agrupar.** |
| `p_limit`, `p_offset` | 1..100 e 0..100000 (página de grupos; padrão 60/0, como a Lista de desejos). |

Uma linha por **grupo** (variante + idioma) da página:

| Campo | Significado |
|---|---|
| `card_variant_id`, `language_code` | chave do grupo (a mesma da 5419, de "Cartas repetidas" e do painel) |
| `card_id`, `card_name`, `collector_number`, `collector_total` | carta |
| `card_set_id`, `card_set_code`, `card_set_name` | Set |
| `rarity_code`, `rarity_name` | raridade canônica (`card.rarity_id` → `rarity`; obrigatória no catálogo) |
| `variant_label`, `is_default_variant` | rótulo "acabamento · tiragem · contexto", igual à 5420/5163 |
| `image_path_pt`, `image_path_en` | frente primária ativa, igual à 5420/4032 (só das cartas da página) |
| `copy_count` | exemplares do grupo que atendem aos filtros |
| `state_copy_count` | exemplares do grupo neste estado, sem o filtro de condição ("2 de 3") |
| `copies` | `[{physical_card_id, condition_code, classified_at}]`, na ordem da condição canônica, data e id — os ids para as ações individuais |
| `total_groups`, `total_copies`, `total_cards`, `total_sets` | do **conjunto filtrado inteiro**, não da página |

- **Ordem estável:** Set mais recente primeiro (data de lançamento, ordem, código, id) → ordem editorial do número → variante padrão primeiro → ordem da variante → idioma → chave do grupo (desempate único). Mesma página, mesma resposta.
- **Valores velhos na URL:** Set, idioma ou raridade inexistentes = 0 linhas, sem erro.
- **Erros (22023):** `INVALID_STATE`, `INVALID_PAGE`, `INVALID_SEARCH` (> 100), `INVALID_CONDITION` (código desconhecido, nulo, não unidimensional ou mais de 12). Sem sessão: 28000 `NOT_AUTHENTICATED`.

### `get_my_trade_group_facets(p_state)` → jsonb

Indicadores e opções do estado inteiro (sem filtros): `copies`, `groups`, `cards`, `sets`; `card_sets [{id, code, name, copies}]` (mais recente primeiro), `languages [{code, copies}]`, `rarities [{code, name, copies}]` (ordem do catálogo), `conditions [{code, copies}]` (ordem canônica). Só opções presentes.

### Fronteiras

- **Fonte única:** a classificação vem de `trade_availability` (5419), lida e nunca recalculada. A 5421 não decide elegibilidade, idade nem Rede: disponibilizar um protegido continua passando por `get_my_trade_states` (motivo do bloqueio) e `set_my_trade_classification` (5419), na interface.
- **A 5420 fica intacta:** a 5421 repete o rótulo e a imagem com as mesmas regras, mas não chama nem altera a 5420 (PRE e POST conferem o corpo do LIVE `770805c8…`).
- **Privacidade:** SECURITY DEFINER, `search_path` vazio, estáveis, `auth.uid()` obrigatório; só o inventário do titular (pela classificação e pelo exemplar). EXECUTE só para `authenticated`. Não lê localização, coleção, fichário, preço, Rede nem outro colecionador.
- **Menores (D3):** a leitura não depende da idade.

## Desempenho e paginação

- **Custo por chamada:** só as linhas do titular no estado pedido, pelo índice `ix_trade_availability_inventory_state (inventory_id, state, physical_card_id)`; junções por chave primária (exemplar, variante, carta, Set, raridade, idioma); imagens e lista de exemplares (JSON) só dos até 100 grupos da página; o conjunto filtrado inteiro só é contado. Proporcional aos exemplares classificados do próprio titular (limitado ao acervo dele), nunca ao banco.
- **Por que a página relê o conjunto do titular:** filtros e totais coerentes exigem o conjunto filtrado; é o mesmo desenho da Lista de desejos (5350), aceito para "centenas a milhares por usuário". Com 10.000 exemplares classificados são ~10.000 leituras por índice por chamada; se algum dia passar disso, o caminho é materializar contagens — não é o caso previsto.
- **Comparação com o painel:** a página de 60 grupos troca ~13 chamadas e ~1 MB (painel com 3.163 exemplares) por 2 chamadas (página + indicadores) e só os grupos visíveis.
- **Paginação por deslocamento** sobre uma ordem total: estável enquanto a classificação não muda; se o titular mudar algo entre páginas, a página seguinte reflete o estado novo (mesmo comportamento da Lista de desejos; a interface relê após cada ação).
- **Prova no harness (6.1/6.2):** 2.004 exemplares em 82 grupos; páginas de 30 cobrem todos os grupos sem repetir, somam 2.004 e repetem os totais; última página parcial; tempo da página de 100 medido (limite do ensaio: 3 s).
- **`EXPLAIN` não executado** (sem ambiente isolado). Opcional, depois da implantação e só com autorização: `explain (analyze, buffers)` de uma chamada como o próprio titular.

## Arquivos (sha256)

| Arquivo | sha256 |
|---|---|
| `5421_create_trade_group_reads.sql` | `f4a980e6d88faa333614c062e88e9bf16a000ec8a40266cf77356227088b81d2` |
| `CI02B4A_PRE_readonly.sql` | `b2da48b6774e9dc01823a16395c4e72f8465e8ecf5934f6f832cece41c1bf7dd` |
| `CI02B4A_POST_readonly.sql` (gerado) | `ce84ebeb4b4ada2bc2a553e71eb353fd0bb1d814fe449ae2de8489f88507f03c` |
| **`CI02B4A_MANIFEST.txt`** (PRE → 5421 → POST) | `9ac91ffab5145d23dc4c4d53ce1b8c9d2c3163f7748130e13fdf2fa1f537e8e1` |
| `ROLLBACK_5421.sql` (fora do manifesto) | `92cba6af3f8dafe6bbe797bd29e1a7a20c34cd95c24b7054cc5095e2cd71b52c` |
| `5907_validate_ci02b4a_trade_groups_HARNESS.sql` | `ea86760a05786eb502d02d1ebf0c4174b3ce19575910f82dcdc4d4ae9aa4b0ba` |
| `5907_RUN_ci02b4a_harness_rollback_MGMTAPI.sql` (gerado) | `27dacb7bb36cdb3f3c7da34aaebd3fe5b50869d1f4923bd4ee3468e4cfabe069` |
| **`CI02B4A_HARNESS_MANIFEST.txt`** (POST → RUN) | `1f70f28e5a8c8207d5129cb2373a9caeb281df0badff7640acba81d81bce4254` |
| `CI02B4A_HARNESS_AFTER_readonly.sql` | `a2f6dccbaedee44d2484067044e131e85b931497e6a4a27323eabc3df3007e26` |
| **`CI02B4A_HARNESS_AFTER_MANIFEST.txt`** (POST → ausência de resíduo) | `58ab88faff7601dd8763b5c3fc21da992b83c86b1687fd9d6883e077211f24a5` |
| `build_ci02b4a.py` | `91ff2e6a2d59ad7f6959570cf392819ca0e22af7f741466b0e8368d5ae132a95` |
| `static_check_ci02b4a.py` | `af8b7bd64e69a42c46eef48373198b4630e8ce84e3c9e8858a63b62bd2194a4a` |

Corpos esperados no POST: `get_my_trade_groups` md5 `6c1b829ba312b89bec5e8efc71a301e0`; `get_my_trade_group_facets` md5 `39c70e4661c24f45785aa5423d678481`. `python build_ci02b4a.py` regenera POST, RUN e manifestos; a moldura é a do 5905/5906 (`build_5905_run.py`, sha256 `f547f7bd…`), trocando só nome da validação, total (18), SQLSTATE (`C4AOK`/`C4ANO`) e o precheck (5419, 5420 e 5421 presentes).

## Gates

- **PRE:** 5421 ausente; impressão da 5419 igual à do LIVE (`ci02a_intacta`, `b747e019…`); 5419 presente (tabela, índice, funções); 5420 com o corpo do LIVE (`770805c8…`); `unaccent`, raridade e tabelas de catálogo; escala de condição canônica; descoberta fechada; `trade_5419_md5` (mesma fórmula do CI-02B-1, excluindo também as duas funções novas — o valor esperado continua `b747e019192aed9fc9fe35e191afe142`) e `trade_5420_md5`.
- **POST:** impressão da 5419 igual à do LIVE (`ci02a_intacta`); as duas funções definer/estáveis/`search_path` vazio, só `authenticated`; sem sobrecarga; corpos com o md5 do arquivo; 5420 intacta; descoberta fechada; `trade_5419_md5` e `trade_5420_md5` iguais aos do PRE.
- **Rollback:** remove só as duas funções; nenhum dado.
- **Conferência posterior do harness:** POST → `CI02B4A_HARNESS_AFTER_readonly.sql` (nenhum usuário `wh907…@example.invalid`, inventário, exemplar, classificação, aviso, expansão `TD_…`, Set "TD Set …" ou carta "TD …" do ensaio; as duas chaves md5 repetidas).

## Validação

- **Executado (offline):** `static_check_ci02b4a.py` 22/22 PASS e 18/18 mutações detectadas (sem filtro de titular, estado ignorado, sem identidade, elegibilidade recalculada, condição depois de agrupar, totais só da página, página sem limite, ordem sem desempate, exemplar sem id, lista sem o filtro de condição, JSON de todos os grupos, raridade inferida, curingas sem escape, busca sem limite, anon, invoker, escrita, condição sem validação); PRE, POST e conferência posterior passam na regra de somente leitura do executor; `static_check_ci02a.py` 29/29 e 23/23, `static_check_ci02b1.py` 16/16 e 10/10 (pacotes anteriores intactos).
- **Harness 5907 v1.1 (preparado, não executado), 18 verificações:** estrutura e identidade (0.1, 0.2); fixture pela 5419 (F.2); estados separados e identificação, sem o sem-marcação nem o de outro titular (1.1, 1.2); identificação igual à 5420 com imagem pt-BR real, nome da raridade, condição e data de cada exemplar (1.3); condição por exemplar antes de agrupar (2.1, 2.2); busca e filtros com termos que distinguem a regra certa da errada (início só com letras, sem início com "/", curingas literais em nome, número e código), valores inexistentes sem erro (3.1, 3.2, 3.3); titularidade e parâmetros inválidos (4.1, 4.2); indicadores e opções (5.1); volume, paginação estável e ordem declarada conferida contra o catálogo (6.1, 6.2); só leitura (7.1); resíduo zero (99.1).
- **Não executado:** nenhuma compilação PostgreSQL (sem ambiente isolado). Erros de sintaxe só aparecem no LIVE; a migration é transacional (falha = nada aplicado) e o harness roda numa transação que sempre aborta.

## Revisão antes da execução no LIVE

1. **Auditoria independente** (STD-005), com só o código e os requisitos: migration, PRE/POST, rollback e harness. Pontos a olhar: regra de busca × painel; filtro de condição antes de agrupar; totais do conjunto filtrado; ordem total; tipos de retorno do `return query` (22 colunas); `#variable_conflict use_column` sem colisão de nomes; harness com resultados esperados corretos.
2. Conferir que `trade_5419_md5` do PRE é `b747e019192aed9fc9fe35e191afe142` e que a 5420 está com `770805c8…` (se não, **STOP**: divergência material).
3. Rodar `python static_check_ci02b4a.py` e `python build_ci02b4a.py` (os hashes devem bater com a tabela acima).
4. Com autorização expressa: executor com `CI02B4A_MANIFEST.txt` → PASS → `CI02B4A_HARNESS_MANIFEST.txt` (PASS = `C4AOK` 18/18, "STOP: erro no passo 2" previsto) → `CI02B4A_HARNESS_AFTER_MANIFEST.txt`.
5. Só então: cópia canônica em `database/schema/`, README/log, e a interface CI-02B-4a.
