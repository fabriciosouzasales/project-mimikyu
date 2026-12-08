import assert from "node:assert/strict";
import { test } from "node:test";
import {
  AVAILABLE_PATH,
  NO_TRADE_GROUP_FILTERS,
  PROTECTED_PATH,
  makeAvailableOffer,
  parseTradeStates,
  stateKpis,
  TRADE_GROUPS_MAX_PAGE,
  availableKpis,
  conditionSummary,
  copyLabel,
  effectiveSelection,
  emptyCopySelection,
  groupSelectionState,
  hasActiveTradeGroupFilters,
  pageCopyIds,
  parseTradeFacets,
  parseTradeGroupFilters,
  parseTradeGroups,
  parseTradePage,
  setSelectedCopies,
  toggleGroupSelection,
  tradeGroupArgs,
  tradeGroupsHref,
  tradeResultSummary,
  withdrawQuestion,
} from "./groups.ts";
import { type BatchState, chunk, summarizeRun } from "./trade.ts";

const uuid = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;

function row(variant: number, lang: string, copies: Array<[number, string]>, extra: Record<string, unknown> = {}) {
  return {
    card_variant_id: uuid(1000 + variant),
    language_code: lang,
    card_id: uuid(2000 + variant),
    card_name: `Carta ${variant}`,
    collector_number: "SWSH095",
    collector_total: 307,
    card_set_id: uuid(3000),
    card_set_code: "swshp",
    card_set_name: "Promos SWSH",
    rarity_code: "PROMO",
    rarity_name: "Promo",
    variant_label: null,
    is_default_variant: true,
    image_path_pt: null,
    image_path_en: "en/x.webp",
    copy_count: copies.length,
    state_copy_count: copies.length,
    copies: copies.map(([id, condition]) => ({ physical_card_id: uuid(id), condition_code: condition, classified_at: "2026-12-08T10:00:00+00:00" })),
    total_groups: "3",
    total_copies: 7,
    total_cards: 2,
    total_sets: 1,
    ...extra,
  };
}

// ---------------------------------------------------------------- URL e argumentos da 5421

test("filtros na URL: válidos são lidos, inválidos ignorados (nunca erro); condições na ordem canônica e sem repetição", () => {
  const f = parseTradeGroupFilters({ q: "  swsh095 ", set: uuid(9).toUpperCase(), idioma: "pt-BR", raridade: "double_rare", condicao: "dmg,nm,XX,NM" });
  assert.deepEqual(f, { query: "swsh095", cardSetId: uuid(9), language: "pt-BR", rarity: "DOUBLE_RARE", conditions: ["NM", "DMG"] });
  const bad = parseTradeGroupFilters({ set: "abc", idioma: "<script>", raridade: "a b", condicao: "", q: "   " });
  assert.deepEqual(bad, NO_TRADE_GROUP_FILTERS);
  assert.equal(parseTradeGroupFilters({ q: "x".repeat(150) }).query?.length, 100);
});

test("página: inteiro entre 1 e o máximo da 5421; o resto vira 1", () => {
  assert.equal(parseTradePage("3"), 3);
  assert.equal(parseTradePage(["2", "9"]), 2);
  for (const v of ["0", "-1", "1.5", "abc", undefined, String(TRADE_GROUPS_MAX_PAGE + 1)]) assert.equal(parseTradePage(v), 1);
  assert.equal(parseTradePage(String(TRADE_GROUPS_MAX_PAGE)), TRADE_GROUPS_MAX_PAGE);
});

test("href e argumentos: filtros combinados ida e volta; página 1 omitida; offset por página; condição vazia = todas", () => {
  const f = { query: "pikachu", cardSetId: uuid(9), language: "en", rarity: "PROMO", conditions: ["NM", "LP"] };
  const href = tradeGroupsHref(AVAILABLE_PATH, f, 3);
  assert.equal(href, `${AVAILABLE_PATH}?q=pikachu&set=${uuid(9)}&idioma=en&raridade=PROMO&condicao=NM%2CLP&pagina=3`);
  const back = parseTradeGroupFilters(Object.fromEntries(new URL(href, "http://x").searchParams));
  assert.deepEqual(back, f);
  assert.equal(tradeGroupsHref(AVAILABLE_PATH, NO_TRADE_GROUP_FILTERS, 1), AVAILABLE_PATH);
  assert.deepEqual(tradeGroupArgs("AVAILABLE", f, 3), {
    p_state: "AVAILABLE", p_search: "pikachu", p_card_set_id: uuid(9), p_language: "en", p_rarity: "PROMO",
    p_conditions: ["NM", "LP"], p_limit: 60, p_offset: 120,
  });
  assert.equal(tradeGroupArgs("AVAILABLE", NO_TRADE_GROUP_FILTERS, 1).p_conditions, null);
  assert.equal(hasActiveTradeGroupFilters(NO_TRADE_GROUP_FILTERS), false);
  assert.equal(hasActiveTradeGroupFilters({ ...NO_TRADE_GROUP_FILTERS, conditions: ["DMG"] }), true);
});

// ---------------------------------------------------------------- resposta da 5421

test("página da 5421: grupos com exemplares físicos; totais do conjunto filtrado (da primeira linha, bigint como texto)", () => {
  const p = parseTradeGroups([row(1, "pt-BR", [[1, "NM"], [2, "DMG"]]), row(1, "en", [[3, "NM"]])])!;
  assert.equal(p.groups.length, 2);
  assert.deepEqual(p.totals, { groups: 3, copies: 7, cards: 2, sets: 1 });
  assert.equal(p.groups[0]!.key, `${uuid(1001)}.pt-BR`);
  assert.deepEqual(p.groups[0]!.copies.map((c) => c.id), [uuid(1), uuid(2)]);
  assert.equal(p.groups[1]!.imagePathEn, "en/x.webp");
  assert.deepEqual(parseTradeGroups([]), { groups: [], totals: { groups: 0, copies: 0, cards: 0, sets: 0 } });
});

test("página da 5421: resposta fora do formato é recusada inteira (nunca meia página)", () => {
  assert.equal(parseTradeGroups(null), null);
  assert.equal(parseTradeGroups([row(1, "pt-BR", [[1, "NM"]], { copy_count: 2 })]), null); // contagem ≠ lista
  assert.equal(parseTradeGroups([row(1, "pt-BR", [])]), null); // grupo sem exemplar
  assert.equal(parseTradeGroups([row(1, "pt-BR", [[1, "NM"]], { copies: [{ physical_card_id: "x", condition_code: "NM", classified_at: "t" }] })]), null);
  assert.equal(parseTradeGroups([row(1, "pt-BR", [[1, "NM"]], { total_copies: -1 })]), null);
});

test("condições diferentes no mesmo grupo: resumo por condição e rótulo do exemplar na ordem da 5421", () => {
  const g = parseTradeGroups([row(1, "pt-BR", [[1, "NM"], [2, "NM"], [3, "LP"], [4, "DMG"]])])!.groups[0]!;
  assert.equal(conditionSummary(g.copies), "2 NM · 1 SP · 1 DM");
  assert.equal(copyLabel(g, g.copies[3]!), "Exemplar 4 · DM");
});

test("indicadores: do estado inteiro (facetas), com 'indisponível' quando a leitura falha", () => {
  const f = parseTradeFacets(
    {
      copies: 2004, groups: 82, cards: 41, sets: 2,
      card_sets: [{ id: uuid(1), code: "sv1", name: "Escarlate", copies: 2000 }],
      languages: [{ code: "en", copies: 1002 }],
      rarities: [{ code: "COMMON", name: "Comum", copies: 2004 }],
      conditions: [{ code: "NM", copies: 2 }, { code: "DMG", copies: 1 }],
    },
    (c) => (c === "en" ? "Inglês" : c),
  )!;
  assert.deepEqual(f.languages, [{ value: "en", label: "Inglês", count: 1002 }]);
  assert.deepEqual(f.conditions.map((o) => o.label), ["NM", "DM"]);
  assert.deepEqual(availableKpis(f).map((k) => [k.key, k.value]), [["copies", 2004], ["cards", 41], ["sets", 2]]);
  assert.equal(availableKpis(f)[1]!.hint, "82 variantes e idiomas");
  assert.ok(availableKpis(null).every((k) => k.value === null));
  assert.equal(parseTradeFacets({ copies: 1 }), null);
  assert.equal(tradeResultSummary({ groups: 3, copies: 7, cards: 2, sets: 1 }), "7 exemplares em 3 cartas");
  assert.equal(tradeResultSummary({ groups: 0, copies: 0, cards: 0, sets: 0 }), "Nenhum exemplar encontrado");
});

// ---------------------------------------------------------------- seleção expressa

test("seleção inicial vazia: nada marcado, nenhum exemplar para enviar", () => {
  const groups = parseTradeGroups([row(1, "pt-BR", [[1, "NM"], [2, "DMG"]]), row(2, "en", [[3, "NM"]])])!.groups;
  const sel = emptyCopySelection();
  assert.equal(sel.size, 0);
  assert.ok(groups.every((g) => groupSelectionState(sel, g) === "none"));
  assert.deepEqual(effectiveSelection(sel, groups), []);
});

test("marcar a carta marca só os exemplares que a 5421 devolveu para ela (os do filtro), por exemplar físico", () => {
  // Filtro NM: a 5421 devolve só o NM do grupo (o DMG fica fora da lista), com 2 no estado.
  const filtered = parseTradeGroups([row(1, "pt-BR", [[1, "NM"]], { state_copy_count: 2 })])!.groups;
  let sel = toggleGroupSelection(emptyCopySelection(), filtered[0]!);
  assert.deepEqual([...sel], [uuid(1)]); // o DMG (uuid 2) nunca entra
  assert.equal(groupSelectionState(sel, filtered[0]!), "all");
  sel = toggleGroupSelection(sel, filtered[0]!);
  assert.equal(sel.size, 0);
});

test("seleção por exemplar: parcial no grupo, contagem real e recorte pela página", () => {
  const groups = parseTradeGroups([row(1, "pt-BR", [[1, "NM"], [2, "LP"], [3, "DMG"]]), row(2, "en", [[4, "NM"]])])!.groups;
  let sel = setSelectedCopies(emptyCopySelection(), [uuid(2)], true);
  assert.equal(groupSelectionState(sel, groups[0]!), "some");
  sel = toggleGroupSelection(sel, groups[0]!); // "some" → marca o grupo inteiro
  assert.deepEqual(effectiveSelection(sel, groups), [uuid(1), uuid(2), uuid(3)]);
  // Um id que não está mais na página (a releitura o tirou) nunca é enviado.
  sel = setSelectedCopies(sel, [uuid(99)], true);
  assert.deepEqual(effectiveSelection(sel, groups), [uuid(1), uuid(2), uuid(3)]);
  // "Selecionar esta página" = todos os exemplares da página; "Limpar" zera.
  assert.equal(setSelectedCopies(emptyCopySelection(), pageCopyIds(groups), true).size, 4);
  assert.equal(withdrawQuestion(1), "Retirar 1 exemplar da troca?");
  assert.equal(withdrawQuestion(4), "Retirar 4 exemplares da troca?");
});

test("retirada em massa: lotes de até 500 e falha parcial devolve só os não confirmados para tentar de novo", () => {
  const ids = Array.from({ length: 1200 }, (_, i) => uuid(i + 1));
  const batches = chunk(ids);
  assert.deepEqual(batches.map((b) => b.length), [500, 500, 200]);
  const counts = { requested: 500, changed: 500, unchanged: 0, ineligible: 0, ineligibleProtected: 0, ineligibleCollection: 0, ineligibleBinder: 0 };
  const states: BatchState[] = [{ status: "done", counts }, { status: "failed", code: "UNAVAILABLE" }, { status: "pending" }];
  const s = summarizeRun(batches, states);
  assert.equal(s.totals.changed, 500);
  assert.equal(s.firstError, "UNAVAILABLE");
  assert.deepEqual(s.remainingIds, [...batches[1]!, ...batches[2]!]);
});

test("nada automático: consulta e filtros não geram seleção nem ação; cada consulta tem escopo próprio", () => {
  const a = tradeGroupsHref(AVAILABLE_PATH, { ...NO_TRADE_GROUP_FILTERS, conditions: ["NM"] });
  const b = tradeGroupsHref(AVAILABLE_PATH, { ...NO_TRADE_GROUP_FILTERS, conditions: ["DMG"] });
  const c = tradeGroupsHref(AVAILABLE_PATH, NO_TRADE_GROUP_FILTERS, 2);
  assert.equal(new Set([a, b, c, AVAILABLE_PATH]).size, 4); // mudar filtro ou página muda o escopo → seleção recomeça vazia
  const p = parseTradeGroups([row(1, "pt-BR", [[1, "NM"]])])!;
  assert.equal(effectiveSelection(emptyCopySelection(), p.groups).length, 0);
});

// ---------------------------------------------------------------- CI-02B-4b: Cartas protegidas

test("protegidos: mesma consulta da 5421 com o outro estado; página e filtros na URL da página nova", () => {
  const f = { ...NO_TRADE_GROUP_FILTERS, query: "swsh095", conditions: ["NM", "DMG"] };
  assert.equal(tradeGroupsHref(PROTECTED_PATH, f, 2), `${PROTECTED_PATH}?q=swsh095&condicao=NM%2CDMG&pagina=2`);
  const args = tradeGroupArgs("NOT_NEGOTIABLE", f, 2);
  assert.equal(args.p_state, "NOT_NEGOTIABLE");
  assert.equal(args.p_offset, 60);
  const p = parseTradeGroups([row(1, "pt-BR", [[1, "NM"], [2, "DMG"]], { state_copy_count: 3 })])!;
  assert.equal(p.groups[0]!.copies.length, 2); // vários exemplares físicos do mesmo grupo, cada um com a sua ação
  assert.equal(conditionSummary(p.groups[0]!.copies), "1 NM · 1 DM");
});

test("indicadores dos protegidos", () => {
  const f = parseTradeFacets({ copies: 1, groups: 1, cards: 1, sets: 1, card_sets: [], languages: [], rarities: [], conditions: [] })!;
  assert.deepEqual(stateKpis(f, "NOT_NEGOTIABLE").map((k) => [k.name, k.value]), [["Exemplar protegido", 1], ["Carta", 1], ["Set", 1]]);
  assert.equal(stateKpis(null, "NOT_NEGOTIABLE")[0]!.name, "Exemplares protegidos");
});

test("estados da 5419: leitura estrita (formato inesperado não vira oferta)", () => {
  assert.deepEqual(parseTradeStates([{ physical_card_id: uuid(1).toUpperCase(), state: "NONE", blocked_by: null }]), [{ id: uuid(1), state: "NONE", blockedBy: null }]);
  assert.equal(parseTradeStates([{ physical_card_id: uuid(1), state: "LIVRE", blocked_by: null }]), null);
  assert.equal(parseTradeStates([{ physical_card_id: uuid(1), state: "NONE", blocked_by: "OUTRO" }]), null);
  assert.equal(parseTradeStates(null), null);
});

test("depois de remover a proteção: oferta só quando a 5419 confirma (livre, sem marcação, titular adulto)", () => {
  const free = { id: uuid(1), state: "NONE" as const, blockedBy: null };
  assert.deepEqual(makeAvailableOffer(free, true), { offer: true });
  // nunca oferece na dúvida, nem em estado/bloqueio que a 5419 recusaria
  for (const [copy, adult] of [
    [null, true],
    [free, null],
    [free, false],
    [{ ...free, blockedBy: "COLLECTION" as const }, true],
    [{ ...free, blockedBy: "BINDER" as const }, true],
    [{ ...free, state: "NOT_NEGOTIABLE" as const, blockedBy: "NOT_NEGOTIABLE" as const }, true],
    [{ ...free, state: "AVAILABLE" as const }, true],
  ] as const) {
    const o = makeAvailableOffer(copy, adult);
    assert.equal(o.offer, false);
    if (!o.offer) assert.ok(o.reason.length > 0);
  }
  assert.match((makeAvailableOffer(free, false) as { reason: string }).reason, /maiores de 18/);
});
