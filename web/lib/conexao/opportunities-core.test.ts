// CI-04a-UI-01 — regras puras da página Oportunidades.
// Executar: node --experimental-strip-types --test lib/conexao/opportunities-core.test.ts (a partir de web/)
//
// UI-D02: as respostas abaixo são FIXTURES de teste (formato da 5422), existem só aqui e nunca chegam à aplicação.
// Os apelidos e lugares são marcadores de teste, não pessoas nem participantes reais.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  LISTING_CLOSED_COPY,
  LISTING_NO_SOURCE_COPY,
  MORE_LATER_COPY,
  NO_RESULTS_COPY,
  OPPORTUNITY_STATUSES,
  type OpportunityUiState,
  areaLabel,
  canSeeOpportunities,
  conditionsArgument,
  opportunityConditionOptions,
  parseHiddenListResponse,
  parseHideResponse,
  parseOpportunity,
  parseQueryResponse,
  parseUnhideResponse,
  proximityLabel,
  stateCopy,
  NO_RECENT_TRADES_COPY,
  TRADE_CARDS_PAGE_SIZE,
  parseTradeCardsResponse,
  stateFromError,
  tradeCardsFromError,
  tradeListing,
  waitLabel,
} from "./opportunities-core.ts";

const REF = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
const fixture = (n: number, extra: Record<string, unknown> = {}) => ({
  ref: REF(n),
  nickname: `Teste ${n}`,
  language: "pt-BR",
  best_condition: "NM",
  proximity_band: "UP_TO_25",
  area: { level: "MUNICIPALITY", municipality: "Municipio Teste", uf: "SP" },
  ...extra,
});

// ---- acesso (UI-D01) ----

test("acesso: só participante ACTIVE, elegível e adulto (capacidade Rede)", () => {
  const adult = { capabilities: { network: true } };
  const minor = { capabilities: { network: false } };
  assert.equal(canSeeOpportunities({ status: "ACTIVE", eligible: true }, adult), true);
  for (const status of ["NOT_PARTICIPANT", "PREPARING", "PAUSED", "LEFT", "REQUIRES_ATTENTION"]) {
    assert.equal(canSeeOpportunities({ status, eligible: true }, adult), false, status);
  }
  assert.equal(canSeeOpportunities({ status: "ACTIVE", eligible: false }, adult), false, "não elegível");
  assert.equal(canSeeOpportunities({ status: "ACTIVE", eligible: true }, minor), false, "menor de idade");
  assert.equal(canSeeOpportunities(null, adult), false, "Rede indisponível");
  assert.equal(canSeeOpportunities({ status: "ACTIVE", eligible: true }, null), false, "cadastro indisponível");
});

// ---- filtro (D-21, D-32) ----

test("filtro: seis condições canônicas na ordem, rótulos C-229 (Mint incluído)", () => {
  const opts = opportunityConditionOptions();
  assert.deepEqual(opts.map((o) => o.code), ["M", "NM", "LP", "MP", "HP", "DMG"]);
  assert.deepEqual(opts.map((o) => o.label), [
    "M · Mint",
    "NM · Near Mint",
    "SP · Slightly Played",
    "MP · Moderately Played",
    "HP · Heavily Played",
    "DM · Damaged",
  ]);
});

test("filtro: nenhuma ou todas = null (todas); subconjunto em ordem canônica; lixo descartado", () => {
  assert.equal(conditionsArgument([]), null);
  assert.equal(conditionsArgument(["M", "NM", "LP", "MP", "HP", "DMG"]), null);
  assert.deepEqual(conditionsArgument(["HP", "M", "M"]), ["M", "HP"]);
  assert.deepEqual(conditionsArgument(["nm", "SP", "NM", 3, null]), ["NM"]);
  assert.equal(conditionsArgument(["nm", "SP"]), null);
});

// ---- D-28: só os campos permitidos ----

test("D-28: oportunidade com exatamente os seis campos é aceita", () => {
  const o = parseOpportunity(fixture(1));
  assert.ok(o);
  assert.deepEqual(Object.keys(o).sort(), ["area", "bestCondition", "language", "nickname", "proximityBand", "ref"]);
});

test("D-28: qualquer campo a mais (contato, distância, quantidade, ids) recusa a oportunidade", () => {
  for (const extra of [
    { owner_id: REF(9) },
    { distance_km: 3.2 },
    { quantity: 2 },
    { email: "x@y" },
    { postal_code: "01001000" },
    { neighborhood: "Centro" },
    { collection: [] },
  ]) {
    assert.equal(parseOpportunity(fixture(1, extra)), null, JSON.stringify(extra));
  }
  const missing = fixture(1) as Record<string, unknown>;
  delete missing.language;
  assert.equal(parseOpportunity(missing), null, "campo faltando");
});

test("D-28: valores fora do contrato são recusados", () => {
  assert.equal(parseOpportunity(fixture(1, { best_condition: "SP" })), null, "rótulo no lugar do código");
  assert.equal(parseOpportunity(fixture(1, { proximity_band: "UP_TO_10" })), null);
  assert.equal(parseOpportunity(fixture(1, { ref: "abc" })), null);
  assert.equal(parseOpportunity(fixture(1, { area: { level: "MUNICIPALITY", municipality: "X", uf: "SP", lat: -23 } })), null);
  assert.equal(parseOpportunity(fixture(1, { area: { level: "NEIGHBORHOOD", name: "X" } })), null);
  assert.ok(parseOpportunity(fixture(1, { proximity_band: null, area: { level: "UF", uf: "RJ" } })));
});

test("consulta: resultados, limite de 5, refs únicas; mais de 5 ou ref repetida = UNEXPECTED", () => {
  const ok = parseQueryResponse({ status: "OK", opportunities: [1, 2, 3, 4, 5].map((n) => fixture(n)), more_later: false });
  assert.equal(ok.kind, "results");
  if (ok.kind === "results") assert.equal(ok.opportunities.length, 5);
  const six = parseQueryResponse({ status: "OK", opportunities: [1, 2, 3, 4, 5, 6].map((n) => fixture(n)), more_later: false });
  assert.deepEqual(six, { kind: "state", state: "UNEXPECTED", retryAfterSeconds: null });
  const dup = parseQueryResponse({ status: "OK", opportunities: [fixture(1), fixture(1)], more_later: false });
  assert.equal(dup.kind, "state");
  const leak = parseQueryResponse({ status: "OK", opportunities: [fixture(1, { owner_id: REF(7) })], more_later: false });
  assert.equal(leak.kind, "state", "um item com campo extra recusa a resposta inteira");
  const extraTop = parseQueryResponse({ status: "OK", opportunities: [], more_later: false, total_candidates: 12 });
  assert.equal(extraTop.kind, "state", "contagem fora do contrato recusa a resposta");
});

test("consulta: vazio e sem saldo (more_later) são OK, sem números", () => {
  const empty = parseQueryResponse({ status: "OK", opportunities: [], more_later: true });
  assert.deepEqual(empty, { kind: "results", opportunities: [], moreLater: true });
  assert.ok(!/\d/.test(MORE_LATER_COPY));
  assert.ok(!/\d/.test(NO_RESULTS_COPY.title + NO_RESULTS_COPY.text));
});

test("Rede fechada: DISCOVERY_CLOSED vira estado próprio, nunca resultado", () => {
  const r = parseQueryResponse({ status: "DISCOVERY_CLOSED" });
  assert.deepEqual(r, { kind: "state", state: "DISCOVERY_CLOSED", retryAfterSeconds: null });
  const c = stateCopy("DISCOVERY_CLOSED");
  assert.equal(c.tone, "closed");
  assert.match(c.text, /Lista de desejos não é mostrada a ninguém/);
  assert.match(c.text, /não libera/);
  assert.ok(!/\d/.test(c.title + c.text), "sem prometer datas");
  assert.deepEqual(parseHideResponse({ status: "DISCOVERY_CLOSED" }).kind, "state");
  assert.deepEqual(parseUnhideResponse({ status: "DISCOVERY_CLOSED" }).kind, "state");
  assert.deepEqual(parseHiddenListResponse({ status: "DISCOVERY_CLOSED" }).kind, "state");
});

test("limites: RATE_LIMITED e DAILY_LIMIT exigem espera; sem espera = UNEXPECTED", () => {
  assert.deepEqual(parseQueryResponse({ status: "RATE_LIMITED", retry_after_seconds: 42 }), {
    kind: "state",
    state: "RATE_LIMITED",
    retryAfterSeconds: 42,
  });
  assert.equal(parseQueryResponse({ status: "DAILY_LIMIT" }).kind === "state" && (parseQueryResponse({ status: "DAILY_LIMIT" }) as { state: string }).state, "UNEXPECTED");
  assert.match(stateCopy("DAILY_LIMIT", 7200).text, /2 horas/);
  assert.equal(waitLabel(30), "em cerca de 1 minuto");
  assert.equal(waitLabel(600), "em cerca de 10 minutos");
});

test("status desconhecido ou forma inválida = UNEXPECTED (nada é exibido)", () => {
  for (const raw of [null, "OK", [], { status: "OPEN" }, { status: "NOT_ELIGIBLE", detail: "x" }, { opportunities: [] }]) {
    const r = parseQueryResponse(raw);
    assert.deepEqual(r, { kind: "state", state: "UNEXPECTED", retryAfterSeconds: null }, JSON.stringify(raw));
  }
});

test("todos os estados têm texto compreensível, sem código técnico", () => {
  const states: OpportunityUiState[] = [
    ...OPPORTUNITY_STATUSES.filter((s): s is Exclude<typeof s, "OK"> => s !== "OK"),
    "UNEXPECTED",
    "FAILED",
  ];
  for (const s of states) {
    const c = stateCopy(s, 120);
    assert.ok(c.title.length > 10 && c.text.length > 20, s);
    assert.ok(!/[A-Z]{2,}_[A-Z]+/.test(c.title + c.text), `sem código técnico: ${s}`);
  }
  assert.equal(stateFromError(), "FAILED");
});

// ---- ocultar e reposição (C2) ----

test("ocultar: OK com reposição na mesma operação; reposição respeita D-28 e o limite", () => {
  const r = parseHideResponse({ status: "OK", hidden: true, replacements: [fixture(6)], more_later: false });
  assert.equal(r.kind, "hidden");
  if (r.kind === "hidden") assert.equal(r.replacements[0]?.ref, REF(6));
  const noSaldo = parseHideResponse({ status: "OK", hidden: true, replacements: [], more_later: true });
  assert.deepEqual(noSaldo, { kind: "hidden", replacements: [], moreLater: true });
  assert.equal(parseHideResponse({ status: "OK", hidden: true, replacements: [fixture(6, { owner_id: REF(1) })], more_later: false }).kind, "state");
  assert.equal(parseHideResponse({ status: "OK", replacements: [], more_later: false }).kind, "state", "sem 'hidden' = fora do contrato");
});

test("reexibir e lista de Ocultados: só ref, apelido e data", () => {
  assert.deepEqual(parseUnhideResponse({ status: "OK" }), { kind: "unhidden" });
  assert.equal(parseUnhideResponse({ status: "OK", owner_id: REF(1) }).kind, "state");
  const list = parseHiddenListResponse({ status: "OK", hidden: [{ ref: REF(3), nickname: "Teste 3", hidden_at: "2026-12-10T12:00:00Z" }] });
  assert.equal(list.kind, "hidden-list");
  assert.equal(parseHiddenListResponse({ status: "OK", hidden: [{ ref: REF(3), nickname: "Teste 3", hidden_at: "2026-12-10T12:00:00Z", available: true }] }).kind, "state");
});

// ---- rótulos ----

test("rótulos de área e faixa (sem distância exata)", () => {
  assert.equal(areaLabel({ level: "MUNICIPALITY", municipality: "Campinas", uf: "SP" }), "Campinas · SP");
  assert.equal(areaLabel({ level: "IMMEDIATE_REGION", region: "Campinas", uf: "SP" }), "Região de Campinas · SP");
  assert.equal(areaLabel({ level: "COUNTRY", country: "BR" }), "Brasil");
  assert.equal(areaLabel({ level: "WITHIN_REACH" }), "Dentro do seu alcance");
  assert.equal(proximityLabel("SAME_CITY"), "Na mesma cidade");
  assert.equal(proximityLabel(null), null);
});

// ---- C1 e UI-D02 no código-fonte ----

const src = (path: string) => readFileSync(new URL(path, import.meta.url), "utf8");

test("C1: abrir a página não chama a 5422 — as funções só aparecem nas ações explícitas", () => {
  const page = src("../../app/conexao-inteligente/oportunidades/page.tsx");
  const view = src("../../components/conexao/opportunities-view.tsx");
  const actions = src("../../app/conexao-inteligente/oportunidades/actions.ts");
  const rpc = /get_my_wishlist_opportunities|hide_my_wishlist_opportunity|unhide_my_wishlist_opportunity|list_my_hidden_wishlist_opportunities/;
  assert.ok(!rpc.test(page), "a página (servidor) não chama a 5422");
  assert.ok(!rpc.test(view), "a visão não chama a 5422 diretamente");
  assert.ok(rpc.test(actions), "só as ações chamam a 5422");
  // A visão só aciona consulta em manipulador de clique; nenhum efeito de montagem consulta.
  assert.ok(!/useEffect\([^)]*queryOpportunities/s.test(view), "nenhum efeito dispara consulta");
  assert.ok(!/from\(["'](network_opportunity|trade_availability|physical_card|network_participation)/.test(actions + page + view), "nenhuma leitura direta de tabela");
});

test("UI-D02: nenhum dado fictício no código da aplicação", () => {
  const files = [
    "../../app/conexao-inteligente/oportunidades/page.tsx",
    "../../app/conexao-inteligente/oportunidades/actions.ts",
    "../../components/conexao/opportunities-view.tsx",
    "./opportunities-core.ts",
  ];
  for (const f of files) {
    const s = src(f);
    assert.ok(!/00000000-0000-4000-8000|Municipio Teste|Teste \d/.test(s), `sem fixture em ${f}`);
    assert.ok(!/(mock|fake|demo|placeholder)Opportunit/i.test(s), `sem oportunidade simulada em ${f}`);
  }
});

test("UI-D01: menu 'Conexão Inteligente' só para participantes efetivos; AppShell usa a leitura canônica", () => {
  const nav = src("../../components/app-shell/nav-config.ts");
  const shell = src("../../components/app-shell/app-shell.tsx");
  const page = src("../../app/conexao-inteligente/oportunidades/page.tsx");
  assert.match(nav, /id: "conexao",[\s\S]*?networkOnly: true,[\s\S]*?href: "\/conexao-inteligente\/oportunidades", label: "Troca de Cartas"/);
  // CI-03c-2a-AUDIT-CORRECTION-01: a regra foi movida, sem mudança, para nav-visibility.ts (testada isoladamente).
  const vis = src("../../components/app-shell/nav-visibility.ts");
  assert.match(vis, /if \(section\.networkOnly && !networkParticipant\) return \[\];/, "seção filtrada pela participação");
  assert.match(nav, /export function getVisibleNavSections\(isAdmin: boolean, networkParticipant = false, isModerator = false\)/, "padrão: oculto");
  assert.match(shell, /getCachedOpportunitiesAccess\(\)/);
  assert.match(page, /if \(!\(await getCachedOpportunitiesAccess\(\)\)\)/, "acesso direto revalida a participação");
  const access = src("./opportunities-access.ts");
  assert.match(access, /loadMyNetworkStatus/);
  assert.match(access, /getCachedPlatformStatus/);
  assert.ok(!/is_admin|getCachedIsAdmin/.test(access), "administrador não ganha acesso por ser administrador");
});

// ---- R2 (Troca de Cartas) ----

test("R2-D02: sem fonte autorizada, a listagem é o estado verdadeiro (fechada ou indisponível), nunca a Lista de desejos", () => {
  assert.deepEqual(tradeListing(null), { kind: "CLOSED" });
  assert.deepEqual(tradeListing({ discoveryOpen: false }), { kind: "CLOSED" });
  assert.deepEqual(tradeListing({ discoveryOpen: true }), { kind: "READ" }, "R3: com a busca aberta, lê a 5423");
  for (const c of [LISTING_CLOSED_COPY, LISTING_NO_SOURCE_COPY]) {
    assert.ok(!/\d/.test(c.title + c.text), "sem números nem datas");
    assert.ok(!/não (há|existem?) (troca|possibilidade)/i.test(c.title + c.text), "não afirma que não existem trocas");
  }
  assert.match(LISTING_CLOSED_COPY.text, /ninguém vê as suas cartas nem a sua Lista de desejos/);
});

test("R2-D02: a página não lê a Lista de desejos nem chama a 5422; usa só o indicador de descoberta já lido", () => {
  const page = src("../../app/conexao-inteligente/oportunidades/page.tsx");
  assert.ok(!/getMyWishlistPage|get_my_wishlist|wishlist-queries/.test(page), "Lista de desejos não é listada");
  assert.match(page, /tradeListing\(await getCachedNetworkStatus\(\)\)/);
  // R3: a grade só nasce do resultado de list_my_trade_cards (5423), nunca da Lista de desejos.
  assert.match(page, /const result = await getMyTradeCards\(supabase, page\);/);
  assert.match(page, /listing = \{ kind: "CARDS", cards, page, hasMore: result\.hasMore \};/);
  assert.match(page, /if \(gate\.kind === "CLOSED"\) \{\n    listing = gate;/, "busca fechada: nada é chamado");
});

test("R2-D01/D03: nome Troca de Cartas; cartão sem chips de idioma e variante; painel com variante e idioma", () => {
  const view = src("../../components/conexao/opportunities-view.tsx");
  const page = src("../../app/conexao-inteligente/oportunidades/page.tsx");
  assert.match(view, /<h1 className=\{acervoStyles\.title\}>Troca de Cartas<\/h1>/);
  assert.match(page, /title="Troca de Cartas"/);
  assert.match(view, /Consultar troca/);
  const start = view.indexOf("<ul className={styles.grid}");
  const grid = view.slice(start, view.indexOf("</ul>", start));
  assert.ok(start > 0 && grid.length > 0);
  assert.ok(!/acervoStyles\.tag|wishStyles\.tagRow/.test(grid), "sem chips no cartão");
  const panel = view.slice(view.indexOf("function OpportunityPanel"));
  assert.match(panel, /<dt>Variante<\/dt>/);
  assert.match(panel, /<dt>Idioma<\/dt>/);
  assert.match(panel, /<dt>Card Set<\/dt>/);
});

// ---- R3: list_my_trade_cards (5423) ----

const tradeRow = (n: number, extra: Record<string, unknown> = {}) => ({
  entry_id: REF(100 + n),
  card_variant_id: REF(200 + n),
  card_name: `Carta Teste ${n}`,
  collector_number: "001",
  collector_total: 100,
  card_set_code: "tst",
  card_set_name: "Set Teste",
  variant_label: null,
  variant_available: true,
  language_code: null,
  image_path_pt: null,
  image_path_en: null,
  ...extra,
});

test("R3: leitura das cartas aceita só dados da própria entrada e do catálogo", () => {
  const ok = parseTradeCardsResponse({ status: "OK", entries: [tradeRow(1), tradeRow(2)], has_more: false });
  assert.equal(ok.kind, "cards");
  if (ok.kind === "cards") {
    assert.equal(ok.cards.length, 2);
    assert.deepEqual(Object.keys(ok.cards[0] ?? {}).sort(), [
      "cardName", "cardSetCode", "cardSetName", "cardVariantId", "collectorNumber", "collectorTotal", "entryId", "imagePathEn",
      "imagePathPt", "languageCode", "variantAvailable", "variantLabel",
    ]);
  }
  assert.deepEqual(parseTradeCardsResponse({ status: "OK", entries: [], has_more: false }), { kind: "cards", cards: [], hasMore: false });
});

test("R3: qualquer dado de terceiros, contagem ou forma inesperada recusa a resposta inteira", () => {
  for (const extra of [{ nickname: "x" }, { owner_id: REF(9) }, { ref: REF(8) }, { area: {} }, { matches: 3 }, { proximity_band: "SAME_CITY" }]) {
    assert.equal(parseTradeCardsResponse({ status: "OK", entries: [tradeRow(1, extra)], has_more: false }).kind, "state", JSON.stringify(extra));
  }
  assert.equal(parseTradeCardsResponse({ status: "OK", entries: [], has_more: false, total: 4 }).kind, "state", "contagem no envelope");
  assert.equal(parseTradeCardsResponse({ status: "OK", entries: [tradeRow(1), tradeRow(1)], has_more: false }).kind, "state", "entrada repetida");
  const many = Array.from({ length: TRADE_CARDS_PAGE_SIZE + 1 }, (_, i) => tradeRow(i));
  assert.equal(parseTradeCardsResponse({ status: "OK", entries: many, has_more: true }).kind, "state", "acima da página");
  assert.equal(parseTradeCardsResponse({ status: "OK", entries: [tradeRow(1, { variant_available: "true" })], has_more: false }).kind, "state");
});

test("R3: busca fechada e portas do interessado viram estados; função ausente = listagem indisponível (nunca 'vazio')", () => {
  assert.deepEqual(parseTradeCardsResponse({ status: "DISCOVERY_CLOSED" }), { kind: "state", state: "DISCOVERY_CLOSED", retryAfterSeconds: null });
  assert.deepEqual(parseTradeCardsResponse({ status: "NO_AUTHORIZATION" }), { kind: "state", state: "NO_AUTHORIZATION", retryAfterSeconds: null });
  assert.equal(parseTradeCardsResponse({ status: "RATE_LIMITED", retry_after_seconds: 5 }).kind === "state" && (parseTradeCardsResponse({ status: "RATE_LIMITED", retry_after_seconds: 5 }) as { state: string }).state, "UNEXPECTED", "a leitura não tem limite D-27");
  assert.deepEqual(tradeCardsFromError({ code: "PGRST202" }), { kind: "no-source" });
  assert.deepEqual(tradeCardsFromError({ code: "42883" }), { kind: "no-source" });
  assert.deepEqual(tradeCardsFromError({ code: "28000" }), { kind: "state", state: "FAILED", retryAfterSeconds: null });
});

test("R3 §5: o vazio fala das buscas recentes, não da Rede inteira", () => {
  const t = NO_RECENT_TRADES_COPY.title + NO_RECENT_TRADES_COPY.text;
  assert.match(t, /buscas recentes|últimas 24 horas/);
  assert.ok(!/não (há|existem?) (troca|possibilidade)/i.test(t));
  const view = src("../../components/conexao/opportunities-view.tsx");
  assert.match(view, /Encontradas nas suas buscas das últimas 24 horas/);
});

test("R3: só a leitura de Troca de Cartas chama list_my_trade_cards; Lista de desejos ganha Buscar troca só para participantes", () => {
  const q = src("./trade-cards-queries.ts");
  assert.match(q, /rpc\("list_my_trade_cards"/);
  assert.ok(!/get_my_wishlist_opportunities|hide_my_wishlist/.test(q));
  const wlPage = src("../../app/colecoes/lista-de-desejos/page.tsx");
  const wlView = src("../../components/wishlist/wishlist-view.tsx");
  assert.match(wlPage, /getCachedOpportunitiesAccess\(\)/);
  assert.match(wlPage, /tradeSearch=\{tradeSearch\}/);
  assert.match(wlView, /\{tradeSearch && !selecting \? \(/, "botão só para participantes e fora do modo seleção");
  assert.match(wlView, /origin="wishlist"/);
  assert.ok(!/queryOpportunities|get_my_wishlist_opportunities/.test(wlView), "a Lista de desejos não consulta por conta própria");
});

test("R3-CORRECTION-01: busca e ocultar registram por entrada (5423), com retorno às funções da 5422 só se a 5423 faltar", () => {
  const actions = src("../../app/conexao-inteligente/oportunidades/actions.ts");
  assert.match(actions, /rpc\("search_my_wishlist_trade", args\)/);
  assert.match(actions, /rpc\("hide_my_wishlist_trade", args\)/);
  assert.match(actions, /const MISSING_FUNCTION = new Set\(\["PGRST202", "42883"\]\);/);
  assert.match(actions, /if \(error && MISSING_FUNCTION\.has\(error\.code \?\? ""\)\) \(\{ data, error \} = await supabase\.rpc\("get_my_wishlist_opportunities", args\)\);/);
  // Sem nenhum outro caminho de retorno (ex.: retry em erro genérico).
  assert.equal((actions.match(/MISSING_FUNCTION\.has/g) ?? []).length, 2);
});

