# CI-03c-1 — Bloqueio entre Colecionadores (5426) — Rodada A

**Estado (2026-12-11, `CI-03c-1-LIVE-CLOSEOUT-01`): CONCLUÍDA E HOMOLOGADA NO LIVE.** 5426 (`5e2b7967…fe94`) aplicada; harness 5913 29/29 `C3KOK`; cópia canônica em `database/schema/`. Ver §14. O bloqueio **não está aberto aos usuários**: a descoberta e as conversas reais continuam fechadas. *(As notas de estado abaixo descrevem a rodada A e permanecem como histórico.)*

- A 5426, o harness 5913, o PRE, o POST e o rollback não foram executados em nenhum PostgreSQL. Não há parser SQL no sandbox, então as provas são estáticas e locais.
- A CI-03c-1 **não** está homologada nem implantada.
- A descoberta, as conversas reais e `WISHLIST_MATCHING` continuam fechados. Os Termos e a Política não foram publicados.

## 1. Escopo e decisões aprovadas

| # | Decisão (proprietário, 2026-12-12) | Onde |
|---|---|---|
| D1 | Bloqueio bilateral imediato: oportunidades, Buscar troca, pendentes, aceite, conexão, conversas, mensagens, N1/N2/N3; sem autor nem motivo para o bloqueado | gancho `network_opportunity_blocked` simétrico; `network_block_core` |
| D2 / R1 | Quem bloqueou lê por até 30 dias, só leitura; o bloqueado não lê; ninguém envia | `network_conversation_view` substituída: leitura direcional pelas marcas |
| D3 / R2 | O desbloqueio não restaura solicitações, conexão, envio, histórico nem notificações; reconexão exige nova solicitação e novo aceite; a conversa nova tem ciclo próprio | marcas permanentes por conversa; `network_request_status` substituída (histórico do par); conexão `BLOCKED` definitiva |
| D4 / R3 | Bloqueio ativo enquanto válido e as contas existirem; desfeito: 90 dias, depois purga | `network_block_purge` + pg_cron `network-blocks-daily-purge` (04h05 UTC) |
| D5 / R4 | Só na Rede; não associa a identidade da Rede à do compartilhamento de coleções | nada fora das tabelas da Rede |
| D6 | Mútuo: registros independentes, desbloqueio de um não desfaz o outro; nenhum dos dois lê | índice único POR SENTIDO; marca dos dois lados nega a leitura |
| D7 | Bloquear não apaga mensagens, solicitações nem registros sujeitos a retenção | nenhum `delete` nas funções do bloqueio; a purga da 5425 segue os prazos |

Fora de escopo: denúncias, evidências e moderação (CI-03c-2). `network_connection_suspended()` continua sendo só a suspensão administrativa global.

## 2. Modelo

- **`network_block`** (privada; RLS ligada, sem políticas nem privilégios):
  - colunas `id`, `blocker_id`, `blocked_id`, `pair_low`/`pair_high` (geradas), `block_key`, `created_at`, `ended_at`;
  - `chk_network_block_self` impede o autobloqueio;
  - `uq_network_block_active` permite um bloqueio ativo por **sentido**, o que torna o mútuo possível;
  - `uq_network_block_key` dá a idempotência;
  - as duas FKs para `auth.users` são `cascade`.
- **`network_conversation_block`**: marca por conversa e **lado** de quem bloqueou (`LOW`/`HIGH`), sem identidade. Sai em cascata com a conversa, na purga da 5425.

### 2.1 Funções

| Função | Tipo | O que faz |
|---|---|---|
| `block_my_collector(context, ref, key)` | pública | resolve o outro a partir da conexão/conversa (`connection_key`), da solicitação ou da referência opaca da oportunidade; só referências do próprio usuário |
| `unblock_my_collector(block_id)` | pública | só o próprio registro |
| `list_my_blocked_collectors(limit, offset)` | pública | só os bloqueios ativos do titular: `block_id`, apelido atual (ou null se saiu da Rede), data |
| `network_block_core`, `network_unblock_core`, `network_block_purge` | internas | fechadas |

As públicas são `SECURITY DEFINER`, com `search_path` vazio, só para `authenticated`. Nenhum id de usuário entra nem sai.

### 2.2 Substituições controladas (create or replace na 5426)

As migrations homologadas não mudam. O precheck da 5426 recusa a aplicação se o corpo vigente não for o homologado, e o rollback (só na janela sem dados, §13) restaura o corpo homologado byte a byte, lido das cópias canônicas.

| Função (origem) | md5 homologado | Mudança | Por quê | Regressão |
|---|---|---|---|---|
| `network_opportunity_blocked` (5422) | `1c0b95fc…` | `select false` → bloqueio **vigente** em qualquer sentido | D1: as chamadas da 5422/5423/5424 que olham só uma direção (5422:478, 5423:207/62, 5424:265) ficam bilaterais sem serem alteradas | K1.3, K1.4, K1.5; G1.1 (42 corpos não substituídos intactos) |
| `network_request_status` (5424) | `ab7ad82a…` | + "qualquer bloqueio do par criado depois da solicitação" nas duas caixas | D3: pendentes, aceitas, recusadas e N1/N2 antigas não voltam com o desbloqueio | K1.2, K3.4, K4.1, N1.1 |
| `network_conversation_view` (5425) | `777caf8b…` | leitura direcional pelas marcas; o gancho só impede interação | D2, D3, D6 (o desenho direcional da 5425 não serve com o gancho simétrico) | K2.2, K2.3, K3.1–K3.5, K5.1, K5.2 |

Mesma assinatura, mesmo retorno, mesma linguagem e volatilidade, mesmo `search_path` e ACL preservada. O POST confere os novos corpos.

## 3. Efeitos

**Bloquear** (numa transação; travas: autor → par `ci03a-pair:` → envio `ci03b-send:` dos dois):
1. Cria o registro do bloqueio.
2. Fecha as solicitações PENDENTES do par, nos dois sentidos, como `UNAVAILABLE`.
3. Encerra a conexão ativa com `end_reason = 'BLOCKED'`, em definitivo.
4. Encerra e marca as conversas do par pelo lado de quem bloqueou, e marca como lida a N3 de quem bloqueou.

Nada é apagado.

**Desbloquear:** só grava `ended_at` no registro. Nenhuma outra tabela muda.

### 3.1 Matriz de estados

| Situação | Quem bloqueou | Quem foi bloqueado |
|---|---|---|
| Oportunidades / Buscar troca | não vê o outro | não vê o outro |
| Solicitação pendente (qualquer sentido) | "Indisponível" (se enviou) ou some (se recebeu) | idem |
| Nova solicitação / aceite | `UNAVAILABLE` / `NOT_PENDING` | idem |
| Conexão | encerrada (fora de Conexões) | idem |
| Conversa existente | só leitura por 30 dias | `CLOSED`, sem conteúdo, fora da lista e da N3 |
| Envio de mensagem | `UNAVAILABLE` | `UNAVAILABLE` |
| Bloqueio mútuo | sem leitura | sem leitura |
| Depois do desbloqueio (de um ou dos dois) | conexão, pendentes e N1/N2 antigas não voltam; a leitura continua como estava (quem foi bloqueado em alguma conversa nunca mais a lê) | idem |
| Reconexão | nova solicitação + novo aceite → conversa nova, independente | idem |
| Conta do outro excluída | quem bloqueou segue lendo por 30 dias | quem foi bloqueado continua sem ler (a marca não tem identidade) |

**Decisão conservadora documentada (D6).** Se A bloqueia B e depois B bloqueia A, as duas marcas ficam na conversa. Desfeito o mútuo, nenhum dos dois volta a ler aquela conversa. É mais restritivo que o mínimo exigido e coerente com D3.

## 4. Privacidade

- **Para o bloqueado:** só aparecem estados que já existiam ("Indisponível", "Conversa encerrada", a pessoa sumir). Não há texto de bloqueio, autor nem motivo.
- **Resposta independente do bloqueio:** a resposta de `block_my_collector` não depende de o outro ter bloqueado quem chama. Isso impede descobrir um bloqueio sondando referências.
- **Lista:** mostra só os próprios bloqueios. O bloqueado nunca lê a existência do registro.
- **Escopo:** sem leitura administrativa nem busca. O bloqueio fica restrito à Rede (D5).

## 5. Retenção

| Registro | Retenção |
|---|---|
| Bloqueio ativo | enquanto as duas contas existirem |
| Bloqueio desfeito | 90 dias, depois a purga diária |
| Marcas | com a conversa |
| Mensagens, solicitações e conexões | inalteradas (5424/5425) |

Os rascunhos não publicados dos Termos (§8.5) e da Política (tabela de prazos, `[[CONFIRMAR]]`) já descrevem a regra.

## 6. Antiabuso (proporcional)

**Limites:** até 200 bloqueios novos em 24 h e 5.000 ativos por conta (devolve `LIMIT`).

Critério adotado:
- **Os limites do parecer eram baixos demais.** A sugestão inicial de 30/dia e 1.000 ativos poderia impedir a autoproteção de quem é alvo de muitas contas. O bloqueio só restringe e não prejudica terceiros, então o limite serve apenas para conter volume anômalo de registros.
- **Por que 200 por dia basta:** fica muito acima de qualquer uso realista. Cada conta recebe no máximo 10 solicitações/dia de cada remetente, e as solicitações exigem correspondência.
- **Bloquear e desbloquear em sequência não abre brecha:** as marcas e o histórico das solicitações são permanentes.

## 7. Integrações

| Etapa | Integração |
|---|---|
| CI-04a (5422/5423) | gancho simétrico nas oportunidades e no Buscar troca, sem mudar essas funções |
| CI-03a (5424) | pendentes encerradas, conexão `BLOCKED` (valor já previsto no CHECK), estado da solicitação e N1/N2 pelo histórico, aceite recusado |
| CI-03b (5425) | leitura direcional, envio recusado, N3; a exclusão de conta (5425 v1.1) segue anonimizando |

## 8. Interface

- **"Bloquear colecionador"** com diálogo de confirmação (quatro efeitos):
  - cabeçalho da conversa;
  - Conexões;
  - Solicitações recebidas e enviadas, enquanto o outro aparece com apelido;
  - Oportunidades, quando a descoberta abrir.
- **Configurações → Rede → Colecionadores bloqueados:** lista e "Desbloquear" com confirmação ("não traz de volta").
- **Sem redesign;** primitives existentes (`Dialog`, `Button`, `SettingsCard`).
- **Arquivos:**
  - `web/lib/conexao/blocking-core.ts` (+ testes);
  - `web/app/conexao-inteligente/bloqueios/actions.ts`;
  - `web/components/conexao/block-collector-action.tsx`;
  - `web/components/configuracoes/blocked-collectors-section.tsx`;
  - integrações em `conversation-thread.tsx`, `requests-view.tsx`, `opportunities-view.tsx` e `app/configuracoes/page.tsx`.

## 9. Harness 5913 (preparado, NÃO executado)

**Moldura:** a mesma do 5905/5909–5912:
- trava de COMMIT;
- precheck:
  - 5425 e 5426 presentes;
  - descoberta e conversas fechadas;
  - `WISHLIST_MATCHING` não publicado;
  - tabelas da 5426 vazias;
- subbloco que termina sempre em `MS913`;
- sentinela **`C3KOK`/`C3KNO`**;
- **PASS** = 29/29 + GATE + trava intacta + ≤ 60 s + `C3KOK`.

**Fixtures:**
- 10 usuários efêmeros;
- documento `WISHLIST_MATCHING` efêmero `H5913` (como o 5911);
- exclusões de conta só de fixture, com o inventário removido antes (lição do X.1 da CI-03b);
- resíduo conferido em 25 contagens.

### 9.1 Matriz critério → verificação

| # | Critério de aceite (§6 do pedido) | Verificações |
|---|---|---|
| 1 | Bloqueio unilateral A→B | K1.2 |
| 2 | Bloqueio unilateral B→A (quem recebeu) | K2.1, K4.1 |
| 3 | Bloqueio mútuo | K3.1 |
| 4 | Desbloqueio unilateral | K3.2 |
| 5 | Desbloqueio diante de bloqueio mútuo | K3.2, K3.3 |
| 6 | Conexão não restaurada | K3.4 |
| 7 | Conversa não reaberta | K3.4, K3.5 |
| 8 | Leitura temporária de quem bloqueou | K2.2 |
| 9 | Leitura negada ao bloqueado | K2.3 |
| 10 | Sem leitura privilegiada no mútuo | K3.1 |
| 11 | Retenção das mensagens | K2.5, K5.2 |
| 12 | Pendentes encerradas nos dois sentidos | K1.2, K4.1 |
| 13 | Sem novos pedidos e aceites | K1.5 |
| 14 | Sem novas mensagens | K2.4, K3.2 |
| 15 | Oportunidades ocultas bilateralmente | K1.3 |
| 16 | Buscar troca oculto bilateralmente | K1.4 |
| 17 | N1/N2/N3 sem notificações indevidas | N1.1, K2.1, K2.5 |
| 18 | Idempotência | K4.2 |
| 19 | Exclusão de conta e anonimização | K5.1, K5.2 |
| 20 | Simultaneidade (travas compartilhadas com 5424/5425) | C1.1 |
| 21 | Sem identificadores internos expostos | P1.1 |
| 22 | Permissões e isolamento | 0.1, 0.2, P1.2 |
| — | Linha de base, retenção dos bloqueios, fundações, resíduo | F.1, K1.1, R1.1, G1.1, 99.1 |

## 10. Verificações locais (2026-12-12)

| Verificação | Resultado |
|---|---|
| `python -B build_ci03c1.py` | determinístico; recusa cópias canônicas divergentes, md5 do harness divergentes da 5426 ou das 42 funções não substituídas |
| `python -B static_check_ci03c1.py` | **PASS**: modelo da leitura direcional PASS; harness PASS (29, 23 grupos); **45/45 mutações** |
| `tsc --noEmit` | PASS |
| ESLint (pastas da Rede, de Configurações e do app shell) | PASS |
| Testes Node | `blocking-core` 4/4; existentes 6 + 6 + 27 + 11 + 5 |
| PostgreSQL | **não executado** |
| Build e inspeção visual | pendentes na máquina do proprietário |

## 11. Execução auditável (cada passo com autorização expressa)

1. `CI03C1_MANIFEST.txt`: PRE → 5426 → POST.
2. `CI03C1_HARNESS_MANIFEST.txt`: POST → `5913_RUN…`. O STOP é previsto; PASS só com `C3KOK`.
3. `CI03C1_HARNESS_AFTER_MANIFEST.txt`: POST.
4. Com FAIL: STOP. A recuperação segue a §13: rollback (POST → GUARDA → ROLLBACK → PRE) só na janela sem dados de bloqueio e com autorização; fora dela, correção progressiva.

## 12. Limitações e riscos residuais

- **Sem execução:** não houve parser nem PostgreSQL. A sintaxe e o comportamento só serão provados no harness 5913.
- **Desempenho:** o gancho agora consulta uma tabela, duas buscas indexadas por candidato nas oportunidades. Com a tabela vazia, o custo é desprezível; sem medição em volume representativo.
- **Concorrência:** a serialização é provada pelas travas compartilhadas (C1.1), não por sessões concorrentes reais.
- **Data do encerramento:** a conversa marcada antes do bloqueio fica com a data de encerramento do bloqueio; desbloqueios não mudam isso.
- **Contas novas:** um bloqueado pode criar outra conta e voltar. O tratamento de abuso é da CI-03c-2.
- **Regressão em outros pacotes:** harnesses homologados que conferem o md5 das três funções substituídas (5909–5912) passam a divergir depois da 5426, por desenho. Esses harnesses não são reexecutados.

## 13. Recuperação segura (`CI-03c-1-AUDIT-CORRECTION-01`)

### 13.1 Causa e extensão

O rollback da v1.0 restaurava os três corpos homologados e apagava `network_block` e `network_conversation_block` sem conferir se havia dados. Rodado depois de existirem bloqueios reais, ele teria:

| Função restaurada | Efeito com dados reais |
|---|---|
| `network_opportunity_blocked` → `select false` | oportunidades, Buscar troca e novas solicitações voltariam a aparecer entre pessoas bloqueadas |
| `network_request_status` homologada | solicitações e N1/N2 antigas do par voltariam a ficar visíveis |
| `network_conversation_view` homologada | o bloqueado voltaria a ler a conversa por 30 dias a partir do encerramento; as marcas, apagadas com a tabela, deixariam de negar a leitura |

O fato de conexões e solicitações encerradas continuarem encerradas não compensava a perda dessas restrições. Os corpos restaurados são os homologados da 5422–5425, byte a byte, conferidos pelo gerador e pelo static check. O defeito estava só em executar o rollback com dados.

### 13.2 Correção (somente o procedimento de recuperação; 5426, harness 5913, interface e R1–R4 inalterados)

- **Condição de segurança única** (`ROLLBACK_SAFE` no gerador):
  - nenhum registro em `network_block`, ativo **ou desfeito ainda retido**;
  - nenhuma marca em `network_conversation_block`;
  - nenhuma conexão com `end_reason = 'BLOCKED'`. Isso impede contornar a proteção apenas porque a conexão já foi encerrada.
- **Guarda, passo 2 do manifesto:** novo gate somente leitura `CI03C1_ROLLBACK_GUARD_readonly.sql`. O executor para se qualquer booleano for falso, antes de qualquer escrita.
  - O passo 1 (POST) já recusa com tabelas não vazias.
  - A guarda acrescenta a condição da conexão BLOCKED e dá o motivo explícito.
- **Dentro do `ROLLBACK_5426.sql`:**
  - `lock table … in share row exclusive mode` nas três tabelas, para que nenhum bloqueio novo entre entre a conferência e as remoções;
  - a mesma condição é reconferida no bloco inicial, que recusa com `ROLLBACK 5426 RECUSADO …` antes de desagendar, restaurar ou remover qualquer coisa;
  - a falha aborta a transação inteira, e nada muda.
- **Manifesto de rollback:** POST → GUARDA → ROLLBACK → PRE. Continua compatível com o executor e com a trava por manifesto (sha novo).
- **Static check:** exige a trava, a condição completa e a recusa antes do primeiro efeito, e confere a guarda e a ordem do manifesto. Seis mutações novas, todas detectadas:
  - sem a recusa;
  - sem a trava;
  - efeito antes da recusa;
  - guarda que ignora bloqueios desfeitos;
  - guarda sem conexões BLOCKED;
  - manifesto sem a guarda.

### 13.3 Procedimento de recuperação

| Situação | Procedimento |
|---|---|
| Logo depois da implantação, sem nenhum bloqueio, marca ou conexão BLOCKED (inclusive se o harness 5913 falhar: ele roda numa transação sempre desfeita e não deixa dados) | `CI03C1_ROLLBACK_MANIFEST.txt`, com autorização expressa. A guarda passa e o rollback restaura os corpos homologados e remove as tabelas vazias. |
| Depois de qualquer uso real (há bloqueio, ativo ou desfeito retido, marca ou conexão BLOCKED) | **Não há rollback destrutivo:** a guarda para o executor e o próprio rollback recusa. A recuperação é **correção progressiva**: uma nova migration (5427…) que corrige a função defeituosa mantendo `network_block`, as marcas e o efeito das conexões BLOCKED, com o mesmo procedimento STD-005 (PRE → migration → POST → harness). |
| Necessidade de desligar o bloqueio por completo | não é recuperação; exige decisão do proprietário e uma migration própria que diga o que fazer com as proteções existentes |

### 13.4 Efeitos do rollback admissível (janela sem dados)

- Oportunidades, Buscar troca e novas solicitações voltam ao comportamento homologado, com o gancho sem efeito. Não há perda, porque não existia nenhum bloqueio.
- A leitura das conversas volta à regra da 5425 v1.1. Não há marcas a perder.
- Nenhum dado de usuário é removido: as tabelas estão vazias por condição.

## 14. Homologação LIVE e encerramento (`CI-03c-1-LIVE-CLOSEOUT-01`)

| Etapa | Run | Resultado |
|---|---|---|
| PRE → 5426 → POST (`CI03C1_MANIFEST.txt`) | `run-20261211T220936Z` | PASS, exit 0, PASS |
| Harness 5913 (`CI03C1_HARNESS_MANIFEST.txt`) | `run-20261211T221141Z` | `C3KOK`, `MS_C3K APROVADO`, 29/29, 0 falhas, `gate = PASS`, `trap_intact`, 725 ms, aborto intencional |
| Conferência final (`CI03C1_HARNESS_AFTER_MANIFEST.txt`) | `run-20261211T221433Z` | POST PASS |

**Conferência final:**
- Todos os indicadores `true`:
  - aplicada;
  - corpos conferem;
  - tabelas privadas;
  - tabelas vazias (sem resíduo do ensaio);
  - internas fechadas;
  - públicas só para `authenticated`;
  - definer só nas públicas;
  - `search_path` vazio;
  - sem sobrecarga;
  - exclusão em cascata;
  - agendamento;
  - descoberta fechada;
  - conversas fechadas;
  - `WISHLIST_MATCHING` não publicado.
- **Assinaturas:**
  - funções `b65e498759592e80cf242238dcc24a53`;
  - ACL `c5475b252fdd97cb0dba8b1549610c22`;
  - tabelas `d41d8cd98f00b204e9800998ecf8427e`.

**Cópia canônica:** `database/schema/5426_create_collector_blocking.sql`, byte a byte, sha256 `5e2b796780c574537b8c74edd17896c1f67f64ffd6d1c5d540c6b0f033b4fe94`. As 5422–5425 continuam idênticas às homologadas.

**Recuperação:** o rollback destrutivo (§13) só é admissível com todas as condições de ausência de dados de proteção comprovadas pela guarda e reconferidas na transação. Depois de uso real, a recuperação preserva os registros, preferencialmente por migration corretiva.

**Ainda não homologado para o piloto:**
- abertura aos usuários (descoberta e conversas fechadas);
- concorrência real entre sessões;
- desempenho com volume representativo;
- inspeção visual e build da interface na máquina do proprietário;
- publicação e aceite dos novos Termos e Política.
