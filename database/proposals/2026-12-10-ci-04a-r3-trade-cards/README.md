# CI-04a-R3 — Troca de Cartas: cartas com correspondência já revelada (5423) — Rodada A

**Estado (2026-12-11, `CI-04a-R3-LIVE-CLOSEOUT-01`): 5423 v1.1 IMPLANTADA E HOMOLOGADA NO LIVE; CI-04a-R3 ENCERRADA.** Cópia canônica em `database/schema/5423_create_list_my_trade_cards.sql`, sha256 `87de43e6…bdb9b`, idêntica. Registro na §8.

*Estado anterior (HOMOLOGATION-01):* 5423 v1.1 aceita na auditoria independente; harness 5910 preparado.

- As §1 a §5 descrevem a v1.0.
- A §6 descreve a correção (v1.1).
- A §7 descreve o harness 5910, a sequência operacional e os hashes vigentes. Os hashes das §3 e §6 para `build_r3.py` e `static_check_r3.py` foram superados pela §7; os demais continuam valendo.
- Não houve SQL no LIVE e a 5422 não foi alterada.
- `WISHLIST_MATCHING` continua não publicado e a descoberta continua fechada.
- A implantação depende de autorização própria (STD-005, rodada B).

## 1. Objetivo

Permitir que a página **Troca de Cartas** mostre **somente** as cartas da própria Lista de desejos que:
- tiveram correspondência **já revelada** por uma busca explícita do colecionador ("Buscar troca" na Lista de desejos → "Consultar troca", função `get_my_wishlist_opportunities` da 5422, sujeita a D-27);
- continuam **válidas agora**.

A 5422 não oferece essa leitura (contrato §21.16, análise A–D). A 5423 acrescenta **duas funções** e nada mais.

## 2. Contrato de `list_my_trade_cards(p_limit integer default 60, p_offset integer default 0) → jsonb`

| Item | Regra |
|---|---|
| Acesso | `SECURITY DEFINER`, `search_path` vazio, `auth.uid()` obrigatório (28000), EXECUTE só para `authenticated`. O núcleo `network_trade_cards_core` é interno, sem EXECUTE para `anon`/`authenticated`. |
| Rede fechada | `{status: 'DISCOVERY_CLOSED'}` antes de qualquer leitura. |
| Portas do interessado | As mesmas do núcleo da 5422: estado derivado `ACTIVE`, adulto e autorização `WISHLIST_MATCHING` vigente. Senão devolve o status correspondente (`NOT_PARTICIPANT`, `PREPARING`, `PAUSED`, `LEFT`, `REQUIRES_ATTENTION`, `NOT_ELIGIBLE`, `NO_AUTHORIZATION`). |
| Fonte | Só identidades da **última consulta efetiva** da variante (`network_opportunity_view.last_refs`) que foram **reveladas há menos de 24 h** (`network_opportunity_reveal.last_revealed_at`). |
| Revalidação (a cada leitura) | Usa os mesmos predicados do núcleo da 5422: dono em `network_eligible_participants()`; não ocultado; sem bloqueio (gancho C3); par no alcance (`network_pair_in_reach`, D-03/D-31); exemplar `AVAILABLE` (5419) da variante, no idioma do desejo e numa condição do último filtro. Se nenhuma identidade continua válida, a carta **sai** da grade. |
| Saída | `{status:'OK', entries:[…], has_more}`. Por carta, **só** dados da própria entrada e do catálogo, os mesmos que `get_my_wishlist` (5346) já devolve ao titular: `entry_id`, `card_variant_id`, `card_name`, `collector_number`, `collector_total`, `card_set_code`, `card_set_name`, `variant_label`, `variant_available`, `language_code`, `image_path_pt`, `image_path_en`. |
| Nunca devolve | Apelido, dono, `ref`, área, faixa, condição de terceiros, quantidade ou contagem de correspondências. |
| D-27 | **Não consome** consulta e **não revela** identidade nova (decisão do proprietário, R3 §4). Não grava nada e não trava. |
| Custo e abuso | Paginação de 1 a 60, deslocamento de 0 a 10.000. O universo é limitado pelo próprio D-27: só variantes consultadas nas últimas 24 h (no máximo 100) e no máximo 5 identidades cada. |
| Inferência | Leituras sucessivas só dizem se alguém **que o próprio colecionador já viu** continua disponível — o mesmo que reexibir. A janela de 24 h encerra esse acompanhamento: passado o prazo, só uma nova busca (que conta em D-27) recoloca a carta. |
| Erros | 22023 `INVALID_PAGE`. |

**Compatibilidade da janela de 24 h:** é a mesma janela móvel de D-27, a das identidades por carta e das consultas por dia. Não muda D-26 (nenhuma área é exibida), D-28 (os detalhes só aparecem pela consulta explícita) nem C2.

## 3. Arquivos

| Arquivo | sha256 |
|---|---|
| `5423_create_list_my_trade_cards.sql` | `fecaf135a6c2aa054516e272416526d2738d7d3beb32961d0b2e7db074660efe` |
| `R3_PRE_readonly.sql` | `06d2258c3a2c064290085af2c2dd3122edcd144db58fcd1db06cc4c66ac128e5` |
| `R3_POST_readonly.sql` | `c1e7587a2984ce1ca7a8b14f840d242bc94f65ca6680763281878f6372242e8a` |
| `ROLLBACK_5423.sql` | `5945868bacc317f9488f6e86dd9f1630eeb440888169c0e473b671f8fe19f2ea` |
| `R3_MANIFEST.txt` (PRE gate → 5423 write → POST gate) | `330a478cc3b58783c101704de37d343bebe64dc09ba6bcb769e44e2884505cfa` |
| `R3_ROLLBACK_MANIFEST.txt` (POST → ROLLBACK → PRE) | `a8126a057bd0982c1603664a4ead2cdc2aab8cc40c6537001bc25bad9c04cf63` |
| `build_r3.py` | `3afdc461e9f98574b931db11b9ed4a8ee29a941720dbadf9e506c48d8a50afd1` |
| `static_check_r3.py` | `c85b73536af0f929cc948b525de860019aa9261810d7ffae8d57a74e392719a4` |

**Gates:**
- **PRE:** confirma que a 5423 está ausente, que a 5422 está presente, a descoberta fechada e `WISHLIST_MATCHING` não publicado.
- **POST:** confirma que as duas funções existem com os corpos exatos (md5), a pública só para `authenticated`, a interna fechada, `SECURITY DEFINER` só na pública, `search_path` vazio e nenhuma sobrecarga.
- **Invariantes comparadas pelo executor:** `funcoes_5422_md5`, `acl_5422_md5` e `tabelas_5422_md5`, que precisam ser iguais no PRE e no POST (a 5422 fica intacta).

**Rollback:** remove só as duas funções.

## 4. Verificações desta rodada

| Categoria | Situação |
|---|---|
| Estática | `python -B static_check_r3.py` → **PASS, 26/26 mutações detectadas**. Cobre: descoberta aberta, `SECURITY DEFINER` ausente, grant a `anon`, núcleo aberto, apelido ou dono na saída, janela de 7 dias, sem `last_refs`, sem janela, sem ocultação, sem bloqueio, sem alcance, sem disponibilidade, sem idioma, sem condição, sem elegibilidade, sem `WISHLIST_MATCHING`, sem porta de adulto, página de 500, consumo de D-27, alteração da 5422, PRE com escrita, POST sem chave, rollback que derruba a 5422 ou apaga dado. PRE e POST passam na regra de gate do executor. |
| Dinâmica (pendente) | Compilação e execução da 5423, PRE e POST no LIVE, harness funcional (proposta: 5910, com usuários efêmeros em transação abortada) e medição de desempenho. **Nada disso foi executado.** |

## 5. Sequência futura (cada passo com autorização própria)

1. Auditoria independente deste pacote.
2. Harness 5910 (preparação e ensaio).
3. Aplicação pelo executor: `R3_MANIFEST.txt`.
4. Homologação funcional. Com a descoberta fechada, a página continua no estado "busca fechada"; a grade real só aparece depois da publicação de `WISHLIST_MATCHING` e da abertura homologada.

## 6. Correção `CI-04a-R3-CORRECTION-01` — associação por entrada (v1.1)

**Defeito (auditoria independente).**
- Na v1.0, a CTE `known` ligava `card_wishlist_entry` a `network_opportunity_view` só por `card_variant_id`.
- A 5422 guarda a última consulta e as identidades **por variante**, sem a entrada que originou a consulta.
- Com duas entradas da mesma variante (por exemplo, `en` e `pt-BR`), buscar só a entrada `en` fazia a entrada `pt-BR` aparecer, se o colecionador revelado tivesse exemplares nos dois idiomas.

**Por que não existe correção só na leitura.** Nenhum dado da 5422 diz qual entrada originou a consulta. Inferir a partir da disponibilidade atual seria improviso, e a auditoria vedou isso.

**Menor correção segura (complemento de persistência, sem tocar na 5422):**
1. **Tabela privada `network_trade_match`** (RLS ligada, nenhuma política, nenhum privilégio): `(viewer_id, entry_id, ref, conditions, revealed_at)`. Chaves estrangeiras com `ON DELETE CASCADE` para o interessado, a entrada (remover o desejo remove o registro) e `network_opportunity_reveal.ref`.
2. **Função `search_my_wishlist_trade(p_entry_id, p_conditions)`:** mesma porta (`auth.uid()`, descoberta fechada) e mesmo núcleo **QUERY** de `get_my_wishlist_opportunities`, portanto mesmo D-27, mesma resposta e nenhuma identidade a mais. Acrescenta só `network_trade_record`, que, numa resposta OK, **substitui** o registro daquela entrada pelos refs revelados, com as condições efetivas da busca.
3. **Função `hide_my_wishlist_trade(p_entry_id, p_ref)`:** mesmo núcleo de `hide_my_wishlist_opportunity`; acrescenta a reposição ao registro **daquela entrada**.
4. **`list_my_trade_cards`:** lê **só** `network_trade_match` da própria entrada (ref registrado há menos de 24 h) × `network_opportunity_reveal`. Não lê mais `network_opportunity_view`. A revalidação é a mesma de antes (elegibilidade, ocultação, bloqueio, alcance, disponibilidade, idioma da entrada, condições da busca).
5. **Gravação controlada:** só `network_trade_record` escreve, e só na tabela própria. Faz limpeza oportunista do próprio interessado (registros com mais de 24 h) e só aceita refs do próprio interessado e da variante da entrada.

**Interface:** as ações "Consultar troca" e "Ocultar" passam a chamar as duas funções novas. Enquanto a 5423 não estiver implantada, o erro "função ausente" (PGRST202/42883) faz a ação usar as funções homologadas da 5422 (a busca funciona, só não alimenta a grade). Nenhum outro erro faz isso.

**Prova da correção:**
- **Modelo executável** em `static_check_r3.py`, espelho das regras da v1.1 e da v1.0:
  - **Defeito:** mesmo usuário, mesma variante, entradas `en` e `pt-BR`, busca só da `en`, participante com exemplares nos dois idiomas. A v1.1 lista **só `E_en`**; a v1.0 reproduz o defeito (`E_en` e `E_pt`).
  - **Controle:** as duas entradas buscadas legitimamente → a grade lista as duas.
  - **Casos extras:** a busca de `pt-BR` sem exemplar em `pt-BR` não herda o resultado de `en`; sem disponibilidade, a entrada sai; ocultado, a entrada sai.
- **Verificação estrutural:** a leitura **não** referencia `network_opportunity_view`. A associação é `w.id = m.entry_id` e os refs registrados ficam restritos ao próprio interessado e à variante da entrada.
- **Mutações:** 38/38 detectadas, entre elas "associação pela variante (v1.0)", "associação sem a entrada", "modelo pela variante", "busca sem registro" ou sem substituição, "busca altera a resposta", "registro sem filtro de variante", "registro aceita resposta não OK", "registro escreve na 5422", tabela sem RLS ou aberta e descoberta aberta na busca. As 26 mutações da v1.0 continuam valendo.
- **Dinâmica (pendente):** os dois casos acima devem entrar no harness 5910 (usuários efêmeros em transação abortada) antes da implantação. Não foram executados.

**Efeitos que a auditoria deve conferir:**
- **Rollback:** `ROLLBACK_5423` remove as cinco funções e a tabela própria. A FK de `network_trade_match.ref` para `network_opportunity_reveal` faz com que um eventual `ROLLBACK_5422` exija remover a 5423 antes.
- **D-27:** a busca pela 5423 consome exatamente o mesmo que a da 5422 (é o mesmo núcleo). A leitura da grade continua sem consumir nada.

**Hashes vigentes (sha256):**

| Arquivo | sha256 |
|---|---|
| `5423_create_list_my_trade_cards.sql` (v1.1) | `87de43e6661c6eca219833b531da498f9cda8cacc876cba6b5930851c30bdb9b` |
| `R3_PRE_readonly.sql` | `c057b4d3a7bc39197b66892113d191ad0db7181a247b3a042f282487b357e841` |
| `R3_POST_readonly.sql` | `af9f9bf8e7a787f964c105698853026189b010b20e37c34ccbba98db31466b96` |
| `ROLLBACK_5423.sql` | `0ccf5843a410c9132fb4b2931d0eb684f9947ddda7a743a1c42504e585b098c0` |
| `R3_MANIFEST.txt` | `4f4af200b17e09a49d1390e5bbec7e3b987228d04b2e5bd941562a7bf3de76cf` |
| `R3_ROLLBACK_MANIFEST.txt` | `c8ce65f88b3fb29a7407eb72f62c3e0c97296085205d826207fc776035c4f3e7` |
| `build_r3.py` e `static_check_r3.py` | ver §7 (atualizados na HOMOLOGATION-01) |

**Gates (v1.1):**
- **PRE:** a tabela e as cinco funções estão ausentes e o núcleo de ocultação da 5422 está presente.
- **POST:** a tabela é privada e vazia; as cinco funções têm os corpos exatos; as três públicas são só de `authenticated` e as duas internas estão fechadas; `SECURITY DEFINER` só nas públicas; `search_path` vazio; sem sobrecarga.
- **Invariantes da 5422:** `funcoes_5422_md5`, `acl_5422_md5` e `tabelas_5422_md5`.

## 7. Homologação `CI-04a-R3-HOMOLOGATION-01` — harness 5910 (preparado, não executado)

**Decisão de entrada:** a auditoria independente aceitou a 5423 v1.1 (`87de43e6…bdb9b`) para a homologação dinâmica. Nenhuma mudança funcional nesta rodada.

**Consolidação:** a migration, PRE, POST, ROLLBACK e os dois manifestos da 5423 continuam byte a byte os da v1.1, e o gerador os reproduz idênticos. Os hashes de `build_r3.py` e `static_check_r3.py` mudaram (gerador e verificação do harness). `PACKAGE_SHA256SUMS.txt` é o inventário do pacote, e o static check recusa se estiver desatualizado.

### 7.1 Inventário e hashes (sha256)

| Arquivo | Papel | sha256 |
|---|---|---|
| `5423_create_list_my_trade_cards.sql` | migration v1.1 (inalterada) | `87de43e6661c6eca219833b531da498f9cda8cacc876cba6b5930851c30bdb9b` |
| `R3_PRE_readonly.sql` | gate antes da 5423 | `c057b4d3a7bc39197b66892113d191ad0db7181a247b3a042f282487b357e841` |
| `R3_POST_readonly.sql` | gate depois da 5423, e antes e depois do harness | `af9f9bf8e7a787f964c105698853026189b010b20e37c34ccbba98db31466b96` |
| `ROLLBACK_5423.sql` | rollback (só com autorização) | `0ccf5843a410c9132fb4b2931d0eb684f9947ddda7a743a1c42504e585b098c0` |
| `R3_MANIFEST.txt` | PRE → 5423 → POST | `4f4af200b17e09a49d1390e5bbec7e3b987228d04b2e5bd941562a7bf3de76cf` |
| `R3_ROLLBACK_MANIFEST.txt` | POST → ROLLBACK → PRE | `c8ce65f88b3fb29a7407eb72f62c3e0c97296085205d826207fc776035c4f3e7` |
| `5910_validate_r3_trade_cards_HARNESS.sql` | harness 5910 v1.0 (fonte) | `5f332a60c20fd5b5dbc54284a8b79a9521fe092251a3f3f8a6dab9bf2cd18c90` |
| `5910_RUN_r3_harness_rollback_MGMTAPI.sql` | moldura + harness (o que o executor roda) | `8b4663ea541229a30a934a2b69cc72a805755b23eee23a602a040fa56670be4e` |
| `R3_HARNESS_MANIFEST.txt` | POST → RUN 5910 | `42a8c07d140aaac2cc74050fd62c0249794d583ed1565e80fc9b67cdeb01c872` |
| `R3_HARNESS_AFTER_MANIFEST.txt` | conferência posterior (POST) | `47d31aace0fd98cfabb332a64373e6bd10fae376f441c733e3e8689765d002d5` |
| `vendor/build_5905_run.py` | moldura fixada (a mesma da CI-04a) | `f547f7bd510d3fa90d8cca69210dd2df60d8bb8af9327073b17c1afebd54d5b8` |
| `build_r3.py` / `static_check_r3.py` | gerador / verificação | ver `PACKAGE_SHA256SUMS.txt` |

### 7.2 Desenho do harness

**Moldura.** É a mesma do 5905/5909, já executada no LIVE:
- uma transação implícita (Management API), `READ WRITE`, `statement_timeout` de 60 s;
- trava de COMMIT (FK adiada violada);
- precheck: 5422 e 5423 presentes, descoberta fechada, `WISHLIST_MATCHING` não publicado e `network_trade_match` vazio;
- harness integral, byte a byte;
- sentinela que **sempre** aborta.

**Dados de ensaio.** Ficam todos num subbloco que termina sempre no abortamento intencional `MS910` e, portanto, é desfeito antes da sentinela:
- 11 usuários efêmeros;
- 1 coleção, com 4 cartas e 4 variantes;
- localizações, participações, consentimentos, exemplares e desejos;
- o documento `WISHLIST_MATCHING` efêmero `H5910`.

**Composição.** Com a descoberta fechada, as públicas devolvem `DISCOVERY_CLOSED` (H11.1). Como no 5909, os cenários usam os núcleos na mesma composição das públicas:

| Helper | Composição |
|---|---|
| `wh_5910_search` | núcleo QUERY + `network_trade_record(…, 'opportunities', true)` |
| `wh_5910_hide` | núcleo de ocultação + `network_trade_record(…, 'replacements', false)` |
| `wh_5910_read` | `network_trade_cards_core` |

O vínculo com as públicas é provado de duas formas:
- 0.1 confere no banco o md5 exato dos cinco corpos implantados;
- o static check compara as chamadas dos helpers com as dos corpos das públicas.

**Limite de 10 por 60 s.** O harness apaga as consultas do interessado **efêmero** entre cenários (`wh_5910_reset`). O limite em si é exercido em H10.2.

### 7.3 Matriz requisito → verificação

| Requisito | Verificações |
|---|---|
| H01 associação por entrada | **H01.1**: precondição do defeito (o1 revelado na variante, com exemplar pt disponível; registro só na entrada en). **H01.2**: grade = só a entrada en. |
| H02 duas entradas consultadas | **H02.1**: ambas, cada uma com o próprio registro. **H02.2**: paginação de 1 sem duplicar. |
| H03 idioma incompatível | **H03.1**: pt sem exemplar pt não entra nem registra. **H03.2**: en buscada não arrasta pt. **H03.3**: nova busca da entrada substitui o registro. |
| H04 disponibilidade atual | **H04.1**: pt protegido → só en, sem consulta nem estado novo. **H04.2**: en protegido → nenhuma; os registros permanecem e a revalidação exclui. |
| H05 ocultação | **H05.1**: 6 donos, 5 registrados. **H05.2**: reposição registrada na própria entrada, sem contar consulta. **H05.3**: o ocultado (ainda disponível) não sustenta a carta; a reposição sustenta. |
| H06 participação e elegibilidade | **H06.1**: dono pausado sai e volta. **H06.2**: dono menor sai e volta. |
| H07 consentimentos | **H07.1**: dono sem autorização obrigatória sai. **H07.2**: interessado sem `WISHLIST_MATCHING` ou pausado → só o estado. |
| H08 alcance geográfico | **H08.1**: dono em outra UF sai. **H08.2**: alcance CIDADE do interessado exclui outro município. **H08.3**: saída sem município, região, bairro, CEP, área ou faixa. |
| H09 janela de validade | **H09.1**: 23 h entra; 25 h sai, mesmo com a revelação da 5422 na janela. **H09.2**: limpeza só dos próprios vencidos. |
| H10 limites D-27 | **H10.1**: leitura não consome nem grava nada. **H10.2**: 1 consulta por busca; `RATE_LIMITED` e `DAILY_LIMIT` sem gravar. **H10.3**: registro só aceita refs próprios da variante. **H10.4**: leitura sem ref, id, apelido ou e-mail. |
| H11 rede fechada | **H11.1**: as 3 públicas da 5423 e as da 5422 → `DISCOVERY_CLOSED`, nada gravado. **0.2**: sem identidade → `NOT_AUTHENTICATED`. |
| H12 isolamento | **H12.1**: tabela, núcleo, registro e revelações negados a authenticated. **H12.2**: grades separadas. **H12.3**: tentativas cruzadas não gravam. **H12.4**: desejo removido leva o registro. |
| H13 fundação | **H13.1**: 13 corpos e privilégios da 5422 = homologados. **H13.2**: registro forjado não toca a 5422. **0.1**: 5423 com os corpos exatos. |
| Estrutura | **F.1**: fixture. **99.1**: resíduo zero, 18 contagens, papel restaurado. |

São 36 verificações. Um erro inesperado vira **X.1** (FAIL).

### 7.4 Sentinelas e critério PASS/FAIL

O passo 2 do `R3_HARNESS_MANIFEST.txt` **sempre** termina em erro. O executor registra "STOP: erro no passo 2", o que é previsto; o resultado está no stderr.

**PASS** exige todos estes itens ao mesmo tempo:
- SQLSTATE **`C4TOK`**, exclusivo deste harness;
- mensagem `MS_C4T APROVADO {…}`, com `total = 36`, `passes = 36`, `gate = PASS`, `trap_intact = true` e `duration_ms ≤ 60000`;
- no passo 1 (POST antes), todos os booleanos verdadeiros;
- a conferência posterior (`R3_HARNESS_AFTER_MANIFEST.txt`) devolve o POST com todos os booleanos verdadeiros (inclusive `tabela_vazia`);
- as chaves `funcoes_5422_md5`, `acl_5422_md5` e `tabelas_5422_md5` iguais às do POST do passo 1. A comparação é feita entre os dois registros de execução, porque o executor só compara gates de uma mesma execução.

**FAIL** em qualquer um destes casos:
- **`C4TNO`**;
- qualquer outro SQLSTATE, incluindo erro de sintaxe e recusa do precheck `C2 T6`;
- falha de gate ou divergência de md5.

Um erro do executor nunca é tratado como aprovação. Diante de FAIL: STOP. Nada persiste (transação abortada), e uma nova tentativa exige nova autorização.

### 7.5 Sequência operacional proposta (cada passo só com autorização expressa e específica)

1. **Implantação:** executor com `R3_MANIFEST.txt`, ou seja, PRE (gate) → 5423 (write) → POST (gate). PASS = booleanos verdadeiros e `*_md5` do PRE iguais aos do POST.
2. **Harness:** executor com `R3_HARNESS_MANIFEST.txt`, ou seja, POST (gate) → `5910_RUN…` (write). PASS só com `C4TOK`, conforme §7.4.
3. **Conferência posterior:** executor com `R3_HARNESS_AFTER_MANIFEST.txt`, ou seja, POST (gate). O resultado deve ser igual ao POST do passo 2.
4. **Com PASS:** cópia canônica da 5423 em `database/schema/`, evidências e documentação, na rodada B. Commit na rodada C.
5. **Com FAIL** no passo 2 ou 3: STOP. O rollback (`R3_ROLLBACK_MANIFEST.txt`) só com autorização própria.

### 7.6 Verificações locais desta rodada

| Verificação | Resultado |
|---|---|
| `python -B build_r3.py` | determinístico. Reproduz a 5423, PRE, POST, ROLLBACK e os manifestos da v1.1 com hashes idênticos; gera o RUN e os manifestos do harness; recusa md5 do harness divergente da migration ou da 5422 canônica (`database/schema/5422…`, sha256 `fce2800f…0c5e`). |
| `python -B static_check_r3.py` | **PASS**: modelo da associação PASS; harness 5910 PASS (36 verificações, 14 grupos de requisitos); **58/58 mutações detectadas**, sendo 38 da 5423 e 20 do harness e da moldura. |
| Gates | PRE e POST passam na regra de gate do executor v1.4: um SELECT, sem `$`, sem palavra de escrita. |
| Ausência de persistência | Toda escrita real fica no subbloco que termina em `MS910`. Fora dele: só `wh_5910_as`/`wh_5910_try` e leituras. O harness não tem `COMMIT`, `BEGIN` nem `SAVEPOINT`, nem DDL, `GRANT` ou `REVOKE`. Não cria função fora de `pg_temp` nem tabela persistente. Os únicos comandos dinâmicos são `reset role` e `set local role authenticated`. Toda tabela escrita entra nas contagens de resíduo. A moldura mantém a trava de COMMIT e a sentinela única. |
| Parser PostgreSQL | **Indisponível** neste ambiente (sem `pglast`/`libpg_query`, sem acesso ao PyPI; banco local vedado). A sintaxe do harness **não** foi validada por parser. Um erro de sintaxe aparecerá na execução como SQLSTATE diferente de `C4TOK`, ou seja, FAIL sem persistência. |
| Dinâmica | **Nenhuma execução.** A 5423, o 5910 e os gates não foram executados. Nada aqui é "validado" no sentido dinâmico. |

### 7.7 Pendências reais antes da autorização de implantação

1. Auditoria independente deste pacote (harness, moldura, manifestos, critérios).
2. Autorização expressa do proprietário para os passos 1 a 3 da §7.5 no LIVE.
3. Limites conhecidos do 5910, registrados aqui e não investigados além disso:
   - as públicas são provadas apenas no estado fechado. A composição aberta é provada por md5 de corpo e comparação estática; a abertura da descoberta exigirá validação própria, fora deste escopo;
   - o saldo de 25 identidades por variante não é reexercido, porque o núcleo é o mesmo da 5422 (já coberto pelo 5909, L.5–L.7);
   - a concorrência entre buscas simultâneas não é ensaiada. O registro roda na mesma transação do núcleo, que mantém a trava consultiva por interessado até o fim.
4. A interface continua usando o fallback para as funções da 5422 enquanto a 5423 não estiver implantada.
5. Um eventual `ROLLBACK_5422` exige remover a 5423 antes, por causa da FK de `network_trade_match.ref`.

## 8. Homologação no LIVE e encerramento (`CI-04a-R3-LIVE-CLOSEOUT-01`, 2026-12-11)

Executado por Fabrício, pelo executor STD-005, após auditoria independente e autorização do proprietário. Os registros de execução ficam fora do repositório, em `mmkyu-runs`.

| Etapa | Manifesto | Run | Resultado |
|---|---|---|---|
| Implantação | `R3_MANIFEST.txt` | `run-20261211T132934Z` | PRE PASS → 5423 exit 0 → POST PASS |
| Harness 5910 | `R3_HARNESS_MANIFEST.txt` | `run-20261211T133100Z` | SQLSTATE `C4TOK`, `MS_C4T APROVADO`, 36/36, 0 falhas, `trap_intact = true`, 1.693 ms. Abortamento intencional; STOP no passo 2 previsto pela sentinela. |
| Conferência posterior | `R3_HARNESS_AFTER_MANIFEST.txt` | `run-20261211T133226Z` | POST PASS. Verdadeiros: `aplicada`, `corpos_conferem`, `tabela_privada`, `tabela_vazia`, `internas_fechadas`, `publicas_so_authenticated`, `search_path_vazio`, `sem_sobrecarga`, `descoberta_fechada` e `wishlist_matching_nao_publicado`. |

**Invariantes da 5422:**
- `funcoes_5422_md5` = `f835330ae83f0cf3bbd42beecdf3d429`;
- `acl_5422_md5` = `26defdc459b542509676f7bd6d8b610d`;
- `tabelas_5422_md5` = `d41d8cd98f00b204e9800998ecf8427e` (md5 da cadeia vazia: tabelas da 5422 vazias).

**Consolidação:**
- A cópia canônica `database/schema/5423_create_list_my_trade_cards.sql` tem sha256 `87de43e6661c6eca219833b531da498f9cda8cacc876cba6b5930851c30bdb9b`, idêntico ao do pacote e ao homologado.
- PRE, POST, ROLLBACK, harness, moldura e manifestos permanecem neste pacote, sem alteração.

**Ainda não homologado** (exigido antes do piloto):
- concorrência real entre sessões;
- desempenho com volume representativo;
- comportamento com a descoberta aberta.

