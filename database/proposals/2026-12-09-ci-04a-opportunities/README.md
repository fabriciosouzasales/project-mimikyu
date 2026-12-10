# CI-04a — Fundação das oportunidades (Matching Inteligente) — Rodada A

**Estado (2026-12-10, `CI-04a-LIVE-CLOSEOUT-01`): FUNDAÇÃO CONCLUÍDA E HOMOLOGADA NO LIVE.** 5422 v1.1 aplicada e validada (PRE/POST PASS, harness 5909 44/44 C4MOK, conferência posterior PASS); cópia canônica em `database/schema/`. Ressalvas: concorrência real e desempenho representativo não homologados. Detalhe e evidências na §18. (Na LAB-SAFETY-CLOSEOUT-01: "LAB-04 (propriedade do banco) e LAB-05 (identidade da instância) fechados …; NADA EXECUTADO EM BANCO".)
- 5422 aplicada no LIVE em 2026-12-10 (`run-20261210T022611Z`); harness 5909 aprovado (`run-20261210T022902Z`). Até a `CI-04a-LIVE-PRE-01`: nenhum SQL no LIVE.
- `WISHLIST_MATCHING` não publicado e a descoberta continua fechada.
- Nenhum consentimento real foi criado. Interface ainda não implementada.
- Próximo passo: `CI-04a-UI-01`, a página Oportunidades (contrato §21.14).

## 1. Referências e decisões incorporadas

Contrato CI-01 v0.55 §21 (D-18 a D-29, aprovadas) e as decisões complementares do proprietário nesta rodada:

| Decisão | Conteúdo adotado |
|---|---|
| D-27 (valor) | 10 consultas por 60 s; 100 por 24 h; 25 identidades distintas por carta em 24 h. Os três limites são cumulativos, contados no banco, em janelas móveis. Uma recusa não consome nada. |
| C1 | Visão geral sem indicadores: nenhuma função de visão geral é criada. Consulta = pedido efetivo de oportunidades para **uma** carta desejada; repetir, trocar o filtro ou atualizar conta de novo. |
| C2 | Ocultar é livre, reversível, sem aviso ao ocultado e não conta consulta. Funciona com os limites esgotados. A reposição vem na mesma operação e, se trouxer identidade nova, consome saldo de identidades. Reexibir não reinicia janela. |
| C3 | Só o gancho `network_opportunity_blocked` (hoje `false`). A CI-03c substitui o corpo antes de qualquer abertura. Sem exceção temporária: com a descoberta fechada, nenhuma função pública chega a usá-lo. |
| C4 | k = 5, na escada município → região geográfica imediata → UF → país, limitada ao menor alcance dos dois. "País" só com os dois em "Todo o Brasil". |

O contrato §21 **não foi alterado** nesta rodada. A emenda que registra o valor da D-27 e C1–C4 fica proposta para depois da auditoria (§10).

## 2. Artefatos

| Arquivo | Papel | sha256 (16) |
|---|---|---|
| `5422_create_wishlist_opportunity_foundation.sql` | migration candidata (write) | `fc2d290d1c067a80` |
| `CI04A_PRE_readonly.sql` | gate antes | `bdde25f336c90c51` |
| `CI04A_POST_readonly.sql` | gate depois (md5 dos corpos, privilégios, tabelas vazias, invariantes) | `bf77efde2b2d8b43` |
| `ROLLBACK_5422.sql` | rollback integral (só os objetos da 5422) | `03e678b6242032b6` |
| `5909_validate_ci04a_opportunities_HARNESS.sql` | harness (37 verificações) | `04096da1a2f7bd4a` |
| `5909_RUN_ci04a_harness_rollback_MGMTAPI.sql` | moldura 5905 + 5909 + sentinela C4MOK/C4MNO | `76aed5366cf47fc8` |
| `CI04A_MANIFEST.txt` | PRE → 5422 → POST | `74ffc2036242d686` |
| `CI04A_HARNESS_MANIFEST.txt` | POST → RUN (depois da 5422) | `4a994ab0e9403aa3` |
| `CI04A_HARNESS_AFTER_MANIFEST.txt` | POST de novo (vazias, invariantes) | `5293cd91a2a8da7d` |
| `CI04A_ROLLBACK_MANIFEST.txt` | POST → ROLLBACK → PRE | `bebee4a1d821624b` |
| `build_ci04a.py` | gera PRE, POST, ROLLBACK, RUN e manifestos | `2d5e3db7cc0d1945` |
| `static_check_ci04a.py` | verificação estática + 28 mutações | `e9fee03b31fa0cb1` |
| `WISHLIST_MATCHING_proposta_revisao_2026-12.md` | proposta de revisão do consentimento, **não publicada** | `f14ebd6bfe1d6936` |

Numeração verificada no repositório: 5422 e 5909 livres (a última migration da série é a 5421; o último harness, o 5908).

## 3. Contrato de entrada e saída

### Funções públicas

Todas são `SECURITY DEFINER`, com `search_path` vazio, só para `authenticated`. Com a descoberta fechada, devolvem `{"status":"DISCOVERY_CLOSED"}` antes de qualquer leitura ou gravação.

| Função | Entrada | Saída (`status` OK) |
|---|---|---|
| `get_my_wishlist_opportunities` | `p_entry_id` (linha da **própria** Lista de desejos), `p_conditions text[]` (códigos canônicos; vazio = todas) | `{status, opportunities[], more_later}` |
| `hide_my_wishlist_opportunity` | `p_entry_id`, `p_ref` | `{status, hidden: true, replacements[], more_later}` |
| `unhide_my_wishlist_opportunity` | `p_entry_id`, `p_ref` | `{status}` |
| `list_my_hidden_wishlist_opportunities` | `p_entry_id` | `{status, hidden[{ref, nickname, hidden_at}]}` |

### Oportunidade (D-28): exatamente estas chaves

| Chave | Conteúdo |
|---|---|
| `ref` | Opaco e aleatório, um por interessado + variante + dono. Serve só para ocultar. |
| `nickname` | Apelido da Rede do dono. |
| `language` | Código do idioma. Com desejo "qualquer idioma", o do melhor exemplar. |
| `best_condition` | Código canônico (M, NM, LP, MP, HP, DMG), sem quantidade. |
| `proximity_band` | Faixa da 5410, só quando o município pode ser exibido; senão `null`. |
| `area` | `{level: MUNICIPALITY, municipality, uf}`, `{level: IMMEDIATE_REGION, region, uf}`, `{level: UF, uf}`, `{level: COUNTRY, country: "BR"}` ou `{level: WITHIN_REACH}`. |

Nunca saem ids de usuário, acervo, exemplar ou desejo, quantidade, acervo, Lista de desejos de terceiros, contato, CEP, bairro, coordenadas, distância ou contagens.

### Status

`OK` · `DISCOVERY_CLOSED` · `NOT_PARTICIPANT` · `PREPARING` · `PAUSED` · `LEFT` · `REQUIRES_ATTENTION` · `NOT_ELIGIBLE` (não adulto) · `NO_AUTHORIZATION` · `ENTRY_NOT_FOUND` · `NOT_FOUND` · `RATE_LIMITED` / `DAILY_LIMIT` (só `{status, retry_after_seconds}`).

- Desejo de outra pessoa e desejo inexistente têm a mesma resposta.
- Erros: 28000 `NOT_AUTHENTICATED`; 22023 `INVALID_CONDITION` / `INVALID_CALL`.

### Objetos privados

Todos com RLS ligada, nenhuma política e nenhum privilégio para `anon`/`authenticated`:
- `network_opportunity_query`: consultas aceitas.
- `network_opportunity_reveal`: identidades reveladas por variante, com o `ref`.
- `network_opportunity_hidden`: ocultações, com o apelido guardado no momento de ocultar.
- `network_opportunity_view`: filtro e referências da última consulta.

Oito funções internas, sem `EXECUTE` para clientes. Índice novo `ix_physical_card_card_variant`.

## 4. Diagnóstico de aderência (contrato v0.55 §21 + C1–C4)

| Requisito | Onde está | Prova preparada |
|---|---|---|
| D-18: até 5, um por dono | `exit when cardinality(v_refs) >= c_slots`; `distinct on (owner_id)` | M.1, M.6 |
| D-19: variante, idioma, AVAILABLE (5419), elegibilidade dos dois, autorização, alcance | CTE `copies`/`cand`; `network_eligible_participants` = 5409 + adulto | M.2, M.6, M.7, M.10, R.1–R.4, S.3 |
| D-20/D-29: ordem | faixa exibível → melhor condição → `md5(interessado:dono:variante)` | M.1, M.4 |
| D-21: filtro antes do limite | `pc.condition_code = any (v_conds)` dentro de `copies` | M.4 |
| D-23/C2: ocultar e repor | `network_opportunity_hide_core` + REFILL | L.5, H.1–H.5 |
| D-26/C4: k = 5 | `leveled` (escada) + faixa só com município | M.3, M.4, M.7, G.1, G.3, G.4 |
| D-27: limites | `c_minute`, `c_day`, `c_ident`; trava consultiva por interessado | L.1–L.8 |
| D-28: campos | `jsonb_build_object` fechado | G.2 |
| C1: sem visão geral nem consulta oculta | não existe função de visão geral; só a consulta por carta | estático |
| C3: bloqueio | gancho em `cand`; descoberta fechada | estático (POST: `corpos_conferem`) |
| Descoberta fechada | as 4 públicas verificam primeiro | S.1; POST |
| Isolamento | desejo próprio (`w.user_id = p_viewer`); `ref` amarrado ao interessado e à variante | S.5, H.3, G.2 |

**Interpretações para a auditoria.** Nenhuma reabre decisão aprovada; cada uma pode ser revista sem mudar a estrutura.
- **A-1.** "Carta desejada" para os limites e a ocultação = **variante**, não a linha da Lista de desejos. Remover e reincluir não reinicia nada, e dividir o desejo por idiomas não multiplica o saldo.
- **A-2.** Ordenação pela proximidade **exibível**:
  - a faixa entra na ordem só quando o município pode ser exibido;
  - quando a área é ampliada, a posição na lista usa o nível de área, para não deixar inferir a faixa oculta;
  - consequência: um dono mais perto, mas em área esparsa, pode aparecer depois de um mais distante numa cidade densa.
- **A-3.** A faixa (5410) só sai junto com o município. Com região, UF ou país, sai `null`.
- **A-4.** Alcance "bairro" só vale com os **dois** em `NEIGHBORHOOD` efetivo (CEP confirmado + autorização de bairro). O bairro nunca é exibido.
- **A-5.** k conta todos os participantes elegíveis da área, inclusive o par, tenham cartas ou não.
- **A-6.** A elegibilidade soma a faixa etária ADULT ao estado derivado da 5409.
- **A-7.** A janela de identidades usa a **última exibição** (renovada a cada exibição). É conservador: toda identidade exibida nas últimas 24 h ocupa saldo.
- **A-8.** A reposição devolve só referências novas em relação ao último resultado e usa o filtro guardado. O chamador não escolhe filtro.
- **A-9.** `more_later` (booleano) aparece quando faltou saldo. É o "aviso honesto" do §21.3; não é contagem.
- **A-10.** O filtro aceita os códigos canônicos M/NM/LP/MP/HP/DMG. A D-21 cita NM, SP, MP, HP, DM; o mapeamento SP→LP e DM→DMG, com M incluído, fica para a interface.
- **A-11.** Com desejo "qualquer idioma", o idioma exibido é o do melhor exemplar compatível.

## 5. Limites D-27: tratamento e provas

- **Contagem.** Só no banco, em `network_opportunity_query` (janela de 60 s e de 24 h por índice `(viewer_id, queried_at)`) e `network_opportunity_reveal` (janela de 24 h por `(viewer_id, card_variant_id, last_revealed_at)`).
- **Recusa.** `RATE_LIMITED` e `DAILY_LIMIT` retornam antes de qualquer gravação: nada é inserido, apagado ou revelado. O static check prova a ordem: todas as recusas vêm antes da primeira escrita.
- **Concorrência.** `pg_advisory_xact_lock(hashtextextended('ci04a-opportunities:' || interessado))` no núcleo, em ocultar e em reexibir. Chamadas da mesma conta se serializam, então contagem e gravação acontecem sem corrida.
- **Nada reinicia.** As janelas são por interessado (consultas) e por interessado + variante (identidades). Filtro, atualização, paginação (não existe), ocultar e remover/reincluir o desejo não tocam nessas chaves.
- **Provas preparadas (harness, não executado):**
  - L.1: 10 aceitas, a 11ª recusada sem gravar nada.
  - L.2: a 101ª em 24 h, `DAILY_LIMIT` com espera de cerca de 23 h 50 min.
  - L.3: janela móvel e limpeza.
  - L.4: remover/reincluir mantém o limite diário, as identidades e as ocultações.
  - L.5: exatamente 25 identidades, a 21ª ocultação sem ninguém novo.
  - L.6: com o saldo esgotado, só as já reveladas.
  - L.7: liberação do saldo após 24 h.
  - L.8: trava consultiva presente.
  - Também cobrem limites: H.1 (ocultar com o limite esgotado), H.5 (reposição sem consulta) e M.5 (repetição sem identidade nova).
- **Pendente:** prova dinâmica com **duas sessões simultâneas** (mesma ressalva aceita na 5419). O harness roda numa transação só; a serialização está provada estaticamente e pela trava presente (L.8). Roteiro proposto: duas sessões no ambiente local PG17 do proprietário ou numa janela autorizada, sem dados reais.

## 6. Privacidade geográfica (D-26/C4)

1. **Alcance do par** = o menor alcance efetivo dos dois (bairro < cidade < região < estado < Brasil). O alcance efetivo vem da 5409: bairro só com CEP confirmado + autorização.
2. **Nível exibido** = o mais fino entre município, região imediata, UF e país em que a área do **dono** tem pelo menos 5 elegíveis, e nunca acima do nível do alcance do par. Sem nível válido: `WITHIN_REACH`, sem município nem faixa.
3. **Faixa (5410)** só com o município. Nunca CEP, bairro, coordenada, distância ou contagem.
4. **Provas preparadas:**
   - M.3: município com 38 elegíveis.
   - M.4: região (m_b com 2) e UF (m_c com 2).
   - M.7: país só com os dois em "Brasil".
   - G.1: 2 elegíveis com alcance "cidade" → `WITHIN_REACH`.
   - G.3: oráculo independente via `network_status_for`.
   - G.4: bairro.
   - G.2: varredura de todas as respostas atrás de ids, e-mail, CEP, bairro e coordenadas.

## 7. Ocultação e reposição (D-23/C2)

- **Ocultar.** Grava (interessado, variante, dono, apelido no momento) e não conta consulta. Recalcula com o **filtro guardado** e devolve só as referências novas. Identidade nova consome saldo; sem saldo, nenhuma, e `more_later` = true.
- **Interessado sem aptidão.** Se ele deixou de estar apto (pausado, sem autorização), a ocultação vale e a resposta vem sem reposição.
- **Reexibir.** Apaga a ocultação. Não toca em consultas nem identidades.
- **Ocultados.** Lista ref, apelido guardado e data. Nada sobre a disponibilidade atual.
- **`ref` inválido.** De outro interessado, de outra carta ou inexistente: `NOT_FOUND`.

## 8. Desempenho: metodologia (metas **não** homologadas)

**Hipótese de referência, não meta:** ≤ 300 ms no servidor por carta com 5.000 participantes e 100.000 exemplares disponíveis.

### Custo por chamada (estimativa estrutural, não medida)

- (a) Conjunto de elegíveis: O(P). Junta participação, usuários, localização, idade e autorizações.
- (b) Exemplares da variante: O(cópias da variante), pelo índice novo `ix_physical_card_card_variant` (sem ele, o caminho seria varrer os exemplares).
- (c) Contagens k agrupadas sobre (a): O(P).
- (d) Distância por candidato: O(candidatos).
- (e) Gravações pontuais: até 5 upserts e 1 insert.

O termo dominante esperado é (a)+(c), linear em participantes.

### Medição (harness de desempenho 5910, a preparar antes de qualquer implantação)

- **Ambiente isolado:** ambiente local PG17 do proprietário com o esquema canônico, ou transação abortada autorizada no LIVE.
- **Massa sintética:** P ∈ {500, 5.000}; C ∈ {10.000, 100.000}; distribuição de exemplares por variante concentrada (variantes populares com até 500 donos); 5 UFs densas e cauda esparsa.
- **Medição isolada:** `EXPLAIN (ANALYZE, BUFFERS)` do núcleo para 3 perfis (variante rara, mediana e popular), 30 repetições cada.
- **Percentis:** p50, p95 e p99 sobre 200 chamadas com interessados e cartas aleatórios.
- **Concorrência:** 10 e 50 sessões em paralelo, com interessados distintos e com o mesmo interessado (este último mede a espera na trava).

**Critérios verificáveis** (a fixar com os números medidos):
- sem varredura sequencial de `physical_card`;
- buffers por chamada com teto definido;
- p95 abaixo da meta aprovada;
- regressão = p95 ou buffers acima de +20% em relação à linha de base registrada.

**Melhorias já previstas, se a medição pedir:**
- restringir o conjunto de elegíveis às UFs dos candidatos;
- agregados por área mantidos por gatilho;
- materializar o conjunto por janela curta.

Nada disso entra sem medição.

## 9. Verificações desta rodada

| Categoria | Situação |
|---|---|
| Implementado localmente | Todos os artefatos da §2. |
| Verificado estaticamente | `python static_check_ci04a.py` → **PASS, 28/28 mutações detectadas**. Cobre determinismo do gerador, regras de gate do executor, controles da 5422, harness, moldura, rollback e hashes dos manifestos. Os gates PRE e POST passam na regra de somente leitura do executor (um SELECT, sem `$`, sem palavra de escrita). |
| Revisão interna de compilação/semântica (subagente, só leitura) | 1 bloqueante achado e **corrigido**: o usuário menor do fixture tinha 14 anos e o cadastro de menores de 17 está fechado (5413, `MINOR_SIGNUP_CLOSED`); passou a 17 anos e 6 meses, como no 5905. Menores aplicados: o núcleo deixou de calcular o conjunto de elegíveis duas vezes (o interessado já é ACTIVE derivado; basta conferir a faixa adulta, equivalência provada em M.10). Simulação do fixture confere com as 37 expectativas. Registrado: os md5 de dados vivos podem dar STOP falso (§10 item 7); par em bairro exibe no máximo o município (mesmo município dos dois). |
| Testado em ambiente isolado | **Não.** O ambiente do agente não tem PostgreSQL. A sintaxe e a semântica do SQL foram conferidas **por inspeção**, e só a execução do harness as prova. |
| Não executado | Tudo no LIVE: 5422, harness 5909, rollback, harness de desempenho. |
| Pendente de homologação | Ensaio funcional (C4MOK 37/37), concorrência com duas sessões, desempenho, interface, revisão jurídica e publicação de `WISHLIST_MATCHING`, CI-03c (bloqueio). |

## 10. Riscos, pendências e limitações

1. **Sem evidência dinâmica ainda.** Erro de compilação ou de semântica só aparece na implantação (transacional: falha sem efeito) ou no harness (sempre aborta).
2. **Concorrência:** a prova com duas sessões está pendente (§5).
3. **Monitoramento residual pela reposição:** ciclos de ocultar e reexibir revelam mudanças entre as identidades já reveladas, sem identidade nova além das 25. A interface pode limitar a frequência; uma mitigação no banco, se desejada, exige decisão.
4. **Política de privacidade:** o registro de identidades mostradas e a retenção (consultas: 24 h; identidades e ocultações: enquanto a conta existir) devem constar da Política antes do piloto, com revisão jurídica.
5. **Bloqueio:** o gancho fica `false` até a CI-03c. A descoberta fechada impede exposição. A regra do piloto já exige a CI-03c.
6. **k = 5 exato:** resíduo do contrato (§21.12).
7. **Gates com md5 de dados vivos:** atividade de usuários durante a implantação pode reprovar o POST por diferença. É falso positivo: deve gerar STOP e análise, nunca ajuste de critério.
8. **Geografia do harness:** depende de existirem UFs sem participantes elegíveis reais. Hoje é verdade; F.1 confere e recusa se não for.
9. **Caminho aberto das públicas:** com a descoberta aberta, as públicas só repassam ao núcleo, o que está provado estaticamente. O harness exercita o núcleo; o caminho aberto será testado quando a abertura for autorizada.
10. **Emenda do contrato §21 (proposta, não aplicada):**
    - D-27 → "limitação de frequência: 10 consultas por 60 s (APROVADA 2026-12-09)";
    - registrar C1–C4;
    - registrar A-1 a A-11 depois da auditoria.

## 11. Sequência de execução futura (cada passo com autorização própria)

1. Auditoria independente desta Rodada A.
2. Rodada B:
   - `CI04A_MANIFEST.txt` (PRE → 5422 → POST);
   - `CI04A_HARNESS_MANIFEST.txt` (POST → RUN; esperado SQLSTATE **C4MOK**, 37/37, trava intacta);
   - `CI04A_HARNESS_AFTER_MANIFEST.txt` (POST de novo: tabelas vazias, invariantes iguais).
3. Harness de desempenho 5910 (a preparar) e prova de concorrência com duas sessões.
4. Interface (rodada própria), revisão jurídica e publicação de `WISHLIST_MATCHING`, CI-03a/b/c e a regra do piloto antes de qualquer abertura.

## 12. Auditoria independente (ChatGPT) e correções — `CI-04a-A01-AUDIT-FIX-01`

**Versão auditada (preservada):** `C:\Users\Administrador\Downloads\CI-04a-A01-INDEPENDENT-AUDIT.zip`, sha256 `cb9bb85e5356f4b9a0b80899ee5f5c74d99ff85342871ef7af802ee9fe9dfcd3`. A 5422 v1.0 tinha sha256 `fc2d290d…823a8`; o ZIP não foi alterado.

**Parecer:** HOLD para LIVE, com GO para correções dirigidas. Os achados e o tratamento de cada um estão abaixo.

### 12.1 HIGH-01 — alcances mistos (corrigido)

**Defeito confirmado.** Com o menor alcance = bairro, a v1.0 exigia que os **dois** tivessem alcance efetivo `NEIGHBORHOOD`. Isso misturava o *alcance escolhido* com a *capacidade de bairro*. Exemplo: um dono com alcance "estado", CEP confirmado e autorização de bairro, no mesmo bairro de um interessado com alcance "bairro", ficava fora, embora os dois admitam a conexão.

**Correção, separando os três conceitos:**
- **Alcance autorizado (efetivo, 5409):** a área em volta de cada participante.
- **Elegibilidade do par:** a área de **cada um** contém o outro (interseção, equivalente a "vale o menor", D-03). Implementada na nova regra pura `network_pair_in_reach`.
- **Capacidade de bairro:** CEP `CONFIRMED` + autorização `SHOW_NEIGHBORHOOD` vigente. Nova coluna `neighborhood_capable` do conjunto de elegíveis.
  - A área de bairro só existe para quem tem capacidade e só compara com quem também tem ("mostrar bairro ligado pelos dois lados", D-03 §14.2/§15.1).
  - Ela é independente do alcance que o outro escolheu.
- **Granularidade exibível:** inalterada. É a escada k = 5 limitada ao alcance do par; com par em bairro, o máximo é o município (o bairro nunca é exibido).

**Matriz dos 25 pares de alcance efetivo:**

| # | Interessado | Dono | Alcance do par | Condição para entrar | Área exibida no máximo (com k ≥ 5) |
|---|---|---|---|---|---|
| 1 | NEIGHBORHOOD | NEIGHBORHOOD | bairro | os DOIS com capacidade de bairro e mesmo bairro | município |
| 2 | NEIGHBORHOOD | CITY | bairro | os DOIS com capacidade de bairro e mesmo bairro | município |
| 3 | NEIGHBORHOOD | REGION | bairro | os DOIS com capacidade de bairro e mesmo bairro | município |
| 4 | NEIGHBORHOOD | STATE | bairro | os DOIS com capacidade de bairro e mesmo bairro | município |
| 5 | NEIGHBORHOOD | COUNTRY | bairro | os DOIS com capacidade de bairro e mesmo bairro | município |
| 6 | CITY | NEIGHBORHOOD | bairro | os DOIS com capacidade de bairro e mesmo bairro | município |
| 7 | CITY | CITY | cidade | mesmo município | município |
| 8 | CITY | REGION | cidade | mesmo município | município |
| 9 | CITY | STATE | cidade | mesmo município | município |
| 10 | CITY | COUNTRY | cidade | mesmo município | município |
| 11 | REGION | NEIGHBORHOOD | bairro | os DOIS com capacidade de bairro e mesmo bairro | município |
| 12 | REGION | CITY | cidade | mesmo município | município |
| 13 | REGION | REGION | região | mesma região imediata | região imediata |
| 14 | REGION | STATE | região | mesma região imediata | região imediata |
| 15 | REGION | COUNTRY | região | mesma região imediata | região imediata |
| 16 | STATE | NEIGHBORHOOD | bairro | os DOIS com capacidade de bairro e mesmo bairro | município |
| 17 | STATE | CITY | cidade | mesmo município | município |
| 18 | STATE | REGION | região | mesma região imediata | região imediata |
| 19 | STATE | STATE | estado | mesma UF | UF |
| 20 | STATE | COUNTRY | estado | mesma UF | UF |
| 21 | COUNTRY | NEIGHBORHOOD | bairro | os DOIS com capacidade de bairro e mesmo bairro | município |
| 22 | COUNTRY | CITY | cidade | mesmo município | município |
| 23 | COUNTRY | REGION | região | mesma região imediata | região imediata |
| 24 | COUNTRY | STATE | estado | mesma UF | UF |
| 25 | COUNTRY | COUNTRY | Brasil | qualquer lugar do Brasil | país |

Linhas 2–5 (e o simétrico 6, 11, 16, 21): na v1.0, o dono **capaz** com alcance mais amplo ficava fora. Agora entra, se estiver no mesmo bairro. Dono **sem** capacidade continua fora.

**Provas:**
- **Estática, executada:** `matrix_checks` porta a regra para Python e a compara, em 500 casos (25 pares × 5 relações geográficas × 4 combinações de capacidade), com um oráculo independente de interseção. Resultado: 0 divergências e 193 casos no alcance.
- **Mutações detectadas:** `greatest` no lugar de `least`; capacidade exigida de um lado só; par sem a regra de alcance.
- **Dinâmicas preparadas, não executadas:**
  - A.1: os mesmos 500 casos contra a função SQL real.
  - G.4 revista: interessado em bairro × dono "estado", sem e com capacidade, mesmo bairro e bairro diferente.
  - A.2 (inverso): dono em bairro × interessado "cidade", com e sem capacidade.

**Decisão mínima a confirmar (D-31, proposta).** Quando o menor alcance do par é "bairro" e o outro lado **não** tem capacidade de bairro, o par fica **fora**. A interpretação literal de D-03 (bairro "pelos dois lados") foi a implementada. As alternativas seriam:
- ampliar para cidade, o que excederia o alcance escolhido por quem pediu "bairro";
- usar o bairro não confirmado ou não autorizado do outro, o que exporia dado sem consentimento.

As duas violariam regras aprovadas. Confirmar ou decidir de outra forma antes da Rodada B.

### 12.2 MED-01 — taxonomia de condições (registrado, sem mudança no banco)

A correspondência vem da fonte canônica C-229 (`05d`, "Rótulos"), já implementada em `web/lib/colecoes/card-condition.ts`, e não da semelhança dos nomes:

| Rótulo exibido | Código gravado |
|---|---|
| M · Mint | `M` |
| NM · Near Mint | `NM` |
| SP · Slightly Played | `LP` |
| MP · Moderately Played | `MP` |
| HP · Heavily Played | `HP` |
| DM · Damaged | `DMG` |

- A D-21 lista os **rótulos** NM, SP, MP, HP, DM. O filtro no banco continua na escala canônica `card_condition` (sem segunda taxonomia).
- A interface deve reutilizar o mapa único de C-229.
- **Decisão de apresentação a confirmar:** incluir "M · Mint" no filtro. A D-21 não o cita, mas sem ele exemplares Mint ficariam fora quando o filtro é usado. Recomendação: incluir os seis rótulos de C-229.

### 12.3 MED-02 — concorrência (protocolo real preparado, não executado)

**Separação:**
- **Sessão única (harness 5909):** limites, recusa sem consumo, janelas móveis, presença da trava (L.8).
- **Conexões paralelas** (`concurrency/`): processos `psql` simultâneos no **laboratório isolado** `mmkyu_lab_ci04a`. O C1/C9 e o executor recusam qualquer outro banco, inclusive o LIVE (`postgres`).

**Cenários:**

| Cenário | O que prova |
|---|---|
| S0 | A sessão B espera a trava da sessão A (3 s). |
| S1 | 2 × 8 chamadas simultâneas → exatamente 10 aceitas, 6 recusadas e 10 consultas gravadas. |
| S2 | 95 consultas antigas + 2 × 5 simultâneas → 5 aceitas, 5 `DAILY_LIMIT`, 100 gravadas. |
| S3 | 22 identidades já reveladas + 2 consultas simultâneas → exatamente 25 na janela. |
| S4 | 2 ocultações simultâneas → 2 ocultadas, 5 + 2 identidades, consultas inalteradas. |

**Pré-requisito:** esquema canônico restaurado no laboratório com a 5422 candidata (ambiente local PG17 do proprietário). Concorrência **não homologada** até a execução.

### 12.4 MED-03 — transições de estado (provas acrescentadas)

| Prova | Transição | Resultado esperado |
|---|---|---|
| T.1 | Autorização retirada depois de revelar | Consulta `NO_AUTHORIZATION`. Ocultar e reexibir um ref conhecido funcionam, sem reposição e sem revelar ninguém; nada é consumido. |
| T.2 | Pausa depois de revelar | `PAUSED`. Ocultar vale, sem reposição. |
| T.3 | Saída depois de revelar | `LEFT`. Ocultar e listar só tocam os próprios registros, sem reposição. |
| T.4 | Exemplar que deixa de estar disponível depois de revelado | Não volta na reposição nem na consulta seguinte. |
| T.5 | Dono que deixa de ser elegível (pausa) depois de revelado | Sai da consulta. Ocultá-lo pelo ref antigo não o traz de volta. |

Nenhum comportamento de produto novo. A lista de ocultados mostra só o apelido guardado no momento de ocultar, sem estado atual de terceiros.

### 12.5 LOW-01 — gates com dados vivos (reforçado, sem enfraquecer)

- **Mantidas** as quatro chaves `*_md5`: funções, dados da Rede, troca/desejos e exemplares.
- **Nova chave estrutural** `estrutura_existente_md5`: colunas, padrões, restrições, gatilhos, índices (exceto o novo) e políticas das 14 tabelas existentes que a 5422 lê ou indexa.
  - Ela não muda com a atividade de usuários.
  - Se divergir, é STOP de **integridade**.
- **Protocolo:**
  1. Implantar num período de baixa atividade.
  2. Se o POST parar só por uma chave de **dados**, rodar `CI04A_DIVERGENCE_DIAG_MANIFEST.txt` (somente leitura). Ele mostra a atividade recente por tabela e confere que as tabelas novas seguem vazias e que a descoberta segue fechada.
  3. O diagnóstico **não** aprova. A decisão continua com o proprietário: atividade legítima explicada → registrar e seguir com novo POST; qualquer outra causa → investigar.
  4. Divergência estrutural ou de funções nunca é tratada como atividade normal.
- **Base estática:** a 5422 não tem nenhuma instrução que grave em tabela existente (verificação estática).

### 12.6 Arquivos alterados e criados nesta rodada (sha256 integral)

| Arquivo | Situação | sha256 |
|---|---|---|
| `5422_create_wishlist_opportunity_foundation.sql` | alterado (v1.1) | `fce2800fc478d7ffeb219dbf76efe43a90e2e16c2694f87f480e21417cb50c5e` |
| `5909_validate_ci04a_opportunities_HARNESS.sql` | alterado (v1.1, 44 verificações) | `f755b0a6ed9802058888a4993b1e0c7700a472bfea9f1f9430d39fe290c1e795` |
| `build_ci04a.py` | alterado | `c9c9a47a8e2500740712d0ffb6f311d6cc551a90710d0bf3779ac18751c724bb` |
| `static_check_ci04a.py` | alterado | `1d94829d7a5f152d3ed2ad1ac057b81c4f1e87d9520ad95bc7ec98ed735950d6` |
| `CI04A_PRE_readonly.sql` | regerado | `f269673d2d7ed261caab739bcdf49365e11c77d5569f566ecc78a0ba7210fe0a` |
| `CI04A_POST_readonly.sql` | regerado | `72ec8ab1e18c153d9d7975a6a62750521a63ae8e39f0ed3fa68945496a459f79` |
| `ROLLBACK_5422.sql` | regerado | `913702354aa3780e347d263f0a2c8fa393f27ca125ac54b3a5df70106808602c` |
| `5909_RUN_ci04a_harness_rollback_MGMTAPI.sql` | regerado | `b64a96fa2479464c9e00fd864389e24b12598b1be02616bdb0aaf1510c3a2215` |
| `CI04A_MANIFEST.txt` | regerado | `8e5bde6b56c0f1efea1e591a20d49ef38d0041ef00117a41689aede29d77e034` |
| `CI04A_HARNESS_MANIFEST.txt` | regerado | `38dd02529900822eaf5925921163cea19f79f5d3a4757284edf3a086cb265b9f` |
| `CI04A_HARNESS_AFTER_MANIFEST.txt` | regerado | `1ef5b3f8443a6464d5e7968f556c49b6a62b5d29eeb302e161e843527e288da7` |
| `CI04A_ROLLBACK_MANIFEST.txt` | regerado | `e830e6b4f6daca1cfccd82c462f9897ebcf8c3e7aadda034b5d17f8f7234c66f` |
| `CI04A_DIVERGENCE_DIAG_readonly.sql` | novo | `10e883d1e5543e1287f6e03d693fe91e182cdde4dde044b8b30014bbb6a1d551` |
| `CI04A_DIVERGENCE_DIAG_MANIFEST.txt` | novo | `b1887d97869e9ca06dd9fcf587c78df67de7744f7343ae1511ab765a188cb2bf` |
| `concurrency/C1_lab_fixture.sql` | novo | `69ed9857ad422fd8aafd4c44ed98a08c30c5fa88df4feff606e33507a9bcc289` |
| `concurrency/C9_lab_cleanup.sql` | novo | `9d31fafff6756d0b39971086f4d9452e72be0d264789261be622a2928e9cb987` |
| `concurrency/run_concurrency_lab.sh` | novo | `9b2be82857876494af3a9699cabe4e129a923d193cb1fa5c2d261c90ef6a0e48` |
| `WISHLIST_MATCHING_proposta_revisao_2026-12.md` | inalterado | `f14ebd6bfe1d6936ddafacc62e9a90954e694bf89a016f6eb48d3f99c47a3dc1` |
| `README.md` | alterado (§12 e linha de estado) | ver a entrega |

**Diff:** a comparação com a versão congelada (ZIP) mostra exatamente o que mudou nos quatro arquivos-fonte (5422, 5909, build, static check). Os demais são regerados ou novos.

### 12.7 Matriz requisito → código → prova (atualizações da v1.1)

| Requisito | Código | Prova |
|---|---|---|
| D-03/D-19 alcance do par (HIGH-01) | `network_pair_in_reach` + `neighborhood_capable` | `matrix_checks` (estática, PASS), A.1, G.4, A.2 |
| D-21 rótulos (MED-01) | escala canônica no banco; mapa C-229 na interface | documental |
| D-27 concorrência (MED-02) | trava consultiva por interessado | L.8 (sessão única); `concurrency/` S0–S4 (pendente) |
| Transições (MED-03) | revalidação por chamada; ocultar sem reposição quando não apto | T.1–T.5 |
| Gates (LOW-01) | `estrutura_existente_md5` + diagnóstico | estática (gates válidos para o executor) |

### 12.8 Verificações desta rodada

| Categoria | Situação |
|---|---|
| Estáticas executadas | `python static_check_ci04a.py` → **PASS**, 44 verificações do harness e **32/32 mutações detectadas**. Inclui a matriz de 500 casos contra o oráculo (0 divergências). PRE, POST e DIAG passam na regra de somente leitura do executor. `bash -n` do roteiro de concorrência sem erro de sintaxe. |
| Dinâmicas pendentes | Harness 5909 v1.1 (esperado C4MOK 44/44), sem PostgreSQL neste ambiente. Concorrência S0–S4 no laboratório. Desempenho (5910 a preparar). |
| Revisão interna | Não usada como substituta da auditoria independente; nenhuma nesta rodada. |

## 13. Fechamento das decisões — `CI-04a-A01-DECISION-CLOSEOUT-01`

### 13.1 Decisões aprovadas pelo proprietário (registradas no contrato CI-01 v0.56, §21.13)

| Decisão | Conteúdo | Efeito no pacote |
|---|---|---|
| **D-31** (HIGH-01) | Quando o menor alcance autorizado do par é NEIGHBORHOOD, o par só é elegível se: os dois têm CEP confirmado; os dois têm autorização vigente de bairro; e os dois estão no mesmo bairro. Caso contrário, não é elegível. Sem ampliação automática para o município e sem uso de bairro sem autorização. | Nenhum. A 5422 v1.1 já implementa a regra (§13.2). |
| **D-32** (MED-01) | O filtro de condição cobre os seis códigos canônicos M/NM/LP/MP/HP/DMG, com Mint incluído. A interface mostra os rótulos homologados (C-229) e filtra só por código canônico, sem segunda taxonomia. | Nenhum no SQL: o núcleo já aceita os seis códigos e o padrão sem filtro é a escala inteira. |
| D-27 (valor) | 10 consultas por conta em 60 s móveis, além de 100/24 h e 25 identidades por variante/24 h. | Já implementado desde a v1.0. |

### 13.2 Aderência da 5422 v1.1 à D-31 (conferida sem alterar o SQL)

- `network_eligible_participants` calcula `neighborhood_capable` = CEP CONFIRMED **e** consentimento SHOW_NEIGHBORHOOD na versão PUBLISHED. Não depende do alcance escolhido pelo outro lado.
- `network_pair_in_reach` usa `least(rank_a, rank_b)`. No rank 0 (bairro) exige `p_capable_a and p_capable_b and mesmo município and mesmo bairro`; qualquer outra combinação no rank 0 retorna falso. Não existe fallback para o município.
- Cobertura:
  - **matriz estática** (`matrix_checks` no static check): 25 combinações de alcance × 5 relações geográficas × 4 combinações de capacidade = 500 casos contra o oráculo de interseção, com 0 divergências e 193 dentro do alcance;
  - **A.1** (harness): a mesma matriz contra a função SQL real;
  - **A.2**: a direção inversa;
  - **G.4**: interessado com alcance de bairro × dono STATE, sem e com capacidade, no mesmo bairro e em bairro diferente.
- Os casos A.1, A.2 e G.4 só têm prova **dinâmica** depois do laboratório (§13.4). Nesta rodada a prova é estática.

### 13.3 Nomenclatura da D-32 confrontada com a C-229

Fonte homologada: `web/lib/colecoes/card-condition.ts` (C-229).

| Código canônico | Rótulo do produto |
|---|---|
| M | M · Mint |
| NM | NM · Near Mint |
| LP | SP · Slightly Played |
| MP | MP · Moderately Played |
| HP | HP · Heavily Played |
| DMG | DM · Damaged |

O formato do produto é "sigla · nome", e a sigla exibida para LP é SP. A interface da CI-04 deve reutilizar esse mapa, sem criar outro.

### 13.4 Roteiro de laboratório PostgreSQL 17 (preparado, não executado)

- `lab/LAB_RUNBOOK_PG17_CI04A.md` — etapas L0–L8:
  - pré-condições e conferência de hashes;
  - exportação somente leitura do esquema e dos dados de referência, com autorização própria;
  - carga no banco isolado `mmkyu_lab_ci04a`;
  - PRE → 5422 → POST, harness 5909 em comando único, ausência de resíduo, concorrência S0–S4 com conexões paralelas e rollback;
  - descarte do laboratório;
  - critérios de STOP e coleta de evidências.
- `lab/lab_gate_check.py` — aplica aos JSON dos gates as mesmas regras do executor: booleanos verdadeiros, `executor = postgres` e `*_md5` iguais entre gates consecutivos. Não conecta a banco nenhum.
- `concurrency/run_concurrency_lab.sh` — troca de `bc` por `awk` na medição do S0, para não depender de `bc` no container. A lógica não mudou.

### 13.5 Hashes vigentes (sha256)

| Arquivo | Situação nesta rodada | sha256 |
|---|---|---|
| `5422_create_wishlist_opportunity_foundation.sql` | inalterado | `fce2800fc478d7ffeb219dbf76efe43a90e2e16c2694f87f480e21417cb50c5e` |
| `5909_validate_ci04a_opportunities_HARNESS.sql` | inalterado | `f755b0a6ed9802058888a4993b1e0c7700a472bfea9f1f9430d39fe290c1e795` |
| `5909_RUN_ci04a_harness_rollback_MGMTAPI.sql` | inalterado | `b64a96fa2479464c9e00fd864389e24b12598b1be02616bdb0aaf1510c3a2215` |
| `CI04A_PRE_readonly.sql` | inalterado | `f269673d2d7ed261caab739bcdf49365e11c77d5569f566ecc78a0ba7210fe0a` |
| `CI04A_POST_readonly.sql` | inalterado | `72ec8ab1e18c153d9d7975a6a62750521a63ae8e39f0ed3fa68945496a459f79` |
| `ROLLBACK_5422.sql` | inalterado | `913702354aa3780e347d263f0a2c8fa393f27ca125ac54b3a5df70106808602c` |
| `CI04A_DIVERGENCE_DIAG_readonly.sql` | inalterado | `10e883d1e5543e1287f6e03d693fe91e182cdde4dde044b8b30014bbb6a1d551` |
| `CI04A_MANIFEST.txt` | inalterado | `8e5bde6b56c0f1efea1e591a20d49ef38d0041ef00117a41689aede29d77e034` |
| `CI04A_HARNESS_MANIFEST.txt` | inalterado | `38dd02529900822eaf5925921163cea19f79f5d3a4757284edf3a086cb265b9f` |
| `CI04A_HARNESS_AFTER_MANIFEST.txt` | inalterado | `1ef5b3f8443a6464d5e7968f556c49b6a62b5d29eeb302e161e843527e288da7` |
| `CI04A_ROLLBACK_MANIFEST.txt` | inalterado | `e830e6b4f6daca1cfccd82c462f9897ebcf8c3e7aadda034b5d17f8f7234c66f` |
| `CI04A_DIVERGENCE_DIAG_MANIFEST.txt` | inalterado | `b1887d97869e9ca06dd9fcf587c78df67de7744f7343ae1511ab765a188cb2bf` |
| `build_ci04a.py` | inalterado | `c9c9a47a8e2500740712d0ffb6f311d6cc551a90710d0bf3779ac18751c724bb` |
| `static_check_ci04a.py` | inalterado | `1d94829d7a5f152d3ed2ad1ac057b81c4f1e87d9520ad95bc7ec98ed735950d6` |
| `WISHLIST_MATCHING_proposta_revisao_2026-12.md` | inalterado | `f14ebd6bfe1d6936ddafacc62e9a90954e694bf89a016f6eb48d3f99c47a3dc1` |
| `concurrency/C1_lab_fixture.sql` | inalterado | `69ed9857ad422fd8aafd4c44ed98a08c30c5fa88df4feff606e33507a9bcc289` |
| `concurrency/C9_lab_cleanup.sql` | inalterado | `9d31fafff6756d0b39971086f4d9452e72be0d264789261be622a2928e9cb987` |
| `concurrency/run_concurrency_lab.sh` | alterado (bc → awk) | `c3320fd7ab781902699f255ce835f5ecd85fd369e6e82c75a7ee953a452c854e` |
| `lab/LAB_RUNBOOK_PG17_CI04A.md` | novo | `67e706253ba15cdf4d424e1fae650ce97e4ddb67700b09091da5d10f444ef07e` |
| `lab/lab_gate_check.py` | novo | `78c2ac04b9793ba14a4671c6d9e7ed80eaf1a1a7a6e38c3fe11a9c81e1544c64` |
| `README.md` | alterado (linha de estado e §13) | ver o inventário do pacote congelado |

### 13.6 Verificações desta rodada

| Categoria | Situação |
|---|---|
| Validado automaticamente (estático) | `static_check_ci04a.py` → **PASS**: 44 verificações, 32/32 mutações detectadas e matriz de 500 casos com 0 divergências. `bash -n run_concurrency_lab.sh` OK. `py_compile lab_gate_check.py` OK, e o script reconhece PASS e STOP em entradas sintéticas. |
| Regeneração | Nenhuma: o SQL e os geradores não mudaram, então os manifestos continuam válidos. |
| Pendente (dinâmico) | Laboratório PG17 L0–L8 (harness C4MOK 44/44, S0–S4, rollback). Não executado: sem PostgreSQL neste ambiente e sem autorização da etapa L1. |
| Pendente (decisão) | Publicação de `WISHLIST_MATCHING` (antes da homologação com usuários reais, não do laboratório) e abertura da descoberta. As duas continuam em HOLD. |

## 14. Endurecimento operacional do laboratório — `CI-04a-LAB-HARDENING-01`

A auditoria independente do pacote `CI-04a-A01-v1.1-INDEPENDENT-AUDIT.zip` (sha256 `66a5b3a43b5478c644f009561a988819610a70a8d601442dcdfb9c457a585868`) não encontrou defeito funcional novo na 5422 v1.1. Ela apontou duas fragilidades operacionais, corrigidas nesta rodada.

Ficaram **inalterados**:
- a 5422, o harness 5909, a moldura RUN, os gates PRE/POST/DIAG, o rollback e os manifestos do executor;
- C1/C9;
- as decisões D-27/D-31/D-32 e C1–C4;
- o contrato v0.56.

### 14.1 OPS-01 — pacote autossuficiente

- **Defeito:** `build_ci04a.py` carregava a moldura do 5905 de `../2026-12-07-ci-02a-trade-availability/build_5905_run.py`. Extraído do ZIP, esse caminho não existe e o `static_check_ci04a.py` falhava com `FileNotFoundError` (reproduzido com a versão anterior).
- **Correção:**
  - a moldura passa a vir de `vendor/build_5905_run.py`, cópia byte a byte do original;
  - o sha256 fixado (`f547f7bd…d5b8`) é conferido **antes** de o arquivo ser carregado;
  - o original do repositório, quando presente, também precisa ter o mesmo sha256 (detecta deriva).
- **Efeito no pacote:** o build regenerado produz RUN, PRE, POST, ROLLBACK e manifestos idênticos, sem alteração de hash.
- **Execução:** `python -I -B static_check_ci04a.py`, de qualquer pasta. Usa só a biblioteca padrão (Python ≥ 3.8), sem caminho absoluto nem arquivo fora do pacote.
- **Inventário:** novo `PACKAGE_SHA256SUMS.txt` (formato `sha256sum -c`) cobre todos os arquivos do pacote. O static check confere o inventário e recusa arquivo ausente, divergente ou fora da lista.

### 14.2 OPS-02 — confiabilidade da prova de concorrência

`concurrency/run_concurrency_lab.sh` foi reescrito.

| Requisito | Como |
|---|---|
| Código de saída por sessão | Cada sessão grava `.sql`, `.out`, `.err` e `.meta` (rc, classe, início e fim em ns). `join` faz `wait` de **cada** PID e exige a classe OK. |
| STOP quando uma sessão obrigatória falha | Qualquer classe fora de OK encerra com o código 3 (2 se for a guarda de isolamento). |
| Falhas distinguidas | CONNECTION (psql 2) · SQL_ERROR (3) · ISOLATION (guarda) · TIMEOUT (124/137, com `timeout -k`) · PSQL_FATAL (1) · UNKNOWN; divergência de resultado é o código 1. |
| Cenários efetivamente executados | Livro `ledger.tsv` com BEGIN/END e contagem exata de verificações por cenário (6/6/6/4/7 = 29). O static check confere no código que cada cenário tem esse número de verificações. |
| Incompleto ou ambíguo | O número de respostas por sessão é exigido e qualquer status fora do conjunto admitido é divergência. Fixture incompleto, `.meta` ausente ou total ≠ 29 são STOP. |
| Evidências preservadas | Pasta nova obrigatória (`LAB_EVIDENCE_DIR`), nunca sobrescrita, com `checks.tsv`, `run.log`, `verdict.tsv` e `SHA256SUMS`. |
| Nenhum PASS com processo ativo | Confere `kill -0` depois de cada `wait`, `jobs -pr` vazio e zero sessões `ci04a-lab-*` em `pg_stat_activity`. Um sinal encerra a árvore de processos, tenta a limpeza e termina em STOP. |
| Isolamento | O banco `mmkyu_lab_ci04a` é fixo em toda conexão e `LAB_DSN` é recusado. Host só loopback ou socket local. Variáveis libpq de desvio são removidas e `PGPASSWORD` é recusada. Todo arquivo enviado começa com a guarda `LAB_GUARD`; C1/C9 mantêm a própria; `auth.users` precisa estar vazio antes do fixture. A limpeza (C9) só roda dentro dessa mesma conexão fixa. |
| Serialização demonstrada, não presumida | S0 observa no servidor A com a trava consultiva concedida e B **bloqueada** nela (`pg_locks` não concedida, `wait_event = advisory`). Depois exige B terminando após A, B levando ≥ 2 s e 2 consultas gravadas. |

**Validação sem PostgreSQL:** `concurrency/test_runner_simulated.sh` usa um psql falso que responde pelo nome de cada sessão. Os 22 casos passaram: caminho feliz; falha de conexão, SQL, timeout e psql fatal; guarda de isolamento; banco errado; host remoto; DSN livre; senha no ambiente; PG ≠ 17; `auth.users` não vazio; resposta incompleta; status ambíguo; B sem bloqueio; A sem trava; B rápida demais; sessão ativa no servidor; fixture incompleto; limpeza falha; interrupção por sinal (sem processo restante).

**Isso valida só a lógica do roteiro; não é prova dinâmica.**

### 14.3 Laboratório sintético

- **`lab/L2_synthetic_reference.sql`** — referência mínima, 100% sintética:
  - catálogo POKEMON/pt-BR/en/STANDARD com uma carta;
  - escala M…DMG;
  - geografia fictícia "Lab …" que satisfaz o F.1;
  - documentos `LAB1`.
  - Tem guarda do banco, recusa `auth.users` não vazio e recusa uma segunda carga. Nenhuma linha vem do LIVE.
- **`lab/L2_reference_check.sql`** — gate somente leitura (regras do executor). Confere:
  - banco, PG17, `auth.users` vazio, colunas e gatilhos de cadastro;
  - papéis do Supabase e dependências da 5422;
  - 5422 ausente, escala, catálogo, geografia do F.1 e documentos;
  - descoberta fechada, ausência de dado de colecionador e de fixture residual.
- **`lab/lab_gate_check.py`:**
  - recusa saída vazia, com várias linhas ou ilegível;
  - recusa comparação de md5 sem chave em comum;
  - modo `--harness` exige uma única linha `ERROR:` (sentinela C4MOK) e confere 44/44, `failed_count = 0`, `trap_intact` e ≤ 60 s;
  - `--selftest` cobre 14 casos.
- **Metadado do LIVE:** continua em HOLD. O roteiro §3 justifica por que o esquema é indispensável, mostra que não há alternativa sintética equivalente e limita a exportação a M1–M4: DDL de `public`, gatilhos de `auth.users`, extensões e versão. Zero linhas, conferido por `grep`.

### 14.4 Roteiro consolidado

`lab/LAB_RUNBOOK_PG17_CI04A.md` v2 cobre:
- inventário de dependências D1–D8 e matriz de compatibilidade dos dados sintéticos;
- operações com permissão elevada;
- etapas L0 (container novo `ci04a-lab` só em loopback, `sha256sum -c`, static check, PG 17.x), L1 (HOLD), L2 (carga e gate), L3 (PRE → 5422 → POST), L4 (harness com `--harness`), L5 (resíduo), L6 (concorrência), L7 (rollback) e L8 (descarte sempre, com hash das evidências);
- 11 critérios de STOP.

### 14.5 Hashes (sha256)

| Arquivo | Mudança | sha256 |
|---|---|---|
| `build_ci04a.py` | alterado (OPS-01: moldura de vendor/ com sha256 fixado; saídas idênticas) | `85cda747d6811f3a2ca1b60b5ade4b96d4c5b0114ac9b073506491f85ecd92b7` |
| `static_check_ci04a.py` | alterado (OPS-01, lab_checks, inventário; 43 mutações) | `98e57d936a346a0b41c5ea3b4cb21ae230edf609a064eaab72147d8361511969` |
| `vendor/build_5905_run.py` | novo (cópia byte a byte do original no HEAD 08b5f95) | `f547f7bd510d3fa90d8cca69210dd2df60d8bb8af9327073b17c1afebd54d5b8` |
| `concurrency/run_concurrency_lab.sh` | reescrito (OPS-02) | `59782e1ab899f2372e621c90529ef2880ad2997968026fd1ccdd13456669e8cf` |
| `concurrency/test_runner_simulated.sh` | novo (22 casos sem PostgreSQL) | `8ad7a962d779f87f99f6ec1e0eb00941b6dc12a9fe54f3ded13ef5296930f1e3` |
| `lab/LAB_RUNBOOK_PG17_CI04A.md` | v2 | `1698dfb58d18e8445731332a94062810f40d4c82560fe3b9db2c830878c52fa2` |
| `lab/lab_gate_check.py` | alterado (validação de leitura, md5 sem chave comum, --harness, --selftest) | `d997b0457d8abe8a2c00608d46b63d1b884fd166fab9bf3a507c5ca0213624f0` |
| `lab/L2_synthetic_reference.sql` | novo | `03967d129320d3544d6e59f1a7994aee559defe4b7e71c138a7aaeff218cdcc4` |
| `lab/L2_reference_check.sql` | novo (gate somente leitura) | `81c6053bfbfcb7343e67bd7e8438c789e579d147bc1edaea9629e73c86e23d68` |
| `PACKAGE_SHA256SUMS.txt` | novo (inventário de todos os arquivos, inclusive este README) | ver o `FREEZE_RECORD.md` do pacote congelado |
| `README.md` | linha de estado e §14 | ver `PACKAGE_SHA256SUMS.txt` |

Inalterados nesta rodada:

| Arquivo | sha256 |
|---|---|
| `5422_create_wishlist_opportunity_foundation.sql` | `fce2800fc478d7ffeb219dbf76efe43a90e2e16c2694f87f480e21417cb50c5e` |
| `5909_validate_ci04a_opportunities_HARNESS.sql` | `f755b0a6ed9802058888a4993b1e0c7700a472bfea9f1f9430d39fe290c1e795` |
| `5909_RUN_ci04a_harness_rollback_MGMTAPI.sql` | `b64a96fa2479464c9e00fd864389e24b12598b1be02616bdb0aaf1510c3a2215` |
| `CI04A_PRE_readonly.sql` | `f269673d2d7ed261caab739bcdf49365e11c77d5569f566ecc78a0ba7210fe0a` |
| `CI04A_POST_readonly.sql` | `72ec8ab1e18c153d9d7975a6a62750521a63ae8e39f0ed3fa68945496a459f79` |
| `ROLLBACK_5422.sql` | `913702354aa3780e347d263f0a2c8fa393f27ca125ac54b3a5df70106808602c` |
| `CI04A_DIVERGENCE_DIAG_readonly.sql` | `10e883d1e5543e1287f6e03d693fe91e182cdde4dde044b8b30014bbb6a1d551` |
| `CI04A_MANIFEST.txt` | `8e5bde6b56c0f1efea1e591a20d49ef38d0041ef00117a41689aede29d77e034` |
| `CI04A_HARNESS_MANIFEST.txt` | `38dd02529900822eaf5925921163cea19f79f5d3a4757284edf3a086cb265b9f` |
| `CI04A_HARNESS_AFTER_MANIFEST.txt` | `1ef5b3f8443a6464d5e7968f556c49b6a62b5d29eeb302e161e843527e288da7` |
| `CI04A_ROLLBACK_MANIFEST.txt` | `e830e6b4f6daca1cfccd82c462f9897ebcf8c3e7aadda034b5d17f8f7234c66f` |
| `CI04A_DIVERGENCE_DIAG_MANIFEST.txt` | `b1887d97869e9ca06dd9fcf587c78df67de7744f7343ae1511ab765a188cb2bf` |
| `WISHLIST_MATCHING_proposta_revisao_2026-12.md` | `f14ebd6bfe1d6936ddafacc62e9a90954e694bf89a016f6eb48d3f99c47a3dc1` |
| `concurrency/C1_lab_fixture.sql` | `69ed9857ad422fd8aafd4c44ed98a08c30c5fa88df4feff606e33507a9bcc289` |
| `concurrency/C9_lab_cleanup.sql` | `9d31fafff6756d0b39971086f4d9452e72be0d264789261be622a2928e9cb987` |

### 14.6 Verificações desta rodada

| Categoria | Situação |
|---|---|
| Validado automaticamente (estático e local) | `static_check_ci04a.py` **PASS**: 44 verificações do harness, **43/43 mutações** (32 anteriores + 2 moldura + 7 laboratório/concorrência + 2 inventário), matriz de 500 casos e inventário do pacote. `bash -n` e `py_compile` OK. `lab_gate_check.py --selftest` PASS (14). `test_runner_simulated.sh` PASS (22/22, com falhas injetadas provocando STOP). Static check PASS numa extração limpa do ZIP, num diretório independente. |
| Pendente (PostgreSQL) | L2 (carga do esquema e da referência sintética), PRE/POST, aplicação da 5422, harness C4MOK 44/44, resíduo, S0–S4 reais e rollback. Nada disso foi executado. |
| Pendente (autorização) | L1 (metadado do LIVE, HOLD), a execução do laboratório, a publicação do `WISHLIST_MATCHING` e a abertura da descoberta. |

## 15. Controles LAB-01 a LAB-03 — `CI-04a-LAB-READINESS-02`

A auditoria independente de `CI-04a-LAB-HARDENING-01-INDEPENDENT-AUDIT.zip` (sha256 `b3c50200c282bafe698542426ed6aeb8924e48d06d5d879d6b3e325fb35d2b53`) encerrou OPS-01 e OPS-02. A ressalva é que a concorrência real ainda não foi testada em PostgreSQL. Esta rodada fecha os três controles pedidos com ajustes restritos ao diretório `lab/` e ao static check.

Ficaram **inalterados**:
- 5422, 5909 (harness e RUN), PRE, POST, DIAG, ROLLBACK e manifestos do executor;
- C1/C9 e `run_concurrency_lab.sh`;
- a referência sintética e o gate L2.

### 15.1 LAB-01 — proteção do metadado exportado

- **`lab/l1_metadata_scan.py`**, somente leitura, roda antes de qualquer uso do metadado.
  - **BLOQUEIO** (sem aceite possível): dado tabular, meta-comando, papel, senha, conexão externa, configuração global, visão com dados, objeto fora de `public`, JWT, chaves conhecidas, chave privada, URL com credencial, `Bearer`, M2, M3 ou M4 fora da forma, arquivo inesperado e pasta dentro de repositório git.
  - **REVISÃO** (Fabrício aceita item a item por id, com justificativa, num arquivo fora da pasta): URL, e-mail, UUID literal, IP, literal opaco longo, parâmetro sensível, `vault`/`pgsodium`, `cron`, `net.http`.
  - **ESTRUTURA**: arquivo ausente ou gatilho de cadastro faltando.
  - O relatório traz o sha256 de M1–M4 e só valores mascarados.
  - Autoteste com 24 casos; nenhum valor sensível vaza para o relatório.
- **Armazenamento e descarte** (roteiro §4): o metadado fica fora do repositório e nunca é copiado para as evidências. O L8 o apaga sempre e confere a remoção. Uma nova execução exige nova autorização de L1.

### 15.2 LAB-02 — completude dos gates

- O verificador exige o tipo de gate (`pre:`, `post:`, `l2:`) e **exatamente** as chaves do seu esquema.
  - Chave ausente ou inesperada é STOP.
  - Tipos: `executor = "postgres"`, critérios booleanos verdadeiros (texto não vale) e `*_md5` com 32 hexadecimais.
- **Comparação entre gates:** o conjunto de chaves `*_md5` precisa ser o mesmo e os valores iguais. A regra anterior ("alguma chave em comum") ficou mais rígida.
- **Harness:** exige todas as 12 chaves da sentinela e os tipos de cada uma, incluindo `server_version_num` 17xxxx e `failed = []`.
- O static check confere que os esquemas do verificador são exatamente as chaves de primeiro nível de PRE, POST e L2 e as chaves da sentinela do RUN.
- **Testes negativos:** o `--selftest` cobre 78 casos, com a ausência de **cada** chave obrigatória de cada gate e da sentinela, tipos errados, chave inesperada, md5 malformado ou divergente, conjunto de md5 diferente, saída vazia e tipo de gate trocado.

### 15.3 LAB-03 — encerramento obrigatório em falhas

- **`lab/run_lab.sh`** conduz L0–L8 em 31 passos com código de saída esperado.
  - Os gates dependem do veredito do verificador.
  - Qualquer divergência, timeout ou sinal é STOP imediato e nenhum passo seguinte roda.
- **L8 sempre:**
  - remove o banco só se foi criado pela execução; um `mmkyu_lab_ci04a` já existente é RECUSADO e preservado;
  - confere a remoção, apaga e confere o metadado e grava `SHA256SUMS`.
- **Bancos:** só `mmkyu_lab_ci04a` e a base administrativa `postgres` (versão, existência, create e drop do nome fixo).
- O static check confere a sequência e os códigos dos passos, os bancos permitidos, `CREATED=1` antes do create, a limpeza condicionada e a ausência de comando fora de `step`.
- **`lab/test_run_lab_simulated.sh`** (psql falso; não é PostgreSQL) cobre 22 casos:
  - caminho feliz;
  - inventário divergente, servidor não 17, metadado com dado ou revisão pendente, banco pré-existente (não removido);
  - erro de carga, gate L2 sem chave ou vazio, erro na 5422, md5 divergente, gate PRE falso;
  - harness reprovado ou sem sentinela, concorrência com falha ou recusa, erro no rollback;
  - drop falho, host remoto, timeout, senha no ambiente e interrupção por sinal.
  - Em todos: código esperado, último passo igual ao que falhou, banco removido (exceto o pré-existente), metadado apagado e não copiado, evidências íntegras e conexões só aos bancos permitidos.

### 15.4 Hashes (sha256)

| Arquivo | Mudança | sha256 |
|---|---|---|
| `lab/l1_metadata_scan.py` | novo (LAB-01) | `51e36111f43944f8e7ae8ec308701657d5b97aced8489fc81a76e40f2c288f23` |
| `lab/lab_gate_check.py` | reescrito (LAB-02) | `1ffe597f179510418025339fee0fa6a95096059b35e8104ffd97c6a103bacbcf` |
| `lab/run_lab.sh` | novo (LAB-03) | `7ae61b141f394996fb7c42c466e617e2ce176e5d06d616b93a3fef968ca25a3f` |
| `lab/test_run_lab_simulated.sh` | novo (LAB-03, 22 casos) | `08e4d46260bad34cd27070d9120df103eaba07db7733fe5a80f9e8aa0cb3a90e` |
| `lab/LAB_RUNBOOK_PG17_CI04A.md` | v3 | `a15c0035030eb910237bc541ea301233994bab787e9641b2cda3ee7e099ca379` |
| `static_check_ci04a.py` | alterado (LAB-02/LAB-03/LAB-01: 9 mutações novas) | `968a35154f4c46849b5f5c678c5d33e8d5f3a7cc562e163449702467d18efbed` |
| `PACKAGE_SHA256SUMS.txt` | regenerado | ver o `FREEZE_RECORD.md` do pacote congelado |
| `README.md` | linha de estado e §15 | ver `PACKAGE_SHA256SUMS.txt` |

Os demais arquivos são byte a byte iguais ao pacote auditado (`b3c50200…2b53`).

### 15.5 Verificações desta rodada

| Categoria | Situação |
|---|---|
| Validado automaticamente (estático e local) | `static_check_ci04a.py` **PASS**: 44 verificações do harness, **52/52 mutações** e inventário. `lab_gate_check.py --selftest` 78/78. `l1_metadata_scan.py --selftest` 24/24. `test_run_lab_simulated.sh` 22/22. `test_runner_simulated.sh` 22/22. `bash -n` e análise sintática Python OK. Tudo foi repetido numa extração limpa. |
| Pendente (PostgreSQL) | Toda a sequência L2–L7 real, a varredura de um metadado real e a concorrência real. Nada foi executado. |
| Pendente (autorização) | L1 (exportação do metadado), execução do laboratório, LIVE, publicação, descoberta, commit e push. |

## 16. Propriedade do banco e identidade da instância — `CI-04a-LAB-SAFETY-CLOSEOUT-01`

A auditoria independente de `CI-04a-LAB-READINESS-02-INDEPENDENT-AUDIT.zip` (sha256 `b7b8759ccbb45707073963489649924cdbacdb7918360ad2275e8c99c710c5a9`) confirmou o PASS estático e o LAB-02. Ela apontou duas fragilidades no condutor, corrigidas aqui.

Ficaram byte a byte iguais ao pacote auditado:
- 5422 e 5909 (harness e RUN);
- PRE, POST, DIAG, ROLLBACK e manifestos;
- C1/C9 e referência sintética;
- `lab/l1_metadata_scan.py` (LAB-01) e `lab/lab_gate_check.py` (LAB-02).

O `run_concurrency_lab.sh` também foi alterado, porque o LAB-05 exige que **todas** as conexões de teste confiram a instância. A lógica dos cenários S0–S4 não mudou.

### 16.1 LAB-04 — propriedade do banco

- **Defeito:** `CREATED=1` era atribuído antes de confirmar o `CREATE DATABASE`. Uma falha de criação, inclusive por homônimo criado em concorrência, levaria o L8 a remover um banco de terceiros.
- **Marcador:** cada execução gera um marcador aleatório `ci04a-lab-run:<32 hex>`.
- **Prova de propriedade:** `L2_createdb` envia na **mesma sessão**, com `ON_ERROR_STOP`:
  1. a guarda de instância;
  2. `CREATE DATABASE`;
  3. `COMMENT ON DATABASE` com o marcador;
  4. a leitura de OID + marcador.

  `CREATED=1` só é atribuído depois que essa leitura devolve o marcador desta execução. O OID fica em `L2_propriedade.txt`.
- **L8:** remove `mmkyu_lab_ci04a` **somente** se, na instância reconfirmada, o comentário for o marcador desta execução e o OID for o registrado.
  - Banco pré-existente, criado em concorrência, sem marcador (falha entre o CREATE e o COMMENT) ou trocado durante o ensaio é **PRESERVADO**. Se houve tentativa de criação, a execução termina em STOP, pedindo inspeção manual.
  - O descarte do banco legitimamente criado continua obrigatório e conferido.
- **Risco residual (documentado):** `CREATE`, `COMMENT` e `DROP` são por nome. Um terceiro que removesse o banco desta execução e recriasse um homônimo **copiando o marcador aleatório** entre a conferência e o `DROP` não seria detectável sem bloqueio exclusivo. O marcador de 128 bits não aparece em nenhuma saída fora das evidências locais.

### 16.2 LAB-05 — identidade da instância

- Um endereço local não basta como prova.
- **Identificação inicial:** `L0_instancia` lê `system_identifier` + início do postmaster pela porta TCP e compara com os valores lidos **dentro** do container por `docker exec` (roteiro §5.2).
  - Instância desconhecida: RECUSADO (2), nada tocado.
  - Falha ou saída ambígua: STOP (3).
- **Guarda em toda sessão:** depois disso, cada sessão administrativa (`ADMINQ`), de teste (`PQ`, `GQ`, harness) e cada sessão paralela da concorrência começa por um `DO` que repete a conferência **na própria sessão**. As sessões de teste também conferem `current_database()` e o marcador do banco.
- **Harness:** a guarda é um `-c` próprio, antes do `-c` do RUN, de modo que o RUN continua sendo uma única transação implícita. Se a guarda recusar, a sentinela não aparece e o `L4_gate` para.
- **L8:** reconfirma a identidade. Se diverge, **nenhum** banco é tocado.
- **Configuração:** `localhost` é recusado (ambíguo); as variáveis libpq de desvio continuam removidas; `LAB_EXPECT_SYSTEM_IDENTIFIER`, `LAB_EXPECT_POSTMASTER_START` e `LAB_EXPECT_DB_MARKER` são obrigatórias no roteiro de concorrência.

### 16.3 Roteiro

A v4 registra a obtenção da identidade esperada (§5.2), a sequência com `L0_instancia` e a prova de propriedade, as regras do L8 e os critérios de STOP 3a e 3b. Também reforça que **a varredura do metadado não substitui a inspeção nem a autorização específica da exportação L1**.

### 16.4 Hashes (sha256)

| Arquivo | Mudança | sha256 |
|---|---|---|
| `lab/run_lab.sh` | LAB-04 e LAB-05 | `6185805360619f5bbf9eb6b2d88830a443a855cb4bcb42b9bec75d4d3fd39dc9` |
| `concurrency/run_concurrency_lab.sh` | LAB-05: guarda de instância e marcador em toda sessão; localhost recusado | `dbb87c4f4a45199c0839d631e1897060e895c122d6a9ee69dd3bb49dcb8a2e6b` |
| `lab/test_run_lab_simulated.sh` | psql falso que simula a instância; 33 casos | `2c27ed3e99330b0a30b7abd754b27bb1ab7a44f81e1061eda4a7f5dc91fdd4e0` |
| `concurrency/test_runner_simulated.sh` | 26 casos (identidade e marcador exigidos) | `d8291da9331f27fc7c1592f4181bda4916377d7ac992de914a2edd5e144c1584` |
| `static_check_ci04a.py` | lab0405_checks; 60 mutações | `95d4d3a07515cb491178a9a6d4e7c315c0203a8117fb74acfee5745b71a55305` |
| `lab/LAB_RUNBOOK_PG17_CI04A.md` | v4 | `6c142f59dd76e960905f1ca02ed61f71eda619fc834e16d8258bb3d3003c05b6` |
| `PACKAGE_SHA256SUMS.txt` | regenerado | ver o `FREEZE_RECORD.md` do pacote congelado |
| `README.md` | linha de estado e §16 | ver `PACKAGE_SHA256SUMS.txt` |

### 16.5 Verificações desta rodada

| Categoria | Situação |
|---|---|
| Validado automaticamente (estático e local) | `static_check_ci04a.py` **PASS**: 44 verificações do harness e **60/60 mutações**, entre elas drop sem conferir marcador, `CREATED=1` antes do create, create sem marcador, sessão de teste ou harness sem guarda, localhost aceito, identidade não comparada, L8 sem exigir identidade e concorrência sem conferir marcador. Selftests LAB-02 78/78 e LAB-01 24/24. |
| Simulação do condutor (psql falso; não é PostgreSQL) | **33/33**, entre eles: falha no CREATE (nada removido); criação concorrente de homônimo (preservado); CREATE sem marcador (preservado); banco trocado por terceiro durante o ensaio (preservado); banco pré-existente (preservado); outra instância local (recusada, banco dela intocado); falha e ambiguidade na identificação; instância trocada no meio (nenhum banco tocado no L8); caminho feliz e falhas intermediárias com o banco desta execução removido e a ausência confirmada; interrupção por sinal. Em todos: nenhum DROP de banco sem o marcador da execução, toda sessão iniciada pela guarda (exceto a identificação), conexões só aos dois bancos permitidos, metadado apagado e evidências íntegras. |
| Simulação da concorrência | **26/26**, incluindo localhost recusado, identidade ou marcador ausentes ou inválidos e outra instância (guarda recusa). |
| Pendente (PostgreSQL) | Toda a sequência real, a guarda contra uma instância real e a concorrência real. Nada foi executado. |
| Pendente (autorização) | L1 (exportação e inspeção do metadado), execução do laboratório, LIVE, publicação, descoberta, commit e push. |

## 17. Gate PRE no LIVE — `CI-04a-LIVE-PRE-01` (preparado, NÃO executado)

**Diretriz do proprietário:** sem Docker, PostgreSQL local, bancos laboratoriais ou ambientes isolados para testes ou migrations do MMKYU. O laboratório das §14–§16 fica como artefato não usado. A fundação avança pelo procedimento controlado no LIVE (STD-005).

**Integridade:** os arquivos funcionais estão iguais aos auditados.

| Artefato | sha256 |
|---|---|
| 5422 | `fce2800fc478d7ffeb219dbf76efe43a90e2e16c2694f87f480e21417cb50c5e` |
| PRE | `f269673d2d7ed261caab739bcdf49365e11c77d5569f566ecc78a0ba7210fe0a` |
| POST | `72ec8ab1e18c153d9d7975a6a62750521a63ae8e39f0ed3fa68945496a459f79` |
| RUN 5909 | `b64a96fa2479464c9e00fd864389e24b12598b1be02616bdb0aaf1510c3a2215` |

Os manifestos conferem com os arquivos.

**Novo manifesto:** `CI04A_PRE_ONLY_MANIFEST.txt` (sha256 `201398a0715632089c6dcc24d28cf7034a2acfc28b7950108850ad3079f311f7`).
- Um único passo: `CI04A_PRE_readonly.sql` em modo gate.
- Sem migration e sem POST.
- Mesmo padrão do `CI02A_PRE_ONLY_MANIFEST.txt`.
- Necessário porque o `CI04A_MANIFEST.txt` aplica a 5422 no passo 2.

**Execução:** pelo executor STD-005 v1.4, por Fabrício. Os valores do PRE não são comparados com o POST da aplicação: o PRE roda de novo como passo 1 do `CI04A_MANIFEST.txt`, imediatamente antes da 5422.

## 18. Implantação no LIVE e encerramento — `CI-04a-LIVE-CLOSEOUT-01`

**Resultado: CONCLUÍDA E HOMOLOGADA.** Execução assistida por Fabrício pelo executor STD-005 v1.4, com auditoria independente. Registros em `Downloads\mmkyu-runs`, conferidos localmente nesta rodada.

| Run | Manifesto (sha256) | Resultado |
|---|---|---|
| `run-20261210T022434Z` | `CI04A_PRE_ONLY_MANIFEST.txt` (`201398a0…`) | PRE PASS |
| `run-20261210T022611Z` | `CI04A_MANIFEST.txt` (`8e5bde6b…`) | PRE PASS → 5422 exit 0 → POST PASS; os 5 md5 do PRE e do POST são idênticos |
| `run-20261210T022902Z` | `CI04A_HARNESS_MANIFEST.txt` (`38dd0252…`) | POST PASS → RUN 5909: sentinela `C4MOK`, `MS_C4M APROVADO`, 44/44, `failed_count = 0`, `trap_intact = true`, 1.529 ms, `server_version_num = 170006`. O executor registra "STOP: erro no passo 2", que é o aborto intencional previsto. |
| `run-20261210T023048Z` | `CI04A_HARNESS_AFTER_MANIFEST.txt` (`1ef5b3f8…`) | POST PASS; 5 md5 idênticos; `vazias`, `descoberta_fechada` e `wishlist_matching_nao_publicado` verdadeiros |

**Invariantes md5** (iguais em PRE, POST, POST do harness e conferência):

| Chave | md5 |
|---|---|
| `funcoes_existentes` | `2b663bd6f32142ffdab16476154cc1ef` |
| `dados_rede` | `69d1e682fd4cc54b36168dd90c1289a0` |
| `dados_troca_desejos` | `73a57f27541e27ecd2120808cc0ac6e9` |
| `exemplares` | `82e45cfd9aaff28bca51d837a307edf0` |
| `estrutura_existente` | `098ff01d54857f71c037046b96bb4584` |

**Cópia canônica:** `database/schema/5422_create_wishlist_opportunity_foundation.sql` é byte a byte igual à desta pasta (sha256 `fce2800fc478d7ffeb219dbf76efe43a90e2e16c2694f87f480e21417cb50c5e`). Segue o padrão das 5407–5421 em `database/schema/`. O SQL homologado não foi alterado.

**Decisões preservadas:** D-27 (10/60 s, 100/24 h, 25 identidades por carta), D-31, D-32 e C1–C4, conforme a §21.13 do contrato.

**Ressalvas (não homologado):**
- concorrência real entre sessões paralelas;
- desempenho com volume representativo.

As duas são exigidas antes do piloto (contrato §21.11). O laboratório (`lab/`, `concurrency/`) fica como artefato histórico, não usado, pela diretriz do proprietário de não usar ambiente isolado.

**Estado no LIVE:** tabelas novas vazias e fechadas; funções públicas só para `authenticated`, devolvendo `DISCOVERY_CLOSED`; `WISHLIST_MATCHING` não publicado; descoberta fechada.

**Próximo:** `CI-04a-UI-01`, a página Oportunidades. O escopo proposto está no contrato §21.14.
