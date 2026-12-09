# ME6-SPECIES-RECOVERY — Espécie principal das cartas Pokémon da ME6 (Reinado Delta)

**Estado (rodada 09, 2026-12-09): migration 2278 APLICADA NO LIVE (`run-20261209T003140Z`, PASS) e HOMOLOGADA funcional e visualmente pelo proprietário; cópia canônica em `database/migrations/`. Publicação (Rodada C) pendente.**

- Nenhum SQL foi executado no LIVE (nem o ensaio, nem o diagnóstico).
- Nenhum dado foi alterado. As funções 5204 e 5208 estão intactas.
- O importador não foi alterado.
- Cada passo seguinte só roda com autorização expressa e específica, pelo executor STD-005 (`scripts/v1-13/Invoke-ReviewedSql.ps1`), executado pelo proprietário.

## 1. Problema

Evidência LIVE informada pelo proprietário em 2026-12-08:

- A ME6 tem **114** cartas Pokémon e **0** delas tem `card_primary_species`.
- As leituras da Pokédex só reconhecem cartas com espécie principal:
  - 5204 (situação da posição);
  - 5208 (candidatos ao vínculo);
  - 5403/5404 (ficha da espécie);
  - o gatilho 6119 (vínculo automático).
- Por isso, exemplares livres como Nidoqueen 057/103 e Darkrai 063/103 não aparecem como candidatos.

## 2. Diagnóstico da falha de importação (evidência de código; confirmação de dados em §7)

| Pergunta | Resposta | Evidência |
|---|---|---|
| Onde a resolução de espécies deveria ocorrer | Logo depois da confirmação de cada job, em três chamadores. Todos chamam `resolve_card_primary_species_for_catalog_import_job(p_job_id)` (6116, corrigida pela 6128). | Chamadores: `web/app/catalogo/importar-cartas/tcgdex/actions.ts` (após o laço de confirmação), `supabase/functions/revalidate-catalog-import-rows/index.ts` e `web/scripts/bootstrap-cards/run-bootstrap-cards.mjs`. |
| A função depende de quê | **Só** de `catalog_import_row.raw_data->'dexId'` (TCGdex). | Na 6128, a CTE `evidence` exige `r.raw_data ? 'dexId'`. Uma carta sem dexId entra no lote com `tcgdex_dex_ids = []`, e `resolve_card_primary_species_bulk` a conta como *unresolved*. |
| A ME6 tinha dexId | **Não.** Os arquivos da TCGdex para Delta Reign não publicam `dexId`. | `data/Mega Evolution/Delta Reign/057.ts`, consultado em 2026-12-08. |
| Houve falha, ausência de execução ou conclusão indevida | **Conclusão indevida**, segundo o código: a função devolve `status = PROCESSED`, `resolved = 0` e `unresolved = 114`, sem erro. | O que ainda falta provar está descrito logo abaixo da tabela. |
| Por que a importação "concluiu" com cobertura zero | Os três chamadores **só olham `error`**. Status e contadores são descartados (o comentário no Edge Function diz "só loga, nunca lança"). A 6116 não persiste o resultado em lugar nenhum. Não existe gate de cobertura nem estado "espécies resolvidas" por Set. | `actions.ts` (`const { error: speciesError } = …`), `revalidate-catalog-import-rows` (linhas 238–264) e bootstrap (linha 908). |
| Fallbacks existentes | Nenhum fallback automático. O único caminho é a reconciliação editorial manual por `admin_resolve_card_primary_species`. | Precedentes: 6130 (me01-086), 2254/2255 (ME5.5/ME5.5CC). |
| Outros Sets vulneráveis | Qualquer Set TCGdex cujos arquivos não tragam `dexId`. Já aconteceu na ME5.5/ME5.5CC (log 2026-10-10) e agora na ME6. | A lista real sai do diagnóstico em §7 (`sets_incompletos`). |

O que ainda não está provado:

- Se a chamada de fato ocorreu para o job da ME6. A 6116 não deixa rastro no banco; só o `console.error` em caso de erro.
- O diagnóstico em §7 confirma o que é possível confirmar nos dados:
  - o job da ME6;
  - as linhas sem dexId;
  - as cartas Pokémon geradas.
- Se a chamada não tivesse ocorrido, o resultado no banco seria o mesmo (0 de 114). A causa estrutural, porém, independe disso: mesmo executada, a resolução daria 0 sem sinalizar nada.

## 3. Procedimento canônico reutilizado (2254 — ME5.5/ME5.5CC)

Mapeamento editorial congelado: `me6_primary_species_mapping.tsv`, sha256 `4b9388e5…f9563`.

- Fonte: pokemontcg.io v2 `cards?q=set.id:me6`, campo `nationalPokedexNumbers`.
- 141 cartas na fonte: 114 Pokémon, 24 Treinador, 3 Energia.
- As 114 Pokémon têm número nacional único: **87 espécies, 0 ambíguas, 0 multi-Pokémon**.
- Decisões editoriais aplicadas:
  - Mega Evolução → espécie base (precedente me01-086);
  - Heat Rotom ex → Rotom #0479 (forma não é espécie);
  - especiais 104–141 (26 cartas) → mesma espécie da carta-base de mesmo nome. O gerador recusa se isso não valer.
- TCGdex confirma nome e categoria, mas não o número nacional.

## 4. Artefatos (gerados por `build_me6.py`; não editar à mão)

| Arquivo | Modo | sha256 (16) | Papel |
|---|---|---|---|
| `ME6_PRE_readonly.sql` | gate | `c58c4654e01be378` | Pré-verificação. Veja os itens logo abaixo da tabela. |
| `2278_resolve_primary_species_me6.sql` | write | `10ef8a7013782aa9` | Migration candidata (§5). |
| `ME6_POST_readonly.sql` | gate | `7a10c4f7c94e6b03` | Pós-verificação. Veja os itens logo abaixo da tabela. |
| `5908_validate_me6_species_HARNESS.sql` | — | `648debe9cba26b77` | Definições do ensaio, só em `pg_temp` (§6). |
| `5908_RUN_me6_trial_rollback_MGMTAPI.sql` | write | `02e03a00a4cc4fd0` | Ensaio. Moldura + 5908 + 2278 byte a byte + sentinela. |
| `ME6_ROLLBACK_PRE_readonly.sql` | gate | `3f240eb9dbc16fa7` | Gate próprio do rollback: só as 114 linhas da operação 2278. |
| `ROLLBACK_2278.sql` | write | `d5393a237801768c` | Rollback proporcional (§8). |
| `ME6_IMPORT_DIAGNOSIS_readonly.sql` | read | `584419123c9947c9` | Diagnóstico do job da ME6 e cobertura por Set (§7). |
| `static_check_me6.py` | — | `35309d5ba451861f` | Verificação estática com 30 mutações. |

O que o PRE confere:

- Set ME6 único, com 114 Pokémon ativas.
- O plano está íntegro (md5 de número:dex `14f6450e16323edd6236e171bd6a0e74`).
- Cada número acha 1 carta Pokémon, e as espécies existem.
- **Nomes conferem.** Se não conferirem, a chave `nomes_divergentes` lista o que diverge.
- Nenhuma Pokémon fora do plano.
- **ME6 com 0 espécie.**
- Writer, leituras e administrador presentes.
- Pré-condições da regressão, só em contagens: cópias livres, em outra coleção e Pokédex com a posição, para 057 e 063.

O que o POST confere:

- 114/114 com espécie, nenhuma Treinador ou Energia com espécie, e o plano confere por md5.
- Evidência e auditoria completas.
- Casos nomeados: 057→31, 063→491, 023→479, 034→479, 084/138/141→384, 055→29, especiais.

Chaves `*_md5` comuns a PRE, POST e ao gate do rollback (o executor exige igualdade entre gates consecutivos):

- catálogo ME6;
- Primary Species fora da ME6;
- `physical_card`, `collection_allocation`, `collection_pokedex_position_assignment`, `collection_layout_slot_assignment`, `collection`, `storage_container`;
- funções 5204/5208/6114/6115/6116/6119;
- gatilhos de `card_primary_species`, alocação e vínculos.

Manifestos:

| Manifesto | Passos | Quando |
|---|---|---|
| `ME6_DIAGNOSIS_MANIFEST.txt` | DIAG (read) | Primeiro. Só leitura. |
| `ME6_TRIAL_MANIFEST.txt` | PRE → RUN | Ensaio. O passo 2 termina **sempre** em erro; o PASS é o SQLSTATE **C6EOK**. |
| `ME6_TRIAL_AFTER_MANIFEST.txt` | PRE | Logo após o ensaio. Prova o rollback: `me6_sem_especie = true`. Comparar à mão as `*_md5` com o passo 1 do ensaio. |
| `ME6_APPLY_MANIFEST.txt` | PRE → 2278 → POST | Rodada B. **Não autorizada.** |
| `ME6_ROLLBACK_MANIFEST.txt` | ROLLBACK_PRE → ROLLBACK → PRE | Só se necessário, com autorização. |

## 5. Migration candidata 2278

Usa a função de sessão `pg_temp.m2278_resolve()`, chamada por um `DO` que personifica o administrador (`v_apply = true`, como na 2254). Antes de qualquer escrita, passa pelos gates abaixo.

| Gate | Controle |
|---|---|
| Admin | `auth.uid()` = administrador fixo **e** `is_admin()`. Fora disso, `M2278_NOT_ADMIN`. |
| G0 | Plano com 114 números únicos e md5 congelado. Set ME6 único. |
| G1 | Cada número acha **exatamente 1** carta ativa da ME6 (duplicidade ou ausência → STOP), de categoria POKEMON, e a espécie existe. |
| G2 | Nome do catálogo = nome da fonte, normalizado (minúsculas, sem espaço, ponto, dois-pontos, apóstrofo e hífen). **Sem exceções e sem aproximação.** Qualquer divergência → STOP com a lista. |
| G3 | Nenhuma carta Pokémon ativa da ME6 fora do plano. |
| G4 | `lock table card_primary_species in share row exclusive mode`, que impede inserção concorrente até o fim. Espécie já gravada diferente do plano → **STOP, nada gravado**. Espécie já gravada igual ao plano → inalterada, **nunca sobrescrita**. |
| Escrita | Só onde não há linha, só por `admin_resolve_card_primary_species` (EDITORIAL_RECONCILIATION + `catalog_admin_action_log`). Evidência por carta: `source = POKEMON_TCG_API`, `external_card_id = me6-N`, `national_dex_numbers = [dex]`, `source_name`, `evidence`, `mapping_sha256`, `operation = 2278`, `observed_at = 2026-12-08`. |
| G5 | Pós-condição: 114/114 iguais ao plano e nenhuma carta não-Pokémon da ME6 com espécie. |
| Reaplicação | Idempotente: 0 gravadas e 114 inalteradas, sem auditoria nova. O `drop function if exists` evita colisão na mesma sessão. |

Não toca exemplares, alocações, locais, coleções, vínculos da Pokédex, catálogo, as funções 5204/5208, nem Treinadores e Energias. Os gatilhos de `card_primary_species` (6113) não têm efeito colateral. O 6119 dispara só em `INSERT` de alocação.

## 6. Ensaio transacional 5908 (26 verificações + GATE)

Moldura (mesma família da 5905):

- **T2:** `REPEATABLE READ, READ WRITE`. Os retratos antes e depois ficam no mesmo instantâneo, sem falso FAIL por atividade concorrente.
- **T3:** limites.
- **T4:** trava de COMMIT por FK adiada.
- **T6:** pré-checagem. Recusa se a ME6 já tiver espécie, se faltar dependência, se houver gatilho com efeito externo ou lock antigo.
- **T7a:** definições.
- **T7b:** retrato e leituras reais anteriores.
- **T8:** 2278 integral.
- **T9:** verificações + sentinela, que **sempre** aborta com C6EOK/C6ENO. A mensagem sai sem UUIDs (redigidos) e limitada a 6 itens de 60 caracteres.

| Grupo | Prova |
|---|---|
| P.1 | ME6 com 0 espécie antes. |
| A.1–A.6 | Exatamente 114 da operação 2278, cobertura 100%, nenhuma Treinador ou Energia com espécie, plano por md5, evidência igual ao plano, 114 registros de auditoria **nesta transação** (old nulo, new = espécie gravada). |
| B.1–B.7 | Sem efeito colateral: Primary Species de outros Sets, exemplares, alocações, vínculos da Pokédex, bolsos, coleções, locais, catálogo ME6, funções e gatilhos. |
| R.1 | **Nidoqueen 057 → #0031**, como o dono, com dados reais descobertos dinamicamente. Antes, nenhuma cópia ME6 é candidata. Depois, alguma Pokédex devolve pela 5208 **exatamente** as cópias permitidas, com ≥ 1 livre (ex.: ETB006). A cópia alocada em outra coleção (ex.: coleção ME6) **nunca** aparece. Na 5204, `copies_available` sobe exatamente pelo número de cópias livres. |
| R.2 | **Darkrai 063 → #0491**: idem. |
| R.3 | Heat Rotom ex 023/119 e Rotom 034 → 479; Mega Rayquaza ex 084/138/141 → 384; Nidoran♀ 055 → 29. |
| R.4 | Especiais 104–141: as 26 com a espécie da carta-base de mesmo nome. |
| R.5 | Formas (023, 034, 084, 055): nenhuma cópia fora da regra vira candidata. |
| R.6 | As leituras não escreveram nada (retrato igual; 6119 não disparou). |
| C.1 | Reaplicação idempotente. |
| C.2 | Divergência: Nidoqueen alterada para #0030 → `G4_DIVERGENCIA`, nada gravado. |
| C.3 | Estado parcial: falta Darkrai → grava só ela, com auditoria. |
| C.4 | Treinador ou Energia → `…REQUIRES_POKEMON_CATEGORY`. |
| C.5 | Não-administrador → `M2278_NOT_ADMIN`. |
| C.6 | Os sub-ensaios C.* não deixaram resíduo. |

Nenhuma captura real e nenhum vínculo da Pokédex alterado. As únicas escritas são da própria 2278 e dos sub-ensaios, todas desfeitas (sub-blocos `C6RBK` + sentinela).

## 7. Diagnóstico somente leitura (proposto, não executado)

`ME6_IMPORT_DIAGNOSIS_readonly.sql`. Finalidade:

1. Para cada job da ME6:
   - fonte, status, datas e contadores;
   - linhas com a chave `dexId` e com `dexId` preenchido;
   - cartas Pokémon resultantes.

   Isso confirma ou refuta "importado sem dexId".
2. Todos os Sets com cobertura de espécie incompleta, com a fonte e as linhas com dexId do job mais recente. São os outros Sets vulneráveis.
3. Sanidade: `leitura_enxerga_catalogo`. Se o papel de leitura não enxergar o catálogo por RLS, o resultado vazio fica explícito.

Devolve só contagens, códigos, datas e ids de job. Não devolve dados de usuário.

Comando (para revisão; executado pelo proprietário):

```
.\scripts\v1-13\Invoke-ReviewedSql.ps1 -Repo . -Projeto qjfutqujxrbzgrtkpgkg `
  -Manifesto database\proposals\2026-12-08-me6-primary-species\ME6_DIAGNOSIS_MANIFEST.txt `
  -ShaManifestoEsperado d71319ef6725a79f8807cb878fc39c73b1bf4a774ba89a6a25d749f068858d1d
```

## 8. Rollback proporcional

Primeiro, o gate próprio (`ME6_ROLLBACK_PRE`) exige que a ME6 tenha **só** as 114 linhas da operação 2278. Depois, `ROLLBACK_2278.sql` **recusa** nos casos abaixo:

- qualquer linha que não seja da 2278, ou que tenha sido alterada desde então (`RB_ESTADO_INESPERADO`). Uma correção editorial posterior exige decisão, não rollback cego;
- vínculo da Pokédex em exemplar ME6 criado depois da 2278 (`RB_VINCULOS_DEPENDENTES`).

Se passar por essas travas, remove **só** as linhas da ME6 com `operation = 2278` e exige exatamente 114 removidas (`RB_REMOCAO_PARCIAL`). Em seguida o PRE roda de novo, com as mesmas `*_md5`.

A auditoria da 2278 permanece em `catalog_admin_action_log`: não há ação de remoção homologada. A prova do rollback é o registro do executor.

## 9. Proposta de automação permanente (somente plano, não implementado)

Decisão de produto: o mapeamento de espécies é automático e parte integrante da importação de novos Card Sets.

**Estados por Set**, derivados e consultáveis, sem fonte paralela de verdade:

1. **Catálogo importado**: job confirmado.
2. **Resolução de espécies**: *concluída* (100% das Pokémon com espécie) ou *pendente de revisão* (lista de pendências com motivo).
3. **Integração com a Pokédex validada**: só com cobertura 100%, ou com pendências aprovadas explicitamente pelo administrador. Nunca com pendência não aprovada.

**Fluxo na importação:**

- **(a) TCGdex `dexId`**, a fonte confiável primária, como hoje.
- **(b) Fallback homologado, para as cartas sem dexId:**
  - número nacional da pokemontcg.io pelo id do Set + número da carta;
  - sempre com gate de nome normalizado contra o catálogo e de categoria POKEMON;
  - evidência congelada em staging (dado externo → staging → validação → canônico).
- **(c) Regras editoriais canônicas versionadas**: Mega → espécie base; forma regional ou alternativa → espécie nacional. São as mesmas regras do mapeamento ME6.
- **(d) Ambiguidade vai para a fila de revisão editorial e nunca é escolhida automaticamente.** Exemplos: multi-Pokémon, divergência de nome, dex ausente nas duas fontes, divergência entre as fontes.
- **(e) Relatório automático de cobertura** ao fim do job: considerados, resolvidos, pendentes por motivo.
- **(f) Reprocessamento seguro**: idempotente e nunca sobrescreve. Divergência com o que já existe vira pendência, como no G4.
- **(g) Admin informado** na tela do job e no Catálogo Editorial: estado do Set e pendências.

**Menor intervenção que torna isso obrigatório** (próxima rodada, com autorização):

1. **Gate no chamador.** Os três chamadores passam a ler `status` e `unresolved`/`ambiguous`/`conflict` da 6116 e a exibir o resultado. Com `unresolved + ambiguous + conflict > 0`, o job conclui como **"Catálogo importado — espécies pendentes"**, e não como sucesso pleno.
2. **Função de leitura de cobertura por Set**, uma consulta agregada indexada pela chave primária de `card_primary_species`. Ela alimenta o estado e o relatório, sem tabela nova.
3. **Estado "integração validada"** como marcação explícita do administrador, só quando a cobertura é 100% ou há pendências aprovadas.
4. **Fallback (b) num segundo incremento**, como resolvedor editorial automatizado: mesmo writer, mesma evidência da 2278, aplicado só às cartas *unresolved* e com os mesmos gates.

Os itens 1 a 3 já eliminam a conclusão silenciosa. O item 4 elimina a dependência manual na importação normal.

## 10. Testes e critérios de homologação

| Etapa | Critério |
|---|---|
| Static check | `python static_check_me6.py` → PASS com 30/30 mutações detectadas (**validado automaticamente**, 2026-12-08). |
| Auditoria independente | Rodada 1 feita: 0 bloqueantes. M1, M2 e menores 1–5, 7, 9, 11, 13 e 15 foram corrigidos neste ciclo. Para os menores 6, 8, 10, 12 e 14, veja a lista logo abaixo da tabela. Recomendado: re-auditoria só do delta antes do ensaio. |
| Diagnóstico | Executado e revisado. ME6 sem dexId confirmado, ou divergência sinalizada antes de prosseguir. |
| PRE | PASS. Pontos a conferir: `nomes_divergentes = []`; `regressao_precondicoes` com ≥ 1 cópia livre e ≥ 1 em outra coleção para 057 e 063. |
| Ensaio | Passo 2 com SQLSTATE **C6EOK**: 26/26 + GATE PASS, trava intacta, ≤ 120 s. Depois, o AFTER (PRE) com PASS e `*_md5` iguais ao passo 1. |
| Aplicação (rodada B) | PRE → 2278 → POST PASS. Cópia canônica em `database/migrations/` só após a confirmação. |
| Homologação visual | Na Pokédex, Nidoqueen e Darkrai mostram "há carta livre". O vínculo oferece a cópia de ETB006 e não oferece a da coleção ME6. A ficha da espécie lista as cartas ME6. Treinadores e Energias continuam sem espécie. |

Tratamento dos menores 6, 8, 10, 12 e 14 da auditoria:

- **6:** documentado. R.5 é de consistência.
- **8:** documentado. C.5 cobre o uuid diferente.
- **10:** comparação manual das `*_md5`, prevista na linha "Ensaio".
- **12:** o PRE lista as divergências.
- **14:** a 2278 avulsa herda os limites do papel.

## 11. Riscos residuais

- **Nome em português no catálogo.** O G2 para tudo, sem exceções. Se o PRE listar divergências, a decisão editorial vem antes do ensaio, por número.
- **Pré-condições da regressão.** Se a Pokédex do dono não tiver a geração da espécie no escopo, ou se não houver cópia em outra coleção, R.1/R.2 reprovam (C6ENO) por falta de cenário, e não por defeito. O PRE já mostra as contagens.
- **`copies_available` com a posição já conquistada.** A 5204 calcula a contagem independentemente do estado. Se divergir no real, R.1 reprova com detalhe. Nesse caso é investigar, não ajustar o critério.
- **Fonte externa.** A pokemontcg.io é comunitária. O mapeamento está congelado (sha256) e conferido por nome e categoria. Uma mudança posterior na fonte não afeta a 2278.
- **Sintaxe.** Não há parser PostgreSQL no ambiente do agente. Toda a sintaxe foi validada **por inspeção** e pela auditoria, e só o ensaio a valida de fato. Um erro de compilação no ensaio aborta tudo sem efeito.
- **Vínculos de exceção antigos** feitos com cartas ME6 continuam como exceção. Reclassificá-los é uma decisão separada.

## 12. Rodada 03 (2026-12-08): evidência LIVE, revisão diferencial e gate do ensaio

### 12.1 Diagnóstico LIVE

Execução `run-20261208T235255Z`: exit 0, PASS, leitura como `supabase_read_only_user`, `leitura_enxerga_catalogo = true`.

Job da ME6 `7bc7e524…`:

| Campo | Valor |
|---|---|
| Fonte | TCGDEX (`me06`) |
| Status | `COMPLETED` |
| Criado em | 2026-11-08 |
| Linhas | 141 lidas, 141 inseridas |
| Linhas com a chave `dexId` | **0** (preenchidas: **0**) |
| Cartas Pokémon geradas | 114 |
| Cartas Pokémon com espécie | **0** |

Quatro fatos distintos:

1. **Falta de `dexId` na fonte — comprovada.** Nenhuma das 141 linhas do job tem a chave.
2. **Ausência de resolução de espécies — comprovada pelo resultado.** 0 de 114 cartas com espécie.
3. **Ausência de controle obrigatório de cobertura — comprovada.**
   - O job está `COMPLETED` com cobertura zero.
   - Pelo código, nenhum chamador lê os contadores da 6116.
4. **Execução da rotina de resolução no job da ME6 — NÃO demonstrável.**
   - A 6116 não grava resultado.
   - Os chamadores só registram erro no console.
   - Pelo código, executada ou não, a rotina daria 0 resolvidas sem sinalizar nada; mas não se afirma que ela rodou.

Cobertura geral: 186 Sets completos, 13 incompletos, **264** cartas Pokémon sem espécie (114 da ME6 + **150** em outros 12 Sets).

### 12.2 Outros Sets: 150 pendências (registro; NÃO tratadas nesta rodada)

| Set | Pokémon | Com espécie | Sem espécie | Linhas com dexId no último job |
|---|---|---|---|---|
| **MEP** | 108 | 87 | **21** | 87 |
| SM12 | 228 | 199 | 29 | 228 |
| SM10 | 195 | 173 | 22 | 195 |
| SM11 | 215 | 195 | 20 | 215 |
| SM9 | 155 | 135 | 20 | 155 |
| SMP | 236 | 220 | 16 | 236 |
| SVP | 215 | 208 | 7 | 208 |
| HGSS3 | 80 | 76 | 4 | 80 |
| HGSS4 | 96 | 92 | 4 | 96 |
| **ME5.5** | 158 | 155 | **3** | 0 |
| SM115 | 52 | 49 | 3 | 52 |
| ECARD3 | 156 | 155 | 1 | 156 |
| **Total** | | | **150** | |

O que os números mostram:

- **Dois perfis diferentes.**
  - Em MEP e SVP, o número de pendências coincide com linhas sem dexId no último job.
  - Em SM9–SM12, SMP, HGSS3/4, SM115 e ECARD3 o último job tem dexId em **todas** as linhas e, mesmo assim, faltam espécies.
  - ME5.5 já tinha sido tratada pela 2254 e ainda tem 3 pendências.
- **Nenhuma causa é presumida.** Hipóteses como multi-Pokémon, cartas fora do último job ou decisão editorial antiga ficam para verificação por Set, carta a carta.
- **Prioridade da futura verificação de cobertura:** **MEP** (21 sem espécie, Set atual) e **ME5.5** (3 restantes após a 2254).
- Nenhuma migration para esses Sets nesta rodada.

### 12.3 Revisão diferencial pós-auditoria

Escopo: as correções aplicadas após a auditoria 1. Auditoria independente 2, só do delta: **0 bloqueantes**.

| Item | Parecer |
|---|---|
| 2278 | Correta. Veja os detalhes logo abaixo da tabela. |
| RUN | `REPEATABLE READ, READ WRITE` como 1ª instrução: gramática correta, e um SET não tira snapshot. Se o canal tiver executado consulta antes, a instrução falha com `25001` sem persistir nada. Sentinela: UUID redigido, 60 caracteres, 6 itens, `failed_truncated` coerente. |
| Harness 5908 | A.5 funciona: a `m2278_plan` existe até o fim da transação, e os C.* que a recriam são desfeitos. A mensagem de probe não concatena dados. |
| PRE / POST / ROLLBACK_PRE | Gates válidos para o executor: um único SELECT, sem `$`, sem palavra de escrita. As mesmas 10 chaves `*_md5` nos três. As chaves novas do PRE não são booleanas (informativas) ou são booleanas e corretas (`me6_pokemon_114`). |
| Mapeamento | TSV inalterado (sha256 `4b9388e5…`). O plano embutido é igual ao TSV (static check). |
| Invariantes | Exemplares, coleções, alocações, locais, bolsos e vínculos da Pokédex conferidos por md5 no ensaio (B.*) e nos gates. A 2278 não referencia essas tabelas (static check). |
| Rollback | Restrito à operação 2278, com recusa de estado inesperado e de vínculos dependentes. Gate próprio. |
| Static check | PASS, com 30/30 mutações detectadas. |
| Manifestos | Os 5 conferem com o sha256 dos arquivos. |

Detalhes da 2278:

- O `drop function if exists pg_temp.…` funciona em sessão nova: emite NOTICE e não cria o schema temporário.
- O `lock table … in share row exclusive mode`:
  - não bloqueia leitores (5204/5208);
  - bloqueia só os escritores de `card_primary_species` em outras sessões;
  - não conflita com o próprio writer nem com os gatilhos 6113;
  - não oferece risco realista de deadlock.
- Sob REPEATABLE READ, uma inserção concorrente anterior à trava resulta em erro (23505/40001), nunca em sobrescrita.

**Menores registrados, sem correção nesta rodada** (não são bloqueantes; os artefatos ficam congelados e os hashes inalterados):

- **m1.** A 2278 avulsa não tem `lock_timeout` (o ensaio tem 2s no T3). Corrigir antes da rodada B, com `set lock_timeout = '5s'` na função. Isso exige regerar e re-hash, e é **pré-condição da aplicação, não do ensaio**.
- **m2.** O T6 não confere o nível de isolamento. Na prática é redundante: se o SET falhar, a instrução 1 aborta com `25001`.
- **m3.** A.5 é quase circular (plano contra plano); o G2 já garante nome contra catálogo.
- **m4.** Faltam âncoras no static check para `drop function if exists`, `REPEATABLE READ` e as chaves novas do PRE.

Veredito da revisão: **aprovada para o ensaio.**

### 12.4 Gate do ensaio — SUBSTITUÍDO pela §16.6 (rodada 04; hashes abaixo obsoletos)

| Item | Valor |
|---|---|
| Manifesto | `database\proposals\2026-12-08-me6-primary-species\ME6_TRIAL_MANIFEST.txt` (PRE gate → RUN write) |
| SHA-256 do manifesto | `4f1d570120e1d524256bcc403b76ee4efeddf8d68bbc8b6b24f66ff472eb2516` |
| Resultado esperado | Passo 1 (PRE) PASS. Passo 2: o executor registra `STOP: erro no passo 2` (**previsto**), e o stderr traz **SQLSTATE `C6EOK`** e `MS_C6E APROVADO` com `total 26`, `passes 26`, `gate PASS`, `trap_intact true`, `duration_ms ≤ 120000`. |
| PRE posterior | `ME6_TRIAL_AFTER_MANIFEST.txt`, sha256 `80c9e39664ca80b7527e6ded10d8e5ceaa86961fb9149ea102b3623eae4eece5`. PASS com `me6_sem_especie = true` e as 10 chaves `*_md5` iguais às do passo 1 do ensaio (comparação manual dos dois `passo01.stdout.json`). |

Comandos:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\v1-13\Invoke-ReviewedSql.ps1 -Repo . `
  -Manifesto database\proposals\2026-12-08-me6-primary-species\ME6_TRIAL_MANIFEST.txt -Projeto qjfutqujxrbzgrtkpgkg `
  -ShaManifestoEsperado 4f1d570120e1d524256bcc403b76ee4efeddf8d68bbc8b6b24f66ff472eb2516

powershell -ExecutionPolicy Bypass -File scripts\v1-13\Invoke-ReviewedSql.ps1 -Repo . `
  -Manifesto database\proposals\2026-12-08-me6-primary-species\ME6_TRIAL_AFTER_MANIFEST.txt -Projeto qjfutqujxrbzgrtkpgkg `
  -ShaManifestoEsperado 80c9e39664ca80b7527e6ded10d8e5ceaa86961fb9149ea102b3623eae4eece5
```

**Condições objetivas de interrupção (STOP; nada de reexecutar nem ajustar critérios):**

1. **Hash.** O executor recusa o manifesto (sha256 diferente) ou o hash de algum arquivo.
2. **PRE reprovado** (gate do passo 1), por exemplo:
   - `nomes_conferem = false` (ver `nomes_divergentes`: decisão editorial antes de qualquer nova tentativa);
   - `me6_sem_especie = false`;
   - `plano_cartas_unicas = false`;
   - `plano_especies_existem = false`;
   - `me6_pokemon_114 = false`;
   - `executor` ≠ postgres.
3. **Pré-condições da regressão.** No PRE, `regressao_precondicoes` com 0 em `livres`, `em_outra_colecao` ou `pokedex_com_posicao` para 057 ou 063. Nesse caso, um eventual C6ENO em R.1/R.2 reflete falta de cenário: registrar e não repetir.
4. **Passo 2 sem `C6EOK`.** Qualquer outro SQLSTATE:
   - `C6ENO` (ver `failed`);
   - `25001` (o isolamento não pôde ser aplicado no canal);
   - erro de T6 ("RECUSAR");
   - erro de compilação ou sintaxe;
   - timeout;
   - `55P03` (lock).
5. **`C6EOK` com `trap_intact` ≠ true ou `duration_ms` > 120000.**
6. **PRE posterior reprovado.** Especialmente `me6_sem_especie = false`, que indicaria persistência: **incidente**. Também se alguma `*_md5` divergir das do passo 1 do ensaio.

## 13. Prevenção definitiva — requisitos obrigatórios da próxima correção estrutural

Decisão de produto registrada: o mapeamento de espécies é automático e parte integrante da importação. Nada disso é implementado nesta rodada.

1. **Todo importador de Card Set aciona a resolução automática:** a tela TCGdex, a Edge Function de revalidação, o bootstrap e qualquer importador futuro.
2. **A ausência de `dexId`** provoca tentativa de resolução por **fonte alternativa homologada**, com gates de nome e categoria e evidência congelada.
3. **A cobertura é avaliada antes** de declarar a integração com a Pokédex concluída.
4. **Casos ambíguos** (multi-Pokémon, divergências) seguem para **revisão editorial**, nunca para escolha automática.
5. **Nenhuma falha de cobertura é ignorada silenciosamente.** Status e contadores da resolução passam a ser lidos e persistidos.
6. **O administrador vê o estado de integração com a Pokédex** por Set: Catálogo importado → Resolução de espécies concluída ou pendente de revisão → Integração com a Pokédex validada.
7. **Reprocessamentos são seguros e idempotentes:** nunca sobrescrevem, e divergência vira pendência.

Detalhamento técnico em §9. As 150 pendências de §12.2 são o primeiro insumo da verificação de cobertura, com MEP e ME5.5 em destaque.

## 14. Próximo passo (rodada 03)

- **GO** para o ensaio, pelo gate de §12.4, quando autorizado.
- **HOLD** para:
  - a aplicação da 2278 (pré-condição adicional: m1);
  - qualquer gravação persistente;
  - correções de outros Sets;
  - a automação do importador;
  - commit e push.

## 15. Próximo passo (rodada 02, histórico)

**GO recomendado** para, nesta ordem e com autorização:

1. o diagnóstico (read);
2. a re-auditoria do delta;
3. o ensaio (PRE → RUN) + AFTER.

**HOLD** para:

- a aplicação da 2278;
- qualquer escrita persistente;
- commit e push;
- a automação do importador.

## 16. Rodada 04 — correção editorial pontual do gate de nomes

### 16.1 Causa raiz confirmada

O manifesto do ensaio parou de forma controlada no passo 1 (PRE), na execução `run-20261209T000246Z`:
- resultado `STOP: gate do passo 1 reprovado`, com o RUN nunca enviado;
- `nomes_conferem = false`, com exatamente 2 divergências: `["023","Rotom Calor ex","Heat Rotom ex"]` e `["119","Rotom Calor ex","Heat Rotom ex"]`.

Todos os demais critérios deram true:
- 141 cartas ativas;
- `me6_pokemon_114`, `me6_sem_especie`, `plano_integro`, `plano_cartas_unicas`, `plano_especies_existem` e `sem_pokemon_fora_do_plano`;
- `regressao_precondicoes` com 057 e 063 = 1 livre, 1 em outra coleção e 1 Pokédex com a posição.

Causa: o catálogo usa o nome oficial pt-BR "Rotom Calor ex", e a fonte (pokemontcg.io) usa o nome em inglês "Heat Rotom ex". O G2 compara os nomes sem exceções, como previsto (o README da rodada 02 já registrava o risco). Não é defeito do mapeamento: a espécie (#0479) está correta.

### 16.2 Correção (menor alteração)

| Artefato | Mudança |
|---|---|
| `me6_name_equivalences.tsv` (**novo**, sha256 `e44807f7b9f548beb842e41b2e95f4858fb859002af0801edacc9992acf58a57`) | Duas linhas: `ME6 · 023` e `ME6 · 119` · `Rotom Calor ex` · `Heat Rotom ex` · `479`, com justificativa. O TSV original do mapeamento **não muda** (`4b9388e5…`); a fonte segue registrada como "Heat Rotom ex". |
| `build_me6.py` | `load_equivalences()` recusa a geração se o arquivo tiver qualquer coisa além de 023/119, se número, nome da fonte ou espécie divergirem do plano congelado, se faltar justificativa ou se a equivalência for desnecessária. Também acrescenta o predicado `EQ_MATCH`. |
| PRE | Uma divergência só é ignorada se casar com a equivalência **exata**: número, nome exato do catálogo (com maiúsculas e espaços), nome exato da fonte e espécie. Novo booleano `equivalencias_exatas`: as 2 equivalências foram usadas e o arquivo tem 2 linhas. Nenhuma chave `*_md5` nova. |
| 2278 | `c_eq` e `c_eq_sha` embutidos. G0 exige 2 equivalências. G2 com o mesmo `EQ_MATCH` exato. Novo **G2b**: toda equivalência aprovada precisa ser usada (`G2_EQUIVALENCIA_NAO_APLICADA`). A evidência das cartas 023/119 ganha `catalog_name` e `name_equivalence_sha256`; `source_name` segue "Heat Rotom ex". |
| Harness 5908 | Duas verificações novas, A.7 e C.7 (detalhadas em §16.4); total de **28**. |
| Sem mudança | POST, ROLLBACK_2278, ROLLBACK_PRE e DIAGNOSIS: os hashes desses arquivos não mudaram. |

Diff completo: PRE, 2278 e harness contra a versão da rodada 03, gerados pelo `build_me6.py`.

### 16.3 Justificativa editorial

- "Rotom Calor ex" é o nome oficial em português da mesma carta que a fonte chama de "Heat Rotom ex": a forma Calor de Rotom.
- A forma não é espécie própria, então a espécie nacional é **#0479 Rotom**. A fonte informa esse número para as duas cartas.
- A 119 é a versão especial da 023: mesmo nome e mesma espécie, com R.4 conferindo contra a carta-base.
- Aprovação do proprietário na rodada ME6-SPECIES-RECOVERY-04.
- Não há comparação aproximada nem regra de idioma: a exceção vale só para esses dois números e esse par exato de nomes.

### 16.4 Provas

Estáticas — `static_check_me6.py`: **PASS, 41/41 mutações detectadas**.

- **Equivalências:**
  - a migration, o PRE e o TSV têm exatamente 023 e 119 (`Rotom Calor ex`, `Heat Rotom ex`, 479);
  - o sha confere;
  - existe a trava G0.
- **G2/G2b:** o predicado exato está presente nas duas consultas, e o G2b está presente.
- **Modelo de referência do G2**, com a mesma regra do SQL.
  - Passam: 023/119 "Rotom Calor ex", nomes iguais à fonte e Nidoran♀.
  - São bloqueados:
    - 057, 034 e 063 renomeadas "Rotom Calor ex";
    - 023 "Rotom Calor ex X", "rotom calor ex", "Rotom Calor" e "Rotom  Calor ex";
    - 084 "Mega Rayquaza Calor ex";
    - 057 "Nidoqueen ex";
    - equivalência com espécie 480.
- **Mutações novas detectadas:**
  - equivalência extra (057);
  - equivalência sem nome exato, sem espécie ou sem número;
  - G2b removido;
  - G2 virando exceção global;
  - PRE frouxo;
  - C.7 com caso trocado, aceitando qualquer erro ou sem o caso G2b;
  - A.7 frouxo.

No ensaio (a executar):
- **A.7.** Só 023 e 119 têm `catalog_name = "Rotom Calor ex"`, espécie 479, sha das equivalências e `source_name = "Heat Rotom ex"`.
- **C.7.** Em sub-blocos desfeitos, cada um com uma linha alterada, renomear:
  - 057 e 034 para "Rotom Calor ex";
  - 023 para "Rotom Calor ex X";
  - 119 para "Rotom Calor EX".

  Cada caso precisa dar `G2_NOME_DIVERGENTE` **da própria carta**. Renomear 023 de volta para "Heat Rotom ex" precisa dar `G2_EQUIVALENCIA_NAO_APLICADA: 1 de 2`.
- **C.6.** O retrato completo, incluindo `catalogo_me6_md5`, que contém os nomes, fica igual depois dos sub-ensaios. Isso prova que as renomeações foram desfeitas.
- **Mantidas:**
  - A.1–A.2 (114/114);
  - R.1 Nidoqueen #0031 e R.2 Darkrai #0491;
  - R.3 (023/119/034 → 479);
  - B.2–B.5 (exemplares, alocações, vínculos, bolsos, coleções e locais intactos).

### 16.5 Revisão diferencial

Auditoria independente 3, só do delta: **0 bloqueantes e 0 médios**.

- Os três menores sobre a robustez do teste foram corrigidos neste ciclo:
  - A.7 com `coalesce` e `source_name`;
  - C.7 com `row_count = 1`, erro conferido por número da carta e `v_card` zerado;
  - casos 119 e G2b em tempo de execução.
- O quarto fica registrado: o SQL não recalcula o hash do conteúdo de `c_eq`. A integridade depende do sha256 dos arquivos no manifesto e do static check, como já acontece com os nomes da fonte no plano.
- Os gatilhos de `card` (141) e as constraints (nome não vazio, `varchar(200)`, UNIQUE só por número e por ordem) não interferem em C.7.
- Continua pendente, como pré-condição da aplicação e não do ensaio, o menor m1 da §12.3 (`lock_timeout` da 2278 avulsa).

### 16.6 Gate do novo ensaio — EXECUTADO e homologado (§17.1); hashes do manifesto e do RUN substituídos na §17.3

Manifesto do ensaio: `ME6_TRIAL_MANIFEST.txt`, sha256 `3335434e87bd6b4339dee57c7fc6604bd3332672c5ead9782131ec286eacf4bc`.

| Arquivo | sha256 |
|---|---|
| PRE | `b7aa72f47974761d7008010a301b3bb6d015af4e6ac4d2cc77384d57236f4158` |
| RUN | `ce9dab82042f02ca8c19f39d3a6654753209d7db2e9b35de0cc806009e08b3f8` |

```powershell
powershell -ExecutionPolicy Bypass -File scripts\v1-13\Invoke-ReviewedSql.ps1 -Repo . `
  -Manifesto database\proposals\2026-12-08-me6-primary-species\ME6_TRIAL_MANIFEST.txt -Projeto qjfutqujxrbzgrtkpgkg `
  -ShaManifestoEsperado 3335434e87bd6b4339dee57c7fc6604bd3332672c5ead9782131ec286eacf4bc
```

Resultado esperado:
- passo 1 (PRE) PASS, com `nomes_conferem = true`, `equivalencias_exatas = true` e `nomes_divergentes = []`;
- passo 2: `STOP: erro no passo 2` (previsto), com o stderr trazendo SQLSTATE **`C6EOK`**, `MS_C6E APROVADO`, `total 28`, `passes 28`, `gate PASS`, `trap_intact true` e `duration_ms ≤ 120000`.

PRE posterior: `ME6_TRIAL_AFTER_MANIFEST.txt`, sha256 `11caae2fb0cada4df328c30e8aa10e068cbb7ac40e73ef52e1e65b5aaa14ca05`.

```powershell
powershell -ExecutionPolicy Bypass -File scripts\v1-13\Invoke-ReviewedSql.ps1 -Repo . `
  -Manifesto database\proposals\2026-12-08-me6-primary-species\ME6_TRIAL_AFTER_MANIFEST.txt -Projeto qjfutqujxrbzgrtkpgkg `
  -ShaManifestoEsperado 11caae2fb0cada4df328c30e8aa10e068cbb7ac40e73ef52e1e65b5aaa14ca05
```

O PRE posterior deve passar, com `me6_sem_especie = true` e as 10 chaves `*_md5` iguais às do passo 1 do ensaio.

**STOP**, sem reexecutar nem ajustar critérios, se:

1. O executor recusar algum hash.
2. O PRE reprovar, por exemplo:
   - `nomes_conferem = false` (uma nova divergência exige decisão editorial carta a carta);
   - `equivalencias_exatas = false` (o catálogo de 023/119 mudou);
   - `me6_sem_especie = false`;
   - plano, cartas ou espécies inválidos;
   - `executor` diferente de postgres.
3. `regressao_precondicoes` mostrar 0 em algum campo para 057 ou 063.
4. O passo 2 vier com qualquer código diferente de `C6EOK`: `C6ENO` (ver `failed`), `25001`, recusa do T6, erro de compilação, timeout ou `55P03`.
5. Vier `C6EOK` com `trap_intact` diferente de true ou mais de 120 s.
6. O PRE posterior reprovar, ou alguma `*_md5` divergir. `me6_sem_especie = false` nesse ponto indica persistência e deve ser tratado como **incidente**.

### 16.7 Próximo passo

**GO** para repetir o ensaio controlado pela §16.6, quando autorizado.

**HOLD** para:
- a aplicação da 2278 (ainda depende de m1);
- qualquer gravação persistente;
- outros Sets;
- a automação do importador;
- commit e push.

## 17. Rodada 05 — ensaio homologado e preparação da aplicação

### 17.1 Ensaio 5908 homologado (evidência LIVE)

| Execução | Manifesto | Resultado |
|---|---|---|
| `run-20261209T001324Z` | `ME6_TRIAL_MANIFEST.txt` `3335434e…cf4bc` (RUN `ce9dab82…08b3f8`) | PRE PASS. Passo 2 com o STOP previsto: SQLSTATE **`C6EOK`**, `MS_C6E APROVADO`, **28/28**, `failed: []`, `trap_intact: true`, 24.576 ms, PostgreSQL 17.6 (`170006`). |
| `run-20261209T001434Z` | `ME6_TRIAL_AFTER_MANIFEST.txt` `11caae2f…ca05` | PASS: `me6_sem_especie = true`, `nomes_conferem` e `equivalencias_exatas` true, **as 10 chaves `*_md5` idênticas** às do PRE do ensaio. **Rollback comprovado**: nada persistiu. |

O ensaio homologado não será repetido sem alteração material (§17.2).

### 17.2 Ajuste obrigatório: limite de espera por trava (menor m1 da §12.3)

Diff na 2278, gerado por `build_me6.py`. É o mesmo texto embutido no RUN:

```diff
   Reaplicação: idempotente (linhas iguais contam como inalteradas; nada é gravado).
+  Espera por trava: a função fixa lock_timeout = 2s (o mesmo valor do ensaio 5908
+  homologado); trava não obtida → SQLSTATE 55P03, a transação inteira aborta, nada
+  é gravado. Não reexecutar sem nova autorização (ver README §17).
 ...
 create function pg_temp.m2278_resolve()
 returns jsonb
 language plpgsql
 set search_path = ''
+set lock_timeout = '2s'
 as $f$
```

Por que como atributo da função, e com 2s:

- **Escopo:** o limite vale para toda espera de trava dentro da função e se restaura na saída. Isso inclui:
  - `LOCK TABLE … share row exclusive`;
  - as leituras do catálogo;
  - as esperas de linha do writer 6114, que herda o valor e não captura o erro;
  - os gatilhos.
- **Canal:** independe do modo de transação, porque não depende de `SET LOCAL`.
- **Valor:** 2s é o mesmo do T3 do ensaio homologado. A aplicação reproduz as condições ensaiadas e a 2278 dura bem menos que o ensaio (24,6 s, a maior parte em sondagens de leitura). A §12.3 sugeria 5s; 2s foi preferido pela equivalência com o ensaio.
- **Falha controlada:** se a trava não vier em 2s, sai `55P03 lock_not_available`. A transação implícita inteira aborta e **nada é gravado**. O executor registra o STOP no passo 2 e não roda o POST.

**Impacto na homologação: nenhum ensaio novo é necessário.**

- O static check (`homologation_checks`) prova: tirando do RUN atual (`f1454356…d768`) as 4 linhas do ajuste, o resultado tem sha256 **exatamente** `ce9dab82…08b3f8`, o RUN homologado. O mesmo vale para a 2278: o resultado bate com a ensaiada, `687275cc…84c7`.
- No ensaio, o comportamento efetivo é idêntico, porque o T3 já fixava 2s.
- Ressalva formal: a 2278 **com o atributo** nunca foi executada. A equivalência está provada por hash e por inspeção, não por execução. Um erro de sintaxe é improvável (a mesma forma `set … = '…'` já está na linha anterior) e, se ocorrer, aborta a aplicação inteira sem gravar.
- O `ME6_TRIAL_MANIFEST.txt` foi regenerado (`026e0cf6…aefb9`) e **não deve ser reexecutado**.

Riscos residuais aceitos:

- O `public.is_admin()` no `DO`, fora da função, lê `admin_user` sem limite de espera. Só conflita com DDL `ACCESS EXCLUSIVE` concorrente.
- A 2278 avulsa não fixa `statement_timeout`: herda o do papel ou do canal.

### 17.3 Procedimento oficial de aplicação (preparado; NÃO autorizado nesta rodada)

Manifesto `ME6_APPLY_MANIFEST.txt`, sha256 **`cd706251119e1a77255abf8f24baf477a65f6946fe276716186637414d2f8303`**:

| Passo | Arquivo | Modo | sha256 |
|---|---|---|---|
| 1 | `ME6_PRE_readonly.sql` | gate | `b7aa72f47974761d7008010a301b3bb6d015af4e6ac4d2cc77384d57236f4158` |
| 2 | `2278_resolve_primary_species_me6.sql` | write | `b54a765a27da97ca9382626841f1fa8df4637ec2033e72ad1dd4cad1aa3c8d81` |
| 3 | `ME6_POST_readonly.sql` | gate | `7a10c4f7c94e6b03186ecae927ca57363ff556ec3ec86e5231ffaed3f0de0c5d` |

```powershell
powershell -ExecutionPolicy Bypass -File scripts\v1-13\Invoke-ReviewedSql.ps1 -Repo . `
  -Manifesto database\proposals\2026-12-08-me6-primary-species\ME6_APPLY_MANIFEST.txt -Projeto qjfutqujxrbzgrtkpgkg `
  -ShaManifestoEsperado cd706251119e1a77255abf8f24baf477a65f6946fe276716186637414d2f8303
```

Garantias da sequência, com a evidência de cada uma:

| Garantia | Evidência |
|---|---|
| Resolve só as 114 Pokémon da ME6 | G1/G3 na 2278; `aplicada_114`, `cobertura_total` e `plano_confere` (md5) no POST; A.1–A.4 no ensaio. |
| Não altera espécies de outros Sets | `cps_fora_me6_md5` igual entre PRE e POST (o executor compara); B.1 no ensaio. |
| Não toca exemplares, coleções, armazenamento, alocações, bolsos nem vínculos (capturas) | `exemplares_md5`, `colecoes_md5`, `locais_md5`, `alocacoes_md5`, `bolsos_md5` e `vinculos_pokedex_md5` iguais entre PRE e POST; B.2–B.5 e R.6 no ensaio; static check (a 2278 não referencia essas tabelas). |
| Sem espécie para Treinador ou Energia | G5 na 2278; `sem_especie_fora_de_pokemon` no POST; A.3 e C.4 no ensaio; gatilho 6113. |
| Auditoria e origem editorial | O writer 6114 grava `EDITORIAL_RECONCILIATION` e `catalog_admin_action_log`. A evidência por carta inclui fonte, id externo, dex, nome da fonte, sha do mapeamento e operação 2278; em 023/119, também `catalog_name` e o sha das equivalências. Conferido por `evidencia_completa` e `auditoria_114` no POST e por A.5–A.7 no ensaio. |
| Para em divergência de nome, espécie ou cobertura | Gates do PRE. Na 2278: G1, G2/G2b, G3, G4 e G5. C.2, C.7 e C.5 no ensaio. |
| Funções 5204/5208 intactas | `funcoes_md5` igual entre PRE e POST; B.7 no ensaio. |
| Rollback restrito | `ME6_ROLLBACK_MANIFEST.txt` (`fcf4ea0e…0eaf0e`): ROLLBACK_PRE → ROLLBACK_2278 → PRE (§8). |
| Não há segunda aplicação | Veja os itens logo abaixo da tabela. |

Como a sequência impede uma segunda aplicação:

- Uma nova execução do manifesto para no PRE, porque `me6_sem_especie = false` depois de aplicada.
- A 2278 é idempotente: com as 114 já gravadas, grava 0.
- O executor mantém trava por manifesto.
- **Regra operacional:** nunca reexecutar após um resultado ambíguo (§17.4).

### 17.4 Critérios de STOP da aplicação (sem reexecutar nem ajustar critérios)

1. **Hash.** O executor recusa o sha do manifesto ou de algum arquivo.
2. **PRE reprovado** (passo 1). Qualquer booleano false, com atenção especial a:
   - `me6_sem_especie = false`: **já aplicada ou estado alterado, não prosseguir**;
   - `nomes_conferem` ou `equivalencias_exatas`: o catálogo mudou;
   - `plano_*`, `me6_pokemon_114`, `admin_presente`, `writer_presente`;
   - `executor` ≠ postgres.
3. **Erro no passo 2.** Qualquer erro (`G0`–`G5`, `G2_EQUIVALENCIA_NAO_APLICADA`, `M2278_*`, `NOT_ADMIN`, `55P03`, compilação ou rede). A transação é única, então o esperado é que nada tenha sido gravado. **Não reexecutar.** Conferir o estado só com leitura: `ME6_TRIAL_AFTER_MANIFEST.txt` (PRE sozinho, `11caae2f…ca05`):
   - PASS com `me6_sem_especie = true`: nada aplicado. Registrar o erro e decidir em nova rodada.
   - PRE reprovado por `me6_sem_especie = false`: rodar `ME6_POST_ONLY_MANIFEST.txt` (`5f2510bd5fe9c6a87e04eb987c3ffc262ff99d39090c0ced72bb513cde1929c1`). PASS indica aplicação completa, com o resultado do cliente perdido. Qualquer outro resultado é **incidente**.
4. **POST reprovado** (passo 3), em qualquer booleano ou chave `*_md5` diferente do PRE. É **incidente**:
   - não reexecutar;
   - não rodar o rollback sem decisão;
   - preservar o registro do executor;
   - analisar.
5. **Resultado ambíguo** (o executor sem desfecho claro): tratar como o item 3. Só leitura, nunca uma segunda aplicação.

Com PASS nos três passos:

- copiar a 2278 para `database/migrations/2278_resolve_primary_species_me6.sql`, com status CONFIRMADO EXECUTADO e o id da execução;
- fazer a homologação visual (§10);
- atualizar `docs/log.md` e o ROADMAP. A automação do importador (§9 e §13) continua planejada.

### 17.5 Verificações desta rodada

| Verificação | Resultado |
|---|---|
| Static check | **PASS, 45/45 mutações.** Novas mutações: limite removido, limite trocado para `'0'`, RUN ou 2278 com mudança além do ajuste. |
| Prova de equivalência com o ensaio homologado | Por hash, no static check: RUN → `ce9dab82…`, 2278 → `687275cc…`. |
| Revisão diferencial independente do ajuste | 0 bloqueantes, 0 médios. Os menores trataram da referência à §17 (criada aqui), da documentação (atualizada aqui) e das travas residuais (aceitas, §17.2). |
| Manifestos | `ME6_APPLY_MANIFEST.txt`, `ME6_POST_ONLY_MANIFEST.txt`, `ME6_ROLLBACK_MANIFEST.txt` e `ME6_TRIAL_AFTER_MANIFEST.txt` conferem com os arquivos. |
| Sequência | PRE (gate) → 2278 (write) → POST (gate). Toda escrita tem gate antes. As 10 chaves `*_md5` são iguais em PRE, POST e ROLLBACK_PRE. |

Inalterados desde o ensaio: PRE, POST, ROLLBACK_PRE, ROLLBACK_2278, o harness 5908, o mapeamento e as equivalências.

### 17.6 Parecer

- **Pronto para a decisão final de aplicação.** GO técnico para executar o `ME6_APPLY_MANIFEST.txt` **quando o proprietário autorizar expressamente**.
- **HOLD** até essa autorização para:
  - a escrita persistente;
  - os outros 12 Sets;
  - a automação do importador;
  - commit e push.

## 18. Rodadas 06–09 — aplicação, homologação e consolidação canônica

### 18.1 Aplicação persistente no LIVE

Execução `run-20261209T003140Z` (2026-12-09, 00:31:40–00:31:53 UTC):
- projeto `qjfutqujxrbzgrtkpgkg`, papel `postgres`, CLI `supabase@3.2.0`;
- manifesto `ME6_APPLY_MANIFEST.txt`, sha256 `cd706251119e1a77255abf8f24baf477a65f6946fe276716186637414d2f8303`.

| Passo | Arquivo (sha256) | Resultado |
|---|---|---|
| 1 PRE | `ME6_PRE_readonly.sql` (`b7aa72f4…4158`) | exit 0, `gate_ok`. Todos os critérios true, `nomes_divergentes = []`, `me6_sem_especie = true`. |
| 2 WRITE | `2278_resolve_primary_species_me6.sql` (`b54a765a…8d81`) | exit 0, sem erro. O stdout é `[]` (bloco `DO`); o aviso `APPLY_OK` não aparece no canal. |
| 3 POST | `ME6_POST_readonly.sql` (`7a10c4f7…0c5d`) | exit 0, `gate_ok`. Todos os booleanos true, com `cobertura_me6 = 114`. |

- Resultado do executor: `PASS (todos os passos concluídos e gates aprovados)`.
- A trava `lock-cd706251119e1a77` foi criada; o manifesto não pode ser reexecutado.
- Antes da aplicação houve uma revisão independente final (rodada 06, sem bloqueantes) e a preparação da aplicação (rodada 07).
- Na rodada 07 foi registrado um ajuste no protocolo de resultado ambíguo: o manifesto PRE-only (`11caae2f…`) já estava travado, e o diagnóstico passaria a ser só pelo `ME6_POST_ONLY_MANIFEST.txt`. O ajuste não precisou ser usado.

### 18.2 Evidências, por natureza

**Validado automaticamente**, pelo registro do executor e pelos gates do PRE e do POST:
- 114 linhas da operação 2278;
- cobertura ME6 de 114/114 (antes 0/114);
- md5 número:dex igual ao plano `14f6450e…`;
- casos nomeados: 057 → #31, 063 → #491, 023 e 034 → #479, 084/138/141 → #384, 055 → #29;
- as 26 especiais de 104 a 141 conforme o plano;
- nenhuma Treinador ou Energia com espécie;
- `evidencia_completa`: `EDITORIAL_RECONCILIATION`, administrador, fonte, id externo, dex, sha do mapeamento, `source_name` e operação;
- `auditoria_114`: 114 cartas no `catalog_admin_action_log`;
- as **10 chaves `*_md5` idênticas** entre PRE e POST, comparadas pelo executor: catálogo ME6, espécies dos outros Sets, exemplares, alocações, vínculos da Pokédex, bolsos, coleções, locais, funções (5204/5208/6114–6116/6119) e gatilhos.

**Validado por inspeção ou inferência fundamentada:**
- As 114 linhas foram gravadas nesta execução: o PRE mostrava 0 e o ensaio foi desfeito.
- Os 114 registros de auditoria são desta aplicação.
- Não houve captura automática: o gatilho 6119 só dispara na alocação, e `vinculos_pokedex_md5` ficou inalterado.

**Homologação manual (proprietário, 2026-12-09):**
- Nidoqueen #0031: a cópia livre ficou elegível e a cópia alocada em outra coleção ficou excluída.
- Darkrai #0491: mesmo comportamento.
- Nenhuma captura automática; progresso e conquistas preservados.
- A seção "Pronto no acervo" passou a mostrar 14 espécies elegíveis após a recuperação.

**Não verificado diretamente após a aplicação:** as chaves complementares `catalog_name` e `name_equivalence_sha256` na evidência de 023/119. A espécie e a `source_name` dessas duas estão comprovadas pelo POST. As chaves extras têm respaldo do ensaio (A.7) e do código homologado; uma confirmação direta exigiria uma leitura nova autorizada.

### 18.3 Cópia canônica

`database/migrations/2278_resolve_primary_species_me6.sql`:
- cópia **byte a byte** da executada, com sha256 `b54a765a27da97ca9382626841f1fa8df4637ec2033e72ad1dd4cad1aa3c8d81` idêntico na origem e no destino;
- cabeçalho e comentários preservados exatamente como executados. O cabeçalho ainda diz "CANDIDATA — NÃO EXECUTADA", porque é o texto aplicado; o estado real (CONFIRMADO EXECUTADO, `run-20261209T003140Z`) fica registrado aqui, em `docs/log.md` e no ROADMAP.

Os manifestos, os artefatos do pacote e os registros `run-*` foram preservados sem alteração.

### 18.4 Pendências preservadas (não iniciadas)

- **Automação obrigatória da resolução de espécies nas novas importações:** a próxima correção estrutural (§9 e §13).
- **150 associações ausentes em outros 12 Sets** (§12.2). MEP (21) e ME5.5 (3) em destaque; causas não presumidas.
- **Equivalências 023/119:** as chaves complementares não foram verificadas diretamente (§18.2).
- **CI-04a e V1-07:** sem alterações.

### 18.5 Próximo passo

**Rodada C** (commit e push), só com autorização. Arquivos a publicar:
- o pacote `database/proposals/2026-12-08-me6-primary-species/`;
- `database/migrations/2278_resolve_primary_species_me6.sql`;
- `docs/log.md`, `docs/ROADMAP.md` e `docs/INDEX.md`.
