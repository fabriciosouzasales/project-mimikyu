# CI-03c-2b — Sanções, suspensão individual e recursos (5428) — Rodada A

**Estado (2026-12-12, `CI-03c-2b-LIVE-CLOSEOUT-01`): CONCLUÍDA E HOMOLOGADA FUNCIONALMENTE NO LIVE.** A 5428 v1.2 foi
aplicada e o harness 5915 v1.4 aprovou 45/45. Evidências, tentativas reprovadas e pendências do piloto no §16. Os §1–§15
descrevem a implementação, as correções e as tentativas como foram auditadas; onde dizem "nada executado", valem para
aquela rodada.

| Situação | CI-03c-2b |
|---|---|
| Implementada | sim (este pacote e a interface) |
| Homologada funcionalmente no LIVE | **sim** — 5428 (`run-20261212T020623Z`), harness 5915 v1.4 45/45 `C3EOK` (`run-20261212T023038Z`), conferência final PASS (`run-20261212T023248Z`) |
| Publicada no repositório | sim — commit de encerramento `CI-03c-2b-LIVE-CLOSEOUT-01` |
| Disponível aos usuários | **não** — descoberta e conversas reais fechadas, `WISHLIST_MATCHING` não publicado, nenhum moderador ou revisor designado, Termos e Política não publicados |

## 1. Escopo e decisões

Decisões administrativas fundamentadas sobre casos da CI-03c-2a, sanções individuais **só na Rede** (advertência,
suspensão de 7 ou 30 dias, cautelar de até 7 dias, encerramento da participação), avisos privados, recurso (um por
decisão, 15 dias, revisor diferente), pedido de retorno (12 meses), retenção administrativa e reincidência informativa.

| # | Decisão (proprietário, após auditoria do parecer) | Onde está |
|---|---|---|
| DR1 | leitura durante suspensão/cautelar, sem envio; bloqueios prevalecem; nada restaurado | estado `RESTRICTED` (5409 substituída) → a conversa já cai em `UNAVAILABLE` (lê, não envia) pela 5426 **sem tocá-la**; marcas de bloqueio são avaliadas antes |
| DR2 | encerramento = efeitos da saída `LEFT`, administrativo, sem ação do sancionado; sem retorno automático | `moderation_decide` → `network_terminate_participation` (espelho conferido do ramo `LEFT` de `network_apply`, revogação `MODERATION`; §12); pendência `NETWORK_RESTRICTED` impede `ACTIVATE`; retorno por `request_my_return` + `moderation_review_return` |
| DR3 | suspensão e encerramento só com revisor elegível (≠ decisor, fora das partes, autorização própria, nunca autoconcedida) | `network_reviewer` (FK para moderador), `admin_grant_appeal_reviewer`, `network_reviewer_eligible`; `NO_REVIEWER` antes de qualquer gravação |
| DR4 | recurso único, 15 dias, não suspende, meta 5 dias úteis, revisor diferente, manter/reduzir/anular | `network_appeal` (unique por decisão), `file_my_appeal`, `moderation_review_appeal`; meta de 5 dias úteis (`network_business_due`, §12) |
| DR5 | cautelar só grave, evidência consultada, risco fundamentado, ≤ 7 dias, reavaliação em 2 dias úteis, revisor elegível, expira sozinha, não conta como reincidência, sem cadeia | CHECK de vigência, índice único por caso, recusa em 30 dias para a mesma pessoa, `moderation_review_precaution`, `network_review_access` |
| DR6 | evidências 180 dias (2a); decisões 24 meses do fim; encerramento enquanto vigente + 24 meses | `network_sanction_purge` (pg_cron 04h25 UTC) + `network_report_purge` substituída |
| DR7 | denunciante só vê Recebida/Em análise/Concluída | `list_my_reports` intocada; nada da 2b é exposto ao denunciante |
| DR8 | conflito de interesses também na 2a | 9 funções `moderation_*` da 5427 substituídas com a mesma guarda (`NOT_FOUND`) e a fila sem os casos da pessoa |
| DR9 | catálogo de regras estável com versão | `network_rule` (8 códigos, versão `2026-12`, referência ao §10.1); decisão grava código e versão |
| DR10 | pendências enviadas pelo suspenso: ocultas, não canceladas, prazo original, voltam se válidas | `network_request_status` substituída (solicitante restrito = como pausado); nada escreve em solicitações |
| A1 | revisor independente também para cautelar; a falta dele não impede denúncia, evidência nem bloqueio | `NO_REVIEWER` para qualquer medida restritiva; denúncia/bloqueio não dependem da 2b |
| A2 | direito de defesa em qualquer estado | funções do colecionador não consultam participação; seção em Configurações sempre acessível |
| A3 | reversão sem restauração; cada decisão por si | efeito por eventos (`network_decision_event`); nenhuma função insere conexões, solicitações ou conversas |
| A4 | sem purga no prazo de recurso, com recurso pendente ou preservação fundamentada e limitada | `network_case_preserved`; `network_evidence_hold` (finalidade, justificativa, responsável, até 90 dias, máx. 2 por caso) |

## 2. Modelo

- **Decisão** (`network_decision`): pessoa afetada (`SET NULL`), caso de origem (sem FK: sobrevive à purga do caso),
  chave idempotente, tipo, categoria, regra (código + versão, FK para o catálogo), fundamentação (30–1000), decisor
  (`SET NULL`), data, início e fim. **Imutável**: gatilho de só inclusão (só identidades podem virar null).
- **Eventos** (`network_decision_event`, só inclusão): `ANNULLED`, `REDUCED` (+ tipo novo), `LIFTED`, `SUPERSEDED`,
  `RETURN_GRANTED`, `PRECAUTION_MAINTAINED`, cada um com o fim de efeito, autor e fundamentação.
- **Vigência** (mecanismo canônico `network_restriction_info`): decisão não advertência com
  `starts_at ≤ agora < fim efetivo`; fim efetivo = menor entre `ends_at` (null = sem fim) e os eventos. Cada decisão
  conta por si; a predominante é informada (encerramento > suspensão > cautelar) com o maior fim.
- **Recurso**, **retorno**, **avisos**, **preservação** e **auditoria** em tabelas próprias, todas privadas.

## 3. Substituições controladas (definição canônica vigente + patches fixados no gerador)

| Função | Origem | Patch | Por quê |
|---|---|---|---|
| `network_status_for` | 5409 | `RESTRICTED` (ativo/pausado), pendência `NETWORK_RESTRICTED`, bloco `restriction` | estado único que todas as portas homologadas já consultam (5422, 5423, 5424, 5425/5426); impede ativar/retomar durante a restrição |
| `network_eligible_participants` | 5422 | `and not network_restriction_active(p.user_id)` | lê o estado persistido: sem o patch, o restrito continuaria candidato |
| `network_request_status` | 5426 | solicitante restrito tratado como pausado | lê o estado persistido; DR10 |
| `network_report_purge` | 5427 | `and not network_case_preserved(...)` | A4 |
| `moderation_whoami` | 5427 | `can_review_appeals` | interface |
| `moderation_list_cases`, `_get_case`, `_start_review`, `_set_priority`, `_reveal_reporter`, `_add_note` | 5427 | guarda de conflito | DR8 |
| `moderation_get_evidence` | 5427 | guarda de conflito; revisor elegível com revisão pendente consulta caso encerrado | DR8, DR4 |
| `moderation_close_case` | 5427 | guarda de conflito; levanta a cautelar do caso | DR8, DR5 |

**Não substituídas, por desenho:** `network_conversation_view` (a restrição chega pelo estado derivado; bloqueios
seguem avaliados antes), `network_apply` (reaproveitado como está para o encerramento), `network_connection_suspended`
(continua só a suspensão global). Restrição da 5427 ampliada: `chk_network_case_closed` aceita `ACTION`.
O gerador recusa se a definição na migration não for exatamente canônica + patches, e o rollback restaura as
definições canônicas byte a byte.

## 4. Efeitos por fluxo

| Fluxo | Advertência | Cautelar / suspensão | Encerramento |
|---|---|---|---|
| Candidato para outros | — | não aparece | não aparece (`LEFT`) |
| Oportunidades / Buscar troca | — | `RESTRICTED` | `LEFT` |
| Enviar / aceitar solicitação | — | recusado | recusado |
| Pendências enviadas | — | ocultas ao destinatário, não canceladas | indisponíveis (saída) |
| Conexões existentes | — | preservadas | encerradas (saída) |
| Enviar mensagem | — | ninguém envia | ninguém envia |
| Ler conversas | — | os dois leem (bloqueio prevalece) | o outro lê 30 dias; o encerrado não |
| Denunciar / bloquear | — | permitido | denunciar por referência legítima |
| Conta, acervo, coleções, Pokédex | — | intocados | intocados |
| Fim | — | pelo relógio, sem escrita | só por retorno concedido |

## 5. Revisão independente

`network_reviewer_eligible(revisor, caso, decisor)` = autorização de revisão + pessoa diferente do decisor + fora das
partes (denunciado, qualquer denunciante, pessoa afetada). Exigida: para **decidir** qualquer medida restritiva (existe
ao menos um revisor elegível), para **rever** recurso, cautelar e retorno. Revisão concedida só por administrador, a
moderador, nunca a si mesmo; registrada. **Com uma única pessoa designada, só advertências são possíveis.**

## 6. Retenção e reversão

- Evidência: 180 dias do encerramento do caso, **salvo** prazo de recurso (15 dias da decisão sem recurso), recurso
  pendente ou preservação excepcional vigente (≤ 90 dias, ≤ 2 por caso). Encerramento permanente **não** retém mensagens.
- Decisões e registros: 24 meses do fim efetivo; encerramento vigente fica; sem identidade: 24 meses da decisão.
  Auditoria e preservações encerradas: 24 meses. Tudo sujeito à validação jurídica.
- Reversão: anulação = efeito cessa já e sai do histórico; redução = fim nunca posterior ao vigente; retorno
  concedido = fim da restrição; **nada** é restaurado (conexões, solicitações, conversas, consentimentos).
- Reincidência: contagem informativa (24 meses, sem cautelares nem anuladas) no painel do moderador; sem escalada.

## 7. Interface

- **Colecionador:** Configurações → *Decisões da moderação* (decisão, regra e versão, fundamentação, vigência, estado,
  recurso e retorno, avisos marcados como lidos ao abrir), em qualquer estado; faixa de restrição em Conversas, conversa
  e Solicitações; estado "Restrita" e textos de encerramento na seção da Rede.
- **Moderador:** painel de decisão no caso (medidas disponíveis e por quê, regras, decisões do caso, histórico agregado,
  preservação excepcional); **Revisões pendentes** só para revisores.
- Arquivos: `lib/conexao/sanctions-core.ts` (+ testes), `app/conexao-inteligente/decisoes/actions.ts`,
  `app/usuarios/moderacao/decision-actions.ts`, `components/configuracoes/my-moderation-section.tsx`,
  `components/conexao/restriction-banner.tsx`, `components/usuarios/moderation-decision-panel.tsx`,
  `components/usuarios/moderation-reviews.tsx`; integrações em `network-core.ts`, `network-ui.ts`,
  `reporting-core.ts` (+ teste), `moderation-queue.tsx`, `moderacao/page.tsx`, `configuracoes/page.tsx`, páginas de
  Conversas e Solicitações; rascunhos legais (Termos §10.4–10.5, Política: finalidade e retenção).

## 8. Harness 5915 (preparado, NÃO executado)

Moldura do 5905/5909–5914, precheck (5427 e 5428, descoberta e conversas fechadas, suspensão global desligada,
`WISHLIST_MATCHING` não publicado, tabelas da 5428 sem dados), sentinela **`C3EOK`/`C3ENO`**,
**PASS = 45/45 + GATE + trava intacta + ≤ 60 s + `C3EOK`**. Resíduo em 37 contagens.

| # | Critério (§9 do pedido) | Verificações |
|---|---|---|
| 1 | advertência sem restrição | D1.1 |
| 2, 3 | suspensão de 7 e 30 dias | S2.1, S3.1 |
| 4 | expiração por data | X1.1 |
| 5 | cautelar ≤ 7 dias (e sem cadeia) | C1.1, C1.2, L1.1 |
| 6, 7, 8 | sem revisor: cautelar, suspensão, encerramento recusados | S1.1 |
| 9, 10 | revisor ≠ decisor, fora das partes | R1.1, S3.1 |
| 11, 12 | moderador fora do próprio caso; evidência com conflito | K1.1 |
| 13, 14 | leitura com bloqueio prevalecendo; envio impedido | E1.3 |
| 15 | pendências ocultas sem cancelamento (e volta) | E1.2, A1.3 |
| 16 | Oportunidades e Buscar troca | E1.1 |
| 17 | conexões preservadas | E1.4 |
| 18–21 | encerramento sem ação do sancionado; sem reativação; retorno ≥ 12 meses; sem restauração | T1.1–T1.4 |
| 22–26 | recurso único; fora do prazo; anulação; redução; simultâneas | A1.1–A1.5 |
| 27 | avisos privados (DR7) | N1.1 |
| 28 | evidências durante recursos (A4) | P1.1 |
| 29 | exclusão de conta | E2.1 |
| 30 | nenhuma sanção automática | N2.1 |
| 31 | isolamento | I2.1, 0.2 |
| 32 | integridade e regressão | 0.1, I1.1, G1.1 (59 corpos vigentes da 5422–5427) |
| 33 | sem resíduo | 99.1 |
| — | papéis (DR3), retenção (DR6), fixture | G0.1, P1.2, F.1 |

## 9. Verificações locais

| Verificação | Resultado |
|---|---|
| `python -B build_ci03c2b.py` | determinístico; confere sha das cópias canônicas 5409/5414/5422–5427, md5 dos 13 corpos homologados e identidade canônica+patches |
| `python -B static_check_ci03c2b.py` | **PASS**: modelo PASS (inclui calendário recalculado e dias úteis); harness PASS (45 verificações, 41 grupos); **85/85 mutações** (§13) |
| `tsc --noEmit`, ESLint, testes Node | ver o relatório de entrega |
| PostgreSQL / build / inspeção visual | **não executados** |

## 10. Execução auditável e recuperação

1. `CI03C2B_MANIFEST.txt`: PRE → 5428 → POST.
2. `CI03C2B_HARNESS_MANIFEST.txt`: POST → RUN (STOP previsto; PASS só com `C3EOK`).
3. `CI03C2B_HARNESS_AFTER_MANIFEST.txt`: POST.

Rollback (`CI03C2B_ROLLBACK_MANIFEST.txt`: POST → GUARDA → ROLLBACK → PRE) só na janela **sem dados**: nenhum
revisor, decisão, evento, recurso, retorno, aviso, preservação ou auditoria da 5428 e nenhum caso encerrado com ação.
Restaura os 13 corpos homologados e a restrição original. Depois de qualquer uso real: correção progressiva.

## 11. Riscos residuais

- **Sem execução:** sintaxe e comportamento só ficam provados no harness 5915.
- **Substituições amplas:** 13 funções homologadas; regressão coberta por G1.1 e pelas verificações de efeito, mas
  concorrência real não é provada.
- **Duas pessoas no piloto:** sem revisor independente designado, só advertências são possíveis (desenho, DR3/A1).
- **Fundamentação comunicada:** separada da interna e validada no servidor (§12–§13, A3): qualquer reprodução de 12
  caracteres normalizados de mensagens ou relatos é recusada; paráfrases, resumos e menções a circunstâncias que
  permitam deduzir quem denunciou dependem do procedimento e da revisão independente.
- **Evasão por conta nova:** depois da exclusão, a decisão fica sem identidade; não há vínculo com uma conta nova.
- **Leitura do encerrado:** segue a semântica homologada da saída (não lê); a defesa usa a decisão e o recurso.
- **Estado `RESTRICTED` no front:** mapeado em `network-core`/`network-ui`; telas não revisadas visualmente.

## 12. `CI-03c-2b-AUDIT-CORRECTION-01` (2026-12-14) — 5428 v1.1

| Achado | Problema | Correção | Evidência estática | Harness |
|---|---|---|---|---|
| A1 | categoria e regra podiam não ter relação com as denúncias | catálogo com `categories` por regra; `RULE_CATEGORY_MISMATCH`; categoria fora das denúncias → `CATEGORY_NOT_IN_CASE`, salvo **reenquadramento** (30–1000) com evidência do caso consultada por quem decide; reenquadrar sem necessidade e cautelar reenquadrada → `INVALID`; decisão grava `case_categories` e `reclassification` (CHECK na tabela); auditoria registra o motivo | checagens de `moderation_decide` e da tabela; 6 mutações | V1.1 (negativas), V1.2 (reenquadramento válido), C1.1 |
| A2 | encerramento reaproveitava a saída voluntária (`LEAVE`) e a interface não distinguia | `network_terminate_participation`: mesmos efeitos do ramo `LEFT` de `network_apply` (fragmentos conferidos contra a cópia canônica 5414), revogação **`MODERATION`** (restrição `chk_network_consent_event_reason` ampliada); `participation_left_at` na decisão; `left_by_moderation` no estado; quem já saiu não é remarcado; reversões (anular, reduzir, retorno) encerram só a restrição | checagens + 5 mutações | T1.1, T1.5 (voluntária × compulsória), R2.1 (anulação + reativação voluntária, nada restaurado), R2.2 (redução), T1.4 (retorno) |
| A3 | fundamentação única, protegida só por instrução de interface | fundamentação **interna** (completa; só moderação/revisão) e **comunicada** (decisão, recurso e retorno) validada no servidor por `network_public_text_issue`: recusa ids, e-mails, telefones/documentos, apelidos dos denunciantes do caso, cópia literal (≥ 12) de mensagens da evidência ou de relatos; a pessoa afetada só recebe a comunicada | checagens + 5 mutações; parser do front recusa chaves internas | F1.1 (6 recusas, nada gravado), N1.1 (não exposição), C1.2 (revisor vê as duas) |
| A4 | meta de 5 dias úteis calculada como 7 dias corridos | `network_business_due`: conta a partir do dia seguinte, no fuso America/Sao_Paulo, sem sábados, domingos e dias de `network_business_holiday` (2026–2028: feriados nacionais, Paixão de Cristo e os pontos facultativos de Carnaval e Corpus Christi adotados pela operação); fim = 00h00 do dia seguinte ao último dia útil; recurso 5, cautelar 2, retorno 20; indicadores de atraso; **a meta não altera nada** | checagens + 4 mutações; modelo recalcula o calendário pela Páscoa | B1.1 |

**Critério operacional de dias úteis:** dia útil = segunda a sexta, fora do calendário `network_business_holiday`, no
fuso de São Paulo. O calendário cobre 2026–2028 e é mantido por migration; depois dele, só fins de semana contam
(o indicador `holiday_calendar_until` mostra a cobertura). Feriados estaduais e municipais não entram.

**Assinaturas alteradas (5428 ainda não executada):** `moderation_decide(uuid, text, text, text, text, text, text, integer, uuid)`,
`moderation_review_appeal(uuid, text, text, text, text)`, `moderation_review_return(uuid, text, text, text)`.
**Novas:** `network_business_due`, `network_public_text_issue`, `network_terminate_participation`; tabela
`network_business_holiday` (39 dias). Rollback restaura também `chk_network_consent_event_reason` e só segue sem
revogações `MODERATION`.

**Static check:** a moldura de mutações passou a tratar mutação sem alvo como **falha** (antes contava como detectada);
duas mutações antigas foram reapontadas.

## 13. `CI-03c-2b-AUDIT-CORRECTION-02` (2026-12-14) — 5428 v1.2 (só A3)

**Causa raiz.** `network_public_text_issue` comparava o conteúdo protegido **inteiro** com o texto comunicado
(`position(lower(btrim(e.body)) in lower(p_text))`). Um trecho parcial (ex.: “enviou informações pessoais” de “O comprador
enviou informações pessoais durante a conversa.”) passava, contrariando a regra declarada de 12 caracteres.

**Regra adotada.**
- **Normalização** (`network_text_norm`, imutável, sem extensão): minúsculas; acentos e cedilha do português removidos por tabela fixa (`á→a … ç→c, ñ→n`); qualquer sequência de espaços/quebras vira um espaço; bordas aparadas. Aplicada igualmente ao texto comunicado, às mensagens, aos relatos, aos apelidos e ao vocabulário padronizado.
- **Reprodução** = existe uma sequência contígua de **12 caracteres** (espaços e pontuação contam) presente no texto comunicado normalizado e em algum conteúdo protegido normalizado do caso — evidências (todas as mensagens copiadas, de qualquer autor) e relatos (`details`) das denúncias. Integral, parcial, no início, no meio ou no fim. 11 caracteres não bastam.
- Mantidas: identificadores (ids, e-mails, telefones/documentos), apelidos de denunciantes (agora também normalizados) e tamanho.
- Ordem: identificadores → apelidos → limite de custo → reprodução. Resposta: só `status` e `reason`; nunca o trecho.
- Aplicada no servidor antes de gravar, nos três fluxos comunicáveis: decisão, revisão de recurso e revisão de pedido de retorno (retorno de caso já purgado: só identificadores, porque não resta conteúdo protegido).

**Falsos positivos — linguagem padronizada (regra determinística).** Uma sequência coincidente **não** conta quando, sem os espaços das pontas, está **inteiramente contida** no vocabulário público fixo: títulos e resumos das regras ativas do catálogo e os seis rótulos de categoria. Esse vocabulário vem só de dados fixados por migration (nunca de mensagens, relatos ou apelidos). Qualquer sequência que avance além dele — por exemplo, o título da regra seguido de um nome ou detalhe da mensagem — continua recusada. Expressões genéricas fora desse vocabulário que coincidam com 12 caracteres de uma mensagem do caso (ex.: “durante a conversa.”) **são recusadas**: escolha conservadora, documentada, e a orientação ao moderador é reescrever sem copiar.

**Custo e desempenho.** Texto comunicado ≤ 1000 caracteres → no máximo 989 sequências; conteúdo protegido do caso: sequências distintas de todas as mensagens (≤ 1000 caracteres cada, ≤ 6 por denúncia) e relatos (≤ 500); comparação por igualdade (junção por hash), uma vez por envio; o vocabulário padronizado só é consultado para as sequências coincidentes. Limite explícito: acima de **2.000.000** de caracteres protegidos no caso, a validação recusa sem verificar (`VERIFICATION_LIMIT`, falha fechada) — não há aprovação silenciosa.

**Separação interna × comunicada.** Sem alteração de comportamento: a pessoa afetada só recebe `public_rationale` (decisão, recurso, retorno); nenhuma função usa a interna como reserva (o static check recusa `coalesce(… public_rationale, …)`).

| Requisito | Código | Prova |
|---|---|---|
| reprodução integral, de 12, de mais de 12, início, meio e fim | `network_public_text_issue` (n-gramas) | F1.1 |
| relato da denúncia | idem (fonte `details`) | F1.2 (`v_rel`) |
| maiúsculas, espaços/quebras, acentos | `network_text_norm` | F1.1, F1.2 |
| identificadores e apelidos continuam | idem | F1.1 |
| texto genérico legítimo aceito; linguagem padronizada aceita | exceção `std` | F1.2, S2.1 |
| exceção não abre passagem a conteúdo protegido | `position(btrim(pg.g) in std.s)` | F1.2 |
| 11 caracteres não bastam | `c_gram = 12` | F1.2 |
| decisão, recurso e retorno, sem gravação parcial nem aviso | três fluxos | F1.1, F1.3 |
| nada interno para o colecionador | `list_my_moderation_decisions` | N1.1 |
| limites de custo | `c_limit`, `VERIFICATION_LIMIT` | static check + mutação |

**Static check.** 12 mutações novas da A3 (comparação inteira, 11/13 caracteres, sem normalização, sem acentos, mensagens fora, relatos fora, exceção com conteúdo protegido, exceção por sobreposição parcial, sem limite de custo, fallback para a interna, retorno sem validação) e um modelo Python espelhado (casos do pedido, acentos, 11 × 12, linguagem padronizada e sua fronteira). Mutação sem alvo continua sendo falha.

## 14. Harness 5915 — tentativa com SQLSTATE 42601 e correção (`CI-03c-2b-HARNESS-5915-SYNTAX-FIX-01`)

**Implantação da 5428 v1.2 no LIVE (inalterada nesta rodada):** `run-20261212T020623Z` — PRE PASS → 5428 exit 0 → POST PASS;
sha256 `c2b1ca53655773380e7e1fb0fb735df600a557751a30c770cc488687eeea6e07`.

**Tentativa do harness (histórico preservado):** `run-20261212T021351Z`, manifesto `CI03C2B_HARNESS_MANIFEST.txt` de sha256
`ed81046c5b322aae0f8778d088975b7f3b966e72850535b96b9fb9d08e5b11a1` (harness-fonte `4301abd3bf97f6ce9535778bf6abf65759a8adba785a317fdaa2bde28ba9caeb`,
RUN `e1899421c9c5bf0458da8aaf2382b693144c40e6ef782e51998a96f42918b273`) — passo 1 (POST) PASS; passo 2 STOP, exit 1,
SQLSTATE **42601** `syntax error at or near "by"` na linha 335 do RUN (`bx uuid; by uuid;`). A falha ocorreu na compilação
do bloco PL/pgSQL, antes de qualquer verificação; a moldura transacional garante que nada foi gravado. **Esse manifesto
não deve ser reutilizado.**

**Causa raiz:** a variável `by` (introduzida na `AUDIT-CORRECTION-02`, cenário sintético da A3) é palavra reservada do
PL/pgSQL. O static check não conferia nomes de variáveis contra palavras reservadas.

**Correção:** `by` → `v_msg_a3_second` (declaração e atribuição; nenhum texto de mensagem, asserção, dado de entrada ou
critério mudou). Harness 5915 v1.3; RUN e manifestos regenerados pelo gerador (não editados à mão). A 5428 não mudou.

**Prevenção:** o static check passa a extrair os nomes declarados em todas as seções `DECLARE` da migration, do harness e
do RUN e recusar palavras reservadas do SQL e do PL/pgSQL (4 mutações novas, incluindo o defeito real). Conferência
textual: **não substitui a compilação real pelo PostgreSQL** — a prova continua sendo a execução autorizada do harness.


## 15. Harness 5915 — tentativa com SQLSTATE 42883 e correção (`CI-03c-2b-HARNESS-5915-HELPER-FIX-01`)

**Tentativa do harness v1.3 (histórico preservado):** `run-20261212T022352Z`, manifesto `CI03C2B_HARNESS_MANIFEST.txt` de sha256
`d182397bf43085548b92c6dd7f459e160b4a4c5094f3c30536c28b10c4687bde` (harness-fonte `470b534937199c8ea5c711ddb9a0d8ebbad78b2f2c0b899e7e00f1c01d877d05`,
RUN `42bb42feb8ffaea7dd5decf6bed15e2a24786ae87ac895b58875946de6a23889`) — passo 1 (POST) PASS; passo 2 **C3ENO**
(`MS_C3E REPROVADO`, gate FAIL), passes 22 / total 23, falha `X.1`, trava intacta; SQLSTATE **42883**
`function pg_temp.wh_5915_item(jsonb, unknown, unknown, uuid) does not exist`. A moldura abortou a transação: nada gravado.
**Esse manifesto não deve ser reutilizado.**

**Causa raiz:** o harness chama `pg_temp.wh_5915_item` 7 vezes (provas de prazo do recurso, retorno após 12 meses,
anulação/regra comunicada e redução de encerramento), sempre com `(jsonb, literal, literal, uuid)`, mas a definição
não foi trazida quando os auxiliares do harness 5914 (`wh_5914_item`) foram adaptados. Os demais 14 auxiliares chamados
têm definição única no próprio script; não há dependência de função temporária de outra sessão (`pg_temp` é por sessão
e a moldura roda tudo numa só transação). O static check só conferia escrita e uso de auxiliares fora do subbloco,
não a existência das definições.

**Correção (harness 5915 v1.4):** definição única de `pg_temp.wh_5915_item(p_list jsonb, p_key text, p_field text, p_id uuid)
returns jsonb`, `language sql immutable`, na preparação transacional antes de `wh_5915_counts`: lê só o array
`p_list -> p_key` (array ausente ou de outro tipo → nenhum item), devolve o primeiro objeto, na ordem do array
(`with ordinality … order by`), cujo `p_field` é igual a `p_id`, ou `null`. Sem escrita, sem tabela, sem privilégio novo.
Um `null` faz a asserção correspondente falhar — não mascara falha. Nenhum cenário, dado sintético, asserção, critério,
sentinela ou abortamento mudou. RUN e manifesto regenerados pelo gerador. A 5428 não mudou.

**Prevenção:** o static check passa a conferir, no harness e no RUN, que toda função `pg_temp.wh_5915_*` chamada (fora de
comentários) tem exatamente uma definição, com assinatura igual à fixada (`HELPER_SIGNATURES`, incluindo parâmetros com
padrão), que cada chamada tem quantidade de argumentos aceita e que argumentos cujo tipo é determinável (variável declarada
ou conversão explícita) são compatíveis. 11 mutações novas (100/100), incluindo a remoção da definição de `wh_5915_item`
(harness e RUN) e a definição só citada em comentário. Conferência textual: **não substitui a compilação e execução reais**.

## 16. Homologação LIVE e encerramento (`CI-03c-2b-LIVE-CLOSEOUT-01`)

| Etapa | Run | Resultado |
|---|---|---|
| PRE → 5428 → POST (`CI03C2B_MANIFEST.txt`, `796b7511…83f5fb`) | `run-20261212T020623Z` | PASS, exit 0, PASS |
| Harness 5915 v1.2 (manifesto `ed81046c…11a1`) | `run-20261212T021351Z` | **FAIL** — SQLSTATE `42601`, identificador reservado `by`; corrigido no §14 |
| Harness 5915 v1.3 (manifesto `d182397b…7bde`) | `run-20261212T022352Z` | **FAIL** — `C3ENO`, `X.1`, SQLSTATE `42883`, auxiliar `wh_5915_item` sem definição; corrigido no §15 |
| Harness 5915 v1.4 (`CI03C2B_HARNESS_MANIFEST.txt`, `96523665…f82716`) | `run-20261212T023038Z` | **PASS** — `C3EOK`, `MS_C3E APROVADO`, 45/45, 0 falhas, `gate = PASS`, `trap_intact`, 1.750 ms, aborto intencional |
| Conferência final (`CI03C2B_HARNESS_AFTER_MANIFEST.txt`, `2e54fc44…12c0`) | `run-20261212T023248Z` | POST PASS |

As duas tentativas reprovadas ficam registradas como **falhas corrigidas só no harness**: a moldura transacional abortou
as duas, nada foi gravado, e a 5428 não mudou. Os manifestos usados nelas não devem ser reutilizados.

**Conferência final** — todos os indicadores `true`:
- aplicada; corpos conferem; agendamento; catálogo de regras; calendário de dias não úteis;
- tabelas privadas e vazias (sem resíduo do ensaio);
- internas fechadas; públicas só para `authenticated`; definer só nas públicas; `search_path` vazio; sem sobrecarga;
- identidades sem cascata; imutabilidade; caso com ação; consentimento com moderação;
- descoberta fechada; conversas fechadas; `WISHLIST_MATCHING` não publicado; suspensão global desligada.

**Assinaturas:** funções `e5c960e205e76690df8d851544f26e53` · ACL `32edfc20a68882fe7f5daaef05161764` ·
tabelas `1a52b6a484d13c14e791e42fd1608d1f`.

**Cópia canônica:** `database/schema/5428_create_sanctions_and_appeals.sql`, byte a byte, sha256
`c2b1ca53655773380e7e1fb0fb735df600a557751a30c770cc488687eeea6e07`. As migrations homologadas anteriores (5409, 5414,
5422–5427) continuam idênticas.

**Homologado funcionalmente (DR1–DR10 e A1–A4, §1, §12, §13):**
- medidas só na Rede: advertência, suspensão de 7 ou 30 dias, cautelar de até 7 dias e encerramento compulsório da
  participação (efeitos da saída, revogação `MODERATION`, retorno só após 12 meses por análise individual);
- nada é automático: toda decisão é de uma pessoa, fundamentada, com regra do catálogo (código + versão) e imutável;
  efeitos mudam só por eventos (anulação, redução, levantamento, substituição, retorno);
- revisor elegível (autorização própria, diferente do decisor, fora das partes) exigido para qualquer medida restritiva
  e para toda revisão; recurso único em até 15 dias, não suspensivo, manter/reduzir/anular, redução nunca prolonga;
- metas operacionais em dias úteis (America/Sao_Paulo): recurso 5, cautelar 2, pedido de retorno 20 — administrativas,
  sem efeito automático; calendário nacional **só de 2026 a 2028** (depois, só fins de semana contam; feriados
  estaduais e municipais não entram; manutenção por migration);
- durante a restrição: leitura autorizada preservada, sem envio; bloqueios prevalecem; pendências enviadas ocultas sem
  cancelamento;
- nenhuma restauração automática de conexões, solicitações, conversas ou autorizações;
- fundamentação interna (só moderação autorizada) separada da comunicada, validada no servidor; reprodução de qualquer
  sequência de 12 caracteres normalizados de mensagens da evidência ou relatos é recusada;
- conflito de interesses também nas funções da 2a; denunciante só vê Recebida/Em análise/Concluída;
- retenção administrativa **proposta**: evidências 180 dias (preservadas no prazo de recurso, com recurso pendente ou
  preservação excepcional limitada), decisões 24 meses após o fim — **sujeita à validação jurídica**;
- suspensão global intocada; nenhum moderador ou revisor designado.

**Homologação funcional ≠ abertura aos usuários.** A CI-03c-2b está implantada e provada no banco, mas a Rede continua
fechada: nenhuma pessoa pode ser sancionada enquanto não houver decisor e revisor designados.

**Recuperação:** o rollback destrutivo (§10) só é admissível na janela sem dados, comprovada pela guarda e reconferida
na transação. Depois de qualquer uso real, a correção é por nova migration.

**Pendente para o piloto (nada disso foi feito nesta etapa):**
1. revisão jurídica conjunta de CI-03a, CI-03b, CI-03c-1, CI-03c-2a e CI-03c-2b;
2. validação da retenção e da preservação de evidências e decisões;
3. revisão e publicação única dos Termos da Rede e da Política de Privacidade (minutas não publicadas);
4. confirmação operacional do canal `suporte@mmkyu.com.br`;
5. designação independente de decisor (moderador) e revisor;
6. build e inspeção visual na máquina do proprietário (telas de decisão, recurso, retorno e faixa de restrição);
7. testes integrados de segurança, desempenho com volume representativo, concorrência real e experiência;
8. piloto fechado com critérios de entrada e saída definidos.
