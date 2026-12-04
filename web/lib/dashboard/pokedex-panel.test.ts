// DASH-V1-06 — painel Pokédex: escolha da coleção exibida e apresentação das gerações (sem regra nova).
// Executar: node --experimental-strip-types --test lib/dashboard/pokedex-panel.test.ts

import assert from "node:assert/strict";
import { test } from "node:test";
import { completedGenerations, generationBars, parsePokedexParam, pickPokedex } from "./pokedex-panel.ts";

const c = (id: string, name: string, sat: number, total: number) => ({ id, name, satisfiedPositions: sat, totalPositions: total });
const A = "11111111-1111-4111-8111-111111111111";
const B = "22222222-2222-4222-8222-222222222222";

test("escolha: a pedida (se for do titular), senão a com mais conquistas; vazio → null", () => {
  const list = [c(A, "Kanto", 120, 151), c(B, "Nacional", 900, 1025)];
  assert.equal(pickPokedex(list, null)?.id, B);
  assert.equal(pickPokedex(list, A)?.id, A);
  assert.equal(pickPokedex(list, "33333333-3333-4333-8333-333333333333")?.id, B, "id alheio ou inexistente nunca é usado");
  assert.equal(pickPokedex([], A), null);
  assert.equal(parsePokedexParam(A.toUpperCase()), A);
  assert.equal(parsePokedexParam("x"), null);
});

test("gerações: larguras sobre o total da geração; prontas nunca passam do que falta", () => {
  const [g] = generationBars([{ code: "I", title: "Geração I", region: "Kanto", total: 151, owned: 140, ready: 20, missing: 11, complete: false, percent: 92 }]);
  assert.equal(g!.ready, 11);
  assert.ok(Math.abs(g!.ownedWidth + g!.readyWidth - 100) < 1e-9);
  assert.deepEqual(completedGenerations([{ complete: true }, { complete: false }]), { done: 1, of: 2 });
});

// --- DASH-V1-06B ---------------------------------------------------------------

const gp = (code: string, ordinal: number, owned: number, total: number, ready: number, region: string | null = null) => ({
  code, ordinal, title: `Geração ${code}`, region, firstNumber: 1, lastNumber: total, total, owned, ready: Math.min(ready, total - owned), missing: total - owned,
  complete: owned >= total, percent: Math.floor((owned * 100) / total), potentialPercent: Math.floor(((owned + Math.min(ready, total - owned)) * 100) / total),
});

test("percentual com uma casa, arredondamento convencional (DASH-V1-06C); nunca 100% incompleto", async () => {
  const { percentTenths } = await import("./pokedex-panel.ts");
  const { percentOneDecimal } = await import("../pokedex/progress.ts");
  for (const [p, t, want] of [[33, 96, "34,4%"], [50, 96, "52,1%"], [670, 1025, "65,4%"], [612, 1025, "59,7%"], [0, 120, "0,0%"], [96, 96, "100%"], [1, 8, "12,5%"], [1, 16, "6,3%"], [1999, 2000, "99,9%"], [9999, 10000, "99,9%"], [1, 2000, "0,1%"], [1, 10000, "<0,1%"]] as const) {
    assert.equal(percentTenths(p, t), want, `${p}/${t}`);
    assert.equal(percentOneDecimal(p, t), want, "mesma função em Meu progresso");
  }
  assert.equal(percentTenths(0, 0), "—");
});

test("recomendação: Galar destacada não é 'a mais perto de completar' — Kalos está mais avançada (caso real)", async () => {
  const { recommend } = await import("../pokedex/progress.ts");
  const { dashboardRecommendation, generationTags } = await import("./pokedex-panel.ts");
  const gens = [gp("VI", 6, 62, 72, 0, "Kalos"), gp("VIII", 8, 33, 96, 17, "Galar"), gp("IX", 9, 0, 120, 41, "Paldea")];
  const rec = recommend(gens);
  assert.equal(rec.kind, "advance_with_ready");
  const t = dashboardRecommendation(rec, gens);
  assert.equal(t.title, "Oportunidade em Galar");
  assert.match(t.reason, /as 17 espécies prontas.*de 34,4% para 52,1% na Geração VIII/);
  assert.match(t.reason, /Entre as gerações com espécies prontas, é a que alcança o maior percentual\./);
  assert.doesNotMatch(t.reason, /mais perto de completar/);
  const tags = generationTags(gens, "VIII");
  assert.deepEqual(tags.get("VI")!.map((x) => x.label), ["Mais avançada"]);
  assert.deepEqual(tags.get("VIII")!.map((x) => x.label), ["Oportunidade"]);
});

test("Meu progresso usa a MESMA frase comparativa e os mesmos percentuais (P8-02 intocada)", async () => {
  const { recommend, recommendationComparison, recommendationText } = await import("../pokedex/progress.ts");
  const gens = [gp("VI", 6, 62, 72, 0, "Kalos"), gp("VIII", 8, 33, 96, 17, "Galar")];
  const rec = recommend(gens);
  assert.equal(recommendationComparison(rec, gens), "Entre as gerações com espécies prontas, é a que alcança o maior percentual.");
  const t = recommendationText(rec, gens);
  assert.match(t.reason, /de 34,4% para 52,1%\. Entre as gerações com espécies prontas/);
  assert.doesNotMatch(t.reason, /mais perto de completar/);
  const view = (await import("node:fs")).readFileSync(new URL("../../components/pokedex/progress/my-progress-view.tsx", import.meta.url), "utf8");
  assert.doesNotMatch(view, /mais perto de completar/);
  assert.match(view, /recommendationComparison\(recommendation, model\.generations\)/);
  assert.match(view, /percentOneDecimal\(generation\.owned \+ generation\.ready, generation\.total\)/);
});

test("recomendação: outra geração com MAIS prontas não é a escolhida; o texto não diz 'mais prontas'", async () => {
  const { recommend } = await import("../pokedex/progress.ts");
  const { dashboardRecommendation } = await import("./pokedex-panel.ts");
  const gens = [gp("I", 1, 50, 100, 10), gp("II", 2, 10, 100, 30)];
  const rec = recommend(gens);
  assert.ok("generation" in rec && rec.generation.code === "I");
  assert.doesNotMatch(dashboardRecommendation(rec, gens).reason, /mais prontas|maior número/);
});

test("recomendação: maior ganho percentual ≠ maior ganho absoluto — só o critério real é afirmado", async () => {
  const { recommend } = await import("../pokedex/progress.ts");
  const { dashboardRecommendation } = await import("./pokedex-panel.ts");
  const gens = [gp("I", 1, 10, 20, 5), gp("II", 2, 100, 200, 20)]; // I: 50→75% (+5); II: 50→60% (+20)
  const rec = recommend(gens);
  assert.ok("generation" in rec && rec.generation.code === "I");
  const t = dashboardRecommendation(rec, gens);
  assert.match(t.reason, /de 50,0% para 75,0%/);
  assert.doesNotMatch(t.reason, /maior avanço|maior ganho/);
});

test("recomendação: empates viram 'uma das'; sem prontas, menos faltantes; completa nunca é recomendada", async () => {
  const { recommend } = await import("../pokedex/progress.ts");
  const { dashboardRecommendation, generationTags } = await import("./pokedex-panel.ts");
  const tie = [gp("I", 1, 50, 100, 10), gp("II", 2, 50, 100, 10)];
  const r1 = recommend(tie);
  assert.ok("generation" in r1 && r1.generation.code === "I");
  assert.match(dashboardRecommendation(r1, tie).reason, /uma das que alcançam o maior percentual/);
  const none = [gp("I", 1, 151, 151, 0), gp("II", 2, 90, 100, 0), gp("III", 3, 100, 135, 0)];
  const r2 = recommend(none);
  assert.equal(r2.kind, "closest_missing");
  assert.ok("generation" in r2 && r2.generation.code === "II");
  const t2 = dashboardRecommendation(r2, none);
  assert.match(t2.reason, /a geração incompleta com menos espécies faltando: 10\./);
  assert.doesNotMatch(t2.title + t2.reason, /Oportunidade|prontas/, "sem prontas: nenhuma oportunidade artificial");
  const tags = generationTags(none, "II");
  assert.deepEqual(tags.get("I")!.map((x) => x.label), ["Completa"], "completa não é 'mais avançada'");
  assert.deepEqual(tags.get("II")!.map((x) => x.label), ["Oportunidade", "Mais avançada"]);
  const done = [gp("I", 1, 151, 151, 0)];
  assert.equal(dashboardRecommendation(recommend(done), done).title, "Pokédex completa");
  const fill = [gp("I", 1, 140, 151, 11), gp("II", 2, 95, 100, 5)];
  const r3 = recommend(fill);
  assert.equal(r3.kind, "complete_with_ready");
  assert.match(dashboardRecommendation(r3, fill).reason, /Faltam 5 espécies.*a que pede menos espécies/);
});

const ch = (day: string, before: number | null, after: number, since: string | null = null) => ({ day, kind: (before === null ? "start" : "change") as "start" | "change", since, conquered: { before, after }, objective: null, keptVariation: null });

test("evolução por observações: caso real 459 → 612; ligações só entre pontos; agora com traço próprio", async () => {
  const { journeyChart } = await import("./pokedex-panel.ts");
  const c = journeyChart(
    {
      first: { day: "2026-11-30", conquered: 459 },
      last: { day: "2026-12-03", conquered: 580 },
      lastCoveredDay: "2026-12-03",
      now: { conquered: 612 },
      sinceStart: { conquered: 153 },
      changes: [ch("2026-12-03", 521, 580), ch("2026-12-02", 478, 521), ch("2026-12-01", 459, 478), ch("2026-11-30", null, 459)], // mais recente primeiro (P8-H)
      gaps: [],
    },
    "2026-12-04",
  )!;
  assert.deepEqual(c.markers.map((m) => [m.day.slice(5), m.kind, m.delta, m.labeled]), [["11-30", "start", null, true], ["12-01", "closing", 19, true], ["12-02", "closing", 43, true], ["12-03", "closing", 59, true]]);
  assert.equal(c.recorded + c.pending, c.sinceStart);
  assert.deepEqual([c.recorded, c.pending], [121, 32]);
  assert.equal(c.links.length, 3, "uma ligação entre cada par de observações — nenhum ponto inventado");
  for (const [i, l] of c.links.entries()) assert.deepEqual([l.from.x, l.to.x], [c.markers[i]!.x, c.markers[i + 1]!.x]);
  assert.deepEqual([c.now?.delta, c.now?.x, c.now?.from.x, c.markers[0]!.x, c.spanDays], [32, 100, c.markers[3]!.x, 0, 4]);
  assert.ok(c.now!.y < c.markers[3]!.y, "agora acima do último registro");
});

test("evolução por observações: lacuna marcada, redução, sem variação, 1 e 2 registros", async () => {
  const { journeyChart, axisDay } = await import("./pokedex-panel.ts");
  const c = journeyChart(
    {
      first: { day: "2026-11-01", conquered: 100 },
      last: { day: "2026-11-20", conquered: 95 },
      lastCoveredDay: "2026-11-20",
      now: { conquered: 95 },
      sinceStart: { conquered: -5 },
      changes: [ch("2026-11-20", 110, 95, "2026-11-10"), ch("2026-11-05", 100, 110), ch("2026-11-01", null, 100)],
      gaps: [{ from: "2026-11-11", to: "2026-11-19", open: false }],
    },
    "2026-11-20",
  )!;
  assert.deepEqual(c.links.map((l) => l.gap), [false, true]);
  assert.equal(c.gapBands.length, 1);
  assert.deepEqual([Math.round(c.gapBands[0]!.x0), Math.round(c.gapBands[0]!.x1)], [47, 100]);
  assert.deepEqual(c.markers.map((m) => [m.kind, m.delta]), [["start", null], ["closing", 10], ["resume", -15]]);
  assert.ok(c.markers[2]!.y > c.markers[1]!.y, "redução desce");
  assert.equal(c.now, null, "fechamento de hoje já registrado: sem 'agora' separado");
  const flat = journeyChart({ first: { day: "2026-12-01", conquered: 7 }, last: { day: "2026-12-01", conquered: 7 }, lastCoveredDay: "2026-12-03", now: { conquered: 7 }, sinceStart: { conquered: 0 }, changes: [ch("2026-12-01", null, 7)], gaps: [] }, "2026-12-04")!;
  assert.deepEqual([flat.markers.length, flat.links.length, flat.now?.delta], [1, 0, 0], "sem variação: o agora mostra +0, nenhum ponto intermediário");
  const one = journeyChart({ first: { day: "2026-12-04", conquered: 7 }, last: { day: "2026-12-04", conquered: 7 }, lastCoveredDay: "2026-12-04", now: { conquered: 7 }, sinceStart: { conquered: 0 }, changes: [ch("2026-12-04", null, 7)], gaps: [] }, "2026-12-04")!;
  assert.deepEqual([one.markers.length, one.markers[0]!.x, one.now, one.links.length], [1, 50, null, 0]);
  const two = journeyChart({ first: { day: "2026-12-01", conquered: 7 }, last: { day: "2026-12-02", conquered: 9 }, lastCoveredDay: "2026-12-02", now: { conquered: 9 }, sinceStart: { conquered: 2 }, changes: [ch("2026-12-02", 7, 9), ch("2026-12-01", null, 7)], gaps: [] }, "2026-12-02")!;
  assert.deepEqual([two.markers.map((m) => m.x), two.links.length], [[0, 100], 1]);
  assert.equal(journeyChart({ first: null, last: null, lastCoveredDay: null, now: { conquered: 0 }, sinceStart: null, changes: [], gaps: [] }, "2026-12-04"), null);
  assert.equal(axisDay("2026-12-03", 10), "03/12");
  assert.equal(axisDay("2026-12-03", 400), "dez/26");
});

test("evolução por observações: série longa — rótulos não colidem, marcadores só nas pontas", async () => {
  const { journeyChart } = await import("./pokedex-panel.ts");
  const days = Array.from({ length: 60 }, (_, i) => new Date(Date.UTC(2026, 0, 1 + i * 6)).toISOString().slice(0, 10));
  const changes = days.map((d, i) => ch(d, i === 0 ? null : i - 1, i));
  const c = journeyChart({ first: { day: days[0]!, conquered: 0 }, last: { day: days[59]!, conquered: 59 }, lastCoveredDay: days[59]!, now: { conquered: 60 }, sinceStart: { conquered: 60 }, changes, gaps: [] }, "2026-12-31")!;
  const labeled = c.markers.filter((m) => m.labeled).map((m) => m.x).sort((a, b) => a - b);
  for (let i = 1; i < labeled.length; i += 1) assert.ok(labeled[i]! - labeled[i - 1]! >= 10);
  assert.ok(labeled.length <= 10);
  assert.deepEqual(c.markers.filter((m) => m.dotted).length, 2);
});

test("trilha do treinador: estados, símbolos e seta por nível (1, 6 e 10) com os limiares canônicos", async () => {
  const { trainerPath } = await import("./pokedex-panel.ts");
  const { trainerJourney } = await import("../pokedex/trainer-levels.ts");
  const at = (n: number) => trainerJourney(n, 1025)!;
  const six = trainerPath(at(612).levels, at(612).current.level);
  assert.deepEqual(six.map((s) => s.state), ["done", "done", "done", "done", "done", "current", "next", "future", "future", "future"]);
  assert.deepEqual(six.map((s) => s.symbol), ["medal", "medal", "medal", "star", "star", "star", "trophy", "trophy", "trophy", "crown"]);
  assert.deepEqual([six[5]!.align, six[5]!.at, six[6]!.at], ["center", 513, 615]);
  assert.equal(at(612).next?.remaining, 3);
  assert.equal(at(612).withinPercent, 97, "barra = avanço dentro do nível: (612−513)/(615−513)");
  const one = trainerPath(at(0).levels, at(0).current.level);
  assert.deepEqual([one[0]!.state, one[0]!.align, one[1]!.state], ["current", "start", "next"]);
  const ten = trainerPath(at(1025).levels, at(1025).current.level);
  assert.deepEqual([ten[9]!.state, ten[9]!.align, ten.filter((s) => s.state === "next").length], ["current", "end", 0]);
  assert.equal(at(1024).current.level, 9, "Lendário só com todas as espécies");
});
