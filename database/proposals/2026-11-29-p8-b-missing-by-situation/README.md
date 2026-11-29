# Pokédex P8-B — "O que falta, por situação" (5399 · 5400 · harness 5898)

| Campo | Valor |
|---|---|
| **Rodada** | Consolidação final (2026-11-29), fluxo de **risco baixo**: uma rodada de preparação e uma de execução autorizada. Substitui a rodada A. |
| **Status** | **EXECUTADA NO LIVE E HOMOLOGADA (2026-11-29).** Migration única 5399+5400: PRE PASS, migration exit 0, POST PASS (`run-20261129T233331Z`). Validação 5898 v1.3: PASS funcional (`run-20261129T234403Z`, sentinela `P8BOK: 5898 PASS`). Cópia canônica: `database/schema/5399_5400_create_pokedex_missing_by_situation_reads.sql`, idêntica do `begin;` ao `commit;`; só o bloco Status difere. A interface da P8-B continua pendente. |
| **Decisões** | D1–D6 aprovadas pelo proprietário (não reabertas). |
| **Risco baixo — condições** | Leituras novas, só do titular; nenhuma permissão, política, compartilhamento ou contrato de segurança existente é alterado. Se isso mudar, o pacote deixa de ser elegível a este fluxo. |
| **Contratos existentes** | Nenhum alterado: 5204, 5211, 5201, 5102 e R1 ficam como estão. 5204/5211 são conferidas por md5 no PRE, na migration e no POST. |

## 1. Esboço de consumo (antes do SQL)

O esboço não implementa interface. Para cada elemento, indica o campo e a origem.

**Abreviações dos campos usadas nas tabelas:**

| Abreviação | Campo completo |
|---|---|
| `..._names` | `elsewhere_collection_names` |
| `..._archived` | `elsewhere_collection_archived` |
| `..._count` | `elsewhere_collection_count` |
| `elsewhere_archived_count` | (sem abreviação) |

### 1.1 Resumo na P8-A ("Meu progresso", bloco "Onde posso avançar")

A completude e as leituras atuais da P8-A não mudam. Entra só uma faixa "O que falta", lida da 5399.

| Elemento | Campo | Apresentação |
|---|---|---|
| Total de faltantes | 5399 `SCOPE.missing_count` | "O que falta: 680 Pokémon" |
| Três situações | `SCOPE.available_count` · `elsewhere_count` · `not_found_count` | Faixa proporcional com texto e número (nunca só cor): "208 prontos · 71 em outra coleção · 401 sem carta reconhecida". Cada parte leva ao detalhe já filtrado por situação. |
| Por geração | linhas `GENERATION` (`generation_code`, mesmos campos) | As linhas de geração que já existem na P8-A ganham o link "ver o que falta" para o detalhe filtrado por geração. Nenhuma lista nova. |
| Acesso ao detalhe | — | `/pokedex/meu-progresso/[id]/faltam?situacao=&geracao=` |
| Aviso D5 | `SCOPE.held_unlinked_count` > 0 | "N Pokémon têm carta nesta coleção sem vínculo." Link para o detalhe. |
| Aviso D4 | `SCOPE.unidentified_copies` / `unidentified_cards` > 0 | Uma linha discreta com os dois números; o texto completo fica no detalhe. |

Os "prontos" da P8-A continuam vindo da 5211, como hoje. Os da faixa vêm da 5399, que usa a mesma regra. Duas leituras em momentos diferentes podem divergir por instantes se o acervo mudar entre elas; não se trata como erro, e toda conquista relê as duas.

### 1.2 Página de detalhamento da P8-B

| Elemento | Campo | Apresentação |
|---|---|---|
| Filtro de situação | 5399 `SCOPE.*_count` (contagem em cada aba) | Abas no desktop; segmentos com rolagem horizontal no celular; no endereço (`situacao`) |
| Filtro de geração | 5399 linhas `GENERATION` (código e contagem da situação escolhida) | Chips "Todas" + gerações do escopo, com a contagem; no endereço (`geracao`). Fora do escopo: não aparece. |
| Lista paginada | 5400 com `p_limit` 60 e `p_offset`; `total_count` | "Mostrar mais" incremental; ordem por número nacional |
| Espécie | `position_number`, `species_name`, `species_artwork_path`, `species_id` | Arte da espécie, "Nº 025 · Pikachu" |
| Quantidades | `copies_available` (pronto) · `copies_elsewhere` (em outra coleção) | "2 cartas livres" / "1 carta em outra coleção" |
| Outras coleções (D3/D6) | `..._names[i]` com `..._archived[i]` (alinhados); `..._count`; `elsewhere_archived_count` | Até 3 nomes, ativas primeiro; arquivada com o selo discreto "arquivada"; "+N outras" quando `count > 3`; se houver arquivadas entre as ocultas: `elsewhere_archived_count − arquivadas exibidas`. Sem ação de mover. |
| Ação "pronto" | `generation_code` | Lote "Completar com o acervo" já filtrado pela geração (componente atual) |
| Aviso D5 | `held_unlinked` | Na linha: "Você tem uma carta deste Pokémon nesta coleção, sem vínculo — vincule pelo painel". Abre o painel da posição (componente atual, por `position_number`). |
| Aviso D4 | 5399 `SCOPE.unidentified_copies` / `unidentified_cards` | Uma vez no topo de "Sem carta reconhecida no acervo": "N exemplares de M cartas Pokémon do seu acervo ainda não têm espécie identificada e não entram nesta classificação." |

**Estados da página:**

| Situação | Origem | O que a página mostra |
|---|---|---|
| Coleção completa | `SCOPE.missing_count = 0` | "Nada falta", com link de volta ao progresso |
| Lista vazia na situação ou geração | `total_count = 0` | Texto da própria situação, por exemplo "Nenhum Pokémon pronto nesta geração" |
| Carregando | — | Esqueleto da grade com a geometria final |
| Erro | — | Aviso e "Tentar novamente"; nunca zero |
| Coleção arquivada, de outra pessoa ou não Pokédex | 5399 sem linhas | Mesmo tratamento da P8-A: arquivada mostra o caminho para reativar; as outras, 404 |

**Celular e desktop:** grade de 2 colunas no celular e de 4 a 6 no desktop; alvos de toque de pelo menos 44 px; filtros acima da lista e no endereço da página.

**Ativas × arquivadas:** distinguíveis sem ambiguidade. Cada nome exibido tem o indicador na mesma posição do vetor. A ordem "ativas primeiro" garante que as arquivadas exibidas sejam as últimas. `elsewhere_archived_count` informa quantas arquivadas existem no total, inclusive além das três exibidas.

**Gate do esboço:** nenhuma decisão de produto nova e nenhuma incompatibilidade. O SQL foi regenerado.

## 2. Contrato final

### 5399 — `get_my_pokedex_missing_summary(p_collection_id uuid)`

Linhas `GENERATION`, uma por geração do escopo, na ordem; depois **uma** linha `SCOPE` (`generation_code` nulo) com os totais.

| Coluna | Significado |
|---|---|
| `row_kind` | `GENERATION` ou `SCOPE` |
| `generation_code`, `generation_ordinal` | Geração (nulos na `SCOPE`) |
| `scope_total` · `owned_count` · `missing_count` | `missing = scope − owned` |
| `available_count` · `elsewhere_count` · `not_found_count` | Faltantes por situação; **soma = `missing_count`** |
| `held_unlinked_count` | D5: faltantes com carta da espécie nesta coleção sem vínculo. Informativo, fora da soma. |
| `unidentified_copies` · `unidentified_cards` | D4: exemplares e cartas distintas de cartas **Pokémon** do acervo **sem espécie principal**, fora desta coleção. **Globais ao acervo:** só na linha `SCOPE` (nulos nas linhas de geração); nunca somar. |

**N3:** o consumidor soma só `GENERATION`, ou lê os totais prontos da `SCOPE`. Escopo vazio ainda devolve a linha `SCOPE`, com zeros e as contagens D4. Coleção alheia, inexistente, **arquivada** ou que não é Pokédex devolve **zero** linhas, como na 5211. Sem sessão, `28000`.

### 5400 — `get_my_pokedex_missing_positions(p_collection_id, p_situation, p_generation_code default null, p_limit default 60, p_offset default 0)`

- **Situação:** `AVAILABLE` · `ELSEWHERE` · `NOT_FOUND`; qualquer outra, inclusive `OWNED`, retorna `22023`.
- **Geração:** filtro opcional; fora do escopo, zero linhas.
- **Página:** `p_limit` de 1 a 500 e `p_offset` de 0 a 2000; fora disso, `22023`. Com o escopo máximo de 1.025, 500 por página cobrem tudo com até 3 páginas; a interface usa 60.
- **Ordem:** determinística, por `position_number, pokedex_position_id`.

**Devolve:** `pokedex_position_id`, `position_number`, `species_id`, `species_name`, `generation_code`, `generation_ordinal`, `species_artwork_path`, `situation`, `copies_available`, `copies_elsewhere`, `held_unlinked`, `elsewhere_collection_names` (até 3), `elsewhere_collection_archived` (alinhado aos nomes), `elsewhere_collection_count` (total), `elsewhere_archived_count` (arquivadas no total), `total_count`.

**Nunca devolve** ids de exemplar, alocação, local, preço ou de outras coleções.

**B1 (D6):** nomes e indicadores saem da mesma agregação, com a mesma ordem (arquivada, nome, id); os vetores ficam alinhados por construção. A regra `ELSEWHERE` não muda: coleções arquivadas continuam contando, como na 5204.

**N1:** a condição `p.st = 'ELSEWHERE'` está **dentro** do subquery dos nomes, então o acervo não é varrido para as outras situações.

### Regras

**Reaproveitadas, sem mudança:**
- **Escopo:** 5103/5204/5211.
- **Conquista:** posição com vínculo desta coleção (5102/5103/5204).
- **Precedência da 5204:** `OWNED` → `AVAILABLE` (cópia **livre** com a espécie principal) → `ELSEWHERE` (cópias só em **outras** coleções) → `NOT_FOUND`. Uma situação por posição, porque existe uma posição por espécie em cada Pokédex (`uq_pokedex_position_pokedex_species`).
- **"Pronto":** a regra da 5211.

**Fixadas nesta proposta:**
- A 5204 não filtra a categoria da carta; a 5211 filtra `POKEMON`. Aqui se usa o filtro da 5211. As duas regras coincidem por causa do gatilho `trg_010_enforce_card_primary_species_category`, que o PRE exige.
- **D5:** "na coleção, sem vínculo" é um estado válido (vínculo retirado pela 6124). A 5204 ignora essas cartas, e a posição segue a precedência normal. Aqui ele vira só um indicador, fora da soma; completude e lote não mudam. **0 casos no LIVE.**
- Variantes, acabamentos e idiomas nunca definem pendência (D2).

## 3. Segurança e integridade

- **Autenticação:** obrigatória; sem sessão, `28000`.
- **Titularidade:** a fronteira (titular, coleção Pokédex **ativa**) é aplicada **antes** de qualquer leitura do acervo.
- **Isolamento:** os nomes de coleções são filtrados pelo titular; outra conta recebe zero linhas, sem revelar se a coleção existe.
- **Execução:** só `authenticated`; `anon`, `service_role` e PUBLIC revogados. O postcheck da migration e o POST conferem.
- **Funções:** `SECURITY DEFINER`, `STABLE`, `search_path` vazio.
- **Escrita:** nenhuma sobre o acervo. 5204/5211 conferidas por md5.

## 4. Pacote e sequência de execução

| Arquivo | Papel |
|---|---|
| `5399_5400_create_pokedex_missing_by_situation_reads.sql` | **Migration única e transacional (N2):** precheck, criação de 5399 e 5400, revogações, postcheck. As duas entram juntas ou nenhuma. |
| `P8B_PRE_readonly.sql` · `P8B_POST_readonly.sql` | Gates do executor v1.4, sem chave de barreira |
| `P8B_MANIFEST.txt` | PRE → migration → POST |
| `ROLLBACK_5399_5400.sql` | Remove só as duas funções, conferidas por md5 |
| `5898_validate_pokedex_missing_by_situation.sql` · `P8B_VALIDATION_MANIFEST.txt` | POST (gate) → 5898 (transação revertida) |
| `build_p8b.py` · `static_check_p8b.py` | Gerador; verificação estática **mínima**: 19/19, com 9/9 mutações |

Os artefatos da rodada A (duas migrations e duas reversões separadas) foram **removidos** do pacote; o verificador estático falha se algum deles reaparecer (O1).

**Corpos (md5):**
- 5399: `3cdcf4f15a15a3e77be8ec7b7127ef28`;
- 5400: `46175b6eb5e03da919cd23f02b16642a`.

Os sha256 saem do `build_p8b.py`.

**Execução, após autorização:** PRE → migration → POST (`P8B_MANIFEST.txt`) → 5898 (`P8B_VALIDATION_MANIFEST.txt`) → medição (§6).

Se uma etapa falhar: parar e relatar o estado efetivo. Falha na migration não persiste nada. Falha depois do POST deixa as funções criadas, inofensivas porque só leem e nada as usa ainda; o próximo passo é decidido pelo proprietário, sem rollback presumido.

## 5. Validação 5898 (v1.1)

Roda em transação `REPEATABLE READ` revertida: todas as leituras no mesmo snapshot, então qualquer diferença é defeito, não concorrência. As comparações usam **fontes existentes e independentes**:
- R1 (`get_my_collection`);
- 5211 (prévia do lote);
- 5204 (grade);
- para D4, D5 e D6, contagens diretas escritas à parte e calculadas pelo dono do banco antes da troca de papel.

| § | Prova |
|---|---|
| 2 | Linhas `GENERATION` somam; a `SCOPE` é igual à soma; soma das situações = faltantes; D4 só na `SCOPE` |
| 3 | Escopo e conquistados = R1 |
| 4 | Prontos = 5211, no escopo e por geração |
| 5 | Situações = estados da 5204 |
| 6a | Lista: total = resumo, sem repetição |
| 6b | **Paginação:** páginas de 60 concatenadas = página de 500 (sem repetição ou omissão) |
| 6c | **Filtro por geração:** total da lista = resumo, para cada geração e situação |
| 7 | Nenhuma posição em duas situações |
| 8a/8b | Geração inexistente e **geração catalogada fora do escopo** → vazio (8b só se existir) |
| 9a/9b | **D6:** nomes e indicadores alinhados, até 3, ativas antes de arquivadas, `archived_count` coerente; nada fora de `ELSEWHERE` |
| 9c | **D6 independente:** soma de coleções e de arquivadas = pares calculados à parte |
| 10a/10b | **D4 e D5 independentes** |
| 11 | Recusa de `OWNED`, de limite acima de 500 e de offset acima de 2000 (`22023`) |
| 12 | **Coleção que não é Pokédex** → zero linhas (se existir) |
| 13 | **Sem sessão** → `28000` nas duas funções |
| 14 | Outra conta → zero linhas |
| 1 | `anon` sem EXECUTE |

**Não coberto com dados reais** (exigiria escrita no LIVE): um caso real de D5, coleção-alvo arquivada e mais de três outras coleções. A lógica desses casos é verificada pelas condições de 9a, 9c e 10b quando houver dados.

## 6. Desempenho

**Evidência anterior** (LIVE, 2026-11-29, consultas **equivalentes** com valores fixos, `EXPLAIN ANALYZE`, dados aquecidos, acervo real de 4.539 exemplares, escopo de 1.025):

| Consulta equivalente | Tempo |
|---|---|
| Resumo, primeira formulação (a partir do catálogo) | 811 ms |
| Resumo, formulação adotada (acervo lido uma vez a partir do inventário) | ≈ 42 ms |
| Lista "sem carta", página de 500 (401 linhas), condição dos nomes **fora** do subquery | ≈ 310 ms |
| Mesma lista, condição **dentro** do subquery (adotada, N1) | ≈ 44 ms |

Esses números são das consultas equivalentes, **não** das funções finais. A primeira execução e o plano genérico do plpgsql (depois de 5 chamadas) não foram medidos. O custo dominante é ler o acervo do titular (≈ 32 ms) e cresce com o número de exemplares. Nenhum índice novo é proposto.

**Protocolo da rodada de execução** (funções reais, como `authenticated`, claim do titular, transação revertida):

1. A primeira chamada de cada função, numa sessão nova, registrada à parte.
2. De 6 a 8 chamadas seguintes na mesma sessão, para observar o plano genérico.
3. Casos:
   - 5399;
   - 5400 em `AVAILABLE`, `ELSEWHERE` e `NOT_FOUND`;
   - páginas de 60 e de 500.
4. Por chamada, registrar o tempo de banco (`EXPLAIN (ANALYZE, BUFFERS)`: planejamento e execução, buffers) e o tempo de ponta a ponta da RPC (relógio do cliente), separados.
5. Apresentar todos os valores (mínimo, mediana, máximo), sem arredondar. O custo da interface é medido depois, na implementação.

## 7. Riscos residuais

1. **O SQL final não foi executado nesta rodada.** O envelope plpgsql e as partes novas (`grouping sets`, os vetores da D6) nunca rodaram no LIVE, e a 5898 v1.1 também não. Falha na migration é atômica; falha no harness é revertida e só exige correção.
2. **Regras replicadas, não chamadas.** Mudanças futuras em 5204/5211 exigem revisar 5399/5400; o md5 no PRE impede implantar sobre versões diferentes.
3. **Custo proporcional ao acervo:** cada chamada relê o acervo do titular; a página da P8-B faz isso duas vezes (resumo e lista).
4. **Dados para homologar:** uma única coleção Pokédex no LIVE e nenhum caso real de D5 ou de mais de três outras coleções.
5. **Executor:** a 5898 vai em modo `write` (`--yes`) e termina em `rollback`. Confirmar no `-Simular` como a CLI do Supabase trata o `begin`/`rollback` explícito.

## 8. Rodada B — gate P0 (2026-11-29)

**Preflight:**

| Item | Resultado |
|---|---|
| Artefatos idênticos à saída do gerador e static check 19/19 | PASS |
| Pasta sem artefatos da rodada A | PASS |
| `supabase/.temp/linked-project.json` = projeto LIVE | PASS |
| SELECT do PRE pelo conector, como evidência (não substitui o gate do executor) | PASS: `postgres`, PG 17.6, funções ausentes, 5204/5211 canônicas, gatilho de categoria presente, `dependencias_md5 = 87241c8a…` |
| `-Simular` do executor | **NÃO EXECUTADO** (PowerShell e CLI só na máquina do proprietário) |
| Execução PRE → migration → POST | **NÃO EXECUTADO** |

**Canal da 5898.** O executor envia os arquivos pela Management API (`supabase db query --remote`). Esse canal roda o texto inteiro numa transação implícita (`e1e2/README.md` §11, prova `G2A-PROOF-01`). Com `BEGIN` explícito, um erro deixa a conexão do pool num bloco de transação falho.

O isolamento dos dados está garantido de qualquer modo, porque a 5898 não contém escrita. Ainda assim, recomenda-se a variante de canal mínima (v1.2):

- trocar o `begin isolation level repeatable read;` por `set transaction isolation level repeatable read;`;
- trocar o `reset role; select '5898 PASS'; rollback;` por uma sentinela `raise exception using errcode = 'P8BOK'`.

A transação implícita passa a ser sempre abortada. PASS = SQLSTATE `P8BOK`; qualquer outro erro, ou a ausência de erro, = FAIL. A mudança depende de decisão do proprietário, com novo hash e novo manifesto de validação.

## 9. Rodada B — implantação, 5898 v1.2 e desempenho (2026-11-29)

**Implantação, conferida no registro `run-20261129T233331Z` (pasta `Downloads\mmkyu-runs`, lido):**

- PRE: os 6 booleanos `true` e `dependencias_md5 = 87241c8a…`;
- migration: exit 0;
- POST: os 6 booleanos das funções `true`, e `dependencias_md5` igual ao do PRE;
- sha256 dos três arquivos = manifesto `b46be522…`;
- resultado: PASS.

**Estado no LIVE, só leitura (conector):**

- 5399: md5 `3cdcf4f1…`; 5400: md5 `46175b6e…`.
- As duas: dono `postgres`, definer, STABLE, `search_path` vazio, ACL `{postgres=X, authenticated=X}`; `anon`, `service_role` e `authenticator` sem EXECUTE.
- 5204 (`79d2cd33…`) e 5211 (`2bdd2a75…`) inalteradas.
- Resumo como titular: 9 linhas de geração + 1 linha de escopo; 1.025 / 345 / 680 = 208 + 71 + 401; D5 = 0; D4 = 212 exemplares / 88 cartas, só na linha de escopo.
- Igual a R1 (1.025 / 345) e ao lote (208).
- Lista "em outra coleção": 71 linhas, nomes e indicadores alinhados em todas; 77 coleções no total, 0 arquivadas, no máximo 2 por espécie.

**5898 v1.2 (só a moldura de canal; verificações 0–14 da v1.1 idênticas):**

- Primeira instrução `set transaction isolation level repeatable read`; sem `BEGIN`/`ROLLBACK`.
- Sentinela terminal `raise exception using errcode = 'P8BOK', message = '5898 PASS'`, que aborta sempre a transação implícita.
- **PASS = o executor registra exatamente o erro `P8BOK: 5898 PASS`.** Qualquer outro erro, ou nenhum erro, = FAIL.
- Hashes: `5898` = `e77d78ac…`; `P8B_VALIDATION_MANIFEST.txt` = `d5a19550dd1f4fc0a1744a2a67c79d368ebb7058c4ea9f21e408600849fa6dea`.
- O executor vai marcar o passo 2 como erro (exit ≠ 0), porque a sentinela aborta de propósito. O resultado é lido no stderr do passo 2.

**Desempenho das funções reais** (ms, tempo do servidor, medido com `clock_timestamp()` em volta de cada chamada, dentro de um bloco `DO`, como `authenticated` com o claim do titular, na MESMA sessão; 1 sessão por combinação; acervo de 4.539 exemplares; escopo de 1.025):

| Chamada | Linhas | 1ª chamada | Seguintes (7): mín · mediana · máx |
|---|---|---|---|
| 5399 resumo | 10 | 43,59 | 28,81 · 32,55 · 33,37 |
| 5400 pronto, página de 60 | 60 | 44,97 | 29,48 · 31,39 · 35,84 |
| 5400 pronto, página de 500 | **208** (não preenche 500) | 45,42 | 31,18 · 32,03 · 34,52 |
| 5400 em outra coleção, página de 60 | 60 | 73,45 | 59,18 · 59,75 · 61,44 |
| 5400 em outra coleção, página de 500 | **71** (não preenche 500) | 81,51 | 64,15 · 65,22 · 67,28 |
| 5400 sem carta, página de 60 | 60 | 44,87 | 34,80 · 36,62 · 46,82 |
| 5400 sem carta, página de 500 | **401** (não preenche 500) | 56,21 | 31,55 · 33,12 · 34,78 |

**Limitações da medição:**

- É tempo do banco, sem rede, sem PostgREST e sem a aplicação; não é latência de ponta a ponta.
- A "1ª chamada" é a primeira desta sessão. O conector pode reutilizar uma conexão do pool, e os dados já estavam no cache de páginas. Não é uma medição a frio.
- Nenhuma página de 500 ficou cheia: os tamanhos reais são 208, 71 e 401.
- "Em outra coleção" custa cerca de 30 ms a mais: os nomes releem o acervo materializado uma vez por linha. Coerente com o desenho e sem anomalia; uma otimização futura seria agregar os nomes por espécie uma única vez, mas não nesta rodada.
- Comparação com as consultas equivalentes (≈ 42 ms e ≈ 44 ms): as funções reais ficaram na mesma faixa ou abaixo. Os métodos diferem (`EXPLAIN ANALYZE` × relógio no plpgsql).

## 10. 5898 v1.3 — correção do erro 42601 (2026-11-29)

**Execução da v1.2:** `run-20261129T233928Z`, passo 2: `ERROR: 42601: syntax error at end of input`, `LINE 197`. A sentinela não foi alcançada; resultado **FAIL**.

**Causa raiz: sintaxe do próprio arquivo** (não é gerador, transporte nem canal).

- O PL/pgSQL lê a condição de um `IF` até o **primeiro** `THEN`.
- Em `if v_5204 <> case v_sit when 'AVAILABLE' then …`, a condição vira `v_5204 <> case v_sit when 'AVAILABLE'`, uma expressão incompleta. Daí "end of input", com o cursor exatamente antes do primeiro `then`.
- A `LINE 197` é a linha 197 do arquivo enviado, idêntica à do repositório: o texto chegou inteiro, sem divisão nem truncamento.
- O erro de compilação aconteceu no bloco `DO` das verificações, antes de executá-lo. A transação implícita foi abortada e não havia escrita.
- O mesmo padrão existia na linha 222 (§6c).

**Correção mínima:** `CASE` entre parênteses nas duas condições. Nada mais muda: as verificações 0–14, as fontes canônicas, a moldura de canal e a sentinela `P8BOK` continuam como estavam.

**Prevenção:** a verificação estática ganhou o item V4, que barra qualquer `IF`/`ELSIF`/`WHILE` com `CASE` sem parênteses, mais uma mutação correspondente.

**Limite da verificação:** não há PostgreSQL local. O SQL **não foi compilado** antes da nova execução; só a regra que causou o erro é verificada estaticamente.

**Hashes:** `5898` = `67f637c4…`; `P8B_VALIDATION_MANIFEST.txt` = `8ab3e6ff7e1463bcb3c1d89c7ec099f436fc5da731eed099a2e6185ffb523938`.

## 11. Registro formal da validação 5898 v1.3 (2026-11-29)

| Item | Valor |
|---|---|
| Versão | 5898 **v1.3**, sha256 `67f637c46956565a7d9902f3fd3cd20772dfa95e047245ff2195d5e294d579c8` |
| Manifesto | `P8B_VALIDATION_MANIFEST.txt`, sha256 `8ab3e6ff7e1463bcb3c1d89c7ec099f436fc5da731eed099a2e6185ffb523938` |
| Registro | `run-20261129T234403Z` (executor v1.4, papel `postgres`), lido |
| Passo 1 (POST, gate) | exit 0, gate aprovado; `dependencias_md5 = 87241c8a…`, igual ao da implantação |
| Passo 2 (5898) | exit 1; stderr: `ERROR: P8BOK: 5898 PASS` (`CONTEXT: … inline_code_block line 3 at RAISE`) |
| Estado do executor | **STOP** ("erro no passo 2 (exit 1)") — esperado |
| **Resultado funcional** | **PASS** |

**Por que o STOP do executor não é falha:** a 5898 termina com uma sentinela que **sempre** aborta a transação implícita da Management API, para que nada persista. O executor trata qualquer erro como STOP. O código `P8BOK` só existe nessa sentinela, que é a última instrução e só é alcançada se nenhuma verificação anterior falhar: qualquer `5898 FAIL n`, ou outro erro, interromperia o texto antes dela. O exit 1 com exatamente `P8BOK: 5898 PASS` é, portanto, o resultado PASS do harness. A transação foi desfeita, e o texto não tem nenhuma escrita.

**Verificações cobertas pelo PASS** (todas executadas; nenhuma levantou `FAIL`):

- **0–2:** alvo definido; expectativas independentes calculadas; `anon` sem EXECUTE; partição das situações por geração e no escopo; linha SCOPE = soma das gerações; D4 só na SCOPE.
- **3:** escopo e conquistados = R1.
- **4:** prontos = 5211, no escopo e em cada geração.
- **5–6:** situações = 5204; lista = resumo, sem repetição; páginas de 60 = página de 500; filtro por geração = resumo, em cada geração e situação.
- **7:** nenhuma posição em duas situações.
- **8:** geração inexistente vazia; geração fora do escopo só se existir — no LIVE todas as gerações catalogadas estão no escopo, então o caso 8b não teve alvo.
- **9:** D6 com nomes e indicadores alinhados, ativas primeiro, totais iguais aos pares independentes — no LIVE, 0 coleções arquivadas e no máximo 2 coleções por espécie.
- **10:** D4 (212 / 88) e D5 (0) iguais às contagens independentes.
- **11:** recusas `22023`.
- **12:** coleção que não é Pokédex sem linhas — havia coleção de Set do titular.
- **13:** sem sessão → `28000`.
- **14:** outra conta sem linhas.

**Exercitado com dados reais × só pela regra:**

- 8b, D5 com casos reais, coleção arquivada entre os nomes e mais de 3 coleções por espécie não ocorrem nos dados atuais.
- Para esses casos, a 5898 confirmou a regra (contagens independentes iguais e coerência dos vetores), sem exemplos reais.
