// DASH-V1-07A — painel Valor: contribuição × unitário, concentração por item, Sets valor × exemplares, datas.
// Executar: node --experimental-strip-types --test lib/dashboard/value-panel.test.ts

import assert from "node:assert/strict";
import { test } from "node:test";
import { type SetInventoryItemInput, type SetInventoryPriceInput, buildSetInventoryReport } from "../reports/acervo-set-inventory.ts";
import { buildAcervoValueReport } from "../reports/acervo-value.ts";
import { contributionRanking, highestUnit, referenceDates, setValueVsCopies, valueConcentration } from "./value-panel.ts";

const id = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
const item = (n: number, set: string, copies: number, extra: Partial<SetInventoryItemInput> = {}): SetInventoryItemInput => ({
  cardVariantId: id(n),
  languageCode: "en",
  cardName: `Carta ${n}`,
  collectorNumber: String(n),
  collectorTotal: 100,
  cardSetCode: set,
  cardSetName: `Set ${set}`,
  variantLabel: null,
  isDefaultVariant: true,
  copies,
  ...extra,
});
const price = (brl: number, basis: SetInventoryPriceInput["basis"] = "VARIANT", observedAt = "2026-12-01T10:00:00Z"): SetInventoryPriceInput => ({ brl, basis, observedAt });

function build(items: SetInventoryItemInput[], prices: [number, SetInventoryPriceInput][]) {
  const inventory = buildSetInventoryReport({
    summary: { totalCopies: items.reduce((s, i) => s + i.copies, 0), distinctItems: items.length, distinctSets: new Set(items.map((i) => i.cardSetCode)).size, duplicateCopies: 0 },
    items,
    prices: new Map(prices.map(([n, p]) => [id(n), p])),
    itemsComplete: true,
  });
  return { inventory, value: buildAcervoValueReport(inventory) };
}

test("contribuição (unitário × exemplares) ≠ preço unitário; o mais caro vira destaque à parte", () => {
  // 1: R$ 300 × 1 = 300 · 2: R$ 50 × 10 = 500 · 3: sem cotação (fora, nunca zero)
  const { inventory } = build([item(1, "AAA", 1), item(2, "BBB", 10), item(3, "BBB", 4)], [[1, price(300)], [2, price(50, "CARD_FALLBACK")]]);
  const rank = contributionRanking(inventory);
  assert.deepEqual(rank.map((r) => [r.cardName, r.contributionBrl, r.copies]), [["Carta 2", 500, 10], ["Carta 1", 300, 1]]);
  assert.equal(rank[0]!.generalCardPrice, true);
  assert.ok(Math.abs(rank[0]!.share - 0.625) < 1e-9, "participação sobre o valor COTADO (800)");
  assert.equal(highestUnit(inventory)?.cardName, "Carta 1");
  assert.equal(rank.length, 2, "item sem cotação não entra no ranking");
});

test("concentração por item: Top 10/Top 50, metade do valor e curva monotônica de 0 a 1", () => {
  const items = Array.from({ length: 60 }, (_, i) => item(i + 1, "S", 1));
  // um item de R$ 1.000 e 59 de R$ 10 → total 1.590
  const { inventory } = build(items, items.map((_, i) => [i + 1, price(i === 0 ? 1000 : 10)] as [number, SetInventoryPriceInput]));
  const c = valueConcentration(inventory)!;
  assert.equal(c.items, 60);
  assert.ok(Math.abs(c.top10Share - 1090 / 1590) < 1e-9);
  assert.ok(Math.abs(c.top50Share - 1490 / 1590) < 1e-9);
  assert.equal(c.halfCount, 1, "um item já soma mais da metade");
  assert.deepEqual([c.curve[0], c.curve.at(-1)], [{ x: 0, y: 0 }, { x: 1, y: 1 }]);
  for (let i = 1; i < c.curve.length; i += 1) assert.ok(c.curve[i]!.x >= c.curve[i - 1]!.x && c.curve[i]!.y >= c.curve[i - 1]!.y);
  assert.ok(c.curve.length <= 50);
  assert.equal(valueConcentration(build([item(1, "S", 2)], []).inventory), null, "nada cotado → sem curva");
});

test("Sets: participação no valor cotado × participação nos exemplares; Set sem cotação contado à parte", () => {
  const { value } = build([item(1, "AAA", 1), item(2, "BBB", 9), item(3, "CCC", 5)], [[1, price(900)], [2, price(10)]]);
  const { rows, unpricedSets } = setValueVsCopies(value);
  assert.deepEqual(rows.map((r) => r.code), ["AAA", "BBB"], "ordem de valor do R1-C");
  assert.ok(Math.abs(rows[0]!.valueShare - 900 / 990) < 1e-9 && Math.abs(rows[0]!.copiesShare - 1 / 15) < 1e-9, "pouco exemplar, muito valor");
  assert.equal(unpricedSets, 1);
});

test("datas comprováveis: intervalo das últimas alterações registradas + instante do cálculo (Brasília)", () => {
  const { value } = build([item(1, "A", 1), item(2, "A", 1)], [[1, price(5, "VARIANT", "2026-11-20T12:00:00Z")], [2, price(5, "VARIANT", "2026-12-04T02:00:00Z")]]);
  const d = referenceDates(value, new Date("2026-12-04T23:41:00Z"));
  assert.deepEqual([d.changedFrom, d.changedTo, d.generated], ["20/11/2026", "03/12/2026", "04/12, 20:41"]);
});

test("V09 faixas de preço por EXEMPLAR: limites sem lacuna, Σ = cotados, sem preço à parte", async () => {
  const { priceBands } = await import("./value-panel.ts");
  // unitários: 1,00 (até 1) · 1,01 (1–5) · 5,00 (1–5) · 20,00 (5–20) · 100,00 (20–100) · 100,01 (> 100); + 1 sem preço
  const units = [1, 1.01, 5, 20, 100, 100.01];
  const items = units.map((_, i) => item(i + 1, "S", i + 1));
  items.push(item(99, "S", 3));
  const { inventory } = build(items, units.map((u, i) => [i + 1, price(u)] as [number, SetInventoryPriceInput]));
  const r = priceBands(inventory)!;
  assert.deepEqual(r.bands.map((b) => b.copies), [1, 2 + 3, 4, 5, 6]);
  assert.equal(r.bands.reduce((s, b) => s + b.copies, 0), r.pricedCopies);
  assert.equal(r.pricedCopies, 21);
  assert.equal(r.unpricedCopies, 3);
  assert.ok(Math.abs(r.bands.reduce((s, b) => s + b.valueShare, 0) - 1) < 1e-9);
  assert.equal(priceBands(build([item(1, "S", 2)], []).inventory), null);
});

test("V10 exposição monetária ao preço geral ≠ participação em exemplares", async () => {
  const { fallbackExposure } = await import("./value-panel.ts");
  // 10 exemplares fallback a R$ 1 (R$ 10) · 1 exemplar da variante a R$ 90 · 1 sem preço
  const { inventory } = build([item(1, "S", 10), item(2, "S", 1), item(3, "S", 1)], [[1, price(1, "CARD_FALLBACK")], [2, price(90)]]);
  const e = fallbackExposure(inventory)!;
  assert.deepEqual([e.fallbackBrl, e.variantBrl, e.fallbackCopies, e.variantCopies], [10, 90, 10, 1]);
  assert.ok(Math.abs(e.fallbackShare - 0.1) < 1e-9, "10% do valor com 91% dos exemplares cotados");
});

test("treemap: área = participação no valor; 'Outros' agrupa o resto; retângulos dentro de 0–100", async () => {
  const { valueTreemap, squarify } = await import("./value-panel.ts");
  const rows = [0.4, 0.2, 0.15, 0.1, 0.05, 0.04, 0.02, 0.02, 0.01, 0.01].map((v, i) => ({ code: `S${i}`, name: `Set ${i}`, valueBrl: v * 1000, valueShare: v, copies: 1, copiesShare: 0.1 }));
  const t = valueTreemap(rows, 2, 7, 0.03);
  assert.equal(t.length, 7, "6 Sets ≥ 3% + Outros");
  assert.equal(t.at(-1)!.code, null);
  assert.equal(t.at(-1)!.sets, 4);
  const area = t.reduce((s, r) => s + (r.w * r.h) / 10000, 0);
  assert.ok(Math.abs(area - 1) < 1e-9);
  for (const r of t) {
    assert.ok(Math.abs((r.w * r.h) / 10000 - r.share) < 1e-9, "área proporcional");
    assert.ok(r.x >= -1e-9 && r.y >= -1e-9 && r.x + r.w <= 100 + 1e-9 && r.y + r.h <= 100 + 1e-9);
  }
  assert.deepEqual(squarify([1], 2), [{ x: 0, y: 0, w: 100, h: 100 }]);
  assert.equal(valueTreemap([{ code: "A", name: "A", valueBrl: 5, valueShare: 1, copies: 3, copiesShare: 1 }]).length, 1, "um Set só");
});

test("cartas em destaque por preço por exemplar (proprietário): unitário decide, contribuição desempata", async () => {
  const { unitRanking } = await import("./value-panel.ts");
  const { inventory } = build([item(1, "A", 1), item(2, "B", 10), item(3, "C", 2), item(4, "C", 1)], [[1, price(300)], [2, price(50)], [3, price(80)], [4, price(80)]]);
  assert.deepEqual(unitRanking(inventory).map((r) => r.cardName), ["Carta 1", "Carta 3", "Carta 4", "Carta 2"]);
  assert.equal(unitRanking(inventory, 2).length, 2);
});
