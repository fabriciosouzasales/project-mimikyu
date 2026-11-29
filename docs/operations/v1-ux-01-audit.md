# V1-UX-01 — Auditoria de UX e responsividade da Collection

| Campo | Valor |
|---|---|
| **Documento** | Registro da auditoria prática da V1-UX-01 (achados, correções, retestes) |
| **Versão** | 1.3 (2026-11-29, publicação) |
| **Status** | **CONCLUÍDA (2026-11-29): revisão de UX aprovada pelo proprietário** — auditoria (itens 1–7a) e ajustes UX-01 a UX-09, com os refinamentos intermediários. P3 registrados. Lint e build PASS; commit `53b9418` publicado na Vercel Production e aprovado em produção (2026-11-29). |
| **Normas** | ROADMAP, atividade transversal V1-UX-01; North Star B3, B5 e B6; decisão do proprietário de 2026-11-28 (alvos de 44 px nos campos, transferidos da V1-15) |

## Método

- **Onde:** produção (`www.mmkyu.com.br`), conta do proprietário, navegador de testes, só leitura. Diálogos foram abertos e fechados sem confirmar nada.
- **O que a varredura mede**, por tela e viewport, inspecionando o DOM:
  - rolagem horizontal do documento e do `main`;
  - elementos que passam da borda;
  - controles visíveis menores que 44 px no celular ou 24 px no desktop;
  - campos com fonte abaixo de 16 px no celular (o iOS dá zoom ao focar);
  - imagens distorcidas;
  - texto abaixo de 11 px;
  - controles sem nome acessível;
  - ações do cabeçalho fora da tela.
- **Capturas:** usadas onde a medição não basta (vidro, legibilidade, composição).

## Cobertura

| Tela ou jornada | 320 | 375 | 430 | 768 | 1024 | 1366 | 1920 | Claro | Escuro |
|---|---|---|---|---|---|---|---|---|---|
| Minhas coleções (Cards, Lista, Carrossel) | ✓ | ✓¹ | — | ✓ | ✓¹ | ✓ | — | ✓¹ | ✓ |
| Coleção Set padrão (Heróis Excelsos) | ✓ | ✓ | — | ✓ | ✓¹ | — | — | — | ✓ |
| Coleção Master Set (Megaevolução, Celebração) | ✓ | ✓¹ | — | ✓¹ | ✓¹ | — | ✓ | — | ✓ |
| Coleção Pokédex | ✓ | ✓¹ | — | ✓¹ | ✓¹ | ✓¹ | ✓¹ | ✓¹ | ✓ |
| Coleção livre (Promo Megaevolução) | ✓ | ✓ | ✓ | ✓ | — | — | — | ✓ | ✓ |
| Meu acervo | ✓ | — | — | ✓ | — | — | — | — | ✓ |
| Cartas favoritas · Lista de desejos · Meus locais | ✓ | — | — | — | — | ✓ (lista) | — | — | ✓ |
| Checklist (relatório em página) | ✓ | — | — | — | — | — | — | — | ✓ |
| Fichário (página, ferramentas, paginação) | ✓ | ✓ | — | — | — | — | — | — | ✓ |
| Diálogos: Nova coleção, Adicionar cartas novas, Set inteiro, Adicionar do acervo, Ajustes, Compartilhar, menu Relatórios | — | ✓ | — | — | — | — | — | — | ✓ |
| Compartilhada como EDITOR e VIEWER | Coberta na E4 (2026-11-27, contas reais) | | | | | | | | |

¹ Medido em rodadas anteriores (V1-15 e reteste da E4), na mesma versão.

## Achados e correções

| # | Sev. | Onde | Achado | Correção |
|---|---|---|---|---|
| 1 | **P1** | Cabeçalho, 320 px, todas as telas | O botão de tema saía da tela (direita em 329 px), a pesquisa era espremida para 16 px de largura e o título encostava nos ícones | Título com reticências (`min-w-0 truncate`), ícones sem encolher, espaçamentos menores no celular (`header.tsx`, `global-search.tsx`, `mobile-nav.tsx`) |
| 2 | **P1** | Campos de formulário no celular (diálogos, Ajustes, Compartilhar, Acervo, Lista de desejos) | Fonte de 14 px faz o iOS dar zoom ao focar; altura de 36 px | Primitives `Input`, `Select` e `Textarea`: 16 px e 44 px de altura no celular, 14 px e 36 px a partir de `md`. Barras do Acervo e da Lista de desejos alinhadas |
| 3 | **P2** | Botões no celular | `default` com 36 px; `sm`/`icon`/`icon-sm` com 26–36 px | `Button`: `default` e `lg` com 44 px no celular. `sm`, `icon` e `icon-sm` mantêm o desenho e ganham área de toque de 44 px (`touch-target`) |
| 4 | **P2** | Fichário, celular | Paginação com 30 px, voltar e painel com 36 px, ferramentas com 40 px | `touch-target` na paginação, nos botões do topo e na barra de ferramentas |
| 5 | **P2** | Cartas da coleção | Ação "Exemplares nesta coleção" com 32 px | `touch-target` |
| 6 | **P2** | Menu Relatórios, celular, escuro | A folha inferior ficava quase transparente sobre o hero (texto do menu sobre os números da página) | Folha quase opaca no celular (escuro 96%, claro 90%) |
| 7a | **P2** | Diálogos de adicionar cartas, 320–375 px | Cancelar e Revisar empilhados no rodapé roubavam a área das cartas, e a instrução era cortada | Rodapé no celular: contagem ou instrução na linha de cima e as duas ações lado a lado, de 44 px (`acervo-add.module.css`, compartilhado pelos diálogos de adicionar) |
| 7 | **P2** | Tablet vertical (768–1023 px) | A barra lateral ocupava cerca de 290 px e deixava 473 px para o conteúdo | Barra lateral só a partir de 1024 px. No tablet vertical, menu pelo botão do cabeçalho e conteúdo na largura toda |
| 8 | P3 | Preço sob a carta | Pílula com 17 px de altura | Mantida: ampliar a área tocaria a carta |
| 9 | P3 | Etiquetas (variante, idioma) | Texto de 10,5 px em negrito | Mantido: etiqueta curta, legível |
| 10 | P3 | Rodapé de "Adicionar cartas do acervo" | Instrução cortada com reticências em 375 px | Registrado |

Nada de P0 encontrado. Também conferido em todas as telas medidas:
- nenhuma rolagem horizontal no conteúdo;
- nenhum controle sem nome acessível;
- nenhuma imagem distorcida;
- o foco entra nos diálogos e o Esc os fecha.

## Reteste (servidor local, 2026-11-28)

| Item | Viewport e tema | Resultado |
|---|---|---|
| 1 Cabeçalho | 320 claro e escuro | Os seis controles dentro da tela (tema em 272–308 px) e título com reticências. Medição sem nenhum controle fora da tela |
| 2 Campos | 320 e 375 (diálogo Adicionar do acervo, Ajustes) | 16 px e 44 px de altura; nenhum campo que dispare zoom |
| 3–5 Botões, fichário e cartas | 320, 375 | Fichário: nenhum controle abaixo de 44 px de área de toque. Coleção livre: só restam as pílulas de preço (P3) |
| 6 Menu Relatórios | 375 escuro | Folha opaca, itens legíveis; Esc fecha e devolve o foco ao botão |
| 7 Tablet | 768 claro; 1024 | 768 sem barra lateral, com menu no cabeçalho e conteúdo na largura toda. 1024 com barra lateral. Nenhuma rolagem horizontal |
| 7a Rodapé dos diálogos | 320 | Cancelar e Revisar lado a lado, com 140 × 44 px cada; instrução inteira |
| Teclado | 375 | Tab percorre os controles com contorno de 2 px em `:focus-visible` |

Verificações: tsc PASS; `lib/colecoes` 824/824.

**Alcance além da Collection:** os primitives (Button, Input, Select, Textarea) e a barra lateral valem no app inteiro. A partir de `md` o desenho fica igual ao de antes (`md:h-9`, `md:text-sm`). Muda só o celular e, no caso da barra lateral, o tablet vertical. As telas administrativas que definem a própria altura (`h-9`) ficam como estavam.

## Ajuste UX-01 — Carrossel de Minha biblioteca (pedido do proprietário, 2026-11-28)

- **Problemas:**
  - vizinhos escurecidos até virarem sombra (opacidade de 0,13–0,61);
  - até 4 vizinhos por lado formando uma "parede";
  - setas soltas nas bordas, longe do fichário;
  - sem indicação da posição;
  - abaixo da fita, só nome e tipo, sem progresso nem ação de abrir.
- **Ajustes (`library-carousel.tsx`, `library-carousel.module.css`):**
  - vizinhos com opacidade 0,86 → 0,72 → 0,44 e contorno de luz no escuro;
  - até 3 vizinhos por lado;
  - luz mais forte atrás da frente no escuro;
  - um painel logo abaixo do fichário, com ‹ "N de M coleções" ›, nome, tipo e expansão, progresso (o mesmo dado do modo Cards, `collectionProgressView`) e "Abrir coleção";
  - vizinho toca para centralizar e a frente abre (como antes). Seta do teclado, Home/End, arrasto e roda seguem como estavam.
- **Reteste (servidor local):**
  - 320 e 375 escuro, 430 claro, 768 escuro e 1366 escuro: sem rolagem horizontal; vizinhos legíveis com logo e código; setas e "Abrir coleção" com 44 px no celular.
  - Interações conferidas pelo estado: toque no vizinho centraliza; botão Próxima avança; →/Home navegam com foco visível; arrasto troca sem abrir.
  - O modo Cards abre normalmente.

## Ajuste UX-02 — Modo Cards de Minha biblioteca (pedido do proprietário, 2026-11-28)

- **Problemas:**
  - expansão cortada com reticências numa linha só e repetindo o título ("ME6 – Reinado Delta" sob "Reinado Delta");
  - quantidade e percentual espremidos ao lado de uma barra de 3 px de pouco contraste;
  - barras desalinhadas numa mesma linha quando um nome quebrava;
  - grade de 13,5rem: fichários grandes demais em 1024 px (2 colunas) e apertados no desktop largo.
- **Ajustes (`library-view.tsx` → `Shelf`, `colecoes.module.css`):**
  - nome em até 2 linhas;
  - selo do tipo e identificação da expansão: só o código quando o nome é o do Set; Pokédex com "Pokédex Nacional"; detalhe longo quebra em até 2 linhas;
  - progresso em linha própria: "N de M" à esquerda, percentual em destaque à direita ("Completa" em dourado); barra de 5 px na largura toda, trilho mais visível;
  - coleção livre: só "N cartas reunidas", sem barra nem percentual;
  - barras alinhadas por linha da grade;
  - grade por largura disponível (já sem a barra lateral): coluna mínima de 12rem até 1279 px, 13rem até 1535 px e 15rem acima; celular com 7,75rem.
- **Sem mudança:** cálculos (`collectionProgressView`, `progressPercentText`, `progressBarPercent`), consultas, Lista e Carrossel (seguem com `CollectionKindLine`), capa, ação de abrir e foco.
- **Reteste (servidor local):** 320, 375, 430, 768, 1024, 1366, 1600 e 1920 px, claro e escuro. Colunas: 2, 2, 2, 3, 3, 4, 4, 5. Nenhuma rolagem horizontal, nenhum cartão fora da tela, barras alinhadas. Único corte: o detalhe longo de "Coleção Clássica" a 320 px (2 linhas e reticências; o nome acessível segue completo). tsc PASS.

## Ajuste UX-02.1 — Modo Cards como estante compacta (2026-11-28)

A UX-02 não foi aprovada: fichários grandes demais (265–298 px), poucas coleções por tela e rolagem longa.

- **Conceito:** estante compacta.
  - Fichários em tamanho de objeto, que não crescem com a tela: 168 px a partir de 1024 px, 184 px a partir de 1700 px e 152 px no tablet.
  - Colunas de largura fixa (`justify-content: space-between`): o espaço que sobra vira respiro entre os fichários.
  - Cada linha repousa numa prateleira fina e contínua: tábua opaca de 7 px logo abaixo da base, desenhada por item e recortada na borda da grade.
- **Informações:**
  - nome em até 2 linhas;
  - selo do tipo e só o código da expansão ("ME5.5CC"), porque a capa já traz o logo e o nome. Pokédex com "Nacional" ao lado do selo; livre com o código da capa;
  - "N de M" e o percentual; barra de 4 px;
  - livre só com "N cartas reunidas".
  - O nome completo segue na Lista, no Carrossel e no nome acessível.
- **Interação:** foco com contorno de 2 px em volta do fichário e das informações; nome em dourado no hover; o fichário continua levantando no hover e no foco; o card inteiro é o alvo de toque.
- **Comparação com a UX-02 (1600×900):**
  - fichário de 265 px para 168 px;
  - de 4 para 6 por linha;
  - a biblioteca de 11 coleções passou de ~1.500 px de altura (3 linhas) para 674 px (2 linhas) e cabe numa tela.
- **Reteste (servidor local):**

  | Viewport | Colunas | Fichário |
  |---|---|---|
  | 320 | 2 | 128 px |
  | 375 | 2 | 156 px |
  | 430 | 2 | 183 px |
  | 768 | 4 | 152 px |
  | 1024 | 3 | 168 px |
  | 1366 | 5 | 168 px |
  | 1600 | 6 | 168 px |
  | 1920 | 6 | 184 px |

  - Claro e escuro, sem rolagem horizontal, nada cortado e barras alinhadas por linha.
  - Teclado: o Tab percorre o card e a alça "Mover", com foco visível.
  - Carrossel e Lista inalterados. tsc PASS.

## Ajuste UX-03A — Ampliação da carta pelo clique (2026-11-28)

- **Decisão do proprietário:** tirar a lupa ("Ver carta") da cápsula de ações e ampliar a carta ao clicar ou tocar nela, usando o mesmo visualizador (V1-08).
- **Implementado (`binder-slot.tsx`, `binder-workspace.tsx`, `shared-binder-editor.tsx`):**
  - **Mouse:** clicar na carta presente amplia.
  - **Teclado:** Enter ou Espaço ampliam.
  - **Esc:** fecha, como antes.
  - **Ordem preservada:** carta da mão (colocar), seleção (Ctrl/⌘/Shift ou modo seleção), imagem do bolso e arraste (`justDragged`) vêm antes e nunca ampliam.
  - **Bolso vazio ou reservado:** o clique continua sendo "Adicionar carta".
  - `aria-pressed` só no modo de seleção.
- **Conflitos e menor alternativa adotada:**
  1. **Toque × ações do bolso (E4 · D-E4-7):** no celular não há hover; a cápsula aparece pelo foco do primeiro toque. Se o primeiro toque ampliasse, as ações ficariam inalcançáveis. Por isso o primeiro toque revela as ações e o segundo toque na mesma carta amplia. Mouse e teclado ampliam de imediato.
  2. **Bolso reservado:** o clique já é "Adicionar carta". A lupa continua só nesse bolso, para ver a carta reservada.
- **Reteste (servidor local, conta do proprietário):**
  - Set padrão (Heróis Excelsos, 3×3): 1366 escuro e 375 escuro.
  - Master Set (Megaevolução, 3×3): 1920 escuro.
  - Pokédex (4×4): 768 claro.
  - Fichário compartilhado entre coleções (Coleção Clássica, 3×3): 1024 claro.
  - Resultado:
    - clique, Enter e Espaço ampliam; Esc fecha;
    - "Levar para a Bandeja" e "Devolver" não ampliam;
    - Ctrl+clique e clique no modo seleção só selecionam;
    - arrastar e soltar no mesmo bolso não amplia;
    - bolso vazio ou reservado abre "Adicionar ao bolso";
    - lupa do bolso reservado abre a ampliação.
  - O toque foi simulado (eventos `pointerType: touch`), sem aparelho real.
- **Não verificado:**
  - coleção livre (sem fichário montado);
  - EDITOR e VIEWER do fichário compartilhado (precisam de outra conta);
  - formatos 2×2, 4×3, 4×5 e 5×4 (nenhuma coleção da conta os usa);
  - toque real em aparelho.
- Após fechar a ampliação o foco vai para a página, e não para a carta. É comportamento anterior do visualizador e não foi alterado.
- **Testes:** teste estrutural `binder-card-view.test.ts` atualizado para a nova decisão; `lib/colecoes` 824/824; tsc PASS.

## Ajustes UX-04 a UX-09 (aprovados; detalhe em `docs/log.md`, 2026-11-28)

| Ajuste | Resultado aprovado |
|---|---|
| UX-04 | Placeholders da Pokédex, página 2: endereço oficial `www.mmkyu.com.br` e QR para `https://www.mmkyu.com.br/` (decodificado); "Relatórios" sem corte pela linha dourada. Contrato D7 1.94 (§4q) |
| UX-05 / 05.1 | Grade da coleção Pokédex: número nacional no rodapé à esquerda e preço no canto inferior direito, os dois no mesmo chip (18 px, raio 4 px, mesma base) |
| UX-06 | Palco do hero da Pokédex: o disco de Pokébola deu lugar ao rabisco dos "olhos" da marca (traço oficial de `booklet-brand.tsx`, exportado como `ScribbleMark`) |
| UX-07 | Menu lateral do fichário com o vidro grafite do menu Relatórios; base mais densa no tema claro |
| UX-08 | Botões da Collection: 44 px no celular e 36 px a partir de md, raio 8 px, 14 px/500; chips de barra (32 px) e o tamanho `sm` mantidos |
| UX-09 | Meus locais: "Fichário digital" abre o fichário em sobreposição (`BinderOverlay`, leitura `readLocationBinder`) e devolve o painel do local com rolagem e filtro |

## Verificações do encerramento (2026-11-29, local)

- tsc PASS; testes `web/lib` 1.446/1.446.
- Dois testes estruturais de relatórios que já falhavam antes da revisão (regex quebrados por mudanças aprovadas: histórico E3-7a na cápsula da Pokédex; bloco `@layer components` da V1-15 depois do rodapé de impressão) ajustados sem mudar o que verificam.
- Testes de alvo de toque e da lupa atualizados para as decisões UX-03A e UX-08 (44 px no celular continua verificado).

## Pendente

- Nada bloqueante. Lint e build PASS; commit `53b9418` publicado e aceito em produção (2026-11-29).
- Não bloqueante, já registrado: P3 desta auditoria (pílula de preço de 17 px, etiquetas de 10,5 px, instrução cortada no rodapé de "Adicionar cartas do acervo" a 375 px); chips de barra com 32 px no celular; foco não volta à carta ao fechar a ampliação; toque real em aparelho e papéis EDITOR/VIEWER não testados nesta revisão; texto "tamanho real" cortado no ícone do passo 1 dos Placeholders.

## Revision History

| Versão | Descrição |
|---|---|
| 1.0 | **Auditoria (2026-11-28).** Varredura em produção; 1 P1 de cabeçalho, 1 P1 de campos (zoom no iOS), 5 P2 corrigidos no código; P3 registrados; reteste pendente. |
| 1.1 | **Reteste (2026-11-28).** Itens 1–7 confirmados no navegador; item 7a (rodapé dos diálogos de adicionar) encontrado e corrigido; teclado conferido. |
| 1.2 | **Encerramento (2026-11-29).** Revisão de UX aprovada (UX-01 a UX-09); tabela dos ajustes UX-04 a UX-09; verificações do encerramento; pendências não bloqueantes consolidadas. |
| 1.3 | **Publicação (2026-11-29).** Lint e build PASS; commit `53b9418` em produção com aceite do proprietário; pendências não bloqueantes mantidas. |
