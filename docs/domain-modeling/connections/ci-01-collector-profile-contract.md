# Conexão Inteligente — CI-01: Perfil do Colecionador, Localização e Privacidade

| Campo | Valor |
|---|---|
| **Documento** | Contrato funcional da fundação da Conexão Inteligente (Etapa 4) e diretrizes de UX |
| **Arquivo** | `docs/domain-modeling/connections/ci-01-collector-profile-contract.md` |
| **Versão** | 0.7 |
| **Status** | **CI-01A — HOMOLOGADO E CONCLUÍDO (2026-12-05, `CI-01A-CLOSEOUT-01`).** Direção funcional, CI-01-R01 (P0), D-01, D-02, D-04 (bairro obrigatório) e D-05 (CEP completo obrigatório) APROVADOS. Estrutura implantada no LIVE (5407/5408), aplicação homologada funcional e visualmente pelo proprietário e código publicado no repositório (§12, §12.1). Sem deploy público da nova interface nesta rodada. **Próximo: CI-01B.** Demais decisões conforme a matriz §10. |
| **Rodadas** | `CI-01-PROFILE-DISCOVERY` (v0.1) · `CI-01-CONTRACT-UX-CONSOLIDATION-01` (v0.2) · `CI-01A-IMPLEMENTATION-01` (v0.3) · `CI-01A-VALIDATION-01` (v0.4) · `CI-01A-FUNCTIONAL-ACCEPTANCE-01` (v0.5) · `CI-01A-PROFILE-UX-REFINEMENT-01` · `CI-01A-CLOSEOUT-01` (v0.6) · `CI-01B-SETTINGS-UX-01` (v0.7), 2026-12-05 |
| **Autoridade preservada** | C-53/C-54 (Availability), C-158/C-174/C-217 (privacidade da Lista de desejos), C-218 (fronteira CI-N1/CI-N2), C-101 (sem marketplace/pagamentos), V1-16 (condição física), ADR-020 (`user_profile` separado de `auth.users`), V1-12 (compartilhamento por convite de username) |
| **Fora de escopo** | Mecanismo de matching (implementação), chat interno, comunidades, marketplace, pagamentos, intermediação, GPS, endereço completo |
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
| Maioridade | Declaração explícita | D-06 | PENDENTE |
| Termos da rede (versão) | Aceite explícito | D-13 | PENDENTE |
| Apelido da rede | Obrigatório | Sugerido do nome de exibição, editável | RECOMENDADO |
| Uso da Lista de desejos | Consentimento separado | Desligado por padrão (C-217) | **APROVADO** (permissão separada) |
| Mostrar bairro | Opcional | Desligado por padrão | RECOMENDADO |
| Alcance | Obrigatório | Bairro · cidade · região · estado; padrão cidade (D-03) | PENDENTE |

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
| Localização | Mantida | Apagada, salvo opção explícita de manter (D-07) |
| Consentimentos | Mantidos | Revogados e registrados |
| Reativar | Um toque, se termos e consentimentos vigentes | Refaz a adesão completa |

Status das regras de pendentes e conexões: RECOMENDADO (D-14).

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

Rede só para maiores de 18 por declaração com data e versão (D-06); menores seguem usando o restante. Princípios aplicados: finalidade, necessidade (município, bairro e CEP obrigatórios (v0.3), sem rua, número ou coordenada), livre acesso, transparência (prévia "como os outros te veem"), segurança (nenhuma leitura direta por terceiros; acesso só por funções do servidor; RLS negando por padrão), consentimento granular, versionado e revogável, eliminação (saída apaga localização; exclusão de conta — D-13).

## 6. Diretrizes de UX da Conexão Inteligente

### 6.1 Arquitetura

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
- Comunidades e chat da referência **não** entram na V1.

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
4. Destinatário **aceita** → ambos veem em **Minhas conexões** o canal autorizado por cada um; a negociação acontece fora do MMKYU.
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
| D-03 | Faixas e alcance padrão | (a) bairro · cidade · região · estado, padrão cidade; (b) só cidade e estado | (a) | CI-01B (preferências); CI-01A só guarda o dado | PENDENTE |
| D-04 | Formato do bairro | (a) texto livre normalizado; (b) lista fechada de bairros (sem base nacional oficial); (c) não coletar | (a) | Campo do CI-01A | **APROVADA, revisada: bairro OBRIGATÓRIO**, texto normalizado e validado; sem equivalência presumida entre nomes parecidos |
| D-05 | CEP | (a) não coletar; (b) 5 dígitos; (c) completo | — | Campo do CI-01A | **APROVADA, revisada: (c) CEP completo de 8 dígitos OBRIGATÓRIO**, privado, validado; substitui a recomendação (a) da v0.2 |
| D-06 | Menores | (a) rede só 18+ por declaração; (b) faixa etária com consentimento parental; (c) sem restrição | (a) | CI-01B | PENDENTE |
| D-07 | Localização ao sair da rede | (a) apagar; (b) manter; (c) perguntar | (c) com padrão apagar | CI-01B | RECOMENDADO |
| D-08 | Contato após aceite | (a) sem chat: cada lado escolhe o canal revelado (e-mail da conta, WhatsApp, outro); (b) mensagens no produto | (a) na V1 | CI-03 | RECOMENDADO (o pedido diz "não pressupor chat interno") |
| D-09 | Notificação por e-mail | (a) só no produto na V1; (b) e-mail desde o início | (a) | CI-03 | RECOMENDADO |
| D-10 | Limites de solicitação | 1 pendente por par; 30 dias após recusa; teto diário (ex.: 20) | Como proposto | CI-03 | RECOMENDADO |
| D-11 | Moderação | (a) denúncia + fila administrativa mínima; (b) sem moderação | (a) | CI-03 | PENDENTE (política a definir) |
| D-12 | Condição mínima no desejo | (a) opcional, depois da CI-01; (b) já na V1 | (a) | CI-04 | RECOMENDADO |
| D-13 | Pré-requisitos jurídicos | Termos, política de privacidade e exclusão de conta antes de abrir a rede | Exigir antes do **CI-01B** (ativação), não do CI-01A | Gate da ativação | PENDENTE |
| D-14 | Pendentes e conexões na pausa e na saída | Regras da §3.1 | §3.1 | CI-01B/CI-03 | RECOMENDADO (novo, pedido desta rodada) |
| D-15 | "Protegido" | (a) marcação "não negociável" + reservado; (b) alocação em coleção protege automaticamente | (a) + aviso para alocado/fixado | CI-02 | RECOMENDADO (novo) |
| D-16 | Identificação indireta | Limiar k (proposta 5), sem presença online, sem distância numérica | Como §5.4 | CI-01B+ | RECOMENDADO (novo) |

### 10.1 Aprovadas pelo proprietário (2026-12-05)

- Direção funcional do CI-01.
- **CI-01-R01** completo (§3), com a adesão em Configurações.
- Participar não disponibiliza cartas; disponibilidade por exemplar; repetidas só como sugestão; indisponíveis/protegidos/não autorizados fora das oportunidades (§4, regras 1–4).
- País, UF e município obrigatórios para a rede; bairro opcional (revisado em 2026-12-05: obrigatório, D-04); sem rua, número ou GPS na V1; localização privada; só faixa de proximidade; adesão explícita; permissão separada para a Lista de desejos; bloqueios e controles de contato.
- Três áreas da V1 (Oportunidades, Solicitações, Minhas conexões), sem chat interno pressuposto; referência visual como inspiração, carta antes da conversa.
- CI-01A = Perfil do Colecionador, Localização e Configurações.

### 10.1a Aprovadas na rodada CI-01A-IMPLEMENTATION-01 (2026-12-05)

- D-01 (entidades próprias), D-02 (Brasil na V1, expansão preservada), D-04 revisada (bairro obrigatório), D-05 revisada (CEP completo obrigatório). CI-01-R01 preservado: a adesão só existirá no CI-01B.

### 10.2 Ainda pendentes

D-03, D-06, D-11, D-13 (pendentes) e D-07–D-10, D-12, D-14–D-16 (recomendadas, aguardando aprovação). Nenhuma bloqueia o CI-01A; D-06 e D-13 bloqueiam o CI-01B (ativação).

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

---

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
