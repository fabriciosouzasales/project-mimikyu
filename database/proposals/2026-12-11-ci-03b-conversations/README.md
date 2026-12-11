# CI-03b — Conversas entre Colecionadores e Central N3 (5425) — Rodada A

**Estado (2026-12-11, `CI-03b-LIVE-CLOSEOUT-01`): CONCLUÍDA E HOMOLOGADA NO LIVE.** 5425 v1.1 (`50f61b8e…ede8`) aplicada; harness 5912 v1.2 29/29 `C3COK`; cópia canônica em `database/schema/`. Ver §9. *(As notas de estado abaixo descrevem a rodada A e permanecem como histórico.)*

- A 5425, o harness 5912 e os gates não foram executados; não há prova dinâmica.
- A CI-03b **não** está homologada.
- As conversas reais ficam fechadas por duas portas: a descoberta e `network_conversations_open()`. A segunda continua `false` até a publicação e o aceite dos novos Termos e da Política.

## 1. Decisões aplicadas (CI03B-D01 a D05)

### D01 — Retenção

| Situação | Regra |
|---|---|
| Conversa ativa | cada mensagem por **12 meses**, em janela móvel individual; mensagem nova não renova as antigas |
| Conversa encerrada (conexão encerrada ou apagada, saída, bloqueio) | só leitura por **30 dias** para quem permanece autorizado; exclusão física aos **90 dias** do encerramento |
| "Apagar conversa para mim" | some só para quem apagou; exclusão física quando os dois apagaram |
| Exclusão da conta (v1.1) | o histórico do outro participante é preservado e o titular é anonimizado (§7.1); a conversa fica encerrada: leitura por 30 dias para quem fica e exclusão física aos 90 dias, ou imediata quando ninguém mais participa |

- Toda exclusão física é feita pela purga diária `network_message_purge()`, agendada por pg_cron (`network-messages-daily-purge`, 03h35 UTC). Não depende de atividade de ninguém.
- **Evidências de denúncia:** pertencem à CI-03c e ficarão em tabela própria, fora desta purga. Nenhuma preservação existe neste incremento, e a exclusão da conta não destrói evidências, porque elas não morarão nestas tabelas.

### D02 — Privacidade

- As três tabelas são privadas: RLS ligada, nenhuma política, nenhum privilégio.
- Não há função administrativa, painel nem busca de conteúdo.
- Nenhum contato ou localização é exposto.
- Ids estáveis (mensagem → conversa → conexão → solicitação, e autor) preparam a denúncia da CI-03c.
- A Política declara que não há criptografia de ponta a ponta e que o acesso técnico privilegiado existe.

### D03 — Estados

O estado é calculado por `network_conversation_view` para quem lê.

| Estado | Quando | Ler | Enviar |
|---|---|---|---|
| ACTIVE | os dois ACTIVE e a conexão ativa | sim | sim |
| PAUSED | algum participante pausado; aviso neutro | sim | não |
| UNAVAILABLE | algum participante sem os requisitos vigentes (ex.: novo documento a aceitar) | sim | não |
| CLOSED | conexão encerrada ou saída | 30 dias para quem fica; quem saiu não lê | não |
| CLOSED (bloqueio) | quem bloqueou | 30 dias | não |
| CLOSED (bloqueio) | quem foi bloqueado | não; vê "encerrada", sem motivo | não |

**Portas:**
- **Descoberta fechada:** a leitura continua; o envio dá `DISCOVERY_CLOSED`.
- **Conversas não liberadas:** o envio dá `CONVERSATIONS_CLOSED`.
- **Suspensão administrativa** (`network_connection_suspended`, 5424): `SUSPENDED` em tudo.

### D04 — Parâmetros

- **Mensagem:** só texto, 1 a 1.000 caracteres, não vazia, sem caracteres de controle além de quebra de linha e tabulação.
- **Limites:** 60 por hora por conta; 20 por minuto por conversa.
- **Idempotência:** chave do autor (`client_key`).
- **Leitura:** histórico paginado por cursor; contagem de não lidas.

### D05 — N3

- Uma N3 por conversa enquanto houver mensagem do outro não lida.
- A N3 está "não lida" se houver mensagem posterior à última leitura da notificação, então uma nova mensagem a **rearma**.
- Ler a conversa encerra a N3.
- **Contadores separados:** `unread_notifications` × `unread_messages`.
- Sem conteúdo e sem duplicidade, por construção: a N3 é derivada, não gravada.
- N1/N2 (5424) seguem intactas; o sino mostra N3 na seção Rede.

## 2. Contrato SQL (5425)

**Tabelas:**
- `network_conversation`: uma por conexão, criada na primeira mensagem.
  - A FK para a conexão é `set null`, para o histórico de quem fica sobreviver à purga da 5424.
  - A chave pública é `connection_key` (o id da conexão), estável mesmo depois que a conexão é apagada.
  - `user_low`/`user_high` têm FK `set null` para `auth.users`: a exclusão da conta anonimiza o lado do titular.
- `network_conversation_member`: `last_read_at`, `note_read_at` e `hidden_before`. A FK do usuário é `cascade`: o estado do titular excluído sai.
- `network_message`: `author_id` tem FK `set null`, e `author_side` (`LOW`/`HIGH`) mantém a autoria funcional sem identidade.

**Internas:**
- `network_conversations_open()`, que devolve `false`;
- `network_conversation_view(uuid, uuid, uuid)`;
- `network_message_send_core(uuid, uuid, text, uuid)`;
- `network_message_purge()`.

**Públicas** (`SECURITY DEFINER`, `search_path` vazio, só `authenticated`):

| Função | Respostas |
|---|---|
| `send_my_message(p_connection_id, p_body, p_client_key)` | `SENT` (+ `message_id`, `created_at`) · `INVALID_MESSAGE` · `NOT_FOUND` · `PAUSED` · `UNAVAILABLE` · `HOURLY_LIMIT` · `MINUTE_LIMIT` · `DISCOVERY_CLOSED` · `CONVERSATIONS_CLOSED` · `SUSPENDED` |
| `list_my_conversations(p_limit, p_offset)` | sem prévia: conexão, estado, `can_send`, apelido, carta em comum, última data, não lidas, `read_only_until` |
| `list_my_messages(p_connection_id, p_before, p_limit)` | cabeçalho + mensagens (`message_id`, `mine`, `body`, `created_at`). `CLOSED`/`NOT_FOUND` sem conteúdo. Não marca como lida |
| `mark_my_conversation_read` · `hide_my_conversation` | — |
| `list_my_message_notifications` · `mark_my_message_notifications_read` | — |

**Leituras:** exigem participação não `LEFT`.

## 3. Harness 5912 (preparado, não executado)

**Moldura:** a mesma do 5905 a 5911:
- trava de COMMIT;
- precheck: 5424 e 5425 presentes, descoberta e conversas fechadas, `WISHLIST_MATCHING` não publicado e tabelas vazias;
- sentinela **`C3COK`/`C3CNO`**.

**Como roda:**
- 5 usuários e as conexões são efêmeros, num subbloco que termina sempre no abortamento intencional `MS912`.
- O envio usa o núcleo, com a composição da pública conferida.
- Leituras, "lida", "apagar para mim" e N3 vão pelas públicas, como `authenticated`.

### Matriz requisito → verificação (29)

| Requisito (§6 do pedido) | Verificações |
|---|---|
| Conexão inexistente ou não aceita; participante estranho | M1.4, P1.1 |
| Mensagem duplicada | M1.2 |
| Limites de envio | L1.1 (60/h), L1.2 (20/min por conversa; outra conversa liberada) |
| Comprimento máximo | M1.3 (vazia, só espaços, 1.001, controle; 1.000 aceita) |
| Não lidas | U1.1 |
| N3 rearmável, sem conteúdo, contadores separados | N3.1, N3.2, N3.3 |
| Retenção de 12 meses | R1.1 |
| Histórico de conversa encerrada (30 dias) | S3.1, S2.1 |
| Pausa e saída | S1.1, S2.1 |
| Bloqueio e suspensão | S3.1 (conexão encerrada por bloqueio); static check (portas e ramos: o gancho e a suspensão são constantes `false`) |
| Descoberta fechada | D1.1 |
| Privacidade do conteúdo e isolamento | P1.1, P1.2, N3.3, 0.2 |
| Apagar para mim | H1.1, R1.3 |
| Exclusão aos 90 dias | R1.2 |
| Regressão N1/N2 e CI-03a | G1.1 (20 corpos 5422/5423/5424 + agendamento da 5424), N3.2 (5424 intocada pelo envio) |
| Estrutura, fixture e resíduo | 0.1, F.1, 99.1 |
| Exclusão da conta: contexto legítimo do outro preservado (v1.1) | A1.1 |
| Exclusão da conta: anonimização dos dados do titular (v1.1) | A1.2 (inclui as ações das FKs) |
| Exclusão da conta: retenção e purga após o encerramento (v1.1) | A1.3 |
| Exclusão da conta: compatível com a preservação de evidências da CI-03c (v1.1) | A1.4 |

**PASS** exige tudo isto: SQLSTATE `C3COK`, `MS_C3C APROVADO`, 29/29, gate PASS, trava intacta e duração ≤ 60 s. Qualquer outro SQLSTATE é FAIL.

## 4. Verificações locais

| Verificação | Resultado |
|---|---|
| `python -B build_ci03b.py` | determinístico; recusa md5 do harness divergentes da 5425 ou das cópias canônicas 5422/5423/5424 |
| `python -B static_check_ci03b.py` | **PASS** (v1.1): modelo de retenção, leitura e exclusão da conta PASS; harness PASS (29, 20 grupos); **70/70 mutações** |
| PRE e POST | regra de gate do executor v1.4; o PRE não chama função ainda inexistente |
| Parser PostgreSQL | indisponível. Sintaxe **não** validada; nada executado |

## 5. Sequência proposta (cada passo com autorização expressa)

1. `CI03B_MANIFEST.txt`: PRE → 5425 → POST.
2. `CI03B_HARNESS_MANIFEST.txt`: POST → `5912_RUN…`. O STOP é previsto; PASS só com `C3COK`.
3. `CI03B_HARNESS_AFTER_MANIFEST.txt`: POST.
4. Com PASS: cópia canônica, documentação e commit. Com FAIL: STOP; o rollback (`CI03B_ROLLBACK_MANIFEST.txt`) só com autorização.

**Conversas reais:** exigem uma migration futura que torne `network_conversations_open()` verdadeira. Isso só depois de:
- novos Termos e Política publicados e aceitos;
- CI-03c homologada;
- piloto autorizado.

## 6. Limitações e pendências

- **Sem prova dinâmica:** bloqueio assimétrico e suspensão só são exercitáveis quando a CI-03c ou a operação ligarem as funções-gancho. Concorrência real e desempenho em escala não foram ensaiados.
- **Nickname de quem saiu:** não é exibido (`null`). A interface mostra "Colecionador indisponível".
- **Data do encerramento:** quando ele não tem data própria (saída sem `left_at` posterior, bloqueio), a purga diária grava a data na primeira execução. O prazo de 30 dias conta a partir daí, ou seja, até 1 dia mais tarde; o desvio é conservador.
- **Rascunhos dos Termos e da Política:** estão em `web/content/legal/*-proxima-versao.md`, com `[[CONFIRMAR…]]`. Não estão no catálogo nem publicados.

## 7. `CI-03b-AUDIT-FIX-01` — correção dirigida (5425 v1.1, harness 5912 v1.1)

A auditoria independente deu NO-GO para a 5425 v1.0 por dois achados materiais. Só eles foram corrigidos. A 5422, a 5423, a 5424, o contrato D-30 e as interfaces fora da Central não mudaram.

### 7.1 Achado A — exclusão da conta e histórico de mensagens

**Antes (v1.0):**
- `network_message.author_id` tinha `on delete cascade`: excluir a conta apagava todas as mensagens do titular, também na tela do outro participante.
- A exclusão em cascata da conexão (5424) tirava a conversa das listas do outro, porque as leituras exigiam `connection_id` não nulo.
- O lado do titular continuava na conversa como uuid solto.

**Agora (v1.1):**

| Relação | Ação na exclusão da conta | Efeito |
|---|---|---|
| `network_message.author_id` → `auth.users` | `set null` | a mensagem continua para o outro participante; a identidade do autor sai |
| `network_message.author_side` | — | autoria funcional (`LOW`/`HIGH`): "minha" × "do outro", não lidas e N3 por lado, sem identidade |
| `network_conversation.user_low/user_high` → `auth.users` | `set null` | o lado do titular fica anonimizado; o outro continua participante |
| `network_conversation.connection_id` → `network_connection` | `set null` (já era) | a conexão apagada em cascata pela 5424 não leva a conversa |
| `network_conversation.connection_key` | — | chave pública estável (id da conexão): rota, lista, N3 e "lida" continuam funcionando |
| `network_conversation_member.user_id` → `auth.users` | `cascade` (mantido) | o estado de leitura e o "apagar para mim" do titular saem |
| `network_message/member.conversation_id` → conversa | `cascade` (mantido) | só agem na purga da conversa inteira |

**Estado e retenção:**
- Conta do outro excluída → `network_conversation_view` devolve `CLOSED` e sem envio.
- Leitura por 30 dias para quem fica. O apelido não aparece: a participação do titular sai em cascata (5409).
- A purga diária data o encerramento. A conversa sai aos 90 dias, ou logo que as duas contas estiverem excluídas (ninguém mais participa).
- As regras de 12 meses por mensagem e de "apagado pelos dois" seguem iguais.
- Nenhuma retenção indefinida e nenhum acesso administrativo de leitura.

**Dados pessoais do titular:**
- Saem as referências de identidade: autor, lado e estado na conversa. A participação, o apelido e o consentimento saem pelas cascatas da 5409.
- O texto que ele escreveu permanece só como contexto legítimo do outro participante, pelos prazos contratuais (30 dias de leitura; base até 90 dias).
- É o mesmo padrão da 5417 (`fk_platform_guardian_consent_minor` `set null`, evidência conservada por prazo). A exclusão continua sendo feita pela P1 (5417) e pelo Authentication, sem passo novo.

**Evidências (CI-03c):**
- Depois da exclusão, a mensagem mantém `id`, conversa, lado, data e texto durante a janela. A CI-03c pode capturar uma cópia própria (tabela separada, retenção própria) sem depender de `auth.users`.
- Nada é preservado além dos prazos nesta etapa.

**Provas (harness 5912 v1.1):** o subbloco desfeito exclui contas **de fixture**, como o 5860 já fazia.

| Verificação | O que prova |
|---|---|
| A1.1 | contexto do outro preservado (histórico, N3, não lidas, sem envio) |
| A1.2 | anonimização e ações das FKs |
| A1.3 | 31 dias sem leitura, 91 dias excluída, exclusão imediata sem participantes |
| A1.4 | cópia de evidência idêntica após a exclusão |

O POST ganhou a chave `exclusao_anonimiza`.

### 7.2 Achado B — isolamento da Central por conta autenticada

**Antes:** o estado da Central (N1/N2 e N3) ficava em memória do módulo, sem identidade. Depois de sair, trocar de conta ou entrar em outra sessão no mesmo navegador, uma resposta em voo ou o estado guardado podia aparecer para a conta seguinte.

**Agora:** `web/lib/conexao/central-store.ts` (puro, testado):
- o sino vincula o id do usuário autenticado (`viewerId` vindo do `Header`, `getUser()` do servidor);
- trocar a identidade zera N1/N2 e N3 na hora e invalida leituras em voo (época): uma resposta antiga é descartada;
- o hook só devolve o estado da identidade informada, então o primeiro render da conta nova nunca mostra o da anterior;
- cada leitura volta etiquetada pelo servidor com o `sub` do JWT da própria requisição (`web/app/conexao-inteligente/central-actions.ts`, sem chamada extra de rede);
- etiqueta diferente da vinculada (sessão trocada em outra aba) → nada é exibido e a página se atualiza uma vez por época;
- "marcar como lida" leva a identidade esperada, e o servidor recusa se a sessão não for a mesma;
- "Sair" esvazia a Central da aba;
- a autorização continua no banco (`auth.uid()`).

**Preservado:** N1/N2 e N3 com os mesmos comportamentos e o mesmo ritmo (TTL, foco, abrir o sino). Sem polling e sem dependência nova.

**Testes:** `central-store.test.ts`, 6 testes:
- troca de conta e saída;
- resposta antiga;
- sessão trocada fora da aba;
- marcação com identidade;
- regressão N1/N2/N3;
- etiqueta do JWT.

### 7.3 Verificação local (2026-12-11)

| Verificação | Resultado |
|---|---|
| Static check | PASS, 70/70 mutações |
| `tsc --noEmit` | PASS |
| ESLint (pastas da Rede e do app shell) | PASS |
| Testes Node | `central-store` 6/6 · `conversations-core` 6/6 · `opportunities-core` 27/27 · `requests-core` 11/11 · `lib/legal` 5/5 |

**O harness 5912 v1.1 não foi executado em PostgreSQL.**

**Risco conhecido do harness:** A1.1–A1.3 excluem usuários de fixture de `auth.users`. Uma FK `restrict` desconhecida para `auth.users` que alcance esses usuários resultaria em FAIL (X.1 → STOP), sem efeito persistente: o subbloco é sempre desfeito.

## 8. Falha X.1 do harness e correção da fixture (`CI-03b-X1-ROOT-CAUSE-01` / `CI-03b-X1-HARNESS-FIX-01`)

**Estado no LIVE:** a 5425 v1.1 está implantada, com PRE, aplicação e POST aprovados.

### 8.1 Falha

O harness 5912 v1.1 (`run-20261211T203654Z`) foi reprovado:

| Campo | Valor |
|---|---|
| SQLSTATE | `C3CNO` (`MS_C3C REPROVADO`) |
| Resultado | 25/26; única falha `X.1` |
| Erro | `23503 update or delete on table users violates foreign key constraint` |
| Trava de COMMIT | intacta |

A conferência posterior (`run-20261211T203827Z`) deu POST PASS, com as tabelas vazias e a base intacta.

### 8.2 Causa raiz

A instrução que falhou foi `delete from auth.users u where u.id = u_f;`, a primeira do bloco A. A1.1 a A1.4 não chegaram a ser registradas.

- **Origem do registro:** o trigger `on_auth_user_created_inventory` (5002) provisiona uma linha em `public.inventory` para cada usuário inserido, inclusive os de fixture.
- **Bloqueio:** essa linha tem FK `RESTRICT` (`inventory_owner_user_id_fkey`, 5000) e impede a exclusão da conta.
- **Fluxo real:** a P1 (5417) já remove o inventário antes da exclusão, e o harness 5860 faz o mesmo.

**Classificação:** defeito da fixture do harness. Não é defeito da 5425 (FKs `set null`/`cascade`; POST `exclusao_anonimiza = true`) e não afeta a exclusão real de conta.

### 8.3 Correção (harness 5912 v1.2; a 5425 não muda)

- **Inventário antes de cada exclusão:**
  - `delete from public.inventory i where i.owner_user_id = u_f;` antes de excluir F;
  - `delete from public.inventory i where i.owner_user_id in (u_a, u_b);` antes de excluir A e B.

  As duas ficam dentro do subbloco sempre desfeito e só atingem usuários de fixture.
- **Resíduo:** `public.inventory` entrou nas contagens inicial e final da 99.1, que passaram de 14 para 15.
- **Static check:** a remoção do inventário passa a ser exigida imediatamente antes de cada exclusão de conta de fixture, só para esses usuários. Também ficam proibidas outras exclusões em `auth.users` ou em `inventory`.
- **Mutações novas:**
  - sem limpeza antes de F;
  - sem limpeza antes de A e B;
  - limpeza de todos os inventários;
  - resíduo sem o inventário.

  A mutação "resíduo sem as mensagens" foi ajustada ao novo texto.

**O que mudou no pacote:**
- **Regenerados:** RUN e `CI03B_HARNESS_MANIFEST.txt`.
- **Atualizados:** o inventário SHA-256 e este README.
- **Sem mudança:** a 5425, o PRE, o POST, o rollback, os manifestos de implantação, rollback e conferência, o gerador, a moldura e as 29 verificações funcionais.

**Verificação local:** static check PASS, 74/74 mutações; RUN idêntico ao gerado a partir do harness-fonte; hashes conferem. O harness 5912 v1.2 não foi executado.

### 8.4 Harness v1.2 aprovado e conferência final

- **Harness 5912 v1.2:** aprovado no LIVE (`run-20261211T210745Z`): `C3COK`, 29/29, `trap_intact`.
- **Por que um manifesto novo:** `CI03B_HARNESS_AFTER_MANIFEST.txt` já tinha sido usado depois da v1.1 reprovada, e a trava do executor bloqueia a reutilização. A trava não foi tocada.
- **Manifesto da conferência final:** `CI03B_HARNESS_AFTER_V12_MANIFEST.txt`. Tem um único passo `gate`, com o mesmo `CI03B_POST_readonly.sql` (`2492346c…2749`, inalterado). Só o comentário muda, o que lhe dá uma identidade SHA-256 própria.

## 9. Homologação LIVE e encerramento (`CI-03b-LIVE-CLOSEOUT-01`)

| Etapa | Run | Resultado |
|---|---|---|
| PRE → 5425 v1.1 → POST (`CI03B_MANIFEST.txt`) | `run-20261211T203524Z` | PASS, exit 0, PASS |
| Harness 5912 v1.1 | `run-20261211T203654Z` | `C3CNO`, X.1 (fixture; §8) |
| POST após a falha | `run-20261211T203827Z` | PASS |
| Harness 5912 v1.2 (`CI03B_HARNESS_MANIFEST.txt`) | `run-20261211T210745Z` | `C3COK`, `MS_C3C APROVADO`, 29/29, `trap_intact`, 432 ms |
| Conferência final (`CI03B_HARNESS_AFTER_V12_MANIFEST.txt`) | `run-20261211T211232Z` | POST PASS; tabelas vazias; funções `be64b6fa…6ec6`, ACL `1016605d…ff1`, tabelas `d41d8cd9…427e` |

**Cópia canônica:** `database/schema/5425_create_conversations.sql`, byte a byte idêntica, sha256 `50f61b8e67fd6c0871c7f3da21d77b5b1819dc3a2f97c0aae0fa18afc4f1ede8`.

**Não homologado para o piloto:**
- concorrência real entre sessões;
- desempenho representativo;
- descoberta aberta;
- moderação (CI-03c);
- prova dinâmica do bloqueio e da suspensão;
- publicação e aceite dos novos Termos e Política (rascunhos em `web/content/legal/*-proxima-versao.md`, não publicados).

As conversas reais continuam fechadas (`network_conversations_open() = false`).
