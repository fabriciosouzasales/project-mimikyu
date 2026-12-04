// DASH-V1-03 — projeções visuais do painel patrimonial (cobertura por base, valor por Card Set). Executar: node --experimental-strip-types --test lib/dashboard/value-insights.test.ts

import assert from "node:assert/strict";
import { test } from "node:test";
import { SET_COMPOSITION_LIMIT, coverageSegments, setComposition } from "./value-insights.ts";

test("cobertura: variante + preço geral + sem cotação = total; segmento vazio some", () => {
  const segs = coverageSegments({ totalCopies: 4768, pricedCopies: 4759, fallbackCopies: 397, unpricedCopies: 9 });
  assert.deepEqual(segs.map((s) => [s.id, s.copies]), [["variant", 4362], ["fallback", 397], ["unpriced", 9]]);
  assert.equal(segs.reduce((a, s) => a + s.copies, 0), 4768);
  assert.ok(Math.abs(segs.reduce((a, s) => a + s.share, 0) - 1) < 1e-9);
  assert.deepEqual(coverageSegments({ totalCopies: 10, pricedCopies: 10, fallbackCopies: 0, unpricedCopies: 0 }).map((s) => s.id), ["variant"]);
  assert.deepEqual(coverageSegments({ totalCopies: 0, pricedCopies: 0, fallbackCopies: 0, unpricedCopies: 0 }), []);
});

const row = (code: string, valueBrl: number | null, copies = 1) => ({ code, name: `Set ${code}`, copies, pricedCopies: copies, unpricedCopies: 0, valueBrl, share: null });

test("composição: maiores Sets na ordem do R1-C, demais agrupados em centavos, Sets sem cotação fora", () => {
  const sets = [row("a", 50.1), row("b", 20.2), row("c", 10), row("d", 8.35), row("e", 5), row("f", 3.33), row("g", 3.02), row("h", null)];
  const total = 100;
  const c = setComposition({ totalBrl: total, sets });
  assert.equal(SET_COMPOSITION_LIMIT, 3);
  assert.deepEqual(c.top.map((s) => s.code), ["a", "b", "c"]);
  assert.equal(c.top[0]?.share, 0.501);
  assert.deepEqual(c.others, { count: 4, valueBrl: 19.7, share: 0.197 });
  const five = setComposition({ totalBrl: total, sets }, 5);
  assert.deepEqual(five.others, { count: 2, valueBrl: 6.35, share: 0.0635 });
  assert.equal(c.unpricedSets, 1);
  // Poucos Sets: sem "outros".
  assert.equal(setComposition({ totalBrl: 70.3, sets: sets.slice(0, 2) }).others, null);
  // Sem valor: nada a compor (nunca R$ 0).
  assert.deepEqual(setComposition({ totalBrl: null, sets: [row("x", null)] }), { top: [], others: null, unpricedSets: 1 });
});
