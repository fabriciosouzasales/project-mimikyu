# CI-03c-2a — Denúncias, Evidências e Moderação controlada (5427) — Rodada A

**Estado (2026-12-11, `CI-03c-2a-LIVE-CLOSEOUT-01`): CONCLUÍDA E HOMOLOGADA NO LIVE.** A 5427 v1.1 (com a correção D10 do §12) foi aplicada e o harness 5914 aprovou 28/28. Evidências no §13. Os §1–§12 abaixo descrevem a implementação e a correção como foram auditadas; onde dizem "nada executado", valem para aquela rodada.

- Nada foi executado em nenhum PostgreSQL: nem a 5427, nem o harness 5914, nem o PRE, o POST, a guarda ou o rollback. Não há parser SQL no sandbox; as provas são estáticas e locais.
- A CI-03c-2a **não** está homologada nem implantada.
- Nenhum moderador é concedido.
- Descoberta, conversas reais e `WISHLIST_MATCHING` continuam fechados. Termos e Política não foram publicados.

## 1. Escopo

**Nesta etapa (2a):**
- receber denúncias;
- preservar evidências;
- organizar casos;
- consultar evidências com controle estrito;
- acompanhar o andamento das denúncias.

**Fica para a CI-03c-2b:** advertência, suspensão individual da Rede, encerramento compulsório, medidas cautelares, pedido de revisão de 15 dias e a retenção consolidada de decisões e registros administrativos (24 meses). Aqui não existe nenhuma sanção; o único fecho é "encerrar sem ação".

### 1.1 Q1–Q7 — o que vale agora e o que fica para depois

| Questão | Decisão | 2a | 2b |
|---|---|---|---|
| Q1 | papel `network_moderator`, separado de `admin_user` | sim: tabela, concessão por administrador, nunca a si mesmo, auditada | — |
| Q2 | suspensão de 7/30 dias; encerramento com retorno pedido após 12 meses | — | sim |
| Q3 | cautelar de até 7 dias para as três categorias graves | — | sim |
| Q4 | quem revisa as decisões | — | sim |
| Q5 | o denunciado só fica sabendo a categoria e a medida | 2a não avisa o denunciado de nada | sim (comunicação das medidas) |
| Q6 | decisões e registros guardados por 24 meses | transitório: registros de acesso e de papel por 24 meses | consolidação |
| Q7 | metas: grave em 2 dias úteis, demais em 7 | prioridade inicial pela categoria; indicadores | — |

## 2. Decisões D1–D13 → implementação

| # | Decisão | Onde está |
|---|---|---|
| D1 | colecionador ou mensagem recebida; 6 categorias; descrição de até 500 caracteres; nunca a própria conta ou mensagem | `report_collector`, `report_message`; CHECKs de `network_report` |
| D2 | denúncia independente do bloqueio; mensagem só com leitura vigente; colecionador por referência legítima; não revela bloqueio | `report_message` usa `network_conversation_view` (5425/5426); `report_collector` resolve o outro colecionador sem olhar bloqueios; nenhuma escrita em bloqueios, conexões ou conversas |
| D3 | cópia feita no servidor, na mesma transação: a mensagem e até 5 anteriores visíveis, sem as posteriores, da mesma conversa; denúncia de colecionador só com metadados | `report_message` (seleção, ordem, papel); `network_report_evidence` separada |
| D4 | preservação diante de bloqueio, encerramento, purga e exclusão de conta | evidência sem FK para mensagem, conversa ou conta; identidades com `SET NULL`; caso com `SET NULL` |
| D5 | o denunciado não recebe a identidade; sem prometer anonimato; "Denunciante N"; identificação excepcional | `moderation_get_case` (pseudônimo); `moderation_reveal_reporter` (autorização adicional, justificativa e registro); texto da interface |
| D6 | um caso por denunciado agrupa sem fundir; cada denúncia com estado, evidência e histórico próprios | `network_case` (um aberto por denunciado); `network_report` com categoria, estado e evidência próprios |
| D7 | papel próprio; menor privilégio; só administrador concede, nunca a si mesmo; nada automático; auditado | `network_moderator`, `admin_grant/revoke_network_moderator`, `network_moderator_event`; pós-checagem da migration garante zero moderadores |
| D8 | fila só com metadados; evidência com papel de moderador, justificativa, registro, um caso em apuração e uma denúncia; sem busca; identificação excepcional auditada; auditoria imutável | `moderation_list_cases`, `moderation_get_evidence`, `network_moderation_access` (só inclusão) |
| D9 | 180 dias após o encerramento; regra transitória contra retenção indefinida; logs sem conteúdo | `network_report_purge` + pg_cron `network-reports-daily-purge` (04h15 UTC). **Transitório:** caso sem encerramento expira sem efeito 365 dias depois da última denúncia e entra nos 180 dias. Auditoria e eventos de papel: 24 meses. Logs técnicos sem identificadores nem conteúdo |
| D10 | antiabuso proporcional sem barrar relatos graves | ver §5 |
| D11 | jornada: mensagens, conversa, Conexões, Solicitações, Oportunidades; "Minhas denúncias" | `ReportAction`, `MyReportsSection` |
| D12 | fila mínima na área administrativa; prioridade, apuração, anotações; encerramento só sem ação | `/usuarios/moderacao`, `moderation_*`; `moderation_close_case` = `NO_ACTION`, sem efeito sobre as partes |
| D13 | prioridade inicial: graves → Alta; demais → Normal; Crítica só pelo moderador; indicadores agregados | `network_report_priority`, `moderation_set_priority`, `moderation_indicators` |

## 3. Estruturas

Todas são privadas: RLS ligada, sem políticas e sem privilégios. O acesso é só por funções.

| Tabela | Conteúdo |
|---|---|
| `network_moderator` | usuário, `can_identify_reporters` (autorização adicional, D8), quem concedeu, quando |
| `network_moderator_event` | GRANT/REVOKE, quem, a quem, motivo (10–500 caracteres) |
| `network_case` | denunciado (`SET NULL`), estado `OPEN`/`IN_REVIEW`/`CLOSED`, prioridade (`CRITICAL`/`HIGH`/`NORMAL`, manual ou não), datas, motivo do encerramento (`NO_ACTION`/`EXPIRED`) |
| `network_report` | caso, denunciante e denunciado (`SET NULL`), chave, alvo, contexto, categoria, descrição, mensagem e conversa (sem FK), contexto em jsonb (relação, data, carta, apelido no momento), estado, datas |
| `network_report_evidence` | até 6 linhas por denúncia: posição 0 = denunciada, papel (`REPORTER`/`REPORTED`), texto, data; FK só para a denúncia |
| `network_case_note` | anotações do moderador |
| `network_moderation_access` | toda consulta de conteúdo e toda ação: moderador, caso (**sem FK**: sobrevive à purga do caso), denúncia, tipo, justificativa |

### 3.1 Funções

| Grupo | Funções | Proteção |
|---|---|---|
| Internas | `network_report_priority`, `network_is_moderator`, `network_report_create`, `network_moderation_log`, `network_report_purge` | fechadas |
| Colecionador | `report_collector`, `report_message`, `list_my_reports` | `SECURITY DEFINER`, `search_path` vazio, só `authenticated` |
| Moderador | `moderation_whoami`, `moderation_list_cases`, `moderation_get_case`, `moderation_start_review`, `moderation_set_priority`, `moderation_get_evidence`, `moderation_reveal_reporter`, `moderation_add_note`, `moderation_close_case`, `moderation_indicators` | idem; cada uma exige `network_moderator` |
| Administração | `admin_grant_network_moderator`, `admin_revoke_network_moderator` | exigem `admin_user` e recusam a autoconcessão |

A 5427 **não substitui** nenhuma função homologada.

## 4. Evidências

| Situação | Comportamento |
|---|---|
| Denúncia de mensagem | só mensagem **recebida** e legível agora: conversa da conexão informada; quem bloqueou lê por 30 dias; quem foi bloqueado não lê; respeita "apagar para mim" e os 12 meses |
| Conteúdo copiado | a mensagem e até 5 anteriores da mesma conversa, por papel, em ordem |
| Fora da cópia | posteriores, outras conversas, mensagens apagadas para si |
| Denúncia de colecionador | sem mensagens; só relação, data, carta em comum e apelido no momento |
| Bloqueios (de qualquer lado, mútuos) | não afetam evidências já copiadas |
| Fim da conversa e purga da 5425 | idem |
| Exclusão de qualquer conta | idem; as identidades viram nulas, e as evidências guardam papéis, nunca ids |
| Saída da base | só pela purga do caso: 180 dias depois do encerramento |

## 5. Antiabuso (D10) — política adotada

- **Repetições:**
  - reenvio com a mesma chave devolve a mesma denúncia;
  - a mesma mensagem denunciada pelo mesmo denunciante devolve a existente;
  - o mesmo colecionador com denúncia ainda aberta devolve a existente.

  Nada disso gera erro nem cópia nova.
- **Limites** (corrigidos na `AUDIT-CORRECTION-01`; contados só sobre as denúncias do próprio denunciante nas últimas 24 h):

  | Faixa do total em 24 h | Categoria comum (ofensivo, spam, outros) | Categoria grave (assédio e ameaças, fraude, dados pessoais) |
  |---|---|---|
  | 0–29 | recebida até **10** comuns | recebida (fora do limite comum) |
  | 30–49 (teto geral atingido) | recusada | recebida só como **situação nova**: pessoa que este denunciante ainda não denunciou como grave nas 24 h |
  | 50 ou mais (teto absoluto) | recusada | recusada |

- **Por que esse desenho:**
  - um relato grave nunca é barrado pelo limite comum, nem pelo teto geral quando se trata de outra pessoa;
  - nenhum envio passa de 50 por 24 h, o que protege a disponibilidade.
- **Recusa:** sempre `LIMIT`, igual para todos. A mensagem indica o suporte por e-mail para o que for urgente, e a recusa não tem nenhum efeito sobre a conta.
- **Vínculo legítimo:** só referências do próprio denunciante.
  - "Sem vínculo", "inexistente", "própria" e "sem leitura" recebem a mesma resposta (`NOT_FOUND`).
  - A resposta não depende de bloqueio, pausa ou saída, o que impede usar a denúncia para sondar.
- **Sem sanção automática a denunciantes:** a identificação excepcional mostra o volume de denúncias do denunciante em 90 dias, só para análise humana.
- **Custo operacional:**
  - **Banco:** no pior caso, 50 denúncias e 300 linhas de evidência por denunciante por dia. A contagem usa o índice `(reporter_id, created_at desc)` e lê no máximo 50 linhas.
  - **Moderação:** quem atinge a exceção grave tem, por construção, 30 ou mais denúncias em 24 h. Esse volume aparece na fila (várias denúncias, vários casos) e, com autorização adicional, na identificação excepcional (volume em 90 dias). Nenhuma decisão é automática, então a análise de volume anômalo é trabalho humano da moderação.
  - **Suporte:** acima do teto absoluto, o único canal é o e-mail de suporte.

## 6. Acesso administrativo (D7, D8, D12)

| Etapa | O que exige | O que mostra |
|---|---|---|
| Fila | papel de moderador | caso opaco, estado, prioridade, categorias, contagens, datas; **nenhum** texto ou apelido |
| Abrir caso | justificativa (10–500 caracteres), registrada | denúncias com "Denunciante N", categoria, descrição, estado, quantidade de evidências; apelido do denunciado; anotações; **sem** mensagens nem ids |
| Ver evidência | caso **em apuração** + denúncia **desse** caso + justificativa, registrada antes do retorno | só a evidência daquela denúncia |
| Identificar denunciante | `can_identify_reporters`, concedido à parte pelo administrador + caso em apuração + justificativa, registrada | apelido da Rede (nunca o id) e volume em 90 dias |
| Anotar, priorizar, encerrar sem ação | registrado | — |

- O moderador **não** lê conversas, mensagens nem tabelas, e não há busca por conteúdo.
- A auditoria não pode ser alterada nem apagada por moderadores: nenhuma função faz isso, e a tabela não tem privilégios. Só a purga de 24 meses remove registros.
- **Menu** (`AUDIT-CORRECTION-01`): "Moderação da Rede" aparece para quem tem o papel (`moderatorOnly`), sem depender de ser administrador.
  - Para um moderador sem administração, a seção Usuários mostra só esse item e entra direto nele; "Lista de usuários" e as demais seções administrativas continuam ocultas.
  - Um administrador sem o papel não vê o item.
  - O papel vem de `moderation_whoami` (lido uma vez por requisição) e decide só o que mostrar; a página e cada `moderation_*` conferem o papel no banco.

## 7. Interface

- **"Denunciar":**
  - em cada mensagem recebida (ícone discreto);
  - no rodapé da conversa;
  - em Conexões e em Solicitações (enquanto o outro tem apelido);
  - nas Oportunidades.
- **Diálogo:** 6 categorias, descrição opcional (contador até 500) e aviso sobre a cópia e o sigilo, sem prometer anonimato absoluto nem resposta imediata. Depois do envio, oferece "Bloquear" como ação separada.
- **Configurações → Rede → Minhas denúncias:** Recebida / Em análise / Concluída.
- **Área administrativa:** `/usuarios/moderacao` (item "Moderação da Rede"). O banco confere o papel; sem papel, a página só informa.
- **Arquivos:**
  - `web/lib/conexao/reporting-core.ts` (+ testes);
  - `web/app/conexao-inteligente/denuncias/actions.ts`;
  - `web/app/usuarios/moderacao/{actions.ts,page.tsx}`;
  - `web/components/conexao/report-action.tsx`;
  - `web/components/configuracoes/my-reports-section.tsx`;
  - `web/components/usuarios/moderation-queue.tsx`;
  - integrações em `conversation-thread.tsx`, `requests-view.tsx`, `opportunities-view.tsx`, `configuracoes/page.tsx`, `nav-config.ts`, `conversations.module.css`.

## 8. Harness 5914 (preparado, NÃO executado)

**Moldura:**
- a mesma do 5905/5909–5913;
- precheck: 5426 e 5427 presentes, descoberta e conversas fechadas, `WISHLIST_MATCHING` não publicado, as 7 tabelas vazias;
- sentinela **`C3DOK`/`C3DNO`**;
- **PASS** = 28/28 + GATE + trava intacta + ≤ 60 s + `C3DOK`.

**Fixtures:**
- 9 usuários efêmeros, entre eles um administrador e um moderador de **fixture**. O moderador é concedido **pela pública**, nunca por insert direto;
- exclusões de conta só de fixture, com o inventário removido antes;
- resíduo conferido em 25 contagens.

| # | Critério (§5 do pedido) | Verificações |
|---|---|---|
| 1, 4, 6 | mensagem recebida; alvo + até 5 anteriores; sem posteriores | R1.1 (O1.4) |
| 2 | própria mensagem recusada | R1.2 |
| 3 | denúncia de colecionador | R1.4 |
| 5 | apagadas para si excluídas | R1.3 |
| 7 | após bloqueio | B1.1 |
| 8 | bloqueio mútuo | B1.2 |
| 9, 10 | encerramento e purga original | E1.1 |
| 11 | exclusão e anonimização de conta | E1.2 |
| 12 | duplicada e idempotência | R1.5 |
| 13 | limites | R1.6, R1.7 |
| 14 | isolamento | R1.7, R1.8, 0.2 |
| 15 | identidade do denunciante | O1.3, U1.1 |
| 16 | papel segregado | O1.1 |
| 17 | registro de acesso a evidência | O1.4 |
| 18 | registros inalteráveis | O1.6 |
| 19 | identificação excepcional | O1.7 |
| 20 | só casos autorizados | O1.4, O1.5 |
| 21 | sem consulta geral às conversas | O1.5, O1.2 |
| 22 | retenção e purga | P1.1 |
| 23 | nenhuma sanção automática | O1.9 (denunciado), R1.7 (denunciante) |
| 24 | regressão (51 corpos vigentes da 5422–5426, 3 retenções) | G1.1 |
| 25 | sem resíduo | 99.1 |
| — | estrutura, fixture, anotação, prioridade, indicadores | 0.1, F.1, O1.8 |

## 9. Verificações locais (2026-12-13)

| Verificação | Resultado |
|---|---|
| `python -B build_ci03c2a.py` | determinístico; recusa cópias canônicas 5422–5426 divergentes ou md5 divergentes no harness |
| `python -B static_check_ci03c2a.py` | **PASS**: modelo de evidência e antiabuso PASS; harness PASS (28, 26 grupos); **55/55 mutações** |
| `tsc --noEmit` | PASS |
| ESLint (`app/conexao-inteligente`, `app/configuracoes`, `app/usuarios`, `lib/conexao`, `components/conexao`, `components/configuracoes`, `components/usuarios`, `components/app-shell`) | PASS |
| Testes Node | `reporting-core` 6/6, `nav-visibility` 4/4; existentes 4 + 6 + 6 + 27 + 11 + 5 |
| PostgreSQL | **não executado** |
| Build e inspeção visual | pendentes na máquina do proprietário |

## 10. Execução auditável e recuperação

**Execução** (cada passo com autorização expressa):
1. `CI03C2A_MANIFEST.txt`: PRE → 5427 → POST.
2. `CI03C2A_HARNESS_MANIFEST.txt`: POST → RUN. O STOP é previsto; PASS só com `C3DOK`.
3. `CI03C2A_HARNESS_AFTER_MANIFEST.txt`: POST.

**Rollback** (`CI03C2A_ROLLBACK_MANIFEST.txt`: POST → GUARDA → ROLLBACK → PRE):
- só é admissível na janela **sem dados**: nenhuma denúncia, caso, evidência, anotação, auditoria, moderador ou evento de papel;
- a guarda para o executor antes da escrita;
- o próprio rollback trava as 7 tabelas e recusa antes de qualquer efeito.

Depois de qualquer uso real, a recuperação é por **correção progressiva** (nova migration), nunca por rollback destrutivo. Mesmo princípio da CI-03c-1.

## 11. Riscos residuais

- **Sem execução:** a sintaxe e o comportamento só serão provados no harness 5914.
- **Concorrência:** as travas por denunciante (`ci03c2-report:`) e por denunciado (`ci03c2-case:`) são provadas só estaticamente.
- **Identidade dedutível:** numa conversa entre duas pessoas, o denunciado pode deduzir o denunciante. O texto da interface diz isso, sem prometer anonimato.
- **Moderador único:** com uma só pessoa, quem decide é quem apura. A revisão (Q4) é da CI-03c-2b.
- **Volume anômalo de denúncias graves:** um denunciante pode enviar até 50 por dia contra pessoas diferentes. Contra quem já denunciou como grave, novas mensagens acima de 30 por dia vão só por e-mail. O controle é humano (§5).
- **Contexto copiado:** a cópia inclui mensagens do próprio denunciante (contexto proporcional). A Política já descreve isso.
- **Retenção transitória:** o caso sem encerramento por 365 dias expira sem efeito. Depende de a operação manter a fila em dia.

## 12. `CI-03c-2a-AUDIT-CORRECTION-01` (2026-12-13)

**Achado bloqueante (D10).** A versão anterior aplicava o teto de 30 por 24 h a **todas** as categorias. Quem chegasse a 30 por qualquer motivo ficava sem nenhum canal na Rede para uma situação grave nova, o que contraria a decisão D10.

**Correção na 5427** (só em `network_report_create`):
- A política do §5 passa a ter três tetos: o limite comum (10), o teto geral (30) e o teto absoluto (50).
- Acima do teto geral, uma denúncia grave ainda é recebida quando é contra uma pessoa nova.
- A ordem de avaliação fica assim: idempotência e duplicidade, depois a contagem única e então a recusa `LIMIT` uniforme.
- Nenhuma tabela, índice, privilégio ou outra função mudou. O PRE, a guarda e o rollback continuam com o mesmo hash; o POST mudou só pelo md5 do corpo.

**Harness 5914 (28 verificações):**
- **R1.7** foi reescrita para cobrir:
  - a comum recusada no teto geral;
  - a grave contra uma pessoa nova recebida;
  - a repetida devolvida sem duplicar;
  - a mesma pessoa recusada;
  - 49 recebida e 50 recusada (teto absoluto), com contagem final exata de 50;
  - outro denunciante não limitado;
  - nenhum caso, bloqueio ou mudança de participação contra o denunciante.
- **R1.8** é nova e mantém as provas de isolamento entre contas que antes estavam em R1.7.
- A moldura, as sentinelas `C3DOK`/`C3DNO` e o abortamento intencional não mudaram.

**Navegação:**
- O item tem a marca `moderatorOnly`, e as regras puras ficaram em `components/app-shell/nav-visibility.ts`.
- O papel vem de `lib/conexao/moderation-access.ts`.
- O papel é repassado em `AppShell`, `Sidebar`, `Header`, `PrimaryRail`, `SecondaryPanel` e `MobileNav`, sem mudança visual.

**Teste de outra etapa ajustado:** o teste textual da CI-04a em `opportunities-core.test.ts` passou a procurar a regra da Rede no novo arquivo. A regra é a mesma; o comportamento da CI-04a não mudou.

**Verificações:** static check PASS (55/55 mutações); tsc, ESLint e testes Node conforme o §9. Nada foi executado no PostgreSQL.

## 13. Homologação LIVE e encerramento (`CI-03c-2a-LIVE-CLOSEOUT-01`)

| Etapa | Run | Resultado |
|---|---|---|
| PRE → 5427 → POST (`CI03C2A_MANIFEST.txt`) | `run-20261211T235435Z` | PASS, exit 0, PASS |
| Harness 5914 (`CI03C2A_HARNESS_MANIFEST.txt`) | `run-20261211T235611Z` | `C3DOK`, `MS_C3D APROVADO`, 28/28, 0 falhas, `gate = PASS`, `trap_intact`, 1.563 ms, aborto intencional |
| Conferência final (`CI03C2A_HARNESS_AFTER_MANIFEST.txt`) | `run-20261211T235739Z` | POST PASS |

**Conferência final:**
- Todos os indicadores `true`:
  - aplicada;
  - corpos conferem;
  - agendamento;
  - tabelas privadas;
  - tabelas vazias (sem resíduo do ensaio);
  - evidências sem cascata de conta;
  - internas fechadas;
  - públicas só para `authenticated`;
  - definer só nas públicas;
  - `search_path` vazio;
  - sem sobrecarga;
  - descoberta fechada;
  - conversas fechadas;
  - `WISHLIST_MATCHING` não publicado.
- **Assinaturas:**
  - funções `3d96a92529629e0865d521261704906d`;
  - ACL `983c04d9de599bbc38c593267e407d94`;
  - tabelas `9bc3d8100dd9b43498487e538e0683e2`.

**Cópia canônica:** `database/schema/5427_create_reports_and_moderation.sql`, byte a byte, sha256 `7c448763ac41e6ce9a3edb6f7c9b9cfe1f8768e2267409cb4e4d94339b414115`. As 5422–5426 continuam idênticas às homologadas.

**Nenhum moderador foi designado:** a concessão é decisão do proprietário, por `admin_grant_network_moderator` e com motivo registrado.

**Recuperação:** o rollback destrutivo (§10) só é admissível na janela sem dados, comprovada pela guarda e reconferida na transação. Depois de qualquer uso real, a recuperação preserva denúncias, evidências e auditoria, por migration corretiva.

**Homologado nesta etapa (2a):**
- denúncia de mensagem recebida e de colecionador, nas 6 categorias;
- cópia da mensagem e de até 5 anteriores, preservada diante de bloqueio, encerramento, purga e exclusão de conta;
- proteção da identidade do denunciante, sem promessa de anonimato absoluto;
- denúncias e casos separados;
- papel `network_moderator` independente;
- consulta de evidência justificada e auditada;
- D10 corrigida (10, 30 e 50 por 24 h);
- retenção de 180 dias após o encerramento, com a regra transitória de 365 dias;
- interface com Minhas denúncias e fila de moderação.

**Pendente na CI-03c-2b (nada implementado):** advertência, suspensão de 7 e de 30 dias, cautelar, encerramento de participação, revisão em 15 dias, notificações ao denunciado, reincidência e retenção administrativa consolidada.

**Pendente para o piloto:**
- abertura aos usuários (descoberta e conversas continuam fechadas);
- designação de moderador;
- confirmação de que o canal `suporte@mmkyu.com.br` funciona (canal das situações graves acima dos limites automáticos);
- concorrência real entre sessões;
- desempenho com volume representativo;
- build e inspeção visual na máquina do proprietário;
- validação jurídica e publicação única de Termos e Política, cobrindo CI-03a, CI-03b, CI-03c-1, CI-03c-2a e CI-03c-2b. Pontos a validar:
  - retenção de 180 dias das evidências;
  - registros administrativos por 24 meses;
  - regra transitória de casos;
  - preservação após exclusão de conta;
  - acesso excepcional às evidências;
  - regras de denúncia, decisão e recurso.

