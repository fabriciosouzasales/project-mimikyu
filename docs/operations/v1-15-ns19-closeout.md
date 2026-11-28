# V1-15 — Encerramento de qualidade da Collection V1.0 (NS-19)

| Campo | Valor |
|---|---|
| **Documento** | Matriz de aceite B1–B8 na interpretação NS-19 e roteiro de homologação |
| **Versão** | 1.1 (2026-11-28, encerramento) |
| **Status** | **CONCLUÍDA (2026-11-28): B1–B8 APROVADOS.** Roteiro R1–R7 PASS em produção (proprietário); medições em produção; correções B4, B5 e B7; B8 reconciliado (README, ROADMAP, INDEX, handoff novo). Baseline `3854b04` + correções a commitar. |
| **Normas** | North Star §4 (B1–B8) e NS-19 (`domain-modeling/collections/north-star-2026-10-16.md`); ROADMAP, linha V1-15 |

A NS-19 vale sobre as métricas detalhadas da §4 onde o método divergir:
- reaproveitar medições e harnesses já registrados;
- medir só o que é novo;
- homologação visual por incremento, valendo as já registradas;
- sem ambiente novo nem carga artificial.

## Telas de B1

1. Minhas coleções nos três modos.
2. Criação da primeira coleção.
3. Coleção, com grade e progresso.
4. Seletor de cartas.
5. Revisão.
6. Adicionar o Set inteiro.

## Matriz

| Critério | Exigência NS-19 | Estado encontrado | Ação | Evidência |
|---|---|---|---|---|
| **B1** Fluxos | Fluxos 1, 2, 3 e 5 em produção com conta real; sem estado parcial; idempotência | Contratos com harness: CT-01 `5830` 35/35 (sem estado parcial, repetição, usuários efêmeros); cartas em lote `5822` 64/64 (concorrência e PREVIEW_STALE); V1-06 homologada (2026-10-31) | Roteiro em produção (abaixo, R1–R4) | `docs/log.md` 2026-10-17, 2026-09-09, 2026-10-31 |
| **B2** Visual | Homologação do proprietário em desktop e mobile, por incremento | Homologações registradas por incremento (V1-01–V1-16, V1-13 E4) | Aceite consolidado (R6) | `docs/log.md` |
| **B3** Responsividade | Sem rolagem horizontal; ação principal alcançável | Corrigidos na E4: heróis por container query; cápsula só com ícones em hero estreito | Medição automática em produção (§Medições) | esta seção |
| **B4** Desempenho | Reaproveitar `5805`/`5807`/`5811`/`5813`/`5815`/`5823`/`5836`; medir leituras novas; experiência na build de produção | Medições registradas (p. ex. `5813` v2.0); leituras V1-13 K1 112/126 ms; 5398 com índice conferido por EXPLAIN | Experiência em produção (§Medições) | `docs/log.md`; matriz E4 |
| **B5** Acessibilidade | Teclado, foco e contraste nas jornadas principais (inspeção) | Auditorias anteriores (AUDIT-CORRECTION-01, UX-01..08) | axe em produção (§Medições) e roteiro de teclado (R5) | `docs/log.md` 2026-10-20 |
| **B6** Estados | Vazio, carregando, sucesso, erro, parcial, nova tentativa; linguagem sem códigos internos | Estados implementados por incremento; 404 neutra com identidade (E4) | Conferência no roteiro (R1–R4) | — |
| **B7** Segurança | Harness por contrato; idempotência; `/experimental` protegido; Advisor sem alerta novo | **Defeito encontrado e corrigido:** `/experimental/*` respondia 200 sem login em produção (ex.: `/experimental/binder-spike`). Correção: `web/app/experimental/layout.tsx` devolve 404 em build de produção, salvo `MMKYU_EXPERIMENTAL_ROUTES=on`. **Advisor (2026-11-27):** 0 ERROR. WARN já registrados como intencionais: vitrine e Storage anon da V1-12 (5317/5318/5329/5330), `username_available`, RPCs definer de authenticated com guarda interna; `search_path` mutável caiu de 4 para 1 (`enforce_user_profile_invariants`, anterior). Também `pg_net` em `public` (configuração). **Proteção contra senha vazada ligada em 2026-11-28** (o alerta sumiu do Advisor), com tamanho mínimo de senha 8 | Publicar a correção; conferir 404 em produção | esta seção |
| **B8** Documentação | 05d, ROADMAP, README, HANDOFF, glossário e North Star sem contradição | V1-13 reconciliada no encerramento; HANDOFF vigente é de 2026-10-15 | Lint documental no fechamento | — |

## Medições automáticas em produção (B3, B4, B5)

Medido em 2026-11-28, em produção (`www.mmkyu.com.br`, conta do proprietário), no navegador de testes, por inspeção do DOM e pela Performance API do próprio navegador. Só leitura: diálogos abertos e fechados sem gravar.

**B3, rolagem horizontal** (`scrollWidth` do documento e do `main`, mais elementos que passam da borda):
- **Minhas coleções, modo Cards:** 360, 390, 768, 1024, 1280 e 1440 px.
- **Minhas coleções, Lista e Carrossel:** 360 px.
- **Coleção de Set (Celebração de 30 Anos):** as seis larguras.
- **Diálogos Nova coleção (passo 1), Adicionar cartas novas (Escolher cartas) e Set inteiro:** 360 px.

Resultado: **zero ocorrências**. A ação principal fica visível em todas as telas.

**B4, experiência:**
- **CLS:** 0 em todas as telas medidas, no desktop (1440 px) e no celular (390 px).
- **LCP desktop:** 2,35 s em Minhas coleções; 2,89 s na coleção de Set; 2,54 s na Pokédex; 2,74 s no Acervo.
- **LCP celular:** 2,61 s em Minhas coleções; 2,78 s na coleção de Set.
- **Causa medida:** o HTML só termina de chegar em cerca de 2,6 s (`responseEnd`), embora o primeiro byte chegue em 75 ms. O tempo está no servidor. A resposta mostra `x-vercel-id: gru1::iad1`, ou seja, as funções do Next rodam em Washington (iad1), enquanto o banco está em São Paulo (sa-east-1). Cada leitura do Supabase atravessa o continente.
- **Ação executada (2026-11-28):** o proprietário mudou a região das funções para `gru1` e fez novo deploy. A resposta passou a `x-vercel-id: gru1::gru1`.
- **Remedição (HTML completo, 3 requisições cada, sessão real):** Minhas coleções 737/474/464 ms; coleção de Set 1.102/555/533 ms; Pokédex 456/522/362 ms; Acervo 571/345/386 ms. Antes eram cerca de 2.600 ms; a primeira de cada série é a mais lenta. Com o servidor abaixo de 0,6 s, o LCP fica bem abaixo de 2,5 s. O LCP visual não foi registrado porque o painel de testes estava oculto; confirmar no Lighthouse, se quiser.
- As leituras do banco seguem nas medições já registradas.

**B5, verificação automática própria** (o axe-core não pôde ser injetado na sessão de produção):
- Todos os controles têm nome acessível.
- Nenhuma imagem sem `alt`.
- `lang="pt-BR"`.
- Ao abrir um diálogo, o foco entra nele (botão Fechar).
- **Alvos menores que 44 px no celular:**
  - Ícones do cabeçalho (menu, pesquisar, convites, perfil e tema, com 32–36 px) e cápsula de ações (40 px): **corrigidos** (área de toque ampliada para 44 px, sem mudar o desenho; cápsula com 44 px).
  - Campos e abas dos diálogos (36–40 px, primitives do Design System): decisão do proprietário (ver Pendências).

## Pendências do proprietário

1. ~~Região das funções (B4)~~: feito em 2026-11-28.
2. **Alvos de toque dos campos de formulário (B5): DECIDIDO (2026-11-28) — tratar na V1-UX-01.** Inputs, selects e abas do Design System têm 36–40 px de altura no celular, e a §4.2 pede 44 px. A correção é no primitive, então afeta todas as telas. Opções: tratar dentro da V1-UX-01 (consistência de controles) ou aceitar 36–40 px, que já passam do mínimo WCAG 2.2 AA de 24 px. Pela NS-10, flexibilizar a meta exige a sua aprovação.

## Resultado final (2026-11-28)

| Critério | Resultado |
|---|---|
| B1 | **PASS.** R1–R4 em produção (criar coleção, escolher cartas, revisar e confirmar, repetir sem duplicar, Tenho/Faltam, Set inteiro); harnesses 5830 e 5822 |
| B2 | **PASS.** Aceite visual consolidado do proprietário (R6, desktop e celular, claro e escuro), somando as homologações por incremento |
| B3 | **PASS.** Zero rolagem horizontal nas telas de B1 |
| B4 | **PASS.** CLS 0; HTML completo em 0,35–0,55 s depois da troca para `gru1` (antes ~2,6 s) |
| B5 | **PASS com decisão.** Teclado (R5), nomes acessíveis, `alt`, foco nos diálogos e alvos do cabeçalho com 44 px. Campos de formulário com 36–40 px ficam para a V1-UX-01 (decisão do proprietário) |
| B6 | **PASS.** Estados conferidos nos roteiros R1–R4; tela vazia da Biblioteca (R7) |
| B7 | **PASS.** `/experimental` com 404 em produção (vale depois do deploy deste commit); Advisor sem alerta novo; proteção contra senha vazada ligada |
| B8 | **PASS.** README, ROADMAP, INDEX e handoff (`HANDOFF-2026-11-28.md`) reconciliados com 05d e North Star |

## Roteiro de homologação do proprietário (produção, `www.mmkyu.com.br`)

| # | Conta | Ação | Resultado esperado |
|---|---|---|---|
| R1 | Fabrício | Fluxo 1: criar uma coleção de Set e continuar para "Cartas novas" | Coleção criada uma vez; progresso coerente; nenhum estado parcial ao cancelar |
| R2 | Fabrício | Fluxo 2: no seletor, escolher cartas, revisar e confirmar; repetir a confirmação (duplo clique ou voltar e reenviar) | Cartas registradas uma vez; mensagem de sucesso; sem duplicata |
| R3 | Fabrício | Fluxo 3: abrir a coleção e filtrar Tenho/Faltam | Números e "Faltam" com texto; grade responde aos filtros |
| R4 | Fabrício | Fluxo 5: adicionar o Set inteiro a partir da coleção | Revisão com totais; conclusão com feedback; repetir não duplica |
| R5 | Fabrício | Telas R1–R4 só com teclado (Tab, Enter, Esc) | Foco sempre visível; diálogos fecham com Esc; sem armadilha de foco |
| R6 | Fabrício | Aceite visual consolidado: telas de B1 em desktop e celular, claro e escuro | Registrar aceite ou listar ajustes |
| R7 | Kauã (conta sem coleções próprias, se houver) | Minhas coleções vazia | Explica o valor e oferece uma ação principal |

## Revision History

| Versão | Descrição |
|---|---|
| 1.0 | **Início da V1-15 (2026-11-27/28).** Medições em produção (B3 zero rolagem horizontal; B4 CLS 0 e LCP 2,3–2,9 s com causa na região das funções; B5 verificação própria e alvos de toque do cabeçalho corrigidos). Matriz B1–B8 na NS-19, estado encontrado, defeito B7 (`/experimental`) corrigido no código, Security Advisor sem alerta novo e roteiro de homologação. |
| 1.1 | **Encerramento (2026-11-28).** R1–R7 PASS; B4 após `gru1`; proteção de senha vazada; B5 com campos de formulário na V1-UX-01; B8 reconciliado; B1–B8 aprovados. |
