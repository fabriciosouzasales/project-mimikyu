# Pokédex P9-2 — leituras do acervo por espécie (5403) e da espécie da variante (5404)

| Campo | Valor |
|---|---|
| Situação | **EXECUTADA e VALIDADA no LIVE (2026-12-03, v1.2 auditada).** 5403/5404 implantadas (`run-20261203T002628Z`) e 5900 PASS pelo verificador (`run-20261203T002704Z`); cópia canônica em `database/schema/`. Ver §7–§8. |
| Risco | **BAIXO-MÉDIO**: duas funções novas, somente leitura, `SECURITY DEFINER`; nenhuma tabela, dado, política ou função existente alterada. O ponto sensível é o isolamento do acervo (D1). |
| Contrato | `docs/05d-colecoes-e-usuarios.md` §Pokédex P9 (P9-01 "No meu acervo", P9-04 carta → espécie; D1–D5) |
| Padrão | STD-005 (V03–V14 aplicáveis; V02 não se aplica) |

## 1. Por que leituras novas (lacunas comprovadas)

| Necessidade | Contrato existente | Por que não atende |
|---|---|---|
| Itens do meu acervo de uma espécie | 5220/5261 `get_my_inventory_items` | sem filtro de espécie; a busca por nome não é a espécie principal (D2) |
| | `get_my_inventory_item_copies` | um item por vez (variante + idioma), sem espécie |
| | 5204 `get_my_pokedex_positions` | contagens por posição de UMA coleção Pokédex; sem itens; exige coleção |
| | 5208 `get_my_pokedex_link_candidates` | só exemplares LIVRES, por posição de uma coleção |
| | `get_catalog_cards_for_species` | catálogo, não o acervo |
| Espécie de uma variante | nenhum | `card_primary_species` tem RLS só para administradores (`catalog_admin_select`) |

Nenhuma função existente é alterada (PRE/POST conferem o md5 das quatro vizinhas).

## 2. Contratos

**5403 `get_my_species_inventory_items(p_national_dex_number, p_limit = 12 [1..60 por chamada], p_offset = 0 [0..10000], p_sort = 'SET_NUMBER' | 'RECENT')`** — uma linha por item (Card Variant + idioma, o grupo do Meu acervo) do Inventory do usuário da sessão cuja carta tem a espécie principal pedida, nas duas ordens do Meu acervo (mesmas chaves da 5261, com desempate total). O limite é da CHAMADA, não da navegação: a interface avança o deslocamento até o fim. Colunas de apresentação iguais à 5261 (etiqueta, imagem, códigos de acabamento) e contagens: `copies_total`, `copies_free` (sem `collection_allocation`), `copies_allocated` (com allocation, em qualquer coleção); totais da espécie em todas as linhas (`items_total`, `copies_sum`, `free_sum`, `allocated_sum`).

**5404 `get_card_variant_species(p_card_variant_id)`** — `national_dex_number`, `species_name` da espécie principal da carta; zero linhas sem correspondência. Dado de catálogo (o mesmo mapa que `get_catalog_cards_for_species` já expõe no sentido inverso).

Regras: espécie = `card_primary_species` (PK `card_id` → uma espécie por carta); livre + alocado = total (UNIQUE `physical_card_id` na allocation); **alocado ≠ vinculado à Pokédex ≠ conquistado** (conquista continua na 5204/5102); local físico (`storage_container`) fora; carta sem espécie nunca aparece; nada por nome.

## 3. Evidências da rodada A (somente leitura no LIVE, 2026-12-02)

- PRE executado pelo conector, só como evidência: todos os booleanos `true`; `dependencias_md5 = 0367e21b89c0254a6d202be4c21896af`.
- Corpo da 5403 executado num `DO` em transação `read only` (titular real, #25): 39 itens, 96 exemplares, 58 livres + 38 alocados; 0 itens com livre + alocado ≠ total — igual à contagem independente.
- Coerência com a 5204 (mesmo titular): #1 7 = 2 livres + 5 alocados (1 vinculado na Pokédex + 4 em outras); #4 13 = 9 + 4; #15 2 = 0 + 2.
- Plano (#4): índices de espécie, variante, exemplar e allocation; 2,7 ms de execução.
- Volume real: no máximo 39 itens / 96 exemplares por espécie num acervo; até 211 cartas de catálogo por espécie; 265 cartas Pokémon sem espécie resolvida; 911 exemplares do titular sem espécie (Treinador, Energia ou não resolvidos) — nunca aparecem.
- `static_check_p92.py`: 35 verificações e 19 mutações, 0 falha (v1.1); v1.2 no §6.
- Auditoria (v1.1): corpo da 5403 executado em `read only` nas duas ordens para #25, em páginas de 1 item: 39 itens, 96 exemplares, nenhum item repetido; plano de #25 com 12 itens em 15,4 ms (211 cartas da espécie no catálogo → 303 variantes → 96 exemplares).
- Inventory: `owner_user_id` UNIQUE (um acervo por usuário). Hoje só um acervo tem exemplares: o teste de segundo titular prova o lado negativo (não vê nada do outro), não um segundo acervo populado.

## 4. Arquivos

| Arquivo | Papel |
|---|---|
| `5403_5404_create_p9_species_inventory_reads.sql` | migration transacional (pré e pós-checagem) |
| `ROLLBACK_5403_5404.sql` | reversão proporcional (drop das duas funções) |
| `P92_PRE_readonly.sql` · `P92_POST_readonly.sql` | gates somente leitura |
| `5900_validate_p9_species_inventory_reads.sql` | validação funcional e de isolamento em transação somente leitura, sentinela `P92OK` |
| `P92_MANIFEST.txt` | PRE (gate) → 5403/5404 (write) → POST (gate) |
| `P92_VALIDATION_MANIFEST.txt` | POST (gate) → 5900 (write, ver §5) |
| `verify_p92_5900_result.py` | interpretação mecânica do registro `run-…` da 5900: PASS, FAIL ou INDETERMINADO (só lê arquivos) |
| `test_verify_p92_5900_result.py` | testes offline do verificador com registros **sintéticos** + mutações do verificador |
| `static_check_p92.py` | verificação estática com mutações |

## 5. Rodada B (só com autorização)

1. `-Simular` com `P92_MANIFEST.txt`; depois execução com `-ShaManifestoEsperado <sha256 do manifesto>`.
2. `P92_VALIDATION_MANIFEST.txt` (mesmo executor, `-ShaManifestoEsperado` próprio):

   | Passo | Arquivo | Modo |
   |---|---|---|
   | 1 | `P92_POST_readonly.sql` | gate |
   | 2 | `5900_validate_p9_species_inventory_reads.sql` | write |

   **Por que `write`** (v1.2): o executor v1.4 aceita em `read`/`gate` apenas um SELECT único (`Test-ReadOnlySql`: um `;`, sem `$`, sem `do`/`set_config`); a 5900 é um bloco `DO` e seria recusada antes de conectar. Os harnesses 5898 (P8-B) e 5899 (P8-H) rodaram em `write` pelo mesmo motivo. O modo só muda a flag da CLI (`--yes` em vez de `--read-only`); **a ausência de escrita é garantida pelo banco**: a primeira instrução do bloco é `set transaction read only`, conferida logo depois (`transaction_read_only = on`, senão `5900 FAIL 0`) e de novo antes da sentinela (`5900 FAIL 8`). Na mesma transação, INSERT/UPDATE/DELETE/MERGE, DDL, `nextval`/`setval` e escrita dentro de função SECURITY DEFINER falham com 25006; ligar o modo somente leitura no meio da transação é sempre permitido (só desligá-lo é restrito). Fica dentro do `DO` porque, antes dele, o efeito dependeria de como a Management API envia o arquivo (fora de bloco de transação o PostgreSQL só avisa e ignora). Além disso o bloco termina **sempre** em exceção, que desfaz a transação inteira.

3. **Interpretação da sentinela.** O executor v1.4 **não reconhece sentinela**: a 5900 termina por desenho com SQLSTATE `P92OK`, então ele registra "STOP: erro no passo 2 (exit 1)" e sai com 2 — nunca declara PASS por engano. O PASS funcional é uma etapa **separada**, mecânica, sobre o registro:

   ```
   python -I verify_p92_5900_result.py --projeto <ref> --sha-manifesto <sha256 auditado do manifesto de validação> <pasta run-…>
   ```

   Exit 0 = **PASS**, 1 = **FAIL**, 2 = **INDETERMINADO** (relatório em JSON). PASS exige **todas** as condições:

   1. `run.json`: projeto = `--projeto`; manifesto = `P92_VALIDATION_MANIFEST.txt` deste pacote com sha = `--sha-manifesto`; papel `postgres`; CLI `supabase@3.2.0`.
   2. Pacote local íntegro: sha do manifesto = sha auditado; POST e 5900 = hashes do manifesto; passos do `run.json` com os mesmos arquivo, sha e modo.
   3. Passo 1 (POST): exit 0, `gate_ok = true`, sem motivos; saída = a linha única `p92_post`.
   4. Passo 2 (5900) presente, e só dois passos (nenhum arquivo de passo 3).
   5. Passo 2 com exit ≠ 0 e `resultado` = "STOP: erro no passo 2 (exit N)" com o mesmo N; stdout do passo 2 vazio.
   6. `passo02.stderr.txt` com **exatamente uma** linha `unexpected status 400: {…}` cujo JSON é um objeto só com `message`, começando por `Failed to run sql query: ` (erro SQL da Management API).
   7. Primeira linha do erro na forma `ERROR:  <SQLSTATE>: <mensagem>` com SQLSTATE **exatamente** `P92OK` (o PASS nunca vem de texto livre: o mesmo texto sob P0001 é FAIL).
   8. Mensagem casando por inteiro com `5900 PASS itens=<n> exemplares=<n> livres=<n> alocados=<n> ms=<n[.d]> (segundo titular testado|sem segundo titular)` — o formato do RAISE final, conferido pelo static check.
   9. Contadores inteiros sem sinal nem zero à esquerda, `itens ≥ 1`, `exemplares ≥ itens`, `livres + alocados = exemplares`.
   10. Nenhum outro erro: um único `ERROR:` na mensagem, nenhum `WARNING:`/`FATAL:`/`PANIC:`, depois dela só linhas `CONTEXT:` (exatamente uma de RAISE do bloco, número da linha livre) e a quebra final (sem quebra = truncada); demais linhas do stderr só as informativas conhecidas da CLI (`Target`/`Confirmed by --yes` do mesmo projeto, aviso de atualização, "Try rerunning…") — toleradas, nunca exigidas.

   **FAIL**: outro SQLSTATE (P0001 "5900 FAIL n", 22023, 28000, 25006, 42xxx, 57014…), exit 0, gate reprovado, identidade ou hash divergente, CLI apontando outro projeto, contadores incoerentes. **INDETERMINADO**: qualquer resposta desconhecida, incompleta, truncada ou ambígua (JSON inválido ou com outras chaves, status ≠ 400, 400 que não é erro SQL, mais de uma resposta, linha desconhecida, outra versão da CLI, arquivos faltando ou sobrando). INDETERMINADO é STOP: nunca vira PASS por leitura manual.

   **Evidência de referência.** O envelope foi tirado de registros reais do mesmo executor (5898 P8-B `run-20261129T234403Z`, 5899 P8-H `run-20261201T001609Z`, erro 22P02 `run-20261127T151841Z`): o verificador lê esses três sem nenhuma indeterminação e devolve FAIL (SQLSTATE `P8BOK`/`P8HOK`/`22P02` ≠ `P92OK`; e manifesto de outro pacote). **A sentinela da 5900 ainda não foi observada em execução real**: os casos positivos do teste são sintéticos.

4. Com PASS: cópia canônica em `database/schema/`, evidências aqui e linha no `docs/log.md`.

**Provas da 5900:** titular (contagens = contagem direta; paginação; 5404), identidade fictícia sem acervo, segundo titular real (se existir no LIVE), sem identidade (28000), entradas inválidas (22023), carta sem espécie e variante inexistente. **Não cobre:** chamada pelo PostgREST com JWT real e coleções compartilhadas com dono diferente do participante (a interface prova na P9-2B, com o participante real, se houver).

## 6. v1.2 — correção operacional (offline, 2026-12-02)

**Causa.** No preflight da P9-2B (STOP antes de qualquer escrita) apareceram duas incompatibilidades com o executor real: (a) a 5900 estava em modo `read`, que o executor v1.4 só aceita para um SELECT único — ela seria recusada antes de conectar; (b) o critério de PASS supunha uma linha `ERROR:  P92OK …` no stderr, mas a CLI grava a resposta da Management API numa linha `unexpected status 400: {"message":"Failed to run sql query: ERROR:  …"}` — o critério nunca reconheceria um PASS real.

**Mudou:** 5900 (cabeçalho; `set transaction read only` + duas conferências — nenhuma prova alterada), `P92_VALIDATION_MANIFEST.txt` (modo `write`, sha da 5900), este README (§4, §5, §6), `static_check_p92.py`, e dois arquivos novos: `verify_p92_5900_result.py` e `test_verify_p92_5900_result.py`. **Não mudou** (hash igual à v1.1, fixado no static check): migration 5403/5404, reversão, PRE, POST e `P92_MANIFEST.txt`.

| Arquivo | sha256 v1.2 |
|---|---|
| `P92_MANIFEST.txt` (inalterado) | `45759a5f826d433170d2779a543ca78dc16f9d72b313df15a4bebaddbfae89e6` |
| `P92_VALIDATION_MANIFEST.txt` | `919aeda2a2da9ae2ff8e6f66d73670642198187aa175be596aa76dc7e329473a` |
| `5900_validate_p9_species_inventory_reads.sql` | `e71e20f56cde8684e1395ff4d4fd5bf81ab9e02d55231f3904e533a1c8c44ae6` |
| `verify_p92_5900_result.py` | `4060b4991cc65dc19c0613969dd07bcfc3addc5b07dec9b3e1005cf85b6cbfcf` |
| `test_verify_p92_5900_result.py` | `a483a8bcd10010adaba98e4bc47a583ad004765d41ffb8fe1a80d799635be6d6` |
| `static_check_p92.py` | `8a181af6d6199343d456c94f42000c46319287c1e48f92ed06b5be4fb4d3becc` |

**Verificações offline:**

- `static_check_p92.py`: 46 verificações e 34 mutações, 0 falha. Novas: somente leitura como primeira instrução e conferido antes da sentinela, nada reabre escrita nem encerra a transação, um único `DO`, modo `write` no manifesto, contratos fixados nos hashes da v1.1, formato e estados da sentinela iguais no script e no verificador, verificador com os controles críticos, README e cabeçalho coerentes. V13 passou a exigir fronteira de palavra depois do domínio de projeto da Supabase, para não acusar o domínio de documentação (terminado em `.com`) citado pelo verificador; nova mutação prova que uma URL de projeto continua barrada.
- `test_verify_p92_5900_result.py`: 56 casos sintéticos (5 positivos; negativos de SQLSTATE diferente, sentinela sob outro SQLSTATE, texto livre, mensagem incompleta, contadores inválidos, erro adicional, saída truncada, estrutura inesperada, identidade e integridade) e 7 mutações do verificador, 0 falha.
- Registros reais (só leitura, em `Downloads\mmkyu-runs`): o verificador devolve FAIL nos três registros de referência, e o leitor de stderr os interpreta sem indeterminação, extraindo `P8HOK`, `P8BOK` e `22P02`.

**Depende de execução real (não provado offline):** que a Management API aceite `set transaction read only` dentro do `DO` e o mantenha até o fim (a 5900 confere: senão FAIL 0/8, nunca PASS); que um PASS real da 5900 saia no envelope esperado (senão INDETERMINADO → STOP); o comportamento funcional das provas da 5900. Sem PostgreSQL local nesta sessão, o bloqueio de escrita em transação somente leitura não foi demonstrado por execução — só pela regra do PostgreSQL e pela conferência embutida.

## 7. Rodada B — execução (2026-12-03, executor oficial, pelo proprietário)

| Etapa | Registro | Resultado |
|---|---|---|
| Implantação (`P92_MANIFEST.txt`, `45759a5f…`) | `run-20261203T002628Z` | PRE PASS (todas as condições `true`, `dependencias_md5 = 0367e21b89c0254a6d202be4c21896af`) → migration 5403+5404 exit 0 → POST PASS (`funcoes_criadas`, `definer_search_path`, `execute_so_authenticated`, `retorno_5403`, `retorno_5404`, `mapa_sem_acesso_direto`; mesmo `dependencias_md5`). Executor: `PASS (todos os passos concluídos e gates aprovados)`. |
| Validação (`P92_VALIDATION_MANIFEST.txt`, `919aeda2…`) | `run-20261203T002704Z` | POST PASS; passo 2 (5900) exit 1 com a sentinela, executor em STOP como previsto. |
| Verificador | `verify_p92_5900_result.py` sobre `run-20261203T002704Z` | **PASS** (exit 0): pacote íntegro, gate do passo 1, exit ≠ 0, resposta única da API com SQLSTATE `P92OK`, sentinela completa: `itens=39 exemplares=96 livres=58 alocados=38 ms=56.5 segundo titular testado`. |

O verificador foi executado depois, sobre os arquivos do registro (só leitura), fora do Windows; a 5900 não foi repetida. Cópia canônica (rodada C): `database/schema/5403_5404_create_p9_species_inventory_reads.sql` — só o bloco de status difere; do `begin;` ao `commit;` idêntica à proposta (sha256 da proposta `792d3c76…`).

## 8. Interface P9-2B — investigação dos HTTP 404 (2026-12-03)

**CLOSED — sem bloqueador reproduzido; origem histórica indeterminada.** Três "Failed to load resource … 404" no console do navegador de inspeção, sem URL nem initiator recuperáveis. Pela ordem no console, anteriores à criação dos arquivos da P9-2B, durante recompilações do servidor de desenvolvimento; causa raiz não demonstrada; não registrados como corrigidos. Sessão limpa (ficha Pikachu → galeria → Mostrar mais → detalhe da carta → "#025 Pikachu" → ficha Necrozma): 0 requisições 404, 0 erros no console, todas as imagens carregadas. Limitações: sem "Disable cache", sem requisições de outra origem no registro de rede (conferidas na página e pelo console), sem `npm run build`.
