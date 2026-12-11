# CI-03a — Solicitações de Conexão e Central de Notificações mínima (5424) — Rodada A

**Estado (2026-12-11, `CI-03a-LIVE-CLOSEOUT-01`): 5424 v1.1 IMPLANTADA E HOMOLOGADA NO LIVE; CI-03a ENCERRADA.** Cópia canônica em `database/schema/5424_create_connection_requests.sql`, sha256 `f4d40ce8…b5fa`, idêntica. Registro na §9.

*Estado anterior (AUDIT-FIX-01):* implementação local corrigida para nova auditoria.

- A 5424, o harness 5911 e os gates não foram executados.
- Não há prova dinâmica.
- A CI-03a **não** está homologada.

Pacote preparado para a auditoria independente e para uma implantação futura, que depende de autorização própria.

## 1. Decisões aplicadas

Todas aprovadas pelo proprietário em `CI-03a-CONTRACT-01`.

### CI03A-D01 — limites (D-10)

| Regra | Implementação na 5424 |
|---|---|
| Envios | 10 por 24 h móveis |
| Primeiros 7 dias de participação ativa | 5 por 24 h, contados de `network_participation.activated_at` (5409) |
| Pendentes simultâneas | 20, contando as que "aguardam resposta" (inclui as recusadas, que o solicitante não distingue) |
| Mesmo par | uma pendente por par (índice único parcial e checagem sob trava do par) |
| Idempotência | chave do envio (`request_key`), única por solicitante |

**Sobre o marco `activated_at`:** a pausa e a edição de perfil não o reiniciam. Sair e voltar refaz a adesão completa, e então a 5409 grava um novo `activated_at`, ou seja, o período inicial vale de novo. Essa regra é mais restritiva, não mais permissiva.

### CI03A-D02 — recusa silenciosa

- **Para o solicitante:** a solicitação aparece como `AWAITING` até `expires_at` e como `NO_RESPONSE` depois, igual à falta de resposta.
- **O que nunca chega ao solicitante:** `responded_at`.
- **Mesma resposta em tudo:** depois de uma recusa, o solicitante recebe exatamente o mesmo que antes:
  - o item da lista;
  - o reenvio dá `ALREADY_PENDING`;
  - a recusa continua contando nas pendentes.
- **Espera:** novo envio ao mesmo destinatário só em `expires_at + 30 dias`, ou seja, criação + 44 dias.

### CI03A-D03 — expiração

- O prazo `expires_at = created_at + 14 dias` é gravado e fixado por uma restrição da tabela.
- A validade é calculada pelo prazo e pelo estado. Aceitar, recusar e cancelar conferem isso na própria transação, sob trava do par e da linha.
- Uma solicitação vencida nunca gera conexão e não entra na contagem de pendentes.
- Não há agendamento. A gravação de `EXPIRED` é oportunista e não muda o significado de nada.
- A pausa não congela o prazo.

### CI03A-D04 — descoberta fechada e histórico privado

| Situação | Envio e aceite | Recusar, cancelar, listas, conexões e Central |
|---|---|---|
| Fechamento normal da descoberta | `DISCOVERY_CLOSED` | funcionam (histórico privado) |
| Suspensão administrativa (`network_connection_suspended()`, hoje `false` e alterável só por migration) | `SUSPENDED` | `SUSPENDED` (inclusive leitura) |

**Limitação registrada:** com a descoberta fechada, uma pendente não pode ser aceita, e o prazo continua correndo.

### CI03A-D05 — Central mínima

- **Eventos:** só N1 (nova solicitação recebida, para o destinatário) e N2 (solicitação aceita, para o solicitante). Nada é notificado em recusa, expiração ou cancelamento.
- **Armazenamento:** a notificação não guarda texto; a exibição é composta na leitura, com as permissões daquele momento.
- **Leitura × solicitação:** o estado de leitura da notificação é independente do estado da solicitação.
- **Contador:** só não lidas acionáveis (N1 com a solicitação pendente; N2 com a conexão ativa).
- **Sino:** um único sino. A seção "Rede" aparece só para participantes, e os convites de coleção continuam como estão.

### Regras derivadas

São escolhas conservadoras, para não criar diferença inferível; estão marcadas para a auditoria:

1. **Cancelamento:** cancelar segue a mesma espera (prazo + 30 dias). Se cancelar liberasse o reenvio, o solicitante poderia descobrir uma recusa cancelando e reenviando.
2. **Par aberto no sentido inverso:** com uma solicitação aberta no sentido inverso, o envio responde de duas formas:
   - `REVERSE_PENDING`, se a outra está visível e pendente (então "responda em Recebidas");
   - `PAIR_UNAVAILABLE` genérico, até o fim visível, se o próprio destinatário já a recusou.
3. **Área antes do aceite** (revista na §7): `WITHIN_REACH` mais a **faixa de proximidade** (§5.2) quando D-26 a permite. Nunca município, região, UF, bairro ou distância.
4. **Pausa do solicitante:** a pendente fica oculta e congelada para o destinatário (D-14). Ao retomar, ela volta, com o mesmo prazo.
5. **Desejo removido:** a solicitação passa a "Cancelada" para o solicitante e some para o destinatário. A FK é `on delete set null`; não há gatilho em tabela existente.
6. **`WISHLIST_MATCHING` revogada:** não cancela a solicitação já enviada (envio é ato próprio, §21.2). O aceite não exige a autorização do solicitante.
7. **Alcance no aceite:** não é reexigido no aceite, só no envio. Elegibilidade, bloqueio e disponibilidade, sim.
8. **Retenção** (revista na §7): histórico encerrado visível por 30 dias; exclusão física diária por pg_cron aos 90 dias.

## 2. Contrato SQL (5424)

**Objetos:**

- **Tabelas privadas** (RLS ligada, nenhuma política, nenhum privilégio para `anon`/`authenticated`):
  - `network_connection_request`;
  - `network_connection`;
  - `network_notification`.
- **Internas**, sem EXECUTE para `anon` e `authenticated`, nenhuma `SECURITY DEFINER`:
  - `network_connection_suspended()`;
  - `network_request_left(uuid, timestamptz)`;
  - `network_request_match(uuid, uuid, uuid)`: os **mesmos** predicados de `network_trade_cards_core` (5423), restritos a um ref. O static check compara o texto;
  - `network_request_status(request, uuid)`: o que cada lado vê;
  - `network_request_card(uuid, uuid, text)`;
  - `network_request_send_core(uuid, uuid, uuid, uuid)`;
  - `network_request_accept_core(uuid, uuid)`.
- **Públicas** (`SECURITY DEFINER`, `search_path` vazio, só `authenticated`):

| Função | Respostas |
|---|---|
| `send_my_connection_request(p_entry_id, p_ref, p_request_key)` | `SENT`+`request_id` · `ALREADY_PENDING` · `REVERSE_PENDING`+`request_id` · `ALREADY_CONNECTED` · `COOLDOWN`+`retry_at` · `DAILY_LIMIT` · `PENDING_LIMIT` · `UNAVAILABLE` · `PAIR_UNAVAILABLE` · `DISCOVERY_CLOSED` · `SUSPENDED` |
| `accept_my_connection_request(p_request_id)` | `ACCEPTED`+`connection_id` (idempotente) · `NOT_PENDING` · `NOT_FOUND` · `NOT_ELIGIBLE` · `UNAVAILABLE` · `DISCOVERY_CLOSED` · `SUSPENDED` |
| `refuse_my_connection_request(p_request_id)` | `REFUSED` (idempotente) · `NOT_PENDING` · `NOT_FOUND` · `SUSPENDED` |
| `cancel_my_connection_request(p_request_id)` | `CANCELLED` (idempotente) · `NOT_PENDING` · `NOT_FOUND` · `SUSPENDED` |
| `list_my_connection_requests(p_box, p_limit, p_offset)` | `RECEIVED`/`SENT`. Por item, 11 chaves: `request_id`, `status`, `created_at`, `expires_at`, `counterpart_nickname`, `area`, `card` (11 campos de catálogo + idioma + condição), `connection_id`, `can_accept`, `can_refuse`, `can_cancel` |
| `list_my_connections(p_limit, p_offset)` | conexões ativas: apelido do outro, data e carta em comum |
| `list_my_network_notifications(p_limit)` | `unread` + itens N1/N2 compostos na leitura |
| `mark_my_network_notifications_read(p_ids)` | só o estado de leitura |

**Faixa de proximidade (Recebidas pendentes):** a chave `proximity_band` sai só quando o município do solicitante tem k ≥ 5 elegíveis. Do contrário, `null`.

**O que nunca sai:** ids de usuário, e-mail, usuário, nome, bairro, CEP, município, faixa, `responded_at`, entrada da Lista de desejos e ref.

**Revalidação:**

- **No envio**, por `network_request_match` (portas e predicados da 5423):
  - interessado `ACTIVE`, adulto e com `WISHLIST_MATCHING`;
  - correspondência da própria entrada há menos de 24 h;
  - dono elegível, não ocultado, sem bloqueio e no alcance;
  - exemplar `AVAILABLE` no idioma e nas condições da busca.
- **No aceite:**
  - pendência efetiva (prazo, estado, saída e pausa do solicitante, bloqueio);
  - destinatário `ACTIVE` ou `PAUSED` e adulto;
  - solicitante `ACTIVE` e adulto;
  - um exemplar `AVAILABLE` do destinatário com a carta em comum **apresentada**: mesma variante, mesmo idioma (`copy_language_id`) e mesma condição (`copy_condition`) registrados no envio. Qualquer exemplar equivalente serve. Sem ele, a solicitação termina como `UNAVAILABLE` (§8).

**Concorrência:**

- **Travas consultivas:** uma por solicitante (`ci03a-send:`) e uma por par (`ci03a-pair:`), tomadas sempre nessa ordem, a do par antes da trava de linha.
- **Índices únicos:** chave por solicitante, pendente por par (não ordenado) e conexão ativa por par.

## 3. Harness 5911 (preparado, não executado)

**Moldura:** a mesma do 5905/5909/5910, com a cópia fixada em `vendor/`:

- trava de COMMIT;
- precheck: 5422/5423/5424 presentes, descoberta fechada, `WISHLIST_MATCHING` não publicado e tabelas da 5424 vazias;
- sentinela exclusiva **`C3ROK`/`C3RNO`**, que sempre aborta.

**Dados de ensaio:** 39 usuários, catálogo e correspondências efêmeros, criados num subbloco que termina sempre no abortamento intencional `MS911`. O resíduo é conferido em 99.1, com 20 contagens.

**Como as públicas são exercitadas:**

- Envio e aceite devolvem `DISCOVERY_CLOSED` com a Rede fechada (D1.1). Os cenários usam então os núcleos, na mesma composição das públicas: 0.1 confere o md5 dos 15 corpos, e o static check compara as chamadas.
- Recusar, cancelar, listas, conexões e Central são chamados **pelas públicas, como `authenticated`**.

### Matriz requisito → verificação (41)

| Requisito | Verificações |
|---|---|
| D-10 limites | L1.1 (5 nos 7 dias), L1.2 (10/24 h), L1.3 (20 pendentes), S1.2 (1 por par) |
| Idempotência | S1.2 (chave), A1.1 (aceite), R1.1 (recusa), X1.1 (cancelamento) |
| Concorrência (garantias no banco) | S1.3 (índices de chave e de pendente por par; travas), A1.2 (conexão ativa única) |
| Recusa silenciosa, não inferível | R1.1 (item do solicitante **idêntico** antes e depois), R1.2, E1.1 (recusa ≡ sem resposta depois do prazo) |
| Expiração em 14 dias | E1.1, E1.2 |
| Reenvio no 44º dia | C1.1 (recusa: 15º e 43º dias COOLDOWN, 45º enviada), C1.2 (expiração), X1.1 (cancelamento) |
| Revalidação no envio | S2.1 (ref alheio, inexistente, entrada alheia), S2.2 (correspondência de 25 h, ocultado), S2.3 (sem `WISHLIST_MATCHING`, dono pausado), S1.4 (inverso) |
| Revalidação no aceite e pausa | V1.1 (disponibilidade), P1.1 (solicitante pausado: oculta e congelada), P1.2 (destinatário pausado responde) |
| Autorização revogada e desejo removido | W1.1, W1.2 |
| Isolamento | I1.1, I1.2, I1.3, 0.2 |
| Histórico com a descoberta fechada | D1.1, D1.2 |
| Eventos N1/N2; nada em recusa, expiração e cancelamento | N1.1, N1.2, N2.1, N2.2 |
| Dados antes do aceite | P2.1 (chaves exatas; área só `WITHIN_REACH`), P2.2 (nenhum id, e-mail, usuário, bairro, CEP, `responded_at`, entrada ou ref) |
| Aceite e conexão | A1.1, A1.2, A1.3 |
| Regressão CI-04a | G1.1 (18 corpos da 5422/5423), A1.2 (5422/5423 intocadas por envio e aceite) |
| Estrutura, fixture e resíduo | 0.1, F.1, S1.1, 99.1 |

### Sentinelas e critério

**PASS** exige tudo ao mesmo tempo:

- SQLSTATE **`C3ROK`**;
- mensagem `MS_C3R APROVADO` com 41/41, gate `PASS`, trava intacta e duração ≤ 60 s;
- POST antes e conferência posterior com todos os booleanos verdadeiros e as chaves `*_md5` iguais.

**FAIL:** `C3RNO`, qualquer outro SQLSTATE (inclusive erro de sintaxe ou recusa do precheck) ou divergência de gate. Um erro do executor nunca conta como aprovação.

## 4. Sequência proposta (cada passo com autorização expressa)

1. `CI03A_MANIFEST.txt`: PRE → 5424 → POST.
2. `CI03A_HARNESS_MANIFEST.txt`: POST → `5911_RUN…`. O STOP no passo 2 é previsto; PASS só com `C3ROK`.
3. `CI03A_HARNESS_AFTER_MANIFEST.txt`: POST, que deve sair igual ao do passo 2.
4. Com PASS: cópia canônica em `database/schema/`, documentação e commit.
5. Com FAIL: STOP. O rollback (`CI03A_ROLLBACK_MANIFEST.txt`) só com autorização.

## 5. Verificações locais

| Verificação | Resultado |
|---|---|
| `python -B build_ci03a.py` | determinístico; recusa md5 do harness divergentes da 5424 ou das cópias canônicas da 5422/5423 |
| `python -B static_check_ci03a.py` | **PASS**: modelo da recusa silenciosa e do 44º dia PASS; harness 5911 PASS (41 verificações, 16 grupos); **56/56 mutações** detectadas |
| PRE e POST | passam na regra de gate do executor v1.4 |
| Parser PostgreSQL | **indisponível** (sem `pglast`/`libpg_query`, sem PyPI; banco local vedado). A sintaxe da 5424 e do 5911 **não** foi validada. Um erro aparecerá na execução como FAIL, sem persistência (migration transacional; harness abortado). |
| Dinâmica | **nenhuma execução** |

## 6. Pendências antes da implantação

1. Auditoria independente deste pacote e da interface.
2. Autorização do proprietário para os passos 1 a 3 da §4.
3. Concorrência real entre sessões e desempenho representativo: não ensaiados. O 5911 prova só as garantias estruturais (índices e travas).
4. Confirmação das regras derivadas da §1, em especial a espera após cancelamento e a área mínima antes do aceite.
5. A CI-03a não abre nada a ninguém: a descoberta continua fechada até a regra do piloto (CI-03b e CI-03c homologadas, documentos, convite).

## 7. Ajustes `CI-03a-AUDIT-PREP-01` (2026-12-11)

As decisões foram mantidas pelo proprietário: cancelamento sem reenvio antecipado, proteção do sentido inverso, alcance só no envio, cancelamento por desejo removido, D-10, D-04 e Central N1/N2. Só os itens abaixo mudaram.

### 7.1 Faixa de proximidade antes do aceite (§5.2, D-26)

**Item novo:** a chave `proximity_band` nas Recebidas pendentes. É preenchida só quando o município do **solicitante** tem k ≥ 5 participantes elegíveis; do contrário, `null`. É a mesma condição em que o núcleo da 5422 exibe a faixa (nível município).

**Fontes canônicas reutilizadas, sem duplicar a escada da 5422:**
- `network_eligible_participants()` (5422), lida uma vez por chamada;
- `network_distance_classify` e `network_distance_band` (5410), com a mesma chamada do núcleo;
- `collector_location` (5408).

**Não muda:** município, região, UF, bairro e distância continuam fora. Enviadas, Conexões e a Central não têm faixa.

**Interface:** a faixa substitui "Dentro do seu alcance" quando existe.

**Por que não a escada inteira:** região e UF exigiriam reproduzir o restante da escada da 5422. Sem esses níveis, o destinatário vê no máximo a faixa, nunca mais do que o núcleo mostraria.

### 7.2 Retenção

**O defeito:** a exclusão física dependia de um novo envio do próprio titular. Um titular inativo podia manter linhas indefinidamente, o que contrariava o prazo declarado.

**A correção** usa o pg_cron, que o projeto já usa em 5359 e 5402. A 5424 cria a função interna `network_request_purge()` e o job `network-requests-daily-purge` (`25 3 * * *`, 03h25 UTC, `statement_timeout` de 5 min). O envio deixou de apagar linhas.

| Camada | Regra |
|---|---|
| Ocultação do histórico | nas listas e na Central, 30 dias depois do fim visível. Nenhuma linha é apagada |
| Exclusão física (diária) | solicitações não aceitas: 90 dias depois do fim visível. Aceitas: 90 dias depois do encerramento da conexão (saída materializada pela própria purga). Notificações e conexão saem em cascata. Conexões ativas ficam |
| Preservação por segurança | nenhuma neste incremento. A retenção de evidências de denúncia é da CI-03c (§21.8, "prazo a definir"); quando existir, a purga deverá respeitá-la |

**Gates e rollback:**
- PRE confere `pg_cron_presente` e `sem_agendamento`;
- POST confere `agendamento` (horário, ativo e md5 do comando);
- o rollback remove o job (`cron.unschedule`) antes das funções.

**Efeito no tempo:** a conexão encerrada é marcada na data da purga que a detecta, não na data real da saída. A exclusão pode, portanto, ocorrer até 1 dia mais tarde do que o prazo exato; esse desvio é sempre conservador.

### 7.3 Verificações dirigidas

| # | Cenário | Revisão | Prova |
|---|---|---|---|
| 1 | Reenvio no instante do 44º dia | condição `now < expires_at + 30 dias`: no instante exato, permitido | **C1.3 (nova)**: 1 s antes dá COOLDOWN; no instante, envia. Mais C1.1 e C1.2 |
| 2 | Não inferência da recusa | revisados lista, envio (mesmo par, outro cartão, sentido inverso), cancelamento, limites e Central. Não há diferença observável pelo solicitante | R1.1 (item idêntico; **contagem de pendentes inalterada, nova**), R1.2, E1.1, X1.1, S1.4 |
| 3 | Idempotência concorrente de envio e aceite | trava por solicitante (o reenvio com a mesma chave espera e lê a linha confirmada); trava por par mais FOR UPDATE no aceite, recusa e cancelamento; índices únicos como última barreira | S1.2, S1.3, A1.1, A1.2. Sem prova entre sessões reais |
| 4 | Correspondência legítima antes de solicitar | mesmos predicados da 5423 (comparação textual no static check) | S2.1–S2.3 |
| 5 | Histórico com a descoberta fechada | listas, conexões e Central não dependem da descoberta | D1.1, D1.2 |
| 6 | Aceite proibido durante o fechamento | porta na pública antes do núcleo | **D1.3 (nova)**, com uma pendente válida, nada muda |
| 7 | D-10 independente de D-27 | o envio não lê nem grava `network_opportunity_query` | **L1.4 (nova)**: com D-27 esgotado o envio passa e a consulta continua em DAILY_LIMIT. Mais A1.2 |
| 8 | Permissões efetivas | revisadas: 3 tabelas sem privilégios para anon e authenticated; 8 públicas só para authenticated; 8 internas fechadas (incluída a purga). Como em 5422/5423, `service_role` recebe privilégios padrão do Supabase | 0.1, I1.3 e POST |
| 9 | Notificações sem objeto acessível | invisíveis e fora do contador (cancelada, solicitante pausado ou que saiu, bloqueio); apagadas em cascata | X1.1, **P1.1 (agora também na Central)**, RT1.1 |

Nenhum defeito adicional foi demonstrado nos cenários 1 a 9 além da retenção (§7.2).

**Limitação de interface** (não alterada): a seção "Rede" do sino e o item de menu aparecem para o participante efetivo (ativo). Um participante pausado lê o histórico pelo endereço direto de Solicitações, mas não vê o item no menu.

### 7.4 Verificações desta rodada

| Verificação | Resultado |
|---|---|
| Harness 5911 v1.1 | 46 verificações |
| `static_check_ci03a.py` | PASS: modelo PASS; harness PASS (46 verificações, 19 grupos); **66/66 mutações** detectadas |
| `npm run typecheck` | PASS |
| Testes | 27 (CI-04a) + 11 (CI-03a), PASS |
| ESLint (app/conexao-inteligente, lib/conexao, components/conexao, components/app-shell) | PASS |
| Parser PostgreSQL | indisponível. Nada foi executado |

## 8. Correção `CI-03a-AUDIT-FIX-01` (2026-12-11)

**Defeito (auditoria independente):** a revalidação de disponibilidade em `network_request_accept_core` conferia só a variante e o idioma do **desejo** (`wish_language_id`, que pode ser nulo). Ela não conferia a condição nem o idioma da carta **apresentada**. Com isso, uma solicitação podia ser aceita mesmo quando a carta oferecida já não estava disponível.

**Correção mínima:** o aceite exige um exemplar `AVAILABLE` (5419) que atenda a tudo isto:
- titular `r.recipient_id`;
- `card_variant_id = r.card_variant_id`;
- `language_id = r.copy_language_id`;
- `condition_code = r.copy_condition`.

Não exige o mesmo `physical_card`. Sem exemplar compatível, a resposta continua sendo `UNAVAILABLE`, sem conexão e sem N2. As demais regras (desejo, alcance, elegibilidade, bloqueio, autorização) não mudam.

**Outras transições:** só o aceite revalidava o exemplar físico por conta própria.
- O envio usa `network_request_match`, com os predicados da 5423: idioma do desejo e condições da busca, e a carta em comum gravada vem do mesmo exemplar elegível.
- Recusa, cancelamento, listas e Central não revalidam exemplar.

Nenhuma outra transição foi alterada.

**Regressão no harness 5911 v1.2:** são 50 verificações (as 46 anteriores preservadas, mais 4).

| Verificação | Cenário | Resultado esperado |
|---|---|---|
| V2.1 | NM apresentada, sobra só LP no mesmo idioma | `UNAVAILABLE` |
| V2.2 | pt-BR NM apresentada, sobram en NM e pt-BR LP | `UNAVAILABLE` (o desejo sem idioma não amplia a carta apresentada) |
| V2.3 | outro exemplar equivalente (pt-BR NM, outro `physical_card`) | `ACCEPTED`, com conexão e N2 |
| V2.4 | as indisponíveis | nenhuma conexão e nenhuma N2 |

V2.1 e V2.2 falhariam com a versão anterior, que aceitava as duas.

**Static check:** **69/69 mutações** detectadas, incluídas três novas:
- aceite sem a condição;
- aceite pelo idioma do desejo;
- V2.2 removida.

## 9. Homologação no LIVE e encerramento (`CI-03a-LIVE-CLOSEOUT-01`, 2026-12-11)

A execução foi feita por Fabrício, pelo executor STD-005, depois da auditoria independente (`CI-03a-AUDIT-FIX-01`) e da autorização do proprietário. Os registros de execução ficam fora do repositório (`mmkyu-runs`).

| Etapa | Manifesto | Run | Resultado |
|---|---|---|---|
| Implantação | `CI03A_MANIFEST.txt` | `run-20261211T185903Z` | PRE PASS → 5424 v1.1 exit 0 → POST PASS |
| Harness 5911 v1.2 | `CI03A_HARNESS_MANIFEST.txt` | `run-20261211T190215Z` | SQLSTATE `C3ROK`, `MS_C3R APROVADO`, 50/50, 0 falhas, `trap_intact = true`, 1.347 ms. Aborto intencional; o STOP no passo 2 foi o previsto pela sentinela |
| Conferência posterior | `CI03A_HARNESS_AFTER_MANIFEST.txt` | `run-20261211T190545Z` | POST PASS |

**Indicadores da conferência posterior:** todos verdadeiros:
- `aplicada`, `corpos_conferem`, `agendamento`;
- `definer_so_publicas`, `internas_fechadas`, `publicas_so_authenticated`;
- `search_path_vazio`, `sem_sobrecarga`;
- `tabelas_privadas` e `tabelas_vazias`, ou seja, nenhum resíduo do harness;
- `descoberta_fechada` e `wishlist_matching_nao_publicado`.

**Invariantes da base preexistente** (5409, 5422 e 5423 intactas):
- `funcoes_base_md5` = `1e907a7c30485284b543fbb7afd849f2`;
- `acl_base_md5` = `72b73b0d1e264a2be9869886c5d44389`;
- `tabelas_base_md5` = `d41d8cd98f00b204e9800998ecf8427e` (vazias).

**Consolidação:** a cópia canônica `database/schema/5424_create_connection_requests.sql` tem sha256 `f4d40ce80a74224df2c864060881ba20cabdcd63188d0c558e45d4ff2a2bb5fa`, idêntico ao homologado. O pacote foi preservado sem alteração.

**Não homologado:**
- descoberta aberta;
- concorrência real entre sessões;
- desempenho em escala.

**Pendência visual, não bloqueadora:** o participante pausado acessa Solicitações pelo endereço direto, mas o item de menu e a seção Rede do sino não aparecem durante a pausa.

