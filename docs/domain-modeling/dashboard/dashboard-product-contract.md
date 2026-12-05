# Dashboard do Colecionador — Fundação de produto (Etapa 3)

| Campo | Valor |
|---|---|
| **Documento** | Fundação de produto do Dashboard do Colecionador — visão, decisões, escopo, descoberta e questões abertas |
| **Arquivo** | `docs/domain-modeling/dashboard/dashboard-product-contract.md` |
| **Versão** | 0.32 |
| **Status** | **DASHBOARD V1 — HOMOLOGADO PELO PROPRIETÁRIO (2026-12-05, §43)**: Visão geral, Coleções, Acervo, Pokédex e Valor aprovados visualmente; V1 congelada salvo correção de defeito comprovado; F1-A1 segue como pendência operacional (§43.3). Histórico do status: **IMPLEMENTAÇÃO INCREMENTAL AUTORIZADA** (2026-12-03). **DASH-V1-01 IMPLEMENTADO localmente** (Visão geral inicial + navegação temática; §14), **refinado no DASH-V1-02** (Visão geral mais leve + 3 cartas mais valiosas; §15) e no **DASH-V1-03** (largura fluida, patrimônio analítico, "Prontas" movida para o Dashboard Pokédex; §16). **Painel Coleções IMPLEMENTADO localmente no DASH-V1-04** (§17), blocos inferiores redesenhados no DASH-V1-04A (§18, **rejeitado**) e **refeitos de forma compacta no DASH-V1-04B** (§19). **Dashboard Pokédex (DASH-V1-06 → 06C) IMPLEMENTADO e VISUAL HOMOLOGADO em 04/12/2026** (§25–§29), ainda não commitado. Descoberta: `DASH-DISCOVERY-01`. Só os itens marcados **APROVADO** valem como requisito; o resto continua **PROPOSTO**, **EM AVALIAÇÃO** ou **DEPENDENTE**. **Dashboard Valor (DASH-V1-07 → 07B) IMPLEMENTADO e VISUAL HOMOLOGADO em 04/12/2026** (§30–§33), ainda não commitado. |
| **Autoridade** | Regras de domínio continuam nos contratos de origem: completude (5188, C-01–C-37), Pokédex (`05d` §Pokédex P7–P9), relatórios e valor estimado (`domain-modeling/collections/reports-product-contract.md`, D7.6), Pricing (`05f-pricing.md`, regra NM), Wishlist (`wishlist-product-contract.md`). O Dashboard **apresenta e interpreta**; não redefine nenhuma regra. Em divergência, os contratos de origem vencem. |
| **Fora de escopo** | Dashboard Conexões (V2, DASH-04), SQL, migrations, contratos, arquitetura técnica, telas definitivas, protótipos de produção. |
| **Documentos relacionados** | `docs/ROADMAP.md` (Etapa 3), `docs/README.md`, `docs/05d-colecoes-e-usuarios.md`, `docs/05f-pricing.md`, `domain-modeling/collections/north-star-2026-10-16.md`, `domain-modeling/collections/reports-product-contract.md`, `domain-modeling/collections/wishlist-product-contract.md`, `adr/ADR-033-echarts-visualization-standard.md`, `standards/STD-004-frontend-standards.md` |

---

## 1. Como ler este documento

Classificação obrigatória de todo item:

| Rótulo | Significado |
|---|---|
| **APROVADO** | Decisão expressa do proprietário. Vale como requisito. |
| **IMPLEMENTADO** | Existe no código local; não implica teste nem homologação. |
| **TESTADO** | Verificado por testes automatizados e/ou inspeção no navegador, com evidência registrada. |
| **HOMOLOGADO** | Aceite visual e funcional do proprietário. |
| **PROPOSTO** | Sugestão desta descoberta, ainda sem decisão. Não é requisito. |
| **EM AVALIAÇÃO** | Alternativa que precisa de análise adicional antes de virar proposta firme. |
| **DESCARTADO** | Rejeitado por decisão explícita do proprietário (nenhum item até agora). |
| **DEPENDENTE** | Definição condicionada a dado, decisão ou módulo futuro. |

Fatos sobre o produto e os dados vêm marcados com **[verificado em 2026-12-03]** e a fonte. Nada aqui é especulação apresentada como fato.

## 2. Visão e North Star — APROVADO

> O Dashboard do Colecionador será o centro estratégico do MMKYU Collector, transformando informações sobre acervo, coleções, Pokédex e valor patrimonial em inteligência prática para orientar os próximos passos de cada colecionador.

Perguntas que ele deve responder (APROVADO):

1. Como está minha situação atual?
2. Onde estou avançando?
3. Quais objetivos merecem atenção?
4. Que oportunidades já existem dentro do meu acervo?
5. Como está distribuído o valor estimado do meu patrimônio?
6. O que mudou?
7. O que devo fazer a seguir?

O Dashboard não é uma coleção decorativa de gráficos e números: seu propósito é contribuir para decisões melhores. Cadeia de valor de cada bloco: **Informação → Interpretação → Decisão → Ação.**

## 3. Decisões aprovadas (DASH-01 a DASH-07) — APROVADO

Origem: pedido `DASH-DISCOVERY-01` do proprietário, 2026-12-03.

| ID | Decisão | Consequência registrada |
|---|---|---|
| DASH-01 | O Dashboard substitui a entrada atual "Visão geral" (`/`, hoje um placeholder da Etapa 0) e é a principal página de acompanhamento estratégico do colecionador. | A home autenticada passa a ser o Dashboard. |
| DASH-02 | A V1 tem **quatro dashboards obrigatórios**: Visão geral, Coleções, Pokédex e Valor — todos com implementação funcional completa na V1, com escopos e critérios de aceite ainda a detalhar. | Nenhum dos quatro pode ser retirado da V1. |
| DASH-03 | **Valor integralmente na V1.** A abrangência não deve ser reduzida por presunção de falta de dados; as limitações reais devem ser identificadas objetivamente (§6.4). | Análise aprofundada em §7.4. |
| DASH-04 | **Conexões só na V2.** Indicadores definidos depois da Etapa 4 — Conexão Inteligente. Sem aba vazia, sem indicador provisório, sem experiência antecipada. | Nenhum elemento de Conexões na V1. |
| DASH-05 | Valores inegociáveis: **Segurança** (dados, privacidade, permissões, titularidade), **Performance** (carregamento rápido, interação responsiva, acervos extensos) e **Experiência visual premium** (sofisticada, contemporânea, modular, refinada e consistente com a identidade MMKYU). | Critérios transversais de aceite de toda entrega da Etapa 3. |
| DASH-06 | Todo indicador responde a uma pergunta relevante e, quando aplicável, orienta uma ação. | Indicador sem pergunta não entra. |
| DASH-07 | A Visão geral sintetiza a situação, sem duplicar integralmente os dashboards especializados. | A Visão geral leva aos especializados, não os repete. |
| DASH-08 | **Acervo é obrigatório na V1** (2026-12-04, `DASH-V1-05`). A V1 passa a ter **cinco** dashboards: Visão geral, Acervo, Coleções, Pokédex e Valor. Conexões continua reservado à V2 (DASH-04). | Amplia DASH-02 (que listava quatro); nenhum dos cinco pode ser retirado da V1. |

## 4. Princípios

### 4.1 Inegociáveis — APROVADO (DASH-05/06/07 e regras já vigentes no produto)

- **Titularidade:** só os dados do titular autenticado; nenhum identificador de usuário vem do cliente; nada pessoal em cache compartilhado (padrão `get_my_*` / `auth.uid()`; decisões D1 da P9 e D12 do R2-F).
- **Honestidade dos dados (herdada, já aprovada nos contratos de origem):**
  - ausência de cotação **nunca** vira zero, e a cobertura é sempre informada (D7.6 dos relatórios);
  - nenhuma série histórica é inventada, interpolada ou preenchida retroativamente; o acompanhamento começa no primeiro registro real (R2-F D2/D4/D6; P8-H D1);
  - valor estimado ≠ valor de venda, de liquidação ou custo de aquisição (R2-E D12);
  - alocado ≠ conquistado; exemplar ≠ carta diferente (P9 D5).
- **Uma fonte por regra:** completude, conquista, situação e valor vêm das leituras canônicas já existentes; o Dashboard não cria uma segunda implementação de regra.
- **Indicador orientado à decisão** (DASH-06) e **síntese sem duplicação** (DASH-07).
- **DASH-UX-04 — Não redundância analítica (APROVADO, 2026-12-04, `DASH-V1-04D`).** Um novo componente visual só entra quando oferece uma pergunta, interpretação ou decisão relevante que os demais componentes não atendem suficientemente. A diversidade gráfica deve contribuir para a inteligência do Dashboard, não aumentar artificialmente a quantidade de widgets. Vale para Coleções e também para os futuros dashboards Pokédex e Valor.

### 4.2 Princípios de produto — PROPOSTO

- **P-01 Primeira tela = decisão.** Acima da dobra, só o que muda uma decisão hoje; o resto sob demanda.
- **P-02 Toda métrica com contexto.** Número + referência (de quanto, desde quando, comparado a quê) + estado de confiabilidade quando aplicável (cobertura, frescor).
- **P-03 Ação no lugar.** Cada bloco termina num destino existente do produto (coleção, posição, relatório, detalhe da carta), nunca num beco.
- **P-04 Explicável.** Toda recomendação diz por que foi feita, com regra determinística e visível (mesmo espírito da P8-02).
- **P-05 Iniciante e avançado.** Estado vazio que ensina o valor; profundidade progressiva para quem tem milhares de cartas.

## 5. Escopo da V1 e exclusões

| Item | Situação |
|---|---|
| Quatro dashboards: Visão geral, Coleções, Pokédex, Valor | **APROVADO** (DASH-02) |
| Cinco dashboards: Visão geral, **Acervo**, Coleções, Pokédex, Valor | **APROVADO** (DASH-08, amplia DASH-02) |
| Dashboard substitui a "Visão geral" atual | **APROVADO** (DASH-01) |
| Valor completo na V1 | **APROVADO** (DASH-03) |
| Conteúdo detalhado, indicadores e critérios de aceite de cada dashboard | **PROPOSTO** (§7) — a detalhar e aprovar |
| Dashboard Conexões e qualquer indicador de Conexão Inteligente | **Excluído da V1 — APROVADO** (DASH-04) |
| Marketplace, pagamentos, preço de compra/venda real, alertas de preço por notificação | **Excluído — PROPOSTO** (fora da North Star da V1; notificações dependem de canal inexistente) |
| Coleções compartilhadas de outros titulares como parte do patrimônio | **Excluído — PROPOSTO** (patrimônio = acervo do titular; ver Q-06) |
| Exportação de arquivo a partir do Dashboard | **Excluído — PROPOSTO** (os relatórios da V1-14 já cobrem impressão) |

## 6. Inventário de capacidades e maturidade dos dados [verificado em 2026-12-03]

Fontes: `05d` (Pokédex P7–P9, Collection), `05f` (Pricing), `reports-product-contract.md`, `wishlist-product-contract.md`, ROADMAP e consultas agregadas somente leitura no LIVE (sem dado pessoal além de contagens).

### 6.1 Volume real hoje

- **1 colecionador com acervo** (4 contas no total): 4.768 exemplares, 1.922 variantes distintas, 99,6% em pt-BR.
- 11 coleções ativas: 8 Master Set, 1 Set padrão, 1 Pokédex, 1 livre; 2.124 exemplares alocados (44,5%).
- 18 locais físicos, 98,9% dos exemplares com local; 9 fichários digitais.
- 185 itens na Lista de desejos, 94 cartas favoritas, 71 espécies favoritas.
- 98 exemplares com condição declarada diferente de NM.
- **Consequência:** o desenho pode ser validado com um acervo grande e real, mas **estado vazio, iniciante e várias coleções Pokédex** não têm dado real (mesma limitação aceita na P7).

### 6.2 Acervo e coleções

| Informação existente | Perguntas que responde | Lacunas |
|---|---|---|
| Exemplares, itens (variante + idioma), Sets, repetidas (5159/5160/5220, relatórios R1-B/R1-G) | Quanto tenho, de quê, onde há excesso | Sem histórico de remoções: `physical_card.created_at` mostra entradas, mas exclusão não deixa rastro |
| Completude de Set padrão e Master Set (5188), faltantes (R2-B), desejadas (R2-C) | O que falta, quão perto estou | — |
| **Histórico de completude diário (R2-F, 5358/5359)** desde 08/11/2026, Set/Master Set | Onde estou avançando | Só a partir da ativação; Pokédex e livre fora do R2-F (Pokédex coberta pela P8-H) |
| Locais e fichários (WHERE, V1-14 §4r–4t: distribuição, capacidade configurada) | Organização física, ocupação | Capacidade física real não modelada (C-62) |
| Lista de desejos e favoritos | Intenção de aquisição, preferências | Sem prioridade nem orçamento (decisão D1/D2 da Wishlist) |

### 6.3 Pokédex

| Informação existente | Perguntas que responde | Lacunas |
|---|---|---|
| Progresso por coleção Pokédex e por geração (5188/5201/5204), Jornada do Treinador (10 níveis, sem persistência) | Onde estou na Pokédex | — |
| Prontas para conquistar e o que falta por situação (5211, 5399/5400) | Oportunidades imediatas no acervo | — |
| Próxima conquista recomendada (P8-02, regra determinística) | O que fazer a seguir | — |
| **Histórico diário (P8-H, 5401/5402, job 209)** desde 30/11/2026 | O que mudou, ritmo | Só a partir da ativação |
| Espécie ↔ cartas do acervo (P9, 5403/5404) | Que cartas sustentam a Pokédex | 265 cartas Pokémon sem espécie principal resolvida (P9-2A) |

### 6.4 Valor e Pricing — maturidade real

| Fato | Número |
|---|---|
| Fonte de preço ativa | JustTCG (USD, mercado internacional), refresh automático diário por Set (`05f` §A/§B); PTAX para câmbio |
| Observações de preço | 1.763.047, de 20/08/2025 a 03/12/2026 (450 dias com observação); tipo MARKET por condição NM/LP/MP/HP/DMG |
| Variantes do catálogo com referência NM | 35.110 de 38.253 (91,8%); 30.280 com observação nos últimos 30 dias; 19.730 nos últimos 3 dias |
| Mapeamento de cartas | 21.034 confirmadas, 148 não encontradas, 121 pendentes, 5 rejeitadas |
| **Acervo real** | 1.780 de 1.922 variantes possuídas com referência NM da própria variante (92,6%); 93% atualizadas nos últimos 3 dias; 23 com mais de 30 dias |
| Exemplares com preço da variante | 4.459 de 4.768 (93,5%); mais 303 só com preço geral da carta (fallback, já sinalizado na V1-09) |
| Profundidade histórica do acervo real | 1.555 variantes possuídas (87%) com histórico de 90+ dias; mediana de 70 dias com observação; histórico de 1 ano praticamente inexistente |
| Câmbio USD→BRL (PTAX) | 85 cotações, **só desde 03/08/2026** |
| Idioma | Preço **não específico de idioma** (produtos com idioma `UNDETERMINED`; a V1-09 já informa "referência do mercado internacional") |
| Valor patrimonial já entregue | Valor estimado total do acervo, por Set, por coleção (R2-E/F2-1), Top 10, repetidas, distribuição por Set/raridade/idioma — **relatórios homologados** (V1-14) |
| **Histórico patrimonial gravado** | **Não existe.** Nenhuma fotografia do valor do acervo ao longo do tempo |

Limitações objetivas, sem reduzir o escopo (DASH-03):

1. **Evolução do patrimônio** não existe como série gravada. Duas medidas diferentes são possíveis:
   - **efeito de mercado sobre o acervo atual** (exemplares de hoje × preços do passado) — já calculável com o histórico de preços: até ~15 meses em USD e desde 03/08/2026 em BRL;
   - **evolução real do patrimônio** (inclui entradas e saídas de exemplares) — exige uma fotografia diária própria, que só começa a existir a partir da ativação, como no R2-F e na P8-H (DEPENDENTE de fundação nova; ver Q-03).
2. **Condição:** a referência é sempre NM; 98 exemplares têm condição declarada diferente (regra NM vigente — ver Q-04).
3. **Idioma:** o valor de cartas em pt-BR usa a referência internacional.
4. **Cobertura:** ~6,5% dos exemplares sem preço da própria variante; nunca vira zero.

## 7. Propostas conceituais por dashboard — PROPOSTO

Cada bloco segue **Pergunta → Informação → Interpretação → Decisão → Ação**. Nada desta seção está aprovado.

### 7.1 Visão geral — "Onde estou e o que devo fazer agora?"

**Questionamento da hipótese:** um painel com "todos os KPIs" (acervo, coleções, fichários, Pokédex, Wishlist, valor) na primeira tela contraria DASH-06/07 e as próprias referências — elas têm **um número herói** e poucos blocos decisivos. Proposta: a primeira tela tem **três camadas**, nada mais.

1. **Situação (herói):** uma frase-resumo e no máximo quatro números com contexto — valor estimado (com cobertura), exemplares, progresso agregado das coleções com objetivo, nível da Jornada / progresso da Pokédex. Cada número abre o dashboard especializado.
2. **Faça agora (protagonista):** lista curta (3–5) de **próximas ações explicadas**, vindas de regras determinísticas já existentes — ex.: "12 espécies prontas para conquistar na Minha Pokédex", "Master Set X a 4 cartas do fim", "47 exemplares sem local", "3 cartas da Lista de desejos já estão no seu acervo". Ver oportunidade O-01.
3. **O que mudou:** desde o último acesso ou nos últimos 7 dias — posições conquistadas, completude, efeito de mercado — **só onde há histórico real**; sem histórico, o bloco diz desde quando passa a existir.

Fora da primeira tela: distribuições, rankings e gráficos detalhados (vivem nos especializados).

### 7.2 Coleções — "Como direcionar meus esforços para avançar meus objetivos?"

- **Fatos verificáveis:** completude por coleção (5188), faltantes, posições sem carta, exemplares alocados, evolução (R2-F, Set/Master Set), organização física (locais, fichários, capacidade configurada).
- **Interpretação proposta:**
  - **Perto do fim:** coleções ordenadas pelo que falta, não pelo percentual (95% de um Master Set de 400 cartas são 20 faltantes);
  - **Ritmo:** posições satisfeitas nos últimos 7/30 dias (R2-F), sem prever datas;
  - **Aproveitamento do acervo:** exemplares que já poderiam satisfazer posições (prontos) e repetidas não alocadas;
  - **Custo estimado para completar** (O-07): faltantes × referência NM — uma estimativa, rotulada como tal.
- **Recomendação ≠ fato:** "qual coleção priorizar" depende de preferência pessoal; o Dashboard ordena por critérios explícitos e deixa o colecionador escolher, sem eleger "a coleção certa" (Q-07).
- **Ações:** abrir a coleção, os faltantes, a Lista de desejos filtrada, o relatório R2-F.

### 7.3 Pokédex — "Como evoluir minhas conquistas usando melhor as cartas que já possuo?"

- **Princípio:** síntese e direção; a gestão continua em "Minha coleção" e "Meu progresso" (sem segunda interface).
- **Blocos propostos:**
  - progresso nacional e Jornada do Treinador (nível, próximo nível, faltam X);
  - **prontas para conquistar agora** (5211/5400) com a ação única já aprovada ("Revisar e conquistar");
  - o que falta por situação (pronto · em outra coleção · sem carta) — o retrato da P8-B, resumido;
  - gerações mais próximas de completar;
  - evolução (P8-H), com marcos cruzados.
- **Questionamento:** a página "Meu progresso" já responde quase tudo isso. O dashboard Pokédex só se justifica se **conectar** a Pokédex ao resto (valor das cartas que sustentam a Pokédex, cartas desejadas que fecham espécies, cartas sem espécie resolvida). Caso contrário, duplica a P8. Recomendação: o dashboard Pokédex é um **resumo-ponte** com 3–4 blocos e leva a "Meu progresso" para o detalhe (Q-05).

### 7.4 Valor — "Como está distribuído e evoluindo o valor estimado do meu patrimônio?" (aprofundado)

**Definições a fixar (PROPOSTO, herdando D7.6):**

- **Valor estimado conhecido:** Σ referência NM × exemplar cotado, em BRL pela PTAX do dia da observação; sempre com **cobertura** ("X de Y exemplares cotados") e **frescor** ("referências de até N dias").
- **Base de preço:** variante própria; preço geral da carta como fallback sinalizado; sem cotação = fora da soma, nunca zero.
- **Não é:** valor de venda, de liquidação, custo de aquisição, nem preço por condição ou idioma.

**Blocos propostos:**

| # | Pergunta | Informação | Decisão / ação |
|---|---|---|---|
| V-1 | Quanto vale o que tenho? | Valor estimado + cobertura + frescor | Confiar no número ou ver o que falta precificar |
| V-2 | Onde está o valor? | Composição por Set/expansão, por coleção (alocado × não alocado), por idioma, por variante/acabamento, por raridade | Proteger/organizar o que concentra valor; ver coleções mais valiosas |
| V-3 | Quão concentrado? | Participação das 10/50 cartas mais valiosas; curva de concentração | Entender risco patrimonial (poucas cartas = muito valor) |
| V-4 | Quais são as joias? | Top cartas por valor unitário e por valor das cópias (R1-F) | Abrir a carta, conferir local e condição |
| V-5 | O mercado mudou o meu acervo? | **Efeito de mercado** sobre o acervo atual (7/30/90 dias): variação do valor das mesmas cartas | Ver movimentos relevantes (O-06) |
| V-6 | Meu patrimônio cresceu? | **Evolução real** (entradas e saídas + mercado) | **DEPENDENTE** da fotografia patrimonial diária (Q-03); até lá, só V-5 |
| V-7 | Posso confiar nesse valor? | Saúde da precificação: cobertura, frescor, fallback, sem cotação, condição ≠ NM, idioma | Agir sobre lacunas (O-05) |
| V-8 | O excesso tem valor? | Valor das cópias adicionais (R1-G) | Decidir sobre repetidas (sem marketplace) |

**Decomposição obrigatória (PROPOSTO):** nunca mostrar uma única "variação do patrimônio" sem separar **mercado** de **inventário**. Até existir a fotografia patrimonial, o produto mostra só o efeito de mercado, e com esse nome.

**Moeda e período:** BRL como padrão (convenção vigente). Antes de 03/08/2026 não há PTAX, então qualquer série em BRL começa nessa data e qualquer série anterior seria só em USD (Q-02). Períodos oferecidos só onde há dado: 7d/30d/90d hoje; 1 ano quando houver.

## 8. Oportunidades originais — PROPOSTO

Viabilidade "imediata" = possível com dados e leituras que já existem (pode exigir leitura agregada nova, a ser decidida depois). "Dependente" = exige dado ou capacidade nova.

| ID | Oportunidade | Necessidade | Benefício | Público | Dados | Viabilidade | Riscos | Prioridade |
|---|---|---|---|---|---|---|---|---|
| O-01 | **Próximas ações explicadas** (cross-domínio) | Saber o que fazer agora | Transforma dados em ação; engajamento | Todos | P8-02, 5211, R2-B, locais, Wishlist × acervo | Imediata | Excesso de sugestões; precisa de regra estável e explicável | Alta |
| O-02 | **Wishlist já atendida** — desejos que já estão no acervo | Evitar comprar o que já tem | Economia direta | Todos | Wishlist (C-213, indicador de posse) | Imediata | — | Alta |
| O-03 | **Mercado × inventário** na variação de valor | Entender por que o valor mudou | Diferencial; evita interpretação errada | Avançado | Histórico de preços + fotografia patrimonial | Parcial (mercado já; inventário dependente) | Confundir as duas medidas | Alta |
| O-04 | **Concentração patrimonial** | Saber o risco de poucas cartas | Consciência patrimonial; seguro | Médio/avançado | 3983 + acervo | Imediata | — | Média |
| O-05 | **Saúde da precificação do meu acervo** | Confiar no número | Transparência premium | Todos | Cobertura, frescor, fallback | Imediata | — | Alta (sustenta V-1) |
| O-06 | **Movimentos relevantes** — cartas do acervo que mais subiram ou caíram | Acompanhar o mercado do que tem | Engajamento recorrente | Médio/avançado | Histórico de preços (USD 15 meses; BRL desde 08/2026) | Imediata | Volatilidade de cartas baratas (precisa de piso de valor) | Média |
| O-07 | **Custo estimado para completar** uma coleção | Planejar orçamento | Decisão de compra consciente | Set/Master Set | Faltantes × referência NM | Imediata para Set/Master Set | Referência ≠ preço de compra real; deve ser rotulado | Alta |
| O-08 | **Valor da Lista de desejos** e desejos mais caros | Orçamento de aquisição | Planejamento | Todos | Wishlist + preço | Imediata | Mesma ressalva da O-07 | Média |
| O-09 | **Organização pendente** — exemplares sem local, fichários perto da capacidade configurada | Manter o acervo físico em ordem | Utilidade diária | Todos | WHERE, V1-14 §4t | Imediata | — | Média |
| O-10 | **Linha do tempo de marcos** (Set completado, nível da Jornada, geração concluída) | Sentir progresso | Engajamento, sensação de conquista | Todos | R2-F, P8-H | Parcial (desde a ativação de cada histórico) | Não inventar marcos anteriores | Média |
| O-11 | **Resumo periódico** (semana/mês) | Acompanhar sem abrir o app | Retenção | Todos | Todos os acima | Dependente (canal de notificação inexistente) | Privacidade, consentimento | Baixa (pós-V1) |
| O-12 | **Camada premium de inteligência** (O-03, O-06, O-07 avançados) | — | Monetização futura | Avançado | — | Dependente de decisão de modelo de negócio | Não fragmentar a V1 aprovada | Avaliação futura |

## 9. Experiência — PROPOSTO

### 9.1 Referências visuais do proprietário (anexadas ao pedido, 2026-12-03)

Sete capturas de dashboards premium. Traços comuns observados:

- grade modular (bento) com cartões de tamanhos diferentes;
- **um número herói** por área e saudação pessoal;
- controles segmentados (Mês/Trimestre/Ano) e abas em pílula;
- acento de cor **usado com disciplina** (amarelo/dourado nas referências "CodeXR", próximo do dourado MMKYU);
- um cartão escuro de foco por tela (tarefas);
- preenchimento listrado/hachurado para "restante" ou "projeção" — o MMKYU já usa listrado para "possível com o acervo" na P8;
- números grandes com decimais atenuados;
- superfícies translúcidas (vidro) sobre fotografias de interiores.

### 9.2 Reconciliação com a identidade MMKYU

- **Adotar (PROPOSTO):** composição modular, hierarquia tipográfica forte, número herói, dourado disciplinado, cartão escuro de foco, listrado semântico, controles segmentados, palco/luz já usado no cabeçalho da Collection e da Pokédex.
- **EM AVALIAÇÃO — vidro sobre fotografia:** as referências dependem de um fundo fotográfico atrás de painéis translúcidos. Isso conflita com o Design System vigente (navegação escura fixa, workspace off-white/preto profundo, superfícies sólidas), reduz o contraste dos números (legibilidade, DASH-05) e custa desempenho (`backdrop-filter` sobre áreas grandes, imagem de fundo pesada). Proposta: obter a sensação de profundidade com **superfícies em camadas, luz e sombra do próprio tema**, reservando translucidez a elementos pequenos e elevados (Q-09).
- **Gráficos:** ECharts (ADR-033) com tema de tokens; um gráfico por pergunta; sem gráfico decorativo.

### 9.3 Navegação entre os quatro dashboards

| Alternativa | Vantagens | Desvantagens |
|---|---|---|
| N-A **Abas superiores em pílula** no topo do conteúdo (refs. CodeXR/Lumen) | Padrão reconhecível; visível sem rolar; casa com o cabeçalho do módulo | Compete com o cabeçalho herói; no celular precisa de rolagem horizontal |
| N-B **Doca inferior flutuante** (ref. "Good morning") | Alcance do polegar no celular; sensação premium | Sobrepõe conteúdo; conflita com a navegação lateral escura no desktop; pouco usual em desktop |
| N-C **Submenu na barra lateral escura** (padrão atual dos módulos) | Consistente com Collection e Pokédex; zero conflito com o Design System | Menos "dashboard"; esconde as quatro visões atrás do menu |
| N-D **Híbrida responsiva**: abas superiores no desktop/tablet, doca inferior no celular, submenu na lateral como atalho | Melhor de cada contexto | Dois padrões para manter; precisa de estado único na URL |

**Recomendação:** N-D, com o estado na URL (`/?painel=valor` ou rota própria), para compartilhar o link e preservar o "voltar" (Q-01).

### 9.4 Organização da informação

- **Hierarquia:** herói (1) → ações (3–5) → contexto (gráficos e distribuições) → detalhe (link para módulo ou relatório).
- **Cartões:** pergunta como título; número com referência; um gráfico ou lista no máximo; rodapé com a ação.
- **Densidade:** no máximo ~6 blocos por dashboard acima de duas dobras; o resto é progressivo.
- **Filtros:** globais só onde a pergunta muda (período no Valor; coleção em Coleções); evitar barra de filtros genérica.
- **Estados:**
  - vazio que ensina (ex.: Valor sem acervo → como o valor é calculado e "adicionar cartas");
  - histórico inexistente → "o acompanhamento começa em dd/mm";
  - erro localizado por bloco, sem derrubar a página;
  - carregamento por bloco em streaming (padrão da P9).
- **Iniciante × avançado:** a mesma tela, com blocos avançados (concentração, mercado × inventário) colapsados quando o acervo é pequeno.

## 10. Priorização incremental — PROPOSTO

Os quatro dashboards permanecem na V1 (DASH-02). A ordem proposta considera valor, confiabilidade dos dados e o fato de que **histórico não se recupera depois**:

| Fase | Conteúdo | Por quê |
|---|---|---|
| F0 | Fundação do Dashboard: rota, navegação, grade, estados, orçamento de desempenho, segurança | Base comum |
| F1 | **Início da fotografia patrimonial diária** (se aprovada em Q-03), antes de qualquer tela de Valor | Cada dia sem captura é histórico perdido para sempre |
| F2 | Pokédex (resumo-ponte) e Coleções | Dados maduros e leituras existentes; menor risco |
| F3 | Valor completo (V-1 a V-8, com V-6 a partir da data de início da captura) | Maior valor percebido; exige leituras agregadas |
| F4 | Visão geral final (síntese + próximas ações) | Depende dos outros três para não duplicar (DASH-07) |

Alternativa: Valor antes de Coleções (F3 antes de F2) para maximizar o valor percebido cedo; o custo é encarar primeiro o domínio de maior complexidade.

## 11. Questões abertas para o proprietário

| ID | Decisão | Alternativas | Recomendação | Impacto na V1 |
|---|---|---|---|---|
| Q-01 | Navegação entre os quatro dashboards | N-A, N-B, N-C, N-D (§9.3) | **APROVADO (2026-12-03):** navegação temática **horizontal**, inspirada nas referências, no topo **ou** na base da área do Dashboard; posição final depende de homologação visual | Estrutura de toda a Etapa 3 |
| Q-02 | Moeda e histórico anterior à PTAX | (a) só BRL desde 03/08/2026; (b) BRL + alternância USD com histórico de 15 meses; (c) só USD no histórico | (a) na V1; (b) como evolução | Abrangência do V-5 |
| Q-03 | Fotografia patrimonial diária (evolução real do patrimônio) | (a) criar na V1 (fundação nova, mesmo rito do R2-F/P8-H); (b) V1 só com efeito de mercado | **APROVADO como necessidade de negócio (2026-12-03):** fundação prospectiva do histórico patrimonial diário; **implementação exige especificação e homologação próprias** (não iniciada) | V-6 e O-03 |
| Q-04 | Condição física no valor | (a) manter só NM com aviso (regra vigente); (b) usar a referência da condição declarada | (a) na V1 | Precisão do V-1 para 98 exemplares |
| Q-05 | Papel do dashboard Pokédex frente a "Meu progresso" | (a) resumo-ponte; (b) dashboard completo próprio | (a) | Evita duplicar a P8 |
| Q-06 | Coleções compartilhadas | (a) só o patrimônio e as coleções do titular; (b) incluir participações | (a) | Privacidade e definição de patrimônio |
| Q-07 | Personalização (fixar coleções e objetivos em foco) | (a) ordem automática explicada; (b) fixação manual pelo usuário | (a) na V1; (b) avaliar depois | Persistência nova se (b) |
| Q-08 | Administradores | Mesmo Dashboard de colecionador; painéis administrativos continuam nos módulos de Catálogo e Valor de Mercado | Confirmar | Escopo da home |
| Q-09 | Direção visual | (a) vidro sobre fotografia como nas referências; (b) identidade MMKYU com profundidade por camadas e translucidez pontual | **APROVADO (2026-12-03):** direção premium modular, com efeito glass, profundidade e efeitos moderados, preservando a identidade MMKYU | Legibilidade e desempenho |
| Q-10 | Lugar de Fichários, Locais e Lista de desejos (citados no ROADMAP) | Distribuí-los em Coleções (organização) e na Visão geral (ações); sem dashboard próprio | Confirmar | Cobertura do texto original da Etapa 3 |
| Q-11 | Custo estimado para completar (O-07) e movimentos de mercado (O-06) na V1 | (a) incluir; (b) deixar para depois | (a), com rótulo de estimativa | Diferenciação da V1 |

## 12. Riscos e dependências

- **Dado de um só colecionador real:** validar estados vazio e iniciante sem dado real exige cenários cuidadosos (sem criar dados no LIVE).
- **Desempenho:** agregações sobre milhares de exemplares × histórico de preços precisam de leituras agregadas próprias e orçamento de tempo; nada de buscar o acervo inteiro no navegador.
- **Interpretação de valor:** sem decomposição, o usuário pode ler variação de mercado como ganho real; mitigação em §7.4.
- **Câmbio:** histórico em BRL limitado a partir de 03/08/2026.
- **Cartas sem espécie resolvida** (265) e **sem cotação** (~6,5%) afetam totais; sempre explicitados.
- **Dependências:** fotografia patrimonial (Q-03), leituras agregadas novas (fase de especificação), Design System (Q-09), decisão de navegação (Q-01). Nenhuma dependência da Etapa 4.

## 14. Implementação incremental — DASH-V1-01 (2026-12-03)

**Estado:** IMPLEMENTADO e TESTADO localmente (servidor de desenvolvimento); **não publicado, não homologado**. Escopo: primeira experiência funcional — página inicial substituída, navegação temática e Visão geral inicial. Coleções, Pokédex e Valor ficam para os próximos incrementos.

**Página inicial (DASH-01):** `/` deixa de ser o placeholder da Etapa 0 e passa a ser o Dashboard (`web/app/page.tsx`); login, cadastro e o item "Visão geral" do menu continuam apontando para `/`.

**Navegação temática (Q-01) — decisão provisória de layout, reversível:** abas horizontais em pílula no **topo** da área do Dashboard, à direita da saudação no desktop e em largura total (quatro colunas iguais) no celular. Motivo da posição inicial: fica visível sem rolar, não disputa espaço com as barras do navegador móvel e segue o cabeçalho dos módulos; descer para a base é trocar o lugar de um componente (`DashboardTabs`). Estado na URL (`?painel=colecoes|pokedex|valor`; sem parâmetro = Visão geral), links reais (teclado, voltar do navegador). Coleções, Pokédex e Valor abrem e dizem "em construção", com um link real para a página existente que responde à mesma pergunta hoje — **sem indicador simulado**.

**Visão geral — indicadores implementados (todos de contratos homologados, sem SQL novo):**

| Bloco | Indicador | Fonte canônica reutilizada | Observação |
|---|---|---|---|
| Situação | **Valor estimado do acervo** (BRL), com cobertura ("X de Y exemplares com preço"), período das referências, exemplares pelo preço geral da carta e "não é valor de venda" | Relatório R1-C "Valor estimado total" (`getAcervoValueReport`: 5160 + 5159 + 3989), V1-14 | Mesma regra monetária do relatório (centavos, sem cotação fora da soma, nunca zero) |
| Situação | **Acervo**: exemplares, cartas diferentes e Sets | 5160 `get_my_inventory_summary` | O mesmo resumo do Meu acervo |
| Situação | **Coleções ativas**: total, Sets com objetivo e completas | `get_my_collections` (R1, a leitura da Biblioteca), só próprias e ativas | — |
| Situação | **Minha Pokédex**: percentual e "X de Y espécies conquistadas" | `get_my_collections` (mesmos totais de "Meu progresso": 580 de 1.025 conferidos) | Uma coleção Pokédex; com várias, leva à escolha em Meu progresso |
| Oportunidade | **Prontas para conquistar** + ação "Revisar e conquistar" (cartão de foco escuro) | 5211 via `readReadyToConquer`, a mesma leitura de "Meu progresso" (73 conferidas) | A conquista continua sendo revisada e confirmada em Meu progresso |
| Oportunidade | **Mais perto do objetivo**: até 3 Sets/Master Sets, ordenados pelo número de cartas que faltam, com link para as faltantes | `get_my_collections` (posições satisfeitas/total) | Ordenação pelo que falta = proposta 7.2 (**requer homologação**) |

**Decisões de UX (provisórias até a homologação):** saudação com o primeiro nome e a data de Brasília; hierarquia Situação → Oportunidades e próximos passos; valor como número herói (centavos atenuados); "palco" de luz desenhado só com tokens (sem fotografia) atrás de cartões de vidro (superfície do tema a ~70%, desfoque moderado, fallback sólido sem `backdrop-filter` ou com `prefers-reduced-transparency`); dourado só no painel ativo, nas barras e no número de foco; um cartão escuro de foco nos dois temas; hover discreto desligado com `prefers-reduced-motion`.

**Estados:** carregamento por bloco (esqueleto, cada bloco no seu `<Suspense>`); falha localizada no bloco com "Tentar novamente" (o resto do Dashboard continua); vazio que orienta (sem cartas, sem coleção, sem Pokédex, sem preço — nunca zero); várias Pokédex → escolha em Meu progresso.

**Segurança:** só leituras existentes, com a sessão do usuário (`auth.uid()` no banco); nenhum identificador vindo do cliente; sem cache compartilhado; nenhuma permissão nova.

**Evidências (2026-12-03):**
- Testes: 1.537/1.537 PASS (6 novos em `lib/dashboard/overview.test.ts`); typecheck PASS; ESLint dos arquivos novos sem erros; detector de design sem achados.
- Navegador (dados reais, servidor de **desenvolvimento**): 1920, 1366 (claro e escuro), 768 (escuro) e 375 (claro), sem rolagem horizontal; teclado nas abas (Tab + Enter abre o painel; voltar do navegador retorna); números conferidos com "Meu progresso" (580 conquistadas, 73 prontas).
- Desempenho (desenvolvimento, 5 medições após aquecimento, chegada no HTML transmitido): cabeçalho em ~458 ms (mediana); acervo, coleções, Pokédex e "perto do objetivo" ~600–660 ms; prontas ~1,2 s; **valor estimado ~2,9 s** (o mais lento: lê o acervo inteiro e os preços, como o relatório R1-C). Medição em produção (`next build` + `next start`) e FCP/LCP: **pendentes**.
- `npm run lint` e `npm run build` completos: pendentes na máquina do proprietário.

**Limitações conhecidas:**
- O valor estimado é o bloco mais lento e é o número herói; acelerar exige uma leitura agregada nova (**DEPENDENTE** de contrato novo, fora desta rodada).
- Estados vazio, erro e várias Pokédex não exercitados com dados reais (só o caminho de código).
- Ordenação "perto do objetivo" pelo que falta é proposta, não decisão aprovada.
- O total do acervo aparece no bloco Acervo e como base da cobertura no Valor (contexto da cobertura, não um segundo indicador).

**Próximo incremento sugerido (PROPOSTO):** homologar a direção visual e a posição da navegação; em seguida o painel Pokédex (resumo-ponte, dados maduros) ou Coleções; e a especificação da fundação patrimonial (Q-03) no rito próprio, para começar a acumular histórico.

## 15. Refinamento da Visão geral — DASH-V1-02 (2026-12-03)

**Estado:** IMPLEMENTADO e TESTADO localmente (servidor de desenvolvimento); **não publicado, não homologado**. Origem: avaliação do proprietário do DASH-V1-01 — KPIs aprovados como primeiro passo, composição pesada (cartões grandes, muito peso visual), pedido de mais aderência às referências premium e das 3 cartas mais valiosas na Visão geral. Escopo: só a Visão geral; Coleções, Pokédex e Valor continuam "em construção".

**Contratos reutilizados (nenhum SQL novo, nenhuma leitura nova no banco):**

| Necessidade | Fonte canônica | Observação |
|---|---|---|
| Valor estimado | R1-C "Valor estimado total" (`buildAcervoValueReport`) | Mesmo cálculo e mesma decisão "tudo ou nada": qualquer bloco de preço indisponível → bloco em erro, nunca total parcial |
| Ranking das cartas mais valiosas | R1-F "Top 10 cartas mais valiosas" (`buildTopCardsReport`), V1-14 | As 3 primeiras posições, na mesma ordem (referência NM unitária; desempates do relatório) |
| Imagens | `image_path` da 5159 → bucket público `card-front` (a mesma origem do Top 10 e do Meu acervo) | Moldura 8:11 do `CardArt` (sem CLS; fallback com nome e número) |
| Leitura | `readInventoryItems` (5160 + 5159, teto 5.000 grupos) + `readVariantPrices` (3989, Pricing Resilience) | Só o titular (`auth.uid()`); nenhum identificador do cliente |

**Composição, não contrato novo (`web/lib/dashboard/value-showcase.ts`):** chamar os dois relatórios faria a leitura mais cara da página (acervo inteiro + todos os preços) **duas vezes**. O Dashboard lê uma vez e projeta R1-C e R1-F do mesmo inventário. Os testes conferem que o resultado é **idêntico** ao das funções dos relatórios (`getAcervoValueReport`, `getTopCardsReport`) e que o acervo e os preços são lidos uma única vez. No navegador: Dashboard e relatórios do Meu acervo mostraram o mesmo valor (R$ 16.903,40; 4.759 de 4.768 exemplares com preço) e as mesmas 3 primeiras posições (Mega Dragonite ex R$ 716,29; Mew ex R$ 353,71; Chandelure R$ 332,75).

**Aproximações de apresentação:** o bloco mostra a referência NM **unitária** (critério do ranking); quantidade de exemplares e "valor das cópias" ficam no relatório Top 10. Referência pelo preço geral da carta recebe um asterisco com nota; os sinais "desatualizada" e "referência internacional" do relatório **não** aparecem no bloco (estão no Top 10). Ranking provisório (preço parcial) é dito em nota. Cada carta abre o detalhe no Meu acervo (`?carta=`).

**Mudanças de layout e UX (decisões provisórias até a homologação):**
- Os três cartões de KPI viraram **uma faixa única** de vidro com divisórias (Acervo · Coleções ativas · Minha Pokédex), números menores; no celular cada indicador vira uma linha compacta (número à direita).
- O valor estimado e as 3 cartas formam **um painel** "Valor do acervo": número à esquerda, cartas à direita (empilhado em telas estreitas); as imagens são o contraponto visual aos números. As 3 imagens carregam de imediato (acima da dobra, pequenas, sem lazy).
- Ordem: indicadores rápidos primeiro, painel de valor depois (chega por último), oportunidades por fim.
- **Sem bloco escuro:** "Prontas para conquistar" passou a vidro com véu dourado; ações secundárias viraram links de texto; só "Revisar e conquistar" continua botão.
- "Mais perto do objetivo" em blocos lado a lado (quebram por largura disponível).
- Peso reduzido: títulos de bloco como rótulos discretos, sombras e bordas mais suaves, raio maior, borda/realce claro de vidro, título da página menor. Composição por largura do **container**, não da janela.
- Entrada discreta dos blocos (sobe 6 px, 420 ms, só `transform`/`opacity`), desligada com `prefers-reduced-motion`.

**Referência "Glassy Dashboard v4" (enviada pelo proprietário em 2026-12-03):** absorvidos a borda clara de vidro com realce interno, o raio maior, os números grandes "soltos" numa faixa e a entrada em cascata discreta. **Não** adotados: o fundo fotográfico (o vidro da referência é quase transparente e só fica legível sobre a foto desfocada — fora da Q-09), a escala de 80%, os desfoques animados (`filter: blur`, custosos) e o grande cartão escuro.

**Evidências (2026-12-03):**
- Testes: 1.540/1.540 PASS (3 novos em `lib/dashboard/value-showcase.test.ts`: equivalência com R1-C/R1-F, leitura única, falhas); typecheck PASS; ESLint dos arquivos do Dashboard sem achados; detector de design sem achados.
- Navegador (dados reais, servidor de **desenvolvimento**): 1920 escuro, 1366 claro e escuro, 768 claro e 375 claro, sem rolagem horizontal; clique numa carta abre o detalhe no Meu acervo.
- Desempenho (desenvolvimento, painel do navegador oculto, mediana de 5 após aquecimento, chegada no HTML transmitido): cabeçalho ~0,85 s; faixa de indicadores e "perto do objetivo" ~1,0 s; prontas ~1,6 s; painel de valor + cartas ~3,5 s. Os números absolutos desta sessão ficaram mais altos também no cabeçalho (+~0,4 s ante a medição do DASH-V1-01), o que aponta variação do ambiente; o intervalo cabeçalho→valor (~2,7 s) é da mesma ordem do anterior (~2,4 s). O bloco novo **não acrescenta leitura** ao banco. Produção, FCP/LCP: **pendentes**. Desempenho **não aprovado**.

**Limitações:** o painel de valor continua o mais lento (depende de leitura agregada nova — **DEPENDENTE**, fora da rodada); estados vazio/erro/provisório só pelo caminho de código e pelos testes; sinais "desatualizada"/"internacional" só no relatório.

**Depende de homologação visual:** faixa única de indicadores; painel conjunto valor + cartas e o tamanho das cartas; ordem (indicadores antes do valor); foco sem bloco escuro; entrada animada; navegação no topo (Q-01, ainda provisória).

## 16. Pesquisa de dashboard UX e evolução da Visão geral — DASH-V1-03 (2026-12-03)

**Estado:** IMPLEMENTADO e TESTADO localmente (servidor de desenvolvimento); **não publicado, não homologado**. Origem: avaliação do proprietário da versão DASH-V1-02 — (1) margens laterais excessivas em monitores largos; (2) "Prontas para conquistar" pertence ao Dashboard Pokédex; (3) pouca variedade de componentes analíticos.

### 16.1 Inventário de skills e recursos (pesquisa realizada em 2026-12-03)

| Recurso | Origem | Tipo | Uso nesta rodada |
|---|---|---|---|
| `mmkyu-frontend-experience` | Repositório (`.claude/skills/`) | Skill instalada | **Usada**: Foundation Stack (CSS antes de Motion; nenhuma dependência nova), Avoid List (sem efeitos decorativos), regra de aprovação de dependências |
| `impeccable` (craft-floor, operate, layout, visualize) | Repositório (`.claude/skills/`, idêntica à do plugin) | Skill instalada | **Usada**: modo Operate (densidade útil, estados, movimento só de estado), craft-floor (contraste, sem kicker/eyebrow, sem glass decorativo, sem sparkline/anel como enfeite), detector de antipadrões (sem achados). `visualize` não se aplica (gera comps por imagem) |
| ADR-033 (ECharts) | `docs/adr/` | Padrão normativo | **Aplicado**: ECharts é para visualização analítica/interativa; barras de participação e segmentadas simples ficam em CSS/SVG próprio — o que foi feito (sem custo de bundle) |
| STD-004 | `docs/standards/` | Padrão normativo | Consultado (Server Components por padrão; Client só nas folhas) |
| Plugins de dashboard no diretório de plugins da Anthropic (3 encontrados: *dashboard-layout / dashboard-review / data-display*; *dashboard-design / data-visualization / visualization-review*, baseado em Tufte, Few e Knaflic; *build-dashboard / create-viz*, voltado a SQL e warehouses) | Diretório oficial de plugins | Skill externa — **exige instalação** | **Não instalados** (sem autorização). Recomendação abaixo |
| Skills comunitárias de dashboard (registries como skills.sh / claudskills) | Terceiros, origem não verificada | Skill externa | **Não recomendadas** sem auditoria: conteúdo e manutenção não verificados |
| NN/g — *Glassmorphism: Definition and Best Practices* | nngroup.com | Guia de referência | Aplicado: translucidez moderada, preenchimento semiopaco atrás do texto, vidro para hierarquia e não como enfeite |
| Stephen Few — *Information Dashboard Design* / bullet graph | Perceptual Edge (via referências) | Guia de referência | Aplicado: reduzir pixels sem dado, o mais importante maior e no topo, barras em vez de mostradores, uma matiz em intensidades, evitar vermelho/verde |
| Apache ECharts — *Web Accessibility (aria, decal)* | echarts.apache.org | Documentação primária | Aplicado o princípio (cor + padrão, alternativa textual). Os gráficos desta rodada são CSS com `role="img"` e `aria-label` com os dados |
| Guias públicos de acessibilidade de dashboards (UK Analysis Function — WCAG 2.2 AA; Minnesota MNIT; Massachusetts) | Governos | Guia de referência | Aplicado: não depender só de cor, texto alternativo com os dados, ordem de foco lógica, reflow responsivo |

**Recomendação (PROPOSTO):** se o proprietário quiser uma skill especializada de dashboard, o candidato de menor risco é o plugin oficial baseado em Tufte/Few/Knaflic (só skills, sem servidor MCP). O plugin com *dashboard-layout/review* traz um servidor MCP opcional de terceiros (UXKIN), a avaliar antes. O voltado a SQL/warehouses não se aplica. Nenhum foi instalado.

### 16.2 Margens laterais — diagnóstico e solução

**Causa:** o próprio Dashboard limitava a largura a `max-width: 96rem` (1.536 px) com `margin: 0 auto`, somando padding lateral próprio ao `p-6` (24 px) do `<main>` do shell. Em 1920 sobravam ~140 px vazios de cada lado. O shell não tem `max-width`; nenhuma outra página foi tocada.

**Solução (local ao módulo):** sem coluna central; respiro lateral só o do shell (24 px); teto alto (160rem) contra linhas ilegíveis em monitores ultralargos. A grade passou a responder à **largura do container**, não da janela (a barra lateral global muda a largura útil): < 46rem uma coluna; 46–72rem valor | cartas; 72–100rem valor (5) | cartas (7) e Sets (7) | "perto do objetivo" (5); ≥ 100rem valor | cartas | Sets em três colunas e "perto do objetivo" em linha inteira. Os cartões não cresceram: as cartas têm teto de 8,25rem; o espaço vai para mais blocos lado a lado. Sem rolagem horizontal em 1920, 1366, 1024, 768 e 375.

### 16.3 "Prontas para conquistar"

Removida da Visão geral (decisão do proprietário). A leitura 5211 e `get_pokedex_generation_options` deixaram de ser chamadas pela Visão geral (menos duas RPCs por carregamento, sendo a 5211 a prévia mais pesada do bloco). Métrica, regra e a tela "Meu progresso" ficam **inalteradas**. Destino: **escopo do incremento funcional do Dashboard Pokédex** (PROPOSTO; não implementado). Nenhum outro card ocupou o lugar.

### 16.4 Matriz de visualizações

| Pergunta | Métrica | Fonte canônica | Visualização | Por quê | Limitações | Custo | Local | Estado |
|---|---|---|---|---|---|---|---|---|
| Quão confiável é o valor? | Exemplares por base de preço: variante · preço geral da carta · sem cotação | R1-C (`pricedCopies`, `fallbackCopies`, `unpricedCopies`) | Barra segmentada 100% + legenda com números | Parte-todo de 3 categorias; cor **e** padrão; números diretos | Conta exemplares, não valor | Zero (mesma leitura) | Valor estimado | IMPLEMENTADO |
| Onde está o valor? | Valor e participação por Card Set (5 maiores + outros) | R1-C (`sets`, centavos) | Barra empilhada de composição + ranking com barras relativas ao maior | Composição e comparação (3 maiores + outros); barra horizontal é mais precisa que rosca (Few) | Participação truncada (pode não somar 100%) | Zero (mesma leitura) | Onde está o valor | IMPLEMENTADO |
| Quanto o valor depende de poucas cartas? | Participação das cópias do Top 10 | R1-F (`topShare`, critério D) | Frase com número (sem gráfico) | Um único número; gráfico seria enfeite | Usa as cópias, não o unitário | Zero | Relatório Top 10 | Removido da Visão geral a pedido do proprietário |
| Quais são as cartas mais valiosas? | 3 primeiras do Top 10 | R1-F | Imagens das cartas (protagonistas), ampliáveis | A carta é o conteúdo | Unitário, não cópias; sinais de referência só no relatório | Zero | Cartas mais valiosas | IMPLEMENTADO |
| Quão completa está cada coleção? | % de posições satisfeitas por Set/Master Set ativo | `get_my_collections` | **Barras verticais em pílula** (trilho + preenchimento), do Set mais recente para o mais antigo (numeração do código), rótulo = código da coleção, destaque dourado na incompleta mais próxima da completude (maior %), rodapé com o nome e um selo "Faltam N cartas" | Pedido do proprietário com modelo de referência; comparação direta entre coleções | Ordem pela numeração do código (lançamento real do Set exigiria outra leitura); muitas coleções rolam dentro do gráfico | Já lido | Completude das coleções | IMPLEMENTADO (substitui "Mais perto do objetivo") |
| Como o valor evoluiu? | Valor diário | — | Linha (ECharts) | — | **Sem histórico patrimonial** (Q-03 não implementado) | Contrato novo | Dashboard Valor | PROPOSTO, DEPENDENTE |
| Quanto falta, em dinheiro, para completar? | Preço das faltantes | Leituras de faltantes + 3989 | Barra/ranking | — | Leitura por coleção, custo alto na Visão geral | Alto | Dashboard Coleções/Valor | PROPOSTO |
| Pokédex por geração | Conquistadas por geração | Leituras da Pokédex | Barras por geração | — | Escopo do Dashboard Pokédex | Médio | Dashboard Pokédex | PROPOSTO |

### 16.5 Composição e linguagem visual

- Patrimônio em **três blocos de tamanhos diferentes** da mesma leitura (valor + cobertura; cartas; Sets), cada um no seu `<Suspense>`.
- Valor estimado: o número no topo e "Referência NM de mercado"; a cobertura segmentada na base do bloco. Período das referências, "não é valor de venda" e as notas sobre preço geral/sem cotação saíram do bloco a pedido do proprietário (continuam no relatório Valor estimado total); fica só o aviso de leitura parcial, quando houver. Cobertura com uma casa decimal truncada ("99,8%"), mesma regra de participação do R1-C.
- Cartas (ajuste do proprietário, mesmo dia): sem sinais de referência nem nota de concentração no bloco; clique na carta **amplia** com o mesmo efeito das coleções e do Catálogo (`CardZoomTrigger`/`CardPreviewOverlay`, morph por View Transitions; zoom+fade sem suporte ou com reduced-motion), sem link para o detalhe do Meu acervo. Os sinais e a concentração continuam no relatório Top 10.
- Onde está o valor: uma matiz dourada em intensidades + "outros" neutro; cada Set abre o Meu acervo filtrado pelo Set.
- Títulos de seção visíveis removidos (rótulos em caixa alta funcionavam como "eyebrow"); a hierarquia fica nos títulos dos blocos. Para leitor de tela, as seções continuam com `h2`.
- Movimento: só a entrada já existente (transform/opacity, desligada com reduced-motion). Nada novo.
- **Completude das coleções** (pedido do proprietário, com modelo de referência; substitui "Mais perto do objetivo" e a ordenação provisória 7.2): uma barra por coleção ativa com objetivo, **do Set mais recente para o mais antigo** (pedido do proprietário: ME6, ME5.5, ME5.5CC, ME5, ME4, ME3, ME2.5, ME2, ME1 — pela numeração do código, Set principal antes do subconjunto; a leitura não traz a data de lançamento, a numeração é a aproximação; sem código no padrão → fim) ("ME1 M" se o mesmo código tiver Set e Master Set); preenchimento neutro (carvão no claro, claro no escuro), dourado só na incompleta de **maior percentual** (empate → menos faltantes); percentual no hover/foco e fixo no destaque; cada barra abre as faltantes; Pokédex e coleções livres ficam fora. No 1920 os quatro blocos (valor, cartas, Sets, completude) dividem uma linha; Sets e completude adaptam o conteúdo à própria largura.
- Altura dos quatro blocos do patrimônio/coleções reduzida (pedido do proprietário, 2026-12-04): "Onde está o valor" mostra só os **3** Card Sets mais valiosos (+ "outros"); cartas com teto de 6,5rem e nome em uma linha; gráfico de completude com 9rem de altura e barras 3% mais estreitas que a coluna (mais espaço entre elas); espaçamentos internos menores. Em 1920 a linha passou de 332 px para 276 px, com os quatro blocos entre 270 e 276 px de conteúdo (sem vão vertical).
- Palco de luz: cobre a área inteira do `<main>` do shell (antes ficava recortado no recuo de 24 px e criava uma "quebra" visível nas bordas lateral e superior — apontado pelo proprietário).

### 16.6 Evidências (2026-12-03)

- Testes: 1.543/1.543 PASS (3 novos em `lib/dashboard/value-insights.test.ts`); typecheck PASS; ESLint dos arquivos do Dashboard sem achados; detector de design sem achados.
- Navegador (dados reais, desenvolvimento): 1920 escuro e claro; 1366 escuro; 1024 claro; 768 claro; 375 claro — sem rolagem horizontal.
- Números conferidos com os relatórios do Meu acervo: valor R$ 16.903,40; cobertura 4.759 de 4.768 (99,8%); Sets (Celebração de 30 Anos R$ 3.198,41 / 18,9%; Heróis Excelsos R$ 2.579,28 / 15,2%; ...); Top 10 = 21,1% do valor (relatório: "21,1% do acervo cotado"). O clique num Set abre `?set=` no Meu acervo.
- Desempenho (desenvolvimento, mediana de 5 após aquecimento, chegada no HTML transmitido): cabeçalho ~0,70 s; indicadores e "perto do objetivo" ~0,86 s; patrimônio (valor, cartas, Sets) ~3,1 s. Na rodada anterior: 0,85 / 1,0 / 3,5 s. A diferença é **compatível** com a remoção da 5211, mas o ambiente de desenvolvimento varia entre sessões; **não declarado como ganho**. Produção, FCP/LCP: pendentes.
- Leitura redundante conhecida: a faixa "Acervo" chama a 5160 e a leitura patrimonial também (barata; mantida para a faixa não esperar os ~3 s do patrimônio).
- `npm run lint` e `npm run build` completos: pendentes na máquina do proprietário.

### 16.7 Questões abertas

- Homologar a grade fluida, os três blocos de patrimônio e a remoção dos rótulos de seção.
- Instalar (ou não) uma skill especializada de dashboard (16.1).
- Critério de "Mais perto do objetivo" (continua PROPOSTO).
- Leitura agregada mais rápida para o patrimônio (DEPENDENTE de contrato novo).

## 17. Dashboard Coleções — DASH-V1-04 (2026-12-04)

**Estado:** IMPLEMENTADO e TESTADO localmente (servidor de desenvolvimento) em `/?painel=colecoes`; **não publicado, não homologado**. A Visão geral fica como está (baseline provisório, APROVADO). Pokédex e Valor seguem "em construção".

**Papel:** camada de inteligência. A gestão continua na Collection: cada indicador leva à coleção, às faltantes ou a Minhas coleções; nada é editado, arquivado ou alocado aqui.

### 17.1 Contratos reutilizados (nenhum SQL novo, nenhum contrato alterado)

| Contrato | Uso | Custo |
|---|---|---|
| 5182 `get_my_collections` (R1) | Coleções próprias ativas, modalidade, posições satisfeitas/total (completude canônica — a mesma da Biblioteca), código do Set | A mesma leitura da Visão geral (`React.cache`, 1 por requisição) |
| 5182 com `p_include_archived` (`getMyArchivedCount`) | Quantidade de arquivadas | 1 leitura de uma linha (a contagem de ativas vem da leitura acima) |
| 5358 `get_my_collection_completion_history` (R2-F) + `parseCompletionHistory`/`buildCompletionReport` | Evolução e mudanças registradas, com as mesmas regras do relatório "Evolução da completude" (trechos por cobertura, lacuna nunca ligada, nada antes do 1º fechamento) | 1 por objetivo, no máximo 4 simultâneas, só no bloco de evolução. A 5358 confere o dono por `auth.uid()` (P0002 para alheia); os ids vêm da 5182 do próprio titular |

### 17.2 Matriz de indicadores

| Indicador | Pergunta | Fonte | População | Semântica | Visualização | Ação | Limitação | Prioridade | Estado |
|---|---|---|---|---|---|---|---|---|---|
| Progresso dos objetivos | Como estão meus objetivos no total? | 5182 | Ativas, Set e Master Set | Σ satisfeitas ÷ Σ total (posições, não cartas únicas nem exemplares) | Número-herói + barra | Minhas coleções | Pokédex e livre fora | Alta | IMPLEMENTADO |
| Coleções por modalidade | Quantas tenho e de que tipo? | 5182 | Ativas | Contagem por modalidade | Barra segmentada + legenda | — | Compartilhadas/participadas não entram (a 5182 lista as do titular) | Alta | IMPLEMENTADO |
| Faltam / Completas / Arquivadas | Quanto falta e quantas terminei? | 5182 | Ativas com objetivo; arquivadas à parte | Σ faltantes; objetivos com 0 faltando; contagem de arquivadas | Mini-indicadores | — | Arquivadas ficam fora dos demais indicadores | Alta | IMPLEMENTADO |
| Completude comparada | Como cada coleção está em relação às outras? | 5182 | Ativas, Set e Master Set | % e faltantes por coleção | Barras horizontais em pílula + seletor de ordem (recentes, % concluído, menos faltantes) com o critério escrito | Coleção (faltantes) | Ordem = uma dimensão; nenhuma é recomendação | Alta | IMPLEMENTADO |
| Onde estão as faltantes | Onde se concentram as pendências? | 5182 | Objetivos incompletos | Participação de cada coleção nas posições faltantes (4 maiores + outras) | Barra de composição + ranking | Coleção (faltantes) | Posições ≠ custo | Média | IMPLEMENTADO |
| Avanço acumulado | Estou avançando? | 5358 + 5182 | Objetivos com fechamento | Σ (satisfeitas no dia − satisfeitas no 1º fechamento da própria coleção); coleção nova entra com zero; mudança só de objetivo não conta | Linha em degraus com área (ECharts, ADR-033), ponto "agora" vazado | — | Desde 08/11/2026; fechamentos diários; lacuna interrompe | Alta | IMPLEMENTADO |
| Mudanças registradas | O que mudou e quando? | 5358 | Objetivos com fechamento | Diferenças entre fechamentos (+N posições; "obj." quando só o total mudou) | Lista com selo | Coleção | Últimas 6 | Média | IMPLEMENTADO |
| Faltantes por raridade/valor | Quanto custa completar? | 5169/5198 + 3989 por coleção | — | — | — | — | Leitura por coleção (até 5.000 posições cada) — cara na página inicial | Média | PROPOSTO (Dashboard Valor ou leitura agregada nova) |
| Exemplares disponíveis para conquistar | O que já posso adicionar? | Leitura das posições por coleção | — | — | — | — | Mesmo custo por coleção | Média | PROPOSTO |

### 17.3 Decisões visuais (provisórias até a homologação)

- Composição própria: panorama em faixa larga (três zonas: % herói, modalidades, mini-indicadores), depois comparação (7/12) ao lado das pendências (5/12), e a evolução em faixa larga (gráfico + mudanças à direita). Grade por largura do container; ≥ 72rem lado a lado, abaixo empilhado.
- Barras horizontais em pílula na comparação (mesma linguagem da completude da Visão geral); preenchimento neutro e dourado só na coleção completa.
- Seletor de ordenação com o critério sempre escrito abaixo da lista ("Menos cartas não significa menor custo").
- Evolução como **uma** série dourada (avanço acumulado): uma primeira versão com uma linha por coleção ficou ilegível (9 linhas entre 82% e 97%, poucas mudanças) e foi descartada antes da entrega.
- Tudo com texto além da cor: códigos, números, legenda, `aria-label` com os dados nas barras e no gráfico.

### 17.4 Estados

Sem coleções; sem objetivo (só Pokédex/livre); todas completas; leitura parcial (teto da Biblioteca); histórico ausente ("começa no primeiro fechamento… nada é estimado antes"); falha do histórico de uma coleção (a série segue sem ela e avisa); erro por bloco com "Tentar novamente". Cobertos por testes puros e pelo caminho de código; com dados reais só o estado com dados.

### 17.5 Evidências (2026-12-04)

- Testes: 1.549/1.549 PASS (6 novos em `lib/dashboard/collections-panel.test.ts`); typecheck PASS; ESLint dos arquivos do Dashboard sem achados; detector de design sem achados; `git diff --check` limpo.
- Valores conferidos com Minhas coleções: 11 coleções, 1.488 de 1.844 posições (80,6% no Dashboard; 80% na Biblioteca, que arredonda para inteiro), 0 completas. Avanço +11 desde 08/11 = soma das mudanças registradas (+5, +1, +3, +1, +1; a mudança de Reinado Delta foi só de objetivo, 236 → 238).
- Navegador: 1920 escuro, 1366 claro e escuro, 1024 escuro, 375 escuro; sem rolagem horizontal; ordenação por URL (`&ordem=`) e links verificados.
- Desempenho (desenvolvimento, mediana de 5 após aquecimento, chegada no HTML transmitido): cabeçalho ~0,61 s; comparação e faltantes ~0,82 s; panorama ~0,93 s; evolução ~1,08 s (página inteira ~1,08 s). Produção, FCP/LCP pendentes.
- `npm run lint`/`build` completos: pendentes na máquina do proprietário.

### 17.6 Pendências e decisões abertas

- Homologação visual do painel e das ordenações.
- Faltantes por raridade e custo para completar: exigem leitura por coleção ou agregada nova (decisão específica).
- Coleções compartilhadas/participadas: fora deste painel (a 5182 lista as do titular); definir se entram e como.
- Próximo incremento previsto (PROPOSTO): Dashboard Pokédex (inclui "Prontas para conquistar", §16.3) ou Valor.

## 18. Redesign dos blocos inferiores do painel Coleções — DASH-V1-04A (2026-12-04)

**Estado:** IMPLEMENTADO e TESTADO localmente; **não homologado**. Panorama dos objetivos **inalterado** (decisão do proprietário). Indicadores, leituras (5182, 5358) e regras **inalterados** — só a apresentação mudou.

**Diagnóstico da versão anterior (avaliação do proprietário):** três blocos seguidos de barras horizontais (completude, faltantes, mudanças), muitas linhas e divisórias internas (listas com separadores, borda entre gráfico e lista, grade tracejada no gráfico), contornos concorrentes e pouca variedade de forma.

**Alternativas avaliadas:**

| | A — Colunas + treemap + evolução anotada (ESCOLHIDA) | B — Pequenos múltiplos |
|---|---|---|
| Composição | Colunas verticais finas (completude), treemap (faltantes), linha em degraus com acontecimentos marcados no próprio gráfico | Grade 3×3 de mini-cartões por coleção (anel/medidor + números), barra 100% de faltantes, lista de mudanças |
| Leitura e comparação | Comparação direta numa mesma escala (0–100%); concentração lida pela área; eventos no tempo em que ocorreram | Cada coleção isolada; comparar exige ir e voltar entre cartões; anéis comparam por ângulo (menos preciso) |
| Densidade | Três formas diferentes, sem linhas de lista nem divisórias | Nove cartões = nove contornos (repete o problema) |
| Responsivo | Colunas com regra de celular (rótulos inclinados, só o percentual do destaque); treemap e linha escalam | Grade cai para 1–2 colunas e alonga muito a página |
| Acessibilidade | `aria-label` com os dados em cada gráfico + lista de links equivalente que aparece ao receber foco | Boa (texto em cada cartão), mas longa para leitor de tela |
| Riscos | Treemap mostra proporção, não ordem fina (valores absolutos no rótulo e no tooltip) | Anéis sugerem "medidor" decorativo (craft-floor) |
| Referências do proprietário | Próxima do modelo de barras em pílula já aprovado na Visão geral; superfícies limpas | Mais "cartões empilhados", que o proprietário já rejeitou |

**Implementado:**
- **Completude comparada** → colunas verticais (ECharts `BarChart`, ADR-033) com trilho de 100% ao fundo, percentual sobre cada coluna, código embaixo; dourado só na incompleta de maior percentual (mesma regra da Visão geral), com uma linha "Mais perto da completude…" no rodapé. Seletor de ordem levado ao cabeçalho do bloco. Rótulo **"Mais recentes" → "Set mais novo"** — o critério é a numeração do código do Set, não a data da coleção (texto do critério corrigido). Tooltip com nome, posições e faltantes; clique abre as faltantes.
- **Onde estão as faltantes** → treemap (ECharts `TreemapChart`): área proporcional às posições faltantes de cada coleção, todas as coleções (sem agrupar), uma matiz dourada em intensidades, código e quantidade no próprio bloco, participação no tooltip; clique abre as faltantes.
- **Evolução da completude** → número e legenda à esquerda (+N desde 08/11, última conquista, legenda: avanço registrado ●, alteração de objetivo ◇, agora ○, sem registro ▨), gráfico à direita **anotado**: cada fechamento com avanço vira um ponto dourado com "+N" acima; dia só com mudança de objetivo vira losango vazado; períodos sem registro (quando houver) ficam como faixa clara, nunca ligados; ponto "agora" vazado. Sem grade, sem eixo desenhado, dois rótulos no eixo Y. A lista de mudanças com separadores saiu; os mesmos acontecimentos estão no tooltip de cada marcador e na lista de links para leitor de tela/teclado.
- Sem listas com linhas nem divisórias internas nos três blocos.
- **Correções técnicas no wrapper compartilhado `MMKYUChart`** (aditivas): prop opcional `onClick`; `useChartTokens` lê as cores no próximo quadro — na troca de tema o gráfico ficava com as cores do tema anterior até recarregar (afetava também os gráficos de Pokédex e Preço por Carta). Gráficos novos com `animationDurationUpdate: 0` (só a entrada anima; evita o erro de interpolação do zrender).

**Evidências (2026-12-04):** 1.550/1.550 testes PASS (`dayEvents` novo); typecheck PASS; ESLint e detector sem achados; `git diff --check` limpo. Navegador: 1920 escuro e claro (troca de tema sem recarregar), 1366 escuro, 768 escuro (ordem % concluído), 375 escuro — sem rolagem horizontal; foco por teclado na lista de links equivalente; clique no treemap abre `?ver=faltam` da coleção; console sem erros de gráfico no carregamento atual. Valores iguais aos da versão anterior: 9 coleções, ME5.5 96,8% em destaque, faltantes 117/54/44/33…, total 356, +11 desde 08/11 (+6 em 14/11, +4 em 15/11, +1 em 28/11, obj. em 03/12).

**Limitações e pendências:** homologação visual; o treemap perde rótulos em blocos muito pequenos (valores no tooltip e na lista equivalente); com muitas coleções as colunas afinam (rótulos inclinados no estreito); `npm run lint`/`build` na máquina do proprietário.

## 19. Correção de regressões e blocos compactos — DASH-V1-04B (2026-12-04)

**Estado:** IMPLEMENTADO e TESTADO localmente; **não homologado**. Panorama dos objetivos e Visão geral **não tocados**. Indicadores, leituras (5182, 5358) e regras **inalterados**.

### 19.1 Erro "Cannot read properties of undefined (reading 'length')" — causa comprovada

- **Onde:** `zrender/lib/animation/Animator.js` → `interpolate1DArray`, chamado pelo ramo de **cor** (`isValueColor`, linha 375) de `Track.step`, dentro de `ECharts.setOption` disparado pelo `useEffect` do `MMKYUChart`.
- **Causa:** `readLiveTokens()` (`MMKYUChart`, desde a Fase 2 do ADR-033) montava as cores como `hsl(37 68% 58%)` (sintaxe de espaços do CSS). O parser de cores do zrender só entende a sintaxe com vírgulas: `parse("hsl(37 68% 58%)")` → `undefined` (conferido em Node contra o zrender 6.1.0 do projeto; teste em `lib/charts/hsl-token.test.ts`). A cor estática aparecia (o SVG repassa a string ao navegador), mas qualquer **transição animada de cor** (atualização da option quando os tokens chegam depois da montagem, troca de tema, ênfase) interpolava `undefined` e quebrava. Efeito colateral visível: transparências derivadas do token (`hsl(... / a)`) também não eram interpretadas — colunas pretas no tema escuro.
- **Por que apareceu agora:** o defeito é anterior (latente desde a Fase 2), mas só se manifesta com animação de cor; os gráficos novos do Dashboard (DASH-V1-04/04A) passaram a animar cores derivadas dos tokens. A mitigação do V1-04 (`animationDurationUpdate: 0`) escondia parte do caso, não a causa.
- **Correção (justificada, escopo mínimo no componente compartilhado):** `lib/charts/hsl-token.ts` — `zrenderHsl` converte o token para `hsl(37, 68%, 58%)` e `withAlpha` gera `hsla(…)`; `readLiveTokens` passa a usá-la. Os gráficos do Dashboard usam `withAlpha`.
- **"2 issues" do Next.js:** o indicador acumula erros da sessão de desenvolvimento (inclusive de versões anteriores do código, antes do recarregamento). Numa aba nova, com o código atual, nenhum erro foi registrado em: carregamento, troca de ordenação, troca de tema (2×), navegação Visão geral ↔ Coleções, redimensionamento (1100/1500/800/1366), hover real nas colunas, clique; nem na página de evolução da Pokédex e no Preço por Carta (com troca de tema). Um log não-erro do ECharts 6 sobre `grid.containLabel` vinha do gráfico anterior do Dashboard (removido) e continua existindo, **pré-existente**, em `price-history-chart.tsx` e `completion-history-chart.ts` (fora do escopo; registrado).
- **Componente compartilhado `MMKYUChart`** (consumidores: Dashboard, evolução da Pokédex, Preço por Carta, Evolução da completude da coleção): leitura de cores no formato do zrender (V1-04B), leitura no quadro seguinte à troca de tema e `onClick` opcional (V1-04A). Verificados no navegador: Dashboard, Pokédex (evolução) e Preço por Carta. **Não verificado no navegador:** o relatório "Evolução da completude" da coleção (sobreposição); coberto só pelos testes do núcleo.

### 19.2 Proposta de composição (aplicada)

| Bloco | Proporção (≥ 72rem) | Altura | Visualização | Por quê |
|---|---|---|---|---|
| Panorama | linha inteira | inalterado | inalterado | Aprovado |
| Completude comparada | 5/12 | ~300 px (gráfico 140 px) | Mini-colunas finas (≤ 14 px) numa escala 0–100% com trilho; só o destaque tem percentual escrito e dourado; demais valores no tooltip | Mantém as 9 comparáveis sem dominar a linha |
| Onde estão as faltantes | 3/12 | ~300 px | Número total + uma barra de composição + as 3 maiores (código, quantidade, participação) e "+ N coleções" | O treemap ocupava área demais para 9 valores; a pergunta é "onde se concentra", respondida pelas 3 maiores |
| Evolução da completude | 4/12 | ~300 px (gráfico 120 px) | Número "+11" e linha em degraus compacta, sem eixos/rótulos; marcadores de avanço (●), objetivo (◇) e agora (○); lacuna como faixa | Mesmo histórico, sem ocupar a largura da página |

Responsivo: 46–72rem → comparação em linha inteira, faltantes e evolução lado a lado; < 46rem → empilhados; no celular os códigos das colunas inclinam. Em 1920 e 1366 o painel inteiro cabe na tela, sem rolagem.

**Diferenças em relação ao V1-04A:** gráficos 140/120 px em vez de 230–250 px; três blocos numa linha em vez de dois mais uma faixa larga; treemap e lista de acontecimentos removidos (o detalhe fica no tooltip e na lista de links equivalente para teclado/leitor de tela).

### 19.3 Evidências (2026-12-04)

- Testes: 1.552/1.552 PASS (2 novos em `lib/charts/hsl-token.test.ts`); typecheck PASS; ESLint e detector sem achados; `git diff --check` limpo.
- Navegador (aba nova, servidor de desenvolvimento): 1920 escuro e claro (troca sem recarregar), 1366 escuro, 1024 claro, 768 claro, 375 claro — sem rolagem horizontal; console sem erros nos cenários de 19.1.
- Valores iguais aos anteriores: ME5.5 96,8% em destaque; faltantes 356 (ME6 117 · 32,8%, ME1 54 · 15,1%, ME2.5 44 · 12,3%, + 6 coleções 141); +11 desde 08/11.

**Pendências:** homologação visual; `npm run lint`/`build` na máquina do proprietário; verificar no navegador o relatório de evolução da coleção.

## 20. Avaliação de 10 visualizações de referência — DASH-V1-04C (2026-12-04)

**Estado:** avaliação PROPOSTA; itens classificados como "implementar agora" e "alternativa" IMPLEMENTADOS e TESTADOS localmente; **não homologado**. Panorama dos objetivos, Visão geral e os gráficos já existentes **preservados** (alternativas entram por troca de visualização, sem substituir a forma atual, que continua padrão). Nenhuma leitura nova: tudo deriva de 5182, `getMyArchivedCount` e 5358, já carregados pelo painel.

### 20.1 Matriz de avaliação

| # | Visualização | Pergunta analítica | Indicadores / contratos | Redundância | Custo de render / celular | Classificação | Justificativa |
|---|---|---|---|---|---|---|---|
| 01 | Bullet chart | Quanto falta para cada coleção chegar a 100%? | % por coleção (5182) | Média com as colunas (mesmos dados) | CSS puro, zero JS; lê bem a 375 px (linha por coleção) | **ALTERNATIVA** — "Barras" em Completude comparada | Mais legível que colunas para códigos longos e no celular; não substitui a forma aprovada |
| 02 | Treemap compacto | Onde se concentram as faltantes? | faltantes por coleção (5182) | Média com a lista das 3 maiores | ECharts (só ao ativar), 150 px fixos; rótulo some em blocos pequenos | **ALTERNATIVA** — "Mapa" em Onde estão as faltantes | Mostra todas as coleções de uma vez, em altura pequena (o problema do V1-04A era o tamanho, não a forma) |
| 03 | Step line | Estou avançando? | posições conquistadas (5358) | — | já existente | **JÁ IMPLEMENTADO** (preservado) | É a forma atual da Evolução da completude |
| 04 | Donut por modalidade | Como as coleções se dividem por modalidade? | contagem por política (5182) | **Alta**: a barra "Coleções ativas por modalidade" do Panorama já responde | — | **NÃO RECOMENDAR** | Duplicaria o Panorama aprovado (que não pode mudar); donut com 4 fatias pequenas lê pior que a barra |
| 05 | Radial progress | Qual coleção está mais perto de terminar? | maior % entre incompletas + faltantes (5182, mesma regra do destaque da Visão geral) | Baixa (o destaque existia só como cor) | SVG estático, um anel; cabe em 375 px | **IMPLEMENTAR AGORA** — "Mais perto da conclusão" | Transforma o destaque em meta concreta ("Faltam 5 cartas"); um único anel, sem anéis concêntricos |
| 06 | Calendar heatmap | Com que frequência eu avanço? | dias com conquista (5358, fechamentos por dia) | Baixa (a linha mostra quanto; o calendário, quando) | SVG/CSS estático, ~30 células | **IMPLEMENTAR AGORA** — "Ritmo de conquistas" | Distingue **sem avanço** (dia com fechamento, nada novo) de **sem registro** (lacuna ou sem fechamento ainda, hachurado) — nunca trata ausência de dado como inatividade |
| 07 | Colunas empilhadas por raridade | Que raridades faltam em cada coleção? | exigiria leitura de raridade por coleção (5169/5198 por coleção) | — | N leituras extras por painel | **ADIAR** | Custo de leitura por coleção não justificado no painel; precisa de contrato agregado próprio |
| 08 | Bullet financeiro | Quanto custa completar cada coleção? | exigiria custo das faltantes | — | — | **ADIAR** | Regras de custo das faltantes e cobertura de preço não homologadas; número de custo sem regra seria enganoso |
| 09 | Sankey | Como cartas fluem entre coleções/locais? | correspondência carta↔coleção↔local | — | Alto | **ADIAR** | Regras de correspondência não homologadas; alto risco de leitura errada; pouco ganho para o colecionador |
| 10 | Small multiples | Quando cada coleção avançou? | histórico por coleção (5358) | Média com a linha geral | SVG estático (paths), eixo X comum | **ALTERNATIVA** — "Por coleção" em Evolução | Só histórico real (trechos por cobertura, lacunas nunca ligadas); escala Y por coleção com faixa mínima de 2 p.p. para não exagerar variações pequenas |

### 20.2 Composição aplicada

- ≥ 72rem: Panorama (linha inteira, inalterado) → Mais perto da conclusão 3/12 · Completude comparada 5/12 · Onde estão as faltantes 4/12 → Evolução 7/12 · Ritmo de conquistas 5/12. Em 1920 o painel cabe sem rolagem.
- 46–72rem: radial e faltantes 5/12, comparação e evolução 7/12, calendário em linha inteira. < 46rem: empilhados.
- Troca de visualização (`ViewSwitch`, Client Component na folha): só a visualização ativa é montada (o gráfico alternativo não inicializa até ser pedido); botões com `aria-pressed`/`aria-controls`, foco visível; a escolha não é persistida (padrão sempre a forma aprovada). No celular (container < 30rem) o seletor sai do canto e entra no fluxo, alinhado à direita, para não sobrepor o título.
- Arquivos: `lib/dashboard/collections-visuals.ts` (+ 3 testes: calendário, estados "sem avanço"/"sem registro", sparklines), `components/dashboard/view-switch.tsx`, `MissingTreemap` em `collections-charts.tsx`, `BulletList`/`ClosestCard`/`SmallMultiples`/`CalendarCard` em `collections-panel.tsx`, estilos em `dashboard.module.css`. `MMKYUChart` e `hsl-token` não alterados nesta rodada.

### 20.3 Evidências (2026-12-04)

- Testes: 1.555/1.555 PASS; typecheck PASS; ESLint e detector sem achados; `git diff --check` limpo.
- Navegador (aba nova, servidor de desenvolvimento): 1920 escuro (sem rolagem; Barras/Mapa/Por coleção alternados), 1366 escuro e claro (troca de tema sem recarregar com as três alternativas ativas), 1024, 768 e 375 claro — sem rolagem horizontal; seletor sobreposto ao título em 375 encontrado e corrigido (rechecado); teclado: Tab/Shift+Tab entre os botões com foco visível, Enter alterna; console sem erros em todos os cenários; Visão geral (consumidor do `MMKYUChart`) recarregada sem erros.
- Valores: Mais perto — Celebração de 30 Anos (ME5.5, Master Set) 96,8%, faltam 5 cartas; 3 dias com conquista desde 08/11; demais valores iguais ao §19.3.

**Limitações:** a escolha de visualização volta ao padrão ao recarregar; no celular as abas de ordenação da comparação quebram em duas linhas (pré-existente, V1-04); `npm run lint`/`build` pendentes na máquina do proprietário.

**Decisões em aberto para o proprietário:** manter cada alternativa (Barras, Mapa, Por coleção) como opção, promover a padrão ou remover; aprovar o radial e o calendário; confirmar o adiamento de 07, 08 e 09 até haver contratos homologados.

## 21. Remoção de redundância e nova composição do painel Coleções — DASH-V1-04D (2026-12-04)

**Estado:** decisão do proprietário APROVADA; alteração IMPLEMENTADA e TESTADA localmente; **não homologada**. Panorama dos objetivos **não tocado**. Leituras (5182, arquivadas, 5358), regras de completude, `MMKYUChart` e a correção de cores HSL **inalterados**.

### 21.1 Avaliação do proprietário sobre o DASH-V1-04C

- O "Mais perto da conclusão" (radial, §20, item 05) **repetia** a informação da Completude comparada, onde ME5.5 — Celebração de 30 Anos já aparece destacada com 96,8% e comparável às demais. **Rejeitado por redundância**; a classificação "IMPLEMENTAR AGORA" do item 05 em §20.1 fica superada por esta decisão (o registro histórico do §20 não é reescrito).
- Formulado o princípio **DASH-UX-04 — Não redundância analítica** (§4.1).
- A proximidade da conclusão continua na Completude comparada: coluna/barra em dourado, percentual escrito no destaque e a nota "Mais perto: ME5.5 · 96,8%". Nenhum indicador substituto foi criado.

### 21.2 Alterações

- Removidos do painel: o cartão "Mais perto da conclusão" (`ClosestCard`), o anel SVG, a área `areaRadial` e os estilos `.radial*` exclusivos; importações que ficaram sem uso (`Target`, `missingText` neste arquivo — `missingText` segue usado pela Visão geral).
- Processamento eliminado: o cartão fazia uma leitura própria de `readCollectionsOverview` (deduplicada por `React.cache`, sem custo de rede extra) e montava um `<Suspense>` a mais; nenhuma regra ou leitura compartilhada foi tocada.
- Composição (ajuste do proprietário na mesma rodada, sobre a grade 2 × 2 inicialmente proposta): **três análises lado a lado e o calendário de ponta a ponta**:

| Linha | Conteúdo (≥ 72rem de container) |
|---|---|
| 1 | Panorama dos objetivos (linha inteira, inalterado) |
| 2 | Completude comparada (5/12) · Onde estão as faltantes (3/12) · Evolução da completude (4/12) |
| 3 | Ritmo de conquistas (linha inteira) |

  Entre 46 e 72rem: comparada (7/12) e faltantes (5/12) lado a lado; evolução e calendário em linha inteira. Abaixo de 46rem, todos empilhados. Nenhum gráfico foi ampliado para ocupar o espaço liberado.
- Ritmo de conquistas em linha inteira: em cartão largo, o número fica à esquerda e o calendário + legenda à direita, centralizados verticalmente na mesma faixa (o cartão não cresce e as células mantêm 1rem).
- Completude comparada (Colunas): colunas mais largas a pedido do proprietário — até 22 px (antes 14 px), 52% da faixa de cada coleção; trilho, destaque e rótulos inalterados.
- Textos removidos a pedido do proprietário: a nota de critério da ordem "Set mais novo" (a ordem pelo código do Set fica evidente no eixo; as notas das ordens "% concluído" e "Menos faltantes" permanecem) e a nota "Posições do objetivo; mais faltantes não significa maior custo." de Onde estão as faltantes. Na Lista das faltantes, linha muito discreta (1 px, 6% de opacidade do texto) entre os Card Sets.
- Completude comparada: linha discreta (1 px, 6% de opacidade) separando os rótulos do eixo da legenda; a legenda passa a trazer o nome da coleção além do código ("Mais perto: ME5.5 · Celebração de 30 Anos · 96,8%").
- Seletores de visualização em cartão estreito (< 22rem, celular): viram uma faixa de largura total logo abaixo do título, com botões de mesma largura; as ordenações da comparação ocupam a largura toda numa linha só. A partir de 22rem (inclusive cartões de ~450–520 px) o seletor fica no canto superior direito, sem sobrepor o título (substitui o limite anterior de 30rem, que deixava o seletor solto abaixo das ordenações).
- Completude comparada: ordenações renomeadas a pedido do proprietário — "Lançamento" (antes "Set mais novo"), "Avanço" (antes "% concluído"), "Faltantes" (antes "Menos faltantes"); critérios e `?ordem=` inalterados. Ordenação e seletor de forma na **mesma linha** (ordenação à esquerda, seletor à direita, em todas as larguras, inclusive celular); "Colunas" e "Barras" viraram ícones (gráfico de colunas / de barras) com nome acessível (`aria-label` e dica). Os seletores de Faltantes e Evolução continuam com texto.
- Completude comparada em Barras: no máximo **5 linhas visíveis**, as demais por rolagem vertical (linha fixa de 1,5rem, barra de rolagem fina); a alternativa não aumenta mais a altura da linha nem abre vazio nos blocos vizinhos (1920: 274 px em Barras × 282 px em Colunas).
- Onde estão as faltantes (Lista): **5 maiores** coleções em vez de 3 (pedido do proprietário), com 5 intensidades de dourado na barra de composição e "+ N coleções" para o resto. Valores atuais: ME6 117 · ME1 54 · ME2.5 44 · ME2 33 · ME3 30 · + 4 coleções 78 (21,9%). A linha ficou um pouco mais alta (1920: 290 px; 1366: 331 px) e continua cabendo sem rolagem em 1920.
- Onde estão as faltantes: "Lista" e "Mapa" viraram ícones (lista / mosaico) com nome acessível.
- Mapa das faltantes revisado (pedido do proprietário): o ECharts desenhava sob cada bloco um fundo na cor da borda (padrão branco), que aparecia através dos blocos e nos vãos — borda e raiz agora transparentes, os vãos mostram o próprio cartão. Blocos em dourado translúcido proporcional à raiz quadrada das faltantes (menores quase no tom da superfície, maior em dourado cheio), texto do tema nos blocos claros e escuro fixo nos fortes; rótulos truncados quando o bloco é estreito; altura 176 px. Conferido nos dois temas, sem nenhum preenchimento branco.
- **Ritmo de conquistas — todas as coleções com histórico (pedido do proprietário):** o calendário une Set/Master Set (5358, já lida pela Evolução) e **Pokédex** (5401 `get_my_pokedex_progress_history`, contrato homologado da P8-H; uma leitura por coleção de Pokédex própria e ativa vinda da 5182, até 4 simultâneas). Nenhuma SQL nova. Regras: na Pokédex, conquista entre dois fechamentos = variação das espécies conquistadas nas gerações que estavam no objetivo nos dois (a "Variação nas gerações mantidas" da P8-H); geração incluída/removida é mudança de objetivo; mudança da regra de cálculo não compara (o dia não conta). Dia registrado = coberto por qualquer coleção; conquista do dia = soma das variações positivas de cada fonte. Coleções Livres não têm histórico gravado e não entram (nada estimado). Falha parcial de leitura mostra a nota "Parte do histórico não pôde ser lida agora." Resultado atual: 6 dias com conquista desde 08/11 (14/11 +6, 15/11 +4, 28/11 +1 de Sets; 01/12 +19, 02/12 +43, 03/12 +59 da Pokédex). A "Evolução da completude" (+11) continua só de Sets/Master Sets.
- Mapa das faltantes: o nó raiz do treemap (vãos entre os blocos) também dispara o tooltip e não tem `code`; o formatador quebrava ("Cannot read properties of undefined (reading 'replace')"). Tooltip e rótulo agora ignoram nós sem coleção; varredura de 231 pontos sobre o mapa sem erro.
- Ritmo de conquistas: abaixo de "N dias com conquista desde …", o total do período — "132 posições conquistadas no período" (soma das posições de Set/Master Set e das espécies da Pokédex nos dias com conquista: 6 + 4 + 1 + 19 + 43 + 59). Em "posições", não "cartas": uma mesma carta pode preencher uma posição de Set e uma espécie de Pokédex e seria contada duas vezes como carta.
- Visão geral — "Completude das coleções" (pedido do proprietário, ajuste pontual no baseline aprovado): colunas com a mesma largura das da Completude comparada do painel Coleções — 52% da faixa de cada coleção, no máximo 22 px, barra preenchendo o trilho (substitui a largura anterior "3% mais estreita" de até 2,75rem com recuo interno). Medido: 22 px em 1920 e 1366; 15 px em 375, sem rolagem.
- **Evolução da completude — nova proposta visual (pedido do proprietário):** área em degraus ancorada na base com eixo de base discreto e só as datas das pontas (início do acompanhamento e hoje); cada conquista anotada no próprio gráfico com o ganho ("+6", "+4", "+1", sem sobreposição); o trecho do último fechamento até "agora" passou a ser tracejado e ligado ao ponto atual (antes o ponto ficava solto) — continua distinto de fechamento; legenda de símbolos (● ◇ ○) trocada por uma só chave do tracejado ("desde o último fechamento"); gráfico 150 px (antes 120), ocupando o cartão sem vazio. Regras, dados e tooltips inalterados (marcação de objetivo ◇ e faixa de lacuna mantidas). Conferido em 1920/640/375, claro e escuro, varredura de tooltip sem erro.
- **Evolução da completude — todas as coleções com histórico (pedido do proprietário):** a série geral, os pequenos múltiplos ("Por coleção") e as anotações passam a incluir as coleções de **Pokédex** (5401, contrato homologado da P8-H; uma leitura por coleção de Pokédex própria e ativa da 5182; sem SQL nova), além de Set/Master Set (5358). Regra da Pokédex (`pokedexEvolution`): avanço = variação das espécies nas gerações mantidas no objetivo entre dois fechamentos; geração incluída/removida = mudança de objetivo (não é avanço); mudança da regra de cálculo não compara; "agora" = último fechamento + diferença lida agora (5182) quando o objetivo não mudou desde ele. Coleções Livres não têm histórico gravado e não entram. O "Ritmo de conquistas" passou a ler o mesmo modelo (uma só leitura da 5401 por requisição). Valores atuais: **+164 desde 08/11** = 132 em fechamentos (Sets +11; Pokédex +121) + 32 da Pokédex desde o último fechamento (03/12 → agora); por coleção: ME5.5 +5, ME4 +3, ME1 +2, ME2.5 +1, Pokédex +153.
- Ritmo de conquistas: legenda logo abaixo do número ("N dias com conquista desde …"), em linha; calendário à direita (em cartão estreito, abaixo). Legenda em lista (`<ul>`) rotulada.
- Preservados: Colunas (padrão) e Barras; as três ordenações; Lista (padrão) e Mapa; Geral (padrão) e Por coleção; a semântica conquista / sem avanço / sem registro.

### 21.3 Evidências (2026-12-04)

- Testes 1.555/1.555 PASS; typecheck PASS; ESLint e detector sem achados; `git diff --check` limpo.
- Navegador (aba nova, servidor de desenvolvimento; sessão refeita pelo proprietário), composição final: 1920 claro e escuro — painel inteiro sem rolagem; linha 2 com 747/442/594 px (301 px de altura; 373 px com Barras/Mapa/Por coleção ativos), calendário 1815 × 194 px; 1366 (510/300/405, calendário 1246); 1024 (comparada 522 · faltantes 369; evolução e calendário em linha inteira); 768 e 375 empilhados — sem rolagem horizontal em nenhuma largura; seletores sem sobreposição aos títulos; troca de tema sem recarregar com as alternativas ativas; teclado (Tab até "Mapa", Enter ativa, foco visível); console sem erros; Visão geral recarregada sem erros.
- O radial não aparece mais ("Mais perto da conclusão" ausente do texto da página); valores iguais aos anteriores: 80,6%, "Mais perto: ME5.5 · 96,8%", 356 faltantes, +11 desde 08/11, 3 dias com conquista desde 08/11.
- Os erros "reading 'length'"/"reading 'run'" vistos numa aba antiga vinham de carregamentos anteriores (marcados como tal pelo console) e não se reproduziram na aba nova.

**Pendências:** homologação visual; `npm run lint`/`build` na máquina do proprietário. A escolha de visualização volta ao padrão ao recarregar (por desenho, §20.2).

## 22. Dashboard Acervo — descoberta funcional e primeiro incremento — DASH-V1-05 (2026-12-04)

**Estado:** DASH-08 APROVADO; matriz de indicadores PROPOSTA; primeiro incremento IMPLEMENTADO e TESTADO localmente; **não homologado**. Nenhuma SQL, RPC, migration ou alteração em módulo operacional; nenhuma escrita no LIVE (só consultas de leitura de conferência pelo conector).

### 22.1 Visão e objetivo

Perspectiva analítica sobre as **cartas físicas** do titular: quantos exemplares, como se distribuem, onde estão, quanto está em coleções, em que condição. Não é uma segunda interface de gestão — cada bloco leva ao Meu acervo (filtros reais) ou a Meus locais; nada é editado no Dashboard. Navegação: aba "Acervo" entre Visão geral e Coleções (`/?painel=acervo`).

### 22.2 Unidades e regras canônicas (nunca sinônimos)

- **Exemplar** = `physical_card` (unidade principal de todas as contagens).
- **Item / "diferente"** = grupo variante + idioma (o "diferentes" do Meu acervo, 5160 `distinct_items`).
- **Variante** = `card_variant` (normal, reverse…), independente do idioma.
- **Repetidos** = exemplares além do primeiro de cada item (5160 `duplicate_copies`).
- **Em coleção** = exemplar com alocação; `collection_allocation` é UNIQUE por exemplar (um exemplar em no máximo uma coleção) → nenhuma referência somada duas vezes. **Fora de coleção ≠ disponível para um objetivo** (depende da carta e da coleção; não afirmado).
- **Localizado** = exemplar com local (5219). Capacidade e ocupação não são calculadas aqui (só existem no relatório de fichários, D7 §4t).
- **Condição** = condição **declarada** do exemplar (padrão NM, V1-16); composição, nunca perda, defeito ou recomendação; nunca substituída por preço.

### 22.3 Fontes homologadas usadas (somente leitura, sessão do titular)

| Fonte | Uso | Custo observado |
|---|---|---|
| 5160 `get_my_inventory_summary` | exemplares, diferentes, Card Sets, repetidos | 1 chamada |
| 5159 `get_my_inventory_items` (todas as páginas, `SET_NUMBER`, sem filtro) — a leitura comum dos relatórios por Card Set (`readInventoryItems`) | composição por Card Set, idioma, raridade, variantes, exemplares por item | ≈ 21 páginas de 96 (6 simultâneas), `React.cache` por requisição |
| 5159 com `p_without_collection = true`, `p_limit = 1` (o filtro "Sem coleção" do Meu acervo) | exemplares fora de coleção (`total_copies` agregado no banco) | 1 chamada |
| 5219 `get_my_storage_locations` + `get_my_storage_summary` | cobertura de localização, tipos, locais com mais exemplares | 2 chamadas |
| 5355 `get_rarity_catalog` | nomes e ordem das raridades (agrupamento por código) | 1 chamada |
| `physical_card` sob a RLS `physical_card_select_own` — o mesmo caminho do resumo de condições do Meu acervo (V1-16 UX-C) | contagem dos NM (`head`) + só `condition_code` dos não-NM (contagem exata, teto 5.000) | 2 chamadas; nenhum id de exemplar sai do banco |

Conferências: Σ exemplares dos itens = 5160 e nº de itens = `distinct_items` (senão "Leitura parcial"); Σ locais = com local e nº de locais = resumo 5219 (senão "Distribuição parcial"); Σ condições = total (senão "parcial"). Nunca ajustado.

### 22.4 Matriz de indicadores

| # | Indicador | Pergunta | Fonte / definição | Visualização | Destino | Limitações | Classificação |
|---|---|---|---|---|---|---|---|
| A1 | Exemplares físicos | Quantas cartas físicas possuo? | 5160 `total_copies` | número-herói | Meu acervo | — | **IMPLEMENTAR AGORA** |
| A2 | Diferentes (variante + idioma) e variantes | Quantas cartas diferentes? | 5160 `distinct_items`; variantes = Σ distintos `card_variant_id` dos itens | mini-indicador | — | "carta" (independente de variante) não tem leitura agregada própria | **IMPLEMENTAR AGORA** |
| A3 | Card Sets representados | Quantas edições? | 5160 `distinct_sets` | texto do herói | — | — | **IMPLEMENTAR AGORA** |
| A4 | Repetidos | Quanto excedente tenho? | 5160 `duplicate_copies` | mini-indicador | — | — | **IMPLEMENTAR AGORA** |
| A5 | Idiomas | Em que idiomas? | itens 5159 por idioma | mini-indicador (idioma principal + %) | — | com 2 idiomas (99,6% pt-BR) um gráfico próprio seria redundante (DASH-UX-04) | **IMPLEMENTAR AGORA** (compacto) |
| B1 | Uso nas coleções | Quanto do acervo está em coleções? | em coleção = total − fora de coleção (5159 `p_without_collection`) | barra segmentada | Meu acervo `?colecao=sem` | exemplar alocado em coleção compartilhada de outro titular segue a regra da 5159 | **IMPLEMENTAR AGORA** |
| B2 | Disponível para objetivos | Posso usar este exemplar numa coleção que precisa dele? | exigiria cruzar fora de coleção × faltantes por carta | — | — | sem leitura agregada; risco de afirmar disponibilidade sem regra | **DEPENDENTE DE NOVA LEITURA** |
| C1 | Concentração por Card Set | Onde está o acervo? | Σ exemplares dos itens por Set | treemap compacto | Meu acervo `?set=` | Sets pequenos sem rótulo (tooltip e lista acessível) | **IMPLEMENTAR AGORA** |
| C2 | Raridade | Que raridades predominam? | por `rarity_code` (nomes da 5355), 5 maiores + "N outras" + sem raridade/não identificada | barra segmentada + lista curta | — | catálogo indisponível → bloco não mostra códigos | **IMPLEMENTAR AGORA** |
| C3 | Exemplares por carta | Quantas cartas têm cópias extras? | itens por nº de exemplares (1, 2, 3, 4, 5+); Σ extra = repetidos | colunas compactas (histograma) | — | — | **IMPLEMENTAR AGORA** |
| C4 | Categoria (Pokémon/Treinador/Energia) | Qual o perfil do acervo? | não vem na 5159 | — | — | exigiria leitura nova | **DEPENDENTE DE NOVA LEITURA** |
| C5 | Variante especial (reverse, etc.) | Quanto do acervo é variante não padrão? | `is_default_variant`/rótulo existem na 5159 | — | — | vocabulário de variantes sem taxonomia de exibição aprovada para o Dashboard | **DEPENDENTE DE DECISÃO FUNCIONAL** |
| D1 | Cobertura de localização | Quanto tem local conhecido? | 5219 com local ÷ total | número + barra por tipo | Meus locais; `?local=sem` | — | **IMPLEMENTAR AGORA** |
| D2 | Locais com mais exemplares | Onde se concentram? | 5219 `card_count`, 4 maiores + "N locais" | blocos (tiles) | Meu acervo `?local=<id>` | sem capacidade | **IMPLEMENTAR AGORA** |
| D3 | Capacidade / ocupação de fichários | Quanto espaço resta? | só no relatório D7 §4t | — | — | não cadastrada para caixas/ETB; não inventar | **ADIAR** (relatório já existe) |
| E1 | Conservação | Em que condição está o acervo? | condição declarada por exemplar | número (% NM) + barra + chips | — | condição é declarada, não avaliada | **IMPLEMENTAR AGORA** |
| E2 | "Cartas em risco" / recomendação de venda ou descarte por condição | — | — | — | — | interpretação automática proibida (condição ≠ problema) | **NÃO RECOMENDAR** |
| F1 | Evolução do acervo no tempo (cadastros por dia) | Como o acervo cresceu? | `physical_card.created_at` (sem leitura agregada; excluídos não deixam rastro) | — | — | ver §21 e a resposta de 2026-12-04 | **DEPENDENTE DE NOVA LEITURA** |
| F2 | Valor do acervo | Quanto vale? | R1-C | — | — | pertence ao Dashboard Valor e à Visão geral | **NÃO RECOMENDAR aqui** (redundância) |

### 22.5 Composição implementada

- **Faixa 1 — Panorama do acervo** (linha inteira): 4.798 exemplares em 53 Card Sets; "Uso nas coleções" 44,9% (2.156 em coleções · 2.642 fora, com link para o filtro); Diferentes 1.953 (1.941 variantes) · Repetidos 2.845 · Idiomas 2 (Português 99,6%). Identidade própria (posse e uso), sem copiar o Panorama dos objetivos.
- **Faixa 2 — Composição** (≥ 72rem: 6 · 3 · 3): "Onde está o acervo" (treemap compacto 176 px por Card Set, ME4 14,8%; clique abre o Meu acervo filtrado); "Raridade" (50,9% Comum, barra segmentada + 5 maiores + "10 outras"); "Exemplares por carta" (924 cartas diferentes com 2+ exemplares; colunas 1×–5+ com a largura das colunas do painel Coleções).
- **Faixa 3 — Organização e conservação** (7 · 5): "Organização física" (98,9% com local; tipos Fichário físico 2.215 · ETB 1.959 · Caixa 573 · Sem local 51; 4 locais com mais exemplares em blocos com link; "+ 13 locais"); "Conservação" (97,8% NM; SP 44 · MP 15 · HP 20 · DM 28; "Condição declarada, não uma avaliação").
- 46–72rem: Sets 7 · raridade 5; exemplares por carta em linha inteira; organização 7 · conservação 5. < 46rem: empilhados. Navegação com cinco abas: no celular, numa linha de colunas iguais.
- Arquivos: `lib/dashboard/acervo-panel.ts` (+ 6 testes), `lib/dashboard/acervo-queries.ts`, `components/dashboard/acervo-panel.tsx`, `components/dashboard/acervo-charts.tsx` (treemap), aba e roteamento em `overview.ts`/`dashboard-view.tsx`, estilos em `dashboard.module.css`. `MMKYUChart` não alterado.

### 22.6 Diagnóstico — Coleções: Panorama × Evolução (fora do escopo do Acervo, nada alterado)

> **Resolvido por DASH-COL-01 (2026-12-04, §24.1):** a abrangência maior da Evolução (todas as modalidades com histórico, inclusive Pokédex) foi decisão funcional expressa do proprietário — diferença **intencional**, não defeito. O bloco passou a se chamar "Evolução das Conquistas". O diagnóstico abaixo fica como registro histórico.

- **Panorama dos objetivos** (1.488 de 1.844 posições): população = objetivos de **Set e Master Set** ativos (9), completude canônica agora (5182).
- **Evolução da completude** (+164 desde 08/11): desde o ajuste de 2026-12-04 (§21.2, pedido do proprietário) a população é **Set/Master Set + Pokédex** (histórico 5358 + 5401), e o número é **avanço acumulado**, não completude: +11 dos Sets + 153 da Pokédex (121 em fechamentos + 32 desde o último fechamento).
- **Divergência semântica real:** os dois blocos ficam lado a lado na mesma página e falam de "posições", mas medem populações diferentes (o Panorama não inclui a Pokédex; a Evolução inclui) e grandezas diferentes (estado × variação). Os números não se contradizem matematicamente, mas um leitor pode supor que os +164 pertencem às 1.844 posições do Panorama.
- **Impacto:** risco de interpretação, não de dado errado. **Decisão em aberto para o proprietário:** (a) manter e explicitar a população na Evolução ("todas as coleções com histórico, inclusive Pokédex"); (b) separar Pokédex da Evolução de Coleções (levando-a ao Dashboard Pokédex); ou (c) incluir a Pokédex também no Panorama. Nenhuma alteração feita nesta rodada.

### 22.7 Evidências (2026-12-04)

- Testes 1.562/1.562 PASS (6 novos do Acervo; teste de navegação atualizado para cinco painéis); typecheck PASS; ESLint e detector sem achados; `git diff --check` limpo.
- **Comparação com o Meu acervo:** exemplares 4.798, diferentes 1.953, Sets 53, repetidas 2.845 — iguais aos indicadores do Meu acervo; Meus locais: 98,9%, 4.747 com local, 51 sem localização, 18 locais, Fichário físico 2.215, Caixa 573 — iguais. Fora de coleção 2.642 = 4.798 − 2.156 alocados (conferido por leitura no LIVE); condições NM 4.691 · LP 44 · MP 15 · HP 20 · DMG 28 (conferidas por leitura no LIVE).
- Navegador (servidor de desenvolvimento): 1920 claro e escuro (painel inteiro sem rolagem), 1366 escuro, 1024 e 768 claro, 375 claro (cinco abas numa linha) — sem rolagem horizontal; links conferidos (`?colecao=sem`, `?local=sem`, `?local=<id>`, `?set=`); foco de teclado nos links; varredura de tooltip do treemap sem erro; console sem erros.
- **Performance:** resposta completa da página ≈ 5 s no servidor de desenvolvimento (sem medição de produção — não declarada homologada); custo dominado pelas ≈ 21 páginas da 5159, já usadas pelos relatórios; cada bloco carrega em `<Suspense>` próprio.

### 22.8 Limitações e pendências

- Perfis sem dados reais (acervo vazio, sem locais, um idioma) cobertos por estados vazios e testes isolados, não por registros no LIVE.
- Acima de 5.000 itens (variante + idioma) a leitura dos itens fica incompleta (teto dos relatórios) e o Panorama mostra "Leitura parcial".
- `npm run lint`/`build` na máquina do proprietário; homologação visual e funcional.
- **Questões abertas:** B2 (disponível para objetivos) e C4 (categoria) dependem de leitura nova; C5 (variantes especiais) depende de decisão funcional; F1 (evolução do acervo) depende de leitura nova; divergência §22.6 (resolvida depois por DASH-COL-01, §24.1).

## 23. Refinamento visual premium do Dashboard Acervo — DASH-V1-05A (2026-12-04)

**Estado:** GO do proprietário para refinamento visual controlado (APROVADO); alterações IMPLEMENTADAS e TESTADAS localmente; **não homologadas**. Mesmos indicadores, populações, fontes e números do §22 — só apresentação. Nenhuma SQL, leitura nova ou alteração em componente compartilhado (`MMKYUChart`, `ViewSwitch` e o Design System global inalterados).

### 23.1 Avaliação da primeira versão (proprietário)

Base funcional e visual satisfatória; melhorar hierarquia dos indicadores, proporções, a distribuição por Card Set (treemap fragmentado em dezenas de retângulos), a identidade das repetições, a densidade da organização física, a apresentação de raridade e conservação e o tratamento de superfícies.

### 23.2 Alternativas avaliadas

| Componente | Alternativas | Escolha |
|---|---|---|
| Distribuição por Card Set | (a) manter o treemap com todos os 53 Sets; (b) treemap com 11 maiores + bloco "+N"; (c) **destaques**: faixa proporcional com todos os Sets (5 maiores + restante somado) e ranking editorial dos 5 maiores + linha "+48 outros Card Sets" | **(c) como padrão** e **(b) como alternativa "Mapa"** (seletor por ícone). Áreas verdadeiras; nenhum Set omitido (lista acessível completa e o restante somado) |
| Exemplares por carta | colunas atuais; barras horizontais; colunas refinadas | **Colunas refinadas**: gradiente dourado nas faixas com repetição, "1×" neutro, % das cartas diferentes sob cada rótulo, dica com nº de cartas, % e exemplares além do 1º |
| Organização física | cartões internos (atual); três colunas sem cartões | **Três colunas sem cartões internos**: cobertura + ação "51 exemplares sem local" (destino existente `?local=sem`); tipos com ícone discreto (fichário, ETB, caixa) e nº de locais; ranking dos 4 maiores locais em linhas |
| Raridade | barra + lista com divisórias (atual); rosca; barra + legenda-chave compacta | **Barra + legenda-chave** sem divisórias, número e %. Ajuste do proprietário na mesma rodada: **todas as raridades listadas, sem agrupar em "outras"** — 7 linhas visíveis e as demais por rolagem interna fina (lista focável pelo teclado; o cartão não cresce). Rosca descartada (15 categorias) |
| Conservação | número grande + chips (atual); legenda-chave | **Número compacto + barra + legenda com sigla, nome e tradução entre parênteses** (pedido do proprietário: NM Near Mint (Praticamente nova), SP Slightly Played (Levemente jogada), MP Moderately Played (Moderadamente jogada), HP Heavily Played (Muito jogada), DM Damaged (Danificada); M Mint (Perfeita)), "Condição declarada no cadastro, não uma avaliação ou certificação". As traduções ficam locais ao Dashboard; promovê-las ao vocabulário canônico (`card-condition.ts`, V1-16) é **decisão em aberto** |

### 23.3 Composição e hierarquia (três níveis)

- **Nível 1 — Panorama** (preservado integralmente: métricas, semântica, fontes e estrutura).
- **Nível 2 — análises centrais** (`cardTier2`: brilho dourado muito discreto no topo, sombra um grau acima): Onde está o acervo, Exemplares por carta, Organização física.
- **Nível 3 — complementares** (`cardTier3`: vidro mais leve, sombra mínima, número compacto): Raridade, Conservação.
- Grade ≥ 72rem: **Card Set 4 · Exemplares por carta 4 · Raridade 4** (larguras iguais — ajuste do proprietário na mesma rodada, sobre a proposta inicial 5 · 4 · 3) **/ Organização 8 · Conservação 4**. Medido: 594 × 3 em 1920; 405 × 3 em 1366; sem elemento saindo dos cartões. 46–72rem: 6 · 6 / Raridade 6 · Conservação 6 / Organização 12 (a conservação sobe ao lado da raridade para não deixar vazio ao lado da organização). < 46rem: empilhados.
- Efeitos só locais ao painel (sem desfoques novos, sem animação contínua, sem fotografia).

- Organização física: colunas de tipos e de locais com recuo de 24 px em relação à divisória (pedido do proprietário; o recuo existia, mas era anulado pela regra base da lista).

- Navegação do Dashboard (todas as abas, ajuste do proprietário): a aba ativa deixa o dourado sólido e passa a **vidro dourado** — dourado translúcido em degradê, desfoque, contorno fino e brilho no topo; texto em `--primary-ink` no tema claro e `--foreground` no escuro (contraste preservado).

- Organização física (pedido do proprietário): a lista mostra **todos os locais com exemplares** (17; Σ 4.747 = com local), 5 visíveis e os demais por rolagem interna fina (focável pelo teclado; o cartão não cresce, 259 px em 1920); a linha "+ N locais" saiu. Conservação: nome com tradução quebra linha em cartão estreito, nunca cortado.

### 23.4 Ajuste de integridade encontrado na revisão

Raridade: dois códigos com o mesmo nome ("Comum") apareciam como duas linhas "Comum". Agora seguem a regra da R1-H — códigos diferentes nunca se mesclam e, quando o nome se repete, ganham o código ("Comum · COMMON"). Teste novo.

### 23.5 Evidências (2026-12-04)

- Testes 1.564/1.564 PASS (2 novos: destaques por Card Set e nomes de raridade repetidos); typecheck PASS; ESLint e detector sem achados; `git diff --check` limpo.
- Números antes/depois iguais: 4.798 exemplares; 2.156/2.642; 1.953 diferentes; 2.845 repetidos; ME4 710 (14,8%) … top 5 = 67,5%, +48 Sets 1.558; 924 cartas com 2+ (47,3%) e 1.029/327/175/130/292; Comum 2.442 (50,9%) …; 98,9% com local, Fichário físico 2.215, ETB 1.959, Caixa 573, 51 sem local; NM 4.691 (97,8%), SP 44, MP 15, HP 20, DM 28.
- Navegador: 1920 claro (painel inteiro sem rolagem), 1440 claro e escuro (antes/depois), 1366, 1024 claro e escuro, 768, 375 — sem rolagem horizontal e sem elemento saindo dos cartões; "Ver as 10 outras" abre sobreposto sem alterar a altura da linha (325 → 325); alternativa "Mapa" com varredura de tooltip sem erro; teclado: seletor por ícone, linhas do ranking com foco visível e destino real (`?set=`), `<details>` abre com Enter; console sem erros.
- Performance: mesmas leituras e mesmo custo do §22.7 (o treemap só monta quando "Mapa" é escolhido).

**Pendências:** homologação visual do proprietário; `npm run lint`/`build` na máquina do proprietário.

## 24. Checkpoint da Etapa 3 — DASH-V1-CHECKPOINT-01 (2026-12-04)

**Natureza:** consolidação documental e fechamento técnico possível dos incrementos DASH-V1-01 → DASH-V1-05A, antes do Dashboard Pokédex. Nenhuma funcionalidade nova, SQL, migration ou alteração no LIVE. **A Etapa 3 continua em andamento.** Nenhum deploy é inferido de commit algum.

### 24.1 Estado por dashboard (V1 = cinco dashboards, DASH-02 + DASH-08)

| Dashboard | Incrementos | Estado | Observações |
|---|---|---|---|
| **Visão geral** | DASH-V1-01, 02, 03 e refinamentos (§14–§16; colunas da completude com a largura de Coleções, §21.2) | IMPLEMENTADO / TESTADO (local); **baseline visual provisório** (APROVADO como baseline, 2026-12-04) | Revisão integrada ao final da V1; sem homologação definitiva |
| **Acervo** | DASH-V1-05, 05A (§22–§23) | IMPLEMENTADO / TESTADO (local); **HOMOLOGADO visualmente pelo proprietário em 2026-12-04, baseline DASH-V1-05A** | Pendentes (não bloqueantes, ver §24.3): acessibilidade completa, navegação contextual em uso real, desempenho medido fora do servidor de desenvolvimento, `npm run lint`/`build` |
| **Coleções** | DASH-V1-04, 04A (rejeitado), 04B, 04C, 04D e ajustes (§17–§21) | IMPLEMENTADO / TESTADO (local); **em avaliação** — sem homologação formal registrada | Panorama dos objetivos APROVADO e preservado; radial rejeitado por redundância (DASH-UX-04); **Evolução das Conquistas** abrange todas as modalidades de coleção com histórico na leitura vigente — Set/Master Set (5358) e Pokédex (5401) —, por decisão funcional (DASH-COL-01); a abrangência diferente do Panorama (só Set e Master Set) é intencional |
| **Pokédex** | — | **Próximo incremento autorizado** para planejamento e desenvolvimento, depois deste checkpoint | "Prontas para conquistar" já pertence a ele (§16) |
| **Valor** | — | Obrigatório na V1 (DASH-03); implementação especializada **pendente** | Histórico patrimonial prospectivo APROVADO conceitualmente, condicionado a especificação e homologação próprias antes de implementar |
| Conexões | — | **Fora da V1** (DASH-04), V2 depois da Etapa 4 — Conexão Inteligente | — |

Decisões transversais registradas: DASH-08 (Acervo obrigatório, §3/§5) e **DASH-UX-04 — Não redundância analítica** (§4.1). As decisões anteriores (DASH-02 com quatro dashboards, composições rejeitadas) ficam como histórico, sem reescrita.

**DASH-COL-01 — APROVADO (2026-12-04, proprietário):** (1) o gráfico "Evolução da completude" do Dashboard Coleções passa a se chamar **"Evolução das Conquistas"** — só o título visível (cartão e esqueleto de carregamento); (2) populações, cálculos, fontes, séries históricas e regras preservados integralmente; (3) Panorama dos objetivos inalterado; (4) a Evolução das Conquistas abrange **todas as modalidades de coleção contempladas pela leitura vigente, incluindo Pokédex** (Set/Master Set pela 5358, Pokédex pela 5401 com a regra das gerações mantidas da P8-H; coleções Livres não têm histórico gravado); (5) a diferença de abrangência em relação ao Panorama é **intencional**, não inconsistência nem pendência; (6) o relatório operacional R2-F "Evolução da completude" da coleção **mantém o nome** (código em `components/reports/` não alterado).

### 24.2 Componentes compartilhados alterados nesta etapa

- `components/charts/mmkyu-chart.tsx` (ADR-033): leitura de cores no formato do zrender (`lib/charts/hsl-token.ts`, causa comprovada do "reading 'length'", §19.1), leitura dos tokens no quadro seguinte à troca de tema e `onClick` opcional. Consumidores reverificados no navegador neste checkpoint: **Visão geral, Coleções, Acervo, relatório original "Evolução da completude" da coleção (Reinado Delta — pendência do §19 encerrada), "Sua jornada no tempo" da Pokédex (Meu progresso) e "Preço por Carta" (com série de preço, troca de tema)** — renderização correta e console sem erros. Aviso não-erro pré-existente do ECharts sobre `grid.containLabel` em `price-history-chart.tsx` e `completion-history-chart.ts` permanece (fora do escopo).
- Navegação do Dashboard (`overview.ts`, `dashboard-view.tsx`): cinco painéis; aba ativa em vidro dourado.
- Nenhum módulo operacional (Meu acervo, Coleções, Locais, Pokédex, Pricing) teve código alterado.

### 24.3 Validações do checkpoint

| Verificação | Resultado |
|---|---|
| Testes automatizados (`node --test`, todos os `*.test.ts`) | **1.565/1.565 PASS** |
| Typecheck (`tsc --noEmit`) | **PASS** |
| ESLint nos arquivos alterados (`app/page.tsx`, `components/charts`, `components/dashboard`, `lib/charts`, `lib/dashboard`) | **PASS** (sem achados) |
| `git diff --check` | **PASS** |
| Busca de segredos nos arquivos novos/alterados | nenhum achado |
| Navegador (servidor de desenvolvimento): Visão geral, Coleções (alternativas Barras/Mapa/Por coleção), Acervo (Mapa), temas claro e escuro, consumidores compartilhados | **PASS por inspeção**, console sem erros |
| `npm run lint` | **NÃO EXECUTADO** — o ambiente do agente não tem o binário SWC do Next.js ("Failed to load SWC binary for linux/x64") |
| `npm run build` | **NÃO EXECUTADO** — mesma limitação |
| Conferência com `origin/main` remoto | **NÃO EXECUTADA** — sem acesso de rede ao GitHub no ambiente do agente (HTTP 403 do proxy); a referência local `origin/main` aponta para `0168912` |

**Gate de fechamento:** por regra do pedido, sem `npm run lint`/`build` o checkpoint **não é declarado tecnicamente aprovado** e o commit **não foi criado** nesta rodada. Pacote preparado (lista de arquivos e comandos) para execução no Windows pelo proprietário; o commit definitivo depende desses dois resultados.

### 24.4 Pendências não bloqueantes registradas

- Traduções das condições locais ao Dashboard; promoção ao vocabulário canônico em aberto (§23.2).
- Indicadores do Acervo dependentes de leitura nova ou decisão funcional (§22.4: B2, C4, C5, F1).
- Desempenho medido só no servidor de desenvolvimento (≈ 5 s por painel com dados reais); medição em produção pendente.

## 25. Dashboard Pokédex — descoberta funcional e primeiro incremento — DASH-V1-06 (2026-12-04)

**Estado:** GO do proprietário (APROVADO); matriz PROPOSTA; primeiro incremento IMPLEMENTADO e TESTADO localmente; **não homologado**. Base versionada: `69b1523` (checkpoint DASH-V1-CHECKPOINT-01 + DASH-COL-01, publicado). Nenhuma SQL, RPC, migration, alteração no LIVE ou em módulo operacional.

### 25.1 Objetivo

Perspectiva analítica da jornada rumo à Pokédex Nacional: "Como está minha jornada para conquistar todas as espécies e quais são as melhores oportunidades para avançar?" A operação continua em **Meu progresso** e **O que falta**; o painel leva para lá.

### 25.2 Fontes homologadas (Etapa 2) — reutilizadas sem regra nova

| Fonte | Contrato | Uso no painel |
|---|---|---|
| R1 `get_my_collection` (5188 dentro) | P7/P8-A | conquistadas e objetivo — o número do cabeçalho da coleção; só devolve coleção do próprio titular |
| 5201 `get_my_pokedex_generation_options` | P8-A | gerações do objetivo, espécies e conquistadas por geração; Σ espécies = total da Pokédex Nacional (nunca 1.025 fixo) |
| 5211 `get_my_pokedex_bulk_link_preview` (`readReadyToConquer`) | P8-A | prontas para conquistar (carta livre da mesma espécie no acervo), por geração |
| 5399 `get_my_pokedex_missing_summary` | P8-B (D1–D6) | as três situações do que falta — **Pronto no acervo / Em outra coleção / Sem carta reconhecida**, partição do banco (soma = faltantes) |
| 5401 `get_my_pokedex_progress_history` (`loadEvolution`) | P8-H | histórico diário; nada antes do primeiro registro; lacunas nunca ligadas |
| `buildProgress`, `nextMilestone`, `recommendationText` | P8-A (P8-02) | marco seguinte (25/50/75/100%), "possível com as prontas", próximo objetivo por regra determinística |
| `trainerJourney` | P8-UX | dez níveis homologados (Iniciante → Lendário), limiares ⌈N·(k−1)/10⌉ sobre o total nacional; Lendário só com todas as espécies |
| `EvolutionChart` (compacto) | P8-H | o mesmo gráfico homologado de Meu progresso, sem alteração |

Coleção exibida: as Pokédex **próprias e ativas** (5182), as mesmas que Meu progresso oferece ao titular; padrão = a com mais espécies conquistadas; com mais de uma, seletor por pílulas (`?pokedex=<id>`, validado contra a lista do titular — id alheio nunca é usado).

### 25.3 Matriz de indicadores

| # | Indicador | Pergunta | Fonte / regra | Visualização | Destino | Classificação |
|---|---|---|---|---|---|---|
| P1 | Conquistadas / objetivo e % | Onde estou? | R1 | número-herói + barra nacional | Meu progresso | **IMPLEMENTAR AGORA** |
| P2 | Prontas no acervo e "possível" | Quanto avanço só com o que já tenho? | 5211; possível = conquistadas + prontas (P8-A) | segmento listrado na barra + mini-indicador | — | **IMPLEMENTAR AGORA** |
| P3 | Próximo marco | Quanto falta para o próximo marco? | `nextMilestone` | texto + selo "alcançável com as prontas" | — | **IMPLEMENTAR AGORA** |
| P4 | Faltam · gerações concluídas | Quanto resta? | R1 · 5201 | mini-indicadores | — | **IMPLEMENTAR AGORA** |
| P5 | Conquistas por geração | Que gerações estão mais/menos avançadas? | 5201 + 5211 | linhas finas comparáveis (conquistadas + prontas, n/total, %) | O que falta da geração | **IMPLEMENTAR AGORA** |
| P6 | Situações do que falta | Que tipo de ação gera avanço? | 5399 (partição) | barra de partição + três linhas com explicação | O que falta por situação | **IMPLEMENTAR AGORA** |
| P7 | Próximo objetivo recomendado | Por onde começar? | `recommendationText` (P8-02) | frase destacada | — | **IMPLEMENTAR AGORA** |
| P8 | Evolução verificável | Como avancei? | 5401 | gráfico compacto homologado (P8-H) + "+N desde dd/mm" | Histórico completo | **IMPLEMENTAR AGORA** |
| P9 | Nível do treinador | Em que nível estou e quanto falta? | `trainerJourney` (P8-UX) | nome + escada de dez degraus + barra até o próximo | — | **IMPLEMENTAR AGORA** |
| P10 | Rostos das espécies prontas | Quais exatamente? | 5400 | — | — | **ADIAR** (leitura extra; já em Meu progresso) |
| P11 | Espécies favoritas/desejadas | — | — | — | — | **DEPENDENTE DE CONTRATO** (adiadas na Etapa 2) |
| P12 | Ritmo diário de capturas da Pokédex | Com que frequência avanço? | 5401 | — | — | **NÃO RECOMENDAR aqui** (já no Ritmo de conquistas de Coleções, DASH-UX-04) |
| P13 | Recomendação de compra | — | — | — | — | **NÃO RECOMENDAR** (fora do escopo; sem regra) |

### 25.4 Composição

- **Faixa 1 — Panorama Nacional** (linha inteira, herói): 59% · 612 de 1.025 espécies da Pokédex Nacional; barra com conquistadas e prontas (listrado); Próximo marco 75% (faltam 157, "além das prontas"); Faltam 413 · Gerações 0 de 9 · Possível 65%.
- **Faixa 2 (≥ 72rem 7 · 5):** **Conquistas por geração** — nove linhas finas (I Kanto 107/151 70% … IX Paldea 0/120 0%), cada uma abre "O que falta" da geração; **Próximas conquistas** — 413 faltam: Prontos 58 · Em outra coleção 49 · Sem carta 306 (soma = 413), cada linha abre a situação; recomendação "Avançar na Geração VIII · Galar" (17 prontos, 34% → 52%).
- **Faixa 3 (8 · 4):** **Evolução da jornada** — +153 espécies desde 30/11, gráfico compacto da P8-H, link "Histórico completo"; **Jornada do treinador** — Treinador, nível 6 de 10, escada de dez degraus, faltam 3 para Especialista.
- 46–72rem: 7 · 5 / 7 · 5; < 46rem: empilhados. Superfícies: Panorama herói, centrais `cardTier2`, treinador `cardTier3` (os níveis do DASH-V1-05A).
- Alternativas avaliadas: radial nacional grande (descartado: o pedido e DASH-UX-04); nove cartões de geração (descartado: área demais); colunas por geração como em Meu progresso (descartado: repetiria a página operacional); **linhas finas** escolhidas (comparação direta, denominador sempre visível, compacto).

### 25.5 Evidências (2026-12-04)

- **Números iguais aos de Meu progresso** (mesma coleção "Minha Pokédex"): 612 / 1.025 (59%), próximo marco 75% faltam 157, 58 prontas, 49 em outras coleções, 306 sem carta, Treinador nível 6 — faltam 3 para Especialista, recomendação Geração VIII · Galar 34% → 52%, percentuais por geração 70/71/69/64/75/86/67/34/0.
- Testes 1.567/1.567 PASS (2 novos); typecheck PASS; ESLint e detector sem achados; `git diff --check` limpo.
- Navegador: 1920 claro e escuro (painel sem rolagem), 1440 escuro, 1024, 768 e 375 claro — sem rolagem horizontal; console sem erros.
- Performance: as mesmas leituras de Meu progresso (R1 + 5201 + 5399 em paralelo, depois 5211 + 5401 em paralelo), `React.cache` por coleção (uma leitura para os cinco blocos); medida só no servidor de desenvolvimento — não homologada.

### 25.6 Limitações e questões abertas

- Usuário sem Pokédex, sem histórico ou com falha parcial: estados cobertos no código e nos testes puros; não exercitados com dados reais (o LIVE tem uma Pokédex com histórico).
- O ponto "agora" do gráfico compacto da P8-H aparece separado do último registro (comportamento do componente homologado, não alterado).
- Seletor de coleção só com mais de uma Pokédex própria (não exercitado: uma só no LIVE).
- Decisões do proprietário: P10 (rostos das prontas) no Dashboard? Ordem dos blocos da faixa 2.

## 26. Refinamento visual premium do Dashboard Pokédex — DASH-V1-06A (2026-12-04)

Só apresentação. Nenhuma leitura, regra de conquista, situação, marco ou nível nova: as mesmas fontes da §25 (R1, 5201, 5211, 5399, 5401; `buildProgress`, `nextMilestone`, `trainerJourney`, `missingHref`). Nada homologado.

### 26.1 Diagnóstico por bloco

| Bloco | Problema no DASH-V1-06 | Decisão |
|---|---|---|
| Evolução da jornada (M1, P0) | Gráfico da P8-H ocupava a maior área com só 4 observações; linha contínua sugeria evolução diária; "+153 desde 30/11" sem dizer o que soma | **Linha do tempo de observações**: um passo por fechamento registrado + "agora" (tracejado), barra proporcional à variação, lacuna dita como "entre … e …"; frase "+153 entre o 1º registro (30/11) e agora" decomposta em "121 em registros diários · +32 desde o último registro (03/12), ainda não registradas"; aviso "diferença entre observações — não a data exata de cada conquista"; até 7 passos ("+N anteriores" no histórico) |
| Próximas conquistas (M2, P0) | Três situações com o mesmo peso; as 58 prontas não se destacavam | **Herói de ação**: 58 em destaque + CTA "Ver as 58 prontas" (rota P8-B `situacao=AVAILABLE`); abaixo, "As 413 que faltam, por situação" com sublinhas explícitas — "carta presa em outra coleção" (49) não aparece como disponível |
| Jornada do treinador (M3, P1) | Escada de dez degraus pouco expressiva | Emblema do nível (6), nome, "desde 513 espécies", próximo nível com barra e "faltam 3", trilha de dez pontos (feito/atual/próximo, com título); nível máximo tratado ("Lendário — todas as espécies"). Só os limiares canônicos da P8-UX |
| Gerações (M4, P1) | Linhas corretas mas sem destaque nem legenda das prontas | **A — lista refinada** (escolhida) × B — matriz (descartada: 9 células perdem o denominador e a comparação de comprimento). Numeral, região, etiquetas "Completa" / "Mais avançada" (maior razão entre as incompletas) / "Maior potencial" (geração da recomendação), barra conquistadas + prontas, n/total, % com uma casa e "+N" prontas; título e `aria-label` com a leitura completa; legenda conquistadas / prontas / restantes |
| Panorama (M5, P1) | "59%" (612/1.025 = 59,7%); marco nacional confundível com nível do treinador | 59,7%; marca do 75% na barra; nota "Marcos de 25%, 50%, 75% e 100% do objetivo — diferentes dos níveis do treinador"; selo "as 58 prontas não bastam" / "alcançável com as prontas" |
| Identidade (M6, P2) | — | Dourado só no herói das prontas, no emblema e nas barras; tokens existentes; sem dependência nova |

### 26.2 Política de percentual

O `progressPercent` canônico trunca para inteiro (nunca mostra 100% incompleto). O Dashboard mostra **uma casa decimal, truncada** (`percentTenths`): 612/1.025 → 59,7%; 1.024/1.025 → 99,9%; só o completo é 100%; algo conquistado nunca vira 0,0% (`<0,1%`). Mesmos numeradores e denominadores; só apresentação.

### 26.3 Composição

Panorama em linha inteira; ≥ 46rem: Gerações 7 · Próximas conquistas 5 / Evolução 7 · Treinador 5 (a evolução deixou de ser a maior área); < 46rem empilhados; em contêiner < 30rem a linha da geração quebra a etiqueta abaixo do nome.

### 26.4 Evidências (2026-12-04)

- Números iguais a Meu progresso (§25.5); linha do tempo 459 (30/11) → +19 → +43 → +59 → +32 agora; 121 + 32 = 153.
- Testes 1.569/1.569 PASS (2 novos: percentual e linha do tempo — inclusive a ordem mais-recente-primeiro da P8-H); typecheck PASS; ESLint e detector sem achados; `git diff --check` limpo. `npm run lint`/`build` NÃO EXECUTADOS (sandbox).
- Navegador: 1920, 1366, 1024, 768 e 375 (claro e escuro) sem rolagem horizontal nem elemento fora do cartão; etiquetas das gerações sem corte em 375 após ajuste; 15 links focáveis; console sem erros.

### 26.5 Limitações e questões abertas

- Linha do tempo com objetivo alterado mostra a variação das gerações mantidas (regra da P8-H); não exercitado com dados reais.
- Nível máximo e seletor de várias Pokédex: cobertos no código, não exercitados no LIVE.
- Decisões do proprietário: homologação visual; manter o gráfico completo só no histórico.

## 27. Correção analítica e refinamento visual do Dashboard Pokédex — DASH-V1-06B (2026-12-04)

Só apresentação e redação. Nenhuma leitura, regra de conquista, de recomendação, de marco ou de nível nova; a regra canônica `recommend` (P8-02) e `trainerJourney` (P8-UX) continuam intocadas. Nada homologado.

### 27.1 C1 — mensagem sobre Galar (P0, integridade)

- **Diagnóstico.** O texto vinha de `recommendationText` (Etapa 2) e dizia "a geração que fica mais perto de completar". O critério efetivo de `recommend` é outro: (1) se as prontas completam alguma geração, a com menos faltantes; (2) senão, **entre as gerações com pelo menos uma pronta**, a de maior fração possível `(conquistadas + prontas) / espécies` (desempate: mais prontas, depois ordem nacional); (3) sem prontas, a incompleta com menos faltantes. No LIVE só Galar (17) e Paldea (41) têm prontas; Galar chega a 50/96 = 52,0% e Paldea a 41/120 = 34,1% — por isso Galar. Kalos (62/72 = 86,1%) não entra porque não tem prontas. A escolha está correta; a frase comparava com todas as gerações sem dizer isso.
- **Correção (só no Dashboard).** `dashboardRecommendation` reescreve o texto a partir do mesmo `Recommendation`: "Oportunidade em Galar. Conquistando as 17 espécies prontas, você pode avançar de 34,3% para 52,0% na Geração VIII, com cartas que já possui. Entre as gerações com espécies prontas, é a que chega ao maior percentual." Empates → "uma das"; sem a leitura das prontas (5211) não há recomendação. Percentuais com uma casa truncada (§26.2): 33/96 = 34,375% → 34,3%; 50/96 = 52,08% → 52,0% (o exemplo do pedido usava arredondamento, 34,4% e 52,1%).
- **Etiquetas das gerações.** "Maior potencial" (ambígua) virou **"Oportunidade"** (a geração do próximo objetivo); "Mais avançada" = maior percentual conquistado entre as incompletas (empates recebem a etiqueta; geração completa nunca). Cada etiqueta tem o seu critério no texto acessível da linha.
- **Fora do escopo, registrado.** A mesma frase de `recommendationText` continua em "Meu progresso" (`my-progress-view.tsx`, módulo homologado da Etapa 2). Não alterada nesta rodada; correção depende de autorização.

### 27.2 C2 — altura do Panorama Nacional

Medido a 1366 px (escuro): Coleções 187 px · Acervo 164 px · Pokédex **204 → 192 px** (1920: 205 → 173 px). O excesso vinha da legenda separada e da nota de duas linhas. A legenda virou parte da linha de apoio (612 de 1.025 · 58 prontas · marco 75%), a barra ficou mais fina e a nota do marco passou a uma linha ("Marco do objetivo, não nível do treinador."). Sem altura fixa; Coleções e Acervo não foram tocados.

### 27.3 C3 — Evolução da jornada

| Alternativa | Avaliação |
|---|---|
| A — linha acumulada ponto a ponto | Clara, mas uma reta entre fechamentos distantes sugere crescimento gradual que ninguém observou |
| **B — degraus acumulados (escolhida)** | Segue a semântica da 5401: dentro de um intervalo comprovado o valor fica **mantido** até o dia anterior ao fechamento que mudou; a variação aparece no dia do fechamento. Mostra o acumulado, a variação e o tempo real |
| C — timeline editorial de marcos | Boa para poucos registros, não escala para meses (era a solução do 06A) |

Apresentação: cabeçalho "+153 espécies desde o 1º registro" com "+121 registradas (30/11–03/12)" e "+32 desde o último registro"; eixo x proporcional ao calendário; pontos sólidos = registros diários (início em cinza); **agora** = anel tracejado ligado ao último dia comprovado por traço tracejado; lacunas = faixa sombreada + ligação tracejada (nunca linha contínua nem zero); rótulos que colidiriam somem (início, último e agora ficam); séries com mais de 40 registros só marcam as pontas; datas "dd/mm" até ~10 meses, depois "mmm/aa"; reduções descem a linha. SVG próprio (sem dependência), lista acessível dos registros e nota "Diferença entre observações, não a data de cada conquista".

### 27.4 C4 — Jornada do treinador

- **Símbolos (SVG próprios, sem assets externos):** medalhas (níveis 1–3), estrelas (4–6), troféus (7–9), coroa (10 — Lendário). Pokébolas não foram usadas para não reproduzir desenho de marca.
- **Estados:** alcançado (dourado preenchido), atual (dourado intenso com brilho e ponto com halo), próximo (contorno e ponto tracejado), bloqueado (cinza). A trilha se preenche até o nível atual.
- **Seta "Você está aqui":** selo + seta sobre o marco do nível atual, centrada no ponto (desvio medido 0 px); nos níveis 1 e 10 o selo encosta na borda em vez de transbordar (seta continua centrada). `aria-current="step"` e rótulo acessível em cada marco; dica por foco de teclado e hover.
- **Barra:** avanço dentro do nível, `(612 − 513) / (615 − 513)` = 97% (regra da P8-UX), com as pontas rotuladas "Treinador · 513" e "Especialista · 615" e "Faltam 3 espécies"; no nível máximo, "Jornada concluída" sem próximo nível.

### 27.5 Evidências (2026-12-04)

- Testes 1.576/1.576 PASS (11 no painel: recomendação real Galar × Kalos, mais prontas, ganho % × absoluto, empates, sem prontas, geração completa, evolução real, dias estáveis + lacuna + redução + 1 registro, série longa, trilha nos níveis 1/6/10). Typecheck, ESLint, detector e `git diff --check` PASS. `npm run lint`/`build` NÃO EXECUTADOS (sandbox).
- Navegador: 1920, 1366, 1024, 768 e 375, claro e escuro — sem rolagem horizontal nem elemento fora do cartão; console sem erros; seta alinhada (também simulada nos níveis 1 e 10). Números iguais aos de §25.5.

### 27.6 Limitações e questões abertas

- Lacunas, reduções, mudança de objetivo e séries longas: cobertas por testes puros, não exercitadas com dados reais.
- Dica por foco: validada por inspeção (foco programático não aciona `:focus-visible`).
- Decisões do proprietário: corrigir a frase de "Meu progresso" (Etapa 2); confirmar o truncamento (34,3% / 52,0%); homologação visual.

## 28. Consistência numérica e integridade histórica do Dashboard Pokédex — DASH-V1-06C (2026-12-04)

Correção controlada. Panorama Nacional, Conquistas por geração, Próximas conquistas e Jornada do treinador preservados (só os números mudaram de formatação). Regras P8-02, P8-UX, marcos, consultas e SQL intocados. Nada homologado.

### 28.1 Política de percentual (APROVADO pelo proprietário nesta rodada; substitui o truncamento da §26.2)

Uma casa decimal com **arredondamento convencional** (meio para cima), calculado em aritmética inteira sobre numerador e denominador exatos (`percentOneDecimal`, `lib/pokedex/progress.ts`). Salvaguardas: incompleto nunca aparece como 100% (teto "99,9%"); algo conquistado nunca aparece como "0,0%" ("<0,1%"); completo = "100%". Só apresentação — `progressPercent`, `buildProgress`, marcos, níveis e a escolha da P8-02 continuam nos números inteiros. O Dashboard (`percentTenths`) e a recomendação de Meu progresso usam **a mesma função**.

| Proporção | Antes (truncado) | Agora |
|---|---:|---:|
| 33/96 (Galar) | 34,3% | 34,4% |
| 50/96 (Galar possível) | 52,0% | 52,1% |
| 670/1.025 (possível nacional) | 65,3% | 65,4% |
| 612/1.025 | 59,7% | 59,7% |

### 28.2 Evolução da jornada — observações discretas

- **Diagnóstico.** O 06B ligava os registros por uma linha contínua (com trechos horizontais e rampas): sugeria trajetória e estabilidade entre fotografias.
- **Alternativas.** A — pontos com ligações tracejadas secundárias (**escolhida**); B — timeline acumulada proporcional ao tempo (equivalente em leitura, mas perde a percepção de crescimento acumulado); C — degraus com intervalos não observados (o trecho horizontal ainda comunica estabilidade).
- **Representação.** Cada registro é um ponto sólido (data real × total observado; o 1º em cinza), com o valor ou a variação acima. Entre registros há só uma ligação fina e pontilhada ("diferença"), mais apagada quando atravessa período sem registro, que também recebe faixa sombreada. Nenhum ponto intermediário, trecho horizontal ou rampa é desenhado. O **agora** continua com anel tracejado, traço dourado próprio e rótulo "agora"; nunca é tratado como registro. Legenda: registro · diferença · agora, sem registro; nota "Entre registros, só a diferença — não o caminho." Cabeçalho preservado (+N desde o 1º registro = registradas + desde o último registro).
- **Escala.** Um registro (ponto central, sem ligação), dois, vários, lacunas, sem variação, reduções, mudança de objetivo (variação das gerações mantidas) e séries longas (rótulos sem colisão, marcadores só nas pontas acima de 40) — testes puros.

### 28.3 Meu progresso — ajuste de precisão semântica (autorização excepcional desta rodada)

Só a redação do bloco "próximo objetivo": a frase "É a geração que fica mais perto de completar com as cartas que você já tem." foi trocada por `recommendationComparison`, que diz o universo comparado pela P8-02 — "Entre as gerações com espécies prontas, é a que alcança o maior percentual." (empate → "uma das que alcançam"; completar → "entre as gerações que as prontas completam…"; sem prontas → "a geração incompleta com menos espécies faltando", sem "Oportunidade"). Os percentuais da frase "17 espécies prontas… de 34,4% a 52,1%" passam a uma casa. `recommendationText` recebe as gerações (parâmetro opcional) e perdeu a expressão "mais perto de completar". Seleção, consultas, layout, navegação e demais blocos inalterados; homologações da Etapa 2 preservadas.

### 28.4 Evidências (2026-12-04)

- Testes 1.577/1.577 PASS (percentuais 33/96, 50/96, 670/1.025, 612/1.025, 0, 100%, 1/8, 1/16, 99,9% e <0,1%; mesma frase e mesmos percentuais em Meu progresso, inclusive leitura do componente; P8-02 com empate, mais prontas, ganho % × absoluto, sem prontas, completa; histórico real, lacuna, redução, sem variação, 1 e 2 registros, série longa; trilha 1/6/10). Typecheck, ESLint (incluindo `progress.ts` e `my-progress-view.tsx`), detector e `git diff --check` PASS. `npm run lint`/`build` NÃO EXECUTADOS (sandbox) — pendentes no Windows.
- Navegador: 1920, 1366, 1024, 768 e 375, claro e escuro — sem rolagem horizontal nem elemento fora do cartão; alturas 1920: 173 · 409 · 409 · 307 · 307; console limpo em aba nova. Meu progresso conferido: "17 espécies prontas no seu acervo levam a geração de 34,4% a 52,1%. Entre as gerações com espécies prontas, é a que alcança o maior percentual."
- O LIVE mudou durante a rodada (613 espécies, +154): os números exibidos acompanham a fonte.

### 28.4a Ajuste do proprietário após a revisão visual (2026-12-04)

Decisão do proprietário: a ligação entre os registros volta a ser **linha dourada contínua até o último registro**; o trecho até o "agora" continua **tracejado** (projeção sem registro). Lacunas sem registro, quando existirem, seguem tracejadas e apagadas sobre a faixa sombreada. Pontos, rótulos, "agora" distinto e nota "Entre registros, só a diferença — não o caminho." mantidos; legenda: registro · evolução · agora, sem registro. Só CSS e legenda; testes e dados inalterados.

### 28.4b Nova ordem dos blocos — decisão do proprietário (2026-12-04)

Depois do Panorama Nacional: 1. Jornada do treinador · 2. Conquistas por geração · 3. Evolução da jornada · 4. Próximas conquistas. Só a posição mudou (ordem no DOM; larguras mantidas: treinador 5 · gerações 7 / evolução 7 · próximas 5; no celular, empilhados nessa ordem). Efeito colateral: cada faixa iguala a altura dos dois cartões, então treinador (1366: 405 px) e evolução (427 px) ganham espaço vazio abaixo do conteúdo.

### 28.4c Proporção igual — decisão do proprietário (2026-12-04)

Os quatro blocos depois do Panorama ocupam metade da largura cada (6 · 6 / 6 · 6 a partir de 46rem; empilhados abaixo). Medido: 1920 px → 900 px cada (alturas 405 / 409); 1024 px → 445 px cada (alturas 554 / 460, as gerações quebram a etiqueta em duas linhas); 768 px e 375 px empilhados; sem rolagem horizontal; console limpo.

### 28.4d Cinco gerações visíveis — decisão do proprietário (2026-12-04)

"Conquistas por geração" mostra cinco linhas; as demais ficam na rolagem da lista (linha de altura fixa, recorte sempre entre linhas; foco por teclado rola até a linha). Medido: 1920 px — linha 34 px, lista 178 px, cartão 306 px; 1024 e 375 px — linha 60 px (barra na segunda linha), lista 308 px. Com os dados atuais, as gerações VI–IX (inclusive "Mais avançada" e "Oportunidade") ficam abaixo da dobra da lista.

### 28.4e Nota do treinador removida — decisão do proprietário (2026-12-04)

Retirada a nota "Pelas espécies conquistadas da Pokédex Nacional; Lendário exige todas." do cartão Jornada do treinador. A regra (P8-UX) não muda; os limiares continuam nos rótulos acessíveis de cada marco.

### 28.4f Próximas conquistas mais baixo — decisão do proprietário (2026-12-04)

Mesmo conteúdo, nova disposição: o destaque (58 prontas) e o botão "Ver as 58 prontas" dividem a mesma faixa; as três situações ficam lado a lado quando o cartão tem ≥ 36rem (empilhadas abaixo disso). Medido: 1920 px — de 409 para ≤ 307 px (iguala a Evolução da jornada na faixa); 1366 px — 362 px; 375 px — empilhado como antes. Sem rolagem horizontal; console limpo.

### 28.4g Espaço entre símbolo e marco — decisão do proprietário (2026-12-04)

Na trilha do treinador, 7 px entre o símbolo de conquista e o ponto do marco (`--trail-gap`); a linha da trilha acompanha o centro dos pontos (conferido em 1920 e 375 px).

### 28.5 Limitações

- Os demais percentuais de Meu progresso (cabeçalho, colunas das gerações) seguem a regra inteira homologada (59%, 34%…), fora do escopo desta rodada; a mesma proporção pode aparecer com precisões diferentes (59% em Meu progresso, 59,8% no Dashboard), nunca com valores contraditórios no mesmo nível de precisão.
- Título do bloco em Meu progresso mantido ("Avançar na Geração VIII · Galar").

## 29. Fechamento do Dashboard Pokédex — DASH-V1-POKEDEX-CLOSEOUT-01 (2026-12-04)

### 29.1 Estado

| Dimensão | Estado |
|---|---|
| DASH-V1-06 — Dashboard Pokédex (incrementos 06, 06A, 06B, 06C e ajustes diretos do proprietário) | IMPLEMENTADO · TESTADO (local) · **VISUAL HOMOLOGADO pelo proprietário em 04/12/2026** |
| Homologação funcional integral | **Não declarada.** Números conferidos contra Meu progresso e as fontes da Etapa 2 com os dados LIVE de um único titular; estados vazios, falhas parciais, nível máximo, várias Pokédex, lacunas e mudança de objetivo cobertos só por testes puros |
| Versionamento | Não commitado; `npm run lint`/`build` pendentes no Windows |

A composição homologada é a **final** abaixo; as composições intermediárias das §25–§28 (gerações 7 · próximas 5 / evolução 7 · treinador 5, linha do tempo em colunas, degraus acumulados, pontos com ligação pontilhada) são histórico, não a configuração vigente.

### 29.2 Composição final aprovada

1. **Panorama Nacional** (linha inteira, compacto — §27.2): percentual nacional com uma casa; barra conquistadas + prontas (listrado) + marca do próximo marco; linha "N de 1.025 · prontas · marco"; próximo marco do objetivo com selo "alcançável / não bastam" e nota "Marco do objetivo, não nível do treinador."; Faltam · Gerações concluídas · Possível.
2. **Jornada do treinador** (metade) · **Conquistas por geração** (metade).
   - Treinador: emblema do nível, nome, "Nível N de 10 · conquistadas"; trilha de dez marcos com símbolos (medalhas 1–3, estrelas 4–6, troféus 7–9, coroa 10), 7 px entre símbolo e marco, estados alcançado/atual/próximo/bloqueado, selo e seta "VOCÊ ESTÁ AQUI" sobre o nível atual; próximo nível, "Faltam N espécies", barra de avanço dentro do nível com as pontas rotuladas. Sem nota de rodapé (§28.4e).
   - Gerações: nove linhas (cinco visíveis, demais na rolagem — §28.4d) com numeral, região, etiquetas "Completa" / "Oportunidade" / "Mais avançada", barra conquistadas + prontas, n/total, % com uma casa e "+N" prontas; cada linha abre "O que falta" da geração.
3. **Evolução da jornada** (metade) · **Próximas conquistas** (metade).
   - Evolução: "+N espécies desde o 1º registro", "+registradas (intervalo)" e "+desde o último registro"; pontos = registros reais (1º em cinza), linha dourada contínua entre registros consecutivos, trecho tracejado até o "agora" (anel tracejado, nunca um registro), lacunas tracejadas sobre faixa sombreada; legenda registro · evolução · agora, sem registro; nota "Entre registros, só a diferença — não o caminho."; link "Histórico completo".
   - Próximas: destaque das prontas e botão "Ver as N prontas" na mesma faixa; "As N que faltam, por situação" (barra de partição + Prontos · Em outra coleção · Sem carta, lado a lado com largura); recomendação P8-02.
4. Abaixo de 46rem, empilhado nessa mesma ordem.

### 29.3 Decisões consolidadas

- **Percentuais:** uma casa, arredondamento convencional sobre os números exatos (`percentOneDecimal`), teto 99,9% para incompleto e "<0,1%" para conquista mínima; mesma função no Dashboard e na recomendação de Meu progresso; só apresentação (§28.1, APROVADO).
- **Recomendação:** regra canônica P8-02 intocada — entre as gerações com pelo menos uma pronta, a de maior percentual possível; a redação diz o universo comparado ("Entre as gerações com espécies prontas, é a que alcança o maior percentual"), trata empates e nunca chama de "Oportunidade" o caso sem prontas; Meu progresso usa a mesma frase (§27.1, §28.3).
- **Etiquetas:** "Oportunidade" = geração da recomendação; "Mais avançada" = maior percentual conquistado entre as incompletas (empates incluídos); "Completa".
- **Integridade histórica:** só fechamentos reais da 5401; nada antes do 1º registro; a diferença entre registros não vira data de conquista; o "agora" não é registro; lacunas nunca contínuas; mudança de objetivo usa a variação das gerações mantidas (regra da P8-H) (§28.2, §28.4a).
- **Gamificação:** dez níveis e limiares canônicos da P8-UX (⌈N·(k−1)/10⌉; Lendário = todas as espécies); seta posicionada pelo nível atual (pontas encostadas nos níveis 1 e 10); barra = avanço dentro do nível; sem XP, pontos ou recompensas.
- **Composição:** ordem e proporção definidas pelo proprietário (§28.4b, §28.4c); Próximas conquistas compactado (§28.4f).

### 29.4 Indicadores e fontes (sem SQL nova)

R1 `get_my_collection` (conquistadas/objetivo) · 5201 `get_my_pokedex_generation_options` (gerações, espécies, total nacional) · 5211 (prontas por geração) · 5399 `get_my_pokedex_missing_summary` (três situações) · 5401 `get_my_pokedex_progress_history` (registros) · `buildProgress`, `nextMilestone`, `recommend` (P8-02), `trainerJourney` (P8-UX). Sessão do titular; `React.cache` por coleção; nenhuma permissão, RPC ou dependência nova.

### 29.5 Evidências do fechamento (2026-12-04)

- Conferência ao vivo (1920 px, escuro), igual à captura homologada: 613 de 1.025 (59,8%) · faltam 412 = 58 prontas + 48 em outra coleção + 306 sem carta · possível 65,5% (671/1.025) · próximo marco 75%, faltam 156 · Nível 6 Treinador, faltam 2 para Especialista · +154 desde o 1º registro = +121 registradas + 33 desde 03/12 · soma das gerações = 613 · Oportunidade em Galar 34,4% → 52,1%. Meu progresso mostra os mesmos 613 / 156 / 58 / 48 / 306 / Nível 6 e a mesma frase da recomendação.
- Testes 1.577/1.577 PASS (painel, `progress`, `evolution`: 44 nos arquivos diretamente envolvidos); typecheck, ESLint dos 9 arquivos de código alterados, detector e `git diff --check` PASS; 5 painéis do Dashboard e Meu progresso abrem sem erro de console; Pokédex em claro e escuro, 1920 e 375 sem rolagem horizontal. `npm run lint`/`build` NÃO EXECUTADOS (sandbox).

### 29.6 Pendências não bloqueantes

- Meu progresso mantém percentuais inteiros fora da recomendação (59% × 59,8% no Dashboard).
- Gerações em destaque podem ficar abaixo da dobra da lista de cinco.
- Estados raros (sem Pokédex, falha da 5211, nível 10, várias Pokédex, lacunas, mudança de objetivo, séries longas) sem exercício com dados reais.
- Performance medida só no servidor de desenvolvimento.
- **Próximo incremento: Dashboard Valor** (depois do commit deste checkpoint). Etapa 3 **não** concluída.

## 30. Dashboard Valor — descoberta funcional, contrato analítico e proposta de UX — DASH-V1-07 (2026-12-04)

**Natureza:** só investigação e documentação. Nada implementado; nenhum SQL, job, migration ou mudança de metodologia. Tudo nesta seção é **PROPOSTO**, salvo o que está marcado como **[V]** (evidência verificada) ou como decisão já aprovada em outro documento (citada). Checkpoint de partida: `42ce408` (Dashboard Pokédex) = `origin/main`, árvore limpa.

### 30.1 Fontes investigadas e diagnóstico [V]

| Tema | Evidência | Fonte |
|---|---|---|
| Fonte de preço | Uma só ativa: **JustTCG** (USD, mercado internacional agregado), refresh diário por Set (dispatcher `*/5`, `frequency_days = 1`); preço manual por carta + condição com precedência AUTOMÁTICO > MANUAL > SEM PREÇO | `05f` §A/§B; ADR-029/032; `log.md` (3967/3968) |
| Câmbio | PTAX Venda do BCB, uma linha por dia útil, sem taxa artificial; conversão **na leitura** pela última PTAX com `rate_date ≤` data da observação; sem taxa → `FX_RATE_UNAVAILABLE`, nunca zero. Primeira cotação 03/08/2026; última **03/12/2026** (85 cotações; cron 22:00 UTC dias úteis) | `05f` P9/P10/P13.4; LIVE 2026-12-04 |
| Granularidade | Mapeamento por carta → produto = printing + idioma (`card_variant_id` liga só o acabamento) → observação = produto × condição × tipo × moeda × mercado × data. Idioma do produto quase sempre `UNDETERMINED` | `05f` §`pricing_product`/`pricing_observation` |
| Referência aplicada ao exemplar | **3983/3989** `get_card_variants_pricing_summary`: MARKET/NM mais recente da própria variante (`VARIANT`); senão o preço geral da carta pela hierarquia de printing + manual (`CARD_FALLBACK`, sinalizado). Condição real e idioma do exemplar **não** entram | `05f` 1.67, V1-09 |
| Atualização | Histórico só por **mudança real de preço** (P14.3); "desatualizada" é sinal de apresentação (> 14 dias); nenhuma regra de banco descarta preço antigo | `05f` P14.3, V1-09 |
| Falha × ausência | Falha de leitura nunca vira zero nem "sem cotação"; blocos de 100, 2 simultâneos, 1 retentativa em 57014; R1-C é **tudo ou nada** (bloco indisponível → sem total) | `05f` Pricing Resilience; §15 |
| Leituras do titular | `get_card_pricing_snapshot` (último preço por carta), `get_card_variants_pricing_summary`, `get_cards_pricing_summary`, `get_my_binder_value_groups`, `get_my_favorite_reference_value`, `get_my_inventory_*`. **Nenhuma leitura do titular devolve histórico de preço**; o histórico só sai por RPCs `admin_*` (proibidas ao colecionador, D7.4) | LIVE `pg_proc` 2026-12-04 |
| Inventário | `physical_card` = **um registro por exemplar** (sem coluna de quantidade), com `created_at`/`updated_at`, condição e local; **sem data nem custo de aquisição; exclusão não deixa rastro**; nenhum log de entradas/saídas do acervo (os eventos existentes são de fichário e de posições da Pokédex) | LIVE `information_schema` 2026-12-04 |
| Histórico patrimonial | **Não existe** tabela de fotografia patrimonial (existem `collection_completion_snapshot` e `pokedex_progress_snapshot`, precedentes técnicos) | LIVE 2026-12-04; §6.4 |
| Profundidade de preço do acervo real (todas as variantes possuídas, agregado) | 1.941 variantes possuídas; 1.799 com NM da própria variante; com histórico ≥ 7 d: 1.799; ≥ 30 d: **1.787 (92%)**; ≥ 90 d: **1.573 (81%)**; anterior a 03/08/2026: 1; atualizadas nos últimos 14 dias: 1.773; mediana de 71 observações por variante | LIVE 2026-12-04 (leitura agregada) |
| Valor exibido hoje (Visão geral, titular) | R$ 17.193,45 · cobertura **99,8%** dos exemplares (4.391 preço da variante + **398 preço geral da carta** + 9 sem cotação = 4.798) · 52 Card Sets com valor, 1 sem cotação · Top 3 por referência unitária | navegador 2026-12-04 |

### 30.2 Metodologia atual do valor estimado [V]

- **Regra D7.6 / R1-C:** Σ (referência NM em BRL × exemplar físico) do **acervo inteiro do titular**, independente de coleção (cada exemplar uma vez — não há duplicação entre coleções; alocação 0..1); centavos; sem cotação ou ≤ 0 fica **fora da soma** (nunca zero) e a cobertura é sempre informada; fallback entra e é sinalizado.
- **Composição na Visão geral (DASH-V1-02):** uma leitura 5160 + 5159 + 3989 projeta R1-C (valor, cobertura, valor por Set) e R1-F (Top 10 por **referência unitária**; o Dashboard mostra 3). Não é um contrato patrimonial completo: não há data de referência única, nem frescor exibido, nem leitura de idioma/condição.
- **Data de referência:** cada exemplar usa a observação mais recente da sua variante, convertida pela PTAX do dia daquela observação — o total mistura datas; hoje não existe uma "data do valor" única.

### 30.3 Definições patrimoniais propostas

| Termo | Definição proposta |
|---|---|
| Preço de referência | Última observação MARKET/NM da variante (ou da carta, no fallback) na fonte ativa, em BRL pela PTAX do dia da observação |
| Valor atribuído a um exemplar | A referência da sua variante — **igual para todos os exemplares da variante**, independente de condição real e idioma |
| Valor de um conjunto | Σ dos valores dos exemplares cotados do conjunto, com a cobertura do conjunto |
| **Valor estimado conhecido** (indicador principal) | Σ dos exemplares cotados do acervo do titular; rótulo "valor estimado", nunca "valor de venda", "liquidação" ou "rentabilidade" |
| Exemplar sem avaliação | Sem nenhuma referência utilizável: fora da soma, contado na cobertura; o total é "parcial" quando houver |
| Base de preço | `Variante` · `Carta (fallback)` · `Sem cotação` — sempre visíveis juntas |
| Frescor | Idade da referência mais antiga usada (ou distribuição: ≤ 3 d / ≤ 14 d / > 14 d) |
| Data do valor | "Referências observadas até dd/mm · PTAX de dd/mm" (a mais recente de cada), nunca uma data única inventada |

**Respostas às 10 questões do §7 do pedido:** (1) todo exemplar físico do titular; (2) referência NM da variante, senão a da carta (sinalizada); (3) um exemplar = uma unidade (não há quantidade agregada); (4) fora da soma, contados e comunicados; (5) entram com sinal "desatualizada" (> 14 d); nenhuma exclusão automática (proposta de produto, Q-V7); (6) BRL; (7) data das referências e da PTAX, como acima; (8) "quanto o seu acervo cotado vale pela referência internacional NM, em reais"; (9) NM para todos, referência internacional, fallback, sem cotação, frescor; (10) sim — é a mesma conta do R1-C, reproduzível pelos relatórios do Meu acervo.

### 30.4 Cobertura — qual métrica acompanhar

Indicadores existentes **não equivalentes**: variantes do catálogo com NM (91,8%), variantes possuídas com NM próprio (1.799 / 1.941), **exemplares com referência utilizável (99,8%)**, exemplares com preço da própria variante (91,5%), Card Sets com cotação (52 de 53).

**Proposta:** a métrica de confiança do titular é **exemplares cotados / exemplares do acervo**, sempre decomposta em *preço da variante · preço geral da carta · sem cotação* (o 99,8% sozinho esconde que 8,3% vêm do fallback), acompanhada do **frescor**. Cobertura em **valor** não é calculável (o valor do que não tem cotação é desconhecido) e não deve ser estimada. **Nenhum "índice de confiança" sintético** sem metodologia aprovada.

### 30.5 Composição patrimonial — disponibilidade

| Dimensão | Disponível hoje? | Observação |
|---|---|---|
| Valor por Card Set | **Sim** (R1-C; Visão geral mostra 3 + outros) | Ranking completo e participação sobre o valor cotado |
| Valor por expansão (bloco/série) | Viável sem SQL nova se a leitura do acervo trouxer a expansão do Set — **a verificar** na implementação | Agrupamento puro de apresentação |
| Valor por raridade / idioma | **Sim** (R1-H — 5160 + 5159 + 5355 + 3989, com coluna de cobertura e "Baixa cobertura" < 50%) | Homologado no Meu acervo |
| Valor por coleção / alocado × sem coleção | Parcial (R2-E/F2-1 por coleção; `get_my_binder_value_groups`) | Soma por coleção exige uma leitura por coleção |
| Valor por condição | **Não recomendar** | Referência é sempre NM: o valor "por condição" seria a contagem de exemplares × NM, enganoso |
| Concentração (Top 10 / Top 50 / Pareto) | **Sim, sem SQL nova** (valor por item já calculado na leitura única) | Responde "quanto do valor está em poucas cartas" |
| Quantidade × valor | **Sim** (exemplares por Set já presentes) | Mostra Sets com poucas cartas e muito valor |

### 30.6 Cartas de maior valor — unitário × contribuição

[V] O R1-F (e a Visão geral) ordena por **referência unitária** (uma linha por variante + idioma; a quantidade não interfere) e mostra "valor das cópias" à parte. **Proposta para o Valor:** o ranking principal passa a ser por **contribuição ao valor do acervo** (referência × exemplares da variante + idioma), que é o que responde "onde está o meu patrimônio"; o preço unitário aparece em cada linha e a "carta mais cara" vira um destaque único (não um segundo ranking). Assim o Valor não duplica as 3 cartas da Visão geral. Cada linha: arte, identidade (Set · número), variante/idioma, exemplares, unitário, contribuição, participação, base de preço e frescor; abre a carta no acervo.

### 30.7 Série histórica e decomposição

[V] Existe: histórico de **preço** por produto/condição (por mudança, desde 08/2026 para o acervo real) e PTAX diária desde 03/08/2026. Não existe: histórico de inventário (saídas sem rastro; sem data de aquisição), nem fotografia patrimonial.

| Efeito | Separável hoje? | Como, quando houver fundação |
|---|---|---|
| **Mercado** (preço em USD) | Calculável para o **acervo de hoje** com preços do passado — mas **exige leitura nova do titular** (nenhuma RPC do colecionador devolve histórico) | Σ exemplares atuais × (preço USD agora − preço USD em D) |
| **Câmbio** | Calculável à parte (PTAX agora × PTAX em D) — sem isso, a variação em BRL mistura mercado e câmbio | Separar USD × taxa |
| **Inventário** (entradas/saídas) | **Não** — saídas não deixam rastro e não há data de aquisição | Log de entradas/saídas ou fotografia diária com vetor de itens |
| **Cobertura** (ganhar/perder preço) | **Não** retroativamente | Fotografia com a base de preço por item |
| **Metodologia** (regra, fallback, mapeamento) | **Não** retroativamente | Versão da regra gravada na fotografia (padrão P8-H `rule`) |

**Regras de integridade (propostas, alinhadas à P8-H):** nada antes da primeira observação; nunca o inventário atual projetado no passado como se fosse o acervo daquela data (o "efeito de mercado" deve ser rotulado como tal: *"o seu acervo de hoje, a preços de D"*); nunca chamar variação de **rentabilidade** (não há custo de aquisição); lacunas ditas como lacunas.

### 30.8 Registro patrimonial prospectivo (F1 / Q-03) — proposta funcional

Q-03 já está **APROVADO como necessidade** (2026-12-03); a especificação não existe. Três alternativas:

| | O que grava | Permite | Custo | Recomendação |
|---|---|---|---|---|
| **A — só totais diários** | Por titular e dia: valor estimado BRL, total em USD, PTAX usada, exemplares (total, variante, fallback, sem cotação), versão da regra | Curva do "valor observado" | Muito baixo | Insuficiente sozinho: não explica a variação |
| **B — totais + vetor de itens por mudança** | A + (variante, idioma, exemplares, referência USD, base) só quando algo muda (padrão "por mudança" da P8-H/P14.3) | Decomposição completa mercado × câmbio × inventário × cobertura entre duas fotografias | Médio (≈ 2 mil itens por titular, gravados por diferença) | Completa, mais pesada |
| **C — totais diários + log de entradas/saídas do acervo** | A + evento por criação/exclusão de exemplar (data, variante, idioma) | Inventário exato em qualquer data após a ativação; com o histórico de preço já existente, decompõe mercado × inventário; câmbio pela PTAX | Baixo–médio; o log também serve a outros produtos (atividade do acervo, "adicionadas no mês") | **Recomendada** (com a versão da regra e a base de preço no total diário para tratar cobertura e metodologia) |

Requisitos comuns: captura diária (como R2-F/P8-H), idempotente, só do titular, sem custo de aquisição nem "rentabilidade"; a curva começa no dia da ativação ("cada dia sem captura é histórico perdido", §10); mudança de metodologia ou de cobertura vira marcador na série, nunca variação de valor silenciosa; comparabilidade só entre registros com a mesma versão de regra (ou com o efeito isolado). **Implementação depende de autorização própria (SQL, job, RLS, harness)** — fora desta rodada.

### 30.9 Matriz de indicadores

Destinos: **V1-AGORA** = implementar na V1 sem SQL nova · **V1-DECISÃO** = V1 após decisão do proprietário · **FUNDAÇÃO** = depende de nova fundação/leitura · **V2** · **NÃO**.

| # | Indicador | Pergunta / benefício | Público | Fonte | Definição | População | Cobertura | Limitações | Atualização | Visualização | Destino operacional | Custo de leitura | Prioridade · Classe |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| I-1 | Valor estimado conhecido | Quanto vale meu acervo? | Todos | R1-C (5160+5159+3989) | Σ referência NM BRL dos exemplares cotados | Acervo do titular | 99,8% exemplares | NM, internacional, fallback | Diária (fonte) | Número herói | Relatório Valor estimado total | Alto (leitura única, ~3,5 s dev) — compartilhada com a Visão geral | P0 · **V1-AGORA** |
| I-2 | Cobertura por base | Quanto confiar? | Todos | R1-C | exemplares variante / fallback / sem cotação | idem | — | Cobertura em valor não existe | Diária | Barra de 3 segmentos | "Sem cotação" no acervo | Incluído no I-1 | P0 · **V1-AGORA** |
| I-3 | Frescor das referências | Os preços são recentes? | Todos | 3989 (data da observação) | Distribuição ≤ 3 d / ≤ 14 d / > 14 d e a mais antiga | Exemplares cotados | — | Data por variante [V] — a 3989 devolve `observed_at` e o inventário do relatório já o carrega (`SetInventoryPriceInput.observedAt`) | Diária | Linha + chip | — | Incluído | P0 · **V1-AGORA** |
| I-4 | Data do valor | De quando é esse número? | Todos | 3989 + PTAX | Última observação usada · última PTAX | — | — | Não é data única | Diária | Texto curto | — | Incluído | P1 · **V1-AGORA** |
| I-5 | Valor por Card Set (ranking completo) | Onde está o valor? | Todos | R1-C | Σ por Set + participação no valor cotado | Sets do acervo | Por Set | Participação "do valor cotado" | Diária | Barras horizontais com quantidade × valor | Relatório Valor por Set do acervo | Incluído | P0 · **V1-AGORA** |
| I-6 | Concentração (Top 10 / Top 50 / curva) | O valor está em poucas cartas? | Médio/avançado | Itens da leitura única | Participação acumulada dos itens por contribuição | Itens cotados | — | Só o cotado | Diária | Curva de Pareto compacta + 2 números | Ranking por contribuição | Incluído | P1 · **V1-AGORA** |
| I-7 | Cartas por contribuição | Quais cartas sustentam o patrimônio? | Todos | Itens da leitura única | referência × exemplares | Itens cotados | — | Mesmo preço para todas as condições | Diária | Lista com arte (5–10) | Carta no acervo | Incluído | P0 · **V1-AGORA** |
| I-8 | Carta mais cara (unitário) | Qual a joia? | Todos | R1-F | Maior referência unitária | Itens cotados | — | — | Diária | Destaque único | Carta no acervo | Incluído | P2 · **V1-AGORA** |
| I-9 | Valor por raridade / idioma | Como o valor se distribui? | Médio | R1-H (+5355) | Σ por faixa + cobertura da faixa | Acervo | Por faixa | "Baixa cobertura" < 50% | Diária | Barra empilhada ou lista | Relatório Distribuição | +1 leitura leve (5355) | P2 · **V1-DECISÃO** (risco de excesso) |
| I-10 | Valor alocado × sem coleção / por coleção | Quanto do valor está organizado? | Médio | R2-E / binder value | Σ por coleção | Coleções próprias | — | Uma leitura por coleção | Diária | Barra | Coleção | Médio–alto | P3 · **V1-DECISÃO** |
| I-11 | Valor das repetidas | O excesso vale quanto? | Médio | R1-G | Σ das cópias além da 1ª | Acervo | — | Sem marketplace | Diária | Número + link | Relatório Repetidas | Incluído | P3 · **V1-DECISÃO** |
| I-12 | Efeito de mercado 7/30/90 d (USD e câmbio separados) | O mercado mexeu no meu acervo? | Médio/avançado | Histórico de preço + PTAX | Acervo atual × preço em D vs. agora | Variantes com histórico em D (30 d: 92%; 90 d: 81%) | Ver ao lado | Não é evolução real; exige **leitura nova do titular** | Diária | Número + mini-série rotulada "acervo de hoje a preços de D" | Movimentos relevantes | Alto (1,76 M observações; ponto no tempo por variante) | P2 · **FUNDAÇÃO (leitura)** |
| I-13 | Movimentos relevantes (O-06) | O que mais subiu/caiu? | Avançado | idem I-12 | Maiores variações com piso de valor | idem | idem | Volatilidade de cartas baratas | Diária | Lista | Carta | Alto | P3 · **FUNDAÇÃO (leitura)** |
| I-14 | Evolução patrimonial real | Meu patrimônio cresceu? | Todos | F1 (§30.8) | Série de fotografias + decomposição | A partir da ativação | — | Começa vazia | Diária | Série + decomposição | — | Baixo depois de gravado | P1 · **FUNDAÇÃO** |
| I-15 | Custo estimado para completar (O-07) | Quanto falta investir? | Set/Master Set | Faltantes × referência | Σ referência das posições faltantes | Coleções com objetivo | Cobertura das faltantes | Referência ≠ preço de compra | Diária | Por coleção | Faltantes | Médio | P3 · **V2** (Q-11) |
| I-16 | Valor por condição | — | — | — | — | — | — | Referência é NM | — | — | — | — | **NÃO** |
| I-17 | Rentabilidade / lucro | — | — | — | — | — | — | Sem custo de aquisição | — | — | — | — | **NÃO** |
| I-18 | Índice sintético de confiança | — | — | — | — | — | — | Sem metodologia aprovada | — | — | — | — | **NÃO** (até decisão) |

### 30.10 Composição visual — alternativas

| | Estrutura | Avaliação |
|---|---|---|
| **A — Patrimônio explicado (recomendada)** | 1. **Panorama patrimonial** (valor, cobertura em 3 bases, frescor, data) · 2. **Onde está o valor** (Sets: quantidade × valor) ‖ **Concentração** (Pareto + Top 10/Top 50) · 3. **Cartas que sustentam o patrimônio** (por contribuição, com arte) ‖ **Qualidade da estimativa** (fallback, sem cotação, desatualizadas, NM/internacional — com links para agir) | Responde as perguntas na ordem natural; cada bloco uma pergunta; sem área vazia; reaproveita a leitura única |
| B — Concentração em destaque | Pareto como herói, valor secundário | Interessante para avançados; confuso para iniciantes |
| C — Qualidade em destaque | Cobertura/frescor como herói | Correto, mas desloca a pergunta principal |

**Evolução na V1:** sem F1 e sem leitura de histórico, **não** haverá bloco de evolução vazio nem gráfico fictício. Se o I-12 for autorizado, ele entra como "Mercado sobre o seu acervo" rotulado; se a F1 for ativada, a curva aparece a partir do 1º registro (como a P8-H), com o estado "o registro começou em dd/mm". **DASH-UX-04:** a Visão geral continua com o resumo (valor + 3 cartas + 3 Sets); o Valor aprofunda (ranking completo, concentração, contribuição, qualidade) sem repetir os mesmos recortes. Direção visual: vidro moderado, dourado só no valor e no destaque, barras finas, nada de linguagem de trading (sem verde/vermelho de bolsa, sem candles, sem "lucro").

### 30.11 Diferenciação e Premium (sem monetização nesta rodada)

| Capacidade | Valor percebido | Retenção | Diferenciação | Potencial Premium | Dependência de terceiros | Complexidade |
|---|---|---|---|---|---|---|
| Transparência da cobertura e do frescor | Alto | Média | **Alta** (raro em apps de checklist) | Baixo (deve ser de todos) | JustTCG | Baixa |
| Concentração patrimonial | Médio | Média | Alta | Médio | JustTCG | Baixa |
| Cartas por contribuição | Alto | Média | Média | Baixo | JustTCG | Baixa |
| Histórico patrimonial confiável (F1) com decomposição | **Muito alto** | **Alta** | **Muito alta** | **Alto** | JustTCG + BCB | Média (fundação) |
| Efeito de mercado / movimentos | Alto | Alta | Média | Alto | JustTCG | Média (leitura nova) |
| Custo para completar | Alto | Alta | Alta | Alto | JustTCG | Média |
| Valor Brasil / por condição | Muito alto | Alta | Muito alta | Alto | **Fonte inexistente hoje** | Alta |

### 30.12 Segurança e performance

- **Segurança [V]:** todas as leituras propostas para a V1 já existem e são do titular (`auth.uid()` no banco; nenhum id vindo do cliente); nenhuma RPC `admin_*` (D7.4); coleções compartilhadas fora (Q-06). Valor patrimonial é dado sensível: nunca em URL, log ou compartilhamento; F1 exige RLS só do titular e nenhuma exposição a EDITOR/compartilhados. A dependência da JustTCG/BCB é de dados de referência (sem dado do usuário enviado).
- **Performance:** a leitura única do acervo com preços é a mais cara do Dashboard (~3,5 s em dev, §15, **não homologado**); o Valor deve **reaproveitá-la** (mesmo `React.cache`/composição da Visão geral) e carregar por blocos (`Suspense`), sem chamada a fornecedor externo na navegação. O I-12 exigiria consulta pontual no tempo sobre 1,76 M observações — exige SQL própria com plano de execução medido. A leitura agregada 5353 segue "em reavaliação" (§15).

### 30.13 Proposta recomendada para a V1 (PROPOSTO)

- **V1 do Valor (sem SQL nova):** I-1 a I-8 na composição A.
- **Em paralelo, decisão do proprietário:** especificar a **F1** (alternativa C) para que a captura comece o quanto antes — é a única forma de ter evolução real; e decidir se o I-12 (leitura nova) entra na V1.
- **Depois:** I-9/I-10/I-11 conforme espaço; I-12/I-13 com a leitura nova; I-14 quando houver registros; I-15 na V2.

### 30.14 Riscos

- Fallback (8,3% dos exemplares) e idioma internacional podem distorcer cartas pt-BR e variantes raras — mitigação: base de preço visível e por item.
- Cartas não-NM (98 exemplares em 2026-12-03) superestimadas — aviso NM (Q-04).
- PTAX indisponível em dias sem cotação → sempre a última anterior; total "tudo ou nada" pode deixar o painel sem número em falha parcial de preço.
- Leitura mais lenta do Dashboard; volume de observações cresce todo dia.
- Confundir "efeito de mercado" com "evolução do patrimônio" — rótulos obrigatórios.
- Cada dia sem F1 é histórico perdido.

### 30.15 Decisões pendentes do proprietário

| ID | Decisão | Recomendação |
|---|---|---|
| Q-V1 | Ranking principal por contribuição (unitário como destaque) | Sim |
| Q-V2 | Composição A | Sim |
| Q-V3 | Escopo V1 = I-1 a I-8 (I-9/I-10/I-11 depois) | Sim |
| Q-V4 | Especificar e autorizar a F1 (alternativa C) agora | Sim, rodada própria (SQL + job + RLS + harness) |
| Q-V5 | I-12 "efeito de mercado" na V1 (exige leitura nova) | Avaliar depois da F1 |
| Q-V6 | Separar câmbio do efeito de mercado (USD × PTAX) | Sim, quando houver I-12/F1 |
| Q-V7 | Tratamento de referência > 14 dias: manter na soma com sinal (vigente) ou excluir | Manter com sinal |
| Q-02, Q-04, Q-06, Q-11 | Já registradas (§11) | Mantidas |

### 30.16 Próximo incremento recomendado

**DASH-V1-07A — Dashboard Valor V1 (I-1 a I-8, composição A, sem SQL nova)**, depois das decisões Q-V1–Q-V3; em trilha separada, **F1 — especificação do registro patrimonial prospectivo** (Q-V4), por ser a dependência com custo de atraso irreversível.

## 31. Dashboard Valor V1 — "Patrimônio explicado" — DASH-V1-07A (2026-12-04)

**Estado:** IMPLEMENTADO / TESTADO (local). **Não homologado.** Sem SQL, RPC, migration, job ou dependência nova; metodologia de preço intocada.

### 31.1 Encaminhamentos aplicados (consultoria; sujeitos à aprovação do proprietário)

Q-V1 ranking por contribuição, maior preço unitário como destaque à parte · Q-V2 composição A · Q-V3 indicadores I-1 a I-8 · Q-V4 registro patrimonial prospectivo **não** implementado (especificação própria) · Q-V5 efeito de mercado fora · Q-V6 separação câmbio × preço internacional como requisito futuro · Q-V7 referências mantidas na soma; a idade da última **alteração** de preço não é tratada como idade da **verificação**.

### 31.2 Fontes e leitura

A MESMA leitura única da Visão geral (`readAcervoShowcase` → `readValueShowcase`: 5160 + 5159 + 3989 → `buildSetInventoryReport` → R1-C), com `React.cache` por requisição; `ValueShowcase` passou a expor também o inventário com preço por item (`inventory`, acréscimo sem efeito na Visão geral). Visão geral e Valor nunca são montados na mesma requisição (`?painel=`). Nenhuma consulta por exemplar, nenhum fornecedor externo na renderização. Só o titular (`auth.uid()` no banco), nada administrativo.

### 31.3 Indicadores, fórmulas e populações

| Bloco | Indicador | Fórmula / população |
|---|---|---|
| Panorama patrimonial | I-1 Valor estimado | R1-C: Σ (referência NM BRL × exemplares) dos itens cotados; centavos; sem cotação fora (nunca zero) |
| | I-2 Base de preço | exemplares com preço da variante · preço geral da carta · sem preço (somam o acervo); "Exemplares com referência" = cotados / acervo (`valueShareText`, truncado como na Visão geral) |
| | I-4 Referência temporal | "Calculado em dd/mm, hh:mm" (Brasília) — instante do cálculo |
| | Apoio | Cartas cotadas (itens = carta + variante + idioma) de distintos; Card Sets com valor de Sets; exemplares fora da soma |
| Onde está o valor | I-5 | Por Card Set com valor (ordem do R1-C): % do valor **cotado** (barra dourada) × % dos **exemplares do acervo** (barra cinza), mesma escala; seis visíveis, demais na rolagem; cada Set abre o Meu acervo filtrado |
| Concentração do valor | I-6 | Unidade = item (carta + variante + idioma), população = itens cotados; Top 10 e Top 50 por contribuição sobre o valor cotado; nº mínimo de itens que somam metade do valor; curva de Pareto (≤ 50 pontos) com a diagonal de distribuição igual |
| Cartas que sustentam o patrimônio | I-7 | Contribuição = referência por exemplar × exemplares do item; 8 primeiros (desempate: maior unitário, identidade); arte ampliável, nome abre o item no Meu acervo |
| | I-8 | Maior referência por exemplar, em destaque separado (marca quando também está na lista) |
| Qualidade da estimativa | I-2/I-3 + método | Três bases com o significado de cada uma; datas de última alteração; conversão PTAX; referência NM internacional |

### 31.4 Q-V7 — tempo e câmbio (o que é comprovável)

- **Data disponível:** `observed_at` da referência usada = data da **última alteração registrada** (a fonte grava preço só quando muda, P14.3). O painel diz "Últimas alterações de preço entre dd/mm/aaaa e dd/mm/aaaa" e "preço sem mudança não significa preço desatualizado". **Nenhuma contagem de "preços antigos"** é exibida; o sinal "Desatualizada > 14 dias" dos relatórios não é usado aqui.
- **Data de verificação:** existe só no estado operacional da fonte (`pricing_set_refresh_state`, administrativo); **não há leitura do titular** — não exibida.
- **Câmbio [V]:** a 3983/3989 converte cada observação pela última PTAX com `rate_date ≤` a data da observação; o total soma conversões de **datas diferentes**. O painel diz isso ("o total combina cotações de datas diferentes") e nunca usa "cotação de hoje". Metodologia não alterada.
- **Data da estimativa:** instante do cálculo da página.

### 31.5 Composição visual

Panorama (linha inteira) → Onde está o valor (7) · Concentração (5) → Cartas que sustentam o patrimônio (7, lista em 2 colunas quando cabe) · Qualidade da estimativa (5); < 46rem empilhado. Vidro e níveis dos painéis Acervo/Pokédex; dourado só no valor, na barra de valor e no destaque; cinza para exemplares; sem verde/vermelho, sem histórico, sem linguagem de compra/venda.

### 31.6 Evidências (2026-12-04)

- Conferência: valor **R$ 17.193,45** = Visão geral; 4.391 + 398 + 9 = **4.798** exemplares (= acervo); 99,8% com referência; 1.944 de 1.953 itens cotados; 52 de 53 Sets com valor (o 1º, Celebração de 30 Anos: 19,3% do valor e 9,1% dos exemplares; MEP: 14,5% do valor com 2,0% dos exemplares); Top 10 = 21,4%, Top 50 = 48,7%, metade do valor em 54 itens (2,7%); 1º por contribuição Mew ex (2 × R$ 372,72); maior unitário Mega Dragonite ex (R$ 698,85); alterações de preço entre 06/10/2026 e 04/12/2026.
- Testes 1.581/1.581 PASS (4 novos em `value-panel.test.ts`: contribuição × unitário, concentração, valor × exemplares por Set, datas; `value-showcase.test.ts` inalterado e PASS); typecheck, ESLint, detector e `git diff --check` PASS; `npm run lint`/`build` NÃO EXECUTADOS (sandbox).
- Navegador: 1920, 1366, 1024, 768 e 375 — sem rolagem horizontal nem elemento fora do cartão; claro e escuro; console limpo.
- Tempo (servidor de desenvolvimento, navegação completa, aquecido, 2 medições): fim da resposta transmitida do Valor ~3,1–3,6 s (primeiro byte ~0,6 s) × Visão geral ~2,9–3,0 s (primeiro byte ~0,5 s) — mesma ordem, uma única leitura. **Não homologado**; produção não medida.

### 31.7 Limitações e próximos passos

- Valor ainda depende da leitura mais lenta do Dashboard; sem leitura agregada nova (5353 em reavaliação).
- Total "tudo ou nada": falha de um bloco de preço deixa os cinco blocos sem número (comportamento do R1-C).
- Sem data de verificação do preço para o titular; sem histórico, efeito de mercado ou separação de câmbio (Q-V4–Q-V6).
- Próximos: homologação visual; especificação da F1 (registro patrimonial prospectivo, alternativa C).

## 32. Redesign visual premium e ampliação analítica do Dashboard Valor — DASH-V1-07B (2026-12-04)

**Estado:** IMPLEMENTADO / TESTADO (local). **Não homologado.** Metodologia de Pricing, leituras e regras de agregação intocadas; sem SQL, RPC ou dependência nova. Inclusão de V09 e V10 autorizada pelo proprietário nesta rodada.

### 32.1 Diagnóstico da V1 (07A)

Aparência de relatório operacional: barras horizontais repetidas (Sets e ranking), cartões sem diferenciação, galeria com artes pequenas em lista, curva de Pareto ocupando área com pouca informação, qualidade da estimativa como texto corrido, hierarquia fraca.

### 32.2 Dez indicadores

| ID | Indicador | Bloco | Fórmula / população | Visualização |
|---|---|---|---|---|
| V01 | Valor estimado | Panorama | R1-C (centavos; sem cotação fora) | número herói |
| V02 | Cobertura da avaliação | Panorama | exemplares variante · preço geral · sem preço (somam o acervo); nota "cobertura ≠ precisão" | barra segmentada compacta |
| V03 | Valor por Card Set | Composição | participação no valor cotado; Sets ≥ 3% (máx. 7) com ladrilho próprio, demais em "Outros N Card Sets"; Σ áreas = 100% | treemap "squarified" 4:3 (cada Set abre o Meu acervo); lista completa em divulgação progressiva |
| V04 | Peso no valor × peso físico | Composição | % do valor cotado × % dos exemplares do acervo, mesma escala; razão = valor ÷ físico (≥ 2× destacada; "não é valorização") | haltere (dumbbell) por Set do treemap |
| V05 | Top 10 / Top 50 | Concentração | por contribuição, itens cotados (carta + variante + idioma) | barra acumulada Top 10 · 11–50 · demais |
| V06 | Metade do valor | Concentração | menor nº de itens que soma 50% do valor cotado | número herói + % dos itens cotados |
| V07 | Cartas de maior contribuição | Cartas | referência por exemplar × exemplares; 10 primeiros | 3 em destaque com arte grande + faixa rolável 4–10 |
| V08 | Maior preço por exemplar | Cartas | maior referência unitária | selo na carta, se estiver no Top 10; senão cartão editorial ao lado |
| V09 | Perfil de preço por exemplar | Concentração | exemplares **cotados** por faixa da referência por exemplar: até R$ 1 · R$ 1–5 · R$ 5–20 · R$ 20–100 · acima de R$ 100 (limites "acima de … até …", centavos; sem lacuna/sobreposição); valor da faixa ÷ valor cotado; sem preço à parte | histograma com duas colunas por faixa (exemplares cinza, valor dourado) |
| V10 | Exposição ao preço geral | Qualidade | Σ valor dos itens com base `CARD_FALLBACK` (3983/3989 `price_basis`) ÷ valor cotado; exemplares à parte | barra monetária variante × preço geral + valores |

### 32.3 Validação de V09 e V10 (dados reais, 2026-12-04)

- **V09:** existe referência por exemplar (unitário do item, igual para todos os exemplares do item). Conta **exemplares físicos** cotados. Faixas: 2.582 (até R$ 1) · 1.921 (R$ 1–5) · 154 (R$ 5–20) · 101 (R$ 20–100) · 31 (> R$ 100) = **4.789 = exemplares cotados**; 9 sem preço à parte. As faixas propostas foram mantidas: a distribuição real é muito assimétrica (94% até R$ 5) e o par exemplares × valor mostra a inversão (as faixas altas têm poucos exemplares e muito valor). Revisão das faixas fica como decisão do proprietário.
- **V10:** a base de cada referência vem do próprio contrato de preço (sem estimativa). Preço geral da carta = **R$ 1.011,40 (5,9% do valor) em 398 exemplares (8,3%)**; variante = R$ 16.182,05 (94,1%). Comunicado como "menos específico, não necessariamente errado"; sem índice de confiança.

### 32.4 Alternativas avaliadas

- **V03:** A treemap compacto (**escolhido**: área proporcional real, agrupamento "Outros" evita ladrilhos minúsculos; rótulos se adaptam ao tamanho do ladrilho) · B composição editorial (boa para poucos Sets, perde a noção de parte do todo) · C barras reforçadas (rejeitada: era o problema da V1).
- **V04:** integrado ao treemap como haltere — duas medidas comparáveis na mesma escala, sem gráfico novo de Sets.
- **V05/V06:** Pareto substituído por barra acumulada de três faixas + número "metade do valor" (mesma informação em ~1/3 da altura).
- **V07/V08:** pódio de 3 com arte grande + faixa compacta rolável (evita galeria alta); unitário como selo quando coincide (sem repetir arte).
- **Qualidade:** síntese visual (V10) + chips do método + detalhes em `<details>` (NM/idioma/condição, PTAX por data, datas = alteração).

### 32.5 Composição final

Panorama (inteiro) → Composição patrimonial 7 · Concentração e perfil de preço 5 → Cartas em destaque 8 · Qualidade da estimativa 4. Entre 46 e 72rem cada bloco ocupa a largura inteira (os pares ficariam estreitos); < 46rem empilhado. Dentro dos blocos: treemap e halteres lado a lado a partir de 40rem; concentração e histograma lado a lado a partir de 44rem; pódio vertical abaixo de 64rem e em lista abaixo de 36rem. **Desvio do sugerido:** V09 foi para o bloco de Concentração (perfil de preço é distribuição do valor) e o de Qualidade ficou com V10 — equilibra as alturas das faixas (1920: 381/381 e 356/356; 1366: 392/392 e 460/460).

### 32.6 Evidências (2026-12-04)

- Conferência: valor R$ 17.193,45 (= Visão geral); 4.391 + 398 + 9 = 4.798; Σ faixas V09 = 4.789 cotados; V10 R$ 16.182,05 + R$ 1.011,40 = R$ 17.193,45; treemap: ME5.5 19,3% · ME2.5 15,1% · ME1 14,6% · MEP 14,5% · ME2 7,2% · ME4 6,8% · ME3 6,5% · Outros 45 Sets 15,5% = 100%; MEP 14,5% do valor × 2,0% dos exemplares (7,1×); Top 10 21,4% · 11–50 27,3% · demais 1.894 itens 51,2%; metade do valor em 54 itens (2,7%).
- Testes 1.584/1.584 PASS (7 no painel: contribuição × unitário, concentração, Sets valor × exemplares, datas, V09 limites e soma, V10 ≠ participação em exemplares, treemap com área proporcional e "Outros"); typecheck, ESLint, detector (texto em gradiente removido) e `git diff --check` PASS; `npm run lint`/`build` NÃO EXECUTADOS (sandbox).
- Navegador: 1920, 1366, 1024, 768 e 375 sem rolagem horizontal nem elemento fora do cartão (a faixa 4–10 rola por dentro); claro e escuro; console limpo.
- Tempo (dev, aquecido, fim da resposta transmitida): ~3,9 s numa medição a 1366 (07A: 3,1–3,6 s) — a leitura é a mesma; os cálculos novos são em memória sobre ~1.950 itens. **Não homologado.**

### 32.6a Ajuste do proprietário — Concentração sem espaço vazio (2026-12-04)

O bloco "Concentração e perfil de preço" passou a empilhar a concentração (54 cartas, barra Top 10/11–50/demais) e o histograma, e o histograma cresce para ocupar a altura que o vizinho (Composição) define — sem área vazia no rodapé. Lado a lado só quando o bloco tem ≥ 60rem. Medido: espaço abaixo do conteúdo = só o respiro do cartão (19 px) em 1920, 1366, 1024 e 375; sem rolagem horizontal; console limpo.

### 32.6b Ajuste do proprietário — altura da faixa Composição · Concentração (2026-12-04)

Treemap limitado a 13,5rem de altura; lista "Peso no valor × peso físico" com cinco Sets visíveis e os demais na rolagem; histograma com altura mínima de 4rem e respiros menores. Faixa: 1920 px 381 → 337 px; 1366 px 392 → 337 px; 1024 px 336/337; sem rolagem horizontal; console limpo.

### 32.6c Ajuste do proprietário — lista de Sets ao lado da Composição; Concentração em linha própria (2026-12-04)

A lista "Todos os Card Sets com valor" saiu do painel recolhível da Composição e virou o bloco **Valor por Card Set** ao lado dela (7 · 5), com cabeçalho Card Set · Valor · % valor · % ex. e rolagem própria (acompanha a altura da Composição; mínimo de 10rem). **Concentração e perfil de preço** passou para a linha seguinte, em largura inteira (concentração e histograma lado a lado). Cartas · Qualidade seguem abaixo. Medido: faixa Composição · lista 282 px (1920) e 293 px (1366); Concentração 216 px; sem rolagem horizontal; console limpo.

### 32.6d Ajuste do proprietário — composição final das linhas (2026-12-04)

1. Panorama patrimonial (inteiro) · 2. Composição patrimonial 7 · Valor por Card Set 5 · 3. **Concentração e perfil de preço 7** (concentração e histograma juntos, empilhados; o histograma cresce até a altura da linha) · **Qualidade da estimativa 5** · 4. **Cartas em destaque** (linha inteira). Medido: linhas 282 / 356 / 348 px em 1920 e 293 / 356 / 348 px em 1366, sem espaço vazio no rodapé de Concentração e Qualidade (só o respiro do cartão); 46–72rem e celular empilhados; sem rolagem horizontal; console limpo.

### 32.6e Ajustes do proprietário — Cartas em destaque (2026-12-04)

- **Ordem por preço por exemplar** (decisão do proprietário): o bloco passa a ordenar os 10 itens pela referência NM por exemplar (`unitRanking`; desempate por contribuição e identidade). Substitui, neste bloco, o encaminhamento Q-V1 (contribuição); a contribuição continua visível em cada item ("2 ex. · R$ 757,00") e na Concentração. Como o 1º já é o maior unitário, o selo e o cartão "Maior preço por exemplar" foram retirados. Observação: o critério coincide com o Top 3 da Visão geral (R1-F) nas três primeiras posições.
- **Uma linha só:** as 10 cartas na mesma prateleira (3 em destaque, maiores e com borda dourada; 7 menores), com uma linha vertical discreta separando os dois grupos; abaixo da largura mínima a prateleira rola por dentro.
- **Altura reduzida:** artes 6,25rem (destaque) e 4,25rem; bloco 348 → 331 px em 1920/1366.
- **Número da posição não cortado:** respiro à esquerda e `scroll-padding` na prateleira.
- **Linha e 4ª carta:** a linha fica na borda da 4ª coluna, equidistante do conteúdo da 3ª (~14 px) e da arte da 4ª (~18 px); colunas de destaque mais justas (1,2fr) para não sobrar vazio.

### 32.7 Limitações e questões abertas

- Faixas de V09 propostas, não homologadas; treemap agrupa Sets < 3% (detalhe na lista completa).
- Selo "Maior preço por exemplar" depende de o item estar no Top 10; senão aparece o cartão editorial (não exercitado com os dados reais).
- Estados raros (todos genéricos, um Set só, sem arte) cobertos por código e testes puros, não por dados reais.
- Decisões do proprietário: homologação visual; faixas de V09; manter a razão "×" em V04.

## 33. Fechamento do Dashboard Valor — DASH-V1-VALUE-CLOSEOUT-01 (2026-12-04)

### 33.1 Estado

| Dimensão | Estado |
|---|---|
| DASH-V1-07 — Dashboard Valor (descoberta §30, 07A §31, 07B §32 e ajustes diretos do proprietário §32.6a–e) | IMPLEMENTADO · TESTADO (local) · **VISUAL HOMOLOGADO pelo proprietário em 04/12/2026** |
| Homologação funcional integral | **Não declarada.** Números conferidos ao vivo contra a Visão geral e por reconciliação interna (um titular); estados raros só por testes puros |
| Versionamento | Não commitado; `npm run lint`/`build` pendentes no Windows |

A composição homologada é a **final** abaixo (galeria horizontal de dez cartas incluída); as composições do 07A (lista de barras, Pareto, galeria em lista) e as intermediárias do 07B (Concentração ao lado da Composição, lista de Sets recolhível, pódio de 3 + faixa, ranking por contribuição em Cartas) são histórico.

### 33.2 Composição final homologada

1. **Panorama patrimonial** (linha inteira): valor estimado (V01), cobertura em três bases com a nota "cobertura ≠ precisão" (V02), cartas cotadas, Card Sets com valor, instante do cálculo.
2. **Composição patrimonial** (7) — treemap por Card Set (V03) + halteres peso no valor × peso físico com razão (V04), cinco Sets visíveis e rolagem · **Valor por Card Set** (5) — lista completa com valor, % do valor cotado e % dos exemplares, rolagem própria.
3. **Concentração e perfil de preço** (7) — metade do valor (V06), barra Top 10 · 11–50 · demais (V05) e histograma de faixas de preço por exemplar (V09), juntos · **Qualidade da estimativa** (5) — exposição monetária ao preço geral (V10), chips do método e detalhes progressivos (NM/idioma/condição, PTAX por data, datas = alteração).
4. **Cartas em destaque** (linha inteira) — dez cartas numa faixa horizontal, as 3 primeiras maiores (borda dourada) separadas das 7 seguintes por linha vertical discreta; rolagem horizontal interna em telas estreitas; arte ampliável e nome que abre o item no Meu acervo (V07; V08 = 1ª posição).
5. Entre 46 e 72rem e no celular, empilhado nessa ordem.

### 33.3 Q-V1 revisada — APROVADA (proprietário, 04/12/2026)

- **Cartas em destaque:** ordem pela **referência NM por exemplar** (preço unitário), decrescente; desempate por contribuição e identidade (`unitRanking`). A contribuição aparece como informação complementar ("N ex. · R$ …") e a participação no valor nas 3 primeiras.
- **V08:** o maior preço unitário é a 1ª posição — sem destaque duplicado.
- O Top 3 pode coincidir intencionalmente com o da Visão geral (R1-F usa o mesmo critério).
- **Concentração (V05/V06) continua por contribuição** (referência por exemplar × exemplares). Preço unitário, contribuição, participação patrimonial e rentabilidade (inexistente) não se confundem.

### 33.4 Indicadores — definições finais

| ID | Definição | População / unidade |
|---|---|---|
| V01 | Σ referência NM (BRL) × exemplares cotados (R1-C, centavos) | exemplares físicos do titular, uma vez cada |
| V02 | exemplares com preço da variante · preço geral da carta · sem preço; % = cotados ÷ acervo | exemplares |
| V03 | participação de cada Card Set no valor cotado; ≥ 3% (máx. 7) com ladrilho, demais em "Outros" | Card Sets com valor |
| V04 | % do valor cotado × % dos exemplares do acervo; razão = valor ÷ físico | Card Sets |
| V05 | participação acumulada no valor cotado das 10 e 50 maiores **contribuições** | itens (carta + variante + idioma) cotados |
| V06 | menor nº de itens que soma 50% do valor cotado | itens cotados |
| V07 | 10 itens por **referência por exemplar** | itens cotados |
| V08 | maior referência por exemplar = 1ª posição de V07 | itens cotados |
| V09 | exemplares cotados por faixa da referência por exemplar (até R$ 1 · 1–5 · 5–20 · 20–100 · > 100; "acima de … até …", centavos) + valor da faixa | exemplares cotados; sem preço à parte |
| V10 | Σ valor dos itens com base `CARD_FALLBACK` ÷ valor cotado | valor (não quantidade) |

Metodologia preservada: JustTCG, referência NM internacional, PTAX de venda do dia de cada preço (o total combina cotações de datas diferentes), fallback para o preço geral da carta, sem preço fora da soma (nunca zero), contagem única de exemplares, só o titular. Data disponível = última **alteração** do preço (não a verificação); nenhum preço é classificado como desatualizado por isso. Valor estimado ≠ preço de venda garantido. **Histórico patrimonial prospectivo (F1) não implementado.**

### 33.5 Evidências do fechamento (2026-12-04, dados LIVE do titular)

- **Erro `unitRanking is not defined`:** reproduzido apenas em carregamento antigo durante a troca de import. Verificação nesta rodada: aba nova, console limpo, carregamento completo de `?painel=valor` → **nenhum erro**; navegação Valor → Visão geral → Valor pela barra de painéis → **nenhum erro**; o import `unitRanking` existe em `value-panel.tsx` e a função é exportada por `value-panel.ts`; typecheck PASS. Diagnóstico: erro transitório do HMR durante a edição, **não reproduzível**.
- **Conferência:** V01 R$ 17.399,15 = Visão geral; V02 4.391 + 398 + 9 = 4.798; V03 ladrilhos somam R$ 17.399,15; V04 MEP 14,6% do valor × 2,0% dos exemplares; V05 Top 10 21,5% · 11–50 27,3% · demais 51,1% (truncados); V06 54 itens (2,7% de 1.944); V07 709,68 > 378,50 > 337,16 > 332,49 > 319,97 > 310,40 > 256,89 > 236,50 > 215,63 > 215,44 (decrescente); V08 Mega Dragonite ex = 1º; V09 2.582 + 1.919 + 156 + 101 + 31 = 4.789 = cotados (9 fora); V10 R$ 16.373,53 + R$ 1.025,62 = R$ 17.399,15 (5,9% do valor em 8,3% dos exemplares). Imagens das 10 cartas carregadas.
- **Testes:** 1.585/1.585 PASS (8 no painel: contribuição × unitário, concentração, Sets valor × exemplares, datas, V09, V10, treemap, ranking por preço unitário; Visão geral `value-showcase`, `overview` e R1-C PASS). Typecheck, ESLint, detector e `git diff --check` PASS. `npm run lint`/`build` NÃO EXECUTADOS (sandbox).
- **Navegador:** 1920, 1366, 1024, 768 e 375, claro e escuro — sem rolagem horizontal da página; a faixa de cartas rola por dentro (375 px: 293 de 1.208 px); posição nº 1 inteira; 83 controles focáveis (links, botões, `summary`), nenhum fora da ordem de tabulação; 10 títulos de carta. Visão geral, Acervo, Coleções e Pokédex sem erro de bloco nem de console.
- **Segurança:** nenhuma alteração em `package.json`, `database/` ou `supabase/`; nenhum cliente privilegiado, RPC `admin_*` ou leitura nova — só a leitura do titular já usada pela Visão geral.
- **Desempenho (dev, aquecido, fim da resposta transmitida, 3 medições):** Valor 3,35–3,42 s (1º byte ~0,6 s) × Visão geral 3,04–3,09 s (1º byte ~0,55 s): +~0,3 s pelas agregações em memória e pelos blocos a mais, mesma leitura. **Não homologado**; produção não medida.

### 33.6 Pendências

- **Bloqueantes para o commit:** `npm run lint` e `npm run build` no Windows.
- **Não bloqueantes:** `contributionRanking`/`highestUnit` seguem exportados e testados, sem uso na interface; faixas de V09 como propostas da implementação; total "tudo ou nada" (R1-C); estados raros sem dados reais; F1 (histórico patrimonial) a especificar; performance de produção. Etapa 3 **não** concluída.

## 34. F1 — Histórico patrimonial prospectivo: descoberta, alternativas e contrato funcional — DASH-V1-F1-DISCOVERY-01 (2026-12-04)

**Natureza:** somente leitura e documentação. **Nada implementado; não existe nenhuma fotografia patrimonial real.** Legenda: **[E]** evidência observada (repositório ou LIVE, leitura) · **[H]** hipótese · **[R]** recomendação · **[D]** decisão pendente do proprietário. Q-03 (necessidade aprovada em 2026-12-03) continua sendo só a necessidade: nenhuma alternativa abaixo está aprovada para implementação. Ponto de partida: `main` = `origin/main` = `84904f9` (Dashboard Valor publicado), árvore limpa.

### 34.1 Fronteira funcional

| Conceito | Definição | Determinável? |
|---|---|---|
| Valor estimado do acervo (fechamento) | Σ das referências NM aplicáveis aos exemplares físicos do titular no corte do dia, pela regra canônica do R1-C | Sim, se a regra for executada no corte pela mesma implementação do Dashboard (§34.5) |
| Variação do valor | Fechamento(t1) − fechamento(t0) | Sim (duas fotografias) |
| Efeito de inventário | Entradas e saídas de exemplares | **Exato só com registro de movimentos** (hoje saídas não deixam rastro) |
| Efeito de preço (USD) | Mudança da referência na moeda de origem, itens mantidos | Exato **por convenção de ordem** (§34.6), com referência por item nos dois cortes |
| Efeito cambial | Mudança da taxa aplicada | Exato por convenção; **na regra atual a taxa muda só quando o preço é reobservado** (PTAX do dia da observação) — é "câmbio embutido nas novas observações", não "câmbio do dia" |
| Efeito de cobertura | Item sem referência que passa a ter (ou o contrário), troca variante ↔ preço geral | Sim, se a base de cada item for conhecida nos dois cortes |
| Efeito metodológico | Mudança da regra (fallback, hierarquia, conversão) | **Detectável** (impressão da regra), **não separável** do efeito de preço no mesmo intervalo; vira parcela própria "período com mudança de regra" |

Compra de cartas não é lucro; variação patrimonial não é rentabilidade (não há custo de aquisição).

### 34.2 Auditoria das fontes [E]

**Inventário (`physical_card`, LIVE 2026-12-04):** um registro por exemplar (sem coluna de quantidade); 4.798 exemplares, 1.953 itens, 4 inventários (1 com cartas). Cliente só tem `SELECT` (política `physical_card_select_own`); escrita só por RPC: entrada `add_physical_cards` e `bulk_register_physical_card_items` (lote/importação); saída **só** `remove_my_physical_card` (a FK de `collection_allocation` é `RESTRICT`: precisa desalocar antes); atualização só de condição (`set_my_physical_cards_condition`) e local (`set_physical_cards_storage`, `organize_my_collection_storage`). Variante e idioma — os dois únicos atributos que mudam o valor — **não são alterados** por nenhuma RPC (só entrada/saída). Condição não altera o valor (regra NM). Transferência entre coleções = `collection_allocation`, sem efeito patrimonial (o valor é do acervo inteiro). Gatilhos: só guarda de variante ativa, guarda de bolso e `updated_at`. **Saída não deixa rastro** (exceto `CARD_LEFT_BY_INVENTORY_EXIT` no histórico de fichário, só para cartas em fichário); **não há data nem custo de aquisição**; `created_at` = entrada. `inventory → auth.users` é `RESTRICT` (exclusão de conta exige processo próprio).

**Preço:** `pricing_observation` imutável, só inserção, **por mudança real** (P14.3); 1,78 M linhas, 1,18 GB, ~18–31 mil novas por dia. O refresh roda **o dia todo** (dispatcher a cada 5 min, um Set por vez) — não existe "fechamento de mercado". `observed_at` = instante da fonte; `created_at` = quando o MMKYU soube (atraso mediano ~2,9 h, máximo ~57 h na última semana). Nas 1.941 variantes possuídas, **64% dos variante-dia** tiveram nova observação NM nos últimos 30 dias (os preços mudam quase diariamente, muitas vezes em centavos). Referência aplicada (3983/3989): última MARKET/NM por `observed_at`, senão preço geral da carta (hierarquia de printing) + manual (19 preços manuais). Estados mutáveis que afetam a escolha: `pricing_product.is_active`/`card_variant_id`, status do mapeamento, preço manual. Última verificação do Set (`pricing_set_refresh_state.last_success_at`) existe, mas é administrativa.

**Câmbio:** `pricing_fx_rate` (PTAX Venda), uma linha por dia útil, só inserção, divergência nunca sobrescreve; job 22:00 UTC (19h de Brasília) em dias úteis — a PTAX de D chega na noite de D. A conversão usa a última PTAX com `rate_date ≤` data da observação: **o total combina taxas de datas diferentes** e uma variante sem nova observação conserva a taxa antiga.

**Metodologia:** a avaliação exibida é calculada **na aplicação (TypeScript)** — `buildSetInventoryReport` sobre 5160 + 5159 + 3989, centavos —, não no banco. Um fechamento noturno no banco exigiria a mesma regra em SQL: **risco de duas implementações divergirem** (§34.5). Precedentes reutilizáveis: R2-F (5358/5359) e P8-H (5401/5402) — fechamento por dia de Brasília, janela até 03h, fotografia por mudança, cobertura separada, impressão da regra, trava consultiva, rotinas internas, leitura só do titular, N1/N2.

### 34.3 Alternativas

| Critério | A — agregado diário | B — completo por exemplar/item | C — agregado + eventos | **D — híbrido (recomendada)** |
|---|---|---|---|---|
| Grava | totais por titular/dia | todos os itens com referência por dia | A + entradas/saídas | A + eventos + **referência diária por variante (compartilhada entre titulares)** + saldo inicial |
| Preserva | curva do valor observado | tudo | curva + movimentos | curva, movimentos, referência aplicada por variante em cada fechamento |
| Perde | qualquer explicação | nada | qual referência/base cada item usou (só reconstruível pelos preços, sujeita a estados mutáveis) | só o que não muda a avaliação |
| Reconstrução | nenhuma | total | parcial | **total** (inventário pelo saldo + eventos; referência pela tabela diária) |
| Decomposição | não | exata | aproximada | **exata por convenção** |
| Correção retroativa | invisível | visível | visível como evento | visível como evento |
| Manutenção | baixa | alta | média | média |
| Armazenamento (§34.8) | mínimo | **inviável em escala** | baixo | baixo–médio (a tabela de referência **não cresce com usuários**) |
| Processamento noturno | O(usuários × itens) | idem + escrita massiva | idem | referência 1×/dia (~38 mil variantes) + agregado por soma |
| Leitura no Dashboard | trivial | pesada | média | trivial (curva) / média (decomposição) |
| Risco operacional | baixo | alto | médio | médio |
| Escalabilidade | alta | baixa | alta | alta |
| Monetização | curva | completa | curva + movimentos | curva + movimentos + explicação (Premium) |
| Reversibilidade | alta | baixa | média | média |
| Dependência externa | JustTCG + BCB | idem | idem | idem |

### 34.4 Cenários (o que cada alternativa explica)

| Cenário | A | B | C | D |
|---|---|---|---|---|
| C1 entrada | só "valor subiu" | sim | sim (evento) | sim, valorada pela referência do dia |
| C2 saída/venda | só "valor caiu" | sim | sim | sim, valorada pela última referência conhecida (nunca "venda" nem preço de venda) |
| C3 transferência entre coleções | nada muda (correto) | idem | idem (não é evento patrimonial) | idem |
| C4 preço USD muda | "valor mudou" | sim | aproximado (preços reconstruídos) | sim |
| C5 PTAX muda, USD igual | invisível (e na regra atual o valor nem muda até nova observação) | sim | aproximado | sim, com essa semântica explícita |
| C6 preço passa a existir | mistura com mercado | sim | parcial | sim (cobertura) |
| C7 preço geral → variante | mistura | sim | não (base não gravada) | sim (base na referência diária) |
| C8 correção retroativa | invisível | aparece | evento de correção (saída + entrada) | idem; fechamento passado nunca é reescrito |
| C9 mudança de regra | invisível | detectável | detectável (impressão) | detectável; parcela "período com mudança de regra" |
| C10 execução perdida | lacuna | lacuna | lacuna | lacuna; **reconstrução controlada possível** (eventos + observações por `created_at` + taxas imutáveis), marcada como reconstruída — [D] |
| C11 preço repetido | nada (fonte não grava) | idem | idem | idem; "preço sem mudança ≠ desatualizado" |
| C12 lote grande | salto | sim | sim (lote identificado) | sim (lote identificado) |

### 34.5 Fechamento e integridade temporal [R]

1. **Significado:** "valor estimado conhecido ao fim do dia D" — o melhor conhecimento disponível no corte, não um fechamento sincronizado de mercado (o refresh é contínuo).
2. **Fuso:** `America/Sao_Paulo`, como R2-F/P8-H.
3. **Corte do inventário:** 00h00 de D+1; com o registro de eventos, o inventário no corte = atual − entradas após o corte + saídas após o corte (sem o registro, só o instante da leitura).
4. **Corte dos preços:** observações com `created_at` < corte (conhecimento, não `observed_at`), última por `observed_at` como na regra atual — reproduzível porque as observações são imutáveis.
5. **Câmbio:** a regra canônica (PTAX do dia da observação), lida com `created_at` < corte; a PTAX de D já existe no corte (chega 19h de D).
6. **Mistura temporal:** proibida por construção (tudo filtrado pelo mesmo corte).
7. **Atraso:** captura a partir de 00h20 (depois de R2-F 00h05 e P8-H 00h10); fechamento de D só vale até 03h00 de D+1; depois, lacuna.
8. **Reprocessamento:** nunca sobrescreve; chave (titular, dia); dia coberto = `skipped`.
9. **Conflito:** trava consultiva própria + chave primária.
10. **Mesma regra do Dashboard:** **pré-requisito** — uma função canônica de avaliação no banco, usada pelo fechamento e (depois) pela tela, ou um teste de paridade obrigatório no gate; sem isso o histórico diverge do número exibido.
11. **Mudança durante o processamento:** o corte por `created_at` isola.
12. **Metodologia:** impressão da regra (md5 das funções usadas + versão declarada da regra da aplicação) em cada fechamento; mudança = marcador, nunca ganho/perda.
13. **Cobertura:** exemplares por base (variante/preço geral/sem preço) e dias cobertos separados das fotografias; ausência nunca vira zero.
14. **Exclusões:** eventos guardam variante, idioma e instante (sem dado pessoal além do titular); exclusão de conta → cascata do histórico do titular.
15. **Idempotência:** captura do dia, gravação de eventos (id do exemplar + tipo), referência diária por variante (chave variante+dia).

### 34.6 Decomposição da variação [R]

Por item *i* (variante+idioma): quantidade *q*, preço na origem *p*, taxa *r*, valor unitário *u = p·r* (BRL manual: *r* = 1). Entre os cortes 0 e 1:

- **Inventário** = Σ<sub>entradas</sub> q₁u₁ − Σ<sub>saídas</sub> q₀u₀ + Σ<sub>mantidos</sub> (q₁ − q₀)·u₁
- **Preço (origem)** = Σ<sub>mantidos com referência nos dois cortes e mesma base</sub> q₀·(p₁ − p₀)·r₀
- **Câmbio** = Σ<sub>idem</sub> q₀·p₁·(r₁ − r₀)
- **Cobertura** = Σ<sub>mantidos com referência só num corte ou base trocada</sub> q₀·(u₁ − u₀), tomando u = 0 só nesta parcela
- **Regra** = se a impressão mudou no intervalo, preço + câmbio + cobertura dos itens afetados são apresentados juntos como "período com mudança de regra"

Identidade: q₁u₁ − q₀u₀ = (q₁ − q₀)u₁ + q₀(p₁ − p₀)r₀ + q₀p₁(r₁ − r₀) — **soma exata**, mas a divisão depende da ordem escolhida (convenção declarada, não verdade única).

**Exemplo reconciliado:** A mantido (q 2→2, US$ 10→12, taxa 5,0→5,5): u 50→66; B entrada (1 un., US$ 3 × 5,5 = 16,50); C mantido sem preço no corte 0 e R$ 11,00 no corte 1; D saída (1 un., última referência R$ 20,00). V₀ = 100 + 20 = **120,00**; V₁ = 132 + 16,50 + 11 = **159,50**; ΔV = **39,50**. Inventário = 16,50 − 20,00 = −3,50 · Preço = 2·(12−10)·5,0 = 20,00 · Câmbio = 2·12·(5,5−5,0) = 12,00 · Cobertura = 11,00 → −3,50 + 20 + 12 + 11 = **39,50** ✓.

Ressalva honesta: com a regra atual, *r* só muda quando o item é reobservado — o "câmbio" mede a taxa embutida nas novas observações. Uma reavaliação pela PTAX do dia seria **mudança de metodologia** (fora de escopo; [D]).

### 34.7 Fases [R] (nenhuma autorizada)

| Fase | Entrega | Dependências | Complexidade · risco | Aceite | Avança quando |
|---|---|---|---|---|---|
| **F1-A — preservação mínima confiável** | Função canônica de avaliação no banco (paridade com o Dashboard); referência diária por variante (compartilhada); fechamento diário por titular (valor BRL e origem, exemplares por base, cobertura, impressão, execução); registro de entradas/saídas + saldo inicial; job; leitura só do titular; sem tela | STD-005, padrão P8-H, decisão da janela | Alta (escrita persistente, `SECURITY DEFINER`, cron) · Alto | Paridade exata com o Dashboard no 1º fechamento; idempotência; isolamento entre titulares; N1/N2 | N1/N2 PASS |
| **F1-B — explicação** | Leitura de decomposição entre dois fechamentos (§34.6) com testes de reconciliação | F1-A com ≥ 2 fechamentos | Média · Médio | Σ parcelas = ΔV em fixtures e dados reais | Reconciliação PASS |
| **F1-C — experiência** | Bloco "Evolução do patrimônio" no Dashboard Valor | F1-A (curva), F1-B (explicação) | Média · Baixo | Homologação visual | — |

**Escala (hipóteses explícitas, não medições):** titular típico 1.000 exemplares/400 itens, intenso 5.000/2.000 (mix 80/20 → média 720 itens, ~640 movimentos/ano); ~150 B por linha com índice.

| Alternativa | Linhas/ano | 1 mil usuários | 10 mil | 100 mil |
|---|---|---|---|---|
| A | 365 por titular | 0,37 M (~55 MB) | 3,7 M (~0,55 GB) | 37 M (~5,5 GB) |
| B (item/dia) | ~263 mil por titular | 263 M (~40 GB) | 2,6 B (~400 GB) | 26 B (~4 TB) — inviável |
| C | A + ~640 eventos | ~1 M (~0,15 GB) | ~10 M (~1,5 GB) | ~100 M (~15 GB) |
| D | C + referência diária ~38 mil variantes (independe de usuários) | C + 14 M (~2 GB) | C + 14 M | C + 14 M (~17 GB no total) |

Processamento: em A/C, avaliar cada titular é O(itens); em D a referência do dia é calculada uma vez e cada fechamento vira soma (quantidades × referência) — custo noturno a medir na F1-A (hoje só existe a medição da aplicação, ~3,4 s com rede, não comparável). Retenção [R]: fechamentos e eventos sem expiração (são o ativo); execuções 400 dias (como P8-H). Multimoeda futura: guardar valor na origem e em BRL, mais a taxa, permite apresentar em outra moeda sem reescrever o passado.

### 34.8 UX futura [R] (nada implementado)

Dia 1: "O acompanhamento do seu patrimônio começa no fechamento desta noite" + valor atual. 7 dias: curva curta em degraus com lacunas interrompidas, "acompanhando desde dd/mm". 30 dias: variação do período com a decomposição (inventário · mercado · câmbio · cobertura · regra) e as cartas que mais mudaram. Antes do 1º fechamento não há passado — dito explicitamente, sem curva estimada. Mudança de regra: marcador "regra de avaliação atualizada". O "agora" ao vivo fica separado do último fechamento (padrão P8-H). Informativo a partir de ~4 semanas. **Gratuito:** valor atual, curva dos últimos 30 dias. **Premium [H]:** histórico completo, decomposição, evolução por Set/coleção, cartas que mais mudaram, exportação.

### 34.9 Avaliação estratégica e riscos

Valor alto para avançados e interessados em patrimônio, médio para iniciantes (a curva vira hábito); retenção alta (motivo para voltar); diferenciação alta (explicação honesta das variações é rara); potencial Premium alto. Riscos: dependência da JustTCG (mudança de cobertura vira efeito de cobertura, não mercado); duas implementações da regra (mitigado pela função canônica); custo noturno com muitos titulares (mitigado pela referência compartilhada); exclusão de conta sem processo definido (inventário `RESTRICT`); cada dia sem captura é histórico perdido.

### 34.10 Recomendação e decisões pendentes

**[R]** Alternativa **D**, entregue em F1-A → F1-B → F1-C, começando pela função canônica de avaliação e pelo registro de movimentos (sem eles nenhuma alternativa explica entradas/saídas). Confiabilidade antes de gráfico.

| ID | Decisão pendente | Recomendação |
|---|---|---|
| Q-F1 | Alternativa (A/B/C/D) | D |
| Q-F2 | Corte e janela (fim do dia de Brasília; captura 00h20–03h00) | Sim |
| Q-F3 | Fonte única da regra: função canônica no banco usada pelo fechamento (e paridade com o Dashboard) | Sim, pré-requisito |
| Q-F4 | Registro de movimentos: dentro das RPCs de entrada/saída ou por gatilho em `physical_card` | Gatilho AFTER INSERT/DELETE (cobre lote e futuras RPCs), com lote identificado |
| Q-F5 | Reconstrução controlada de dia perdido (marcada) ou lacuna permanente (regra P8-H) | Lacuna na F1-A; reconstrução só depois, como decisão própria |
| Q-F6 | Convenção da decomposição (§34.6) | Aprovar como convenção declarada |
| Q-F7 | Câmbio: manter a regra canônica (PTAX da observação) | Manter; reavaliar pela PTAX do dia só como mudança de metodologia futura |
| Q-F8 | Retenção e exclusão de conta | Sem expiração; cascata pelo titular; processo de exclusão de conta a definir |
| Q-F9 | Gratuito × Premium | Curva 30 dias grátis; histórico completo e explicação Premium |

## 35. F1 — Auditoria de integridade e contrato patrimonial prospectivo — DASH-V1-F1-A0 (2026-12-04)

**Natureza:** auditoria somente leitura + documentação. **Nada implementado; nenhum registro patrimonial; nenhuma captura iniciada.** A §34 fica preservada como histórico da descoberta; onde esta seção a corrige, a correção está listada em §35.9. Legenda: **[E]** evidência (repositório ou LIVE, leitura em 2026-12-04) · **[H]** hipótese · **[R]** recomendação · **[D]** decisão pendente do proprietário.

### 35.1 Evidências novas [E]

| # | Evidência | Fonte |
|---|---|---|
| E1 | A seleção da referência e a conversão **já estão no banco**: `get_card_variants_pricing_summary` (3989) escolhe a última observação MARKET/NM por `observed_at, created_at, id` entre produtos ativos de mapeamento e identidade `CONFIRMED`, converte com `round(price × PTAX, 2)` e, sem referência utilizável, chama `get_cards_pricing_summary` (preço geral da carta com hierarquia de printing e preço manual). A aplicação só faz validade (`brl > 0`), centavos (`Math.round(brl×100)`), × exemplares, somas e completude (`buildSetInventoryReport`). | `pg_proc` (leitura); `web/lib/reports/acervo-set-inventory*.ts` |
| E2 | O preço é **por variante**; o idioma não muda a referência (busca por `cardVariantId`). | idem |
| E3 | PTAX aplicada = última com `rate_date ≤` **data UTC** de `observed_at`; a PTAX de D é gravada às 22h UTC (19h de Brasília) de D. | 3989; `pricing_fx_rate` |
| E4 | **Liquidação da PTAX:** nos últimos 8 dias, 133.172 de 190.964 observações (70%) foram feitas em dia útil **antes** da publicação da PTAX do próprio dia (convertidas, ao serem lidas cedo, pela PTAX anterior e, depois das 19h, pela do próprio dia); 48.322 (25%) foram feitas entre 21h e 24h de Brasília (data UTC já é D+1). **O valor em BRL de uma observação inalterada muda uma vez quando a PTAX da sua data é publicada.** | leitura LIVE |
| E5 | **Preço que chega depois do dia observado:** 37.838 das 190.964 observações (19,8%) foram gravadas depois do fim do dia (Brasília) em que foram observadas; 10 com mais de 1 dia de atraso. | leitura LIVE |
| E6 | Estados que mudam a escolha da referência **sem histórico**: `pricing_product.is_active`/`card_variant_id`, `pricing_card_mapping.match_status`, `pricing_source_card_identity.match_status` (só `updated_at`). `pricing_observation`, `pricing_fx_rate` e `pricing_manual_price` são só inserção com `created_at`. Todas as observações dos últimos 8 dias são USD; os 19 preços manuais são BRL; preços `numeric(12,2)`, taxa `numeric(18,8)`. | `information_schema` |
| E7 | Entrada de exemplar: `add_physical_cards` (até 500 por chamada, **sem chave de idempotência**) e `bulk_register_physical_card_items` (`SECURITY INVOKER`, lote). Saída: `remove_my_physical_card` faz **exclusão definitiva** (só deixa rastro no histórico de fichário quando a carta estava num bolso). Nenhuma RPC altera variante, idioma, inventário ou `created_at`. | `pg_proc` |
| E8 | `statement_timeout`: `authenticated` 8 s, `authenticator` 8 s (+ `lock_timeout` 8 s), `anon` 3 s; **`service_role` sem limite**. Toda escrita do colecionador termina até ~16 s depois de começar. | `pg_roles` |
| E9 | **Não existe exclusão de conta**: `inventory`, `collection`, `bulk_operation` e outras referenciam `auth.users` com `RESTRICT`; outras (favoritos, desejos, histórico de fichário) com `CASCADE`. | `pg_constraint` |
| E10 | Volume real: 4 contas, 1 com cartas; 38.253 variantes no catálogo (35.373 com produto de preço ativo). `physical_card` ocupa 8,8 MB para 4.798 linhas (~1,8 KB por linha com índices; ~123 B só a linha). | leitura LIVE |

### 35.2 G1 — Corte temporal

| | A — estado atual na execução | B — reconstrução do inventário por eventos | C — captura consistente no corte, execução controlada |
|---|---|---|---|
| Garantia | "acervo às HH:MM reais" — **não** é o fim do dia | acervo exato às 23h59min59s, qualquer que seja o horário da execução | estado de um único instante logo após o corte |
| Entrada/saída após 00h e antes da execução | entra/sai indevidamente | excluída/reincluída corretamente | depende de rodar às 00h exatas |
| Lote atravessando a meia-noite | parte num dia, parte no outro conforme o instante | uma transação = um instante (`now()`), lote inteiro do mesmo lado | idem B |
| Execução atrasada / falha / retry | muda o resultado | **não muda** (mesmos dados imutáveis) | atraso vira A |
| Custo | baixo | baixo (só saídas registradas, §35.5) | alto para inventário (fotografar posições de todos às 00h) |

**Recomendação [R]:** **B para o inventário** e **C só para a referência de preço** (compartilhada, ~38 mil variantes, uma instrução):
- referência do dia D capturada às **00h05** com filtro de conhecimento `created_at < corte` para observações, PTAX e preços manuais (reprodutível — tudo só inserção); a espera de 5 min cobre transações começadas antes do corte; a captura confere `pg_stat_activity` e adia se houver transação aberta desde antes do corte;
- resíduo declarado: estados sem histórico (E6) são lidos como estão às 00h05 (5 min de exposição);
- inventário de D reconstruído depois (00h20 ou a qualquer momento): exemplares vivos com `created_at < corte` + exemplares saídos com `created_at < corte ≤ saída` (§35.5). Escritas do colecionador terminam em ≤ ~16 s (E8), então às 00h20 tudo que começou antes do corte já está visível;
- preços atrasados (E5) pertencem ao dia em que o MMKYU soube deles; nunca reescrevem fechamentos passados;
- concorrência e retry: trava consultiva + chave (dia) na referência; chave (titular, dia) nos fechamentos; `ON CONFLICT DO NOTHING`.

**Datas [R]: ambas.** `data de competência` (dia de Brasília que o fechamento representa, chave e eixo do gráfico) + `capturado em` (instante real, auditoria) + `conhecimento até` (o corte). Atraso além da janela gera marcador, nunca troca a competência.

### 35.3 G2 — Câmbio e preço internacional

1. **O que o valor oficial mede:** Σ exemplares × `round(preço USD da referência × PTAX vigente na data UTC da observação, 2)` (BRL manual sem conversão), segundo o que estava publicado no instante da leitura. Não é "acervo convertido pela PTAX do dia".
2. **PTAX muda e USD não:** o valor oficial **não acompanha** a PTAX do dia; **mas muda uma vez** quando a PTAX da data da observação é publicada (liquidação, E4). No fechamento: observações até 21h de D estão liquidadas; as feitas entre 21h e 24h usam a PTAX de D no fechamento de D e a de D+1 no fechamento de D+1.
3. **Efeito cambial separado sem mudar a regra:** **liquidação é identificável** (mesma observação, taxa diferente). Para itens com observação nova, preço e câmbio só se separam **por convenção** (§35.6). Não existe "efeito do câmbio do período" na regra atual.
4. **Dados necessários:** por variante e fechamento — observação aplicada (id, produto), preço e moeda de origem, taxa, data da taxa, base (variante/geral/manual), valor BRL arredondado.
5. **Segunda medida (conversão pela PTAX do fechamento):** resolveria a pergunta "quanto o dólar mexeu no meu acervo", com uma taxa única por dia.
6. **Confusão:** sim — dois totais em BRL diferentes para o mesmo acervo. **[R] Não criar total analítico em BRL agora**; se um dia existir, mostrar o total na moeda de origem (USD) e a PTAX do dia como contexto, nunca um segundo "valor do acervo".
7. **Internacionalização:** guardar origem + taxa + data permite exibir em outra moeda sem reescrever o passado; moedas novas exigem novas fontes de câmbio (fora de escopo); manuais em BRL não têm USD (conversão inversa seria convenção — rotular).

**Terminologia [R]:** **Valor estimado** (metodologia MMKYU, oficial) · **Valor de referência na origem** (Σ em USD, observado) · **Indicador cambial analítico** (Σ USD × PTAX do dia; só se aprovado) · **Variação da cotação de referência** (PTAX₁ − PTAX₀) · **Variação do preço em USD** (p₁ − p₀) · **Liquidação da PTAX** (mesma observação, taxa publicada depois).

### 35.4 G3 — Fonte única de avaliação

| | A — aplicação canônica | **B — banco canônico com transição** | C — especificação + duas implementações |
|---|---|---|---|
| Divergência | nenhuma hoje | nenhuma após a transição | permanente, controlada por teste |
| Operação | exigiria rodar a aplicação por titular à noite; a 3989 exige `auth.uid()` (personificar usuários) | um job interno | dois caminhos para manter |
| Segurança | ruim (credencial de serviço + personificação) | boa (rotina interna, sem grant) | boa |
| Desempenho/escala | O(usuários) chamadas HTTP | uma instrução por noite | idem B |
| Registrar valores diários / reprodutibilidade | não reprodutível (lê "agora") | sim (parâmetro de corte) | sim |
| Manutenção / experiência atual | — / nenhuma mudança | refatoração da 3989 em pacote próprio / nenhuma mudança visível | — / nenhuma |

**[R] B para a seleção e a conversão** (que já são SQL, E1) e **C para a soma** (aritmética trivial, especificada e testada nos dois lados). Plano de equivalência, **antes** de a 3989 delegar:
1. função interna `referência no instante t` com a mesma lógica da 3989 + filtro de conhecimento;
2. comparação **linha a linha** sobre as 38.253 variantes, chamando as duas **na mesma transação de leitura** (mesmo snapshot), campo a campo: valor BRL, base, preço, moeda, `observed_at`, status de câmbio, rótulo de printing, origem (automática/manual);
3. fixtures de borda: sem observação; preço ≤ 0; sem taxa aplicável; fim de semana e feriado; observação entre 21h e 24h; fallback geral; hierarquia de printing; preço manual; produto inativado; mapeamento rejeitado; variante de carta sem preço geral;
4. agregado por titular: centavos (`round(brl×100)` × exemplares), total, exemplares cotados/sem cotação, por base (variante/geral), cobertura monetária, idioma (somar idiomas da mesma variante);
5. só depois de N dias de comparação diária sem divergência a 3989 passa a chamar a função interna. **Totais iguais não provam equivalência.**

### 35.5 G4 — Reconstrução histórica

**Achado:** como nenhuma RPC muda os atributos que definem o valor (E7), a posição em qualquer instante T ≥ ativação é **{exemplares vivos com `created_at < T`} ∪ {exemplares saídos com `created_at < T ≤ saída`}**. Só as **saídas** precisam ser registradas; entradas já estão em `created_at`; **saldo inicial deixa de ser necessário**.

| Cenário | Necessário | Disponível hoje | Persistir | Reconstrução | Auditoria / perda irreversível |
|---|---|---|---|---|---|
| Entradas e lotes | instante, variante, idioma | `created_at` (início da transação), atômico | nada | exata | — |
| Saídas / exclusão definitiva | o exemplar saído e quando | nada | linha de saída (id, titular, variante, idioma, entrada, saída) | exata após a ativação | saídas anteriores à ativação: **perdidas** |
| Identidade estável | id imutável | `physical_card.id` uuid | — | sim | — |
| Correção retroativa (carta errada) | intenção | não existe (é saída + entrada) | motivo opcional na saída (exige mudança de RPC, futuro) | posição sim; intenção não | fechamentos passados mantêm a carta errada |
| Duplicação (clique duplo) | chave de idempotência | não existe em `add_physical_cards` | — | posição sim (eram dois exemplares) | depende da RPC, fora da F1 |
| Transação rejeitada / parcial | atomicidade | registro no **mesmo** gatilho/transação | — | rollback desfaz os dois | — |
| Concorrência | ordem | `now()` da transação | — | posição é conjunto: ordem irrelevante, só o lado do corte | — |
| Alteração direta por `service_role`/admin | bloqueio ou registro | nada | **guardas** (impedir UPDATE de variante, idioma, inventário e `created_at`; impedir TRUNCATE) | — | gatilho desligado (`session_replication_role`) escapa → verificação diária (abaixo) |
| Mudança de metodologia | impressão da regra | — | impressão em cada referência | detectável | separação só com "ponte" (§35.6) |
| Disponibilidade de preço | referência por dia | observações imutáveis; mapeamento/ativo sem histórico (E6) | referência diária por variante | exata desde a ativação | antes disso: aproximada |

**Gatilho não basta sozinho [R]:** (i) gatilho por instrução com tabela de transição (lote = uma escrita); (ii) guardas contra UPDATE/TRUNCATE; (iii) verificação diária: contagem e impressão (md5 dos ids ordenados) da posição por titular, gravadas no corte e conferidas contra a reconstrução — divergência = alarme e dia marcado; (iv) exclusão de conta trata as linhas de saída geradas pela própria exclusão (§35.7). **Eventos × fotografias:** fotografia completa diária por titular é a alternativa B da §34 (inviável); checkpoint **seletivo** (contagem + impressão) custa ~1 linha por titular por dia e cobre a auditoria.

### 35.6 G5 — Decomposição

Avaliação: **V = Σᵢ qᵢ · uᵢ**, com **uᵢ = round(pᵢ · rᵢ, 2)** (BRL manual: u = p). Parcelas calculadas sobre **valores unitários arredondados contrafactuais**, para fechar ao centavo.

| Item | q₀→q₁ | p₀→p₁ (USD) | r₀→r₁ | Observação | u₀ → u₁ | Situação |
|---|---|---|---|---|---|---|
| A | 2→2 | 10,00→12,00 | 5,00→5,50 | nova | 50,00 → 66,00 | mantido, reobservado |
| E | 1→1 | 4,00→4,00 | 5,00→5,50 | **a mesma** | 20,00 → 22,00 | liquidação da PTAX |
| F | 3→4 | 1,00→1,00 | 5,00→5,00 | a mesma | 5,00 → 5,00 | +1 exemplar |
| B | 0→1 | —→3,00 | —→5,50 | | — → 16,50 | entrada |
| D | 1→0 | 4,00→— | 5,00→— | | 20,00 → — | saída |
| C | 1→1 | sem → geral | | | — → 11,00 | cobertura |

V₀ = 100,00 + 20,00 + 15,00 + 20,00 = **155,00**; V₁ = 132,00 + 22,00 + 20,00 + 16,50 + 11,00 = **201,50**; ΔV = **46,50**.

Ordem: ① inventário → ② cobertura → ③ preço USD à taxa antiga → ④ câmbio das observações novas → ⑤ liquidação.

| Parcela | Fórmula | Valor | Natureza |
|---|---|---|---|
| ① Inventário | B: 16,50 · D: −20,00 · F: (4−3)×5,00 | **+1,50** | identificável |
| ② Cobertura | C: 11,00 − 0 | **+11,00** | identificável |
| ③ Preço USD | A: 2 × (round(12,00×5,00) − round(10,00×5,00)) | **+20,00** | **convenção** (ordem) |
| ④ Câmbio embutido | A: 2 × (round(12,00×5,50) − round(12,00×5,00)) | **+12,00** | **convenção** (ordem) |
| ⑤ Liquidação | E: 1 × (22,00 − 20,00) | **+2,00** | identificável |
| Resíduo | | **0,00** (soma telescópica) | — |

Total: 1,50 + 11,00 + 20,00 + 12,00 + 2,00 = **46,50 ✓**. **Reconciliação aritmética ≠ identificação causal:** em A, invertendo a ordem (câmbio antes): câmbio 2×(55,00−50,00) = 10,00 e preço 2×(66,00−55,00) = 22,00; repartição simétrica (Shapley): 21,00 e 11,00. O termo cruzado 2×(2,00×0,50) = 2,00 é o que muda de dono — por isso ③ e ④ são **atribuídas por convenção** e devem aparecer juntas como "variação das cotações", com a divisão como detalhe rotulado. **Indeterminados:** mudança de metodologia (separável só com uma "ponte": no dia da mudança, calcular o fechamento pelas duas regras) e troca de produto/mapeamento da referência (**identificável** se a referência diária guardar o produto aplicado — vira parcela "troca de fonte").

O exemplo da §34.6 (R$ 120,00 → 159,50) reconcilia, mas tratava câmbio como "exato por convenção" sem explicitar o arredondamento e ignorava a liquidação.

### 35.7 G6 — Ciclo de vida dos dados

Requisitos funcionais [R] (nada implementado; não existe exclusão de conta hoje, E9):
1. **Pessoal × compartilhado:** referência diária por variante não tem titular (não é dado pessoal, preservada); linhas de saída, verificações diárias e fechamentos por titular são pessoais.
2. **Titular ativo:** histórico visível só para ele; exportável; **apagar meu histórico** disponível sem apagar a conta [D].
3. **Exclusão da conta:** remove todas as linhas pessoais da F1 na mesma transação que remove o inventário (chave do titular com `ON DELETE CASCADE`); as saídas geradas pela própria remoção dos exemplares são apagadas no mesmo passo (resultado líquido zero).
4. **Registros operacionais:** execuções guardam contagens e duração, **nunca** ids de titular.
5. **Falha:** transação única (tudo ou nada); se houver etapas externas (imagens), máquina de estados idempotente e retomável.
6. **Evidência de conclusão:** consulta de verificação (zero linhas F1 do titular) + recibo sem dado pessoal [D: o que o recibo pode conter].
7. **Retenção:** não indefinida por padrão; proposta: enquanto a conta existir, com política escrita [D]; backups e recuperação pontual mantêm dados apagados até expirarem — informar.

Decisões de privacidade para avaliação específica: base legal e finalidade (LGPD), prazo para contas inativas, conteúdo do recibo, comunicação sobre backups.

### 35.8 G7 — Escala e F1-A1 mínima

**Hipóteses [H]** (não medições): 100 mil contas, 60% com inventário, 30% ativas no mês; titular médio 1.800 exemplares / 720 itens (80% × 1.000 + 20% × 5.000); saídas = 10% dos exemplares por ano (~180 por titular); bytes por linha com índice: referência ~140 B, saída ~250 B, verificação ~120 B, fechamento ~200 B; fator real (índices, inchaço, WAL) **×2 a ×3** — o próprio `physical_card` mostra ~15× entre linha e tabela (E10). Retentativas não geram linhas (`ON CONFLICT DO NOTHING`); execuções 400 dias.

| Componente | Linhas/ano | Lógico/ano | Depende de usuários? |
|---|---|---|---|
| Referência diária por variante | 38.253 × 365 ≈ 14 M | ~2 GB | não |
| Saídas | 60 mil × 180 ≈ 11 M | ~2,7 GB | sim |
| Verificação diária por titular | 60 mil × 365 ≈ 22 M | ~2,6 GB | sim |
| Fechamento por titular (cache, só ativos) | 30 mil × 365 ≈ 11 M | ~2,2 GB | sim |
| **Total** | | **~9,5 GB lógico (≈ 20–30 GB real)** | |

Hoje (1 titular com cartas): ~2 GB/ano, quase tudo a referência compartilhada. A estimativa de ~17 GB da §34.7 supunha fechamento diário para todos e saldo inicial por exemplar. **Processamento:** referência = uma instrução por noite (custo **não medido** — gate da F1-A1); fechamentos por titular calculados **sob demanda** (posição muda pouco; valor = Σ quantidade × referência do dia) e guardados como cache, em vez de varrer 108 M exemplares toda noite.

**F1-A1 mínima [R]** — preserva tudo o que seria perdido sem ela e nada que possa ser derivado depois:
1. registro de saídas de exemplar (gatilho por instrução, mesma transação) + guardas de UPDATE/TRUNCATE;
2. referência diária por variante, capturada às 00h05 com filtro de conhecimento, guardando observação/produto aplicados, preço e moeda de origem, taxa e data, base, BRL, impressão da regra, `capturado em`;
3. verificação diária por titular (contagem + impressão da posição);
4. registro de execuções (sem dado pessoal), trava consultiva, idempotência;
5. leitura nenhuma para o cliente; nenhuma tela.

Valida-se sozinha: paridade da referência com a 3989 (§35.4), reconstrução da posição = verificação gravada, isolamento (nenhum grant ao cliente), N1/N2. **F1-A2** (fechamentos por titular, derivados e reconstruíveis desde a ativação), **F1-B** (decomposição) e **F1-C** (tela) vêm depois, sem perda — tudo o que precisam já estará guardado.

### 35.9 Contradições com a §34

1. §34.2/§34.6: "a taxa só muda quando o preço é reobservado" — **incompleto**: há a liquidação da PTAX (E4).
2. §34.6: câmbio "exato por convenção" — a parcela de câmbio das observações novas é **atribuída por convenção**; só a liquidação é identificável; o arredondamento por unidade precisa entrar no cálculo.
3. §34.7: saldo inicial e registro de entradas — **desnecessários** (§35.5); só saídas.
4. §34.7: ~17 GB/ano — revisto para ~9,5 GB lógico com hipóteses explícitas (§35.8), cálculo por titular sob demanda.
5. §34.5 item 10: "função canônica de avaliação" — a seleção já está no banco (E1); o risco real é a versão "no instante t" divergir da 3989, tratado pelo plano da §35.4.
6. §34.10 Q-F5 "lacuna na F1-A": com o inventário reconstruível, só a **referência** de um dia perdido falta; ela é reconstruível pelos dados imutáveis, com resíduo dos estados sem histórico (E6).

### 35.10 Matriz de decisões (parecer; **nenhuma aprovada**)

| ID | Proposta revisada | Classificação |
|---|---|---|
| Q-F1 | D revista (D″): saídas + referência diária compartilhada + verificação; fechamentos derivados | **Aprovável com ressalva** (gates da F1-A1) |
| Q-F2 | Competência = dia de Brasília; corte 00h00; referência 00h05 com filtro de conhecimento; inventário reconstruído; `capturado em` sempre gravado | **Aprovável agora** (contrato funcional) |
| Q-F3 | B para seleção/conversão + C para a soma, com o plano de equivalência | **Pendente de evidência** (paridade e tempo da captura) |
| Q-F4 | Só saídas, gatilho por instrução + guardas + verificação diária | **Aprovável com ressalva** (desenho na rodada A, STD-005) |
| Q-F5 | Referência perdida: reconstruir até 7 dias, marcada "reconstruída" com resíduo; depois, lacuna | **Pendente de decisão** (contraria a regra P8-H "nunca retroativo") |
| Q-F6 | Categorias ①–⑤ + troca de fonte + ponte metodológica; ③+④ mostradas juntas | **Aprovável com ressalva** (convenção declarada) |
| Q-F7 | Manter a regra; nomear a liquidação; sem total analítico em BRL | **Aprovável agora** (manter) · indicador analítico **não recomendado** por ora |
| Q-F8 | Requisitos §35.7; sem retenção indefinida por padrão | **Pendente de evidência** (política de privacidade e processo de exclusão de conta) |
| Q-F9 | 30 dias grátis; histórico e explicação Premium | **Aprovável com ressalva** (diretriz, sem compromisso técnico) |

**Riscos bloqueantes para a F1-A1:** paridade da referência no instante t não demonstrada; tempo da captura das 38 mil variantes não medido; desenho das guardas sem auditoria. **Bloqueante antes da tela pública (F1-C), não da F1-A1:** processo de exclusão de conta. **Não bloqueantes:** estados sem histórico (5 min de exposição); transações de `service_role` sem limite de tempo (mitigado pela espera e pela verificação de transações abertas); liquidação da PTAX explicada na interface; saídas anteriores à ativação perdidas.

### 35.11 Contrato funcional proposto (PROPOSTO)

1. O histórico começa na ativação da F1-A1; **nenhum passado é estimado**.
2. Cada dia de Brasília tem no máximo uma referência por variante e um fechamento por titular, **imutáveis**.
3. Valor do fechamento = Σ exemplares em posse às 23h59min59s × referência conhecida até o corte, pela metodologia oficial (sem mudança).
4. Inventário reconstruído por `created_at` + saídas registradas; verificação diária obrigatória.
5. Todo fechamento leva competência, `capturado em`, `conhecimento até`, impressão da regra e cobertura (quantitativa e monetária).
6. Ausência de preço nunca vale zero; dia sem referência é lacuna ou "reconstruído" (Q-F5), nunca interpolado.
7. Variação apresentada em: inventário · cobertura · variação das cotações (preço USD e câmbio embutido, por convenção) · liquidação da PTAX · troca de fonte · mudança de regra.
8. Dados pessoais somem com a conta; referências compartilhadas permanecem.

## 36. F1-A1 — Provas de viabilidade da fundação patrimonial — DASH-V1-F1-A1-PREFLIGHT-01 (2026-12-04)

**Natureza:** somente leitura (transações `BEGIN READ ONLY … COMMIT`, nenhuma escrita, nenhuma função criada) + documentação. **F1-A1 não implementada; nenhum registro patrimonial; nenhuma captura.** §§34–35 preservadas. Legenda: **[M]** medição real · **[P]** plano/desenho · **[Est]** estimativa · **[H]** hipótese. Para chamar a 3989 fora da aplicação, cada transação de leitura definiu localmente um JWT sintético (`set_config(..., true)`, sub fictício, sem usuário real) — a 3989 só exige `auth.uid()` não nulo e não devolve dado pessoal.

### 36.1 P1 — Equivalência com a 3989

**Contrato da 3989 [E]:** entrada `uuid[]` (≤ 100 variantes, 1 dimensão); saída por variante: `has_pricing`, `brl_amount`, `source_amount`, `source_currency`, `fx_status`, `printing_label`, `price_basis` (VARIANT/CARD_FALLBACK), `price_origin` (AUTOMATIC/MANUAL), `observed_at`. Regra: última MARKET/NM por (`observed_at`, `created_at`, `id`) desc entre produtos ativos da variante com mapeamento, identidade PRIMARY e fonte confirmados/ativos; PTAX `BCB_PTAX` com `rate_date ≤` data UTC da observação; `round(preço × taxa, 2)`; sem referência utilizável → `get_cards_pricing_summary` (hierarquia de 7 printings sobre todos os produtos da carta, depois `pricing_latest_manual_price`).

**Função temporal proposta [P]:** `referência(variante, t)` = a mesma regra com **filtro de conhecimento `created_at ≤ t`** em `pricing_observation`, `pricing_fx_rate` e `pricing_manual_price`; estados sem histórico (produto ativo, mapeamento, identidade, fonte) lidos como estão no snapshot da leitura. Saída = a da 3989 + identidade da observação e do produto aplicados, taxa e `rate_date`.

**Execução [M]:** réplica em SQL puro (CTEs, sem DDL) comparada com a 3989 **na mesma instrução** (mesmo snapshot), `t = now()`, em 4 fatias cobrindo **38.253 de 38.253 variantes**, campo a campo (`has_pricing`, `brl_amount`, `source_amount`, `source_currency`, `fx_status`, `printing_label`, `price_basis`, `price_origin`, `observed_at`) + linhas ausentes (FULL JOIN):

| Fatia | Variantes | Divergências | VARIANT | Geral automático | Manual | Sem preço | Câmbio indisponível | Tempo |
|---|---|---|---|---|---|---|---|---|
| 1–2.000 | 2.000 | **0** | 1.799 | 175 | 1 | 25 | 2 | 3,5 s |
| 2.001–20.000 | 18.000 | **0** | 16.094 | 1.644 | 11 | 251 | 16 | 87,7 s |
| 20.001–29.000 | 9.000 | **0** | 8.049 | 824 | 2 | 125 | 3 | 46,7 s |
| 29.001–38.253 | 9.253 | **0** | 8.254 | 850 | 4 | 145 | 6 | 51,1 s |
| **Total** | **38.253** | **0** | 34.196 | 3.493 | 18 | 546 | 27 | |

Arredondamento: as duas usam `numeric` e `round(…, 2)` — nenhuma diferença de arredondamento possível; a aplicação converte valores de 2 casas em centavos (`Math.round(brl×100)`), exato.

**Filtro de conhecimento em instantes passados [M]** (sem oráculo da 3989 no passado; prova de explicabilidade):
- **PTAX provisória → regularizada:** réplica em `t = 04/12 21:59 UTC` × `22:01 UTC` (PTAX de 04/12 gravada às 22:00:03): **7.181 variantes** mantiveram a mesma observação e trocaram a taxa de 03/12 para 04/12; 7.169 mudaram o BRL; soma +R$ 5.001,85 (1 unidade de cada); nenhuma observação nova no intervalo.
- **Janela de 24 h:** 38.253 variantes; 9.558 trocaram de observação, **100% explicadas** por observações gravadas no intervalo; 0 mudanças de valor sem causa.

**Lacunas [E]:** empates não ocorrem nos dados reais (0 empates de `observed_at` no mesmo produto; 0 entre produtos da mesma variante) — o desempate por `created_at`/`id` é idêntico no texto, mas **não foi exercitado**; inativação de produto, rejeição de mapeamento e preço ≤ 0 não têm ocorrência atual. Pelas regras da V1-13 não há banco descartável: essas bordas vão para o harness da rodada A, executado só no TEST autorizado (STD-005). No passado não há oráculo: a equivalência depois da ativação será mantida por comparação diária `referência(variante, now())` × 3989 no próprio job.

**Conclusão:** a seleção temporal **reproduz a 3989 no instante equivalente** para todo o catálogo atual (executado e verificável); as bordas sem ocorrência real continuam **não provadas**.

### 36.2 P2 — Capacidade da captura compartilhada

| Item | Valor | Tipo |
|---|---|---|
| Variantes elegíveis | 38.253 (35.373 com produto ativo) | M |
| Com referência | 37.707 (34.196 variante + 3.511 geral, dos quais 18 manuais) | M |
| Sem referência | 546 | M |
| Tempo — catálogo inteiro, réplica sozinha | **48,6 s** (uma instrução) | M |
| Tempo — 3989 + réplica, por fatia | 3,5 s (2 mil, morno) a 87,7 s (18 mil, frio) | M |
| Tempo — duas réplicas do catálogo (instantes diferentes) | 30,5 s e 62,0 s | M |
| Custo marginal | ~1,3–4,9 ms por variante (morno → frio) | M |
| Linha da referência | 168 B de dados; ~230 B com cabeçalho e chave primária | M (`pg_column_size`) + Est |
| Volume | 38.253 × 365 ≈ 14 M linhas ≈ **3,2 GB/ano** (§35.8 estimava ~2 GB) | Est |
| Índices | os existentes servem à leitura (`ix_pricing_observation_latest_lookup`, `ix_pricing_product_card_variant_id`); a tabela nova precisa só da chave (competência, variante) | P |
| Crescimento do catálogo | +31.803 variantes em 90 dias (carga inicial), +242 em 30 dias; custo linear: 100 mil variantes ≈ 2–8 min | M + Est |
| Rotinas vizinhas | dispatcher de preços `*/5`; R2-F 00h05; P8-H 00h10 (Brasília); PTAX 19h | M (`cron.job`) |
| Dependência JustTCG | a captura lê o que já está no banco; atraso da fonte = referência mais antiga, nunca falha da captura | E |
| Execução simultânea | trava consultiva + chave (competência) | P |

Medições feitas à noite, fora do horário proposto e sem carga de captura concorrente — **nenhum valor foi extrapolado de um único cenário**: há 7 medições, frias e mornas.

**Janela [P]:** início 00h15 (depois de R2-F e P8-H), novas tentativas a cada 15 min, prazo 03h00. **Sucesso:** uma transação; linhas = `count(card_variant)` do snapshot; soma de controle e contagens por base gravadas; comparação com a 3989 sem divergência; duração < 10 min (limite próprio do job). **Falha:** qualquer divergência, contagem diferente, tempo esgotado ou transação de escrita aberta desde antes do corte no prazo → nada gravado, execução registrada como falha, nova tentativa; depois das 03h00, dia sem referência (Q-F5).

### 36.3 P3 — Matriz dos caminhos de alteração de exemplares

Inventário completo **[M]** de funções do banco com `INSERT`/`UPDATE`/`DELETE` em `physical_card` (todas as ocorrências), SQL dinâmico (nenhuma função monta SQL com `physical_card`), privilégios, políticas, gatilhos e código da aplicação/Edge Functions (nenhuma escrita direta).

| Operação | Evidência atual | Risco | Proteção necessária | Impacto | Teste futuro |
|---|---|---|---|---|---|
| Entrada unitária/lote/importação: `register_physical_cards_bulk`, `register_card_set_bulk` → `bulk_register_physical_card_items` (INVOKER) | `created_at` = padrão `now()`; nenhum INSERT informa `created_at`; lote numa transação | `created_at` alterável por SQL direto | bloquear UPDATE de `created_at` | nenhum | UPDATE de `created_at` recusado |
| `add_physical_cards` (legada) | sem EXECUTE para anon/authenticated/service_role | — | — | — | grants inalterados |
| Saída individual: `remove_my_physical_card` | DELETE definitivo; bolso cai em cascata; alocação em coleção impede | saída sem rastro | gatilho AFTER DELETE por instrução (tabela de transição) | +1 escrita por saída | DELETE gera 1 linha; rollback gera 0 |
| Saída em lote | **não existe** função; DELETE em massa só por SQL direto (`postgres`) | lote administrativo sem rastro | o mesmo gatilho (por instrução) | — | DELETE de N gera N |
| Condição / local / organização: `set_my_physical_cards_condition`, `set_physical_cards_storage` (2 versões), `organize_my_collection_storage` (2 versões) | únicos SETs: `condition_code` e `storage_container_id` | — | bloquear UPDATE de `card_variant_id`, `language_id`, `inventory_id`, `created_at` | nenhum (nenhuma função os altera) | UPDATE desses campos recusado |
| Movimentação entre coleções | `collection_allocation` (não altera o exemplar) | — | — | — | — |
| `TRUNCATE` | `service_role` e `postgres` têm o privilégio; nenhum gatilho de TRUNCATE | apagamento total sem rastro | gatilho BEFORE TRUNCATE que recusa | nenhum uso conhecido | TRUNCATE recusado |
| Administração/harness (`postgres`) | 9 pacotes de prova do repositório apagam exemplares de teste | saída sem rastro se gatilhos desligados (`session_replication_role = replica`) | não desligar gatilhos; verificação diária detecta | rotinas de teste passam a gerar saídas | divergência de verificação acusada |
| Concorrência | `FOR UPDATE` na remoção; posição é conjunto | — | — | — | duas remoções do mesmo exemplar → 1 linha |
| Reversão | gatilho na mesma transação | — | — | — | rollback não deixa linha |
| Catálogo/mapeamento | `physical_card → card_variant` RESTRICT; guarda de variante ativa | — | — | — | — |

**Conclusão:** todos os caminhos são conhecidos por classe; registrar **só as saídas** basta, **desde que** as guardas existam (variante, idioma, inventário e `created_at` imutáveis; TRUNCATE recusado). Escape restante: gatilhos desligados por um administrador — detectado pela verificação, não impedido.

### 36.4 P4 — Modelo temporal final

1. **Competência D:** de 00:00:00 de D a 00:00:00 de D+1, `America/Sao_Paulo` (UTC−3, sem horário de verão); **corte** = D+1 03:00:00 UTC.
2. **Pertinência:** `created_at`/registro de saída = `now()` = **início** da transação; o servidor não guarda o instante do commit (`track_commit_timestamp = off` [M]). Uma operação pertence a D se a sua transação **começou antes do corte e foi confirmada**. Isso **não** é "o estado visível às 23:59:59": uma transação iniciada às 23:59:59,9 e confirmada às 00:00:00,4 entra em D. A diferença é limitada à duração da transação (≤ ~16 s no caminho do colecionador) e é **determinística** — declarada, não escondida.
3. **Consolidação:** a captura só lê depois que nenhuma transação de escrita iniciada antes do corte estiver aberta (`pg_stat_activity`: `xact_start < corte` e `backend_xid` não nulo; a função dona tem `pg_read_all_stats` [M]). Isso cobre `service_role` (sem limite de tempo [M]). O horário 00h15 é operacional; **a consistência vem dessa espera**, não do horário.
4. **Referência:** capturada a partir de 00h15 com `created_at < corte`; estados sem histórico lidos na captura e **marcados**: variantes cujo produto, mapeamento, identidade ou fonte têm `updated_at ≥ corte` saem com o indicador "estado alterado após o corte".
5. **Observações depois do corte:** pertencem ao dia seguinte (19,8% chegam depois do dia observado, §35.1).
6. **Atraso:** novas tentativas até 03h00; a competência nunca muda; `capturado em` registra o instante real.
7. **Falha:** transação única, tudo ou nada; registro da execução sem dado pessoal.
8. **Duplicação:** chave (competência) na referência e (competência, inventário) na verificação; `ON CONFLICT DO NOTHING`; trava consultiva.
9. **Identidade da captura:** `run_id`, competência, corte, `capturado em`, impressão da regra (md5 das funções de seleção), contagens e soma de controle.

### 36.5 P5 — Reprodutibilidade

Reavaliar D depois do fato = posição(D) × referência gravada de D. A posição é recalculável (dados imutáveis + saídas); a referência **não** é recalculável com exatidão (estados sem histórico; liquidação da PTAX — 7.181 variantes mudaram de BRL em 2 min sem observação nova [M]). Por isso a referência é **gravada e imutável**.

| Evento posterior a D | Efeito em D | Por quê |
|---|---|---|
| Entrada | nenhum | `created_at ≥ corte` |
| Saída | nenhum | o exemplar está nas saídas com entrada < corte ≤ saída |
| Mudança de preço / observação atrasada | nenhum | referência gravada |
| Regularização da PTAX | nenhum em D; aparece em D+1 como liquidação | taxa e `rate_date` gravadas |
| Cobertura / mapeamento | nenhum | base, produto e observação gravados |
| Correção de cadastro | nenhum (D mantém a carta errada) | saída + entrada; intenção não registrada |
| Nova versão da regra | nenhum; dias seguintes com outra impressão | impressão por referência |

**Campos imutáveis [P]:** competência, corte, `capturado em`, observação e produto aplicados (ou origem manual/geral), preço e moeda de origem, taxa e `rate_date`, BRL, base, origem, rótulo de printing, impressão da regra, indicador de estado alterado; por inventário, contagem e impressão da posição. **Limites:** posições anteriores à ativação; referências de dias sem captura (reconstruíveis só aproximadamente); intenção de correções.

### 36.6 P6 — Custo de reconstrução sob demanda

Medido sobre o maior inventário (o único com cartas: 1.922 variantes, 4.767 exemplares) **só com agregados**, sem ler conteúdo de outros titulares; não há inventários de outros portes para comparar [M].

| Período | Recalcular dos preços brutos (sem referência gravada) | Com referência gravada (aproximação medida) |
|---|---|---|
| 1 fechamento | **5,3 s** [M] | ~2 mil buscas por índice, ~10 ms [Est] |
| 7 dias | ~37 s [Est] | ~60 ms [Est] |
| 30 dias | ~2,7 min [Est] | ~0,25 s [Est] |
| 90 dias | ~8 min [Est] | ~0,75 s [Est] |
| 1 ano | ~32 min [Est] | **709.560 buscas em 3,0 s** [M, aproximação: busca por variante em `pricing_product`] |

Conclusão: sem referência gravada, a reconstrução é inviável sob demanda — confirma a F1-A1. Com ela, até 90 dias é barato por consulta; 1 ano custa segundos por titular — um cache derivado (F1-A2) só se justifica para períodos longos ou muitos acessos. `pricing_observation` tem 1,79 M linhas / 1,18 GB e cresce ~18–31 mil por dia; o filtro `created_at ≤ t` não usa índice, mas só descarta as poucas observações mais novas que t. Nenhum cache foi criado.

### 36.7 P7 — Segurança e ciclo de vida

| Dado | Pessoal? | Chave | Eliminação |
|---|---|---|---|
| Referência diária por variante | não | (competência, variante) | não se aplica; retenção do catálogo |
| Saídas | sim | `inventory_id` (sem `owner_user_id`) | `ON DELETE CASCADE` de `inventory` |
| Verificação por inventário | sim | (competência, `inventory_id`) | idem |
| Execuções | não | `run_id` | 400 dias; só contagens |
| Fechamentos derivados (futuro) | sim | inventário | idem |

Requisitos [P]: tabelas no esquema interno, sem grant ao cliente, RLS ligado sem política; funções `SECURITY DEFINER` com `search_path = ''`, `REVOKE` de PUBLIC/anon/authenticated; nenhuma nova restrição `RESTRICT` que dificulte excluir uma conta; numa futura exclusão (remover exemplares → remover inventário), as saídas geradas pela própria remoção somem na cascata (resultado líquido zero).

**Impedimento antes da ativação:** hoje não existe exclusão de conta (`inventory`/`collection` → `auth.users` RESTRICT). A F1-A1 cria dados pessoais novos (saídas e verificações) sem um caminho de eliminação em produção; falta a decisão Q-F8 (política de retenção) e um roteiro operacional de eliminação manual por inventário enquanto o processo de conta não existir.

### 36.8 Matriz de prontidão

| Prova | Estado | Evidência | Risco residual |
|---|---|---|---|
| P1 — Equivalência | **PENDENTE** | §36.1: 38.253/38.253 sem divergência no instante atual; filtro de conhecimento explicado (24 h e PTAX) | empates, produto inativado, mapeamento rejeitado e preço ≤ 0 sem ocorrência real — prova no harness em TEST |
| P2 — Captura | **PASS** | §36.2: 48,6 s no catálogo inteiro; 7 medições | carga no horário real não medida; ~3,2 GB/ano |
| P3 — Saídas | **PASS** | §36.3: inventário completo dos caminhos | depende das guardas; gatilhos desligados por admin só são detectados |
| P4 — Corte | **PASS** | §36.4 | semântica de início da transação (≤ ~16 s), declarada |
| P5 — Replay | **PASS** | §36.5 + liquidação medida | posições anteriores à ativação; dias sem captura |
| P6 — Custo | **PASS** | §36.6 | um só inventário real; parte das medições é aproximação |
| P7 — Segurança | **PENDENTE** | §36.7 | sem política de retenção aprovada nem roteiro de eliminação |

**Menor conjunto para liberar a F1-A1:**
1. **P1:** harness da rodada A com casos sintéticos (empate em `observed_at` e `created_at`; produto inativado e mapeamento rejeitado depois de t; preço ≤ 0; manual em BRL; fim de semana/feriado; observação 21h–24h; PTAX antes e depois de publicada), executado só no TEST autorizado, com zero divergência.
2. **P7:** decisão Q-F8 (retenção: enquanto o inventário existir) + roteiro de eliminação manual por inventário, aprovados pelo proprietário.

### 36.9 Especificação mínima da F1-A1 (rascunho — não executável até P1 e P7)

- **Objetos (esquema interno):** referência diária por variante; saídas de exemplar; verificação diária por inventário; execuções.
- **Gatilhos em `physical_card`:** AFTER DELETE por instrução (saídas); BEFORE UPDATE que recusa mudança de variante, idioma, inventário e `created_at`; BEFORE TRUNCATE que recusa.
- **Job (a partir de 00h15, tentativas a cada 15 min até 03h00):** espera de transações abertas → referência com filtro de conhecimento → comparação com a 3989 → verificação **só dos inventários com entrada ou saída no dia** (os demais não mudam) → registro da execução.
- **Ativação em fases:** (a) guardas + saídas; (b) 7 dias de referência em modo sombra, com comparação diária e sem leitura; (c) verificação diária; (d) só depois liberar a F1-A2.
- **Reversão operacional:** desagendar o job; os gatilhos de guarda podem sair sem perda; tabelas preservadas (nunca apagadas sem decisão); nenhuma tela depende delas.
- **Gates:** pacote completo da rodada A do STD-005 (migration, rollback, PRE/POST, static check com mutações, V01–V14), N1/N2 e auditoria independente.

## 37. F1-A1 — Fechamento dos gates de equivalência, corte e ciclo de vida — DASH-V1-F1-A1-GATES-02 (2026-12-04)

**Natureza:** leitura no LIVE + documentação. **Nenhuma escrita, nenhum objeto criado, modo TEST não aberto, F1-A1 não implementada, nenhuma captura.** §§34–36 preservadas. Artefatos de prova (somente leitura): `database/proposals/2026-12-04-f1-a1-gates/`.

### 37.0 Divergência sinalizada — "TEST autorizado"

O pedido previa um harness "no TEST autorizado". Estado real [M]: o TEST do STD-005 §6 é um **modo da barreira dentro do próprio LIVE**, com identidades de teste registradas e autorização específica (identidades, janela, roteiro). Hoje: `v1_13_barrier_state.mode = OPEN` (abertura funcional de 28/11, G5) e **0 identidades TEST**; nenhuma janela ou roteiro foi autorizado. Além disso, os casos do GATE A exigem dados sintéticos nas tabelas **globais** de Pricing (observações, produtos, mapeamentos, PTAX), que o TEST não isola — gravá-los afetaria o valor exibido a todos. **Não há ambiente onde esse harness possa escrever sem tocar no LIVE.** Substituição adotada, dentro da autorização ("consultas de leitura no LIVE"): a **mesma réplica** da 3989 executada sobre **mundos sintéticos em CTEs** (`VALUES`), numa transação somente leitura que não lê nem escreve tabela alguma. Os testes que dependem de escrita concorrente (GATE B2) **não foram executados**. Achado colateral: a verificação V02 do STD-005 exige barreira `CLOSED`, mas a barreira está `OPEN` desde 28/11 — o pacote da F1-A1 precisará definir o critério de barreira aplicável [D].

### 37.1 GATE A — Equivalência e casos de borda

**Versões [M]:** `get_card_variants_pricing_summary` md5 `e253fcc5…6b8a` (= arquivo canônico da 3989), `get_cards_pricing_summary` `7bc92ffa…fe39`, `pricing_latest_manual_price` `c7611dc8…892f`; todas `SECURITY DEFINER`, `STABLE`, `search_path=''`.

**Três provas separadas:**
1. **Equivalência atual** (réplica × 3989 no mesmo snapshot): §36.1 — 38.253/38.253, 0 divergências em 9 campos.
2. **Corretude histórica** (réplica × expectativas independentes): harness abaixo, 22 asserções, **22 PASS**. Mundo 1 = estado no instante da captura; mundo 2 = o mesmo depois de inativar um produto e rejeitar um mapeamento. Instantes: A = 19/11 21h UTC (antes da PTAX de 19/11), B = 19/11 23h UTC (depois), C = 24/11 03h UTC (corte de 23/11), D = 25/11 12h UTC. PTAX sintéticas: 18/11 5,00 · 19/11 5,10 · 20/11 feriado · 23/11 5,30 · 24/11 5,40; fonte `OTHER` 9,99 em 19/11 (deve ser ignorada).
3. **Reprodutibilidade** (referência gravada × recálculo posterior): casos 02 e 03 — o recálculo depois da mudança de estado dá "sem preço", a referência capturada no instante continua 40,00/45,00; casos 09 e 16 — o mesmo dia recalculado mais tarde muda de valor. Logo, só a referência **gravada** reproduz o fechamento.

| # | Caso | Instante | Esperado (contrato) | Observado | |
|---|---|---|---|---|---|
| 1 | `observed_at` igual, `created_at` diferente | B | 12,00 × 5,10 = 61,20, observação mais recente na gravação | 61,20 | PASS |
| 1b | `observed_at` e `created_at` iguais | B | vence o maior `id` (preço menor, 10,00) → 51,00 | 51,00 | PASS |
| 2a/2b | produto inativado depois | C, mundo 1/2 | 40,00 no instante; "sem preço" ao recalcular depois | 40,00 / sem preço | PASS (limite) |
| 3a/3b | mapeamento rejeitado depois | C, mundo 1/2 | 45,00; "sem preço" ao recalcular | 45,00 / sem preço | PASS (limite) |
| 4 | preço 0,00 | C | utilizável pela 3989 → R$ 0,00, **bloqueia o preço geral (7,00)**; a soma da aplicação exclui (≤ 0) | 0,00 VARIANT | PASS |
| 5 | preço negativo | — | **impossível**: `CHECK (price >= 0)` em `pricing_observation` e `pricing_manual_price` [M] | não executável | n/a |
| 6 | sem preço | C | tudo nulo | nulo | PASS |
| 7 | fim de semana (+ LP e LOW mais novas) | C | PTAX de 19/11 → 51,00; LP e LOW ignoradas | 51,00 | PASS |
| 8 | feriado (20/11) | C | PTAX de 19/11 → 51,00 | 51,00 | PASS |
| 9 | 21h–24h de Brasília | C / D | data UTC 24/11: no corte, PTAX 23/11 → 53,00; depois, 24/11 → 54,00 | 53,00 / 54,00 | PASS |
| 10 | PTAX antes da publicação | A | PTAX de 18/11 → 50,00 (`OTHER` ignorada) | 50,00 | PASS |
| 11–12 | PTAX publicada, mesma observação | B | 51,00, mesma observação, taxa de 19/11 | 51,00 | PASS |
| 13 | geral → específico | B / C | geral `Normal` 4,00 × 5,00 = 20,00; depois específico 9,00 × 5,10 = 45,90 | 20,00 / 45,90 | PASS |
| 14 | específico → geral | B / C | específico 30,00; nova observação em EUR sem câmbio → geral 3,00 × 5,00 = 15,00 | 30,00 / 15,00 | PASS |
| 15 | sem referência cambial | C | sem preço, `FX_RATE_UNAVAILABLE` | idem | PASS |
| 16 | manual BRL; manual posterior | C / D | 25,00 MANUAL; depois 30,00 | 25,00 / 30,00 | PASS |
| 17 | fonte inativa | C | tudo nulo | nulo | PASS |

**Regras de desempate confirmadas:** por variante, (`observed_at`, `created_at`, `id`) decrescentes, dentro do produto e entre produtos; no preço geral, a hierarquia de 7 printings decide antes da data; manual por (`observed_at`, `created_at`, `id`). **Ausência:** sem observação → preço geral → manual → nada; câmbio ausente nunca vira zero. **Achado (não alterado):** um preço específico 0,00 é "utilizável" e esconde o preço geral — a F1 o grava como está, marcado; a soma o exclui (regra da aplicação).

**Resultado: PASS** para a regra temporal (réplica). **Ressalva:** a função que for implementada precisa repetir este harness e a comparação com a 3989 antes de qualquer execução.

### 37.2 GATE B — Competência e consistência temporal

| | 1 — confirmado no corte | **2 — iniciada antes do corte e confirmada** | 3 — estado observado na captura |
|---|---|---|---|
| Semântica | o que estava confirmado às 00:00:00 | o que **começou** antes das 00:00:00 e foi confirmado (a qualquer momento) | o que estava confirmado na hora da captura |
| Informação necessária | instante do commit de cada escrita | instante de início (`now()`) e saber que confirmou | só o estado na captura |
| Disponível [M] | **não**: `track_commit_timestamp = off`; nenhum instante de commit gravado | **sim**: `created_at`/saída = `now()` = início da transação (medido: `now()` fica fixo enquanto o relógio anda 2 s na mesma transação); linha existente ⇒ confirmada | sim |
| Reprodutível | não (não há como saber depois o que estava confirmado à meia-noite) | **sim**, dos dados imutáveis | não (muda com o horário da execução) |
| Divergência do "estado à meia-noite" | — | só transações que começaram antes e confirmaram depois (≤ ~16 s no caminho do colecionador; sem limite para `service_role`) | entradas e saídas entre 00h e a captura |
| Operação | exigiria ligar `track_commit_timestamp` (reinício, suporte da plataforma não verificado) e gravar o commit antes que se perca | barreira de transações abertas | trivial |
| Para o colecionador | exata, mas indisponível | "inclui as operações feitas até 23h59min59s" — verdadeira | confusa (varia por dia) |

**Recomendação [R]: opção 2**, descrita sem chamá-la de fotografia exata: *"Fechamento de D: considera as cartas adicionadas ou removidas por operações iniciadas até 23h59min59s (horário de Brasília) e os preços conhecidos pelo MMKYU até esse instante."* O `capturado em` real sempre acompanha.

**B2 — concorrência: NÃO EXECUTADO** (exige duas sessões gravando em `physical_card`; sem TEST disponível — §37.0). O que já está demonstrado por leitura: `now()` = início da transação [M]; isolamento padrão `read committed` [M] ⇒ **a captura precisa rodar em `REPEATABLE READ`** (ou numa única instrução) para que todas as leituras usem o mesmo snapshot; `pg_stat_activity` mostra transações e `backend_xid` [M]. Comportamento esperado por construção, a provar no TEST: (a) iniciada antes e confirmada depois → entra em D; (b) iniciada depois → D+1; (c) iniciada antes e revertida → não existe; (d) concorrentes → posição é conjunto, ordem irrelevante; (e) captura com transação aberta → **espera**; (f) lote atravessando o corte → uma transação, um `now()`, inteiro em D.

**B3 — linha do tempo única** (substitui 00h05 e 00h20 das §§35–36):

| Momento (Brasília) | Papel |
|---|---|
| **00:00:00** | fim da competência D (corte = 03:00:00 UTC) |
| a partir de 00:00 | **barreira**: nenhuma transação com `xact_start < corte` e `backend_xid` não nulo (exceto a própria) |
| **00:15** | início do processamento (depois de R2-F 00h05 e P8-H 00h10); se a barreira não está satisfeita, encerra sem gravar |
| na mesma transação (`REPEATABLE READ`) | captura das referências com `created_at < corte`; comparação com a 3989 em `now()`; verificação dos inventários com movimento |
| commit | **publicação lógica** (o `run` fica `SUCCESS`; nada é lido por clientes na F1-A1) |
| 00:30 … 02:45 | novas tentativas a cada 15 min |
| **03:00** | fim da janela: sem captura de D → lacuna "barreira não confirmada" ou "falha"; nunca captura sem barreira |

### 37.3 Critérios operacionais revisados

- **Zero divergência com a 3989 só onde a comparação é equivalente:** no job, `referência(now())` × 3989 no mesmo snapshot. A referência gravada é `referência(corte)`, que **não** se compara com a 3989.
- **Aceite histórico próprio:** toda variante com `referência(corte) ≠ referência(now())` precisa ser explicada por observação, PTAX ou manual gravados entre o corte e a captura, ou por estado marcado (`updated_at ≥ corte`); **inexplicadas = 0** (medido em §36.1: 9.558 mudanças em 24 h, 100% explicadas). Contagem = catálogo; soma de controle gravada; harness da §37.1 aprovado pela função implementada.
- Mantidos: catálogo inteiro; janela noturna; tentativas; referências imutáveis; transação única (zero gravação parcial); falha registrada sem dado pessoal; nenhuma reconstrução inventada; nenhuma leitura pelo cliente.

### 37.4 GATE C — Ciclo de vida

**C1 — Dados:**

| Dado | Pessoal? | Por quê |
|---|---|---|
| Referência diária por variante | **não** | catálogo; nenhuma ligação com pessoa |
| Saídas de exemplar (inventário, exemplar, variante, idioma, entrada, saída) | **sim** | o inventário leva ao titular (`inventory.owner_user_id`); revela posse e movimentação de bens |
| Verificação diária por inventário (contagem, impressão) | **sim** | idem, indireto |
| `inventory_id`, `physical_card_id` | **sim** (pseudônimos) | reidentificáveis pelo controlador |
| Execuções (contagens, duração, impressão da regra) | não | só agregados |
| Falhas | não, **se** só contagens | ids de inventário em log tornariam o log pessoal — proibido |
| Backups/PITR | sim, enquanto existirem | contêm as linhas acima |

**C2 — Política mínima [R]:**
- **Conta ativa:** dados da F1 mantidos enquanto o inventário existir; finalidade única (histórico do acervo do próprio titular); sem leitura de terceiros.
- **Conta inativa:** sem eliminação automática enquanto não existir política de inatividade [D]; custo nulo (inventário sem movimento não gera linha).
- **"Apagar meu histórico"** (sem apagar a conta): elimina saídas e verificações do inventário e grava um **marco de reinício** (data) — sem ele, a reconstrução por `created_at` inventaria um passado errado (cartas que saíram sumiriam dos dias anteriores). O histórico passa a começar no marco.
- **Exclusão de conta / inventário:** remover o inventário elimina, em cascata, saídas, verificações e marco; as saídas geradas pela própria remoção dos exemplares somem na mesma transação.
- **Logs:** só agregados, 400 dias. **Referências:** preservadas (não pessoais).
- **Confirmação:** consulta de verificação (zero linhas do inventário) + registro da operação sem ids pessoais.
- **Backups:** dados eliminados permanecem até a expiração do backup; numa restauração, reaplicar as eliminações registradas — o registro precisa identificar o inventário de forma não reversível [D].
- **Para análise jurídica/privacidade (não concluída aqui):** base legal e finalidade (LGPD); prazo para inativos; conteúdo do registro de eliminação; comunicação sobre backups; tratamento de bens como dado patrimonial. **Ter o procedimento não equivale a conformidade legal.**

**C3 — Roteiro manual de eliminação (não executado):**
1. **Pré-condições:** pedido identificado; autorização escrita do proprietário citando o pedido; job da F1 fora de execução.
2. **Acesso:** só `postgres`, pelo executor por arquivo (STD-005 §3); nenhuma RPC exposta.
3. **PRE (gate, leitura):** resolve o inventário do titular; conta linhas da F1 desse inventário; confirma ausência de captura em andamento (mesma trava consultiva do job).
4. **Escrita (transação única):** trava consultiva → apaga verificações → apaga saídas → grava o marco de reinício (se a conta continua) **ou** segue o processo de exclusão do inventário (cascata) → **postcheck interno**: zero linhas da F1 do inventário (exceto o marco), senão aborta.
5. **Falha:** a transação desfaz tudo; nova janela por decisão do operador.
6. **POST (gate, leitura):** contagens zero; registro do executor fora do repositório (hashes, UTC, contagens), sem ids no repositório.

**C4 — Resultado:** a F1-A1 pode ser ativada **sem criar registro pessoal impossível de eliminar**: cascata por inventário + roteiro manual + marco de reinício. **Não** é preciso implementar a exclusão de conta antes da F1-A1 (a F1 não a torna mais difícil); é preciso aprovar a política (Q-F8) e incluir no pacote o marco de reinício e o roteiro. A análise jurídica é recomendada antes de qualquer leitura pelo colecionador (F1-C).

### 37.5 Proteções do inventário

| Proteção | Impedida pelo banco | Só detectada |
|---|---|---|
| Variante, idioma, inventário e `created_at` imutáveis | sim (gatilho BEFORE UPDATE que recusa) | — |
| Saída registrada na mesma transação | sim (gatilho AFTER DELETE por instrução) | — |
| `TRUNCATE` | sim (gatilho BEFORE TRUNCATE que recusa; e `REVOKE TRUNCATE` de `service_role`, que hoje o tem [M]) | — |
| DELETE com gatilhos desligados (`session_replication_role = replica`, `DISABLE TRIGGER`, `DROP TRIGGER`) por administrador | **não** | verificação diária (contagem/impressão) |
| Restauração de backup | — | a verificação do dia seguinte acusa divergência |

Não existe proteção absoluta contra o dono do banco; a garantia é detecção, registrada.

### 37.6 Matriz de decisões (parecer; nenhuma aprovada)

| ID | Proposta | Classificação |
|---|---|---|
| Q-F2 | Opção 2 + linha do tempo da §37.2 + `REPEATABLE READ` | **APROVÁVEL COM RESSALVA** (B2 a provar no TEST) |
| Q-F3 | Regra temporal = 3989 no mesmo instante; gravar `referência(corte)`; paridade diária `referência(now())` × 3989; 3989 não substituída na F1-A1 | **APROVÁVEL COM RESSALVA** (harness repetido sobre a função implementada) |
| Q-F4 | Só saídas + guardas de UPDATE/TRUNCATE + `REVOKE TRUNCATE` de `service_role` + verificação diária | **APROVÁVEL COM RESSALVA** (concorrência no TEST) |
| Q-F5 | Referência de dia sem captura **não** é reconstruída na F1-A1 (estados sem histórico tornam o resultado inexato — casos 02b/03b); lacuna rotulada; inventário nunca tem lacuna | **APROVÁVEL** |
| Q-F8 | Política §37.4 + roteiro + marco de reinício | **APROVÁVEL COM RESSALVA** (análise jurídica antes da F1-C) |
| Q-F1, Q-F6, Q-F7, Q-F9 | inalteradas (§35.10) | — |

### 37.7 Bloqueios e prontidão

**Bloqueios remanescentes:**
1. **B2 (concorrência) não executado** — exige TEST com escrita concorrente; hoje não há identidades TEST nem autorização de janela/roteiro.
2. **Critério de barreira do STD-005 (V02 = CLOSED)** incompatível com o estado atual (OPEN) — decisão do proprietário para o pacote da F1 [D].
3. **Política Q-F8** a aprovar.

**Parecer:** **GO para a rodada A** do STD-005 (contrato, migration, rollback, PRE/POST, harness da §37.1 sobre a função, static check com mutações, roteiro de eliminação, marco de reinício) — **sem execução**. **NO-GO para a rodada B (LIVE)** até: B2 provado no TEST autorizado, V02 redefinido, Q-F8 aprovada e auditoria independente da rodada A.

## 38. F1-A1 — Pacote de execução (rodada A) — DASH-V1-F1-A1-BUILD-01 (2026-12-04/05)

**Estado: PROPOSTA — NÃO EXECUTADA no LIVE.** Artefatos em `database/proposals/2026-12-04-f1-a1-foundation/` (README do pacote = contrato de implantação detalhado). Nenhuma migration, gatilho, job, captura ou eliminação foi aplicada. §§34–37 preservadas.

### 38.1 Decisões adotadas no pacote (para auditoria; nenhuma aprovação registrada em nome do proprietário)

1. **Objetos no esquema `internal`** (fora da API), RLS ligado sem política, nenhum privilégio de cliente: `f1_settings`, `f1_capture_run`, `f1_competence` (CAPTURED/GAP por dia — **lacuna explícita**), `f1_variant_reference` (compartilhada, imutável), `f1_physical_card_exit`, `f1_inventory_check`, `f1_history_floor` (pessoais, cascata do inventário).
2. **Regra de referência em um único modelo** (`src/f1_reference_selection.tpl.sql`), renderizado no corpo de `internal.f1_reference_at` e nos harnesses H1/H2/H4 — a mesma lógica é a que foi testada. Filtro de conhecimento **estrito** (`created_at < instante`). Grava também observação/produto/manual e taxa aplicados quando a referência vem do preço geral ou manual. A 3989 não é tocada.
3. **Correção da §37.2 (REPEATABLE READ):** a captura roda em **READ COMMITTED**, cada etapa numa única instrução (um snapshot), depois da barreira. Em REPEATABLE READ o snapshot seria tirado na primeira leitura — antes ou durante a conferência da barreira — e uma transação confirmada nesse intervalo ficaria de fora; o isolamento não resolve transações abertas. A barreira (`internal.f1_open_transactions`, que limpa o cache de estatísticas a cada leitura) conta toda transação aberta desde antes do corte, escrevendo ou não, e as preparadas.
4. **Paridade × aceite histórico:** zero divergência com a 3989 é exigido só em `referência('infinity') × 3989` na mesma instrução; a referência gravada (`referência(corte)`) é aceita se toda diferença para "agora" tiver causa registrada (observação, PTAX ou manual gravados depois do corte, ou estado alterado depois do corte); a gravação confere contagem e soma com a mesma instrução de controle (`F1_CAPTURE_UNSTABLE`).
5. **Guardas de inventário:** saída registrada por gatilho AFTER DELETE por instrução (mesma transação); BEFORE UPDATE recusa mudar id, variante, idioma, inventário ou `created_at`; BEFORE TRUNCATE recusa; `REVOKE TRUNCATE` de `service_role`. Instante de ativação gravado **depois** de `LOCK … SHARE ROW EXCLUSIVE NOWAIT` em `physical_card` (nenhuma escrita concorrente entre ativação e gatilho).
6. **Verificação de integridade:** inventários com movimento no dia, nunca verificados ou com verificação de 7+ dias; reconfere a verificação anterior pela reconstrução — divergência vira alerta, não bloqueia a referência.
7. **Agendamento criado desativado** (`*/15 3-6 * * *` GMT); ativação em arquivo próprio.

### 38.2 Política mínima de retenção proposta (Q-F8)

Referências e competências: sem expiração (não pessoais). Saídas, verificações e marco: enquanto o inventário existir; eliminação por inventário (`internal.f1_purge_inventory_history`, roteiro com autorização escrita) ou em cascata na exclusão do inventário. Execuções: 400 dias, só contagens e códigos. Backups: dados eliminados persistem até expirar; restauração exige reaplicar as eliminações. Base legal e prazos para contas inativas: análise jurídica pendente.

### 38.3 Testes

| Teste | Estado | Resultado |
|---|---|---|
| H2 casos de borda (24 asserções: empates, inativação/rejeição posterior, zero, ausência, fim de semana, feriado, 21h–24h, PTAX antes/depois, regularização, geral↔específico, sem câmbio, manual BRL/USD, fonte inativa, observação gravada no instante exato) | **EXECUTADO** (leitura, LIVE) | 24/24 PASS |
| H1 paridade × 3989 (3 fatias) | **EXECUTADO** | 38.253 / 0 divergências; ~60 s por fatia de 13 mil |
| H4 liquidação da PTAX (fatia de 19 mil) | **EXECUTADO** | 4.053 liquidadas, 0 inexplicadas |
| PRE da 5405 | **EXECUTADO** (leitura) | todos os booleanos true |
| Static check (V03, V05, V09–V14, gerador determinístico) | **EXECUTADO** | 42 verificações + 19 mutações, 0 falhas; pegou um `*/` dentro do cabeçalho da 5406 (corrigido) |
| Sintaxe da 5405/5406 no PostgreSQL | **NÃO EXECUTADO** | sem analisador offline; exige DDL |
| 5901 validação desfeita (V1–V10) | **NÃO EXECUTADO** | exige 5405 + identidade TEST |
| H3 concorrência (C1–C8) | **NÃO EXECUTADO** | exige 5405 + TEST + duas sessões |
| DRY_RUN, captura, purge, ativação | **NÃO EXECUTADO** | exigem 5405 |

### 38.4 Riscos residuais

- **Tempo da captura:** a instrução de controle percorre o catálogo duas vezes e chama a 3989 uma vez; pelas medições (~60 s por 13 mil na paridade), estima-se **4–6 min** — abaixo do limite de 10 min do job, mas sem folga grande; o DRY_RUN da etapa 2 é o gate.
- Sintaxe e comportamento das funções só se confirmam na etapa 1 (transação única; falha = nada persiste).
- Estados sem histórico lidos na captura (marcados); posições anteriores à ativação; gatilhos desligados por administrador (detectados, não impedidos).
- O 5901 escreve em `physical_card` do inventário TEST dentro de transação desfeita (invisível a terceiros).

### 38.5 Critérios para o próximo GO (etapa 1)

Auditoria independente do pacote; decisões G-V02 (barreira OPEN × V02), G-TEST (identidade, janela e roteiro para 5901/H3) e Q-F8; static check sem falhas; H1/H2/H4 reexecutados se o modelo mudar.

## 39. F1-A1 — Fechamento dos gates e preparação da execução — DASH-V1-F1-A1-RELEASE-READY-01 (2026-12-05)

**Estado: pacote pronto para decisão de execução; NADA executado no LIVE.** Protocolo: `database/proposals/2026-12-04-f1-a1-foundation/F1A1_RELEASE_PROTOCOL.md`.

### 39.1 Decisões consolidadas

| Gate | Situação |
|---|---|
| **G-V02** | Proprietário aceita a independência da F1-A1 em relação à barreira 5389. **STD-005 §2 permite**: cada pacote escolhe e cita as verificações que se aplicam (precedente P8-H). Exceção formal: V02 não aplicável; nenhum objeto do pacote chama ou depende da barreira (static check S9); gates registram o modo e a contagem de identidades só como informação, sem as chaves reservadas do executor (S10). Demais controles mantidos; barreira intocada. |
| **G-TEST** | Protocolo mínimo pronto: identidade própria (`note = 'F1-A1 G-TEST'`), conta de teste criada pelo proprietário com até 20 exemplares de teste, registro fora do repositório, 5901 sempre desfeito, H3 restrito ao inventário de teste, limpeza e remoção com conferência de zero resíduo. Enquanto registrada, a identidade faz reprovar gates de outros pacotes (`identidades_teste ≠ 0`) → janela exclusiva. **Falta:** conta de teste e autorização específica. |
| **Q-F8** | **Política aprovada pelo proprietário com ressalvas:** dados pessoais vinculados ao inventário elimináveis por procedimento controlado; referências compartilhadas preservadas; execuções agregadas por 400 dias; eliminação e reinício nunca reconstroem histórico apagado; backups e restauração seguem a eliminação; contas inativas e conformidade jurídica integral ficam com o ciclo de vida da conta. |

### 39.2 Conferência dos artefatos e correções offline

| Item | Resultado |
|---|---|
| Dependências e ordem (5405 → 5406) | 5406 confere o corpo da rotina da 5405; objetos usados existem no LIVE (PostgreSQL 17.6: `xid8`, `pg_current_xact_id`, `pg_stat_clear_snapshot`, `cron.alter_job`) [leitura] |
| Sintaxe | **Não validada por compilação** (sem analisador offline; só no Gate 1, em transação única) |
| Permissões e proteção | sem alteração; static check S1–S10 |
| Atomicidade | subtransação; zero gravação parcial |
| **Log de falha após rollback** | **Defeito corrigido:** `statement_timeout` (57014) não é capturado por `OTHERS` — a transação inteira do job seria desfeita sem registro. Novo ramo `query_canceled` → `F1_CANCELED` |
| Consistência barreira × leitura | READ COMMITTED, barreira antes de cada instrução de leitura (§38.1) |
| **Guardas desligadas** | **Lacuna corrigida:** a captura agora recusa (`F1_GUARDS_DISABLED`) se os gatilhos de `physical_card` não estiverem ligados |
| **Reversão com histórico** | **Lacuna corrigida:** `ROLLBACK_5405` recusa depois da primeira saída real; criados `F1A1_CONTAIN_GUARDS.sql` (desliga saída e identidade, mantém TRUNCATE recusado) e `F1A1_RESUME_GUARDS.sql` (religa e reinicia `activated_at`) |
| **Reconferência após reinício** | **Defeito corrigido:** a reconferência da verificação anterior chamaria a reconstrução antes do novo `activated_at` (`F1_HISTORY_UNAVAILABLE`) e faria a captura falhar sempre; agora só reconfere verificações posteriores à ativação vigente |
| Imutabilidade, idempotência, job desativado | inalterados e conferidos (S7, T8) |
| Equivalência com os harnesses | modelo da regra inalterado → H1/H2/H4 continuam válidos (T1, T3) |
| 5901 | passa a exigir exatamente a identidade `F1-A1 G-TEST` |

Static check: 55 verificações + 24 mutações, 0 falhas.

### 39.3 Gates de execução

0 preflight e leitura (H1, H2, H4, PRE) · 1 objetos (PRE → 5405 → POST) · 2 5901 + H3 (G-TEST) · 3 DRY_RUN com medição (< 6 min) · 4 uma captura controlada · 5 job desativado → ativação autorizada → 7 fechamentos. Pré-condição, PASS, evidência, STOP e reversão de cada um no protocolo. **No Gate 1, a primeira saída real torna a reversão estrutural indisponível**; resta a contenção.

### 39.4 Parecer

**Gate 1: GO condicionado** a (a) auditoria independente desta rodada, (b) autorização específica com sha256 de `F1A1_MANIFEST.txt` e janela fora de 00:00–03:00, (c) Gate 0 executado com PASS. **Gate 2 em diante: NO-GO** até a conta de teste e a autorização G-TEST.

## 40. F1-A1 — Gate 0 executado (somente leitura) — F1-A1-GATE0-EXECUTION-01 (2026-12-05)

**Gate 0 PASS. Gate 1 não executado** (aguarda autorização vinculada ao sha256 do manifesto e à janela). Pacote congelado: nenhum arquivo regenerado ou alterado nesta rodada.

| Verificação | Resultado |
|---|---|
| `main` = `origin/main` = `84904f9`; só as alterações documentadas da F1 | PASS |
| 24 passos de 10 manifestos: sha256 dos arquivos = manifesto | PASS (0 divergências) |
| `F1A1_MANIFEST.txt` | sha256 `8e9fcc8b3933e00e7e132ca350f86add3d36cccb21c8b6663d6598ac09f94999` |
| 5405 | sha256 `c9bb17c4f0fd5685bc917564007b55ed1b74ebc9519ad0f9417c827b42aea367`; postcheck fixa o md5 dos 10 corpos |
| Contenção | `F1A1_CONTAIN_MANIFEST.txt` íntegro (gate → contenção → gate) |
| Static check (em memória, sem gravar) | 55 + 24 mutações, 0 falhas; arquivos em disco = saída do gerador |
| PRE (LIVE, leitura) | todos os booleanos true; `dependencias_md5` `856853571c76a77649a6f99424f0234c`; barreira OPEN e 0 identidades (informativo, G-V02) |
| Estado | 4.801 exemplares, 4 inventários (1 com cartas), 38.253 variantes; nenhum job F1; nenhum lock em `physical_card`; nenhuma transação longa; papel `postgres` sem `statement_timeout`; `xid8`, `pg_current_xact_id`, `cron.alter_job` presentes; CLI vinculada ao projeto correto |
| H1 paridade (3 fatias) | 38.253 / **0 divergências** (63–74 s por fatia) |
| H4 liquidação da PTAX | 19.253 nesta rodada + 19.000 mais cedo no mesmo dia, mesma PTAX: 8.233 liquidadas, **0 inexplicadas** |
| H2 casos de borda | não repetido: arquivo com o mesmo sha256 do executado hoje (24/24); dados sintéticos, resultado independe do LIVE |

**Defeito encontrado (não bloqueia o Gate 1):** `F1A1_READONLY_HARNESS_MANIFEST.txt` é inválido para o executor — H1, H2 e H4 começam com `begin read only;` e o H1 usa `set_config`, o que o `Test-ReadOnlySql` recusa. Os harnesses foram executados pelo canal de leitura do conector. Correção (remover o manifesto ou reestruturar os harnesses) fica para a próxima rodada A; o manifesto do Gate 1 não é afetado (PRE e POST passam na regra do executor).

## 41. F1-A1 — Gate 1 PASS, Gate 2 adaptado e preparação do Gate 3 — DASH-V1-F1-A1-GATE2-ADAPT-01 (2026-12-05)

**Estado real:** fundação instalada no LIVE (Gate 1 PASS); **nenhuma captura, nenhuma referência, nenhum fechamento — histórico patrimonial ainda não operacional.**

**Gate 1 PASS** — registro do executor `run-20261205T033148Z`: manifesto `8e9fcc8b…94999`, PRE → 5405 (`c9bb17c4…`) → POST, todos aprovados (03:31:48–03:32:01 UTC). Ativação: 03:31:50 UTC de 05/12 (00h31 de Brasília, dentro da faixa 00h–03h desaconselhada pelo protocolo; sem efeito, pois não havia job nem captura).

**Decisão do proprietário:** não criar conta de teste nem ambiente isolado. **5901 e H3 — NÃO EXECUTADOS por decisão do proprietário** (dispensados, não aprovados); arquivos preservados.

**Gate 2 adaptado (leitura, LIVE, 2026-12-05 14h20 UTC):**

| | Resultado |
|---|---|
| G2.1 objetos e permissões | 7 tabelas com RLS, 0 políticas, 0 privilégios de cliente; 10 funções `SECURITY DEFINER` + `search_path` vazio, 0 EXECUTE de cliente ou PUBLIC; `internal` sem USAGE de cliente; nenhuma função privilegiada inesperada — PASS |
| G2.2 proteções | 6 gatilhos em `physical_card` ativos; guarda sobre `id, card_variant_id, language_id, inventory_id, created_at`; 8 gatilhos de imutabilidade/TRUNCATE nas tabelas F1; `service_role` sem TRUNCATE; corpos (md5) das 10 funções = artefato; 3989, preço geral, manual e `remove_my_physical_card` inalterados (`dependencias_md5` = PRE/POST) — PASS |
| G2.3 captura | 0 referências, 0 competências, 0 execuções, 0 verificações, 0 marcos, 0 saídas; nenhum job F1; ativação registrada (1 linha) — PASS |
| G2.4 reconstrução (`READ ONLY`) | posição atual = inventário vivo: 4.803 = 4.803, 0 duplicações, 0 divergências de variante/idioma/inventário em 4 inventários; 2 exemplares criados depois da ativação incluídos; instante anterior à ativação recusado (`F1_HISTORY_UNAVAILABLE`) — PASS |
| G2.5 segurança operacional | todas as consultas em transação somente leitura ou SELECT puro; só contagens; barreira OPEN e 0 identidades, intocadas — PASS |

**Riscos residuais (testes dispensados):** registro de saída em lote, recusa de UPDATE/TRUNCATE em execução, concorrência e eliminação não foram exercitados; dependem do código revisado (static check) e serão observáveis em produção (saídas registradas, verificações diárias, estado das guardas).

**Gate 3 — inspeção do DRY_RUN:** `internal.f1_capture('DRY_RUN')` lê preços, câmbio, catálogo, inventários e `pg_stat_activity`; toda gravação (execução, referências, verificações, competência, retenção) e a trava consultiva estão sob `if not v_dry`; efeitos sem escrita: `set_config` local da identidade sintética (limpo ao fim), `pg_stat_clear_snapshot()`; chama a 3989 (`STABLE`, leitura). **Correção offline:** o arquivo do DRY_RUN passa a provar a ausência de escrita na própria transação (`pg_stat_xact_user_tables` = 0 depois da chamada) e a reprovar acima de 6 min; criado o gate do canal (`statement_timeout` ≥ 7 min) e `F1A1_GATE3_MANIFEST.txt` (`d1a6bbc3…`, só gates). Duas condições objetivas: **(1)** a competência medida precisa ser posterior à ativação — o DRY_RUN só mede a partir de 06/12; **(2)** o canal do conector tem `statement_timeout = 2min` e o percurso é estimado em 4–6 min; o canal do executor ainda não foi medido — o primeiro passo do manifesto reprova se o limite for menor que 7 min.

**Parecer Gate 3:** GO condicionado a autorização, a partir de 06/12, com o primeiro passo (canal) aprovado; se o canal reprovar, NO-GO e decisão sobre o canal. **Gate 4** (primeira captura real, uma competência) e **Gate 5** (agendamento) não autorizados.

## 42. F1-A1 — Correção do Gate 3 (competência e limite de tempo) — F1-A1-GATE3-CORRECTION-01 (2026-12-05)

**Gate 3 v1 STOP** (`run-20261205T142558Z`, manifesto `d1a6bbc3…`, agora **invalidado**): DRY_RUN não executado.

- **Competência:** executado em 05/12, dia da ativação (00:31:50 de Brasília); a rotina mede o dia anterior (04/12), cujo corte é anterior à ativação. Primeira competência elegível: **05/12** (o fechamento é posição no corte de 00:00 de 06/12 + preços conhecidos antes dele; as saídas entre ativação e corte estão registradas). Medível a partir de **06/12 00:00**; captura real dessa competência só entre 00:15 e 02:59 de 06/12. Regra inalterada.
- **Limite de tempo:** `statement_timeout = 120000 ms`, origem `configuration file` — padrão do servidor para toda sessão (Management API, conector, pg_cron), não do executor. Sem opção no executor e sem SET em gate (A inviável); sem outro canal autorizado com retorno (B inviável). **C mínimo (precedente 5899):** DRY_RUN como passo *write* técnico **dentro de transação READ ONLY**, `SET LOCAL statement_timeout = '8min'`, sentinela `F1G3K`; critério de 6 min inalterado. Mecanismo provado por leitura no canal da Management API (8min, `read only`, sentinela aceita). A captura do Gate 4 recebe `SET LOCAL statement_timeout = '10min'` pelo mesmo motivo.
- **Vigente:** `F1A1_GATE3_MANIFEST.txt` v2 `83cf626bc56a4caa7e46e0f95cc7181cbdeb90584c180a1dfed35201a405550d` + `F1A1_GATE3_POST_MANIFEST.txt` `0a326c32…`. `F1A1_ETAPA2_MANIFEST.txt` regenerado (`fb2288d0…`). Manifesto do Gate 1 inalterado. Static check 57 + 27 mutações, 0 falhas.
- **Risco:** limite do serviço HTTP acima de 2 min não medido; corte = STOP sem sentinela.

## 43. Encerramento do Dashboard V1 — CLOSEOUT-DASHBOARD-V1-01 (2026-12-05)

### 43.1 Decisões do proprietário (APROVADAS)

1. **Dashboard V1 — HOMOLOGADO PELO PROPRIETÁRIO.**
2. Os cinco painéis estão aprovados visualmente: **Visão geral, Coleções, Acervo, Pokédex e Valor** (Acervo §24, Pokédex §29, Valor §33; Visão geral e Coleções aprovados nesta data).
3. A V1 não recebe novos refinamentos estéticos nem novas funcionalidades; só correção de defeito comprovado.
4. **Conexão Inteligente** é a próxima prioridade de desenvolvimento.
5. O **Dashboard V2** só é retomado depois da conclusão da Conexão Inteligente.

### 43.2 Alcance da homologação

A homologação cobre a experiência de produto aprovada dos cinco painéis, publicada em `69b1523`, `42ce408` e `84904f9`. **Não** declara concluídas as capacidades históricas da F1 (histórico patrimonial prospectivo): a F1 não tem leitura de cliente nem tela, e o Valor V1 continua sem série histórica (§30–§33). Homologação visual não encerra as pendências técnicas listadas abaixo.

### 43.3 F1-A1 — estado operacional (pendência da V1, não bloqueia a próxima etapa)

| Item | Estado |
|---|---|
| 5405 (fundação) | **Instalada no LIVE** (Gate 1 PASS, 2026-12-05; cópia canônica em `database/schema/5405_create_f1_patrimonial_foundation.sql`, bytes idênticos ao executado) |
| Gate 2 | **PASS adaptado** (leitura; §41). Limitações: 5901 e H3 não executados por decisão do proprietário (sem conta de teste nem ambiente isolado); concorrência e validação desfeita não provadas por execução |
| Gate 3 | **v2 preparado** (§42), ainda **não aprovado em execução real**; último STOP (v1) por competência anterior à janela elegível. Primeira competência elegível 05/12, medível a partir de 06/12 00:00 |
| Captura patrimonial | **Nenhuma** (`f1_competence`/`f1_variant_reference` vazias) |
| Gates 4 e 5 (agendamento e ativação) | **Não autorizados**; job 5406 não criado |

Cada gate seguinte exige autorização própria (STD-005). Defeito conhecido não bloqueante: `F1A1_READONLY_HARNESS_MANIFEST.txt` não é aceito pelo executor (H1/H2/H4 abrem transação própria); as provas H1/H2/H4 foram executadas pelo conector em leitura.

### 43.4 Sequência

Collection V1 (concluída) → Pokédex (consolidada) → **Dashboard V1 (homologado)** → **Conexão Inteligente (próxima)** → Dashboard V2.

## 13. Histórico de decisões

| Data | ID | Tipo | Registro |
|---|---|---|---|
| 2026-10-29 | — | APROVADO | Sequência Collection → Pokédex → Dashboard → Conexão Inteligente; Dashboard sintético e transversal (ROADMAP 2.53) |
| 2026-12-03 | — | APROVADO | Etapa 2 CLOSED; Etapa 3 liberada para descoberta (ROADMAP 4.45) |
| 2026-12-03 | North Star, DASH-01 a DASH-07 | APROVADO | Pedido `DASH-DISCOVERY-01` |
| 2026-12-03 | P-01–P-05, §7–§10, O-01–O-12, Q-01–Q-11 | PROPOSTO / EM AVALIAÇÃO | Esta descoberta; aguardam avaliação independente e decisão do proprietário |
| 2026-12-03 | Implementação incremental; Q-01; Q-03 (necessidade); Q-09 | APROVADO | Pedido `DASH-V1-01`: começar pelos indicadores com SQL e contratos já homologados; a autorização não aprova antecipadamente os demais indicadores propostos |
| 2026-12-03 | DASH-V1-01 | IMPLEMENTADO / TESTADO (local) | §14; homologação visual e funcional pendente |
| 2026-12-03 | DASH-V1-01: KPIs iniciais e direção geral | APROVADO parcialmente | Avaliação do proprietário: KPIs bem recebidos; composição pesada demais; pedido de refino e das 3 cartas mais valiosas (`DASH-V1-02`) |
| 2026-12-03 | DASH-V1-02 | IMPLEMENTADO / TESTADO (local) | §15; homologação visual pendente |
| 2026-12-03 | "Prontas para conquistar" pertence ao Dashboard Pokédex, não à Visão geral | APROVADO | Decisão do proprietário (`DASH-V1-03`); substitui o posicionamento do DASH-V1-01/02. Métrica e leitura (5211) inalteradas; entra no escopo do incremento funcional do Dashboard Pokédex |
| 2026-12-03 | Visão geral sem margens laterais excessivas (largura fluida) | APROVADO (requisito) | Avaliação do proprietário (`DASH-V1-03`) |
| 2026-12-03 | DASH-V1-03 | IMPLEMENTADO / TESTADO (local) | §16; homologação visual pendente |
| 2026-12-04 | Visão geral atual preservada como **baseline provisório**; revisão definitiva depois de Coleções, Pokédex e Valor | APROVADO | Decisão do proprietário (`DASH-V1-04`) |
| 2026-12-04 | Avançar para os dashboards especializados, começando por **Coleções** (GO com SQL e contratos existentes); Pokédex e Valor não iniciados | APROVADO | Decisão do proprietário (`DASH-V1-04`) |
| 2026-12-04 | DASH-V1-04 — painel Coleções | IMPLEMENTADO / TESTADO (local) | §17; homologação visual pendente |
| 2026-12-04 | Indicadores do painel Coleções satisfatórios; **Panorama dos objetivos preservado**; composição dos blocos inferiores rejeitada (densa, repetitiva) | APROVADO (avaliação) | Proprietário (`DASH-V1-04A`) |
| 2026-12-04 | DASH-V1-04A — redesign dos blocos inferiores | IMPLEMENTADO / TESTADO (local) | §18; homologação visual pendente |
| 2026-12-04 | DASH-V1-04A rejeitado visualmente (gráficos grandes, painéis desproporcionais, mais pesado; erros do Next.js); Panorama segue aprovado | APROVADO (decisão) | Proprietário (`DASH-V1-04B`) |
| 2026-12-04 | DASH-V1-04B — correção do erro de execução e blocos analíticos compactos | IMPLEMENTADO / TESTADO (local) | §19; homologação visual pendente |
| 2026-12-04 | DASH-V1-04C — classificação das 10 visualizações de referência (01, 02, 10 alternativas; 05, 06 agora; 04 não recomendar; 07, 08, 09 adiar) | PROPOSTO | §20.1; aguarda auditoria independente e decisão do proprietário |
| 2026-12-04 | DASH-V1-04C — radial, calendário e alternativas por troca de visualização | IMPLEMENTADO / TESTADO (local) | §20; homologação visual pendente |
| 2026-12-04 | Radial "Mais perto da conclusão" removido por redundância com a Completude comparada | APROVADO (decisão) | Proprietário (`DASH-V1-04D`); supera a classificação do item 05 em §20.1 |
| 2026-12-04 | DASH-UX-04 — Não redundância analítica (vale também para Pokédex e Valor) | APROVADO | Proprietário (`DASH-V1-04D`); §4.1 |
| 2026-12-04 | Composição do painel Coleções: comparada · faltantes · evolução lado a lado; Ritmo de conquistas de ponta a ponta (substitui a grade 2 × 2 proposta na mesma rodada) | APROVADO (decisão) | Proprietário (`DASH-V1-04D`) |
| 2026-12-04 | DASH-V1-04D — remoção do radial e nova composição | IMPLEMENTADO / TESTADO (local) | §21; homologação visual pendente |
| 2026-12-04 | DASH-08 — Acervo obrigatório na V1 (cinco dashboards) | APROVADO | Proprietário (`DASH-V1-05`); amplia DASH-02 |
| 2026-12-04 | Matriz de indicadores do Acervo (§22.4) | PROPOSTO | Aguarda auditoria independente e decisão do proprietário |
| 2026-12-04 | DASH-V1-05 — Dashboard Acervo, primeiro incremento | IMPLEMENTADO / TESTADO (local) | §22; homologação visual e funcional pendente |
| 2026-12-04 | DASH-V1-05A — refinamento visual premium do Acervo (GO controlado) | APROVADO (autorização) | Proprietário |
| 2026-12-04 | DASH-V1-05A — destaques por Card Set (padrão) + mapa (alternativa), três níveis de superfície, grade 5·4·3 / 8·4 | IMPLEMENTADO / TESTADO (local) | §23; homologação visual pendente |
| 2026-12-04 | Dashboard Acervo — baseline DASH-V1-05A | **HOMOLOGADO (visual)** | Proprietário; homologação funcional/técnica definitiva pendente das verificações do §24.3–§24.4 |
| 2026-12-04 | Visão geral como baseline visual provisório | APROVADO | Proprietário (`DASH-V1-CHECKPOINT-01`); revisão integrada ao final da V1 |
| 2026-12-04 | Dashboard Pokédex como próximo incremento | APROVADO | Proprietário; não iniciado |
| 2026-12-04 | DASH-V1-CHECKPOINT-01 — consolidação e validação | TESTADO (parcial) | §24; lint/build pendentes no Windows; commit não criado |
| 2026-12-04 | DASH-COL-01 — "Evolução das Conquistas" (título) abrangendo todas as modalidades com histórico, inclusive Pokédex; diferença do Panorama intencional | APROVADO | Proprietário; só título e documentação; §24.1 |
| 2026-12-04 | DASH-V1-06 — GO para descoberta e primeiro incremento do Dashboard Pokédex | APROVADO (autorização) | Proprietário |
| 2026-12-04 | Matriz de indicadores da Pokédex (§25.3) | PROPOSTO | Aguarda auditoria e decisão do proprietário |
| 2026-12-04 | DASH-V1-06 — Dashboard Pokédex, primeiro incremento | IMPLEMENTADO / TESTADO (local) | §25; homologação visual pendente |
| 2026-12-04 | DASH-V1-06A — refinamento visual premium do Dashboard Pokédex (linha do tempo de observações, herói das prontas, emblema do treinador, gerações A, percentual com uma casa truncada) | IMPLEMENTADO / TESTADO (local) | §26; homologação visual pendente |
| 2026-12-04 | DASH-V1-06B — redação da recomendação fiel ao critério P8-02 (sem mudar a regra), etiquetas "Oportunidade"/"Mais avançada", Panorama compacto, evolução em degraus acumulados, trilha simbólica do treinador com "Você está aqui" | IMPLEMENTADO / TESTADO (local) | §27; homologação visual pendente |
| 2026-12-04 | DASH-V1-06C — percentuais com uma casa e arredondamento convencional (Dashboard Pokédex + recomendação de Meu progresso) | APROVADO (proprietário) | §28.1; substitui o truncamento da §26.2 |
| 2026-12-04 | DASH-V1-06C — evolução por observações discretas; frase comparativa da P8-02 também em Meu progresso | IMPLEMENTADO / TESTADO (local) | §28; homologação visual pendente |
| 2026-12-04 | DASH-V1-06 — Dashboard Pokédex (06 → 06C + ajustes do proprietário): composição final §29.2 | **HOMOLOGADO VISUALMENTE** (proprietário) | §29; homologação funcional integral não declarada; commit pendente |
| 2026-12-04 | DASH-V1-07 — Dashboard Valor: descoberta, definições patrimoniais, matriz I-1–I-18, composição A, F1 alternativa C | PROPOSTO | §30; decisões Q-V1–Q-V7 pendentes; implementação não autorizada |
| 2026-12-04 | DASH-V1-07A — Dashboard Valor V1 "Patrimônio explicado" (I-1 a I-8; encaminhamentos Q-V1–Q-V7 da consultoria) | IMPLEMENTADO / TESTADO (local) | §31; homologação visual e aprovação das Q-V pendentes |
| 2026-12-04 | DASH-V1-07B — inclusão de V09 (faixas de preço) e V10 (exposição ao preço geral) | APROVADO (proprietário) | §32; sem SQL nova |
| 2026-12-04 | DASH-V1-07B — redesign do Valor: dez indicadores, treemap + halteres, concentração + histograma, pódio de cartas, qualidade em síntese + detalhes | IMPLEMENTADO / TESTADO (local) | §32; homologação visual pendente |
| 2026-12-04 | Q-V1 revisada — Cartas em destaque por preço de referência unitário; concentração segue por contribuição | APROVADO (proprietário) | §33.3 |
| 2026-12-04 | DASH-V1-07 — Dashboard Valor (07, 07A, 07B + ajustes): composição final §33.2 | **HOMOLOGADO VISUALMENTE** (proprietário) | §33; homologação funcional integral não declarada; commit pendente |
| 2026-12-04 | F1 — histórico patrimonial prospectivo: descoberta, alternativas A–D, recomendação D em fases F1-A/B/C, decisões Q-F1–Q-F9 | PROPOSTO | §34; nada implementado; nenhuma fase autorizada |
| 2026-12-04 | F1-A0 — auditoria de integridade (G1–G7): inventário por reconstrução (só saídas), referência diária às 00h05 com filtro de conhecimento, liquidação da PTAX, plano de equivalência com a 3989, F1-A1 mínima | PROPOSTO | §35; nada implementado; F1-A1 não autorizada |
| 2026-12-04 | F1-A1 preflight — provas P1–P7 (leitura): equivalência 38.253/38.253 no instante atual, captura 48,6 s, matriz de saídas, modelo temporal por início da transação + espera de transações abertas; P1 e P7 PENDENTES | PROPOSTO | §36; F1-A1 não autorizada |
| 2026-12-04 | F1-A1 gates — harness de bordas 22/22 (réplica, leitura); competência = operação iniciada antes do corte e confirmada; linha do tempo 00h00/00h15/03h00 com barreira; política de ciclo de vida e roteiro de eliminação; GO só para a rodada A | PROPOSTO | §37; F1-A1 não autorizada |
| 2026-12-05 | F1-A1 pacote de execução (rodada A): objetos em `internal`, modelo único da regra, READ COMMITTED + barreira, agendamento desativado, roteiro de eliminação; H1/H2/H4 executados em leitura | PROPOSTO | §38; não executado no LIVE |
| 2026-12-05 | G-V02 exceção formal (STD-005 §2); Q-F8 política aprovada com ressalvas; G-TEST protocolo pronto; correções offline (cancelamento registrado, captura recusa guardas desligadas, contenção/retomada, reconferência após reinício) | APROVADO (G-V02, Q-F8 pelo proprietário) · PROPOSTO (demais) | §39; nada executado |
| 2026-12-05 | F1-A1: Gate 1 executado (PASS); 5901 e H3 dispensados pelo proprietário; Gate 2 adaptado por leitura (PASS) | APROVADO (dispensa) · IMPLEMENTADO (5405) | §41; sem captura |
| 2026-12-05 | Dashboard V1 — HOMOLOGADO PELO PROPRIETÁRIO (cinco painéis aprovados visualmente); V1 sem novos refinamentos nem funcionalidades, salvo defeito comprovado | **APROVADO** (proprietário) | §43; capacidades históricas da F1 não incluídas |
| 2026-12-05 | Conexão Inteligente é a próxima prioridade; Dashboard V2 só depois dela | **APROVADO** (proprietário) | §43.4; ROADMAP 4.53 |
| 2026-12-05 | F1-A1 mantida como pendência operacional da V1 (5405 no LIVE; Gate 3 v2 pendente; Gates 4/5 não autorizados), sem bloquear a próxima etapa | **APROVADO** (proprietário) | §43.3 |

## Revision History

| Versão | Descrição |
|---|---|
| 0.1 | **Criação (2026-12-03, `DASH-DISCOVERY-01`).** Fundação documental da Etapa 3: North Star e DASH-01–DASH-07 (APROVADO); princípios; escopo e exclusões; inventário de capacidades e maturidade dos dados verificado no LIVE (somente leitura); propostas por dashboard, com Valor aprofundado; oportunidades O-01–O-12; direções de UX e navegação; priorização; questões Q-01–Q-11. Nada implementado. |
| 0.2 | **Implementação incremental autorizada e DASH-V1-01 (2026-12-03).** Rótulos IMPLEMENTADO/TESTADO/HOMOLOGADO; Q-01, Q-03 (como necessidade) e Q-09 aprovados; nova §14 com a primeira entrega (página inicial, navegação temática provisória no topo, Visão geral com seis blocos de contratos homologados), evidências e limitações. Nada publicado nem homologado. |
| 0.3 | **DASH-V1-02 (2026-12-03).** Avaliação do proprietário registrada (KPIs aprovados como primeiro passo; composição pesada); nova §15: Visão geral mais leve (faixa única de indicadores, painel valor + 3 cartas mais valiosas, foco sem bloco escuro), reuso de R1-C + R1-F numa única leitura (sem SQL novo), o que foi absorvido da referência "Glassy", evidências e pendências. Nada publicado nem homologado. |
| 0.4 | **DASH-V1-03 (2026-12-03).** Nova §16: pesquisa de skills e referências de dashboard (inventário, uso, recomendação), diagnóstico e correção das margens laterais (largura fluida por container), "Prontas para conquistar" movida para o escopo do Dashboard Pokédex (APROVADO), matriz de visualizações, cobertura segmentada, valor por Card Set e sinais de referência nas cartas (tudo de R1-C/R1-F, sem SQL novo), evidências e questões. Nada publicado nem homologado. |
| 0.5 | **DASH-V1-04 (2026-12-04).** Decisões do proprietário (Visão geral como baseline provisório; avançar para os dashboards especializados, começando por Coleções); nova §17: painel Coleções com contratos reutilizados (5182, 5358), matriz de indicadores, decisões visuais, estados, evidências e pendências. Nada publicado nem homologado. |
| 0.6 | **DASH-V1-04A (2026-12-04).** Avaliação do proprietário (Panorama preservado; blocos inferiores densos); nova §18: alternativas A/B, colunas comparativas, treemap de faltantes, evolução anotada, "Set mais novo", correções no `MMKYUChart` (clique, cores na troca de tema). Indicadores e contratos inalterados. Nada homologado. |
| 0.7 | **DASH-V1-04B (2026-12-04).** Rejeição visual do V1-04A registrada; causa comprovada do erro de execução (cores dos tokens em sintaxe que o zrender não interpreta) e correção no `MMKYUChart`; blocos analíticos compactos (5·3·4). Indicadores e contratos inalterados. Nada homologado. |
| 0.8 | **DASH-V1-04C (2026-12-04).** Nova §20: avaliação das 10 visualizações de referência (pergunta, contratos, redundância, custo, celular, classificação); implementados "Mais perto da conclusão" (radial de um anel) e "Ritmo de conquistas" (calendário que distingue sem avanço de sem registro); alternativas por troca de visualização (Barras, Mapa, Por coleção) sem substituir as formas aprovadas; donut não recomendado; 07, 08 e 09 adiados. Sem leituras novas. Nada homologado. |
| 0.9 | **DASH-V1-04D (2026-12-04).** Avaliação do proprietário: radial "Mais perto da conclusão" rejeitado por redundância com a Completude comparada; princípio DASH-UX-04 (não redundância analítica) aprovado em §4.1; nova §21: remoção do radial; composição ajustada pelo proprietário (completude comparada, faltantes e evolução lado a lado; Ritmo de conquistas de ponta a ponta); legenda do calendário ao lado da grade; evidências. Leituras e regras inalteradas. Nada homologado. |
| 0.10 | **DASH-V1-05 (2026-12-04).** DASH-08 aprovado (Acervo obrigatório; cinco dashboards na V1; §3, §5); nova §22: visão do Dashboard Acervo, unidades canônicas, fontes homologadas, matriz de indicadores, composição implementada (Panorama, composição por Set/raridade/exemplares por carta, organização física e conservação), diagnóstico Panorama × Evolução de Coleções (fora do escopo), evidências e questões abertas. Sem SQL nova. Nada homologado. |
| 0.11 | **DASH-V1-05A (2026-12-04).** Nova §23: avaliação da primeira versão do Acervo, alternativas avaliadas, composição em três níveis (5·4·3 / 8·4), destaques por Card Set como padrão e mapa como alternativa, colunas de exemplares por carta refinadas, organização física em três colunas com ação "sem local", raridade e conservação compactas; nomes de raridade repetidos desambiguados pelo código (regra da R1-H). Mesmos indicadores e leituras. Nada homologado. |
| 0.12 | **DASH-V1-CHECKPOINT-01 (2026-12-04).** Nova §24: estado consolidado dos cinco dashboards (Visão geral baseline provisório; Acervo homologado visualmente, baseline 05A; Coleções em avaliação; Pokédex próximo; Valor pendente; Conexões na V2), componentes compartilhados reverificados (inclusive o relatório de evolução da coleção, pendência do §19 encerrada), validações do checkpoint e gate (lint/build não executáveis no ambiente do agente → commit não criado), pendências não bloqueantes. |
| 0.13 | **DASH-COL-01 (2026-12-04).** Título "Evolução das Conquistas" no Dashboard Coleções; registrado que o gráfico abrange todas as modalidades com histórico (inclusive Pokédex) e que a diferença em relação ao Panorama é intencional; retirada a classificação dessa diferença como pendência no checkpoint (§24.1, §24.4); nota de resolução no §22.6 (histórico preservado). Relatório R2-F mantém o nome. |
| 0.14 | **DASH-V1-06 (2026-12-04).** Nova §25: Dashboard Pokédex — objetivo, fontes homologadas da Etapa 2 reutilizadas sem regra nova (R1, 5201, 5211, 5399, 5401, `buildProgress`, `trainerJourney`, `EvolutionChart`), matriz, composição (Panorama Nacional; gerações 7 · próximas conquistas 5; evolução 8 · treinador 4), evidências (números iguais a Meu progresso) e limitações. Nada homologado. |
| 0.15 | **DASH-V1-06A (2026-12-04).** Nova §26: refinamento visual do Dashboard Pokédex — diagnóstico por bloco, linha do tempo de observações no lugar do gráfico, herói das 58 prontas, emblema do treinador, gerações como lista refinada (A), percentual com uma casa truncada, composição 7 · 5 / 7 · 5, evidências. Sem regra nova; nada homologado. |
| 0.16 | **DASH-V1-06B (2026-12-04).** Nova §27: diagnóstico da frase sobre Galar (critério real da P8-02: entre gerações com prontas) e redação corrigida só no Dashboard; etiquetas com critério; Panorama 204 → 192 px; alternativas da evolução (A/B/C) e degraus acumulados escolhidos; símbolos e seta da trilha do treinador; evidências. Sem regra nova; nada homologado. |
| 0.17 | **DASH-V1-06C (2026-12-04).** Nova §28: arredondamento convencional com uma casa (mesma função no Dashboard e em Meu progresso), evolução por observações discretas (pontos reais, ligações secundárias, agora distinto), precisão semântica da recomendação em Meu progresso (P8-02 preservada), evidências e limitações. Nada homologado. |
| 0.18 | **DASH-V1-POKEDEX-CLOSEOUT-01 (2026-12-04).** Nova §29: Dashboard Pokédex VISUAL HOMOLOGADO pelo proprietário; composição final; decisões consolidadas (percentual, P8-02, etiquetas, integridade histórica, gamificação); fontes; evidências do fechamento; pendências não bloqueantes; próximo incremento Valor. Ajustes diretos §28.4a–g registrados. |
| 0.19 | **DASH-V1-07 (2026-12-04).** Nova §30: descoberta do Dashboard Valor — diagnóstico das fontes de Pricing (JustTCG, PTAX, 3983/3989, sem histórico de preço para o titular, inventário sem rastro de saídas), metodologia do valor estimado, definições patrimoniais, métrica de cobertura, composição disponível, unitário × contribuição, decomposição de efeitos, F1 (alternativas A/B/C), matriz de 18 indicadores, composições A/B/C, Premium, segurança, performance, riscos e decisões Q-V1–Q-V7. Tudo PROPOSTO. |
| 0.20 | **DASH-V1-07A (2026-12-04).** Nova §31: Dashboard Valor V1 implementado localmente — leitura única reaproveitada, fórmulas e populações, Q-V7 (alteração × verificação; PTAX por data de observação), composição, evidências, tempos e limitações. Não homologado. |
| 0.21 | **DASH-V1-07B (2026-12-04).** Nova §32: diagnóstico visual da V1, dez indicadores (V01–V10) com fórmulas e populações, validação real de V09/V10, alternativas, composição final e desvio justificado, evidências, tempos e limitações. Não homologado. |
| 0.22 | **DASH-V1-VALUE-CLOSEOUT-01 (2026-12-04).** Nova §33: Dashboard Valor VISUAL HOMOLOGADO; composição final; Q-V1 revisada (cartas por preço unitário, concentração por contribuição); definições finais V01–V10; diagnóstico do erro `unitRanking` (transitório, não reproduzível); conferência, testes, regressão, segurança, desempenho e pendências. |
| 0.23 | **DASH-V1-F1-DISCOVERY-01 (2026-12-04).** Nova §34: fronteira funcional do histórico patrimonial, auditoria (inventário só com entrada/saída por RPC e saídas sem rastro; preços imutáveis com `created_at` de conhecimento e refresh contínuo; 64% de variante-dia com nova observação; PTAX da observação; avaliação calculada na aplicação), alternativas A–D, 12 cenários, fechamento e integridade temporal, decomposição exata por convenção com exemplo reconciliado, fases, escala, UX futura e decisões Q-F1–Q-F9. Tudo PROPOSTO; nenhuma fotografia real. |
| 0.24 | **DASH-V1-F1-A0 (2026-12-04).** Nova §35: auditoria de integridade da F1 (somente leitura) — seleção e conversão já no banco (3989); liquidação da PTAX medida (70% das observações convertidas antes da PTAX do dia; 25% entre 21h e 24h); 19,8% das observações chegam após o dia observado; estados de mapeamento sem histórico; `service_role` sem limite de tempo; inexistência de exclusão de conta. G1–G7, decomposição ao centavo com ordem e convenções, requisitos de ciclo de vida, escala revista (~9,5 GB lógico/ano a 100 mil contas) e F1-A1 mínima (saídas + referência diária + verificação). §34 preservada; contradições em §35.9. Tudo PROPOSTO. |
| 0.25 | **DASH-V1-F1-A1-PREFLIGHT-01 (2026-12-04).** Nova §36: provas de viabilidade em leitura — réplica temporal da 3989 sem divergência nas 38.253 variantes (9 campos, mesmo snapshot); liquidação da PTAX medida (7.181 variantes, +R$ 5.001,85 em 2 min); captura do catálogo em 48,6 s; inventário completo dos caminhos de alteração de exemplares (inclui TRUNCATE de `service_role`); modelo temporal pelo início da transação com espera de transações abertas; custos de reconstrução; ciclo de vida por inventário. P2–P6 PASS; P1 e P7 PENDENTES. Nada implementado. |
| 0.26 | **DASH-V1-F1-A1-GATES-02 (2026-12-04).** Nova §37: divergência do "TEST autorizado" (modo da barreira no LIVE, 0 identidades, barreira OPEN; tabelas de Pricing globais); harness de bordas em CTEs sintéticas, 22/22 PASS; preço negativo impossível por CHECK; preço 0,00 esconde o geral (achado); competência pela opção 2 e linha do tempo única com barreira e `REPEATABLE READ`; B2 não executado; aceite histórico por explicabilidade; ciclo de vida (dados pessoais, política, roteiro, marco de reinício); proteções impedíveis × detectáveis; GO para a rodada A, NO-GO para execução. Nada implementado. |
| 0.27 | **DASH-V1-F1-A1-BUILD-01 (2026-12-05).** Nova §38: pacote da F1-A1 (rodada A) em `database/proposals/2026-12-04-f1-a1-foundation/` — 5405 (estruturas, guardas, rotina, eliminação), 5406 (job desativado), 5901, PRE/POST, DRY_RUN, ativação/desativação, rollback, H1–H4, gerador e static check. Correção da §37.2: READ COMMITTED com etapas em instrução única depois da barreira (REPEATABLE READ tiraria o snapshot antes da barreira). H2 24/24, H1 38.253/0, H4 0 inexplicadas, PRE true, static check 42+19 sem falhas. Nada executado no LIVE. |
| 0.28 | **DASH-V1-F1-A1-RELEASE-READY-01 (2026-12-05).** Nova §39: G-V02 (exceção formal por STD-005 §2), G-TEST (protocolo e arquivos de registro, estado, limpeza e remoção), Q-F8 aprovada com ressalvas; conferência dos artefatos com quatro correções offline; protocolo de gates 0–5; Gate 1 GO condicionado, Gate 2+ NO-GO. Nada executado no LIVE. |
| 0.29 | **F1-A1-GATE0-EXECUTION-01 (2026-12-05).** Nova §40: Gate 0 PASS (hashes, static check, PRE, H1 38.253/0, H4 0 inexplicadas); defeito do manifesto de harnesses registrado; Gate 1 pronto para autorização. Nada escrito no LIVE. |
| 0.30 | **DASH-V1-F1-A1-GATE2-ADAPT-01 (2026-12-05).** Nova §41: Gate 1 PASS (5405 no LIVE); dispensa de 5901/H3; Gate 2 adaptado por leitura PASS; inspeção do DRY_RUN e manifesto do Gate 3 (canal + prova de não escrita + 6 min); condições: medir a partir de 06/12 e canal ≥ 7 min. Histórico ainda não operacional. |
| 0.31 | **F1-A1-GATE3-CORRECTION-01 (2026-12-05).** Nova §42: causas do STOP do Gate 3 v1 (dia da ativação; `statement_timeout` de 2 min do servidor); competência 05/12 elegível a partir de 06/12; Gate 3 v2 (DRY_RUN em transação READ ONLY com limite local de 8 min e sentinela); Gate 4 com limite local de 10 min; manifesto v1 invalidado. |
| 0.32 | **CLOSEOUT-DASHBOARD-V1-01 (2026-12-05).** Nova §43: Dashboard V1 homologado pelo proprietário (cinco painéis), V1 congelada salvo defeito comprovado, Conexão Inteligente como próxima prioridade e Dashboard V2 depois dela; estado operacional da F1-A1 (5405 no LIVE, Gate 2 adaptado, Gate 3 v2 pendente, sem captura, Gates 4/5 não autorizados); campo Status atualizado. |
