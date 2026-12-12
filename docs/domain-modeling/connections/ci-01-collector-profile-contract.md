# Conexão Inteligente — CI-01: Perfil do Colecionador, Localização e Privacidade

| Campo | Valor |
|---|---|
| **Documento** | Contrato funcional da fundação da Conexão Inteligente (Etapa 4) e diretrizes de UX |
| **Arquivo** | `docs/domain-modeling/connections/ci-01-collector-profile-contract.md` |
| **Versão** | 0.78 |
| **Status** | **CI-01A — HOMOLOGADO E CONCLUÍDO (2026-12-05, `CI-01A-CLOSEOUT-01`).** Direção funcional, CI-01-R01 (P0), D-01, D-02, D-04 (bairro obrigatório) e D-05 (CEP completo obrigatório) APROVADOS. Estrutura implantada no LIVE (5407/5408), aplicação homologada funcional e visualmente pelo proprietário e código publicado no repositório (§12, §12.1). Sem deploy público da nova interface nesta rodada. **Próximo: CI-01B.** Demais decisões conforme a matriz §10. |
| **Rodadas** | `CI-01-PROFILE-DISCOVERY` (v0.1) · `CI-01-CONTRACT-UX-CONSOLIDATION-01` (v0.2) · `CI-01A-IMPLEMENTATION-01` (v0.3) · `CI-01A-VALIDATION-01` (v0.4) · `CI-01A-FUNCTIONAL-ACCEPTANCE-01` (v0.5) · `CI-01A-PROFILE-UX-REFINEMENT-01` · `CI-01A-CLOSEOUT-01` (v0.6) · `CI-01B-SETTINGS-UX-01` (v0.7) · `CI-01B-FOUNDATION-01` (v0.8, proposta) · `CI-01B-1-FOUNDATION-IMPLEMENTATION-01` (v0.9) · `CI-01B-1-PREDEPLOY-CORRECTION-01` (v0.10) · `CI-01B-1-CLOSEOUT-AND-PUBLISH-01` (v0.11), 2026-12-05 · `CI-01B-2-GEOREFERENCING-01` (v0.12) · `CI-01B-2-IBGE-COVERAGE-CORRECTION-01` (v0.13) · `CI-01B-2-PREDEPLOY-CORRECTION-01` (v0.14) · `CI-01B-2-ROLLING-WINDOW-CORRECTION-01` (v0.15) · `CI-01B-2-GATE1-PREPARATION-01` (v0.16) · `CI-01B-2-GATE5A-INACTIVE-WEB-RELEASE-01` (v0.17), 2026-12-06 |
| **Autoridade preservada** | C-53/C-54 (Availability), C-158/C-174/C-217 (privacidade da Lista de desejos), C-218 (fronteira CI-N1/CI-N2), C-101 (sem marketplace/pagamentos), V1-16 (condição física), ADR-020 (`user_profile` separado de `auth.users`), V1-12 (compartilhamento por convite de username) |
| **Fora de escopo** | Comunidades, marketplace, pagamentos, intermediação, GPS, endereço completo, busca pública de usuários. *(Até a v0.53 também "chat interno" e "mecanismo de matching": substituído na v0.54 — chat obrigatório na V1 e matching especificado no §21.)* |
| **Relacionados** | `ROADMAP.md` (Etapa 4), `domain-modeling/collections/concept-decisions.md`, `domain-modeling/collections/wishlist-product-contract.md`, `05d-colecoes-e-usuarios.md`, `domain-modeling/dashboard/dashboard-product-contract.md` §43 |

Rótulos: **APROVADO** (decisão expressa do proprietário) · **RECOMENDADO** (proposta do agente, ainda não aprovada) · **PENDENTE** (exige decisão).

---

## 1. Diagnóstico do cadastro atual (verificado no repositório, 2026-12-05)

| Capacidade | Estado | Evidência |
|---|---|---|
| Cadastro | E-mail, senha (mín. 6), **username** (3–20, `[a-z0-9_]`, imutável) e **display_name** (1–60) | `components/auth/signup-form.tsx`; `1020` `handle_new_user` revalida os metadados |
| Perfil | Só `username`, `display_name`, `avatar_path`; edição de nome e foto | `1000`; `app/perfil` |
| Leitura do perfil | **Somente o próprio usuário** (`user_profile_select_own`) | `1003` |
| Configurações / preferências | **Inexistente** — `/configuracoes` é "em breve" | `app/configuracoes/page.tsx` |
| Localização | **Inexistente** | schema `1000`–`1070` |
| Idade / menores | **Inexistente** | idem |
| Termos, política de privacidade, consentimentos | **Inexistentes** no produto | sem rota nem tabela |
| Exclusão de conta pelo titular | **Inexistente** (só cascata técnica de `auth.users`) | sem RPC nem tela |
| Inventário físico | Exemplar com variante, idioma, inventário, local e **condição** (V1-16) | `5010`, `5023`, `5361` |
| Repetidas | **Leitura derivada** (exemplares − diferentes por variante + idioma) no relatório "Cartas repetidas" | `reports-product-contract.md` R1-B |
| Disponibilidade (C-53) | **Conceito aprovado, não modelado** | C-53, C-218 |
| Lista de desejos | Variante + idioma opcional; **privada** (C-217) | `5345` |
| Compartilhamento | Coleções com membros VIEWER/EDITOR por convite de username; PRIVATE/PUBLIC | `5300`–`5331`, V1-13 |
| Comunicação entre usuários | **Inexistente** | — |
| Notificações | **Inexistentes** (só convites pendentes de coleção) | `5309` |

**Lacunas (L1–L11):** localização (L1); adesão e consentimentos (L2); apelido e exibição (L3); disponibilidade por exemplar (L4); consentimento da Lista de desejos (L5); solicitação de contato (L6); bloqueio e denúncia (L7); notificações (L8); maioridade (L9); termos, política e exclusão de conta (L10); Configurações (L11).

## 2. Modelo do Perfil do Colecionador

Três camadas com fronteiras próprias de acesso (D-01):

1. **Perfil da conta** (existente, sem mudança): username, nome de exibição, foto.
2. **Localização do colecionador** (nova, **privada**): país, estado, município, bairro e CEP (obrigatórios desde a v0.3). Só o titular lê o dado; nenhuma leitura de terceiros a devolve.
3. **Participação na rede** (nova, opt-in): adesão, apelido da rede, alcance, consentimentos, maioridade, preferências de contato e notificação.

Proximidade é sempre **derivada no servidor** e exposta só como faixa ("no seu bairro", "na sua cidade", "na sua região", "no seu estado").

### 2.1 Campos

| Campo | Para aderir | Regra | Estado |
|---|---|---|---|
| País | Obrigatório | Brasil na V1 (D-02); país mantido no dado para expansão | **APROVADO** |
| Estado (UF) | Obrigatório | Lista fechada | **APROVADO** |
| Município | Obrigatório | Lista fechada (código IBGE), nunca texto livre | **APROVADO** |
| Bairro | **Obrigatório** (revisado, D-04) | Texto normalizado e validado; nomes parecidos não são tratados como a mesma região | **APROVADO** |
| CEP | **Obrigatório** (revisado, D-05) | 8 dígitos, exibido `00000-000`, privado, nunca exibido a terceiros; conferência geográfica quando houver referência confiável | **APROVADO** |
| Rua, número, GPS | **Proibido na V1** | — | **APROVADO** |
| Região de referência | Derivada | Região geográfica imediata do município (IBGE) | RECOMENDADO |
| Adesão à rede | Ato explícito em Configurações | Começa desligada | **APROVADO** (CI-01-R01) |
| Maioridade | Declaração explícita | D-06 | **APROVADO** (18+, declaração com data e versão) |
| Termos da rede (versão) | Aceite explícito | D-13 | **APROVADO** (publicados e versionados antes da abertura) |
| Apelido da rede | Obrigatório | Exclusivo da rede, único, 3–24 caracteres, independente do username (D-17, §15.2) | **APROVADO** |
| Uso da Lista de desejos | Consentimento separado | Desligado por padrão (C-217) | **APROVADO** (permissão separada) |
| Mostrar bairro | Opcional | Desligado por padrão | RECOMENDADO |
| Alcance | Obrigatório | Bairro · cidade · região · estado; padrão cidade (D-03) | **APROVADO** |

**Sobre o CEP (revisado em 2026-12-05, D-05):** o CEP completo de 8 dígitos passa a ser obrigatório, substituindo expressamente a exclusão do CEP prevista na v0.2. É privado, nunca exibido a outros colecionadores e não substitui o município como unidade de proximidade.

## 3. CI-01-R01 — Participação voluntária na Rede de Conexão Inteligente (P0, **APROVADO**)

1. A participação começa **desligada**.
2. O usuário a ativa em **Configurações**, depois de atender aos requisitos de adesão (§3.2).
3. Desativar remove imediatamente a elegibilidade para novas buscas de outros colecionadores.
4. O usuário desativado deixa de receber novas recomendações e notificações proativas da rede.
5. A desativação impede novas solicitações de contato (enviar e receber).
6. A reativação respeita as preferências e autorizações vigentes; autorização revogada exige novo consentimento.
7. A desativação **nunca** apaga cartas, coleções, inventário ou Lista de desejos.
8. O uso convencional do MMKYU Collector é independente da participação na rede.

### 3.1 Pausa × saída (o contrato v0.1 já previa os dois conceitos)

| | **Pausar** (suspensão temporária) | **Sair da rede** (saída definitiva) |
|---|---|---|
| Elegível em buscas / recomendações / notificações proativas | Não | Não |
| Novas solicitações (enviar e receber) | Bloqueadas | Bloqueadas |
| Solicitações **recebidas** pendentes | Permanecem; o titular pode aceitar ou recusar; expiram no prazo normal | Canceladas (o solicitante vê "não disponível", sem motivo) |
| Solicitações **enviadas** pendentes | Ocultas do destinatário e congeladas; voltam se reativar antes do prazo; senão expiram | Canceladas |
| Conexões aceitas | Mantidas | Encerradas: canais de contato deixam de ser exibidos para os dois lados (D-14) |
| Disponibilidade dos exemplares | Preservada, invisível à rede | Preservada como atributo do exemplar, invisível à rede (C-53 independe da rede) |
| Localização | Mantida | **Mantida** no perfil, privada e editável; só o uso pela rede é revogado (D-07, revisado) |
| Consentimentos | Mantidos | Revogados e registrados |
| Reativar | Um toque, se termos e consentimentos vigentes | Refaz a adesão completa |

Status das regras de pendentes e conexões: **APROVADO** (D-14, §15.1), com o ajuste de que, na pausa, pendentes não avançam até a retomada; efeito a partir do CI-03.

### 3.2 Requisitos para ativar

Localização mínima (país, UF, município); apelido; maioridade declarada (D-06); termos da rede aceitos (D-13); pré-requisitos jurídicos disponíveis no produto (D-13). Enquanto algum faltar, o interruptor fica desabilitado e a tela lista o que falta.

## 4. Disponibilidade por exemplar (**APROVADO** nas regras 1–4)

1. Participar da rede **não** disponibiliza nenhuma carta.
2. Disponibilidade é autorizada **por exemplar**, pelo titular.
3. Repetidas geram **sugestões** ao titular ("você tem 3 cópias de X; disponibilizar 2?"); nunca publicação automática.
4. Exemplares indisponíveis, protegidos ou não autorizados nunca aparecem em oportunidades.
5. Estados propostos (C-53, não enum definitivo): **não oferecido** (padrão) · **disponível para troca** · **reservado** (fora das oportunidades). RECOMENDADO.
6. **Protegido** = exemplar marcado pelo titular como "não negociável", ou condição temporária que o retira (reservado). Alocação em coleção não protege por si (C-54), mas a UI avisa ao disponibilizar exemplar alocado ou fixado em bolso (D-15). RECOMENDADO.
7. Exemplar que sai do inventário perde a disponibilidade na mesma operação.
8. Preservados: inventário, alocação, completude (C-54), variante, idioma e condição física (V1-16). A oportunidade mostra variante, idioma e condição do exemplar.

## 5. Visibilidade, consentimento e privacidade

### 5.1 Quem aparece

Só participante com adesão ativa, não pausado, maioridade declarada, termos vigentes, localização mínima, sem bloqueio em qualquer sentido e dentro do alcance escolhido **pelos dois** (vale o menor).

### 5.2 Antes da conexão

| Visível | Nunca visível antes da conexão |
|---|---|
| Apelido da rede; foto só se o titular permitir | Username, e-mail, nome de exibição |
| Faixa de proximidade (§5.4) | Bairro (salvo opção), CEP, distância numérica |
| Município/UF | Acervo, coleções, valores, Lista de desejos completa |
| Só a carta em comum (variante, idioma, condição) | Quantidade de exemplares; outros itens disponíveis |
| — | **Status online, "visto por último", horário de atividade** |

Depois do aceite: cada lado vê o canal de contato que o outro escolheu revelar (D-08). Acervo e desejos continuam privados.

### 5.3 Solicitações, bloqueio, denúncia

- Pedido só a partir de uma oportunidade; mensagem curta opcional por modelo, sem links nem dados de contato.
- Destinatário: aceitar, recusar (silenciosa) ou ignorar; expira em 14 dias; solicitante pode cancelar enquanto pendente.
- Uma pendente por par; nova ao mesmo usuário só 30 dias após recusa; teto diário (D-10). Operações idempotentes.
- Bloqueio: imediato, bilateral, cancela pendências e encerra conexão, sem notificar o bloqueado, reversível pelo autor.
- Denúncia: motivo fechado + texto; fila administrativa mínima (D-11).

### 5.4 Proteção contra identificação indireta (RECOMENDADO, D-16)

- **Limiar k:** uma faixa só é exibida se houver ao menos **k participantes ativos** naquela área (proposta k = 5). Com menos, a faixa sobe de nível (bairro → cidade → região → estado). Bairro exige k no bairro **e** a opção ligada pelos dois lados.
- **Contagens agregadas** (ex.: "colecionadores na sua região") abaixo de k aparecem como "poucos"; acima, arredondadas.
- Sem distância numérica, sem ordenação que permita triangular (ordem por faixa, depois por relevância da carta), sem mapa.
- Sem status online ou atividade recente (a referência visual mostra presença; **não adotar**).
- Foto desligada por padrão na rede; apelido distinto do username recomendado.
- Limite de consultas por usuário para impedir enumeração.

### 5.5 Menores e LGPD

Rede só para maiores de 18 por declaração com data e versão (D-06); menores seguem usando o restante. Princípios aplicados: finalidade, necessidade (município, bairro e CEP obrigatórios (v0.3), sem rua, número ou coordenada), livre acesso, transparência (prévia "como os outros te veem"), segurança (nenhuma leitura direta por terceiros; acesso só por funções do servidor; RLS negando por padrão), consentimento granular, versionado e revogável, eliminação (saída revoga o uso da localização pela rede sem apagá-la — D-07; exclusão de conta — D-13).

## 6. Diretrizes de UX da Conexão Inteligente

### 6.1 Arquitetura

> **Revisado na v0.54 (2026-12-08):** a navegação do módulo passa a ser o item principal expansível "Conexão Inteligente" (Oportunidades, Solicitações, Conversas, até cinco conversas recentes e "Ver todas"), com chat interno após conexão aceita — ver §21.6–21.7. O texto abaixo é o registro original.

Três áreas na V1, numa navegação própria do módulo:

| Área | Responde | Conteúdo |
|---|---|---|
| **Oportunidades** (entrada padrão) | Qual carta encontrei? Quem disponibilizou? Quão perto? Posso pedir contato? | Correspondências entre a minha Lista de desejos e exemplares disponibilizados; ordem: carta exata (variante + idioma) → proximidade → reciprocidade → recência |
| **Solicitações** (com contador) | O que está esperando por mim ou pelo outro? | Abas Recebidas / Enviadas; estados pendente, aceita, recusada, expirada, cancelada |
| **Minhas conexões** | Com quem já posso falar e como? | Conexões aceitas, carta de origem, canal autorizado, encerrar/bloquear |

Configurações da rede ficam em **Configurações** (CI-01-R01), com atalho no módulo.

### 6.2 Direção visual (inspirada na referência do proprietário, sem cópia)

Da referência: tema escuro sofisticado, navegação compacta à esquerda com contador de pendências, faixa horizontal de destaques no topo, lista com avatar + título + linha de contexto + horário, busca no topo da lista.

Adaptação MMKYU:

- **A carta é a protagonista**, não a pessoa nem a conversa: a faixa de destaques mostra **cartas encontradas** (arte da carta), não avatares; cada linha começa pela miniatura da carta, depois apelido e faixa de proximidade, e termina na ação "Solicitar contato".
- Navegação escura nos dois temas (Design System MMKYU); workspace off-white no claro e preto profundo no escuro; dourado só para CTA, seleção e contador.
- Sem indicador de presença online; horários relativos só em Solicitações.
- Filtros: proximidade, idioma, condição, Card Set; busca por carta.
- Comunidades e chat da referência **não** entram na V1. *(SUBSTITUÍDO na v0.54: o chat interno entra na V1, só após conexão aceita, §21.6; comunidades continuam fora.)*

### 6.3 Responsividade, acessibilidade e estados

- **Desktop:** navegação lateral + lista + painel de detalhe da oportunidade. **Tablet:** navegação recolhida em ícones + lista; detalhe em painel sobreposto. **Mobile:** abas segmentadas no topo (Oportunidades · Solicitações · Conexões), lista em cartões com a carta à esquerda; detalhe em tela própria.
- Teclado completo, foco visível, contador anunciado a leitores de tela, alvos ≥ 44 px, `prefers-reduced-motion`, contraste AA nos dois temas; estado nunca só por cor.
- **Estados obrigatórios:**
  - Não aderiu: explica o valor, mostra o que fica privado e leva a Configurações; nenhuma oportunidade real exibida.
  - Aderiu sem Lista de desejos (ou sem consentimento de uso): convite para adicionar desejos / autorizar.
  - Sem oportunidades: sugere ampliar alcance, adicionar desejos ou disponibilizar repetidas.
  - Rede com poucos participantes: mensagem honesta ("a rede está crescendo na sua região"), contagem agregada sujeita ao limiar k, sem nomes.
  - Pausado: faixa no topo com "Retomar".
  - Carregando (skeleton com proporção da carta), erro com nova tentativa, parcial.

## 7. Jornada principal

1. **Configurações → Conexão Inteligente:** vê o que é a rede, o que outros veem e os requisitos; completa localização e apelido; declara maioridade; aceita termos; autoriza (ou não) o uso da Lista de desejos; **ativa**.
2. **Oportunidades:** "Charizard ex (PT, NM) — Treinador A, na sua cidade" → abre o detalhe → **Solicitar contato**.
3. **Solicitações (Enviadas):** pendente; o outro lado recebe em Recebidas e no contador.
4. Destinatário **aceita** → ambos veem em **Minhas conexões** o canal autorizado por cada um; a negociação acontece fora do MMKYU. *(SUBSTITUÍDO na v0.54: após o aceite, a conversa acontece no chat interno; nenhum canal pessoal é revelado automaticamente, §21.6. A troca em si continua combinada entre os participantes, sem intermediação.)*
5. Em qualquer momento: pausar, sair, bloquear, denunciar.

Paralelo: no Acervo e no relatório de repetidas, sugestão "disponibilizar cópias extras" (só com a rede ativa).

## 8. Premissas de elegibilidade para o matching (orientam dados; mecanismo não implementado)

| Condição | Dado |
|---|---|
| Os dois participam | Adesão ativa, não pausado, 18+, termos vigentes, sem bloqueio |
| Mesma região | Código IBGE do município + região derivada + bairro (opcional) + alcance dos dois + limiar k |
| Carta desejada | `card_wishlist_entry` do interessado **com consentimento de uso** |
| Compatibilidade | Mesma `card_variant`; idioma igual, ou desejo sem idioma = qualquer idioma; condição mínima opcional (D-12) |
| Disponível | Exemplar em "disponível para troca", não protegido, com inventário corrente |
| Exclusões | O próprio usuário; bloqueados; recusa há menos de 30 dias |

## 9. Critérios gerais (rede completa, CI-01B em diante)

Usuário sem adesão não ganha passo novo; adesão só por ato explícito; nada sensível de terceiros antes da conexão; A não lê nem altera dados de B (anon/autenticado/dono/outro/admin); pausa e saída com os efeitos da §3.1 na próxima leitura; bloqueio bilateral e imediato; consentimentos versionados; idempotência de solicitações; limiar k aplicado.

## 10. Matriz de decisões D-01 a D-16

| ID | Questão | Alternativas | Recomendação | Impacto na V1 / CI-01A | Estado |
|---|---|---|---|---|---|
| D-01 | Perfil da rede separado do perfil da conta? | (a) colunas novas em `user_profile`; (b) entidades próprias para localização e participação | (b) | Modelo do CI-01A | **APROVADA** (b) |
| D-02 | Países na V1 | (a) só Brasil; (b) multipaís desde já | (a), com país explícito no dado para expansão | Base de municípios do CI-01A | **APROVADA** (a) |
| D-03 | Faixas e alcance padrão | (a) bairro · cidade · região · estado, padrão cidade; (b) só cidade e estado | (a) | CI-01B (preferências); CI-01A só guarda o dado | **APROVADA** (a), §15.1 |
| D-04 | Formato do bairro | (a) texto livre normalizado; (b) lista fechada de bairros (sem base nacional oficial); (c) não coletar | (a) | Campo do CI-01A | **APROVADA, revisada: bairro OBRIGATÓRIO**, texto normalizado e validado; sem equivalência presumida entre nomes parecidos |
| D-05 | CEP | (a) não coletar; (b) 5 dígitos; (c) completo | — | Campo do CI-01A | **APROVADA, revisada: (c) CEP completo de 8 dígitos OBRIGATÓRIO**, privado, validado; substitui a recomendação (a) da v0.2 |
| D-06 | Menores | (a) rede só 18+ por declaração; (b) faixa etária com consentimento parental; (c) sem restrição | (a) | CI-01B | **APROVADA** (a), §15.1 |
| D-07 | Localização ao sair da rede | (a) apagar; (b) manter; (c) perguntar | (c) com padrão apagar | CI-01B | **APROVADA, revisada: (b) manter** no perfil; saída revoga só o uso pela rede (§15.1) |
| D-08 | Contato após aceite | (a) sem chat: cada lado escolhe o canal revelado (e-mail da conta, WhatsApp, outro); (b) mensagens no produto | (a) na V1 | CI-03 | **SUBSTITUÍDA (2026-12-08, v0.54) por D-22:** (b) chat interno obrigatório na V1; nenhum canal pessoal revelado automaticamente. *Registro original: RECOMENDADO (a), "não pressupor chat interno".* |
| D-09 | Notificação por e-mail | (a) só no produto na V1; (b) e-mail desde o início | (a) | CI-03 | RECOMENDADO |
| D-10 | Limites de solicitação | 1 pendente por par; 30 dias após recusa; teto diário (ex.: 20) | Como proposto | CI-03 | RECOMENDADO |
| D-11 | Moderação | (a) denúncia + fila administrativa mínima; (b) sem moderação | (a) | CI-03 | PENDENTE (política a definir) |
| D-12 | Condição mínima no desejo | (a) opcional, depois da CI-01; (b) já na V1 | (a) | CI-04 | RECOMENDADO |
| D-13 | Pré-requisitos jurídicos | Termos, política de privacidade e exclusão de conta antes de abrir a rede | Exigir antes do **CI-01B** (ativação), não do CI-01A | Gate da ativação | **APROVADA** (§15.1): publicados e versionados antes da abertura; canal operacional de exclusão; autoatendimento depois |
| D-14 | Pendentes e conexões na pausa e na saída | Regras da §3.1 | §3.1 | CI-01B/CI-03 | **APROVADA** (§15.1) |
| D-15 | "Protegido" | (a) marcação "não negociável" + reservado; (b) alocação em coleção protege automaticamente | (a) + aviso para alocado/fixado | CI-02 | **APROVADA** (§15.1), implementação no CI-02 |
| D-16 | Identificação indireta | Limiar k (proposta 5), sem presença online, sem distância numérica | Como §5.4 | CI-01B+ | **APROVADA como princípio** (§15.1); critérios quantitativos **definidos na v0.55**: D-26 (k = 5) e D-27 (exposição e consultas), §21.1 e §21.3. *(Na v0.54: "ainda pendentes; k = 5 é PROPOSTA".)* |

### 10.1 Aprovadas pelo proprietário (2026-12-05)

- Direção funcional do CI-01.
- **CI-01-R01** completo (§3), com a adesão em Configurações.
- Participar não disponibiliza cartas; disponibilidade por exemplar; repetidas só como sugestão; indisponíveis/protegidos/não autorizados fora das oportunidades (§4, regras 1–4).
- País, UF e município obrigatórios para a rede; bairro opcional (revisado em 2026-12-05: obrigatório, D-04); sem rua, número ou GPS na V1; localização privada; só faixa de proximidade; adesão explícita; permissão separada para a Lista de desejos; bloqueios e controles de contato.
- Três áreas da V1 (Oportunidades, Solicitações, Minhas conexões), sem chat interno pressuposto; referência visual como inspiração, carta antes da conversa.
- CI-01A = Perfil do Colecionador, Localização e Configurações.

### 10.1a Aprovadas na rodada CI-01A-IMPLEMENTATION-01 (2026-12-05)

- D-01 (entidades próprias), D-02 (Brasil na V1, expansão preservada), D-04 revisada (bairro obrigatório), D-05 revisada (CEP completo obrigatório). CI-01-R01 preservado: a adesão só existirá no CI-01B.

### 10.1b Decisões da Conexão Inteligente V1 (2026-12-08, v0.54)

Matriz completa em §21.1 (D-18 a D-30): aprovadas, propostas e pendentes, sem reabrir D-01 a D-17 além da substituição de D-08 por D-22.

### 10.2 Ainda pendentes

Atualizado em 2026-12-05 (CI-01B-1): D-03, D-06, D-07 (revisada), D-13, D-14, D-15, D-16 e D-17 **aprovadas** (§15.1). Seguem pendentes D-11 e recomendadas D-08–D-10 e D-12 (todas do CI-03/CI-04). *Atualização v0.54: D-08 substituída por D-22 (chat); demais decisões da Conexão Inteligente V1 no §21.1.*

## 11. CI-01A — escopo proposto (pronto para aprovação, NÃO autorizado)

**Nome:** Perfil do Colecionador — Localização e Configurações.

**Entra:**

1. **Base de referência de localização:** UFs e municípios brasileiros (código IBGE) e região geográfica imediata, carregados por staging e validação (dado externo não confiável), somente leitura para o cliente.
2. **Localização do colecionador** (entidade própria, D-01): país (Brasil), UF, município, bairro e CEP completo, todos obrigatórios para salvar; **só o titular** lê e grava; RLS negando por padrão; nenhuma leitura de terceiros, nenhuma função administrativa nova sobre esse dado.
3. **Meu perfil — seção "Onde você coleciona":** consultar, editar e limpar a localização; seleção UF → município com busca; CEP com máscara, conferência e sugestão; bairro; explicação de privacidade ("só você vê isto").
4. **Configurações funcional** (substitui o "em breve"): seções Conta (atalho para Meu perfil), Localização (resumo + editar), **Conexão Inteligente** (informativa).
5. **Apresentação da rede antes do CI-01B:** cartão "Rede de Conexão Inteligente — em breve" com o que será, o que ficará privado e a checklist de requisitos (localização ✓/pendente). **Nenhum interruptor ativável**, nenhum consentimento coletado, nenhum dado gravado sobre adesão.

**Não entra:** apelido da rede; adesão; consentimentos; maioridade; disponibilidade; oportunidades; solicitações; notificações; matching; qualquer exposição a terceiros; mudança no cadastro.

**Precondições:** D-01, D-02, D-04 e D-05 aprovadas (2026-12-05); implantação do SQL só com autorização específica (STD-005).

### 11.1 Critérios de aceite do CI-01A

1. Usuário sem localização usa todo o produto como hoje; nenhum passo obrigatório novo.
2. Município só por lista fechada coerente com a UF; bairro obrigatório, normalizado, 2–80 caracteres, com ao menos uma letra; CEP obrigatório de 8 dígitos, conferido com o município quando o serviço responde.
3. Titular consulta, edita e limpa a localização; feedback de sucesso e erro; estado preservado em falha.
4. Autorização provada por teste: anon nega; autenticado lê/grava só a própria linha; outro usuário não lê, não altera e não apaga; admin sem acesso pela API; base de municípios somente leitura.
5. Nenhuma leitura de cliente existente (coleções compartilhadas, públicas, Dashboard, relatórios) passa a devolver localização.
6. Gravação idempotente (repetir não duplica); uma localização por usuário.
7. Base de referência validada: 27 UFs, contagem de municípios conferida com a fonte, todo município ligado à sua UF e região imediata.
8. Configurações sem rota "em breve"; cartão da rede sem controle ativável e sem coleta de consentimento.
9. Desktop, tablet e mobile; claro e escuro; teclado e foco visível; leitores de tela anunciam erros; carregando, vazio e erro tratados.
10. Busca de município responde sem carregar a lista inteira no cliente (paginação ou busca no servidor).
11. Typecheck, testes, lint/build no Windows e advisors de segurança sem novos alertas.
12. Documentação no mesmo ciclo (`05d` ou documento físico da área, README do pacote, log).

## 12. CI-01A — implementação (CI-01A-IMPLEMENTATION-01 a CI-01A-CLOSEOUT-01, 2026-12-05)

**Estado: HOMOLOGADO E CONCLUÍDO (§12.1).** Os itens abaixo registram a solução final de cada rodada; onde dizem "proposta" ou "não executado", valem para o momento da rodada e foram superados pela implantação registrada em §12.1.

- **Banco (proposta):** `database/proposals/2026-12-05-ci-01a-collector-location/` — 5407 (referência IBGE: 27 UFs, 5.571 registros municipais, leitura só autenticada) e 5408 (`collector_location` sem acesso direto; `get/set/clear_my_collector_location` SECURITY DEFINER, só o titular). PRE/POST, validação 5902 em transação somente leitura, rollback, static check 63 + 10 mutações sem falhas. Detalhe e limitações no README do pacote.
- **Interface:** Meu perfil ganhou "Onde você coleciona" (vazio, resumo, edição, remoção com confirmação; país Brasil; estado; município com busca no servidor e teclado; CEP com máscara; bairro). O CEP consulta o ViaCEP no servidor: sugere estado, município e bairro só em campos vazios (com aviso); CEP inexistente ou de outro município bloqueia; serviço indisponível não bloqueia. Configurações deixou de ser "em breve": Conta, Localização e o cartão informativo da Rede de Conexão Inteligente, **sem controle de adesão e sem coleta de consentimento** (CI-01-R01 fica para o CI-01B).
- **Usuários existentes:** começam sem localização; nada é obrigatório; cadastro de conta inalterado; antes da implantação do SQL, a seção informa que o recurso ainda não está disponível e o restante da página funciona.
- **Privacidade:** nenhuma leitura existente (compartilhamento, Dashboard, relatórios, busca por username) passou a ler localização; CEP completo só aparece para o próprio titular.
- **Integridade geográfica (CI-01A-VALIDATION-01):** CEP com formato válido ≠ CEP confirmado. `collector_location.postal_code_status` (`UNVERIFIED` | `CONFIRMED`, com `postal_code_confirmed_at`): o titular — pela interface ou por chamada direta — só grava `UNVERIFIED`; mudar CEP ou município reinicia a conferência; `CONFIRMED` só por reconferência privilegiada no servidor (a criar antes do CI-01B). A Conexão Inteligente só pode usar equivalência por CEP/bairro com `CONFIRMED`; o município é declarado (lista fechada). A conferência pelo ViaCEP na interface continua (bloqueia CEP inexistente ou de outro município; indisponibilidade não bloqueia). Não cria dependência obrigatória do serviço nem nova operação.
- **Validação local (CI-01A-VALIDATION-01):** inspeção no navegador com o servidor de desenvolvimento do proprietário (desktop 1366, tablet 768, mobile 375; claro e escuro); consulta real ao ViaCEP pelo servidor local (encontrado, inexistente, de outro município); busca de município por teclado. Persistência não testada (SQL não implantado): resumo, Configurações com localização e busca de municípios foram exibidos com fixture local temporária, removida ao fim. Defeito corrigido: após um salvamento com erro, o React 19 reiniciava o formulário e o Estado voltava a "Selecione" com o valor interno preenchido (envio passou a ser manual).
- **Homologação funcional (CI-01A-FUNCTIONAL-ACCEPTANCE-01, conta do proprietário, LIVE):** cadastro real salvo (dados informados pelo proprietário; valores não registrados no repositório), mensagem de sucesso, leitura após recarregar, resumo e Configurações corretos; edição aberta com os valores atuais e salva (mesmos valores); remoção só exibida (confirmação), não executada; Dashboard sem dado de localização. **Decisão do proprietário:** o CEP passa a ser o primeiro campo e preenche estado e município automaticamente (e o bairro, se vazio ou se o município mudar); estado e município continuam corrigíveis, com aviso de divergência. Limitação: isolamento entre duas contas reais não provado pela interface (sem segunda identidade; coberto no banco pela 5902).
- **CI-01A-PROFILE-UX-REFINEMENT-01 (visual, sem mudança funcional):** Meu perfil reorganizado na linguagem do Dashboard V1 — cabeçalho expressivo, cartões "Identidade" (foto maior, nome e @username, campos) e "Onde você coleciona" (resumo em blocos de leitura rápida; formulário com CEP primeiro, preservado); duas colunas a partir de 1280 px, identidade em duas colunas internas entre 768 e 1279 px, uma coluna no mobile. Arquivos: `app/perfil/page.tsx`, `components/perfil/{profile.module.css, profile-card.tsx, perfil-form.tsx, avatar-uploader.tsx, collector-location-section.tsx}`. Ajuste final: cabeçalho canônico de Meu acervo/Meu progresso reutilizado (`acervo.module.css`: `.root`, `.hero`, título e lede), sem `max-width` próprio (largura útil integral); fio sob o cabeçalho com traço curto em `--primary`; luz de palco no nível da página com bordas dissolvidas por máscara (o `.stageGlow` recortado pelo cabeçalho baixo formava um retângulo visível). Homologado visualmente pelo proprietário (§12.1).
- **Dependências do CI-01B:** D-06 (maioridade) e D-13 (termos, política, exclusão de conta) antes da ativação; reconferência do CEP no servidor antes de usar a localização para proximidade; apelido e consentimentos.

### 12.1 Encerramento (CI-01A-CLOSEOUT-01, 2026-12-05)

**CI-01A — HOMOLOGADO E CONCLUÍDO.** Decisões definitivas do proprietário (não reabrir):

1. CI-01A — Onde você coleciona, homologado.
2. Nova página Meu perfil, homologada visualmente.
3. Cabeçalho canônico equivalente aos módulos atuais (Meu acervo, Meu progresso).
4. Conteúdo na largura útil da aplicação, sem margens laterais artificiais.
5. Cartões Identidade e Onde você coleciona.
6. País, estado, município, bairro e CEP obrigatórios para salvar a localização.
7. CEP como primeiro campo da edição.
8. Preenchimento automático dos demais campos pelo CEP, quando disponível.
9. Localização privada, sem exposição a outros usuários.
10. Cadastro geral da conta preservado.
11. Participação na Rede de Conexão Inteligente continua voluntária e ainda não implementada (CI-01B).

**Quatro marcos distintos:**

- **Implantação da estrutura no banco (LIVE).** Gate 1, execução `run-20261205T185410Z`: PRE PASS; 5407 exit=0; 5408 exit=0; POST PASS. Gate 2, execução `run-20261205T185734Z`: POST PASS; sentinela `C1AOK: 5902 PASS verificacoes=16`; transação revertida pela exceção intencional; nenhum rollback complementar necessário. Cópias canônicas de 5407 e 5408 em `database/schema/`, com bytes idênticos aos executados (sha256 `a6fc399f…79d2` e `5be6d006…ffd1e`, conferidos contra `CI01A_MANIFEST.txt`).
- **Implementação da aplicação.** Meu perfil (cabeçalho canônico, largura útil, cartões Identidade e Onde você coleciona) e Configurações (Conta, Localização, cartão informativo da Rede, sem adesão).
- **Homologação funcional e visual (proprietário).** Localização cadastrada pelo proprietário; persistência após recarregar; leitura em Meu perfil e Configurações; edição e salvamento; CEP e bairro validados; consulta real ao ViaCEP. Página Meu perfil aprovada: largura útil integral, cabeçalho canônico, cartões, responsividade inspecionada (1920/1366/1024/768/375, claro e escuro).
- **Publicação do código no repositório.** Commit `CI-01A-CLOSEOUT-01` em `main`. **Não houve deploy público da nova interface nesta rodada.**

**Limitações aceitas (registradas, não eliminadas):**

- não houve exclusão efetiva da localização real (remoção só exibida);
- a edição foi validada sem mudança efetiva dos valores;
- não houve teste entre duas sessões reais (isolamento coberto no banco pela 5902);
- a reconferência privilegiada do CEP (`CONFIRMED`) continua pendente para os próximos incrementos;
- a 5902 comprova os controles testados no banco, não todos os cenários possíveis de uso.

**Sequência da Etapa 4:** CI-01B (cadastro do colecionador, contato e participação voluntária na Rede) é a próxima prioridade, seguida de CI-02 — Disponibilidade de exemplares, CI-03 — Solicitações e conexões e CI-04 — Matching inteligente. Pendências levadas ao CI-01B: D-03, D-06, D-07 e D-13 (gate da ativação); reconferência do CEP no servidor antes de qualquer uso para proximidade; apelido e consentimentos (CI-01-R01).


## 13. CI-01B-SETTINGS-UX-01 — Configurações no padrão de Meu perfil (visual, local, 2026-12-05)

**Estado: IMPLEMENTADO LOCALMENTE; HOMOLOGAÇÃO VISUAL PENDENTE.** Não faz parte da funcionalidade do CI-01B: sem adesão, consentimentos, notificações, SQL ou mudança no CI-01A.

- **Objetivo:** levar Configurações à mesma qualidade visual e estrutural de Meu perfil e deixar a página pronta, só na composição, para os cartões futuros (contato, verificação, notificações, privacidade e consentimentos, participação na Rede, segurança).
- **Ajustes:**
  - cabeçalho canônico (`acervo.module.css`), luz de palco sem arestas e fio com detalhe dourado, iguais a Meu perfil;
  - largura útil integral, sem `max-w-2xl` nem centralização;
  - grade de cartões: Minha conta (5) e Localização (7) lado a lado a partir de 1024 px, com a mesma altura; Rede de Conexão Inteligente ocupando a linha de baixo; uma coluna abaixo de 1024 px.
- **Minha conta:** foto, nome de exibição e @username, vindos da leitura em cache que o cabeçalho global já faz (sem consulta extra), e o botão "Abrir Meu perfil". Sem formulário duplicado.
- **Localização:** "bairro · município (UF)" e CEP com o aviso "visível só para você"; "Editar localização" ou "Adicionar localização" levam ao fluxo existente em Meu perfil (`/perfil#onde-voce-coleciona`). Os estados de recurso indisponível e de erro foram mantidos.
- **Rede de Conexão Inteligente:** selo "Em breve" e quatro princípios curtos (voluntária, privada, cartas com autorização, contato com aceite). Sem controle de ativação. O aviso de que é preciso informar a localização continua só para quem não tem uma cadastrada.
- **Arquivos:** `web/app/configuracoes/page.tsx`; `web/components/perfil/profile-card.tsx` (prop opcional `aside`, sem efeito em Meu perfil); `web/components/perfil/profile.module.css` (`.gridSettings`, `.spanAll`).
- **Verificação:** 1594/1594 testes; typecheck e ESLint sem erro; `git diff --check` limpo. No navegador: 1920, 1366, 1024, 768 e 375 px, claro e escuro, sem rolagem horizontal; "Editar localização" abre Meu perfil na seção certa. `npm run build` não executável no sandbox (SWC).
- **Limitações:** o estado sem localização não foi reproduzido no navegador, porque exigiria apagar a localização real do proprietário (sem autorização); ele usa a mesma condição da versão anterior. Os estados de indisponível e de erro também não foram reproduzidos.


## 14. CI-01B — Participação voluntária na Rede: proposta funcional (CI-01B-FOUNDATION-01, 2026-12-05)

**Estado: PROPOSTO, aguardando decisão do proprietário. Nada implementado.** Esta seção não altera nenhuma regra aprovada (§3, §4, §10.1, §12.1); onde refina uma regra, diz qual. Itens RECOMENDADO não valem como aprovados.

### 14.1 Capacidades existentes reutilizáveis (verificadas no repositório)

| Capacidade | Onde | Uso no CI-01B |
|---|---|---|
| Cadastro com confirmação de e-mail no código | `app/(auth)/actions.ts` (`signUp` com `emailRedirectTo`), `app/auth/callback/route.ts`, `signup-form.tsx` ("Confirme seu e-mail"), `lib/supabase/auth-errors.ts` ("Email not confirmed") | Requisito "e-mail confirmado" lido de `auth.getUser().email_confirmed_at` no servidor, sem tabela nova |
| Perfil da conta | `user_profile` (username, display_name, avatar) | Sugestão do apelido; foto só com permissão |
| Localização privada | 5407/5408, `get_my_collector_location`, `postal_code_status` (`UNVERIFIED`/`CONFIRMED`) | Requisito de localização; base da reconferência |
| Região imediata IBGE | `geo_br_municipality.immediate_region_code/name` (5407) | Faixa "na sua região" (D-03) sem dado novo |
| Configurações homologada | `/configuracoes`, cartão da Rede (CI-01B-SETTINGS-UX-01) | Ponto de entrada da adesão |
| Lista de desejos privada | C-158, C-174, C-217 | Consentimento de uso separado, desligado por padrão |

**Não existem:** termos de uso, política de privacidade, exclusão de conta (self-service ou por pedido documentado), apelido de rede, registro de consentimentos, estado de participação, verificação de identidade. **Não verificado:** se a opção "Confirm email" está ligada no projeto Supabase (o código pressupõe que sim; a conferência é feita pelo proprietário no painel do Auth, sem SQL). Contas antigas podem estar sem confirmação.

### 14.2 Decisões pendentes (D-03, D-06, D-07, D-13, D-14, D-15, D-16)

| ID | Questão original | Alternativas | Recomendação | Impacto na V1 | Estado | Bloqueia |
|---|---|---|---|---|---|---|
| D-03 | Faixas e alcance padrão | (a) bairro · cidade · região · estado, padrão cidade; (b) só cidade e estado | (a). "Região" = região geográfica imediata do IBGE (já em 5407). Faixa "bairro" só com CEP `CONFIRMED` e "mostrar bairro" ligado pelos dois lados | Preferência gravada no CI-01B; usada só no CI-04 | PENDENTE | Etapa 2 do fluxo (pode nascer com padrão cidade) |
| D-06 | Menores | (a) só 18+ por declaração; (b) faixa etária com consentimento parental; (c) sem restrição | (a): caixa "Tenho 18 anos ou mais", com data e versão do texto; sem coletar data de nascimento (minimização); menores continuam usando o restante do produto | Requisito de ativação | PENDENTE | **Sim, ativação** |
| D-07 | Localização ao sair da rede | (a) apagar; (b) manter; (c) perguntar, padrão apagar | **Revisão recomendada: (b) manter.** Desde o CI-01A a localização é um dado do perfil, cadastrado sem adesão e homologado assim; apagá-la ao sair puniria quem usa só o perfil. Sair revoga o **uso** pela rede; o titular continua podendo remover em Meu perfil | Comportamento da saída | RECOMENDADO (muda a recomendação da v0.2 e a linha "Localização" da §3.1) | Saída |
| D-13 | Pré-requisitos jurídicos | Termos, política de privacidade e exclusão de conta antes de abrir a rede | Termos da rede e política de privacidade publicados no produto, versionados, antes da ativação. Exclusão de conta: (a) self-service no CI-01B; (b) pedido por canal documentado (e-mail de suporte, prazo informado), self-service depois. Recomendado (b) para não bloquear o CI-01B com a remoção em cascata de todo o acervo | Requisito de ativação; textos jurídicos são do proprietário (o agente não redige texto jurídico como definitivo) | PENDENTE | **Sim, ativação** |
| D-14 | Pendentes e conexões na pausa e na saída | Regras da §3.1 | Aprovar a §3.1 como está. No CI-01B ainda não existem solicitações nem conexões; as regras passam a ter efeito no CI-03 | Nenhum no CI-01B além dos estados | RECOMENDADO | Não (CI-03) |
| D-15 | "Protegido" | (a) "não negociável" + reservado; (b) alocação em coleção protege | (a) + aviso para exemplar alocado/fixado | Nenhum no CI-01B | RECOMENDADO | Não (CI-02) |
| D-16 | Identificação indireta | Limiar k (proposta 5), sem presença online, sem distância numérica | Aprovar o princípio agora; o valor de k é fixado no CI-04. Efeito no CI-01B: Configurações **não** mostra contagem de participantes próximos | Só restrição de UI no CI-01B | RECOMENDADO | Não |

Decisão nova proposta, com escolha real de produto:

| ID | Questão | Alternativas | Recomendação | Estado |
|---|---|---|---|---|
| D-17 | Apelido da rede | (a) livre, inclusive igual ao username; (b) diferente do username e do nome de exibição; (c) livre, mas com aviso quando igual ao username | (c): o apelido é sugerido a partir do primeiro nome; quando o titular escolhe o próprio username, a tela avisa que isso o torna identificável. Único entre participantes (sem diferenciar maiúsculas), 3–24 caracteres, sem links nem contatos | **APROVADA** (§15.1, regras em §15.2) |

### 14.3 Elegibilidade (requisitos para ativar)

| Requisito | Fonte | Natureza |
|---|---|---|
| Conta autenticada | sessão | serviço |
| E-mail confirmado | `email_confirmed_at` do Auth | **confirmação de e-mail** (posse da caixa de correio), não confirmação de identidade |
| Localização completa (país, UF, município, bairro, CEP) | 5408 | serviço |
| Reconferência geográfica tentada (§14.7) | `postal_code_status` | **não bloqueia** a ativação: `UNVERIFIED` só restringe a faixa "bairro" |
| Maioridade declarada (D-06) | registro de consentimento | **declaração** do titular, não verificada |
| Apelido da rede (D-17) | participação | serviço |
| Termos da rede e política de privacidade aceitos na versão vigente (D-13) | registro de consentimento | consentimento versionado |
| Alcance escolhido (D-03; padrão cidade) | participação | preferência |

**Confirmação de identidade** (documento, selfie) fica fora da V1. Enquanto faltar algum requisito, o botão de ativar fica desabilitado e a tela lista exatamente o que falta, com um atalho para cada item. Quem não deseja participar nunca vê cobrança desses dados.

### 14.4 Regras de adesão (refina §3; nada aprovado muda)

1. Desativada por padrão; usuários existentes não aderem automaticamente (migração cria zero participações).
2. Ativação só por ato explícito, depois de todos os requisitos (§14.3), verificados **no servidor** no momento da ativação (a interface só antecipa).
3. Participar não disponibiliza cartas (§4) e não torna a Lista de desejos pública.
4. **Uso da Lista de desejos no matching = consentimento separado**, desligado por padrão, revogável a qualquer momento sem sair da rede.
5. Ativar, pausar, retomar e sair são idempotentes e registrados com data.
6. Consentimentos são versionados: mudança material de termos exige novo aceite antes de continuar visível (a participação fica em "requer atenção" até o aceite, sem perder escolhas).
7. Cartas, coleções, inventário e Lista de desejos nunca são alterados por adesão, pausa ou saída.

### 14.5 Privacidade e proteção de dados

- **Necessários ao serviço** (base: execução do serviço que o titular pediu): conta, localização declarada, apelido, alcance, estado da participação.
- **Consentimentos específicos** (cada um com versão, data, revogação): termos da rede; maioridade declarada; uso da Lista de desejos no matching; mostrar bairro; mostrar foto. Marketing é consentimento à parte e **não** entra no CI-01B.
- **Antes de uma conexão:** só o que a §5.2 permite (apelido, faixa, município/UF, carta em comum). **Depois da autorização:** só o canal que cada lado escolher revelar (CI-03, D-08).
- **Revogação:** cada consentimento pode ser retirado isoladamente; a retirada vale na próxima leitura.
- **Bloqueio:** previsto na §5.3; entra com as solicitações (CI-03), porque antes disso não há interação entre usuários.
- **Retenção mínima:** registro de consentimento guarda versão, data e ação (aceite/revogação), sem cópia do texto; após a saída, o histórico de consentimentos é mantido só pelo prazo necessário para comprovar o tratamento (prazo a definir com D-13).
- **Identificação indireta:** §5.4 (D-16); sem contagem de vizinhos no CI-01B; sem presença online.
- **Menores:** D-06 (a).
- **Exclusão de conta:** D-13; a exclusão apaga participação e localização (FK em cascata já existente na 5408).
- **Sem promessa de anonimato absoluto:** a interface diz que outros participantes podem reconhecer o titular pelo apelido, pela região e pelas cartas em comum.

### 14.6 Pausa e saída (refina §3.1 para o CI-01B)

| | Pausar | Sair |
|---|---|---|
| Descobertas, recomendações, buscas de terceiros | Param na próxima leitura | Param na próxima leitura |
| Consentimentos | Mantidos | Revogados e registrados (inclui uso da Lista de desejos) |
| Apelido, alcance, preferências | Mantidos | Mantidos como rascunho privado, para facilitar uma nova adesão (sem efeito na rede) |
| Localização | Mantida | Mantida (D-07 recomendado (b)); removível em Meu perfil |
| Retomar | Um passo, se termos vigentes | Adesão completa, com novos aceites |
| Solicitações e conexões | §3.1, com efeito a partir do CI-03 (D-14) | §3.1, com efeito a partir do CI-03 |

### 14.7 Reconferência geográfica (menor solução)

- **Quando:** ao salvar a localização, ao iniciar a adesão e, se ainda `UNVERIFIED`, a cada abertura de Configurações (no máximo uma tentativa por dia por titular). Sem job agendado na V1.
- **Como:** uma função no servidor (Edge Function, com o JWT do titular) consulta o ViaCEP e chama uma função de banco **só para `service_role`** que grava `CONFIRMED` apenas se (1) o CEP consultado é o CEP gravado e (2) o código IBGE devolvido é o município gravado (*compare-and-set*: se o titular mudou a localização entre a consulta e a gravação, nada é gravado). O titular continua sem poder gravar `CONFIRMED` (5408).
- **Falha temporária** (timeout, indisponibilidade, limite): permanece `UNVERIFIED`, registra a tentativa e não bloqueia nada; nova tentativa no próximo gatilho.
- **CEP inexistente ou de outro município:** permanece `UNVERIFIED` e a interface pede correção (o comportamento atual da edição já bloqueia esses casos quando o serviço responde).
- **Bairro:** nunca é "confirmado"; o ViaCEP não é base confiável de bairro para todo CEP. A faixa "bairro" depende de CEP `CONFIRMED` **e** de igualdade normalizada do bairro declarado, sem prometer correspondência oficial.
- **Uso:** localização `UNVERIFIED` participa só nas faixas cidade, região e estado (município declarado em lista fechada); nunca na faixa bairro.
- **Dado novo mínimo:** data da última tentativa e resultado (`CONFIRMED`, `MISMATCH`, `UNAVAILABLE`), sem guardar a resposta do serviço.

### 14.8 Cadastro e notificações (direção estratégica, fora do P0 salvo indicação)

Cadastro inicial simples; e-mail obrigatório e confirmado (já no código); dados adicionais coletados progressivamente; telefone opcional e verificado antes de qualquer uso; preferências de comunicação; consentimento de marketing separado; notificações operacionais (conta, segurança) distintas das sociais (rede). **P0 do CI-01B:** só os dados da §14.3 e o reenvio do e-mail de confirmação para quem ainda não confirmou. **Posterior:** telefone, canais adicionais, preferências de notificação, e-mail da rede (D-09).

### 14.9 UX em Configurações (estados; composição homologada preservada)

O cartão "Rede de Conexão Inteligente" passa a refletir o estado e abre um fluxo de quatro passos em painel próprio (diálogo em tela cheia no celular). Os demais cartões não mudam.

| Estado | O que o cartão mostra | Ação principal |
|---|---|---|
| Não participante | Valor da rede e os quatro princípios | "Quero participar" |
| Elegibilidade incompleta | Lista do que falta, com atalho para cada item | Completar o item |
| Adesão em andamento | Passo atual (1–4); escolhas guardadas como rascunho privado | Continuar |
| Participante ativo | Apelido, alcance, consentimentos ligados; "como os outros te veem" | Pausar · Gerenciar |
| Participação pausada | Faixa "Pausada desde…" | Retomar |
| Saída da rede | Volta a "Não participante", com nota de que nada do acervo mudou | Participar novamente |
| Requer atenção | Termos novos ou e-mail não confirmado | Revisar |

Fluxo: **1 Elegibilidade** (o que falta) → **2 Identidade na rede** (apelido, alcance, mostrar bairro/foto) → **3 Privacidade e consentimentos** (termos e política com versão, maioridade, uso da Lista de desejos à parte) → **4 Confirmar** (resumo e prévia "como os outros te veem") → ativar. Pausar e sair pedem confirmação; sair explica o que é revogado e o que é mantido.

### 14.10 Escopo P0 e itens posteriores

**P0 (CI-01B):** estado de participação; apelido; alcance e preferências de visibilidade; registro versionado de consentimentos (termos da rede, maioridade, Lista de desejos, bairro, foto); elegibilidade no servidor; ativar, pausar, retomar e sair; reconferência do CEP (§14.7); reenvio de confirmação de e-mail; publicação dos textos jurídicos e do canal de exclusão de conta (D-13); fluxo em Configurações.

**Posterior:** disponibilidade de exemplares (CI-02); solicitações, conexões, bloqueio, denúncia, canais de contato (CI-03); matching e limiar k aplicado (CI-04); telefone, notificações e marketing; exclusão de conta self-service; verificação de identidade.

### 14.11 Primeiro incremento implementável — divisão mínima

| Incremento | Jornada | Regras | Estados e exceções | Aceite | Dependências | Riscos | Esforço | Evidências |
|---|---|---|---|---|---|---|---|---|
| **CI-01B-1 — Fundação de participação (banco)** | — (sem interface) | §14.3–14.6: participação desligada por padrão; funções do titular `get_my_network_status` (elegibilidade calculada no servidor), `join/pause/resume/leave_network`, `set_my_network_profile`, `grant/revoke_my_network_consent`; consentimento versionado; RLS sem leitura por terceiros | Repetição idempotente; ativar com requisito faltando é recusado com código por item; usuário antigo = sem linha | A não lê nem altera B (anon, autenticado, dono, outro, admin); zero participações após a migration; pausa/saída com os efeitos da §14.6; static check com mutações | D-06, D-07, D-13 (versões dos textos), D-17 | Texto jurídico atrasar a ativação (mitigação: banco pronto com versão de documento como dado) | Médio | Gates 1 e 2 (STD-005), harness de validação |
| **CI-01B-2 — Reconferência do CEP** | Salvar localização / abrir Configurações | §14.7 | Serviço indisponível, CEP divergente, troca de localização durante a consulta | Titular nunca grava `CONFIRMED`; *compare-and-set* provado; falha não bloqueia | 5408; Edge Function | Limite do ViaCEP (mitigação: no máximo uma tentativa diária por titular) | Pequeno | Teste do núcleo + validação no banco + caso real do proprietário |
| **CI-01B-3 — Adesão em Configurações** | Fluxo de 4 passos, pausa, retomada, saída | §14.4, §14.9; e-mail confirmado; reenvio | Os sete estados da §14.9; falha de rede; termos novos | Fluxo completo com a conta do proprietário; usuário sem adesão não vê cobrança nova; nenhuma carta ou desejo exposto | CI-01B-1, CI-01B-2, textos D-13 publicados | Fluxo longo cansar (mitigação: rascunho privado e passos curtos) | Médio | Capturas nas cinco larguras, claro e escuro; homologação funcional e visual |

**Primeiro incremento recomendado: CI-01B-1**, porque fixa o modelo e as fronteiras de segurança antes de qualquer interface, e porque só pode começar depois das decisões D-06, D-07, D-13 e D-17. CI-01B-2 pode correr em paralelo.

### 14.12 Decisões necessárias para começar o CI-01B-1

1. D-06 (maioridade por declaração).
2. D-07 (manter ou apagar a localização na saída).
3. D-13 (textos de termos e política; exclusão por pedido ou self-service).
4. D-17 (regra do apelido).
5. D-03 (alcance; pode começar com padrão cidade).
6. Aprovação de D-14, D-15 e D-16 como princípios (efeito em incrementos posteriores).
7. Conferência, pelo proprietário, de que "Confirm email" está ligado no Auth do projeto.


## 15. CI-01B-1 — decisões do proprietário e fundação implementada localmente (CI-01B-1-FOUNDATION-IMPLEMENTATION-01, 2026-12-05)

**Estado: CI-01B-1 — CONCLUÍDO (2026-12-05, `CI-01B-1-CLOSEOUT-AND-PUBLISH-01`): fundação instalada e validada no LIVE. CI-01B completo NÃO homologado.** Parecer independente STD-005: PASS COM RESSALVAS (0 P0/P1, 8 P2). Gate 1 `run-20261205T222657Z` PASS (manifesto `95c3fd3d…a254`); Gate 2 `run-20261205T223508Z` PASS (manifesto `d3d00419…d34e`, `C1BOK: 5903 PASS verificacoes=107`). Cópia canônica `database/schema/5409_create_network_participation_foundation.sql` (sha256 `1c069997…f555`, idêntica à executada). **A participação ainda não está disponível ao colecionador** (sem interface, sem texto publicado: ninguém consegue ativar) e **a descoberta segue bloqueada**. CI-01B-2 e CI-01B-3 pendentes. *Texto original da rodada de implementação:* Pacote: `database/proposals/2026-12-05-ci-01b-1-network-foundation/` (5409, PRE/POST, 5903, rollback, manifestos, static check). Núcleo TS: `web/lib/network/` (regras puras, sem interface).

### 15.1 Decisões consolidadas (aprovadas pelo proprietário)

| ID | Decisão |
|---|---|
| D-03 | Padrão inicial: mesma cidade. Bairro, região e estado respeitam as preferências dos dois participantes (vale o menor). Correspondência por bairro só com localização geograficamente confirmada. Nunca expor CEP nem distância exata. **Emenda 2026-12-07 (proprietário): "Todo o Brasil" (`COUNTRY`) é o maior alcance — ordem bairro < cidade < região < estado < Brasil; entre dois participantes continua valendo o menor (regra aplicada no CI-04). Implementação: 5412 (CI-01B-3a), sem efeito de visibilidade enquanto a descoberta estiver fechada.** |
| D-06 | Rede só para 18+. Declaração explícita do titular, com data e versão. Sem data de nascimento. A declaração não é apresentada como comprovação documental de idade. |
| D-07 | Sair da rede não apaga a localização do Perfil do Colecionador; revoga o uso pela rede. A localização continua privada e editável. |
| D-13 | Termos e política de privacidade publicados e versionados antes da abertura efetiva da rede. Canal documentado e operacional para pedidos de exclusão de conta; autoatendimento depois, atendidas as obrigações aplicáveis. Nenhum texto jurídico provisório apresentado como definitivo. |
| D-14 | Pausa suspende descobertas, recomendações e novas solicitações; pendentes não avançam até a retomada. Saída encerra a participação e cancela pendentes. Cartas, coleções, inventário e Lista de desejos intactos; saída não remove a localização. |
| D-15 | Nenhuma carta disponibilizada automaticamente; autorização exemplar por exemplar; estados de disponibilidade, reserva e proteção; aviso explícito antes de disponibilizar exemplar alocado. Implementação no CI-02. |
| D-16 | Minimização da exposição geográfica: sem contagens pequenas, endereço, CEP ou distância precisa; critérios quantitativos definidos antes do CI-04; sem promessa de anonimato absoluto. |
| D-17 | Apelido exclusivo da rede, único entre participantes, 3–24 caracteres, independente do username, com validação contra nomes enganosos e impersonação, regras de alteração e de conflito (§15.2). |

**Ajuste em relação à proposta v0.8 (§14.6):** a pausa agora congela as pendentes (não avançam até a retomada), em vez de permitir aceitar/recusar recebidas durante a pausa. Vale a partir do CI-03.

### 15.2 Regras implementadas

**Estados.** Persistidos: `PREPARING`, `ACTIVE`, `PAUSED`, `LEFT`. Derivados, recalculados a cada leitura e nunca gravados: `NOT_PARTICIPANT` (sem registro) e `REQUIRES_ATTENTION` (`ACTIVE`/`PAUSED` com algum requisito faltando — e-mail, localização, apelido, alcance ou autorização obrigatória na versão vigente). Transições (tabela completa nos vetores): sem registro → `PREPARING` ao salvar o perfil da rede; `PREPARING` → `ACTIVE` (ativar, com elegibilidade) ou `LEFT`; `ACTIVE` ↔ `PAUSED` (retomar exige elegibilidade); `ACTIVE`/`PAUSED` → `LEFT`; `LEFT` → `PREPARING` ao salvar de novo (nova adesão completa). Repetir a mesma ação não muda nada.

**Elegibilidade (servidor, em toda ativação e retomada).** Conta autenticada; e-mail confirmado (`auth.users.email_confirmed_at`, o mecanismo atual de cadastro, sem fluxo novo); localização completa (registro da 5408); apelido válido; alcance definido (padrão `CITY`); termos de uso aceitos, política de privacidade com ciência e maioridade declarada, cada um **na versão publicada vigente**. Sem versão publicada, o requisito aparece como `*_UNAVAILABLE` e ninguém consegue ativar. **CEP não confirmado não bloqueia:** o alcance efetivo cai para cidade até o CI-01B-2 confirmar o CEP. Telefone e endereço não são pedidos.

**Autorizações.** Uma por finalidade: `TERMS_OF_USE` (aceite), `PRIVACY_POLICY` (ciência), `AGE_DECLARATION`, `WISHLIST_MATCHING`, `SHOW_NEIGHBORHOOD`, `SHOW_PHOTO`. Cada uma guarda a versão do texto e o momento; só é aceita a versão publicada vigente (o cliente precisa enviar a versão que exibiu). Histórico append-only. Revogar uma permissão opcional não tira ninguém da rede; revogar uma obrigatória deixa a participação em `REQUIRES_ATTENTION` imediatamente. Sair revoga todas, com motivo registrado.

**Apelido (D-17).** NFC, espaços colapsados, 3–24 caracteres; letras (com acentos do português), dígitos, espaço, ponto, sublinhado e hífen, sem separador nas pontas nem repetido; ao menos uma letra; sem 6+ dígitos seguidos (evita telefone). **Termos reservados** (admin, administrador, moderador, moderação, suporte, oficial, staff, sistema) bloqueiam só quando são o apelido inteiro ou uma de suas palavras (separadas por espaço, ponto, sublinhado, hífen ou minúscula → maiúscula); a marca MMKYU bloqueia em qualquer posição. "Badminton" passa; "Admin Ash", "AdminAsh", "Ad.min" e "Pikachu Oficial" não. **Unicidade pela chave** sem acento, minúsculas, sem separadores e com trocas visuais (0→o, 1→i, l→i, 3→e, 5→s): "Ash.K", "ash k" e "A5HK" disputam o mesmo apelido. **Reserva e conflito:** só participações ativas ou pausadas reservam o apelido; o rascunho em preparação não reserva (adesão abandonada não bloqueia ninguém). Ao salvar, apelido já usado por participação ativa ou pausada é recusado (`NICKNAME_TAKEN`); entre rascunhos, vence quem ativar primeiro — o outro recebe `NICKNAME_TAKEN` na ativação e mantém o rascunho para trocar. Quem sai deixa de reservar. **Alteração:** livre em `PREPARING`; em `ACTIVE`/`PAUSED`, uma troca a cada 30 dias (só maiúsculas ou acentos, mantendo a chave, não contam). Igual ao username é permitido; o CI-01B-3 avisa que torna o titular identificável.

**Privacidade e limite de ativação.** Quatro tabelas com RLS, nenhuma política e nenhum privilégio para `anon`/`authenticated`; oito funções do titular que só operam sobre `auth.uid()` (nenhum id vindo do cliente); dez funções internas sem EXECUTE para clientes. **Nenhuma função lê dados de outro titular** e `network_discovery_open()` é `false` até CI-02, CI-03 e CI-04 homologados — um registro `ACTIVE` não torna ninguém visível. A migration não cria participação nem publica texto. Nenhum contato pessoal é armazenado. Exclusão da conta apaga participação, autorizações e histórico.

### 15.3 Verificação (rodada A)

- Static check (v1.1): 191 verificações + 19 mutações, 0 falhas (inclui vetores do apelido contra as regras extraídas da 5409 e constantes iguais no TS).
- Testes TS: 1604/1604 (10 da rede, com os 82 vetores compartilhados com a 5903); typecheck e ESLint sem erro; `git diff --check` limpo.
- **Não executado em banco** (sem banco local, por regra; LIVE não autorizado). A 5903 (107 verificações, somente leitura) prova no banco as regras puras, o acesso e o isolamento depois do Gate 1; gravação real e concorrência ficam para a homologação do CI-01B-3.

### 15.4 Dependências e riscos

- **CI-01B-2:** caminho privilegiado de confirmação do CEP (§14.7); a fundação já lê `postal_code_status` e só aceita bairro com `CONFIRMED`.
- **CI-01B-3:** fluxo em Configurações (§14.9) sobre as oito funções; aviso de apelido igual ao username; reenvio de confirmação de e-mail; textos publicados.
- **Antes de qualquer ativação real:** textos de termos, política e declaração de maioridade aprovados pelo proprietário e publicados por migration revisada; canal de exclusão operacional (D-13); conferência de "Confirm email" no Auth.
- **Riscos residuais:** a regra de termos reservados não pega todas as imitações ("St4ff", "ADMINash" sem fronteira de palavra) — moderação no CI-03; dois rascunhos podem escolher o mesmo apelido e só um ativa; histórico de autorizações é apagado com a conta (prazo de retenção a definir com D-13); `[[:space:]]` do banco e `\s` do JavaScript diferem em espaços Unicode raros (o banco decide).


### 15.5 Fechamento do CI-01B-1

**Pendências transferidas (sem reabrir a 5409):**
- **CI-01B-2:** reconferência privilegiada do CEP (§14.7).
- **CI-01B-3:** testes reais de gravação — conflito de apelido na ativação, limite de troca de apelido, pausa e retomada, saída e revogação, histórico das autorizações, duplo salvamento, concorrência relevante; confirmação efetiva de "Confirm email" no Auth; termos, política e declaração de maioridade publicados e canal de exclusão operacional **antes** de permitir adesão real.
- **CI-02 a CI-04:** usar sempre a elegibilidade calculada (estado derivado) para descoberta e interação, nunca só o estado gravado `ACTIVE`; neutralizar a concorrência ativação × revogação antes de abrir a rede; preservar a proteção contra identificação indireta (D-16).
- **Decisão administrativa pendente:** acesso de `service_role` às funções internas (sem alteração de privilégios agora).
As ressalvas P2 do parecer independente não são bloqueios retroativos da 5409.


## 16. CI-01B-2 — Reconferência do CEP e distância aproximada (CI-01B-2-GEOREFERENCING-01, 2026-12-06)

**Estado (2026-12-07, `CI-01B-2-CLOSEOUT-AND-ACTIVATION-PREP-01`): CI-01B-2 ENCERRADO — homologado pelo Gate 5B-B (reconferência autenticada real); Gate 5B-C dispensado por decisão do proprietário com riscos aceitos registrados (README do pacote §20); ativação controlada de `MMKYU_POSTAL_RECHECK` em Production preparada (T0, 24 h, 7 d, desligamento imediato), ainda não executada; descoberta e participação na Rede desativadas; exclusão de contas registrada como P1 anterior ao lançamento público.** *Estado anterior (2026-12-06, `CI-01B-2-GATE5A-INACTIVE-WEB-RELEASE-01`): IMPLANTADO NO LIVE E INATIVO — NÃO HOMOLOGADO.* Gates 1–4 PASS: 5410 (`run-20261206T160644Z`), 5904 (`run-20261206T160936Z`, 42 verificações), 5411 com 5.570 pontos municipais (`run-20261206T161231Z`), Edge Function `confirm-collector-postal-code` v1 (sem login → 401). Reconferência automática **desativada** (`MMKYU_POSTAL_RECHECK` ausente = desligada). Distância municipal disponível só como capacidade interna (descoberta fechada); dentro do mesmo município não há estimativa em km. Exceção `5101837` preservada. D-18 (coordenadas por CEP) pendente. **Gate 5B-B PASS (2026-12-06):** primeira reconferência autenticada real (conta do proprietário, app local; `POST 200`, 1 tentativa, UNVERIFIED → CONFIRMED; retratos `run-20261206T174951Z`/`run-20261206T180534Z`). Homologação crítica (limite móvel, concorrência, esquecimento, exclusão, limpeza) preparada como Gate 5B-C, com conta TEST dedicada, pendente de autorização; Production segue desligada. Cópias canônicas da 5410 e 5411 em `database/schema/`. *Estado original da rodada:* RF-CI-GEO-01 incorporado (decisão do proprietário); implementação local; precisão por CEP dependente de decisão (D-18). Pacote: `database/proposals/2026-12-06-ci-01b-2-georeferencing/`.

### 16.1 RF-CI-GEO-01 — Distância aproximada entre colecionadores (APROVADO)

O sistema deverá calcular a distância geográfica aproximada entre dois colecionadores participantes, em quilômetros, com base em referências geográficas derivadas de suas localidades cadastradas, respeitando a qualidade dos dados e as preferências de privacidade.

Critérios:
1. Priorizar referências da área do CEP, quando confiáveis.
2. Usar a referência municipal como alternativa.
3. Distinguir precisão por CEP e por município.
4. Centroides municipais coincidentes nunca provam distância zero.
5. Nunca revelar latitude, longitude, CEP completo ou endereço.
6. Permitir o uso da distância para ordenação futura.
7. Sem GPS nem localização em tempo real.
8. Sem referência adequada, não inventar valor.
9. Preservar os controles contra identificação indireta.

A distância é em linha reta. O uso no matching pertence ao CI-04.

### 16.2 Fontes avaliadas

| Fonte | Precisão | Cobertura | Custo | Dependência | Privacidade | Escalabilidade |
|---|---|---|---|---|---|---|
| ViaCEP | só confirma CEP → município (código IBGE); **não fornece coordenadas** (campos usados em produção: `ibge`, `uf`, `localidade`, `bairro`) | nacional, sem garantia formal | gratuito | serviço externo sem SLA | envia o CEP do titular (já ocorre no CI-01A) | uma consulta por salvamento; limite próprio no MMKYU |
| IBGE — API de malhas v3 (metadados por UF) | município: centroide, área e retângulo envolvente, oficiais | 5.571 municípios | gratuito, dado público oficial | **coleta única** (27 chamadas), depois dado próprio | nenhum dado do usuário sai | tabela local de 5.571 linhas |
| IBGE — sedes municipais (BC250/localidades) | sede urbana do município (melhor que o centroide em municípios grandes) | nacional | gratuito | arquivo geoespacial a processar | nenhum | idem |
| Coordenadas por CEP (BrasilAPI v2 via OpenStreetMap, AwesomeAPI, CEP Aberto) | heterogênea; muitos CEPs sem ponto ou com ponto do logradouro/município; sem validação conhecida | parcial | gratuito com limites ou token | terceiros sem SLA; ODbL (compartilhamento pela mesma licença) no caso do OSM | envia o CEP a terceiros | limites de uso |
| Correios (DNE/GeoDNE) e geocodificadores comerciais (Google, HERE, Mapbox) | alta | nacional | **pago**; termos de armazenamento restritivos | contrato | envia o CEP a terceiros | boa |

Não foi possível consultar ViaCEP e BrasilAPI pelo canal de leitura desta rodada (bloqueio por robots.txt); a avaliação do ViaCEP se apoia no parser em produção (`web/lib/location/postal-lookup.ts`) e na homologação do CI-01A. A API de malhas do IBGE foi consultada (UF 27, 102 municípios, centroide + área + retângulo).

**Recomendação V1:** referência **municipal do IBGE** (centroide + área + retângulo), coletada uma vez e mantida como dado próprio; ViaCEP só para reconferir CEP → município. Precisão por CEP fica fora da V1 até uma fonte validada e licenciada ser aprovada (**D-18, PENDENTE**: alternativas = (a) não usar CEP para distância na V1 — recomendado; (b) fonte gratuita de terceiros com validação amostral e cuidado de licença; (c) fonte comercial). Evolução sem custo recomendada antes do CI-04: trocar o centroide pela **sede municipal** do IBGE nos municípios grandes.

### 16.3 Regras de precisão

- **Precisão `MUNICIPALITY`** (única na V1): ponto representativo do município + incerteza = raio equivalente da área (`√(área/π)`).
- **Municípios distintos:** distância = linha reta entre os pontos, arredondada a 0,1 km para uso interno; incerteza = soma dos dois raios; confiança `LOW` quando a incerteza ≥ distância (vizinhos próximos), senão `NORMAL`.
- **Mesmo município:** relação `SAME_MUNICIPALITY`, **sem número** (`distance_km` nulo), só um teto aproximado (diâmetro equivalente) e confiança `LOW`. Nunca "0 km".
- **Sem referência** (município sem ponto carregado): `REFERENCE_MISSING`; nada é estimado.
- **Coordenada incompatível:** a tabela recusa ponto fora do Brasil ou fora do retângulo do próprio município; o gerador da carga também.
- **Precisão `POSTAL_CODE`:** reservada, não implementada (D-18).
- **Mudança de localização:** a distância é calculada na hora a partir do município gravado; não há cópia a recalcular.

### 16.4 Reconferência do CEP

- **Caminho privilegiado:** Edge Function `confirm-collector-postal-code` (JWT do titular → `auth.getUser()`), que usa `service_role` para duas funções de banco exclusivas: `svc_begin_collector_postal_check` (decide se vale consultar) e `svc_finish_collector_postal_check` (registra e confirma). O titular continua sem poder gravar `CONFIRMED`; o id vem do JWT, nunca do corpo.
- **Compare-and-set:** só confirma se CEP e município gravados ainda são os consultados e o status é `UNVERIFIED`; senão o resultado é registrado como desatualizado (`STALE`).
- **Invalidação:** mudar CEP ou município volta a `UNVERIFIED` (regra da 5408, mantida).
- **Política de consulta (limite rígido):** no máximo **5 tentativas por titular em qualquer intervalo móvel de 24 h** (contam só as iniciadas há menos de 24 h; ex.: 1 em t0 e 4 em t0 + 23h55 → em t0 + 24h cabe uma única nova tentativa), reservadas de forma atômica antes da consulta externa (contam mesmo se o serviço não responder; chamada concorrente recebe "em andamento" sem consumir cota; falha anterior à reserva não consome). Divergente ou inexistente só reconsulta depois de o titular corrigir; indisponível, ou reserva sem resultado há mais de 5 min, tenta de novo após 6 h; já confirmado não consulta.
- **Exclusão ou mudança da localização:** CEP, município e resultado da última tentativa são apagados na hora; fica só a contagem da janela, sem dado de localização. Uma nova localização nunca herda tentativa anterior. Sair da rede não apaga a localização (D-07) nem mexe nisso.
- **Retenção do controle de tentativas (decisão do proprietário, P2-2, opção 1):** por titular ficam guardados no máximo 5 instantes de tentativa, sem CEP nem município. Instantes com 24 h ou mais não contam para novas tentativas, mas **não são apagados automaticamente após 24 h**: a remoção física acontece na próxima reserva (que descarta os vencidos) ou na exclusão da conta. CEP, município e resultado da consulta são eliminados na hora quando a localização é apagada ou alterada. A retenção residual será reavaliada junto com a política de privacidade antes da abertura pública da rede (D-13).
- **Quando:** depois de salvar a localização, só se o ViaCEP acabou de responder com o mesmo município (evita chamada inútil quando o serviço está fora); na jornada de adesão (CI-01B-3); sob demanda limitada pela política. Liga-se com `MMKYU_POSTAL_RECHECK=on` depois da implantação; roda após a resposta e nunca bloqueia o salvamento.
- **Indisponibilidade:** nunca bloqueia; o CEP fica `UNVERIFIED` e a participação segue no nível de cidade (alcance efetivo, 5409).
- **Bairro:** sempre declarado, nunca conferido. Nada da resposta do serviço é guardado além do resultado.

### 16.5 Privacidade

- Coordenadas, áreas e consultas ficam em tabelas sem acesso direto de clientes (RLS, nenhuma política, nenhum privilégio para `anon`/`authenticated`).
- `network_distance_between` é interna (sem EXECUTE para clientes), só calcula para dois titulares com estado **derivado** `ACTIVE` e nunca devolve coordenada ou CEP.
- **Distância interna × exibida:** o valor com 0,1 km é só para ordenação interna futura; a exibição usa **faixas** (mesma cidade, até 25, 50, 100, 250, acima de 250 km — limiares propostos, a confirmar com os critérios quantitativos de D-16 antes do CI-04) e só é permitida com a descoberta aberta (`network_discovery_open()`, hoje false). Nenhum número individual é exibido.
- Sem promessa de anonimato absoluto; consultas repetidas serão limitadas no CI-04 (D-16).

### 16.6 Casos obrigatórios

| # | Caso | Distância calculável | Precisão | Exibível |
|---|---|---|---|---|
| 1 | Dois com CEP georreferenciado | sim, pelo município (CEP não é usado na V1) | MUNICIPALITY | só faixa, com descoberta aberta |
| 2 | CEP georreferenciado × só município | sim, pelo município | MUNICIPALITY | idem |
| 3 | Dois só com município | sim | MUNICIPALITY | idem |
| 4 | Mesmo município | não há número; relação SAME_MUNICIPALITY + teto | MUNICIPALITY (LOW) | faixa "mesma cidade" |
| 5 | Municípios distintos | sim, com incerteza | MUNICIPALITY (NORMAL/LOW) | faixa |
| 6 | Mudança de CEP | sim (usa o município atual); confirmação anterior invalidada | MUNICIPALITY | idem |
| 7 | CEP inconsistente | sim pelo município declarado; CEP fica UNVERIFIED (MISMATCH/NOT_FOUND) | MUNICIPALITY | idem |
| 8 | Provedor indisponível | sim pelo município; CEP UNVERIFIED, nova tentativa em 6 h | MUNICIPALITY | idem |
| 9 | Referência ausente | não (REFERENCE_MISSING) | — | não |
| 10 | Coordenada inválida/incompatível | recusada na carga e pela tabela → caso 9 | — | não |
| 11 | Revogação ou saída | não (NOT_PARTICIPATING pelo estado derivado) | — | não |
| 12 | Sem autorização de exibição | calculável só internamente | — | não (descoberta fechada; no CI-04, alcance dos dois e D-16) |

### 16.7 Implementação local e verificação

- **5410** (proposta): tabelas `geo_br_municipality_point` (vazia) e `collector_postal_check`; funções de serviço; regras puras (`network_haversine_km`, `network_geo_uncertainty_km`, `network_distance_classify`, `network_distance_band`, `collector_postal_check_due`); `network_distance_between`. Não altera 5407, 5408 nem 5409 (só a confirmação privilegiada escreve o status do CEP, como previsto no CI-01A).
- **5904** (proposta): 30 verificações somente leitura (22 vetores compartilhados com o TypeScript, serviço com titular fictício, distância sem participantes, privilégios).
- **5411** (pendente): carga gerada do retrato coletado pelo script do proprietário.
- **Edge Function** (não implantada) e **gatilho** em `saveLocationAction`, desligado por `MMKYU_POSTAL_RECHECK`.
- Static check 99 + 12 mutações, 0 falhas; testes 1609/1609 (5 novos de distância e consulta) + 6/6 da Edge Function; typecheck e ESLint sem erro. Nada executado em banco.

### 16.8 Dependências e riscos

- **Coleta do IBGE:** feita em 2026-12-06 e reconciliada código a código com a referência canônica: 5.570 de 5.571, com uma **exceção autorizada**, `5101837 — Boa Esperança do Norte (MT)`, ausente da malha devolvida pela API (edição não informada). Sem coordenada fabricada ou herdada; a localidade continua no cadastro e na rede; distância indisponível (`REFERENCE_MISSING`); correspondência por município, região e estado continua válida (códigos). A exceção é removida quando a fonte oficial trouxer o município. A referência de Sorriso e Nova Ubiratã pode refletir a divisão anterior. 5411 gerada offline, não executada. Procedência e hashes no README do pacote §5.
- **D-18** (fonte por CEP) — só se a precisão municipal se mostrar insuficiente.
- **Implantação:** Gates da 5410, da 5411 e deploy da Edge Function, cada um com autorização.
- **Riscos:** centroide de municípios muito extensos fica longe da área urbana (mitigado pela incerteza e pela evolução para sede municipal); ViaCEP sem SLA e sem garantia de cobertura (nunca bloqueia); mudança de malha do IBGE exige nova coleta (rara); custo zero na V1.

---


## 17. CI-01B-3a — Preparar meu perfil na Rede (CONCLUÍDO, 2026-12-07)

**Estado: CI-01B-3a CONCLUÍDO (2026-12-07).** Homologado pelo proprietário (interface, rascunho privado salvo e editável, "Todo o Brasil" persistente); 5412 implantada no LIVE (`run-20261207T025251Z`, PRE/5412/POST PASS); typecheck, ESLint, testes e build PASS. Configurações e Meu perfil reformulados em coluna central com cartões de corpo + rodapé de ação. Ativação, autorizações e descoberta seguem fora (CI-01B-3b). *Registro da implementação:*

Cartão "Rede de Conexão Inteligente" de Configurações passa a mostrar o estado real (`get_my_network_status`) e permite salvar apelido e alcance (cidade, região ou estado) num **rascunho privado** (`save_my_network_profile` → `PREPARING`), sem efeito na rede. Lista "Para participar" a partir das pendências do servidor: e-mail (com reenvio da confirmação), localização (atalho para Meu perfil), apelido e alcance, e documentos da Rede como "em preparação" enquanto não houver versão publicada. Aviso permanente: a ativação depende da publicação dos termos, da política e da declaração de maioridade, e a descoberta está fechada. Botão "Ativar participação" desabilitado com o motivo. Prévia "como outros verão você" só com apelido e município/UF (§5.2). Sem autorizações, sem ativação, sem pausa/saída, sem bairro, sem outros participantes. Código: `web/lib/network/network-ui.ts` (+ testes), `web/lib/network/load-my-network.ts`, `web/app/configuracoes/network-actions.ts`, `web/components/configuracoes/network-prepare-section.tsx`, `web/app/configuracoes/page.tsx`. Próximo: CI-01B-3b (textos publicados, autorizações, ativação, pausa, retomada, saída e homologação real). **Revisão de UX (2026-12-07, após homologação funcional):** apresentação com proposta de valor e uma ação, formulário focado com prévia ao vivo e exemplo do alcance no município do titular, rascunho salvo como "privado e ainda não ativo", pendências em linha compacta. **Alcance "Todo o Brasil":** D-03 emendada; 5412 implantada no LIVE e quarta opção na interface (pacote `database/proposals/2026-12-07-ci-01b-3a-country-reach/`).

## 18. CI-01B-3b — Documentos e experiência de adesão (CLOSED, 2026-12-07)

**Estado final (2026-12-07): CI-01B-3b CLOSED.** 5418 no LIVE (`run-20261207T233534Z`, PRE PASS → 5418 exit 0 → POST PASS), cópia canônica em `database/schema/`; documentos da Rede `2026-12` publicados (Termos = aceite, Política = ciência, Declaração 18+ = declaração), páginas `/legal/...` públicas com SHA-256, web `0a56576`. Homologação funcional do proprietário em produção: os três registros, ativar, pausar, retomar e sair PASS; conta de homologação terminou desligada. Descoberta fechada (`network_discovery_open()` = false); Rede só para adultos (5414); documentos gerais do cadastro não publicados. **CI-01B (CI-01B-1, CI-01B-2, CI-01B-3a, CI-01B-3b) ENCERRADO.** Acompanhamentos operacionais fora do escopo do CI-01B: monitoramento da reconferência do CEP em produção (§16), primeira exclusão real da P1 e vínculos das três contas de menores. **Próxima prioridade: CI-02 — Disponibilidade de exemplares.**

**Decisões institucionais aprovadas pelo proprietário (2026-12-07):** controlador Fabrício de Souza Sales, pessoa física (sem CNPJ presumido; validação tributária e operacional antes de monetizar); domínio `mmkyu.com.br`; suporte `suporte@mmkyu.com.br`; privacidade e direitos dos titulares `privacidade@mmkyu.com.br`; política de privacidade única da plataforma, com seção da Rede; Rede V1 gratuita e sem intermediação financeira.

**Minutas `2026-12` (não definitivas, em revisão jurídica):** `legal/termos-participacao-rede-2026-12.md`, `legal/politica-privacidade-2026-12.md`, `legal/declaracao-maioridade-2026-12.md`. Seguem pendentes: identificação do controlador nos textos, encarregado, prazos de resposta, retenção e exclusão, prestadores e transferência internacional, idade mínima geral, foro.

**Interface de adesão (local, sem commit):** cartão "Documentos da Rede" em Configurações com três registros distintos — aceite dos Termos, ciência da Política, declaração de maioridade —, versão visível em cada um e botão próprio (`grant_my_network_consent`). Ações da participação pelas funções da 5409: ativar (rascunho), pausar e sair (ativa), retomar e sair (pausada); sair pede confirmação com os efeitos (D-07, D-14). **Trava dupla da ativação:** um documento só é registrável quando o banco tem versão PUBLICADA **e** a versão consta em `APPROVED_DOCUMENT_VERSIONS` (`web/lib/network/network-documents.ts`, versão → endereço do texto aprovado), hoje vazio; o servidor repete a checagem antes de registrar, ativar ou retomar. Enquanto isso, os três documentos aparecem como "versão preliminar 2026-12 · em revisão", sem botão, e "Ativar participação" fica desabilitado com o motivo. Nada publicado, nenhum aceite registrado, banco inalterado, descoberta fechada.

**Separação aprovada pelo proprietário (2026-12-07):** cadastro no MMKYU = aceite dos Termos Gerais de Uso + ciência da Política de privacidade única, sem adesão automática à Rede e sem declaração 18+; adesão à Rede = aceite dos Termos da Rede + ciência da Política vigente quando ainda não registrada + declaração expressa de 18+. Minuta `legal/termos-gerais-uso-2026-12.md`. Implementação proposta, não executada.

**Cadastro inclusivo (Alternativa B, aprovada pelo proprietário em 2026-12-07):** menores de 18 anos podem usar o MMKYU desde o lançamento, só nos recursos adequados à idade; a Rede segue restrita a adultos elegíveis (18+), com bloqueio no servidor. Política etária e implementação incremental propostas, não executadas; Termos Gerais §4 ajustado.

**Política etária da V1 pública (APROVADA pelo proprietário, 2026-12-07):** cadastro a partir de 12 anos; 12 a 16 anos com vínculo de responsável legal (Lei 15.211/2025, art. 24); 17 anos com proteções apropriadas; menores de 12 em etapa futura; Rede exclusiva para 18+ com descoberta fechada; localização privada com CEP e compartilhamento público indisponíveis para menores; Termos Gerais e ciência da Política no cadastro. Mês e ano de nascimento classificam a faixa (não são verificação independente); a mudança de faixa só ocorre no 1º dia do mês seguinte ao do aniversário, para nunca antecipá-la. Na Rede, o servidor passa a exigir faixa 18+ registrada, além da declaração D-06 (mantida). Minutas ajustadas; implementação proposta, não executada.

**Fundação do cadastro geral (rodada A, 2026-12-07, local, não executada):** decisões do proprietário — mês e ano com mudança de faixa no 1º dia do mês seguinte ao aniversário; correção comprovada da faixa; vínculo com responsável até 16 anos sem presumir conta completa de colecionador; menores sem Rede, localização com CEP ou compartilhamento público; nenhuma criação ou exclusão automática de contas pendentes; convite parental e método de confirmação pendentes. Pacote `database/proposals/2026-12-07-platform-legal-age-foundation/` (5413: documentos gerais, perfil etário, gatilho do cadastro, capacidades restritivas por padrão; manifesto `2783076b…`). Web: `lib/platform/` (regras espelhadas e vetores compartilhados), cadastro com mês/ano (só adultos até o vínculo parental), tela "Antes de continuar" e verificação no AppShell. **Correção proporcional antes da publicação (aprovada pelo proprietário):** 5414 no mesmo manifesto (`d605d905…`) — recusa `AGE_RESTRICTED` para não adultos só ao gravar localização com CEP, tornar coleção pública e salvar/autorizar/ativar na Rede; colecionismo privado sem restrição por idade; **sem bloqueio global da API**. Cadastro aberto a 17 anos (com as proteções da faixa); 12 a 16 anos aguardam o fluxo parental.

**Estado: fundação do cadastro geral IMPLANTADA NO LIVE (2026-12-07).** 5413 + 5414 executadas (`run-20261207T164922Z`, manifesto `d605d905…`, PRE PASS → 5413 exit 0 → 5414 exit 0 → POST PASS), cópias canônicas em `database/schema/`; web `1762521` publicada antes; validação funcional em produção PASS (login, regularização etária, Coleções, Pokédex, Meu perfil, Configurações). Nenhum documento jurídico publicado; Rede com descoberta fechada e ativação bloqueada. **Pendências futuras:** (1) fluxo parental 12–16 (convite, confirmação, supervisão mínima, cadastro dessa faixa) — pendente de definição e revisão jurídica; (2) publicação dos documentos jurídicos (revisão, páginas públicas, migration de publicação, `APPROVED_*`); (3) exclusão de contas (P1), com procedimento operacional.

**Regularização assistida de contas existentes de menores (rodada A, 2026-12-07, local, não executada):** decisões do proprietário — preservar e regularizar as contas existentes de 4, 9 e 13 anos condicionado à validação jurídica; cadastro novo de menores de 17 fechado; convites indisponíveis para menores de 12; colecionismo privado preservado; Rede 18+, CEP e coleção pública como na 5414; sem módulo familiar. Pacote `database/proposals/2026-12-07-guardian-assisted-regularization/` (5415, manifesto `2822d837…`): vínculo do responsável registrado pelo suporte, regularização **fechada no banco** até a revisão jurídica; cartão em Usuários; minuta `legal/termo-responsavel-2026-12.md`.

**Abertura da regularização assistida (decisão do proprietário, 2026-12-07):** dispensado o parecer jurídico formal prévio; procedimento operacional — informação clara ao responsável (termo 2026-12), confirmação expressa por escrito, verificação razoável por segundo canal, registro rastreável. 5415 no LIVE (PASS, regularização fechada); 5416 preparada (abre a regularização; manifesto `86640c4f…`, não executada). Sem afirmação de revisão jurídica externa ou conformidade certificada.

**5415 implantada no LIVE (PASS, regularização fechada); cópia canônica em `database/schema/` (`3accf3d2…`).** Prazos adotados pelo proprietário (2026-12-07): resposta a pedidos de exclusão em até 5 dias úteis, **sem prazo fixo de efetivação** enquanto não houver procedimento executável; guarda da evidência de autorização durante o vínculo e por 12 meses após o encerramento, ressalvadas hipóteses justificadas. **Dependência material:** não existe hoje procedimento manual de exclusão de conta utilizável (o material do encerramento da conta TEST, CI-01B-2 §19, nunca foi executado e é histórico técnico); P1 — Encerramento de conta — permanece pendente.

**P1 — exclusão administrativa mínima (rodada A, 2026-12-07, não executada):** pacote `database/proposals/2026-12-07-p1-account-deletion/` (5417, manifesto `e3bdaece…`) e procedimento `docs/operations/account-deletion-runbook.md`; histórico etário apagado com a conta; evidência mínima do responsável conservada (pseudônimo, que não é anonimização; 12 meses); conclusão só após expurgo, Storage e Authentication. A 5416 aguarda a P1 operacional.

**P1 implantada (2026-12-07):** 5417 no LIVE (`run-20261207T200522Z`, PRE PASS → 5417 → POST PASS), cópia canônica em `database/schema/`; procedimento disponível; primeira exclusão real pendente de validação operacional (não é pré-requisito da 5416, decisão do proprietário).

**Estado em 2026-12-07 (closeout 5416 + 5417):** 5416 no LIVE (`run-20261207T201048Z`, PASS) — regularização assistida aberta, interface administrativa validada; 5417 no LIVE (`run-20261207T200522Z`, PASS) — P1 instalada, **primeira exclusão real não homologada**. Cópias canônicas em `database/schema/`. **Vínculos das três contas existentes de menores ainda não concluídos** (dependem da confirmação válida do responsável). Cadastro público de menores de 17 anos continua fechado.

**CI-01B-3b — publicação dos documentos da Rede (2026-12-07, preparada):** alternativa 2(a) aprovada; textos finais `2026-12` em `web/content/legal/`; páginas públicas `/legal/...` por versão; `build_5418.py` gera o registro do site e a migration 5418 com o mesmo sha256 (bloqueado até as confirmações pendentes da Política); cartão da Rede oculto para não adultos.

**Para liberar a ativação:** textos aprovados juridicamente; página pública de cada texto aprovado; migration de publicação (`network_consent_document` PUBLISHED com `content_sha256` do texto); inclusão da versão em `APPROVED_DOCUMENT_VERSIONS`; procedimento operacional de exclusão de conta (P1); conferência de "Confirm email" no Supabase Auth; homologação real.

## 19. CI-01-UX-01 — Jornada orientada de participação (CONCLUÍDO, 2026-12-07)

Refinamento só de apresentação, sem reabrir o CI-01B: mesmas funções da 5409, mesmos documentos e registros, mesmas regras etárias, de CEP, localização e privacidade; descoberta fechada. Nenhum SQL.

- **Um cartão, três etapas** (Configurações → Rede): 1. *Prepare seu perfil* (apelido, localização e alcance; e-mail confirmado entra aqui como pendência); 2. *Confirme sua participação* (os três registros separados — aceite dos Termos, ciência da Política, declaração 18+ —, cada um com versão, data e link para o texto); 3. *Ative sua participação* (ativar; depois pausar, retomar ou sair).
- **Estado derivado** por `networkJourney()` (`web/lib/network/network-ui.ts`): cada etapa fica concluída, atual, aguardando publicação ou futura; a etapa atual é a primeira não concluída e recebe `aria-current="step"`. Estados explicados ao colecionador: desligada, em preparação, pronto para ativar, participando, pausada e requer atenção.
- **Uma ação principal por estado**, dentro da etapa atual: criar o perfil → resolver a pendência → registrar o próximo documento (só ele em destaque) → ativar → (pausada) retomar. Pausar e sair ficam secundários.
- O checklist "Para ativar" e o cartão separado "Documentos da Rede" deixam de existir; com a etapa 2 concluída, os registros ficam recolhidos em "Ver registros". O formulário de apelido e alcance não mudou.
- **Ações da participação no rodapé do cartão** (participando e pausada): Pausar (contorno dourado, ícone de pausa), Retomar (dourado, ícone de play) e Sair da Rede (ícone de saída; no claro, contorno e leve fundo no tom de erro; no escuro, preenchido nesse tom com texto claro, por contraste), à direita da mensagem de privacidade; a etapa 3 mostra só desde quando está ativa ou pausada. Ativar continua dentro da etapa 3.
- **Homologação visual:** desktop em modo escuro **PASS** (proprietário, 2026-12-07). Mobile e modo claro **sem evidência de homologação**. Verificação automática: typecheck e testes de `lib/network` e `lib/legal` (40/40).

## 20. CI-02 — Disponibilidade de exemplares: premissas aprovadas e fundação CI-02A (CI-02A CONCLUÍDO, 2026-12-08)

**Estado final do CI-02A (2026-12-08): CONCLUÍDO.** 5419 v1.2 no LIVE (`run-20261208T015955Z`, PRE → 5419 → POST PASS), cópia canônica em `database/schema/`; validação funcional PASS pelo harness 5905 v1.2 (`run-20261208T021410Z`, `C2AOK`, 36/36, transação abortada, resíduo zero) e conferência posterior PASS (`run-20261208T021637Z`). Nada visível a terceiros; descoberta fechada. Pendências aceitas: prova de concorrência com duas conexões; impasse raro com escritores fora de ordem (aceito). **Próximo incremento: CI-02B — interface de classificação em massa.**

**CI-02B — decisões do proprietário (2026-12-08):** painel "Preparar cartas para troca" no Acervo, aberto pelo botão "Troca" (sem página nova), em três etapas (estratégia → prévia → confirmação) e abas Disponíveis, Protegidos e Avisos; na prévia nenhum candidato vem selecionado (revisto em 2026-12-08: nenhum exemplar entra na seleção sem ação explícita do colecionador; filtros só mudam a visualização) e nada é classificado sem confirmação expressa; desmarcar (não entra nesta operação) e "Não negociável" (protege) são ações distintas; os grupos por carta preservam os exemplares físicos; lotes com contagens reais e falha parcial transparente; categorias de contagem sem dupla contagem; selo e filtro "Para troca" na galeria ficam para outro incremento; a 5419 é a fonte canônica de elegibilidade e estratégias. **CI-02B-1 (rodada A, não executada):** leitura 5420 `get_my_trade_copy_details` — identificação por exemplar (carta, Set, número, variante, idioma, condição, imagem) dos ids devolvidos pela 5419; pacote em `database/proposals/2026-12-08-ci-02b1-trade-copy-details/`. **CI-02B-1 CONCLUÍDO (2026-12-08):** 5420 no LIVE (`run-20261208T031859Z`, PRE → 5420 → POST PASS), cópia canônica em `database/schema/`; validação funcional PASS (harness 5906 v1.1, `run-20261208T032114Z`, `C2BOK`, 12/12) e conferência posterior sem resíduo (`run-20261208T032146Z`); impressão das funções da 5419 idêntica em todos os gates (`b747e019…`). Ressalva aceita: a impressão da 5419 cobre só o código das funções. **Próximo: CI-02B-2 — painel de classificação em massa.** **CI-02B-2 (local, em homologação, 2026-12-08):** botão "Troca" na cápsula do cabeçalho do Acervo, ao lado de "Relatórios" → painel "Preparar cartas para troca" (lateral no desktop, tela cheia no celular) com abas Preparar, Disponíveis, Protegidos e Avisos; Preparar em três etapas (estratégia com contagens da 5419 e o que não entra, sem dupla contagem → prévia de todo o acervo paginada pela 5419 e identificada pela 5420, agrupada por variante + idioma com os exemplares físicos visíveis, seleção inicial vazia ("Marcar/Desmarcar filtrados" só nos exemplares visíveis; "Marcar todos" e "Desmarcar todos" globais e só por ação explícita), filtros por Set, idioma, raridade, condição e nome/número, desmarcar local × "Não negociável" com confirmação própria → confirmação e envio em lotes de 500 com as contagens efetivas e motivos, falha parcial com nova tentativa só dos pendentes); retirar da troca e remover proteção com seleção e confirmação; avisos com dispensa individual ou total; menores de 18 veem a restrição. Sem SQL, sem nova página, galeria e seleção da galeria intactas.

**CI-02B-2 CONCLUÍDO (2026-12-08) — homologação funcional do proprietário: PASS.** Somente frontend sobre a 5419 e a 5420, sem SQL novo e sem alteração das migrations. **Decisões canônicas:** (1) disponibilização em massa é voluntária, sempre com confirmação expressa e contagens efetivas do banco; (2) a seleção da prévia começa vazia — nenhum exemplar é selecionado sem ação explícita do colecionador; (3) filtros (Set, idioma, raridade, condição, nome/número) só mudam a visualização, nunca a seleção; "Marcar/Desmarcar filtrados" agem só nos exemplares visíveis, "Marcar todos"/"Desmarcar todos" na prévia inteira; (4) proteção ("Não negociar") e remoção da proteção são exclusivamente individuais, por exemplar físico; retirada da troca pode ser individual ou em massa; (5) raridade e condição são critérios de filtragem, nunca de proteção ou disponibilização automática; (6) exemplar disponível que entra em coleção ou fichário sai da troca com aviso ao titular, sem restauração automática; (7) a descoberta da Rede continua fechada — nada é visível a terceiros. **Evidências homologadas:** disponibilização de 3 exemplares no LIVE, consulta na aba Disponíveis e retirada dos mesmos 3; proteção e remoção da proteção individuais; busca alfanumérica SWSH095; filtros por Set, idioma, raridade e condição (visual); estratégias "Preservar um exemplar" e "Todos os exemplares livres"; preparação iniciando com zero selecionados; confirmação expressa e seleção persistente entre filtros; layout compacto final; revogação automática (Mismagius ex, disponível, colocada no fichário F00X pelo fluxo normal, saiu da aba Disponíveis com o aviso "Saiu da troca ao ser colocado num fichário", 08/12/2026); descoberta fechada; testes 60/60, typecheck e ESLint PASS. **Não comprovado nesta homologação (sem evidência explícita):** comportamento ao retirar depois o exemplar do fichário e persistência da dispensa de aviso. **Próximo:** páginas "Disponíveis para troca" e "Cartas protegidas" no menu principal (consultar, pesquisar e gerenciar classificações reutilizando a experiência do painel; proteção estritamente individual; retirada individual ou em massa); não iniciadas. CI-02B-3 não iniciado.

**CI-02B-4 — páginas de gestão (decisões do proprietário, 2026-12-08):** "Disponíveis para troca" e "Cartas protegidas" no menu Coleções, ambas sobre a leitura paginada 5421 (D1); Lista de desejos como referência visual; a 5419 continua a autoridade das classificações; proteção e remoção de proteção só individuais; retirada da troca individual ou em massa; as abas Disponíveis/Protegidos do painel viram atalhos para as páginas, mantendo as contagens (D2, na interface); a proteção privada continua acessível a quem já a tem, inclusive menores, e disponibilizar segue exigindo adulto pela 5419 (D3); descoberta da Rede fechada. **Fundação CI-02B-4a (5421 v1.1) — IMPLANTADA E VALIDADA (2026-12-08):** `get_my_trade_groups` (página de grupos variante + idioma de um estado, com busca igual à do painel, filtros por Set, idioma, raridade canônica e condição por exemplar antes de agrupar, ids dos exemplares físicos e totais do conjunto filtrado, ordem estável) e `get_my_trade_group_facets` (indicadores e opções); só leitura, SECURITY DEFINER, só o titular. Implantação `run-20261208T192249Z` (PRE → 5421 → POST PASS; impressão da 5419 `b747e019…` e 5420 intactas); harness 5907 v1.1 `run-20261208T192421Z` (`C4AOK`, 18/18, trava intacta, 1.736 ms, PostgreSQL 17.6); conferência posterior `run-20261208T192614Z` PASS sem resíduo; cópia canônica em `database/schema/`. Ressalvas aceitas: paginação por deslocamento sob alteração concorrente (inerente); lista de exemplares por grupo sem teto; custo proporcional aos exemplares classificados do titular, medido só até 2.004. **Interface da CI-02B-4a — página Disponíveis para troca: IMPLEMENTADA E HOMOLOGADA VISUALMENTE (2026-12-08).** `/colecoes/disponiveis-para-troca`, em Coleções → Gerenciar depois de Lista de desejos; lê só a 5421 (página de 60 grupos e indicadores do estado inteiro), com busca e filtros (Set, idioma, raridade, condição múltipla) guardados na URL; cabeçalho, indicadores (exemplares, cartas, Sets), grade, modo Selecionar e estados no padrão da Lista de desejos; cada cartão é carta + variante + idioma e abre os exemplares físicos (condição e data). Regras preservadas: retirada individual (detalhe) ou em massa (seleção expressa desta página, começa vazia, só os exemplares que atendem aos filtros, lotes de até 500 com contagens efetivas e nova tentativa só do não confirmado); "Não negociar" só por exemplar, com confirmação; toda escrita pela 5419 (`set_my_trade_classification`), sem regra de elegibilidade na interface; filtros só de visualização; releitura após cada ação; descoberta da Rede fechada. No painel "Preparar", a aba Disponíveis virou acesso à página, mantendo a contagem (D2); Preparar, Protegidos e Avisos inalterados (seletor, chips e envio em lotes extraídos sem mudança de comportamento). **Evidências:** página no ambiente local com os dados reais (6 exemplares, 4 cartas, 1 Set, contagens coerentes); referência visual, cabeçalho, indicadores, grade e barra de ações aprovados pelo proprietário; busca, filtros e seleção informados como satisfatórios (a captura mostra 2 exemplares selecionados e "Retirar (2)"); testes 173/173, typecheck e ESLint PASS. **Ainda sem evidência:** execução de uma retirada (individual ou em massa) e de "Não negociar" pela nova página — as duas usam a mesma ação da 5419 já homologada no painel, mas não foram exercidas aqui. **CI-02B-4b — página Cartas protegidas: IMPLEMENTADA (2026-12-08).** `/colecoes/cartas-protegidas`, em Coleções → Gerenciar depois de Disponíveis para troca; mesma tela, leitura (5421, estado NOT_NEGOTIABLE), filtros e indicadores da página Disponíveis (componente compartilhado `trade-groups-view`); sem seleção nem ação em lote; cada exemplar oferece só "Remover proteção" (5419 UNPROTECT, confirmação expressa, avisa que não disponibiliza); depois da remoção, a página consulta a própria 5419 (`get_my_trade_states` e `can_offer` da visão geral) e só então oferece "Disponibilizar para troca", com segunda confirmação — sem regra própria de elegibilidade, nunca automático; se a segunda operação falhar o exemplar fica sem marcação e a proteção não é restaurada. **Painel "Preparar cartas para troca" (decisão do proprietário, 2026-12-08, revoga D2):** as quatro abas voltam a ser internas — Preparar, Disponíveis, Protegidos, Avisos — com as listas e ações do CI-02B-2; barra em 4 colunas, sem rolagem nem ícone de link, navegável por teclado; sem contagem nas abas Disponíveis e Protegidos (totais dentro de cada aba; Avisos mantém o indicador). As páginas do menu continuam como acesso permanente. **Ajustes de navegação aprovados:** item de menu "Meus locais" renomeado para "Armazenamento" (só o menu; a página mantém "Meus Locais de Armazenamento") e cabeçalho da página compactado (Relatórios no canto superior). **Evidências:** página aberta com dados reais (indicadores, galeria, detalhe com "Remover proteção"); quatro abas internas, listas de Disponíveis (1.222 cartas · 3.190 exemplares) e Protegidos (33 cartas · 65 exemplares) e barra sem rolagem conferidas no navegador local; testes 1.426 PASS nos módulos afetados, typecheck e ESLint PASS. **Verificado só no código e em testes, sem execução real:** remover proteção e a disponibilização em dois passos pela página Cartas protegidas. **CI-02B concluído na implementação.** CI-02B-3 continua reservado às ações individuais em "Seus exemplares" (não iniciado). **Próximo: revisão do roadmap da Conexão Inteligente**, mantendo separadas CI-03 (solicitações e conexões) e CI-04 (matching).

**Premissas do proprietário (2026-12-07), requisitos obrigatórios do CI-02.** Substituem a possibilidade anterior (§4 regra 6, D-15) de disponibilizar exemplar alocado mediante aviso; o resto de C-53, C-54, C-101, D-15 e deste contrato continua valendo.

- **P1 — Elegibilidade por exemplar físico.** Só exemplares livres podem ser disponibilizados. Inelegível: associado a qualquer coleção, alocado em qualquer fichário digital, protegido como não negociável ou fora do acervo do titular. Inelegíveis não são candidatos selecionáveis, individualmente ou em lote.
- **P2 — Duas estratégias de seleção.** (A) preservar um exemplar de cada carta — só os excedentes, considerando os exemplares preservados em coleções/fichários e a identidade canônica variante + idioma; (B) todos os exemplares livres, inclusive cópias únicas. Geram candidatos, nunca disponibilidade automática.
- **P3 — Consentimento explícito.** Nenhuma disponibilização automática; toda operação, inclusive em lote, exige seleção e confirmação expressas.
- **P4 — Escala.** Classificação em lote é requisito central do CI-02B; a fundação suporta milhares de exemplares sem depender da página atual.
- **P5 — Proteção.** Três situações: sem marcação, disponível para troca, não negociável; proteção e disponibilidade mutuamente exclusivas; remover proteção exige ação expressa, nunca implícita para disponibilizar.
- **P6 — Reversibilidade.** Retirar individualmente ou em lote. Pausar ou sair da Rede preserva as classificações privadas e impede a futura visibilidade enquanto não participar.
- **P7 — Revogação automática sem restauração.** Associar a coleção ou alocar em fichário retira a disponibilidade na mesma operação; desvincular depois não a restaura. A organização segue normalmente; a interface informa a retirada discretamente.
- Mantidos: disponibilizar não altera inventário, coleção, fichário nem completude; preparar sem participar da Rede, sendo adulto; só o titular altera (EDITOR não); remover do acervo elimina a classificação; descoberta fechada; nada de contato, solicitação, negociação, reserva, matching, venda ou marketplace.

**Fundação CI-02A (rodada A, não executada):** `database/proposals/2026-12-07-ci-02a-trade-availability/` — 5419 (tabelas `trade_availability` e `trade_availability_revocation`, gatilho de integridade, quatro gatilhos P7 por instrução em `collection_allocation` e `collection_layout_slot_assignment`, sete funções do titular, duas leituras internas), PRE/POST, rollback, manifesto, static check (28/28, 20/20 mutações) e harness 5905 (36 verificações, preparado, não executado). **Auditoria CI-02A AUDIT-01 (2026-12-07): PASS COM RESSALVAS** — correção aplicada: o lote devolve o motivo de cada inelegível (protegido > coleção > fichário); ressalvas no README do pacote. **Revisão independente (2026-12-07): PASS COM RESSALVAS; achados 1, 2 e 4 corrigidos na 5419 v1.2** — contagens do lote decididas e gravadas numa só leitura com invariante (`TRADE_COUNT_MISMATCH` desfaz a chamada), POST confere a ligação completa dos gatilhos, harness compatível com documentos gerais publicados; risco de impasse com escritores fora de ordem aceito pelo proprietário. **5419 v1.2 IMPLANTADA NO LIVE (2026-12-08, `run-20261208T015955Z`, PRE → 5419 → POST PASS)**; cópia canônica em `database/schema/`; validação funcional (harness 5905) preparada, pendente de autorização. Decisões de implementação: "sem marcação" = ausência de linha; `PROTECT` vale para qualquer exemplar do acervo e sobrescreve a disponibilidade; na estratégia A, exemplar protegido conta como preservado e o exemplar mantido é o de melhor condição (depois o mais antigo); lote de até 500 com titularidade todo-ou-nada e inelegíveis contados sem efeito; avisos de retirada descartáveis pelo titular e limpos ao reclassificar. Detalhe e concorrência: README do pacote.

## 21. Conexão Inteligente — contrato funcional V1 (CI-04a → CI-03a → CI-03b → CI-03c → piloto → CI-04b)

**Estado (2026-12-08, v0.55, `CI-CONTRACT-CLOSEOUT-01`): base contratual fechada. NADA IMPLEMENTADO.** D-26 a D-29 aprovadas; autorização `WISHLIST_MATCHING` **preparada para revisão, não publicada** (§21.2). Decisão do proprietário: GO para a documentação; HOLD para implementação funcional, SQL e publicação da autorização. *(v0.54: consolidação documental, HOLD até as decisões então indispensáveis.)* Segurança, performance e experiência visual são requisitos inegociáveis. Preserva D-01 a D-17 (substitui apenas D-08, por D-22) e as fundações 5409, 5410, 5418, 5419, 5420 e 5421. Descoberta da Rede fechada (`network_discovery_open()` = `false`) até decisão e homologação específicas de abertura.

**Visão.** Colecionadores adultos, elegíveis e participantes voluntários da Rede veem, para cada carta da sua Lista de desejos (com autorização), quem a tem disponível para troca; podem solicitar conexão a partir dessa oportunidade e, depois do aceite, conversar pelo chat interno. **Não existe busca pública de usuários.** São eventos distintos e nunca automáticos entre si: **oportunidade identificada → solicitação enviada → conexão aceita → conversa iniciada**. A troca continua combinada entre os participantes, sem intermediação (C-101, Termos §9).

### 21.1 Matriz de decisões

| ID | Decisão | Estado |
|---|---|---|
| D-18 | Até **5 colecionadores distintos por carta desejada**; um colecionador ocupa no máximo uma posição por carta, mesmo com vários exemplares compatíveis | **APROVADA** |
| D-19 | Correspondência: variante exata; idioma igual ao do desejo, ou desejo sem idioma = qualquer idioma (§8); exemplar AVAILABLE pela 5419; elegibilidade calculada (5409) e autorização `WISHLIST_MATCHING` do interessado; elegibilidade do dono do exemplar; sem bloqueio em qualquer sentido; dentro do alcance dos dois (vale o menor, D-03) | **APROVADA** |
| D-20 | Ordenação principal pela **faixa de proximidade** (5410), nunca por distância exata | **APROVADA** |
| D-21 | **Filtro de condição** NM, SP, MP, HP, DM (múltipla seleção), temporário por carta na V1, **aplicado antes do limite de 5** ("só NM" traz os 5 mais próximos com NM) | **APROVADA** |
| D-22 | **Chat interno obrigatório na V1**, só após conexão aceita; texto; histórico; não lidas; sem anexos, imagens ou chamadas; nenhuma divulgação automática de e-mail, WhatsApp ou localização exata. Substitui D-08 | **APROVADA** |
| D-23 | **Ocultar oportunidade**: por carta desejada, persistente no servidor, reversível ("Ocultados"), sem notificar o ocultado, não é bloqueio, não afeta outras cartas; abre vaga para o próximo elegível (inclusive mais distante, sempre dentro do alcance autorizado); não contornável por atualização, paginação ou filtro | **APROVADA** |
| D-24 | Autorização da Lista de desejos com o texto literal do §21.2, desmarcada por padrão, registrada e revogável | **APROVADA** (publicação pendente, §21.2) |
| D-25 | Item principal expansível **"Conexão Inteligente"** no menu (§21.7) | **APROVADA** (implementação futura) |
| D-26 | **Privacidade geográfica: k = 5** participantes elegíveis por área, aplicado também à exibição do município; abaixo do mínimo, a área considerada é ampliada **somente dentro dos alcances autorizados pelos dois**; nenhuma contagem de participantes em áreas pequenas; nunca CEP, endereço ou distância exata. Distinto do máximo de 5 sugestões (D-18). Cinco participantes não garantem anonimato absoluto: os demais controles continuam valendo | **APROVADA** (v0.55; na v0.54: PROPOSTA) |
| D-27 | **Proteção contra mapeamento** (política inicial da V1, sujeita à homologação no piloto): no máximo **25 colecionadores distintos revelados por carta desejada** e **100 consultas de oportunidades por conta**, ambos em **janela móvel de 24 h**; limitação de frequência contra automação (valor numérico **a aprovar**, sem valor inventado); **sem limite à ação de ocultar** — o que se limita é a revelação de novas identidades; filtros, paginação, atualização, ocultação e remover/reincluir a carta **não reiniciam** os limites; reconsultar identidades já reveladas conta como consulta, sem consumir identidade nova; atingido o limite de exposição, nenhuma identidade nova até a janela renovar; contabilização e limites no lado confiável (banco), com testes de concorrência, reexecução e abuso | **APROVADA** (v0.55; na v0.54: PENDENTE); valor da limitação de frequência **APROVADO na v0.56: 10 consultas por conta em 60 s móveis**, cumulativo com 100/24 h e 25 identidades por carta/24 h (§21.13; na v0.55: PENDENTE) |
| D-28 | **Informações de uma oportunidade**, exclusivamente: apelido da Rede; carta e variante; idioma; faixa de proximidade permitida; **melhor condição disponível compatível com o filtro** (sem quantidade, mesmo com vários exemplares); município/UF só quando D-26 e as demais regras permitirem. Nunca: quantidade de exemplares, acervo, Lista de desejos, CEP, endereço, distância exata, e-mail, WhatsApp ou outro contato | **APROVADA** (v0.55; na v0.54: PROPOSTA) |
| D-29 | **Ordenação:** (1) faixa de proximidade, da mais próxima; (2) melhor condição compatível com o filtro; (3) desempate estável que não use nem permita inferir distância exata. O filtro de condição é aplicado **antes** da seleção dos cinco; a ordem não enfraquece D-26 | **APROVADA** (v0.55; na v0.54: PROPOSTA) |
| D-30 | CI-03b: retenção das mensagens, acesso administrativo às conversas, efeitos de pausa/saída nas conversas e novas versões dos Termos da Rede e da Política | **PENDENTE** (antes da CI-03b) |
| D-31 | **Par em bairro:** quando o menor alcance efetivo dos dois for `NEIGHBORHOOD`, o par só é elegível se **ambos** tiverem CEP confirmado, **ambos** tiverem a autorização de bairro (`SHOW_NEIGHBORHOOD`) vigente e os dois estiverem no **mesmo bairro**. Se qualquer condição falhar, o par não é elegível: nada de ampliar automaticamente para o município, nada de usar bairro sem a autorização correspondente. A capacidade de bairro independe do alcance que o outro escolheu. Ficam distintos: alcance escolhido, elegibilidade do par e granularidade exibida (o bairro nunca é exibido) | **APROVADA** (v0.56, 2026-12-09) |
| D-32 | **Filtro de condição (refina D-21):** as seis condições canônicas de `card_condition`, com os rótulos já homologados do produto (C-229, `web/lib/colecoes/card-condition.ts`): `M` → "M · Mint", `NM` → "NM · Near Mint", `LP` → "SP · Slightly Played", `MP` → "MP · Moderately Played", `HP` → "HP · Heavily Played", `DMG` → "DM · Damaged". Mint incluído. O filtro aplica só os códigos canônicos; nenhuma segunda taxonomia nem tradução divergente | **APROVADA** (v0.56, 2026-12-09) |

Continuam **fora da V1 inicial**: condição mínima persistida por item da Lista de desejos (D-12), estado **Reservado** (§4 regra 5), **reciprocidade avançada** (até existir autorização adequada) e anexos/chamadas no chat. Isso não dispensa o filtro temporário por condição (D-21), obrigatório na CI-04a.

### 21.2 Autorização da Lista de desejos (`WISHLIST_MATCHING`)

Texto aprovado (preservar literalmente):

> "Autorizo o MMKYU Collector a utilizar as cartas da minha Lista de Desejos para identificar oportunidades de troca com outros participantes elegíveis da Rede. Minha lista completa não será exibida a outros colecionadores. Posso retirar essa autorização nas Configurações."

- Em Configurações → Rede, desmarcada por padrão; consentimento expresso, com versão e data; revogável a qualquer momento sem sair da Rede (5409: revogar opcional não tira ninguém da Rede).
- Sem autorização, nenhum item da Lista de desejos gera oportunidade.
- **Cobertura:** o texto cobre o uso na CI-04a — só o próprio interessado vê as oportunidades; o dono do exemplar não é avisado; nada da lista é mostrado a terceiros. Ao **enviar** uma solicitação (CI-03a), o interessado revela por ato próprio a carta da oportunidade; isso decorre do envio, não da autorização. **Não cobre** reciprocidade (mostrar a alguém o desejo de outra pessoa) nem divulgação de contato pessoal.
- **Artefato preparado para revisão (v0.55):** `web/content/legal/rede-lista-desejos-2026-12.md` — mesma estrutura da declaração de maioridade (título, versão, "Texto da autorização" com o texto literal, "O que significa"). **Inerte:** não está no catálogo do site (`web/lib/legal/catalog.ts`), não tem sha256 aprovado (`published.generated.ts`), não está na lista do gerador da 5418 e contém o marcador `[[CONFIRMAR…]]`, que o gerador recusa — não há página pública, registro no banco nem aceite possível.
- **Publicação (HOLD, depende de revisão específica e autorização posterior):** 4º documento da Rede, `WISHLIST_MATCHING` versão `2026-12`, no padrão da 5418: retirar o marcador depois da revisão; incluir no catálogo (`LegalPurpose` ganha `WISHLIST_MATCHING`, endereço proposto `/legal/rede/lista-de-desejos/2026-12`); migration de publicação (`network_consent_document` PUBLISHED com `content_sha256` do texto, sem alterar as três linhas existentes); sha256 em `published.generated.ts`; inclusão em `APPROVED_DOCUMENT_VERSIONS`; checkbox em Configurações → Rede (desmarcada, aceite e revogação pelas funções da 5409). Termos da Rede §7.2 e Política ("autorizações opcionais") já preveem essa autorização; nenhum documento publicado é alterado.
- **Decisão de redação a confirmar na revisão:** o texto explicativo afirma que a autorização só pode ser dada por participantes da Rede (18+), coerente com §5.5 e com a 5409/5414.

### 21.3 Oportunidades — CI-04a

- **Matching:** para cada carta desejada (com `WISHLIST_MATCHING` concedida), até 5 colecionadores elegíveis distintos (D-18, D-19); filtro de condição aplicado no banco **antes** do limite (D-21); ordem D-29; um colecionador por carta.
- **Apresentação:** exatamente os campos de D-28; nada além.
- **Privacidade geográfica (D-26):** a faixa e o município exibidos respeitam k = 5; abaixo disso, a área exibida sobe de nível **só dentro do menor alcance autorizado pelos dois**; nenhuma contagem de participantes em área pequena; a ordem não usa nem deixa inferir distância exata.
- **Ocultação e reposição (D-23, D-27):** ocultar é livre e reversível, por usuário e carta, sem aviso ao ocultado e sem efeito de bloqueio; a vaga é reposta pelo próximo elegível (inclusive mais distante, dentro do alcance), **enquanto houver saldo de exposição** na janela de 24 h da carta (25 identidades distintas); sem saldo, a vaga fica vazia com um aviso honesto de que novas sugestões aparecem depois, sem revelar contagens.
- **Proteção contra mapeamento (D-27):** 25 identidades por carta e 100 consultas por conta, janelas móveis de 24 h, contadas no banco; nenhuma ação do cliente (filtro, paginação, atualização, ocultar, remover/reincluir a carta) reinicia contagem; identidades já reveladas podem ser reexibidas, contando como consulta; limitação de frequência com valor a aprovar.
- **Revalidação:** disponibilidade (5419) e elegibilidade (5409) recalculadas em cada leitura e de novo antes de qualquer solicitação (CI-03a).
- **Abertura:** a CI-04a pode ser homologada isoladamente (dados de teste), mas não é aberta a ninguém antes da regra do piloto (§21.11).

### 21.4 Solicitações e conexões — CI-03a

Preserva §5.3 e D-14: solicitação nasce de uma oportunidade; aceitar, recusar (silenciosa), ignorar; cancelar enquanto pendente; expira em 14 dias; uma pendente por par; 30 dias após recusa; elegibilidade, bloqueio e disponibilidade revalidados no envio e no aceite; pausa congela pendentes e mantém conexões; saída cancela pendentes e encerra conexões. Nenhuma mensagem livre antes da conexão confirmada (a mensagem curta por modelo do §5.3 continua opcional). Limites diários de envio (D-10) seguem RECOMENDADOS, a aprovar antes da CI-03a.

### 21.5 Central de Notificações

O sino atual do cabeçalho (`invites-inbox`) é **só a caixa de convites de coleção** — não é uma Central de Notificações geral. A central (solicitações recebidas, aceites, novas mensagens) será criada ou evoluída a partir dele **em incremento próprio**, antes ou junto da CI-03a/CI-03b, com contador acessível e sem notificação por e-mail na V1 (D-09).

### 21.6 Chat — CI-03b

Requisitos aprovados (D-22): só após conexão aceita; mensagens privadas de texto entre os dois; histórico; não lidas; notificação na Central; bloqueio impede novas mensagens; denúncia de usuário e de mensagem; nenhuma divulgação automática de contato ou localização. **Limite declarado:** a plataforma não consegue impedir de forma absoluta que alguém digite um contato pessoal numa mensagem; as medidas são ausência de divulgação automática, aviso na conversa, regra de conduta nos Termos e denúncia. **Pendentes (D-30):** prazo de retenção das mensagens; acesso administrativo (proposta: só a mensagem denunciada e o contexto da mesma conversa, com registro de quem acessou e quando); efeitos de pausa (proposta: conversa somente leitura) e de saída (proposta: conversa encerrada para os dois) — a aprovar; novas versões dos Termos da Rede (§8, §10) e da Política (conteúdo de mensagens como dado tratado) **antes** da CI-03b. Publicar nova versão obrigatória deixa os participantes atuais em `REQUIRES_ATTENTION` até o novo aceite (5409) — planejar a comunicação.

### 21.7 Navegação — item "Conexão Inteligente" (D-25)

Item principal expansível no menu lateral: **Oportunidades**, **Solicitações**, **Conversas**; no submenu, até **cinco conversas recentes** (avatar ou representação visual, apelido da Rede, prévia da última mensagem, indicador de não lidas, acesso direto), ordenadas pela última atividade, e **"Ver todas"**. Uma conexão só entra em Conversas depois de aceita **e** de a conversa começar; conexões aceitas sem mensagens ficam na área de conexões. Visual do chat inspirado na referência de mensageiro do proprietário, dentro da identidade MMKYU (navegação escura nos dois temas, dourado só para ação, seleção e não lidas). Prévia da última mensagem no menu: respeitar privacidade em tela compartilhada (texto curto, sem conteúdo de denúncia).

### 21.8 Moderação — CI-03c (proposta de política mínima, a aprovar)

Denúncia de usuário e de mensagem (motivo fechado + texto); fila administrativa mínima (D-11); medidas graduais (aviso → pausa forçada da participação → encerramento na Rede), com revisão a pedido; reincidência agrava a medida; abuso de solicitações e spam tratados pelos limites (D-10, D-27) e pela denúncia; retenção de evidências com prazo **a definir**. Nenhum limite ou prazo é adotado sem aprovação explícita.

### 21.9 Critérios de qualidade verificáveis

- **Segurança:** autorização explícita e revogável; isolamento por titular (A nunca lê dados de B fora dos campos de D-28) provado em harness para anon, autenticado, dono, outro e admin; elegibilidade calculada em cada operação relevante; bloqueio bilateral; limiar k = 5 (D-26); limites de exposição e consulta (D-27) contados no banco, com testes de concorrência (duas sessões simultâneas não ultrapassam 25/100), reexecução (repetir a chamada não consome identidade nova) e abuso (filtros, ocultar e remover/reincluir não reiniciam a janela); descoberta fechada até liberação específica.
- **Performance:** filtros, ocultações e saldo de exposição aplicados no banco antes do limite; leituras paginadas e limitadas; nenhum carregamento de dados de outros titulares além dos campos de D-28; contabilização de D-27 sem varrer histórico inteiro (janela móvel indexada); metas mensuráveis (latência por página de oportunidades e de conversa) **fixadas na rodada A da CI-04a** e homologadas com volume representativo.
- **Experiência visual:** carta como protagonista; consistência com Lista de desejos, Coleções e páginas de troca; responsivo (desktop, tablet, celular); estados vazios, de erro e "Rede fechada"/"poucos participantes" compreensíveis; chat inspirado nas referências aprovadas; acessibilidade e teclado (WCAG AA).

### 21.10 Critérios de aceite da CI-04a

1. **Autorização:** em Configurações → Rede, texto literal (§21.2), desmarcada por padrão, aceite com versão e data, revogável sem sair da Rede; sem ela, nenhuma oportunidade é calculada; quem não participa vê o estado "não aderiu". Só depois da publicação autorizada de `WISHLIST_MATCHING`.
2. **Correspondência (D-19):** variante exata; idioma igual ou desejo sem idioma; exemplar AVAILABLE (5419); interessado e dono elegíveis (5409); sem bloqueio; dentro do menor alcance dos dois — recalculado a cada leitura.
3. **Limite e unicidade (D-18):** no máximo 5 colecionadores por carta, cada um uma vez.
4. **Filtro antes do limite (D-21):** com "só NM", os 5 mais próximos com NM; vários filtros ao mesmo tempo.
5. **Ordenação (D-29):** faixa → melhor condição → desempate estável sem distância; prova de que trocar a distância real dentro da mesma faixa não muda a ordem.
6. **Apresentação (D-28):** exatamente os campos permitidos; prova de ausência de quantidade, acervo, desejos, CEP, endereço, distância e contato.
7. **Privacidade geográfica (D-26):** área com menos de 5 elegíveis não exibe município nem a faixa mais fina; a ampliação nunca ultrapassa o menor alcance autorizado; nenhuma contagem pequena exposta.
8. **Ocultação (D-23):** livre, persistente por usuário e carta, reversível em "Ocultados", sem aviso nem bloqueio, sem efeito em outras cartas; reposição pelo próximo elegível enquanto houver saldo.
9. **Mapeamento (D-27):** 25 identidades distintas por carta e 100 consultas por conta em 24 h móveis; filtros, paginação, atualização, ocultar e remover/reincluir não reiniciam; reconsulta de identidade já revelada não consome identidade nova; limite atingido não revela ninguém novo; provado com concorrência e reexecução; limitação de frequência conforme valor aprovado.
10. **Estados:** não aderiu, sem autorização, sem desejos, sem oportunidades, poucos participantes, limite de novas sugestões atingido, pausado, Rede fechada, carregando, erro.
11. **Harness** com usuários efêmeros em transação abortada cobrindo 2–9 e isolamento (anon, autenticado, dono, outro, admin); metas de desempenho da rodada A atingidas com volume representativo.
12. **Sem solicitação** nesta etapa (CI-03a).

**Pendências que ainda impedem iniciar a CI-04a:** o valor numérico da limitação de frequência (D-27) e a autorização para publicar `WISHLIST_MATCHING` após a revisão do artefato (§21.2). As metas de desempenho são fixadas na rodada A da própria CI-04a. *(Atualização v0.56: valor da D-27 aprovado e Rodada A preparada — §21.13; a publicação de `WISHLIST_MATCHING` passa a ser exigida antes da homologação com usuários reais, não antes da preparação e da validação dinâmica em laboratório.)*

### 21.11 Dependências

- **CI-03a:** oportunidades (CI-04a); Central de Notificações (§21.5); limites D-10 aprovados; expiração de 14 dias (tarefa agendada ou cálculo na leitura); revalidação no envio e no aceite. (§21.3, último item: a CI-04a não é aberta sem a regra do piloto.)
- **CI-03b:** conexões (CI-03a); D-30 decidido; novas versões dos Termos da Rede e da Política publicadas; Central de Notificações.
- **CI-03c:** denúncia e fila administrativa sobre a área administrativa existente; política do §21.8 aprovada.
- **Piloto fechado por convite — regra obrigatória de abertura (v0.55):** só pode ser autorizado depois de **todos**: (1) CI-04a concluída e homologada; (2) CI-03a concluída e homologada; (3) CI-03b concluída e homologada, com chat e notificações; (4) CI-03c concluída e homologada, com bloqueio, denúncias e moderação mínima; (5) documentos legais necessários publicados e aceitos; (6) testes de segurança, isolamento, privacidade e performance aprovados; (7) mecanismo específico de acesso por convite homologado (hoje `network_discovery_open()` é `false` fixo); (8) comunicação prévia adequada aos participantes que disponibilizaram cartas enquanto a descoberta estava fechada ("ninguém vê suas cartas por enquanto"). A descoberta permanece fechada durante todo o desenvolvimento. *(Na v0.54: "CI-04a + CI-03a como mínimo para abrir" — substituído.)*
- **CI-04b:** reciprocidade só com autorização própria; refinamentos (filtros por Set/faltantes, sugestão de disponibilizar repetidas).

CI-02B-3 continua reservado às ações individuais em "Seus exemplares".

### 21.12 Riscos residuais

Enumeração residual dentro dos limites aprovados (25 identidades por carta/24 h; contas múltiplas — mitigação: 18+, e-mail confirmado, limites por conta e homologação no piloto); identificação em áreas com exatamente k participantes (D-26 reduz, não elimina); valor da limitação de frequência ainda não aprovado; contato pessoal digitado no chat (mitigação, não prevenção absoluta); acesso administrativo a conversas (D-30); Rede vazia no começo (estados honestos); expectativa de troca automática (linguagem e eventos distintos); fila de moderação operada por uma pessoa; custo do cruzamento entre titulares (metas medidas antes de abrir); reaceite de Termos/Política na CI-03b.

### 21.13 Decisões complementares da CI-04a (2026-12-09, v0.56)

Aprovadas pelo proprietário nas rodadas `CI-04a-A01` e `CI-04a-A01-DECISION-CLOSEOUT-01`; implementação candidata (não aplicada) em `database/proposals/2026-12-09-ci-04a-opportunities/` (5422 v1.1, harness 5909 v1.1), com auditoria independente e correções registradas no README do pacote.

- **D-27 (valor):** 10 consultas por conta em 60 s móveis, cumulativo com 100 por 24 h e 25 identidades distintas por carta desejada em 24 h; contagem no banco; recusa não consome nada; nada reinicia as janelas.
- **C1:** a visão geral pode mostrar as cartas desejadas do próprio colecionador e orientações, sem identidades, contagens, indicação antecipada de oportunidade nem consulta oculta; consulta contabilizável = pedido efetivo de oportunidades para uma carta desejada (repetir, trocar filtro ou atualizar conta de novo); sem pré-carregamento nem atualização automática.
- **C2:** ocultar é livre, reversível, sem aviso ao ocultado, não conta consulta e funciona com os limites esgotados; a reposição vem na mesma operação; identidade nova consome saldo; sem saldo, ninguém novo; reexibir não reinicia janelas; a reposição revalida elegibilidade, alcance, bloqueio e privacidade geográfica.
- **C3:** a CI-04a só preserva o gancho do bloqueio bilateral; a descoberta continua fechada até o bloqueio da CI-03c implementado, validado e homologado, sem exceção temporária.
- **C4:** k = 5 na escada município → região geográfica imediata → UF → país, sempre dentro do menor alcance dos dois; país só com os dois em "Todo o Brasil"; nunca CEP, endereço, coordenada, distância ou contagem pequena; ordem D-29 sem distância exata.
- **D-31** e **D-32:** matriz §21.1.

### 21.14 Fundação da CI-04a implantada e primeira entrega visual (2026-12-10, v0.57)

**Fundação CONCLUÍDA E HOMOLOGADA no LIVE (`CI-04a-LIVE-CLOSEOUT-01`).** A 5422 v1.1 (sha256 `fce2800f…0c50c5e`) está aplicada, com cópia canônica byte a byte em `database/schema/5422_create_wishlist_opportunity_foundation.sql`. Evidências: PRE só `run-20261210T022434Z` PASS; aplicação `run-20261210T022611Z` (PRE PASS → 5422 exit 0 → POST PASS, 5 md5 iguais); harness 5909 `run-20261210T022902Z` (C4MOK, 44/44, failed_count 0, trap_intact, 1.529 ms, aborto intencional); conferência `run-20261210T023048Z` (POST PASS, 5 md5 iguais, vazias, descoberta fechada, `WISHLIST_MATCHING` não publicado). As decisões D-27, D-31, D-32 e C1–C4 (§21.13) estão implementadas como aprovadas. A §21.13 dizia "não aplicada"; o estado passa a ser este.

**Ressalvas (não homologado):**
- concorrência real entre sessões paralelas (as provas do harness são de sessão única; L.8 cobre a trava, sem disputa real);
- desempenho com volume representativo.

As duas são exigidas antes da abertura do piloto (§21.11, item 6). Por diretriz do proprietário, não há laboratório nem ambiente isolado; a forma de provar fica para a rodada que preparar o piloto.

**Primeira entrega visual — `CI-04a-UI-01` (PROPOSTA, a aprovar):**
- **Entrada:** página **Oportunidades**, primeiro item do grupo "Conexão Inteligente" (D-25). Solicitações e Conversas ficam fora até a CI-03.
- **Visão geral (C1):** as cartas da própria Lista de desejos, com a carta como protagonista, no padrão visual da Lista de desejos. Não mostra contagem, indicador, selo de "tem oportunidade" nem consulta prévia; nenhuma chamada às funções da 5422 acontece ao abrir a página.
- **Consulta por carta:** só por ato explícito do colecionador em uma carta. Chama `get_my_wishlist_opportunities` e mostra até 5 resultados, cada um com **exatamente** os campos de D-28: apelido, carta e variante (da própria entrada), idioma, melhor condição, faixa de proximidade e área no nível devolvido. Não há distância, quantidade nem identificadores internos; o `ref` é usado só para ocultar.
- **Filtro de condição (D-21, D-32):** as seis condições canônicas com os rótulos de C-229 (Mint incluído). Por padrão nenhuma vem marcada, o que significa todas; o filtro é aplicado no servidor antes do limite. Mudar o filtro é uma nova consulta e conta como tal.
- **Ocultar e reposição (C2):** a ação ocultar mostra a reposição na mesma operação. A lista "Ocultados" da carta traz apelido e data, com a ação reexibir. Quando não há saldo, um aviso honesto informa que novas sugestões aparecem depois, sem números.
- **Estados por `status`:**
  - OK com resultados ou vazio;
  - Rede fechada (`DISCOVERY_CLOSED`);
  - não participa / em preparação / pausado / saiu / precisa de atenção / não elegível;
  - sem autorização (`NO_AUTHORIZATION`);
  - carta não encontrada;
  - limite por minuto e limite diário, com tempo aproximado de espera;
  - carregando e erro.

  As mensagens usam a linguagem do colecionador, sem códigos.
- **Com a Rede fechada (estado real hoje):** toda consulta devolve `DISCOVERY_CLOSED` antes de qualquer cálculo. A página mostra as próprias cartas e, ao consultar, explica que as oportunidades serão liberadas no piloto e que ninguém vê as cartas nem a lista do colecionador por enquanto. Nada é fabricado nem simulado no LIVE.
- **Fora desta entrega:** autorização `WISHLIST_MATCHING` em Configurações (publicação em HOLD), solicitações, notificações, conversas, contagens e abertura da descoberta.
- **Critérios de aceite:**
  1. A visão geral não faz chamada às funções da 5422 nem mostra qualquer número ou indicador de oportunidade (conferido no código e na rede do navegador).
  2. A consulta só ocorre por ação explícita, e o resultado mostra só os campos de D-28. O mapeamento rejeita chave desconhecida, com testes.
  3. Os filtros mostram os seis códigos canônicos com os rótulos de C-229.
  4. Ocultar e reexibir chamam as funções da 5422 e refletem a reposição; a lista Ocultados funciona.
  5. Cada `status` tem estado e texto próprios (testes da função de mapeamento).
  6. Com a Rede fechada no LIVE, o estado "Rede fechada" é homologado pelo proprietário.
  7. A interface é responsiva (1366/768/375), funciona em claro e escuro, com teclado e foco visíveis, e respeita `prefers-reduced-motion`.
  8. `tsc`, testes e ESLint passam.
- **Dependências reais:**
  - já existentes: 5422 no LIVE, consultas da Lista de desejos e rótulos de condição;
  - decisões pendentes do proprietário:
    - (a) se o item de menu fica visível para todos com a Rede fechada ou só para o administrador até o piloto;
    - (b) se os estados com resultado podem ser homologados visualmente numa prévia administrativa protegida (`/experimental`), com dados **fictícios e rotulados como exemplo**. Sem isso, esses estados só são verificados por testes até a abertura.
  - Nenhum SQL novo é necessário.

### 21.15 Página Oportunidades — `CI-04a-UI-01` IMPLEMENTADA (2026-12-10, v0.58; homologação visual pendente)

**Decisões do proprietário** (atualizam pontualmente as propostas da §21.14 sobre visibilidade e prévia; o resto da §21.14 é mantido):
- **UI-D01 — visibilidade:** "Conexão Inteligente → Oportunidades" aparece só para o participante efetivo da Rede, mesmo com a descoberta fechada.
  - Participante efetivo: participação derivada `ACTIVE`, `eligible` em `get_my_network_status` (5409) **e** capacidade "Rede" do cadastro geral, que é só para adultos (`get_my_platform_status`, 5413/5414).
  - Não basta estar autenticado, e o administrador não ganha a seção por ser administrador.
  - O acesso direto à rota segue a mesma regra: quem não é participante vê só a explicação, sem nenhuma leitura da Lista de desejos nem da 5422.
  - A participação já existe e é canônica; nenhum estado novo foi criado. A pergunta da §21.14 (a) fica resolvida.
- **UI-D02 — só dados reais:** nada fictício na aplicação. Não há prévia administrativa: a pergunta da §21.14 (b) fica **negada**. Os estados com resultado são verificados apenas por testes automatizados, com fixtures que existem só no arquivo de teste.
- **UI-D03 — privacidade e descoberta fechada:** a página mostra só a própria Lista de desejos. Os resultados vêm apenas das funções homologadas da 5422, sem leitura direta de tabelas. `DISCOVERY_CLOSED` é exibido como tal.

**O que foi implementado:**
- **Rota:** `/conexao-inteligente/oportunidades`; `/conexao-inteligente` redireciona para ela.
- **Visão geral:** as cartas reais da Lista de desejos (`get_my_wishlist`, 5346), com imagem do catálogo, paginadas, sem nenhuma chamada à 5422 (C1). Há um estado vazio verdadeiro, com caminho para Pesquisa e Lista de desejos.
- **Diálogo por carta:**
  - **Cabeçalho:** a própria carta, marcada como "Sua carta desejada".
  - **Filtro:** as seis condições canônicas, com os rótulos de C-229; nenhuma marcada significa todas.
  - **Consulta:** só ao pressionar "Consultar". Mudar o filtro não reconsulta; a tela avisa para consultar de novo.
  - **Resultados:** "Colecionadores da Rede", até 5, com exatamente os campos de D-28.
  - **Ocultar:** a reposição chega na mesma operação; a lista "Ocultados" abre por gesto e permite reexibir.
  - **Estados:** cada status da 5422 tem texto próprio; resposta fora do contrato e falha de chamada também.
- **Leitura estrita (`lib/conexao/opportunities-core.ts`):** qualquer chave além de D-28 (contato, distância, quantidade, ids), mais de 5 resultados, ref repetida ou valor fora da escala recusa a resposta inteira, e nada é exibido.
- **Ações no servidor:** são as únicas que chamam a 5422 e revalidam a participação antes da chamada. Os logs não registram identificadores.

**Limitação real:** com a descoberta fechada, toda consulta retorna "A descoberta de oportunidades está em preparação". Ocultar, reexibir e Ocultados também retornam esse estado. Os estados com resultado só ficam observáveis depois da publicação de `WISHLIST_MATCHING`, da autorização em Configurações e da abertura homologada (§21.11).

### 21.16 Troca de Cartas — `CI-04a-UI-01-R2` (2026-12-10, v0.59)

**Decisões do proprietário:**
- **R2-D01 — nome:** "Troca de Cartas" no menu e no título da página, e "Consultar troca" na ação. Os textos auxiliares usam linguagem natural sobre troca. Rotas, funções e arquivos técnicos mantêm "oportunidades".
- **R2-D02 — grade:** mostra **somente** cartas com correspondência real identificada de forma autorizada, nunca a Lista de desejos inteira.
  - Não há correspondência fictícia nem consulta automática da 5422 ao abrir a página.
  - Sem correspondências legítimas, a página mostra um estado vazio verdadeiro.
  - **Revisão expressa de C1 (§21.13):** a visão geral deixa de mostrar as cartas da Lista de desejos. Permanecem: nenhuma consulta oculta, nenhuma contagem e nenhuma indicação antecipada.
- **R2-D03 — cartão:** só imagem real, nome, Card Set · número e a ação "Consultar troca". Variante e idioma passam para o painel, que identifica a carta com precisão (Card Set e número, variante, idioma).

**Análise da fundação (código da 5422 e da 5409):**

| Pergunta | Resposta | Base no código |
|---|---|---|
| A. Recuperar, sem nova consulta, as cartas que já tiveram correspondência | **Não** | As quatro funções públicas operam **uma entrada por chamada**. `get_my_wishlist_opportunities` executa o matching e consome D-27; `list_my_hidden_…` só lista ocultados. Nenhuma função lista as cartas com correspondência. |
| B. Persistência autorizada para montar a grade | **Não para o app** | `network_opportunity_reveal` e `network_opportunity_view` (com `last_refs`) guardam as identidades reveladas, mas têm RLS ligada, nenhuma política e nenhum privilégio para `anon`/`authenticated`. Além disso, um dado guardado estaria vencido: disponibilidade e elegibilidade precisam ser recalculadas a cada leitura (§21.3). |
| C. A Rede fechada impede a leitura | **Sim** | As quatro funções devolvem `DISCOVERY_CLOSED` antes de qualquer cálculo, e a conferência posterior confirmou as tabelas vazias. |
| D. Cumprir R2-D02 sem SQL novo | **Não** | Consequência de A, B e C. |

**O que foi implementado:**
- **Página:** não lê a Lista de desejos e não chama a 5422. Mostra o estado verdadeiro, conforme `discovery_open` de `get_my_network_status`, a mesma leitura memoizada que decide o acesso:
  - **busca fechada** (hoje): "A identificação de possibilidades de troca ainda não está disponível";
  - **busca aberta sem fonte de listagem:** "A lista de cartas com troca possível ainda não está disponível".

  Nenhum dos dois estados afirma que não existem trocas possíveis.
- **Grade e painel:** prontos para uma fonte autorizada futura. A grade tem colunas pela largura disponível (mínimo de 11 rem; 2 colunas no celular) e a ação dentro do cartão. O painel mostra variante, idioma, Card Set e número.
- **Cabeçalho:** compacto.

**Menor evolução necessária (PROPOSTA, não implementada; exige autorização e o ciclo STD-005):**
1. **Função de leitura `list_my_trade_cards()`** (SECURITY DEFINER, só `authenticated`, `DISCOVERY_CLOSED` com a Rede fechada).
   - Devolve só os `entry_id` da **própria** Lista de desejos cujas identidades **já reveladas** numa consulta explícita nas últimas 24 h (`network_opportunity_view.last_refs`) continuam elegíveis, disponíveis, dentro do alcance e não ocultadas, recalculado na leitura.
   - Não devolve apelido, área nem contagem e não revela identidade nova.
2. **Ponto de entrada explícito** "Consultar troca" no cartão da Lista de desejos: a primeira consulta de cada carta continua sendo um gesto do colecionador, sujeito a D-27.

**Impacto:**
- **Funcional:** a grade passa a conter só cartas com correspondência real e atual.
- **Privacidade:** informa ao próprio interessado que uma identidade que ele já viu continua disponível. É o mesmo conhecimento da reexibição; nada novo é revelado a ninguém.
- **Decisão pendente:** se essa leitura conta como consulta em D-27. A recomendação é não contar, porque não revela identidade.

**Alternativa rejeitada:** verificar automaticamente a existência de correspondência para todas as cartas da Lista de desejos. Seria mapeamento sem os limites de D-27 e indicação antecipada, o que C1 e R2-D02 proíbem.

### 21.17 Troca de Cartas habilitada — `CI-04a-R3` (2026-12-10, v0.60–v0.61; 5423 v1.1 homologada no LIVE em 2026-12-11, §21.18)

**Diretriz do proprietário:** Troca de Cartas é um destino principal do colecionador completista. Concentra possibilidades reais e autorizadas de troca e não duplica a Lista de desejos.

**Fluxo implementado:**
1. **Origem — Lista de desejos.** Cada carta ganha "Buscar troca", só para o participante efetivo (UI-D01), fora do modo seleção.
   - A ação abre o painel da carta; a consulta só acontece em "Consultar troca" (`get_my_wishlist_opportunities`, 5422, com D-27, filtros, ocultações e bloqueio).
   - Com a Rede fechada, a resposta é "busca fechada" e nada de terceiros é revelado.
   - Com resultado, o painel avisa que a carta fica em Troca de Cartas por 24 horas, enquanto houver disponibilidade.
2. **Destino — Troca de Cartas.**
   - Com a descoberta fechada, nada é chamado (o indicador vem de `get_my_network_status`).
   - Com a descoberta aberta, lê `list_my_trade_cards` (5423): só cartas com correspondência **já revelada** nas últimas 24 h e **revalidada** no banco, sem identidade nova e sem consumir D-27.
   - 5423 ausente: estado "listagem indisponível".
   - Lista vazia: "Nenhuma troca encontrada nas suas buscas recentes", que não afirma inexistência na Rede.
3. **Detalhes.** O painel nunca consulta sozinho: os colecionadores (D-28) aparecem só com "Consultar troca", que conta na cota. Não há reconsulta silenciosa.
4. **Saída da grade.** A carta sai quando nenhuma identidade revelada continua válida: disponibilidade, participação, consentimento, bloqueio, elegibilidade, alcance, ocultação, idioma, condição do último filtro ou fim das 24 h.

**Decisões registradas:**
- **R3-D01 (proprietário):** a leitura de correspondências já reveladas **não consome** D-27, desde que não revele identidade nova nem amplie a informação. Mantém paginação e limite de custo.
- **R3-D02 (hipótese adotada):** a validade das revelações é a janela móvel de 24 h de D-27. É compatível com D-26/D-28/C2: nenhuma área é exibida e os detalhes exigem consulta explícita.
- **R3-D03 (limitação explícita):** a grade cobre só o que as **buscas do próprio colecionador** encontraram. Não é a cobertura completa da Rede, e a linguagem da página diz isso. A descoberta proativa e consentida será decisão separada; esta limitação não é regra definitiva de produto.

**Correção (v0.61, `CI-04a-R3-CORRECTION-01`):** a correspondência passa a ser associada à **entrada** da Lista de desejos, e não à variante. A busca e a ocultação usam `search_my_wishlist_trade` e `hide_my_wishlist_trade`, que têm o mesmo núcleo e o mesmo D-27 da 5422 e registram os refs por entrada em `network_trade_match`, uma tabela privada. A grade lê só esse registro, de modo que uma busca de uma entrada nunca faz outra entrada da mesma variante aparecer. Detalhe no README do pacote, §6.

**Função complementar:** contrato completo no README do pacote `database/proposals/2026-12-10-ci-04a-r3-trade-cards/` (5423 v1.1, homologada — §21.18). Saída só com dados da própria entrada e do catálogo (12 campos), nunca de terceiros.

### 21.18 Troca de Cartas — 5423 v1.1 HOMOLOGADA no LIVE e R3 encerrada (2026-12-11, v0.62)

**Estado: CONCLUÍDA E HOMOLOGADA (`CI-04a-R3-LIVE-CLOSEOUT-01`).** A 5423 v1.1 (sha256 `87de43e6…bdb9b`) está aplicada no LIVE após auditoria independente e autorização do proprietário. A cópia canônica byte a byte está em `database/schema/5423_create_list_my_trade_cards.sql`. A §21.17 descreve a entrega; esta seção registra a homologação.

**Evidências:**

| Etapa | Run | Resultado |
|---|---|---|
| Implantação | `run-20261211T132934Z` | PRE PASS → 5423 exit 0 → POST PASS |
| Harness 5910 | `run-20261211T133100Z` | SQLSTATE `C4TOK`, `MS_C4T APROVADO`, 36/36, 0 falhas, `trap_intact`, 1.693 ms, aborto intencional (STOP previsto no passo 2) |
| Conferência posterior | `run-20261211T133226Z` | POST PASS: aplicada, corpos conferem, tabela privada e vazia, internas fechadas, públicas só `authenticated`, `search_path` vazio, sem sobrecarga, descoberta fechada, `WISHLIST_MATCHING` não publicado |

As invariantes da 5422 ficaram preservadas:
- funções `f835330ae83f0cf3bbd42beecdf3d429`;
- ACL `26defdc459b542509676f7bd6d8b610d`;
- tabelas `d41d8cd98f00b204e9800998ecf8427e` (vazias).

**O que a R3 entrega:**
- **Página Troca de Cartas**, só para o participante efetivo (UI-D01).
- **Integração com a Lista de desejos:** "Buscar troca" em cada carta.
- **Consulta explícita:** `search_my_wishlist_trade`, com o mesmo núcleo, as mesmas portas e o mesmo D-27 da 5422.
- **Persistência por entrada desejada:** `network_trade_match`, privada.
- **Leitura de correspondências reais já reveladas:** `list_my_trade_cards`.
- **Revalidação a cada leitura:** disponibilidade, participação, elegibilidade, consentimentos, alcance, ocultação, idioma e condição da busca.
- **Validade de 24 h.**
- **D-27 preservado:** a leitura não consome consulta nem revela identidade.
- **Nenhuma descoberta automática.**

**O harness 5910 provou (H01–H13):**
- associação por entrada, que corrige o defeito da v1.0;
- as duas entradas quando ambas foram buscadas;
- exclusão por idioma incompatível;
- revalidação de disponibilidade;
- ocultação e reposição;
- participação, elegibilidade e consentimentos;
- alcance geográfico e saída sem geografia;
- janela de 24 h;
- limites D-27;
- rede fechada;
- isolamento entre usuários;
- integridade da 5422.

**Não homologado:**
- concorrência real entre sessões paralelas;
- desempenho com volume representativo;
- funcionamento com a descoberta **aberta**: as públicas foram provadas só no estado fechado, e a composição aberta, por md5 de corpo e comparação estática.

Esses itens continuam exigidos antes do piloto (§21.11, item 6).

**Interface:** preservada como entregue na R2 e na R3, com o fluxo de consulta homologado visualmente pelo proprietário e o build local aprovado. Com a 5423 no LIVE, o retorno às funções da 5422 (para "função ausente") fica inerte.

**Próxima etapa (sequência preservada):** **CI-03a — solicitações e conexões** (§21.4). Dependências da §21.11 ainda abertas:
- limites diários de envio (D-10), a aprovar;
- Central de Notificações mínima (§21.5);
- expiração de 14 dias;
- revalidação no envio e no aceite.

**Oportunidade estratégica futura (registro, NÃO implementar): Alertas Inteligentes de Troca.**
- **Visão aprovada conceitualmente pelo proprietário:** ao acessar o MMKYU Collector, o participante recebe aviso de novas correspondências reais e autorizadas para cartas que deseja. Exemplo: "Encontramos possibilidades de troca para 5 das suas 23 cartas desejadas. Ver trocas."
- **Dependências:** consentimento específico, descoberta proativa (hoje vedada por C1, D-27 e R3-D03), Central de Notificações e regras de privacidade.
- **Nesta etapa:** nenhuma notificação artificial, e C1 e D-27 não mudam.

### 21.19 Solicitações de Conexão e Central mínima — `CI-03a` (2026-12-11, v0.63–v0.65; 5424 v1.1 homologada no LIVE, §21.20)

**Decisões do proprietário (`CI-03a-CONTRACT-01`, APROVADAS).** Completam a §21.4, a §21.5 e D-10:

- **CI03A-D01 — D-10:**
  - 10 envios por 24 h móveis; 5 por 24 h nos primeiros 7 dias de participação ativa, pelo marco canônico `activated_at` da 5409;
  - no máximo 20 pendentes enviadas;
  - uma pendente por par;
  - operações idempotentes;
  - independente de D-27.
- **CI03A-D02 — recusa silenciosa:**
  - para o destinatário, a recusa vale na hora;
  - o solicitante vê "Aguardando resposta" até o 14º dia e "Sem resposta" depois, igual à falta de resposta, sem notificação nem data que permita inferir a recusa;
  - novo envio ao mesmo destinatário 30 dias depois do fim visível, ou seja, criação + 44 dias, em recusa e em expiração.
- **CI03A-D03 — expiração:**
  - 14 dias corridos, com `expires_at` gravado no envio;
  - validade calculada pelo prazo e pelo estado, conferida na própria transação das ações;
  - vencida nunca gera conexão nem conta como pendente;
  - sem agendamento obrigatório; a pausa não congela o prazo.
- **CI03A-D04 — descoberta fechada × histórico privado:**
  - o fechamento normal bloqueia envio e aceite;
  - recusar, cancelar, listas, conexões e Central continuam;
  - uma suspensão administrativa por segurança (distinta) bloqueia tudo, inclusive a leitura.
- **CI03A-D05 — Central mínima:**
  - só N1 (nova solicitação recebida) e N2 (solicitação aceita); nada em recusa, expiração ou cancelamento;
  - sino único com a seção "Rede";
  - nenhum texto guardado; leitura independente da solicitação.

**Implementação (local; 5424 e harness 5911 preparados, NADA executado no LIVE):**
- **Pacote:** `database/proposals/2026-12-11-ci-03a-connection-requests/`, com:
  - 5424: 3 tabelas privadas, 15 funções e, como públicas, envio, aceite, recusa, cancelamento, listas, conexões, Central e marcar como lidas;
  - harness 5911, com 41 verificações e sentinela `C3ROK`/`C3RNO`;
  - static check com 56/56 mutações;
  - README com a matriz requisito → verificação.
- **Envio:** nasce só de uma correspondência revelada e ainda válida. Usa os mesmos predicados da 5423, sem enfraquecer nem duplicar os controles; o static check compara o texto.
- **Interface:**
  - "Solicitar conexão" no painel de cada colecionador revelado (Troca de Cartas e Buscar troca), com confirmação do que o outro verá;
  - página Conexão Inteligente → **Solicitações**: Recebidas, Enviadas e Conexões;
  - seção **Rede** no sino.
- **Antes do aceite, cada lado vê só:** apelido, "dentro do seu alcance" e a carta em comum (variante, idioma, condição).

**Regras derivadas** (conservadoras, para não criar diferença inferível; a confirmar na auditoria):
1. **Cancelamento:** segue a mesma espera de 30 dias depois do prazo.
2. **Par aberto no sentido inverso:** devolve "responder solicitação" se a outra estiver visível e pendente; senão, um estado genérico.
3. **Área antes do aceite:** "dentro do seu alcance" mais a faixa de proximidade (§5.2). A faixa sai só com k ≥ 5 elegíveis no município do solicitante (D-26, mesma condição do núcleo da 5422) e nunca vem com município, região, UF, bairro ou distância. Ajuste da `CI-03a-AUDIT-PREP-01`.
4. **Revogar `WISHLIST_MATCHING`:** não cancela o que já foi enviado.
5. **Desejo removido:** cancela a solicitação.
6. **Alcance:** reexigido só no envio.
7. **Retenção:**
   - histórico encerrado visível por 30 dias;
   - exclusão física diária por pg_cron (`network-requests-daily-purge`): 90 dias após o fim visível ou, para as aceitas, após o fim da conexão;
   - nenhuma preservação de segurança antes da CI-03c (§21.8).

   Ajuste da `CI-03a-AUDIT-PREP-01`: antes, a exclusão dependia de um novo envio do titular.

**Aceite (correção `CI-03a-AUDIT-FIX-01`):** a disponibilidade é revalidada sobre a carta em comum **apresentada**: mesma variante, idioma e condição registrados no envio, do próprio destinatário, `AVAILABLE`. Qualquer exemplar equivalente serve. Sem exemplar compatível, a solicitação termina como indisponível, sem conexão e sem N2.

**Limitação:** com a descoberta fechada, pendentes não podem ser aceitas, e o prazo corre.

**Não homologado:**
- execução da 5424 e do 5911;
- concorrência real entre sessões;
- desempenho representativo;
- homologação visual com dados reais, que só aparecem após a abertura.

Chat (CI-03b), moderação (CI-03c) e Alertas Inteligentes continuam fora.

### 21.20 CI-03a HOMOLOGADA no LIVE e encerrada (2026-12-11, v0.66)

**Estado: CONCLUÍDA E HOMOLOGADA (`CI-03a-LIVE-CLOSEOUT-01`).** A 5424 v1.1 (sha256 `f4d40ce8…b5fa`) foi aplicada após auditoria independente e autorização do proprietário. A cópia canônica, byte a byte, está em `database/schema/5424_create_connection_requests.sql`. A §21.19 descreve as regras; esta seção registra a homologação.

| Etapa | Run | Resultado |
|---|---|---|
| Implantação | `run-20261211T185903Z` | PRE PASS → 5424 exit 0 → POST PASS |
| Harness 5911 v1.2 | `run-20261211T190215Z` | `C3ROK`, `MS_C3R APROVADO`, 50/50, 0 falhas, `trap_intact`, 1.347 ms, aborto intencional (STOP previsto) |
| Conferência posterior | `run-20261211T190545Z` | POST PASS: aplicada, corpos conferem, agendamento, definer só nas públicas, descoberta fechada, internas fechadas, públicas só `authenticated`, `search_path` vazio, sem sobrecarga, tabelas privadas e **vazias** (sem resíduo do harness), `WISHLIST_MATCHING` não publicado |

**Invariantes da base preexistente** (5409/5422/5423 intactas):
- funções `1e907a7c30485284b543fbb7afd849f2`;
- ACL `72b73b0d1e264a2be9869886c5d44389`;
- tabelas `d41d8cd98f00b204e9800998ecf8427e`.

**O que a CI-03a entrega:**
- **Solicitar conexão** a partir de uma correspondência válida (5423), com confirmação.
- **Solicitações:** Recebidas, Enviadas e Conexões.
- **D-10:** 10 por 24 h, 5 nos primeiros 7 dias, 20 pendentes, 1 por par, idempotência.
- **Recusa silenciosa:** indistinguível da falta de resposta.
- **Prazos:** expiração em 14 dias; reenvio a partir do 44º dia.
- **Aceite:** revalida a carta em comum apresentada (variante, idioma e condição).
- **Histórico privado** com a descoberta fechada; envio e aceite bloqueados.
- **Central mínima:** N1 e N2.
- **Faixa de proximidade** antes do aceite (D-26).
- **Retenção:** ocultação aos 30 dias; purga diária por pg_cron (`network-requests-daily-purge`, 03h25 UTC) aos 90 dias.

**Não homologado:**
- funcionamento com a descoberta aberta: envio e aceite foram exercitados pelos núcleos, com as públicas provadas só no estado fechado;
- concorrência real entre sessões: provadas só as garantias estruturais;
- desempenho em escala.

**Pendência visual (não bloqueadora):** o participante pausado acessa Solicitações pelo endereço direto, mas o item de menu e a seção Rede do sino não aparecem durante a pausa.

**Próxima etapa (sequência preservada):** CI-03b — Conversas entre Colecionadores (§21.6). A recomendação de escopo está no relatório desta rodada. D-30 (retenção, acesso administrativo, pausa e saída nas conversas) e as novas versões dos Termos da Rede e da Política continuam sendo pré-requisito antes de implementar.

### 21.21 Conversas entre Colecionadores — `CI-03b` (2026-12-11, v0.67; implementação local, nada no LIVE)

**Estado: IMPLEMENTADA LOCALMENTE, NÃO HOMOLOGADA (`CI-03b-IMPLEMENTATION-01`).** O pacote está em `database/proposals/2026-12-11-ci-03b-conversations/`: 5425, harness 5912 (25 verificações, sentinela `C3COK`), PRE/POST/rollback e static check (53/53 mutações). Nada foi executado no LIVE.

**Decisões D-30 aprovadas pelo proprietário** (detalhe no README do pacote, §1):

| Decisão | Regra |
|---|---|
| CI03B-D01 | Retenção: cada mensagem por 12 meses (janela móvel individual). Conversa encerrada: só leitura por 30 dias para quem permanece autorizado; exclusão física aos 90 dias. "Apagar conversa para mim" é individual. A exclusão da conta é proporcional. As evidências de denúncia ficam separadas, na CI-03c. A purga é diária (pg_cron) e independe de atividade. |
| CI03B-D02 | Privacidade: conteúdo privado entre os dois. Sem leitura administrativa rotineira, painel ou busca global; sem exposição automática de contato ou localização. Não se afirma criptografia de ponta a ponta; o acesso técnico privilegiado é reconhecido. Ids preparados para a CI-03c. |
| CI03B-D03 | Estados: ativa; pausa (só leitura para os dois, aviso neutro); saída (quem fica lê 30 dias, quem saiu perde o acesso); conexão encerrada (30 dias); bloqueio (interrupção imediata, sem expor o autor nem o motivo); descoberta fechada (lê, não envia); suspensão (nem lê nem envia). |
| CI03B-D04 | Só texto, até 1.000 caracteres. Limites de 60 por hora por conta e 20 por minuto por conversa. Idempotência, paginação e não lidas. Sem anexos, imagens, áudio, chamadas, localização ou mensagens automáticas. |
| CI03B-D05 | N3 "nova mensagem": privada, sem prévia do conteúdo. Uma notificação ativa por conversa, rearmável. Contadores de mensagens não lidas e de notificações não lidas são separados. N1/N2 preservadas. |

**Portas:**
- Envio: descoberta (`network_discovery_open`), suspensão (`network_connection_suspended`) e a nova `network_conversations_open()`. Esta permanece `false` e só muda por migration, depois da publicação e do aceite dos novos Termos e Política, após a CI-03c e antes do piloto.
- Os Termos e a Política da próxima versão (CI-03a/b/c) estão preparados como rascunhos inertes (`web/content/legal/*-proxima-versao.md`), fora do catálogo e não publicados.

**Interface:**
- Item de menu "Conversas" e até 5 conversas recentes no painel lateral.
- A conversa aparece a partir da primeira mensagem; histórico paginado.
- O cabeçalho mostra a carta em comum e o apelido.
- Contagem de não lidas, estados de envio e aviso de privacidade.
- Botão "Abrir conversa" nas Conexões.
- N3 na seção Rede do sino.

**Correção dirigida (`CI-03b-AUDIT-FIX-01`, v0.68; 5425 v1.1, nada no LIVE):** a auditoria independente deu NO-GO à v1.0 por dois achados, corrigidos sem mudar D-30. Detalhe no README do pacote, §7.
- **Achado A:** a exclusão da conta não apaga mais o histórico do outro participante.
  - As referências ao titular são anonimizadas (FKs `set null`) e a autoria passa a ser pelo lado, sem identidade.
  - A conversa fica encerrada: leitura por 30 dias para quem fica e exclusão aos 90 dias, ou imediata sem participantes.
  - A chave pública é estável, e a mensagem continua capturável pela CI-03c dentro da janela.
- **Achado B:** a Central (N1/N2/N3) tem escopo por identidade.
  - Trocar ou sair zera o estado.
  - Uma resposta antiga ou de outra sessão é descartada.
  - Marcar como lida exige a mesma sessão.

**Pendências para a homologação:**
- execução autorizada PRE → 5425 → POST, harness 5912 (29 verificações) e conferência;
- prova dinâmica do bloqueio e da suspensão (depende da CI-03c);
- concorrência real e escala;
- inspeção visual (claro/escuro, responsivo, teclado).

### 21.22 CI-03b HOMOLOGADA no LIVE e encerrada (2026-12-11, v0.69)

**Estado: CONCLUÍDA E HOMOLOGADA (`CI-03b-LIVE-CLOSEOUT-01`).** A 5425 v1.1 (sha256 `50f61b8e67fd6c0871c7f3da21d77b5b1819dc3a2f97c0aae0fa18afc4f1ede8`) foi aplicada depois da auditoria independente e da autorização do proprietário. A cópia canônica, byte a byte, está em `database/schema/5425_create_conversations.sql`.

| Etapa | Run | Resultado |
|---|---|---|
| Implantação | `run-20261211T203524Z` | PRE PASS → 5425 exit 0 → POST PASS |
| Harness 5912 v1.1 | `run-20261211T203654Z` | `C3CNO`, 25/26, falha X.1 (23503): a fixture não removia o inventário provisionado pelo trigger 5002 (FK `RESTRICT`) antes de excluir os usuários de teste. É defeito do harness, não da 5425. |
| Conferência após a falha | `run-20261211T203827Z` | POST PASS |
| Harness 5912 v1.2 (correção só da fixture) | `run-20261211T210745Z` | `C3COK`, `MS_C3C APROVADO`, 29/29, 0 falhas, `trap_intact`, 432 ms, aborto intencional |
| Conferência final | `run-20261211T211232Z` | POST PASS (manifesto `CI03B_HARNESS_AFTER_V12_MANIFEST.txt`) |

**Indicadores da conferência final**, todos `true`:
- aplicada;
- corpos conferem;
- `exclusao_anonimiza`;
- agendamento;
- tabelas privadas e vazias (sem resíduo do ensaio);
- internas fechadas;
- públicas só para `authenticated`;
- definer só nas públicas;
- `search_path` vazio;
- sem sobrecarga;
- descoberta fechada;
- conversas fechadas;
- `WISHLIST_MATCHING` não publicado.

**Assinaturas:**
- funções `be64b6fa27e22ec3da9f9382fc409ec6`;
- ACL `1016605d394af89130867adeeac54ff1`;
- tabelas `d41d8cd98f00b204e9800998ecf8427e`.

**O que a CI-03b entrega (D-30, CI03B-D01 a D05, §21.21):**
- **Conversas:** privadas entre os dois participantes de uma conexão aceita (5424), criadas na primeira mensagem.
- **Mensagens:** só texto, 1 a 1.000 caracteres; idempotentes; histórico paginado, com a carta que motivou a conexão.
- **Limites:** 60 mensagens por hora por conta e 20 por minuto por conversa.
- **Retenção:**
  - 12 meses por mensagem;
  - conversa encerrada: leitura por até 30 dias para quem permanece autorizado e exclusão física aos 90 dias;
  - "apagar para mim" individual;
  - purga diária (pg_cron).
- **Exclusão da conta:**
  - o titular é anonimizado (FKs `set null`, autoria por lado);
  - o contexto do outro participante é preservado pelos mesmos prazos;
  - a conversa é excluída de imediato quando ninguém mais participa.
- **Estados:** pausa (só leitura para os dois); saída (quem fica lê por 30 dias, quem saiu perde o acesso); conexão encerrada ou bloqueio (encerrada, sem expor o autor nem o motivo); suspensão (nem leitura nem envio).
- **Portas:** descoberta fechada (lê, não envia); conversas reais desabilitadas por `network_conversations_open() = false` até a publicação e o aceite dos novos Termos e Política.
- **Central N3:** sem conteúdo, uma por conversa, rearmável; contadores separados; N1/N2 preservadas.
- **Isolamento da Central por conta autenticada:** trocar de conta, sair ou receber uma resposta antiga não expõe dados de outra conta.
- **Interface:** Conversas, até 5 conversas recentes no menu, não lidas e estados de indisponibilidade.

**Ainda NÃO homologado para o piloto:**
- concorrência real entre sessões;
- desempenho com volume representativo;
- descoberta aberta;
- controles finais de bloqueio, denúncia e moderação (CI-03c);
- prova dinâmica do bloqueio e da suspensão, cujas funções-gancho ainda são constantes;
- publicação e aceite dos novos Termos e Política (atualização única abrangendo CI-03a, CI-03b e CI-03c, com validação jurídica).

**Próxima etapa:** CI-03c — Bloqueio, Denúncias e Moderação.

### 21.23 Bloqueio entre Colecionadores — `CI-03c-1` (2026-12-12, v0.70; implementação local, nada no LIVE)

**Estado: IMPLEMENTADA LOCALMENTE, NÃO HOMOLOGADA (`CI-03c-1-IMPLEMENTATION-01`).** O pacote está em `database/proposals/2026-12-12-ci-03c-1-blocking/`: migration 5426, harness 5913 (29 verificações, sentinela `C3KOK`), PRE/POST/rollback e static check (45/45 mutações). A CI-03c é dividida em CI-03c-1 (bloqueio) e CI-03c-2 (denúncias e moderação).

**Decisões aprovadas** (D1–D7 e R1–R4; detalhe no README do pacote, §1):

| Decisão | Regra |
|---|---|
| D1 | Bloqueio bilateral imediato em oportunidades, Buscar troca, solicitações, aceite, conexão, conversas, mensagens e N1/N2/N3. O bloqueado não recebe autor nem motivo. |
| D2/R1 | Quem bloqueou lê a conversa por até 30 dias, só leitura; o bloqueado não lê; ninguém envia. |
| D3/R2 | Desbloquear não restaura solicitações, conexão, envio, histórico nem notificações. A reconexão exige nova solicitação e novo aceite; a conversa nova é independente. |
| D4/R3 | Bloqueio ativo enquanto válido e as contas existirem; desfeito: 90 dias, depois purga. A regra entra na atualização única dos Termos e da Política e depende de validação jurídica. |
| D5/R4 | O bloqueio vale só para a Rede, sem associação com a identidade do compartilhamento de coleções. |
| D6 | Bloqueios mútuos são independentes; enquanto houver qualquer bloqueio ativo, a interação fica impedida; no mútuo, ninguém lê. |
| D7 | Bloquear não apaga mensagens, solicitações nem registros sujeitos a retenção; preservação de evidências fica para a CI-03c-2. |

**Implementação:**
- Tabela `network_block`: um registro por bloqueio, um ativo por sentido. Marcas de conversa por lado, sem identidade.
- Três funções homologadas substituídas por `create or replace` controlado na 5426 (corpo homologado conferido antes; rollback restaura byte a byte):
  - `network_opportunity_blocked`: impedimento simétrico do bloqueio vigente;
  - `network_request_status`: histórico do par, nada volta;
  - `network_conversation_view`: leitura direcional pelas marcas.
- `network_connection_suspended()` continua sendo só a suspensão administrativa global.
- Interface:
  - "Bloquear colecionador" na conversa, em Conexões, nas Solicitações e nas Oportunidades;
  - Configurações → Rede → Colecionadores bloqueados.
- Rascunhos não publicados dos Termos e da Política atualizados.

**Pendências para a homologação:**
- execução autorizada PRE → 5426 → POST, harness 5913 e conferência;
- desempenho com volume representativo;
- concorrência real;
- inspeção visual.

### 21.24 CI-03c-1 HOMOLOGADA no LIVE e encerrada (2026-12-11, v0.71)

**Estado: CONCLUÍDA E HOMOLOGADA (`CI-03c-1-LIVE-CLOSEOUT-01`).** A 5426 (sha256 `5e2b796780c574537b8c74edd17896c1f67f64ffd6d1c5d540c6b0f033b4fe94`) foi aplicada depois da auditoria independente, incluindo a correção da recuperação segura, e da autorização do proprietário. A cópia canônica, byte a byte, está em `database/schema/5426_create_collector_blocking.sql`.

| Etapa | Run | Resultado |
|---|---|---|
| Implantação | `run-20261211T220936Z` | PRE PASS → 5426 exit 0 → POST PASS |
| Harness 5913 | `run-20261211T221141Z` | `C3KOK`, `MS_C3K APROVADO`, 29/29, 0 falhas, `trap_intact`, 725 ms, aborto intencional |
| Conferência final | `run-20261211T221433Z` | POST PASS (tabelas vazias: sem resíduo do ensaio) |

**Assinaturas:**
- funções `b65e498759592e80cf242238dcc24a53`;
- ACL `c5475b252fdd97cb0dba8b1549610c22`;
- tabelas `d41d8cd98f00b204e9800998ecf8427e`.

**O que a CI-03c-1 entrega (§21.23):**
- **Impedimento bilateral:** o bloqueio vale nos dois sentidos para oportunidades, Buscar troca, solicitações, aceite, conexão, mensagens e N1/N2/N3. O bloqueado não recebe autor nem motivo.
- **R1:** quem bloqueou lê a conversa por até 30 dias, só leitura, sem enviar; o bloqueado não lê.
- **R2:** desbloquear não restaura conexões, solicitações, conversas nem notificações anteriores. A reconexão exige nova solicitação e novo aceite, e cria uma conversa nova.
- **R3:** bloqueios desfeitos ficam guardados por 90 dias, sujeitos a validação jurídica. Bloqueios ativos duram enquanto válidos e as contas existirem.
- **R4:** o bloqueio vale só na Rede, sem associação com o compartilhamento de coleções.
- **Bloqueios mútuos:** são independentes; no mútuo, ninguém lê.
- **Marcas históricas:** as marcas da conversa são preservadas e, por lado, sem identidade. Quem foi bloqueado não volta a ler, nem depois do desbloqueio nem se o autor excluir a conta.
- **Rollback:** a proteção contra rollback destrutivo vale assim que houver registros de bloqueio. O rollback só é admissível sem nenhum bloqueio (ativo ou desfeito retido), sem marcas e sem conexões encerradas por bloqueio; depois do uso real, a recuperação preserva os registros, preferencialmente por migration corretiva.

**Não está aberta aos usuários:** a descoberta e as conversas reais continuam fechadas. Os novos Termos e Política (atualização única abrangendo CI-03a, CI-03b, CI-03c-1 e CI-03c-2) não foram publicados.

**Ainda não homologados para o piloto:**
- concorrência real entre sessões;
- desempenho com volume representativo;
- inspeção visual e build da interface;
- controles da CI-03c-2.

**Próxima etapa:** CI-03c-2 — Denúncias e Moderação.

### 21.25 Denúncias, Evidências e Moderação controlada — `CI-03c-2a` (2026-12-13, v0.72; implementação local, nada no LIVE)

**Estado: IMPLEMENTADA LOCALMENTE, NÃO HOMOLOGADA (`CI-03c-2a-IMPLEMENTATION-01`).** O pacote fica em `database/proposals/2026-12-13-ci-03c-2a-reports/`, com a migration 5427, o harness 5914 (27 verificações, `C3DOK`), PRE, POST, a guarda e o rollback protegido. O static check passa com 46/46 mutações detectadas.

Nada foi executado: nem a migration, nem o harness. Nenhum moderador foi designado.

**Recomendações aprovadas na discovery (CI-03c-2-DISCOVERY-01):**
- Q1–Q7 aprovadas.
- Divisão em duas partes:
  - **2a:** recebimento, evidência, casos, consulta controlada, acompanhamento;
  - **2b:** sanções, cautelares, suspensão individual, encerramento compulsório e pedido de revisão.

**Decisões D1–D13 (detalhe e mapeamento no README do pacote, §2):**
- **D1:** 6 categorias; descrição de até 500 caracteres; nunca a própria conta ou mensagem.
- **D2:** a denúncia é independente do bloqueio. Não restaura nada e não revela o motivo de indisponibilidade.
- **D3/D4:** a cópia é feita no servidor: a mensagem e até 5 anteriores visíveis ao denunciante, nunca posteriores, apagadas para si ou de outras conversas. A cópia fica separada das tabelas de mensagens e sobrevive a bloqueio, encerramento, purga e exclusão de conta (identidades nulas; evidência por papel).
- **D5:** "Denunciante N" na moderação. A identificação é excepcional: autorização adicional, justificativa e registro. Sem promessa de anonimato absoluto.
- **D6:** um caso aberto por denunciado, agrupando sem fundir.
- **D7:** papel `network_moderator` separado do administrador; só administrador concede, nunca a si mesmo, auditado; nenhuma concessão automática.
- **D8:** a fila mostra só metadados. A evidência exige caso em apuração, denúncia do caso e justificativa registrada, sem busca por conteúdo. A auditoria é imutável para moderadores.
- **D9:** retenção de 180 dias após o encerramento. Regra transitória: um caso sem encerramento expira sem efeito 365 dias após a última denúncia. Auditoria e eventos de papel: 24 meses.
- **D10** (corrigida na `CI-03c-2a-AUDIT-CORRECTION-01`, v0.73): idempotência e duplicidade antes dos limites.
  - Limite comum de 10 por 24 h; as categorias graves ficam isentas.
  - Teto geral de 30 por 24 h. Acima dele, uma grave só é recebida contra pessoa ainda não denunciada como grave pelo mesmo denunciante nas 24 h.
  - Teto absoluto de 50 por 24 h.
  - Respostas uniformes; nenhuma sanção ao denunciante.
- **Menu:** "Moderação da Rede" aparece para moderadores, sem dar acesso administrativo geral.
- **D11:** pontos de entrada (mensagem, conversa, Conexões, Solicitações, Oportunidades) e Configurações → Rede → Minhas denúncias.
- **D12:** fila mínima em `/usuarios/moderacao`; encerramento só sem ação.
- **D13:** prioridade inicial pela categoria; Crítica só manual; indicadores agregados.

**Não está aberta aos usuários:** a descoberta e as conversas reais continuam fechadas, e o `WISHLIST_MATCHING` não foi publicado. Os rascunhos de Termos (§10.2) e Política (retenção) foram atualizados, mas não publicados.

**Próximo passo:** auditoria independente, depois homologação autorizada (rodada B), depois CI-03c-2b.

### 21.26 CI-03c-2a HOMOLOGADA no LIVE e encerrada (2026-12-11, v0.74)

**Estado: CONCLUÍDA E HOMOLOGADA (`CI-03c-2a-LIVE-CLOSEOUT-01`).** A 5427 v1.1 foi aplicada depois da auditoria independente (incluindo a correção D10 da `AUDIT-CORRECTION-01`) e da autorização do proprietário. Sha256: `7c448763ac41e6ce9a3edb6f7c9b9cfe1f8768e2267409cb4e4d94339b414115`. A cópia canônica, byte a byte, está em `database/schema/5427_create_reports_and_moderation.sql`.

| Etapa | Run | Resultado |
|---|---|---|
| Implantação | `run-20261211T235435Z` | PRE PASS → 5427 exit 0 → POST PASS |
| Harness 5914 | `run-20261211T235611Z` | `C3DOK`, `MS_C3D APROVADO`, 28/28, 0 falhas, `trap_intact`, 1.563 ms, aborto intencional |
| Conferência final | `run-20261211T235739Z` | POST PASS; tabelas vazias, sem resíduo do ensaio |

**Assinaturas:**
- funções `3d96a92529629e0865d521261704906d`;
- ACL `983c04d9de599bbc38c593267e407d94`;
- tabelas `9bc3d8100dd9b43498487e538e0683e2`.

**O que a CI-03c-2a entrega (§21.25):**
- **Q1–Q7 aplicáveis:**
  - Q1: papel `network_moderator` próprio, concedido só por administrador, nunca a si mesmo;
  - Q6: registros de acesso e de papel guardados por 24 meses, de forma transitória;
  - Q7: prioridade inicial pela categoria, com metas internas.
  - Q2–Q5 ficam para a 2b.
- **Denúncias:** de mensagem recebida e de colecionador com vínculo legítimo, em 6 categorias: assédio e ameaças, fraude, conteúdo ofensivo, spam, dados pessoais e outros. Descrição de até 500 caracteres.
- **Evidência:** a mensagem e até 5 anteriores visíveis ao denunciante, copiadas no servidor e preservadas diante de bloqueio, encerramento, purga e exclusão de conta, sem identificadores.
- **Identidade:** "Denunciante N" para o moderador, sem promessa de anonimato absoluto. A identificação é excepcional: exige autorização adicional, justificativa e registro.
- **Denúncias e casos:** um caso aberto por denunciado agrupa denúncias sem fundi-las, e nada é decidido automaticamente.
- **Moderação:**
  - a fila mostra só metadados;
  - ver evidência exige caso em apuração, denúncia do caso e justificativa registrada;
  - a auditoria é imutável para moderadores;
  - o menu é específico para moderadores.
- **D10 corrigida (janela móvel de 24 h):**
  - até 10 denúncias comuns;
  - teto geral de 30; acima dele, uma grave só como situação nova;
  - teto absoluto de 50;
  - recusa `LIMIT` uniforme, sem sanção.
- **Retenção:** 180 dias após o encerramento do caso. Regra transitória: um caso sem encerramento expira sem efeito 365 dias após a última denúncia.
- **Rollback:** o rollback destrutivo só é admissível na janela sem dados (guarda + recusa na transação); depois do uso real, a correção é por nova migration.

**Pendente na CI-03c-2b (nada implementado):**
- advertência;
- suspensão de 7 e de 30 dias;
- cautelar;
- encerramento de participação;
- revisão em 15 dias;
- notificações privadas;
- reincidência;
- retenção administrativa consolidada.

**Não está aberta aos usuários:** a descoberta e as conversas continuam fechadas e o `WISHLIST_MATCHING` não foi publicado. Nenhum moderador foi designado.

**Pendências jurídicas** (uma atualização única de Termos e Política para CI-03a, CI-03b, CI-03c-1, CI-03c-2a e CI-03c-2b, nada publicado):
- retenção de 180 dias das evidências;
- registros administrativos por 24 meses;
- regra transitória de casos;
- preservação após exclusão de conta;
- acesso excepcional às evidências;
- regras de denúncia, decisão e recurso.

**Condição operacional antes do piloto:** confirmar que o canal `suporte@mmkyu.com.br` funciona, porque é o canal das situações graves acima dos limites automáticos.

**Ainda não homologados para o piloto:**
- concorrência real entre sessões;
- desempenho com volume representativo;
- build e inspeção visual na máquina do proprietário.

**Próxima etapa:** CI-03c-2b — Sanções e Recursos (descoberta funcional).

### 21.27 Sanções, suspensão individual e recursos — `CI-03c-2b` (2026-12-14, v0.75; implementação local, nada no LIVE)

**Estado: IMPLEMENTADA LOCALMENTE, NÃO HOMOLOGADA (`CI-03c-2b-IMPLEMENTATION-01`).** Pacote `database/proposals/2026-12-14-ci-03c-2b-sanctions/`: migration 5428, harness 5915 (36 verificações, `C3EOK`), PRE/POST, guarda e rollback protegido, static check 54/54. Não publicada no repositório; não disponível aos usuários; nenhum moderador ou revisor designado.

**Decisões aprovadas (proprietário, após auditoria do parecer `CI-03c-2b-DISCOVERY-01`):** DR1–DR10 e A1–A4 — detalhe e mapeamento no README do pacote (§1). Em síntese:
- medidas só da Rede: advertência; suspensão de 7 ou 30 dias; cautelar de até 7 dias (só grave, evidência consultada, revisor elegível, sem cadeia, sem contar como reincidência); encerramento com os efeitos da saída e retorno só após 12 meses, por análise individual, sem restauração;
- decisão fundamentada por pessoa, com regra do catálogo estável (código + versão, §10.1) e decisão **imutável**; efeitos mudam só por eventos (anulação, redução, levantamento, substituição, retorno);
- vigência pelo relógio, por decisão (sanções simultâneas independentes); nada é automático; suspensão global intocada;
- revisor independente (autorização própria, ≠ decisor, fora das partes) **exigido para qualquer medida restritiva** e para toda revisão; recurso único em 15 dias, não suspensivo, manter/reduzir/anular, redução nunca prolonga;
- direito de defesa em qualquer estado de participação; denunciante só vê Recebida/Em análise/Concluída;
- conflito de interesses também nas funções da 2a (9 substituídas pela 5428; a 5427 não muda);
- durante a restrição: lê, não envia; bloqueios prevalecem; pendências enviadas ficam ocultas sem cancelamento e voltam se ainda válidas;
- retenção: evidências 180 dias (2a), preservadas no prazo de recurso, com recurso pendente ou preservação excepcional limitada (≤ 90 dias, ≤ 2 por caso); decisões 24 meses do fim (encerramento: enquanto vigente + 24 meses) — **sujeito à validação jurídica**.

**Substituições controladas pela 5428 (13):** `network_status_for` (5409), `network_eligible_participants` (5422), `network_request_status` (5426), `network_report_purge` e oito `moderation_*` + `moderation_whoami` (5427); restrição `chk_network_case_closed` ampliada com `ACTION`.

**Correção da auditoria (`CI-03c-2b-AUDIT-CORRECTION-01`, v0.76; 5428 v1.1, ainda local):**
- **A1:** a categoria precisa estar nas denúncias do caso e a regra precisa enquadrá-la. Fora disso, só reenquadramento fundamentado, com evidência consultada por quem decide, registrado na decisão e na auditoria. Cautelar nunca reenquadra.
- **A2:** o encerramento compulsório tem rotina administrativa própria (os mesmos efeitos homologados da saída `LEFT`), com revogação de autorizações registrada como `MODERATION`, marca na decisão e estado `left_by_moderation`. Anular, reduzir ou conceder retorno encerra só a restrição; nada é restaurado, e a volta é por ação própria, com novas autorizações.
- **A3:** fundamentação interna (completa, só moderação autorizada) separada da comunicada. A comunicada é validada no servidor: sem identificadores, apelidos de denunciantes do caso nem cópia de mensagens ou relatos.
- **A4:** metas em dias úteis (America/Sao_Paulo, sem fins de semana e feriados do calendário operacional 2026–2028): recurso 5, cautelar 2, retorno 20. São administrativas, sem efeito automático.

**Correção pontual da A3 (`CI-03c-2b-AUDIT-CORRECTION-02`, v0.77; 5428 v1.2, ainda local):** a fundamentação comunicada é recusada quando reproduz **qualquer sequência de 12 caracteres** (após normalizar caixa, acentos e espaços) de mensagens da evidência ou relatos do caso — não só o conteúdo inteiro. A linguagem padronizada do catálogo e das categorias não conta quando a sequência está inteiramente nela. O custo tem limite explícito, com falha fechada. A meta de 20 dias úteis para pedidos de retorno foi aprovada pelo proprietário.

**Próximo passo:** nova auditoria independente; depois, homologação autorizada (rodada B) e designação das pessoas (decisor e revisor) antes do piloto.

### 21.28 CI-03c-2b HOMOLOGADA funcionalmente no LIVE e encerrada (2026-12-12, v0.78)

**Estado: CONCLUÍDA E HOMOLOGADA FUNCIONALMENTE (`CI-03c-2b-LIVE-CLOSEOUT-01`).** A 5428 v1.2 foi aplicada depois das auditorias independentes (`AUDIT-CORRECTION-01` e `-02`) e da autorização do proprietário. Sha256: `c2b1ca53655773380e7e1fb0fb735df600a557751a30c770cc488687eeea6e07`. A cópia canônica, byte a byte, está em `database/schema/5428_create_sanctions_and_appeals.sql`; 5409, 5414 e 5422–5427 não mudaram.

| Etapa | Run | Resultado |
|---|---|---|
| Implantação | `run-20261212T020623Z` | PRE PASS → 5428 exit 0 → POST PASS |
| Harness 5915 v1.2 | `run-20261212T021351Z` | FAIL — SQLSTATE `42601` (identificador reservado); falha corrigida só no harness (v1.3) |
| Harness 5915 v1.3 | `run-20261212T022352Z` | FAIL — `C3ENO`, SQLSTATE `42883` (função auxiliar ausente); falha corrigida só no harness (v1.4) |
| Harness 5915 v1.4 | `run-20261212T023038Z` | `C3EOK`, `MS_C3E APROVADO`, 45/45, 0 falhas, `trap_intact`, 1.750 ms, aborto intencional |
| Conferência final | `run-20261212T023248Z` | POST PASS; tabelas privadas e vazias, sem resíduo do ensaio |

**Assinaturas:**
- funções `e5c960e205e76690df8d851544f26e53`;
- ACL `32edfc20a68882fe7f5daaef05161764`;
- tabelas `1a52b6a484d13c14e791e42fd1608d1f`.

A conferência final confirmou ainda: corpos e permissões conferidos, identidades protegidas contra exclusão em cascata, imutabilidade preservada, descoberta e conversas reais fechadas, `WISHLIST_MATCHING` não publicado e suspensão global desligada.

**DR1–DR10 e A1–A4: implementadas e homologadas funcionalmente** (detalhe em §21.27 e no README do pacote, §1, §12, §13, §16):
- **Medidas, só na Rede:** advertência; suspensão de 7 ou 30 dias; cautelar de até 7 dias (só grave, evidência consultada, sem cadeia, sem reincidência); encerramento compulsório com os efeitos da saída e retorno só após 12 meses, por análise individual.
- **Sem sanções automáticas:** toda decisão é de uma pessoa, fundamentada, com regra do catálogo (código + versão) e imutável; efeitos mudam só por eventos.
- **Revisão independente:** revisor elegível (autorização própria, ≠ decisor, fora das partes) exigido para qualquer medida restritiva e para toda revisão; recurso único em até 15 dias, não suspensivo; manter, reduzir (nunca prolonga) ou anular.
- **Metas operacionais em dias úteis** (America/Sao_Paulo), administrativas e sem efeito automático: recurso 5, cautelar 2, pedido de retorno 20. O calendário nacional cobre **só 2026–2028**; depois, só fins de semana contam, e feriados estaduais e municipais não entram (manutenção por migration).
- **Durante a restrição:** a leitura autorizada é preservada, sem envio; bloqueios prevalecem; pendências enviadas ficam ocultas sem cancelamento.
- **Sem restauração automática** de conexões, solicitações, conversas ou autorizações depois de anulação, redução, levantamento ou retorno.
- **Fundamentações:** interna (só moderação autorizada) e comunicada, validada no servidor; a comunicada é recusada se reproduzir qualquer sequência de 12 caracteres normalizados de mensagens da evidência ou de relatos.
- **Retenção administrativa proposta**, ainda **sujeita à validação jurídica**: evidências 180 dias (preservadas no prazo de recurso, com recurso pendente ou preservação excepcional limitada); decisões 24 meses após o fim.
- **Limites:** sanções só da Rede (suspensão global intocada); nenhum moderador ou revisor designado.

**Homologação funcional ≠ abertura aos usuários.** A descoberta e as conversas reais continuam fechadas, o `WISHLIST_MATCHING` não foi publicado e ninguém pode ser sancionado sem decisor e revisor designados.

**Pendências para o piloto** (nenhuma iniciada nesta etapa):
1. revisão jurídica conjunta de CI-03a, CI-03b, CI-03c-1, CI-03c-2a e CI-03c-2b;
2. validação da retenção e da preservação de evidências e decisões;
3. revisão e publicação única dos Termos da Rede e da Política de Privacidade (minutas não publicadas);
4. confirmação operacional de `suporte@mmkyu.com.br`;
5. designação independente de decisor e revisor;
6. build e inspeção visual no ambiente do proprietário;
7. testes integrados de segurança, desempenho, concorrência real e experiência;
8. piloto fechado com critérios de entrada e saída.

## Revision History

| Versão | Descrição |
|---|---|
| 0.1 | **CI-01-PROFILE-DISCOVERY (2026-12-05).** Diagnóstico do cadastro, lacunas L1–L11, Perfil do Colecionador V1 em três camadas, campos, visibilidade e consentimento, jornadas, premissas de elegibilidade, critérios de aceite, decisões D-01–D-13 e CI-01A recomendado. PROPOSTO. |
| 0.2 | **CI-01-CONTRACT-UX-CONSOLIDATION-01 (2026-12-05).** Direção funcional aprovada; CI-01-R01 (P0) aprovado, com pausa × saída e tratamento de pendentes (§3.1); regras de disponibilidade por exemplar (§4); proteção contra identificação indireta (§5.4); diretrizes de UX das três áreas a partir da referência do proprietário (§6); jornada principal (§7); matriz D-01–D-16 com estados (§10); escopo e critérios de aceite do CI-01A (§11). CI-01A não autorizado. |
| 0.3 | **CI-01A-IMPLEMENTATION-01 (2026-12-05).** D-01 e D-02 aprovadas; D-04 revisada (bairro obrigatório) e D-05 revisada (CEP completo obrigatório, substituindo a exclusão da v0.2); §2.1, §10, §11 e critérios ajustados; nova §12 com o estado da implementação local (SQL não executado, homologação pendente). |
| 0.4 | **CI-01A-VALIDATION-01 (2026-12-05).** §12: integridade geográfica (CEP com formato válido ≠ confirmado; `postal_code_status`, só `UNVERIFIED` pelo titular) e resultado da validação local; defeito de reinício do formulário corrigido. |
| 0.5 | **CI-01A-FUNCTIONAL-ACCEPTANCE-01 (2026-12-05).** §12: homologação funcional com a conta do proprietário (cadastro, leitura, edição; remoção não executada) e decisão do proprietário: CEP como primeiro campo, preenchendo estado e município. |
| 0.6 | **CI-01A-CLOSEOUT-01 (2026-12-05).** CI-01A HOMOLOGADO E CONCLUÍDO: decisões definitivas, evidências dos Gates 1 e 2, homologação funcional e visual (inclui CI-01A-PROFILE-UX-REFINEMENT-01), cópias canônicas de 5407/5408, limitações aceitas e sequência CI-01B → CI-02 → CI-03 → CI-04 (§12.1). |
| 0.7 | **CI-01B-SETTINGS-UX-01 (2026-12-05).** Nova §13: Configurações no padrão visual de Meu perfil (local, homologação pendente); sem mudança funcional. |
| 0.8 | **CI-01B-FOUNDATION-01 (2026-12-05).** Nova §14 (PROPOSTA): capacidades reutilizáveis, decisões D-03/D-06/D-07/D-13–D-16 consolidadas e D-17 (apelido) nova, elegibilidade, regras de adesão, privacidade, pausa e saída, reconferência do CEP, P0 × posterior, estados de UX e divisão CI-01B-1/2/3. Nada aprovado alterado; revisão recomendada de D-07. |
| 0.9 | **CI-01B-1-FOUNDATION-IMPLEMENTATION-01 (2026-12-05).** D-03, D-06, D-07 (revisada: manter localização), D-13–D-17 aprovadas; §2.1, §3.1, §5.5 e §10 atualizados; nova §15 com estados, elegibilidade, autorizações, apelido, privacidade e limite de ativação da fundação implementada localmente (SQL não executado). |
| 0.10 | **CI-01B-1-PREDEPLOY-CORRECTION-01 (2026-12-05).** §15.2: termos reservados só como apelido inteiro ou palavra (marca em qualquer posição); apelido reservado só por participação ativa ou pausada, conflito decidido na ativação. Manifestos v1.0 invalidados. |
| 0.11 | **CI-01B-1-CLOSEOUT-AND-PUBLISH-01 (2026-12-05).** CI-01B-1 concluído: Gates 1 e 2 PASS, cópia canônica da 5409, participação ainda indisponível e descoberta bloqueada; §15.5 com as pendências do CI-01B-2, CI-01B-3, CI-02 a CI-04 e a decisão sobre `service_role`. CI-01B completo não homologado. |
| 0.12 | **CI-01B-2-GEOREFERENCING-01 (2026-12-06).** Nova §16: RF-CI-GEO-01 (distância aproximada) aprovado; matriz de fontes; recomendação de referência municipal do IBGE; D-18 (fonte por CEP) pendente; regras de precisão; reconferência privilegiada do CEP; privacidade (interno × faixa exibida); 12 casos; implementação local (5410/5904 propostas, 5411 pendente da coleta, Edge Function não implantada). |
| 0.13 | **CI-01B-2-IBGE-COVERAGE-CORRECTION-01 (2026-12-06).** §16.8: coleta do IBGE reconciliada por código (5.570 de 5.571), exceção autorizada 5101837 (Boa Esperança do Norte) sem coordenada, limitação de edição da malha; 5411 gerada offline. |
| 0.14 | **CI-01B-2-PREDEPLOY-CORRECTION-01 (2026-12-06).** §16.4: limite rígido de 5 tentativas em 24 h com reserva atômica; esquecimento do CEP ao apagar/mudar a localização; validação 5904 e POST da 5411 reforçados; P2-5 e P2-6 aceitos; comportamento em banco pendente de homologação. |
| 0.15 | **CI-01B-2-ROLLING-WINDOW-CORRECTION-01 (2026-12-06).** §16.4: janela de 24 h passa de fixa a **móvel** (instantes das tentativas, no máximo 5), conforme decisão do proprietário; 5904 com 42 verificações. |
| 0.16 | **CI-01B-2-GATE1-PREPARATION-01 (2026-12-06).** §16.4: decisão P2-2 (opção 1) — retenção de até 5 instantes por titular, sem remoção automática após 24 h (limpeza na próxima reserva ou exclusão da conta), reavaliação com a política de privacidade antes da abertura da rede. Sem mudança de SQL. |
| 0.17 | **CI-01B-2-GATE5A-INACTIVE-WEB-RELEASE-01 (2026-12-06).** §16: CI-01B-2 implantado no LIVE (Gates 1–4 PASS) e inativo; homologação real pendente; cópias canônicas 5410/5411. |
| 0.18 | **CI-01B-2-GATE5B-C-PREPARATION-01 (2026-12-06).** §16: Gate 5B-B PASS (reconferência autenticada real); Gate 5B-C preparado, não executado. |
| 0.19 | **CI-01B-2-CLOSEOUT-AND-ACTIVATION-PREP-01 (2026-12-07).** §16: CI-01B-2 encerrado com o Gate 5B-B; 5B-C dispensado com riscos aceitos; ativação controlada preparada; exclusão de contas como P1. |
| 0.20 | **CI-01B-3a (2026-12-07).** §17: preparação do perfil na Rede em Configurações (rascunho privado), implementada localmente; sem ativação nem autorizações. |
| 0.21 | **CI-01B-3a — alcance COUNTRY (2026-12-07).** §15.1 D-03 emendada ("Todo o Brasil" como maior alcance); 5412 preparada, não executada. |
| 0.22 | **CI-01B-3a concluído (2026-12-07).** §17: homologação do proprietário, 5412 no LIVE (`run-20261207T025251Z`), reformulação de Configurações e Meu perfil. |
| 0.23 | **CI-01B-3b (2026-12-07).** §18: decisões institucionais aprovadas (controlador pessoa física, domínio e contatos, política única, Rede V1 gratuita), minutas `2026-12` e interface de adesão local com trava dupla da ativação. |
| 0.24 | **Documentos gerais × Rede (2026-12-07).** §18: separação aprovada entre cadastro (Termos Gerais + ciência da Política) e adesão à Rede (Termos da Rede + Política vigente + 18+); minuta dos Termos Gerais. |
| 0.25 | **Cadastro inclusivo (2026-12-07).** §18: Alternativa B aprovada (menores no MMKYU, Rede 18+); proposta de política etária. |
| 0.26 | **Política etária aprovada (2026-12-07).** §18: 12+ no cadastro, vínculo de responsável de 12 a 16, Rede 18+ pela faixa registrada; minutas ajustadas. |
| 0.27 | **Fundação do cadastro geral (2026-12-07).** §18: decisões adicionais e pacote 5413 (rodada A, não executado); integração web local. |
| 0.28 | **Restrições etárias no servidor (2026-12-07).** §18: 5414 integrada ao manifesto da 5413. |
| 0.29 | **Correção proporcional (2026-12-07).** §18: 5414 sem bloqueio global; cadastro de 17 anos liberado; 12–16 aguardam vínculo parental. |
| 0.30 | **Fundação do cadastro geral implantada (2026-12-07).** §18: 5413 + 5414 no LIVE (`run-20261207T164922Z`), cópias canônicas, validação funcional PASS; pendências: fluxo parental 12–16, publicação dos documentos, exclusão de contas P1. |
| 0.31 | **Regularização assistida (2026-12-07).** §18: 5415 preparada (não executada, fechada até a revisão jurídica); termo do responsável. |
| 0.32 | **Abertura da regularização assistida (2026-12-07).** §18: procedimento operacional no lugar do parecer prévio; 5416 preparada. |
| 0.33 | **Closeout 5415 e prazos (2026-12-07).** §18: 5415 no LIVE e canônica; prazos de resposta a exclusão e de guarda da evidência; dependência P1. |
| 0.34 | **P1 (2026-12-07).** §18: 5417 e procedimento de exclusão preparados. |
| 0.35 | **P1 implantada (2026-12-07).** §18: 5417 no LIVE e canônica; 5416 liberada para execução. |
| 0.36 | **Closeout 5416 + 5417 (2026-12-07).** §18: regularização aberta no LIVE; P1 instalada sem exclusão real homologada; vínculos das três contas pendentes. |
| 0.37 | **CI-01B-3b — documentos da Rede (2026-12-07).** §18: textos finais, páginas públicas e 5418 preparados. |
| 0.38 | **CI-01B-3b CLOSED e CI-01B encerrado (2026-12-07).** §18: 5418 no LIVE (`run-20261207T233534Z`), homologação funcional PASS; descoberta fechada; próxima prioridade CI-02. |
| 0.39 | **CI-01-UX-01 — jornada em três etapas (2026-12-07).** §19: apresentação da participação na Rede reorganizada em perfil → confirmação → ativação; sem mudança funcional. Em homologação visual. |
| 0.40 | **CI-01-UX-01 concluído (2026-12-07).** §19: ações da participação no rodapé com ícones e contraste; aprovação visual desktop/escuro PASS; mobile e modo claro sem evidência de homologação. |
| 0.41 | **CI-02 — premissas P1–P7 aprovadas e CI-02A rodada A (2026-12-07).** §20: elegibilidade só de exemplares livres, duas estratégias de candidatos, consentimento explícito, escala, proteção exclusiva, reversibilidade e revogação automática sem restauração (substitui a disponibilização de alocado com aviso); pacote 5419 gerado, não executado. |
| 0.42 | **CI-02A AUDIT-01 (2026-12-07).** §20: auditoria dirigida da 5419 — PASS COM RESSALVAS; 5419 v1.1 devolve os motivos dos inelegíveis no lote. |
| 0.43 | **CI-02A REVIEW-FIX-01 (2026-12-07).** §20: achados 1, 2 e 4 da revisão independente corrigidos (5419 v1.2); impasse residual aceito. |
| 0.44 | **CI-02A — 5419 no LIVE (2026-12-08).** §20: `run-20261208T015955Z` PASS; harness 5905 preparado para execução controlada. |
| 0.45 | **CI-02A CONCLUÍDO (2026-12-08).** §20: validação funcional 5905 PASS (`run-20261208T021410Z`, C2AOK 36/36) e conferência posterior PASS; próximo CI-02B. |
| 0.46 | **CI-02B — decisões e CI-02B-1 rodada A (2026-12-08).** §20: decisões de UX do painel de troca; leitura 5420 preparada, não executada. |
| 0.47 | **CI-02B-1 — 5420 no LIVE (2026-12-08).** §20: `run-20261208T031859Z` PASS; harness 5906 preparado. |
| 0.48 | **CI-02B-1 CONCLUÍDO (2026-12-08).** §20: harness 5906 PASS (C2BOK 12/12) e conferência posterior sem resíduo; 5419 intacta; próximo CI-02B-2. |
| 0.49 | **CI-02B-2 implementado localmente (2026-12-08).** §20: painel "Preparar cartas para troca"; em homologação. |
| 0.50 | **CI-02B-2 CONCLUÍDO (2026-12-08).** §20: homologação funcional PASS; decisões canônicas (seleção inicial vazia, filtros sem efeito na seleção, proteção individual, raridade/condição só como filtro, revogação sem restauração, descoberta fechada); próximo: páginas Disponíveis para troca e Cartas protegidas. |
| 0.51 | **CI-02B-4a — fundação 5421 no LIVE (2026-12-08).** §20: decisões das páginas Disponíveis para troca e Cartas protegidas (D1–D3); 5421 v1.1 implantada e validada (harness 5907 18/18); interface pendente. |
| 0.52 | **CI-02B-4a — página Disponíveis para troca (2026-12-08).** §20: interface implementada e homologada visualmente; regras preservadas; execução de retirada e "Não negociar" pela página ainda sem evidência; próximo CI-02B-4b. |
| 0.53 | **CI-02B-4b — Cartas protegidas e painel com quatro abas internas (2026-12-08).** §20: página implementada; D2 revogada (abas internas de volta); menu Armazenamento; remoção de proteção pela página sem execução real; próximo: revisão do roadmap CI-03/CI-04. |
| 0.54 | **Conexão Inteligente — contrato funcional V1 (2026-12-08, documental).** §21 novo: visão, matriz D-18 a D-30, autorização `WISHLIST_MATCHING` (texto literal, publicação pendente), CI-04a, CI-03a, Central de Notificações, chat obrigatório (D-22 substitui D-08), item "Conexão Inteligente" no menu, moderação proposta, critérios de qualidade e aceite, dependências e riscos; notas de substituição em §6.1, §6.2, §7, D-08 e "Fora de escopo"; nada implementado. |
| 0.55 | **`CI-CONTRACT-CLOSEOUT-01` (2026-12-08, documental).** §21: D-26 (k = 5, também para município, ampliação só dentro dos alcances dos dois), D-27 (25 identidades por carta e 100 consultas por conta em 24 h móveis; ocultar sem limite; nada reinicia as janelas; frequência com valor a aprovar), D-28 (campos da oportunidade) e D-29 (faixa → melhor condição → desempate sem distância) APROVADAS; §21.3 e critérios de aceite §21.10 reescritos; regra obrigatória de abertura do piloto (oito condições, §21.11); artefato `WISHLIST_MATCHING` preparado e inerte (`web/content/legal/rede-lista-desejos-2026-12.md`, com `[[CONFIRMAR…]]`), não publicado; D-16 com critérios quantitativos definidos. |
| 0.56 | **`CI-04a-A01-DECISION-CLOSEOUT-01` (2026-12-09, documental).** §21.1: valor da limitação de frequência da D-27 aprovado (10 consultas/60 s); D-31 (par em bairro: CEP confirmado e autorização de bairro dos dois, mesmo bairro; sem ampliação) e D-32 (filtro com as seis condições canônicas e rótulos de C-229, Mint incluído) aprovadas; §21.10 nota sobre a publicação de `WISHLIST_MATCHING` antes da homologação real; §21.13 novo com D-27, C1–C4, D-31 e D-32. Nada implementado no LIVE; fundação candidata em `database/proposals/2026-12-09-ci-04a-opportunities/`. |
| 0.57 | **`CI-04a-LIVE-CLOSEOUT-01` (2026-12-10).** Nova §21.14: fundação da CI-04a CONCLUÍDA E HOMOLOGADA no LIVE (5422 v1.1, harness 5909 44/44 C4MOK, POST e conferência PASS; cópia canônica em `database/schema/`); ressalvas de concorrência real e desempenho representativo antes do piloto; escopo PROPOSTO da primeira entrega visual `CI-04a-UI-01` (página Oportunidades, consulta por carta, D-28, filtros C-229, ocultar/reposição, estados, Rede fechada) com critérios de aceite e dependências. Descoberta fechada; `WISHLIST_MATCHING` não publicado. |
| 0.58 | **`CI-04a-UI-01` (2026-12-10).** Nova §21.15: decisões UI-D01 (Oportunidades visível só ao participante efetivo — ACTIVE, elegível, adulto —, também no acesso direto), UI-D02 (só dados reais; sem prévia fictícia, nega a §21.14 (b)) e UI-D03 (privacidade; só funções da 5422); página Oportunidades implementada (visão geral sem chamar a 5422, consulta explícita por carta, D-28 com leitura estrita, filtros C-229, ocultar/reposição/Ocultados, estados). Homologação visual pendente; descoberta fechada; `WISHLIST_MATCHING` não publicado. |
| 0.59 | **`CI-04a-UI-01-R2` (2026-12-10).** Nova §21.16: R2-D01 (nome "Troca de Cartas"/"Consultar troca"), R2-D02 (grade só com correspondências reais autorizadas — revisão expressa de C1) e R2-D03 (cartão sem chips; variante e idioma no painel). Análise: a 5422 não oferece listagem de cartas com correspondência sem nova consulta; tabelas sem privilégio para o app; Rede fechada → página mostra estado verdadeiro, sem Lista de desejos e sem chamar a 5422. Menor evolução proposta (`list_my_trade_cards()` + entrada explícita na Lista de desejos), não implementada. |
| 0.60 | **`CI-04a-R3` (2026-12-10, local).** Nova §21.17: Troca de Cartas habilitada no código — "Buscar troca" na Lista de desejos (consulta explícita, D-27) e grade só com correspondências já reveladas nas últimas 24 h e revalidadas (`list_my_trade_cards`, 5423, PROPOSTA, não implantada); R3-D01 (leitura não consome D-27), R3-D02 (janela de 24 h), R3-D03 (cobertura limitada às buscas do colecionador; descoberta proativa em decisão futura). Descoberta fechada; `WISHLIST_MATCHING` não publicado. |
| 0.61 | **`CI-04a-R3-CORRECTION-01` (2026-12-11).** §21.17: associação por entrada (5423 v1.1 — `network_trade_match`, `search_my_wishlist_trade`, `hide_my_wishlist_trade`), corrigindo a associação por variante da v1.0 apontada pela auditoria; modelo executável e 38/38 mutações; nada implantado. |
| 0.62 | **`CI-04a-R3-LIVE-CLOSEOUT-01` (2026-12-11).** §21.18: 5423 v1.1 homologada no LIVE (`run-20261211T132934Z` PRE/POST PASS; harness 5910 36/36 `C4TOK` `run-20261211T133100Z`; conferência PASS `run-20261211T133226Z`; 5422 intacta); cópia canônica em `database/schema/`; ressalvas (concorrência real, desempenho representativo, descoberta aberta); próxima etapa CI-03a; Alertas Inteligentes de Troca registrados como oportunidade futura, não implementados. |
| 0.63 | **`CI-03a-IMPLEMENTATION-01` (2026-12-11).** §21.19: decisões CI03A-D01–D05 aprovadas (D-10, recusa silenciosa, expiração, descoberta fechada × histórico privado, Central mínima); implementação local (5424, harness 5911 41 verificações, static check 56/56, página Solicitações, Solicitar conexão, seção Rede no sino); regras derivadas a confirmar; nada executado no LIVE. |
| 0.64 | **`CI-03a-AUDIT-PREP-01` (2026-12-11).** §21.19: faixa de proximidade antes do aceite (D-26, k ≥ 5 no município do solicitante; fontes canônicas 5410/5422); retenção por purga diária via pg_cron (ocultação aos 30 dias, exclusão física aos 90; nenhuma preservação de segurança antes da CI-03c); harness 5911 v1.1 com 46 verificações (44º dia exato, aceite proibido com a Rede fechada, D-10 × D-27); static check 66/66; nada executado. |
| 0.65 | **`CI-03a-AUDIT-FIX-01` (2026-12-11).** §21.19: o aceite revalida a carta em comum apresentada (variante, idioma e condição registrados), corrigindo o defeito apontado pela auditoria independente; harness 5911 v1.2 (50); static check 69/69; nada executado. |
| 0.66 | **`CI-03a-LIVE-CLOSEOUT-01` (2026-12-11).** §21.20: 5424 v1.1 homologada no LIVE (`run-20261211T185903Z` PRE/POST PASS; harness 5911 v1.2 50/50 `C3ROK` `run-20261211T190215Z`; conferência PASS `run-20261211T190545Z`, tabelas vazias, base intacta); cópia canônica em `database/schema/`; ressalvas (descoberta aberta, concorrência real, escala); pendência visual da pausa; próxima etapa CI-03b. |
| 0.67 | **`CI-03b-IMPLEMENTATION-01` (2026-12-11).** §21.21: decisões CI03B-D01 a D05 aprovadas; 5425 (conversas, mensagens, N3 derivada, purga diária) e harness 5912 (25) preparados, static check 53/53; porta `network_conversations_open()` fechada até a publicação dos novos Termos e Política (rascunhos inertes); interface Conversas; nada no LIVE. |
| 0.68 | **`CI-03b-AUDIT-FIX-01` (2026-12-11).** §21.21: correção dos achados A (exclusão da conta: anonimização por FKs `set null`, autoria por lado, histórico do outro preservado pelos prazos de D01, chave pública estável; harness 5912 A1.1–A1.4) e B (Central com escopo por identidade, sem exposição entre contas); 5425 v1.1, static check 70/70; nada no LIVE. |
| 0.69 | **`CI-03b-LIVE-CLOSEOUT-01` (2026-12-11).** §21.22: 5425 v1.1 homologada no LIVE (`run-20261211T203524Z` PRE/POST PASS; harness 5912 v1.1 X.1 por fixture, v1.2 29/29 `C3COK` `run-20261211T210745Z`; conferência final PASS `run-20261211T211232Z`); cópia canônica; ressalvas para o piloto; próxima etapa CI-03c. |
| 0.70 | **`CI-03c-1-IMPLEMENTATION-01` (2026-12-12).** §21.23: CI-03c dividida (CI-03c-1 bloqueio, CI-03c-2 denúncias e moderação); D1–D7 e R1–R4 aprovadas; 5426 (bloqueio, três substituições controladas) e harness 5913 (29) preparados, static check 45/45; interface de bloquear/desbloquear; nada no LIVE. |
| 0.71 | **`CI-03c-1-LIVE-CLOSEOUT-01` (2026-12-11).** §21.24: 5426 homologada no LIVE (`run-20261211T220936Z` PRE/POST PASS; harness 5913 29/29 `C3KOK` `run-20261211T221141Z`; conferência final PASS `run-20261211T221433Z`); cópia canônica; R1–R4, mútuos, marcas, proteção contra rollback destrutivo; não aberta aos usuários; próxima etapa CI-03c-2. |
| 0.72 | **`CI-03c-2a-IMPLEMENTATION-01` (2026-12-13).** §21.25: denúncias, evidências e moderação controlada implementadas localmente (5427, harness 5914 com 27 verificações, rollback protegido, static check 46/46, interface); D1–D13; nada no LIVE; sanções e recursos ficam na CI-03c-2b. |
| 0.73 | **`CI-03c-2a-AUDIT-CORRECTION-01` (2026-12-13).** §21.25 D10: um relato grave sobre uma situação nova não fica mais barrado pelo teto geral (30/24 h); teto absoluto de 50/24 h; item de menu para moderadores sem administração; harness 5914 com 28 verificações; nada no LIVE. |
| 0.74 | **`CI-03c-2a-LIVE-CLOSEOUT-01` (2026-12-11).** §21.26: 5427 homologada no LIVE (`run-20261211T235435Z` PRE/POST PASS; harness 5914 28/28 `C3DOK` `run-20261211T235611Z`; conferência final PASS `run-20261211T235739Z`); cópia canônica; D10 corrigida (10/30/50); pendências jurídicas e canal de suporte antes do piloto; nenhum moderador designado; sanções e recursos na CI-03c-2b. |
| 0.75 | **`CI-03c-2b-IMPLEMENTATION-01` (2026-12-14).** §21.27: sanções, suspensão individual e recursos implementados localmente (5428 com 13 substituições controladas, harness 5915 com 36 verificações, rollback protegido, static check 54/54, interface); DR1–DR10 e A1–A4; nada no LIVE; sem commit. |
| 0.76 | **`CI-03c-2b-AUDIT-CORRECTION-01` (2026-12-14).** §21.27: A1 vínculo categoria/regra com as denúncias e reenquadramento fundamentado; A2 encerramento administrativo distinto da saída voluntária e reversão sem restauração; A3 fundamentação interna × comunicada validada no servidor; A4 metas em dias úteis com calendário operacional; harness 5915 com 43 verificações; static check 73/73; nada no LIVE. |
| 0.77 | **`CI-03c-2b-AUDIT-CORRECTION-02` (2026-12-14).** §21.27: A3 — detecção de reprodução parcial (12 caracteres normalizados) de mensagens e relatos, exceção determinística para linguagem padronizada e limite de custo; meta de retorno de 20 dias úteis aprovada; harness 5915 com 45 verificações; static check 85/85; nada no LIVE. |
| 0.78 | **`CI-03c-2b-LIVE-CLOSEOUT-01` (2026-12-12).** §21.28: 5428 v1.2 homologada funcionalmente no LIVE (`run-20261212T020623Z` PRE/POST PASS; harness 5915 v1.4 45/45 `C3EOK` `run-20261212T023038Z`, depois de duas tentativas reprovadas e corrigidas só no harness: `run-20261212T021351Z` 42601 e `run-20261212T022352Z` C3ENO 42883; conferência final PASS `run-20261212T023248Z`); cópia canônica; DR1–DR10 e A1–A4 implementadas e homologadas; retenção sujeita à validação jurídica; nenhum moderador ou revisor designado; não aberta aos usuários; pendências do piloto. |
