// DASH-V1-04C — calendário de conquistas e pequenos múltiplos (integridade: sem registro ≠ sem avanço).
// Executar: node --experimental-strip-types --test lib/dashboard/collections-visuals.test.ts

import assert from "node:assert/strict";
import { test } from "node:test";
import type { DayEvent, EvolutionSeries } from "./collections-panel.ts";
import { SPARK_W, calendarModel, evolutionCaptureSource, sparklines } from "./collections-visuals.ts";

const ev = (day: string, gained: number, objectiveOnly = false): DayEvent => ({ day, gained, objectiveChanges: objectiveOnly ? 1 : 0, objectiveOnly, afterGap: false, items: [] });

test("calendário: avanço, sem avanço, só objetivo e sem registro são estados distintos; semanas seg–dom", () => {
  const cal = calendarModel(
    [
      evolutionCaptureSource({
        gains: [
          [{ day: "2026-11-09", gained: 0 }, { day: "2026-11-10", gained: 4 }, { day: "2026-11-11", gained: 4 }],
          [{ day: "2026-11-13", gained: 4 }, { day: "2026-11-14", gained: 5 }],
        ],
        events: [ev("2026-11-10", 4), ev("2026-11-13", 0, true), ev("2026-11-14", 1)],
      }),
    ],
    "2026-11-15", // domingo
  );
  assert.equal(cal.weeks.length, 1);
  assert.deepEqual(
    cal.weeks[0]!.map((c) => [c.day.slice(8), c.state, c.level]),
    [["09", "quiet", 0], ["10", "advance", 4], ["11", "quiet", 0], ["12", "unrecorded", 0], ["13", "objective", 0], ["14", "advance", 1], ["15", "unrecorded", 0]],
  );
  assert.deepEqual([cal.advanceDays, cal.quietDays, cal.unrecordedDays], [2, 3, 2]);
});

test("calendário: começa na segunda-feira da semana do 1º fechamento (dias anteriores ficam fora); vazio sem histórico", () => {
  const cal = calendarModel([evolutionCaptureSource({ gains: [[{ day: "2026-11-08", gained: 0 }]], events: [] })], "2026-11-10"); // domingo
  assert.equal(cal.weeks[0]![0]!.state, "outside");
  assert.equal(cal.weeks[0]![6]!.day, "2026-11-08");
  assert.equal(cal.weeks[1]![0]!.state, "unrecorded"); // 09/11 sem fechamento ≠ inatividade
  assert.deepEqual(calendarModel([], "2026-11-10").weeks, []);
});

const serie = (segments: { day: string; percent: number }[][], nowPct: number): EvolutionSeries => ({
  id: "a",
  label: "ME1",
  name: "A",
  segments: segments.map((seg) => seg.map((p) => ({ ...p, satisfied: 0, total: 100 }))),
  now: { day: "2026-11-30", percent: nowPct, satisfied: 0, total: 100 },
  delta: 2,
  trackingSince: segments[0]?.[0]?.day ?? null,
});

test("pequenos múltiplos: degraus, trechos separados por lacuna, eixo X comum, faixa mínima no Y", () => {
  const [s] = sparklines(
    [serie([[{ day: "2026-11-10", percent: 50 }, { day: "2026-11-20", percent: 51 }], [{ day: "2026-11-25", percent: 52 }]], 52)],
    "2026-11-10",
    "2026-11-30",
  );
  assert.equal(s!.paths.length, 2);
  assert.match(s!.paths[0]!, /^M0,\S+ H60 V\S+$/);
  assert.equal(s!.now!.x, SPARK_W);
  const [flat] = sparklines([serie([[{ day: "2026-11-10", percent: 80 }]], 80)], "2026-11-10", "2026-11-30");
  assert.ok(flat!.paths[0]!.startsWith("M0,14")); // valor único no meio da faixa mínima (sem exagero)
  assert.deepEqual(sparklines([], null, "2026-11-30"), []);
});
