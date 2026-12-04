// DASH-V1-04 — painel Coleções: modalidades, objetivos, ordenação explícita, composição das
// faltantes e evolução (R2-F). Executar: node --experimental-strip-types --test lib/dashboard/collections-panel.test.ts

import assert from "node:assert/strict";
import { test } from "node:test";
import { parseCompletionHistory } from "../reports/completion-history.ts";
import {
  dayEvents,
  evolutionModel,
  missingComposition,
  modalityBreakdown,
  objectiveSummary,
  parseCompareOrder,
  pokedexEvolution,
  sortBars,
} from "./collections-panel.ts";
import { type CollectionInput, collectionsOverview } from "./overview.ts";

function c(id: string, policy: string, satisfied: number, total: number, extra: Partial<CollectionInput> = {}): CollectionInput {
  return { id, name: `Coleção ${id}`, completionPolicy: policy, lifecycleStatus: "ACTIVE", totalPositions: total, satisfiedPositions: satisfied, isComplete: total > 0 && satisfied >= total, cardSetCode: null, ...extra };
}

test("modalidades: só ativas, ordem fixa, vazias somem", () => {
  const m = modalityBreakdown([
    c("a", "MASTER_SET", 1, 2),
    c("b", "MASTER_SET", 1, 2),
    c("c", "STANDARD_SET", 1, 2),
    c("d", "REFERENCE_POSITION", 1, 2),
    c("e", "NONE", 0, 0, { lifecycleStatus: "ARCHIVED" }),
  ]);
  assert.deepEqual(m.map((x) => [x.label, x.count]), [["Set", 1], ["Master Set", 2], ["Pokédex", 1]]);
  assert.equal(m[1]?.share, 0.5);
});

const bars = (items: CollectionInput[]) => collectionsOverview(items).completion;

test("objetivos: somas de posições só de Set/Master Set; Pokédex e livre fora", () => {
  const b = bars([
    c("a", "MASTER_SET", 90, 100, { cardSetCode: "ME2" }),
    c("b", "STANDARD_SET", 10, 10, { cardSetCode: "ME1" }),
    c("p", "REFERENCE_POSITION", 500, 1025),
    c("l", "NONE", 0, 0),
  ]);
  assert.deepEqual(objectiveSummary(b), { objectives: 2, complete: 1, satisfied: 100, total: 110, missing: 10, ratio: 100 / 110 });
  assert.equal(objectiveSummary([]).ratio, null);
});

test("ordenação: recentes (entrada), % concluído, menos faltantes (completas no fim); parâmetro inválido → recentes", () => {
  const b = bars([
    c("x", "MASTER_SET", 50, 100, { cardSetCode: "ME3" }), // 50%, faltam 50
    c("y", "MASTER_SET", 18, 20, { cardSetCode: "ME2" }), // 90%, faltam 2
    c("z", "STANDARD_SET", 30, 30, { cardSetCode: "ME1" }), // completa
    c("w", "MASTER_SET", 95, 100, { cardSetCode: "ME4" }), // 95%, faltam 5
  ]);
  assert.deepEqual(sortBars(b, "recentes").map((x) => x.id), ["w", "x", "y", "z"]);
  assert.deepEqual(sortBars(b, "percentual").map((x) => x.id), ["z", "w", "y", "x"]);
  assert.deepEqual(sortBars(b, "faltantes").map((x) => x.id), ["y", "w", "x", "z"]);
  assert.equal(parseCompareOrder("percentual"), "percentual");
  assert.equal(parseCompareOrder(["faltantes"]), "faltantes");
  assert.equal(parseCompareOrder("valor"), "recentes");
});

test("acontecimentos por dia: soma do avanço, alteração só de objetivo, retomada após lacuna", () => {
  const base = { id: "x", name: "N", satisfied: 1, kind: "change" as const, since: null };
  const ev = dayEvents([
    { ...base, label: "ME6", day: "2026-12-03", diff: 0, total: 238, prevTotal: 236 },
    { ...base, label: "ME1", day: "2026-11-15", diff: 1, total: 310, prevTotal: 310 },
    { ...base, label: "ME4", day: "2026-11-15", diff: 3, total: 199, prevTotal: 199 },
    { ...base, label: "ME2", day: "2026-11-20", diff: 2, total: 50, prevTotal: 50, kind: "resume" as const, since: "2026-11-17" },
  ]);
  assert.deepEqual(ev.map((e) => [e.day, e.gained, e.objectiveChanges, e.objectiveOnly, e.afterGap, e.items.length]), [
    ["2026-11-15", 4, 0, false, false, 2],
    ["2026-11-20", 2, 0, false, true, 1],
    ["2026-12-03", 0, 1, true, false, 1],
  ]);
});

test("faltantes: maiores pendências primeiro, demais agrupadas; tudo completo → vazio", () => {
  const b = bars(["ME1", "ME2", "ME3", "ME4", "ME5", "ME6"].map((code, i) => c(code, "MASTER_SET", 100 - (i + 1) * 10, 100, { cardSetCode: code })));
  const m = missingComposition(b, 4);
  assert.equal(m.totalMissing, 210);
  assert.deepEqual(m.top.map((x) => [x.label, x.missing]), [["ME6", 60], ["ME5", 50], ["ME4", 40], ["ME3", 30]]);
  assert.deepEqual(m.others, { count: 2, missing: 30, share: 30 / 210 });
  assert.deepEqual(missingComposition(bars([c("a", "STANDARD_SET", 5, 5)])), { top: [], others: null, totalMissing: 0 });
});

function history(snaps: { day: string; satisfied: number; total: number }[], coverage: { from: string; to: string }[]) {
  return parseCompletionHistory({
    coverage,
    snapshots: snaps.map((s, i) => ({
      day: s.day,
      captured_at: `${s.day}T03:05:00Z`,
      completion_policy: "MASTER_SET",
      card_set_id: null,
      finish_type_ids: [],
      lifecycle_status: "ACTIVE",
      total: s.total,
      satisfied: s.satisfied,
      opens_coverage: coverage.some((k) => k.from === s.day) || i === 0,
    })),
  });
}

test("avanço acumulado: coleção que começa depois entra com zero (nunca salto)", () => {
  const [a, b] = bars([
    c("a", "MASTER_SET", 12, 20, { cardSetCode: "ME2" }),
    c("b", "MASTER_SET", 100, 200, { cardSetCode: "ME3" }),
  ]);
  const hA = history([{ day: "2026-11-08", satisfied: 10, total: 20 }, { day: "2026-11-10", satisfied: 12, total: 20 }], [{ from: "2026-11-08", to: "2026-11-12" }]);
  const hB = history([{ day: "2026-11-11", satisfied: 100, total: 200 }], [{ from: "2026-11-11", to: "2026-11-12" }]);
  const m = evolutionModel([{ bar: a!, history: hA, cardSetId: null, lifecycle: "ACTIVE" }, { bar: b!, history: hB, cardSetId: null, lifecycle: "ACTIVE" }], new Date("2026-11-13T12:00:00Z"), "2026-11-13");
  assert.deepEqual(m.gains, [[{ day: "2026-11-08", gained: 0 }, { day: "2026-11-09", gained: 0 }, { day: "2026-11-10", gained: 2 }, { day: "2026-11-11", gained: 2 }, { day: "2026-11-12", gained: 2 }]]);
  assert.equal(m.gainedNow, 2);
});

test("evolução: trechos por cobertura (lacuna não liga), ponto agora, variação, mudanças recentes e líder", () => {
  const [a, b] = bars([
    c("a", "MASTER_SET", 60, 100, { cardSetCode: "ME2" }),
    c("b", "MASTER_SET", 10, 20, { cardSetCode: "ME1" }),
  ]);
  const hA = history(
    [
      { day: "2026-11-08", satisfied: 40, total: 100 },
      { day: "2026-11-20", satisfied: 55, total: 100 },
      { day: "2026-11-28", satisfied: 58, total: 100 },
    ],
    [
      { from: "2026-11-08", to: "2026-11-22" },
      { from: "2026-11-28", to: "2026-12-03" },
    ],
  );
  const hB = history([{ day: "2026-11-08", satisfied: 10, total: 20 }], [{ from: "2026-11-08", to: "2026-12-03" }]);
  assert.ok(hA && hB);
  const model = evolutionModel(
    [
      { bar: a!, history: hA, cardSetId: null, lifecycle: "ACTIVE" },
      { bar: b!, history: hB, cardSetId: null, lifecycle: "ACTIVE" },
      { bar: b!, history: null, cardSetId: null, lifecycle: "ACTIVE" },
    ],
    new Date("2026-12-04T12:00:00Z"),
    "2026-12-04",
  );
  const sa = model.series.find((s) => s.id === "a")!;
  assert.equal(sa.segments.length, 2); // a lacuna separa os trechos
  assert.deepEqual(sa.segments[0]!.map((p) => [p.day, p.percent]), [["2026-11-08", 40], ["2026-11-20", 55], ["2026-11-22", 55]]);
  assert.deepEqual(sa.now, { day: "2026-12-04", satisfied: 60, total: 100, percent: 60 });
  assert.equal(sa.delta, 20);
  assert.equal(model.failed, 1);
  assert.equal(model.trackingSince, "2026-11-08");
  assert.equal(model.leaderId, "a");
  assert.deepEqual(model.changes.map((x) => [x.day, x.diff, x.kind, x.since]), [["2026-11-28", 3, "resume", "2026-11-22"], ["2026-11-20", 15, "change", null]]);
  // Avanço acumulado: "a" contribui desde 08/11; lacuna de "a" (23–27/11) interrompe a série; "b" sem mudança.
  assert.equal(model.gains.length, 2);
  assert.deepEqual(model.gains[0]!.slice(0, 1), [{ day: "2026-11-08", gained: 0 }]);
  assert.deepEqual(model.gains[0]!.find((g) => g.day === "2026-11-20"), { day: "2026-11-20", gained: 15 });
  assert.equal(model.gains[0]!.at(-1)!.day, "2026-11-22");
  assert.deepEqual(model.gains[1]![0], { day: "2026-11-28", gained: 18 });
  assert.equal(model.gainedNow, 20);
  assert.deepEqual(
    model.events.map((e) => [e.day, e.gained, e.objectiveOnly, e.afterGap]),
    [["2026-11-20", 15, false, false], ["2026-11-28", 3, false, true]],
  );
  const none = evolutionModel([], new Date(), "2026-12-04");
  assert.deepEqual([none.series, none.changes, none.trackingSince, none.leaderId, none.gains, none.gainedNow, none.nowDay, none.events], [[], [], null, null, [], null, "2026-12-04", []]);
});

const gen = (code: string, conquered: number, selected = true) => ({ code, conquered, selected });

test("evolução + Pokédex: gerações mantidas contam, objetivo e regra nova não; soma ao avanço geral", () => {
  const dex = pokedexEvolution(
    { id: "dex", name: "Minha Pokédex", satisfiedPositions: 26, totalPositions: 40 },
    {
      coverage: [{ from: "2026-11-30", to: "2026-12-03" }],
      snapshots: [
        { day: "2026-11-30", total: 30, rule: "r1", generations: [gen("I", 10), gen("II", 5)] },
        { day: "2026-12-01", total: 30, rule: "r1", generations: [gen("I", 12), gen("II", 5)] }, // +2
        { day: "2026-12-02", total: 40, rule: "r1", generations: [gen("I", 12), gen("II", 5), gen("III", 9)] }, // só objetivo
        { day: "2026-12-03", total: 40, rule: "r2", generations: [gen("I", 12), gen("II", 5), gen("III", 9)] }, // regra nova
      ],
    },
    "2026-12-04",
  )!;
  assert.deepEqual(
    dex.changes.map((c) => [c.day, c.diff, c.prevTotal, c.total]),
    [["2026-12-01", 2, 30, 30], ["2026-12-02", 0, 30, 40]],
  );
  assert.deepEqual(dex.series.segments[0]!.map((p) => [p.day, p.satisfied]), [["2026-11-30", 15], ["2026-12-01", 17], ["2026-12-02", 17], ["2026-12-03", 17]]);
  assert.equal(dex.series.now.satisfied, 17); // agora = 26 lidas; mesmo objetivo (40) e 26 reais no último → sem diferença
  assert.equal(dex.series.delta, 2);
  const model = evolutionModel([], new Date("2026-12-04T12:00:00Z"), "2026-12-04", [dex]);
  assert.equal(model.gainedNow, 2);
  assert.deepEqual(model.events.map((e) => [e.day, e.gained, e.objectiveOnly]), [["2026-12-01", 2, false], ["2026-12-02", 0, true]]);
  assert.equal(pokedexEvolution({ id: "x", name: "x", satisfiedPositions: 0, totalPositions: 0 }, { coverage: [], snapshots: [] }, "2026-12-04"), null);
});
