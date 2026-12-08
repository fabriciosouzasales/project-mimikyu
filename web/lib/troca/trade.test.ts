// CI-02B-2 — núcleo do painel "Preparar cartas para troca".
// Executar: node --experimental-strip-types --test lib/troca/trade.test.ts (a partir de web/)

import assert from "node:assert/strict";
import { test } from "node:test";
import {
  type CopyDetail,
  type BatchState,
  TRADE_BATCH_MAX,
  chunk,
  emptySelection,
  isCopySelected,
  filterOptions,
  groupCopies,
  groupMatches,
  groupSelectionState,
  hiddenSelected,
  mergeRuns,
  applyFilters,
  conditionOptions,
  NO_RARITY,
  rarityIndex,
  rarityOptions,
  removeCopies,
  uniqueById,
  overviewPartition,
  parseBatchCounts,
  parseCandidates,
  parseDetails,
  parseOverview,
  resultSentence,
  selectedIds,
  selectionCounts,
  setCopies,
  summarizeRun,
  toggleGroup,
  tradeErrorCode,
} from "./trade.ts";

const uuid = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;

function detail(n: number, over: Partial<CopyDetail> = {}): CopyDetail {
  return {
    id: uuid(n), cardId: uuid(900), cardName: "Eevee", number: "SWSH095", total: 307, setCode: "swshp", setName: "SWSH Black Star Promos",
    setReleaseDate: "2019-11-15", setReleaseOrder: 1, collectorOrder: 95, variantId: uuid(800), variantLabel: "Holo", isDefaultVariant: true,
    language: "pt-BR", condition: "NM", imageUrl: null, ...over,
  };
}

test("visão geral: conversão e partição sem dupla contagem", () => {
  const o = parseOverview({ can_offer: true, copies: 10, available: 2, not_negotiable: 1, free: 4, organized: 3, candidates: { KEEP_ONE: 2, ALL_FREE: 4 }, revocations: 1, discovery_open: false });
  assert.ok(o);
  assert.deepEqual(o!.candidates, { KEEP_ONE: 2, ALL_FREE: 4 });
  const p = overviewPartition(o!);
  assert.equal(p.total, 10);
  assert.equal(p.consistent, true);
  assert.equal(overviewPartition({ ...o!, copies: 11 }).consistent, false);
  assert.equal(parseOverview({ can_offer: "sim" }), null);
  assert.equal(parseOverview(null), null);
});

test("5420: uma linha por exemplar; dados inválidos recusam a página inteira", () => {
  const rows = [
    { physical_card_id: uuid(1), card_id: uuid(900), card_name: "Eevee", collector_number: "SWSH095", collector_total: 307, card_set_code: "swshp", card_set_name: "SWSH Black Star Promos", card_set_release_date: "2019-11-15", card_set_release_order: 1, collector_order: 95, card_variant_id: uuid(800), variant_label: null, is_default_variant: true, language_code: "pt-BR", condition_code: "NM", image_path_pt: "swshp/pt-BR/SWSH095.webp", image_path_en: null },
  ];
  const d = parseDetails(rows, (pt, en) => pt ?? en);
  assert.equal(d?.length, 1);
  assert.equal(d![0]!.imageUrl, "swshp/pt-BR/SWSH095.webp");
  assert.equal(parseDetails([{ ...rows[0], physical_card_id: "x" }], () => null), null);
  assert.deepEqual(parseCandidates([{ physical_card_id: uuid(1), group_copies: 3, group_preserved: 1 }]), [{ id: uuid(1), groupCopies: 3, groupPreserved: 1 }]);
  assert.equal(parseCandidates([{ physical_card_id: uuid(1), group_copies: -1, group_preserved: 0 }]), null);
});

test("agrupamento por variante + idioma preserva cada exemplar físico", () => {
  const groups = groupCopies([
    detail(1, { condition: "LP" }), detail(2), detail(3, { language: "en" }),
    detail(4, { variantId: uuid(801), cardName: "Pikachu", setReleaseDate: "2024-01-01", collectorOrder: 1 }),
  ]);
  assert.deepEqual(groups.map((g) => [g.card.cardName, g.card.language, g.copies.map((c) => c.id)]), [
    ["Pikachu", "pt-BR", [uuid(4)]], // Set mais recente primeiro
    ["Eevee", "en", [uuid(3)]],
    ["Eevee", "pt-BR", [uuid(2), uuid(1)]], // NM antes de LP; dois exemplares iguais continuam dois
  ]);
});

test("seleção: começa vazia; marcar exemplar ou grupo é local e reversível", () => {
  const groups = groupCopies([detail(1), detail(2), detail(3, { language: "en" })]);
  let sel = emptySelection();
  assert.deepEqual(selectionCounts(sel, groups), { copies: 0, cards: 0, total: 3 });
  sel = setCopies(sel, [uuid(2), uuid(3)], true);
  const ptGroup = groups.find((g) => g.card.language === "pt-BR")!;
  assert.equal(groupSelectionState(sel, ptGroup), "some");
  assert.deepEqual(selectedIds(sel, groups).sort(), [uuid(2), uuid(3)].sort());
  sel = toggleGroup(sel, ptGroup); // "some" → marca tudo
  assert.equal(groupSelectionState(sel, ptGroup), "all");
  sel = toggleGroup(sel, ptGroup); // "all" → desmarca o grupo
  assert.deepEqual(selectionCounts(sel, groups), { copies: 1, cards: 1, total: 3 });
});

test("escala: 6.000 candidatos — seleção, contagem e lotes de 500 sem perda nem repetição", () => {
  const details = Array.from({ length: 6000 }, (_, i) =>
    detail(i + 1, { variantId: uuid(10000 + (i % 1200)), cardName: `Carta ${i % 1200}`, collectorOrder: i % 1200 }),
  );
  const groups = groupCopies(details);
  assert.equal(groups.length, 1200);
  let sel = emptySelection();
  sel = setCopies(sel, details.map((d) => d.id), true); // "Marcar todos"
  sel = setCopies(sel, details.slice(0, 250).map((d) => d.id), false);
  const ids = selectedIds(sel, groups);
  assert.equal(ids.length, 5750);
  assert.equal(new Set(ids).size, 5750);
  const batches = chunk(ids);
  assert.equal(batches.length, 12);
  assert.ok(batches.every((b) => b.length <= TRADE_BATCH_MAX));
  assert.deepEqual(batches.flat(), ids);
});

test("filtros: Set, idioma, nome sem acento e número em vários formatos", () => {
  const groups = groupCopies([
    detail(1), detail(2, { language: "en" }),
    detail(3, { variantId: uuid(801), cardName: "Flabébé", number: "58", total: 102, setCode: "base1", setName: "Base Set" }),
  ]);
  const has = (text: string, set: string | null = null, language: string | null = null) =>
    groups.filter((g) => groupMatches(g, { set, language, text })).map((g) => `${g.card.cardName}/${g.card.language}`).sort();
  assert.deepEqual(has("eevee"), ["Eevee/en", "Eevee/pt-BR"]);
  assert.deepEqual(has("flabebe"), ["Flabébé/pt-BR"]);
  for (const t of ["SWSH095", "#swsh095", "#SWSH095/307", "swsh095/307"]) assert.equal(has(t).length, 2, t);
  assert.deepEqual(has("58/102"), ["Flabébé/pt-BR"]);
  assert.deepEqual(has("058"), ["Flabébé/pt-BR"]);
  assert.deepEqual(has("58/103"), []);
  assert.deepEqual(has("", null, "en"), ["Eevee/en"]);
  assert.deepEqual(has("", "base1"), ["Flabébé/pt-BR"]);
  assert.deepEqual(filterOptions(groups).languages, ["en", "pt-BR"]);
});

test("contagens do lote: só o que o banco devolveu, e coerente", () => {
  const c = parseBatchCounts([{ requested_count: 7, changed_count: 5, unchanged_count: 0, ineligible_count: 2, ineligible_protected: 1, ineligible_collection: 1, ineligible_binder: 0 }]);
  assert.ok(c);
  assert.equal(resultSentence("MAKE_AVAILABLE", c!), "5 disponibilizados · 2 ignorados (1 protegido, 1 em coleção)");
  assert.equal(parseBatchCounts([{ requested_count: 7, changed_count: 5, unchanged_count: 1, ineligible_count: 2, ineligible_protected: 1, ineligible_collection: 1, ineligible_binder: 0 }]), null);
  assert.equal(parseBatchCounts([]), null);
  assert.equal(resultSentence("WITHDRAW", { requested: 3, changed: 2, unchanged: 1, ineligible: 0, ineligibleProtected: 0, ineligibleCollection: 0, ineligibleBinder: 0 }),
    "2 retirados da troca · 1 não estava disponível");
});

test("falha parcial: lotes confirmados contam; o resto volta para nova tentativa", () => {
  const ids = Array.from({ length: 1200 }, (_, i) => uuid(i + 1));
  const batches = chunk(ids);
  const ok = (n: number) => ({ status: "done" as const, counts: { requested: n, changed: n, unchanged: 0, ineligible: 0, ineligibleProtected: 0, ineligibleCollection: 0, ineligibleBinder: 0 } });
  const states: BatchState[] = [ok(500), { status: "failed", code: "UNAVAILABLE" }, { status: "pending" }];
  const s = summarizeRun(batches, states);
  assert.equal(s.done, 1);
  assert.equal(s.failed, 1);
  assert.equal(s.pending, 1);
  assert.equal(s.totals.changed, 500);
  assert.deepEqual(s.remainingIds, ids.slice(500));
  assert.equal(s.firstError, "UNAVAILABLE");
  // nova tentativa: só os pendentes; repetir um lote já feito seria inofensivo (idempotente), mas não é enviado
  const retry = chunk(s.remainingIds);
  assert.equal(retry.length, 2);
  assert.equal(summarizeRun(retry, [ok(500), ok(200)]).remainingIds.length, 0);
});

test("erros do banco viram código conhecido", () => {
  assert.equal(tradeErrorCode("AGE_RESTRICTED"), "AGE_RESTRICTED");
  assert.equal(tradeErrorCode("ERROR: PHYSICAL_CARD_NOT_FOUND"), "PHYSICAL_CARD_NOT_FOUND");
  assert.equal(tradeErrorCode("fetch failed"), "UNAVAILABLE");
});

test("nova tentativa soma o que já estava confirmado e não reenvia lotes feitos", () => {
  const ids = Array.from({ length: 1200 }, (_, i) => uuid(i + 1));
  const ok = (n: number) => ({ status: "done" as const, counts: { requested: n, changed: n, unchanged: 0, ineligible: 0, ineligibleProtected: 0, ineligibleCollection: 0, ineligibleBinder: 0 } });
  const first = summarizeRun(chunk(ids), [ok(500), { status: "failed", code: "UNAVAILABLE" }, { status: "pending" }]);
  const retryBatches = chunk(first.remainingIds);
  assert.ok(retryBatches.flat().every((id) => !ids.slice(0, 500).includes(id)));
  const merged = mergeRuns(first, summarizeRun(retryBatches, [ok(500), ok(200)]));
  assert.deepEqual([merged.batches, merged.done, merged.failed, merged.totals.changed, merged.remainingIds.length], [3, 3, 0, 1200, 0]);
});

test("defesas da prévia: exemplar repetido entre páginas e marcados escondidos pelo filtro", () => {
  assert.deepEqual(uniqueById([detail(1), detail(2), detail(1)]).map((d) => d.id), [uuid(1), uuid(2)]);
  const groups = groupCopies([detail(1), detail(2, { language: "en" })]);
  const visible = groups.filter((g) => g.card.language === "en");
  assert.equal(hiddenSelected(emptySelection(), groups, visible), 0);
  assert.equal(hiddenSelected(setCopies(emptySelection(), [uuid(1)], true), groups, visible), 1);
});

test("busca da prévia: números com letras por início, completos e com total; Set por código ou nome", () => {
  const groups = groupCopies([
    detail(1), // Eevee SWSH095/307, swshp
    detail(2, { variantId: uuid(801), cardName: "Heracross", number: "1", total: 103, setCode: "ex11", setName: "Reinado Delta" }),
    detail(3, { variantId: uuid(802), cardName: "Pikachu", number: "TG05", total: 30, setCode: "swsh11tg", setName: "Lost Origin Trainer Gallery" }),
    detail(4, { variantId: uuid(803), cardName: "Mew", number: "10", total: 103, setCode: "ex11", setName: "Reinado Delta" }),
  ]);
  const names = (text: string) => groups.filter((g) => groupMatches(g, { set: null, language: null, text })).map((g) => g.card.cardName).sort();
  for (const t of ["SWSH095", "swsh095", "#SWSH095/307", "# swsh095", "swsh09"]) assert.deepEqual(names(t), ["Eevee"], t);
  assert.deepEqual(names("swsh"), ["Eevee", "Pikachu"]); // número SWSH095 e Set swsh11tg
  assert.deepEqual(names("SWSH095/306"), []);
  assert.deepEqual(names("tg"), ["Pikachu"]);
  assert.deepEqual(names("1"), ["Heracross"]); // só dígitos: exato, "1" não traz o 10
  assert.deepEqual(names("1/103"), ["Heracross"]);
  assert.deepEqual(names("reinado"), ["Heracross", "Mew"]);
  assert.deepEqual(names("swshp"), ["Eevee"]);
});

// ---------------------------------------------------------------- raridade e proteção individual

// Códigos, nomes e ordem reais do catálogo (database/seeds/830_seed_rarity.sql): a "SAR" é a
// SPECIAL_ILLUSTRATION_RARE "Ilustração Rara Especial".
const CATALOG = [
  { code: "COMMON", name: "Comum", order: 1 },
  { code: "DOUBLE_RARE", name: "Rara Dupla", order: 5 },
  { code: "SPECIAL_ILLUSTRATION_RARE", name: "Ilustração Rara Especial", order: 9 },
];

test("raridade: filtro só de apresentação, nomes e ordem do catálogo, sem dedução", () => {
  const groups = groupCopies([
    detail(1), // Eevee pt-BR
    detail(2, { variantId: uuid(801), cardName: "Charizard ex", setReleaseDate: "2023-01-01" }),
    detail(3, { variantId: uuid(802), cardName: "Pikachu ex", setReleaseDate: "2024-01-01" }),
    detail(4, { variantId: uuid(803), cardName: "Energia", setReleaseDate: "2022-01-01" }),
  ]);
  const key = (variant: number) => `${uuid(variant)}.pt-BR`;
  const idx = rarityIndex(
    [[key(800), "COMMON"], [key(801), "DOUBLE_RARE"], [key(802), "SPECIAL_ILLUSTRATION_RARE"], [key(803), null]],
    CATALOG,
    true,
  );
  assert.deepEqual(rarityOptions(groups, idx).map((o) => o.label), ["Comum", "Rara Dupla", "Ilustração Rara Especial", "Sem raridade definida"]);
  const by = (rarity: string) => groups.filter((g) => groupMatches(g, { set: null, language: null, text: "", rarity }, idx)).map((g) => g.card.cardName);
  assert.deepEqual(by("SPECIAL_ILLUSTRATION_RARE"), ["Pikachu ex"]);
  assert.deepEqual(by("DOUBLE_RARE"), ["Charizard ex"]);
  assert.deepEqual(by(NO_RARITY), ["Energia"]);
  // grupo sem raridade conhecida (acervo além do teto de leitura) nunca casa com filtro de raridade
  const partial = rarityIndex([[key(801), "DOUBLE_RARE"]], CATALOG, false);
  assert.deepEqual(groups.filter((g) => groupMatches(g, { set: null, language: null, text: "", rarity: "COMMON" }, partial)), []);
  assert.equal(groups.filter((g) => groupMatches(g, { set: null, language: null, text: "", rarity: null }, partial)).length, 4);
});

test("filtros não mexem na seleção: aplicar e remover filtros preserva os marcados", () => {
  const groups = groupCopies([detail(1), detail(2), detail(3, { variantId: uuid(801), cardName: "Pikachu" })]);
  const sel = setCopies(emptySelection(), [uuid(1), uuid(2)], true);
  const before = selectedIds(sel, groups);
  const filtered = groups.filter((g) => groupMatches(g, { set: null, language: null, text: "pikachu" }));
  assert.equal(filtered.length, 1);
  assert.deepEqual(selectedIds(sel, groups), before); // filtrar é só olhar
  assert.equal(hiddenSelected(sel, groups, filtered), 2);
});

test("proteção individual: só o exemplar escolhido sai; irmãos e contagens coerentes", () => {
  const groups = groupCopies([detail(1, { condition: "LP" }), detail(2), detail(3), detail(4, { variantId: uuid(801), cardName: "Pikachu" })]);
  const eevee = groups.find((g) => g.card.cardName === "Eevee")!;
  assert.equal(eevee.copies.length, 3);
  let sel = setCopies(emptySelection(), [uuid(1), uuid(2), uuid(3), uuid(4)], true);
  sel = setCopies(sel, [uuid(2)], false); // ao proteger, o exemplar sai da seleção
  const after = removeCopies(groups, [uuid(2)]);
  const eeveeAfter = after.groups.find((g) => g.card.cardName === "Eevee")!;
  assert.deepEqual(eeveeAfter.copies.map((c) => c.id).sort(), [uuid(1), uuid(3)].sort()); // irmãos intactos
  assert.equal(after.total, 3);
  assert.deepEqual(selectionCounts(sel, after.groups), { copies: 3, cards: 2, total: 3 });
  // grupo de um exemplar: sai inteiro, os outros grupos não mudam
  const onlyPikachu = removeCopies(after.groups, [uuid(4)]);
  assert.deepEqual(onlyPikachu.groups.map((g) => g.card.cardName), ["Eevee"]);
});

// ---------------------------------------------------------------- condição (por exemplar)

test("condição: filtro por exemplar dentro do grupo, várias condições, ordem canônica", () => {
  const groups = groupCopies([
    detail(1, { condition: "NM" }), detail(2, { condition: "DMG" }), detail(3, { condition: "LP" }), // Eevee: 3 condições
    detail(4, { variantId: uuid(801), cardName: "Pikachu", condition: "DMG" }),
  ]);
  assert.deepEqual(conditionOptions(groups), ["NM", "LP", "DMG"]);
  const shown = applyFilters(groups, { set: null, language: null, text: "", conditions: new Set(["NM", "LP", "MP", "HP"]) });
  assert.deepEqual(shown.map((g) => [g.card.cardName, g.copies.map((c) => c.condition)]), [["Eevee", ["NM", "LP"]]]); // DM fica de fora; Pikachu (só DM) some
  // grupo original intacto (filtrar devolve cópias)
  assert.equal(groups.find((g) => g.card.cardName === "Eevee")!.copies.length, 3);
  // vazio = todas
  assert.equal(applyFilters(groups, { set: null, language: null, text: "", conditions: new Set() }).reduce((n, g) => n + g.copies.length, 0), 4);
});

test("condição: marcar/desmarcar filtrados só nos exemplares visíveis; DM nunca muda sozinho; desmarcar todos zera", () => {
  const groups = groupCopies([
    detail(1, { condition: "NM" }), detail(2, { condition: "DMG" }), detail(3, { condition: "LP" }),
    detail(4, { variantId: uuid(801), cardName: "Pikachu", condition: "DMG" }),
  ]);
  const visible = applyFilters(groups, { set: null, language: null, text: "", conditions: new Set(["NM", "LP"]) });
  const visibleIds = visible.flatMap((g) => g.copies.map((c) => c.id));
  let sel = setCopies(emptySelection(), groups.flatMap((g) => g.copies.map((c) => c.id)), true); // "Marcar todos"
  sel = setCopies(sel, visibleIds, false); // "Desmarcar filtrados"
  assert.deepEqual(selectedIds(sel, groups).sort(), [uuid(2), uuid(4)].sort()); // os DM continuam como estavam
  assert.equal(hiddenSelected(sel, groups, visible), 2); // os 2 DM marcados ficam fora do filtro, por exemplar
  sel = setCopies(sel, visibleIds, true); // "Marcar filtrados"
  assert.equal(selectedIds(sel, groups).length, 4);
  // seleção persiste ao combinar e trocar filtros
  const combined = applyFilters(groups, { set: null, language: null, text: "eevee", conditions: new Set(["DMG"]) });
  assert.deepEqual(combined.flatMap((g) => g.copies.map((c) => c.id)), [uuid(2)]);
  assert.equal(selectedIds(sel, groups).length, 4);
  // "Desmarcar todos": global, ignora o filtro
  sel = setCopies(sel, groups.flatMap((g) => g.copies.map((c) => c.id)), false);
  assert.deepEqual(selectionCounts(sel, groups), { copies: 0, cards: 0, total: 4 });
});

test("condição + proteção individual: proteger um exemplar visível não toca nos irmãos escondidos pelo filtro", () => {
  const groups = groupCopies([detail(1, { condition: "NM" }), detail(2, { condition: "DMG" }), detail(3, { condition: "LP" })]);
  const after = removeCopies(groups, [uuid(3)]);
  assert.deepEqual(after.groups[0]!.copies.map((c) => c.condition), ["NM", "DMG"]);
  assert.equal(after.total, 2);
});

// ---------------------------------------------------------------- CI-02B-2: seleção expressa (nada sem ação explícita)

const ALL_CONDS = () => [
  detail(1, { condition: "NM" }), detail(2, { condition: "LP" }), detail(3, { condition: "MP" }),
  detail(4, { condition: "HP" }), detail(5, { condition: "DMG" }),
  detail(6, { variantId: uuid(801), cardName: "Pikachu", condition: "DMG" }),
  detail(7, { variantId: uuid(801), cardName: "Pikachu", condition: "NM" }),
];
const allIds = (gs: ReturnType<typeof groupCopies>) => gs.flatMap((g) => g.copies.map((c) => c.id));
const NO_FILTER = { set: null, language: null, text: "" };

test("S1 seleção inicial vazia: nenhum candidato marcado, todos os grupos 'none'", () => {
  const groups = groupCopies(ALL_CONDS());
  const sel = emptySelection();
  assert.deepEqual(selectionCounts(sel, groups), { copies: 0, cards: 0, total: 7 });
  assert.deepEqual(selectedIds(sel, groups), []);
  assert.ok(groups.every((g) => groupSelectionState(sel, g) === "none"));
  assert.ok(allIds(groups).every((id) => !isCopySelected(sel, id)));
});

test("S2 aplicar/remover filtro não altera a seleção (vazia continua vazia; marcada continua igual)", () => {
  const groups = groupCopies(ALL_CONDS());
  const empty = emptySelection();
  const shown = applyFilters(groups, { ...NO_FILTER, conditions: new Set(["NM", "LP", "MP", "HP"]) });
  assert.ok(shown.length > 0);
  assert.equal(selectionCounts(empty, groups).copies, 0);
  const sel = setCopies(empty, [uuid(3)], true);
  applyFilters(groups, { ...NO_FILTER, conditions: new Set(["DMG"]) });
  applyFilters(groups, { ...NO_FILTER, conditions: new Set() });
  assert.deepEqual(selectedIds(sel, groups), [uuid(3)]);
});

test("S3 marcar filtrados com NM/SP/MP/HP: DM fica desmarcado (por exemplar, mesmo no mesmo grupo)", () => {
  const groups = groupCopies(ALL_CONDS());
  const visible = applyFilters(groups, { ...NO_FILTER, conditions: new Set(["NM", "LP", "MP", "HP"]) });
  const sel = setCopies(emptySelection(), allIds(visible), true);
  const byId = new Map(groups.flatMap((g) => g.copies.map((c) => [c.id, c.condition] as const)));
  const marked = selectedIds(sel, groups);
  assert.equal(marked.length, 5);
  assert.ok(marked.every((id) => byId.get(id) !== "DMG"));
  assert.ok(!isCopySelected(sel, uuid(5)) && !isCopySelected(sel, uuid(6)));
  assert.equal(hiddenSelected(sel, groups, visible), 0);
});

test("S4 condições diferentes no mesmo grupo: estado parcial e contagem por exemplar", () => {
  const groups = groupCopies(ALL_CONDS());
  const eevee = groups.find((g) => g.card.cardName === "Eevee")!;
  const pika = groups.find((g) => g.card.cardName === "Pikachu")!;
  const visible = applyFilters(groups, { ...NO_FILTER, conditions: new Set(["NM"]) });
  const sel = setCopies(emptySelection(), allIds(visible), true);
  assert.equal(groupSelectionState(sel, eevee), "some");
  assert.equal(groupSelectionState(sel, pika), "some");
  assert.deepEqual(selectionCounts(sel, groups), { copies: 2, cards: 2, total: 7 });
});

test("S5 alternar filtros várias vezes preserva a seleção e informa quantos ficaram fora", () => {
  const groups = groupCopies(ALL_CONDS());
  let sel = setCopies(emptySelection(), allIds(applyFilters(groups, { ...NO_FILTER, conditions: new Set(["NM"]) })), true);
  const before = selectedIds(sel, groups);
  for (const conds of [["DMG"], ["HP", "MP"], [], ["NM"]]) {
    const v = applyFilters(groups, { ...NO_FILTER, conditions: new Set(conds) });
    assert.deepEqual(selectedIds(sel, groups), before);
    if (conds.length === 1 && conds[0] === "DMG") assert.equal(hiddenSelected(sel, groups, v), 2);
  }
  // marcar mais sob outro filtro soma, não substitui
  sel = setCopies(sel, allIds(applyFilters(groups, { ...NO_FILTER, conditions: new Set(["HP"]) })), true);
  assert.equal(selectedIds(sel, groups).length, 3);
});

test("S6 'Marcar todos' ignora filtros; 'Desmarcar todos' zera tudo", () => {
  const groups = groupCopies(ALL_CONDS());
  const visible = applyFilters(groups, { ...NO_FILTER, conditions: new Set(["NM"]) });
  let sel = setCopies(emptySelection(), allIds(groups), true);
  assert.equal(selectionCounts(sel, groups).copies, 7);
  assert.equal(hiddenSelected(sel, groups, visible), 5);
  sel = setCopies(sel, allIds(groups), false);
  assert.deepEqual(selectionCounts(sel, groups), { copies: 0, cards: 0, total: 7 });
  assert.equal(hiddenSelected(sel, groups, visible), 0);
});

test("S7 confirmação indisponível com zero selecionados: nada a enviar", () => {
  const groups = groupCopies(ALL_CONDS());
  const sel = setCopies(setCopies(emptySelection(), [uuid(1)], true), [uuid(1)], false);
  assert.equal(selectionCounts(sel, groups).copies, 0);
  assert.deepEqual(chunk(selectedIds(sel, groups)), []);
});

test("S8 reiniciar a preparação não traz seleção residual (estado novo e independente)", () => {
  const groups = groupCopies(ALL_CONDS());
  const old = setCopies(emptySelection(), allIds(groups), true);
  const fresh = emptySelection();
  assert.equal(selectionCounts(fresh, groups).copies, 0);
  assert.notEqual(fresh.included, old.included);
  // mutar a antiga (nova referência) não contamina a nova
  setCopies(old, [uuid(99)], true);
  assert.equal(fresh.included.size, 0);
});
