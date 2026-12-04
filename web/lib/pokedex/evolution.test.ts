import assert from "node:assert/strict";
import { test } from "node:test";
import { CONQUERED_SMOOTH, GRID_LINE_OPACITY, evolutionChartData, evolutionChartOption, niceRange } from "./evolution-chart.ts";
import { type EvolutionNow, buildEvolution, changeSummary, gapText, generationSlopes, milestonesCrossed, myPokedexEvolutionHref, parseEvolutionHistory } from "./evolution.ts";

/** P8-H — núcleo da interface "Minha evolução" sobre a 5401 (formato real da leitura do titular). */

const R1 = "a".repeat(32);
const R2 = "b".repeat(32);

function gens(c: number[], sel = [true, true, true]) {
  return [
    { code: "GENERATION_I", ordinal: 1, species: 151, conquered: c[0]!, selected: sel[0]! },
    { code: "GENERATION_II", ordinal: 2, species: 100, conquered: c[1]!, selected: sel[1]! },
    { code: "GENERATION_III", ordinal: 3, species: 135, conquered: c[2]!, selected: sel[2]! },
  ];
}

function snap(day: string, c: number[], opts: { sel?: boolean[]; opens?: boolean; rule?: string; archived?: boolean } = {}) {
  const g = gens(c, opts.sel);
  const sel = g.filter((x) => x.selected);
  const total = sel.reduce((a, x) => a + x.species, 0);
  const conquered = sel.reduce((a, x) => a + x.conquered, 0);
  return {
    day,
    captured_at: `${day}T03:10:05.000Z`,
    lifecycle_status: opts.archived ? "ARCHIVED" : "ACTIVE",
    total,
    conquered,
    progress: Math.round((conquered / total) * 10000) / 100,
    rule_fingerprint: opts.rule ?? R1,
    opens_coverage: opts.opens ?? false,
    generations: g,
  };
}

function raw(coverage: [string, string][], snapshots: ReturnType<typeof snap>[]) {
  return {
    tracking_since: coverage[0]?.[0] ?? null,
    last_covered_day: coverage[coverage.length - 1]?.[1] ?? null,
    coverage: coverage.map(([from, to]) => ({ from, to })),
    snapshots,
  };
}

function now(c: number[], sel = [true, true, true]): EvolutionNow {
  const g = gens(c, sel).map((x) => ({ ...x, region: null }));
  const s = g.filter((x) => x.selected);
  return { total: s.reduce((a, x) => a + x.species, 0), conquered: s.reduce((a, x) => a + x.conquered, 0), generations: g };
}

const AT = new Date("2026-12-10T15:00:00Z"); // 10/12 12h de Brasília → fechamento esperado: 09/12

test("rota e leitura vazia: sem fechamento é estado próprio, sem série", () => {
  assert.equal(myPokedexEvolutionHref("x"), "/pokedex/meu-progresso/x#evolucao");
  const h = parseEvolutionHistory(raw([], []));
  assert.ok(h);
  const m = buildEvolution({ history: h, now: now([10, 5, 0]), archived: false, at: AT });
  assert.equal(m.state, "none");
  assert.equal(m.sinceStart, null);
  assert.equal(m.segments.length, 0);
  assert.equal(m.overdue, false);
});

test("leitura incoerente vira erro, nunca série inventada", () => {
  // fotografia fora da cobertura
  assert.equal(parseEvolutionHistory(raw([["2026-12-01", "2026-12-02"]], [snap("2026-12-01", [1, 1, 1], { opens: true }), snap("2026-12-05", [1, 1, 2])])), null);
  // intervalo sem a observação que o abre
  assert.equal(parseEvolutionHistory(raw([["2026-12-01", "2026-12-02"]], [snap("2026-12-02", [1, 1, 1], { opens: true })])), null);
  // vetor que não soma o total
  const bad = snap("2026-12-01", [1, 1, 1], { opens: true });
  bad.conquered += 1;
  assert.equal(parseEvolutionHistory(raw([["2026-12-01", "2026-12-01"]], [bad])), null);
  // intervalos encostados (sem lacuna entre eles) não existem
  assert.equal(parseEvolutionHistory(raw([["2026-12-01", "2026-12-02"], ["2026-12-03", "2026-12-04"]], [snap("2026-12-01", [1, 1, 1], { opens: true }), snap("2026-12-03", [1, 1, 1], { opens: true })])), null);
  assert.equal(parseEvolutionHistory([]), null);
});

test("um fechamento: marco inicial; variação contra o agora; período estável", () => {
  const h = parseEvolutionHistory(raw([["2026-12-01", "2026-12-09"]], [snap("2026-12-01", [100, 50, 10], { opens: true })]))!;
  const m = buildEvolution({ history: h, now: now([102, 50, 10]), archived: false, at: AT });
  assert.equal(m.state, "single");
  assert.deepEqual(m.sinceStart, { conquered: 2, objective: 0, pp: 0.5, kept: 2, objectiveChanged: false });
  assert.deepEqual(m.sinceLastClosing, { conquered: 2, objective: 0 });
  assert.equal(m.stableSince, "2026-12-01");
  assert.equal(m.changes.length, 1);
  assert.match(changeSummary(m.changes[0]!)[0]!, /^Início do acompanhamento: 160 de 386/);
  assert.equal(m.coveredDays, 9);
});

test("objetivo alterado: efeito separado da variação nas gerações mantidas; redução; regra; lacuna; arquivada", () => {
  const h = parseEvolutionHistory(
    raw(
      [["2026-12-01", "2026-12-03"], ["2026-12-06", "2026-12-08"]],
      [
        snap("2026-12-01", [100, 50, 10], { opens: true }),
        snap("2026-12-02", [100, 50, 10], { sel: [true, true, false] }), // remove a III
        snap("2026-12-03", [99, 50, 10], { sel: [true, true, false] }), // redução
        snap("2026-12-06", [99, 50, 10], { sel: [true, true, false], opens: true, rule: R2 }), // retomada + regra
        snap("2026-12-08", [99, 50, 10], { sel: [true, true, false], rule: R2, archived: true }),
      ],
    ),
  )!;
  const m = buildEvolution({ history: h, now: now([99, 50, 10], [true, true, false]), archived: true, at: AT });
  assert.equal(m.state, "multi");
  const byDay = Object.fromEntries(m.changes.map((c) => [c.day, c]));
  const removal = byDay["2026-12-02"]!;
  assert.deepEqual(removal.objective, { added: [], removed: [{ code: "GENERATION_III", species: 135, conquered: 10 }] });
  assert.equal(removal.keptVariation, 0);
  assert.ok(changeSummary(removal).some((l) => l.startsWith("Variação nas gerações mantidas: 0")));
  assert.ok(!changeSummary(removal).some((l) => /nova|conquista nova/i.test(l)));
  assert.deepEqual(byDay["2026-12-03"]!.conquered, { before: 150, after: 149 });
  assert.match(changeSummary(byDay["2026-12-03"]!)[0]!, /Conquistadas: 150 → 149/);
  const resume = byDay["2026-12-06"]!;
  assert.equal(resume.since, "2026-12-03");
  assert.ok(resume.ruleChanged);
  assert.ok(changeSummary(resume).some((l) => l.startsWith("Regra de cálculo atualizada")));
  assert.equal(byDay["2026-12-08"]!.lifecycle, "archived");
  assert.deepEqual(m.ruleBreaks, ["2026-12-06"]);
  // lacuna entre intervalos + a aberta depois do último dia comprovado (esperado 09/12)
  assert.deepEqual(m.gaps.map((g) => [g.from, g.to, g.open]), [["2026-12-04", "2026-12-05", false], ["2026-12-09", "2026-12-09", true]]);
  assert.match(gapText(m.gaps[0]!), /Sem registro de 04\/12\/2026 a 05\/12\/2026 \(2 dias\)/);
  assert.ok(m.overdue);
  // indicadores: objetivo mudou; variação nas gerações mantidas desde o início = −1
  assert.equal(m.sinceStart!.objectiveChanged, true);
  assert.equal(m.sinceStart!.kept, -1);
  assert.equal(m.sinceStart!.conquered, 149 - 160);
  const rows = Object.fromEntries(m.generations.map((r) => [r.code, r]));
  assert.equal(rows.GENERATION_III!.status, "removed");
  assert.equal(rows.GENERATION_I!.delta, -1);
  // gráfico: dois trechos separados por um vazio; agora separado
  const d = evolutionChartData(m, "2026-12-10");
  assert.equal(d.conquered.filter((p) => p[1] === null).length, 1);
  assert.equal(d.gaps.length, 2);
  assert.equal(d.now.value[1], 149);
  // Leituras visuais: comparação por geração só para as que estão no objetivo; removida sinalizada.
  const slopes = Object.fromEntries(generationSlopes(m).map((x) => [x.code, x]));
  assert.equal(slopes.GENERATION_I!.delta, -1);
  assert.equal(slopes.GENERATION_III!.status, "removed"); // sinalizada como removida, sem variação atribuída
});

test("marcos cruzados entre registros: só os atravessados depois do primeiro, nunca antes", () => {
  const h = parseEvolutionHistory(
    raw(
      [["2026-12-01", "2026-12-02"], ["2026-12-05", "2026-12-05"]],
      [snap("2026-12-01", [140, 50, 10], { opens: true }), snap("2026-12-02", [150, 50, 10]), snap("2026-12-05", [151, 100, 135], { opens: true })],
    ),
  )!;
  const crossed = milestonesCrossed(h.snapshots);
  // 1º registro já estava acima de 50% (52%): não conta como cruzado.
  assert.deepEqual(crossed.map((c) => [c.percent, c.day, c.acrossGap]), [[75, "2026-12-05", true], [100, "2026-12-05", true]]);
});

test("escala do eixo: arredondada e acima do maior valor", () => {
  const r = niceRange(400, 414);
  assert.ok(r.min <= 400 && r.max > 414 && r.interval > 0);
  assert.ok(niceRange(0, 0).max > 0);
});

test("Relatórios: a Evolução da completude da Pokédex leva à página P8-H; Set/Master Set inalterados", async () => {
  const { collectionReportItems, pokedexReportItems, POKEDEX_EVOLUTION_REPORT_ID } = await import("../reports/collection-checklist.ts");
  assert.deepEqual(pokedexReportItems().map((i) => i.id), ["pokedex-placeholders", "pokedex-checklist", "pokedex-missing", "collection-value", "collection-composition"]);
  const items = pokedexReportItems("abc");
  const evo = items.find((i) => i.id === POKEDEX_EVOLUTION_REPORT_ID)!;
  assert.deepEqual([evo.label, evo.href, evo.disabledReason], ["Evolução da completude", myPokedexEvolutionHref("abc"), null]);
  const set = collectionReportItems({ collectionId: "x", completionPolicy: "STANDARD_SET", totalPositions: 10, satisfiedPositions: 1 });
  assert.equal(set.find((i) => i.id === "completion-history")?.href, null);
  assert.ok(!set.some((i) => i.id === POKEDEX_EVOLUTION_REPORT_ID));
});

test("gráfico completo: Conquistadas em curva suave monotônica pelos mesmos pontos; objetivo e compacto em degraus", () => {
  const h = parseEvolutionHistory(raw([["2026-11-30", "2026-12-09"]], [snap("2026-11-30", [100, 50, 10], { opens: true }), snap("2026-12-01", [110, 50, 10]), snap("2026-12-02", [130, 55, 10])]))!;
  const m = buildEvolution({ history: h, now: now([140, 55, 10]), archived: false, at: AT });
  const tokens = { textColor: "t", mutedColor: "m", borderColor: "b", surfaceColor: "s", primaryColor: "p", primaryInkColor: "i" };
  type Series = { name?: string; type: string; step?: string; smooth?: number; smoothMonotone?: string; data: unknown };
  const full = evolutionChartOption(m, { nowDay: "2026-12-10", tokens }) as { series: Series[] };
  const conquered = full.series.find((x) => x.name === "Conquistadas")!;
  assert.equal(conquered.step, undefined);
  assert.equal(conquered.smooth, CONQUERED_SMOOTH);
  assert.ok(CONQUERED_SMOOTH > 0 && CONQUERED_SMOOTH <= 0.5);
  assert.equal(conquered.smoothMonotone, "x");
  assert.deepEqual(conquered.data, evolutionChartData(m, "2026-12-10").conquered, "mesmos pontos medidos");
  assert.equal(full.series.find((x) => x.name === "Objetivo")!.step, "end");
  const compact = evolutionChartOption(m, { nowDay: "2026-12-10", tokens, compact: true }) as { series: Series[] };
  assert.equal(compact.series[0]!.step, "end");
});

test("gráfico completo: grade horizontal discreta (token de borda, ~70% menos intensa) só nos eixos de valor", () => {
  const h = parseEvolutionHistory(raw([["2026-11-30", "2026-12-09"]], [snap("2026-11-30", [100, 50, 10], { opens: true }), snap("2026-12-01", [110, 50, 10])]))!;
  const m = buildEvolution({ history: h, now: now([140, 55, 10]), archived: false, at: AT });
  const tokens = { textColor: "t", mutedColor: "m", borderColor: "b", surfaceColor: "s", primaryColor: "p", primaryInkColor: "i" };
  type Axis = { splitLine?: { show?: boolean; lineStyle?: { color?: string; opacity?: number } }; axisLabel?: { show?: boolean } };
  const full = evolutionChartOption(m, { nowDay: "2026-12-10", tokens }) as { yAxis: Axis[]; xAxis: Axis[] };
  assert.equal(GRID_LINE_OPACITY, 0.15);
  for (const y of full.yAxis) assert.deepEqual(y.splitLine, { lineStyle: { color: "b", opacity: GRID_LINE_OPACITY } });
  for (const x of full.xAxis) assert.deepEqual(x.splitLine, { show: false });
  const compact = evolutionChartOption(m, { nowDay: "2026-12-10", tokens, compact: true }) as { yAxis: Axis };
  assert.equal(compact.yAxis.splitLine, undefined, "gráfico pequeno inalterado");
});
