// DASH-V1-05 — painel Acervo: unidades separadas (exemplar, item, variante), conferências com o
// resumo canônico e composições sem omitir nada.
// Executar: node --experimental-strip-types --test lib/dashboard/acervo-panel.test.ts

import assert from "node:assert/strict";
import { test } from "node:test";
import { type AcervoItemInput, acervoOrganization, conditionNameWithPt, acervoPanorama, acervoUsage, conditionComposition, copiesHistogram, rarityComposition, setComposition, topSets } from "./acervo-panel.ts";

const it = (variant: string, lang: string, set: string, copies: number, rarity: string | null = "C"): AcervoItemInput => ({
  cardVariantId: variant,
  languageCode: lang,
  languageName: lang === "pt-BR" ? "Português" : "Inglês",
  cardSetCode: set,
  cardSetName: `Set ${set}`,
  rarityCode: rarity,
  copies,
});

const items = [it("v1", "pt-BR", "ME1", 3, "C"), it("v1", "en", "ME1", 1, "C"), it("v2", "pt-BR", "ME1", 1, "R"), it("v3", "pt-BR", "ME2", 6, null), it("v4", "pt-BR", "ME2", 2, "X")];
const summary = { totalCopies: 13, distinctItems: 5, distinctSets: 2, duplicateCopies: 8 };

test("panorama: exemplares, itens e variantes são contagens distintas; confere com o resumo", () => {
  const p = acervoPanorama(summary, items, true);
  assert.deepEqual([p.copies, p.items, p.variants, p.sets, p.duplicates], [13, 5, 4, 2, 8]);
  assert.deepEqual(p.languages.map((l) => [l.code, l.copies]), [["pt-BR", 12], ["en", 1]]);
  assert.equal(p.reconciled, true);
  assert.equal(acervoPanorama({ ...summary, totalCopies: 14 }, items, true).reconciled, false);
  assert.equal(acervoPanorama(summary, items, false).reconciled, false);
});

test("uso: em coleção = total − fora de coleção; valores impossíveis viram null", () => {
  assert.deepEqual(acervoUsage(13, 5), { total: 13, inCollections: 8, outside: 5 });
  assert.equal(acervoUsage(13, 14), null);
});

test("composição: Set por exemplares; raridade agrupada por código com Outras, Sem raridade e não identificada", () => {
  assert.deepEqual(setComposition(items, 13).map((s) => [s.code, s.copies, s.items, s.shareText]), [["ME2", 8, 2, "61,5%"], ["ME1", 5, 3, "38,5%"]]);
  const r = rarityComposition(items, [{ code: "C", name: "Comum", displayOrder: 1 }, { code: "R", name: "Rara", displayOrder: 2 }], 13, 1)!;
  assert.deepEqual(r.map((b) => [b.kind, b.label, b.copies]), [["rarity", "Comum", 4], ["others", "Rara", 1], ["none", "Sem raridade", 6], ["unknown", "Não identificada", 2]]);
  assert.equal(r.reduce((a, b) => a + b.copies, 0), 13);
  assert.equal(rarityComposition(items, null, 13), null);
});

test("repetições: Σ extra = repetidas do resumo; faixas 1…5+", () => {
  const h = copiesHistogram(items);
  assert.deepEqual(h.map((b) => [b.key, b.items, b.copies]), [["1", 2, 2], ["2", 1, 2], ["3", 1, 3], ["4", 0, 0], ["5+", 1, 6]]);
  assert.equal(h.reduce((a, b) => a + b.extra, 0), summary.duplicateCopies);
});

test("organização: cobertura, tipos, maiores locais e conferência com o resumo dos locais", () => {
  const locs = [
    { id: "a", name: "Fichário 1", kindCode: "BINDER", kindLabel: "Fichário", cardCount: 6 },
    { id: "b", name: "Caixa", kindCode: "BOX", kindLabel: "Caixa", cardCount: 4 },
    { id: "c", name: "Vazio", kindCode: null, kindLabel: null, cardCount: 0 },
  ];
  const o = acervoOrganization({ totalCards: 13, locatedCards: 10, unlocatedCards: 3, locationCount: 3 }, locs, 1);
  assert.equal(o.coverageText, "76,9%");
  assert.deepEqual(o.kinds.map((k) => [k.label, k.locations, k.copies]), [["Fichário", 1, 6], ["Caixa", 1, 4]]);
  assert.deepEqual([o.top.map((l) => l.id), o.othersCount, o.othersCopies, o.reconciled], [["a"], 1, 4, true]);
  assert.equal(acervoOrganization({ totalCards: 13, locatedCards: 11, unlocatedCards: 2, locationCount: 3 }, locs).reconciled, false);
});

test("conservação: só composição, conferida com o total", () => {
  const c = conditionComposition(
    [
      { code: "NM", short: "NM", name: "Near Mint", copies: 11 },
      { code: "LP", short: "SP", name: "Slightly Played", copies: 2 },
      { code: "HP", short: "HP", name: "Heavily Played", copies: 0 },
    ],
    13,
  );
  assert.deepEqual(c.bands.map((b) => [b.short, b.copies, b.shareText]), [["NM", 11, "84,6%"], ["SP", 2, "15,4%"]]);
  assert.equal(c.reconciled, true);
  assert.equal(conditionComposition([{ code: "NM", short: "NM", name: "Near Mint", copies: 12 }], 13).reconciled, false);
});

test("destaques: top N Sets + restante agrupado (soma fecha); raridade sem limite lista todas", () => {
  const sets = setComposition(items, 13);
  assert.deepEqual(topSets(sets, 13, 1), { top: [sets[0]], others: { count: 1, copies: 5, shareText: "38,5%" } });
  assert.equal(topSets(sets, 13, 5).others, null);
  // Sem limite (painel): todas as raridades, nenhuma agrupada.
  const all = rarityComposition([...items, it("v9", "pt-BR", "ME2", 1, "U")], [{ code: "C", name: "Comum", displayOrder: 1 }, { code: "R", name: "Rara", displayOrder: 2 }, { code: "U", name: "Incomum", displayOrder: 3 }], 14, Number.POSITIVE_INFINITY)!;
  assert.deepEqual(all.map((b) => [b.kind, b.label, b.copies]), [["rarity", "Comum", 4], ["rarity", "Rara", 1], ["rarity", "Incomum", 1], ["none", "Sem raridade", 6], ["unknown", "Não identificada", 2]]);
});

test("raridade: códigos diferentes com o mesmo nome não se mesclam e ganham o código", () => {
  const r = rarityComposition([it("a", "pt-BR", "S", 3, "C"), it("b", "pt-BR", "S", 1, "C2")], [{ code: "C", name: "Comum", displayOrder: 1 }, { code: "C2", name: "Comum", displayOrder: 2 }], 4)!;
  assert.deepEqual(r.map((b) => [b.label, b.copies]), [["Comum · C", 3], ["Comum · C2", 1]]);
});

test("conservação: tradução entre parênteses ao lado do nome", () => {
  assert.equal(conditionNameWithPt("NM", "Near Mint"), "Near Mint (Praticamente nova)");
  assert.equal(conditionNameWithPt("LP", "Slightly Played"), "Slightly Played (Levemente jogada)");
  assert.equal(conditionNameWithPt("X", "Outro"), "Outro");
});

