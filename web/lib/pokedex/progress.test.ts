import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import type { GenerationOption } from "../colecoes/pokedex.ts";
import {
  type GenerationProgress,
  buildProgress,
  milestoneText,
  myPokedexProgressHref,
  nextMilestone,
  previewTruncated,
  readyByGeneration,
  recommend,
  recommendationText,
} from "./progress.ts";

/**
 * Pokédex P8-A — regras de "Meu progresso". Os números de exemplo reproduzem a forma da
 * coleção real (nove gerações, I–IV adiantadas, V–IX com cartas livres), sem depender deles.
 */

function option(code: string, ordinal: number, first: number, last: number, satisfied: number, selected = true): GenerationOption {
  return { code, ordinal, name: code, region: `R${ordinal}`, speciesCount: last - first + 1, firstNumber: first, lastNumber: last, selected, satisfied };
}

const OPTIONS: GenerationOption[] = [
  option("GENERATION_I", 1, 1, 151, 107),
  option("GENERATION_II", 2, 152, 251, 71),
  option("GENERATION_III", 3, 252, 386, 94),
  option("GENERATION_IV", 4, 387, 493, 69),
  option("GENERATION_V", 5, 494, 649, 3),
  option("GENERATION_VI", 6, 650, 721, 0),
  option("GENERATION_VII", 7, 722, 809, 1),
  option("GENERATION_VIII", 8, 810, 905, 0),
  option("GENERATION_IX", 9, 906, 1025, 0),
];
const READY = new Map([
  ["GENERATION_V", 41],
  ["GENERATION_VI", 58],
  ["GENERATION_VII", 36],
  ["GENERATION_VIII", 32],
  ["GENERATION_IX", 41],
]);

const model = buildProgress({ total: 1025, owned: 345, options: OPTIONS, readyByCode: READY, readyTotal: 208 });

test("rota própria do progresso por coleção (P8-04)", () => {
  assert.equal(myPokedexProgressHref("ABCDEF00-0000-0000-0000-000000000000"), "/pokedex/meu-progresso/abcdef00-0000-0000-0000-000000000000");
});

test("prontos por geração a partir dos números nacionais da 5211 (faixa da geração)", () => {
  const counts = readyByGeneration([494, 649, 650, 721, 722, 1025, 2000], OPTIONS);
  assert.equal(counts.get("GENERATION_V"), 2);
  assert.equal(counts.get("GENERATION_VI"), 2);
  assert.equal(counts.get("GENERATION_VII"), 1);
  assert.equal(counts.get("GENERATION_IX"), 1);
  assert.equal(counts.get("GENERATION_I"), 0);
  // Número fora de qualquer geração do escopo não é contado em lugar nenhum.
  assert.equal([...counts.values()].reduce((a, b) => a + b, 0), 6);
});

test("leitura única só vale inteira; acima do teto relê por geração", () => {
  assert.equal(previewTruncated(208, 208), false);
  assert.equal(previewTruncated(612, 500), true);
});

test("conquistado e possível ficam separados; possível = conquistado + prontos", () => {
  assert.equal(model.owned, 345);
  assert.equal(model.ready, 208);
  assert.equal(model.potentialOwned, 553);
  assert.equal(model.percent, 33);
  assert.equal(model.potentialPercent, 53);
  assert.equal(model.complete, false);
});

test("prontos nunca passam do que falta (nem no total, nem na geração)", () => {
  const capped = buildProgress({
    total: 10,
    owned: 8,
    options: [option("GENERATION_I", 1, 1, 10, 8)],
    readyByCode: new Map([["GENERATION_I", 5]]),
    readyTotal: 5,
  });
  assert.equal(capped.ready, 2);
  assert.equal(capped.generations[0]?.ready, 2);
});

test("só gerações do escopo entram (fora do escopo nunca aparecem nem contam)", () => {
  const scoped = buildProgress({
    total: 251,
    owned: 120,
    options: [option("GENERATION_I", 1, 1, 151, 100), option("GENERATION_II", 2, 152, 251, 20), option("GENERATION_III", 3, 252, 386, 0, false)],
    readyByCode: new Map([["GENERATION_III", 99]]),
    readyTotal: 0,
  });
  assert.deepEqual(
    scoped.generations.map((g) => g.code),
    ["GENERATION_I", "GENERATION_II"],
  );
  assert.equal(scoped.opportunities.length, 0);
});

test("marcos 25/50/75/100: o próximo acima do atual, quantos faltam e se o acervo alcança", () => {
  assert.deepEqual(nextMilestone(345, 1025, 208), { percent: 50, needed: 168, reachableWithReady: true });
  assert.deepEqual(nextMilestone(345, 1025, 100), { percent: 50, needed: 168, reachableWithReady: false });
  assert.deepEqual(nextMilestone(0, 151, 0), { percent: 25, needed: 38, reachableWithReady: false });
  assert.deepEqual(nextMilestone(150, 151, 1), { percent: 100, needed: 1, reachableWithReady: true });
  // 75% exato já conta como alcançado (mesma regra do percentual do cabeçalho).
  assert.equal(nextMilestone(75, 100, 0)?.percent, 100);
  assert.equal(nextMilestone(151, 151, 0), null);
  assert.equal(nextMilestone(0, 0, 0), null);
  assert.match(milestoneText({ percent: 50, needed: 168, reachableWithReady: true }), /Faltam 168 Pokémon para chegar a 50%\. Seu acervo já tem cartas para isso\./);
  assert.match(milestoneText({ percent: 100, needed: 1, reachableWithReady: false }), /^Faltam 1 Pokémon para completar a coleção\.$/);
});

test("oportunidades: só gerações com prontos, mais perto de completar com o acervo primeiro", () => {
  assert.deepEqual(
    model.opportunities.map((g) => g.code),
    ["GENERATION_VI", "GENERATION_VII", "GENERATION_IX", "GENERATION_VIII", "GENERATION_V"],
  );
  assert.deepEqual(
    model.withoutReady.map((g) => g.code),
    ["GENERATION_I", "GENERATION_II", "GENERATION_III", "GENERATION_IV"],
  );
});

test("recomendação: avançar onde o acervo deixa mais perto de completar (real: Geração VI)", () => {
  assert.equal(model.recommendation.kind, "advance_with_ready");
  assert.equal(model.recommendation.kind === "advance_with_ready" && model.recommendation.generation.code, "GENERATION_VI");
  const text = recommendationText(model.recommendation);
  assert.equal(text.title, "Avançar na Geração VI · R6");
  assert.match(text.reason, /58 Pokémon prontos/);
  assert.match(text.reason, /de 0,0% para 80,\d%/);
  assert.doesNotMatch(text.reason, /mais perto de completar/);
});

function gen(code: string, ordinal: number, total: number, owned: number, ready: number): GenerationProgress {
  const missing = total - owned;
  return {
    code,
    ordinal,
    title: code,
    region: null,
    firstNumber: 1,
    lastNumber: total,
    total,
    owned,
    ready,
    missing,
    complete: missing === 0,
    percent: 0,
    potentialPercent: 0,
  };
}

test("recomendação: geração que o acervo completa inteira vem primeiro (a de menos faltantes)", () => {
  const r = recommend([gen("A", 1, 100, 10, 80), gen("B", 2, 100, 95, 5), gen("C", 3, 100, 90, 10)]);
  assert.equal(r.kind, "complete_with_ready");
  assert.equal(r.kind === "complete_with_ready" && r.generation.code, "B");
});

test("recomendação: sem prontos, a geração incompleta mais perto de completar", () => {
  const r = recommend([gen("A", 1, 100, 60, 0), gen("B", 2, 50, 45, 0), gen("C", 3, 10, 10, 0)]);
  assert.equal(r.kind, "closest_missing");
  assert.equal(r.kind === "closest_missing" && r.generation.code, "B");
  assert.match(recommendationText(r).reason, /não tem cartas livres/);
});

test("recomendação: geração completa nunca é recomendada; tudo completo → celebra; escopo vazio", () => {
  const done = recommend([gen("A", 1, 10, 10, 0), gen("B", 2, 10, 10, 0)]);
  assert.equal(done.kind, "all_complete");
  assert.equal(recommend([]).kind, "empty_scope");
  const mixed = recommend([gen("A", 1, 10, 10, 0), gen("B", 2, 10, 3, 2)]);
  assert.equal(mixed.kind === "advance_with_ready" && mixed.generation.code, "B");
});

test("recomendação é determinística: empate decide pela ordem nacional", () => {
  const a = recommend([gen("B", 2, 100, 50, 10), gen("A", 1, 100, 50, 10)]);
  const b = recommend([gen("A", 1, 100, 50, 10), gen("B", 2, 100, 50, 10)]);
  assert.equal(a.kind === "advance_with_ready" && a.generation.code, "A");
  assert.equal(b.kind === "advance_with_ready" && b.generation.code, "A");
});

test("nenhuma pontuação, recompensa ou ranking nos textos", () => {
  const texts = [model.recommendation, recommend([gen("A", 1, 10, 9, 1)]), recommend([gen("A", 1, 10, 5, 0)])]
    .map((r) => Object.values(recommendationText(r)).join(" "))
    .join(" ");
  assert.doesNotMatch(texts, /pontos|ranking|recompensa|nível|XP|medalha/i);
});

// --- Estrutura: mesma fonte do lote, titular apenas, sem SQL novo ---
const queries = readFileSync(new URL("./progress-queries.ts", import.meta.url), "utf8");
const page = readFileSync(new URL("../../app/pokedex/meu-progresso/[id]/page.tsx", import.meta.url), "utf8");
const entry = readFileSync(new URL("../../app/pokedex/meu-progresso/page.tsx", import.meta.url), "utf8");
const view = readFileSync(new URL("../../components/pokedex/progress/my-progress-view.tsx", import.meta.url), "utf8");

test("prontos vêm da MESMA função do 'Completar com o acervo' (5211) e do mesmo parser", () => {
  assert.match(queries, /rpc\("get_my_pokedex_bulk_link_preview"/);
  assert.match(queries, /parseBulkPreview\(data\)/);
  // Nenhuma outra RPC nesta leitura (nada de cálculo paralelo).
  assert.equal((queries.match(/\.rpc\(/g) ?? []).length, 1);
});

test("cada geração abre o lote existente já filtrado por ela", () => {
  // P8-UX: a próxima conquista (recomendação) abre o MESMO lote, filtrado pela geração; é a única
  // ação de conquista da página — cada geração leva ao detalhe da P8-B (onde o lote por geração existe).
  const next = view.slice(view.indexOf("function NextConquest"), view.indexOf("function Skyline"));
  const sky = view.slice(view.indexOf("function Skyline"));
  assert.match(next, /const generation = "generation" in recommendation \? recommendation\.generation : null;/);
  assert.match(next, /<PokedexBulkLauncher[\s\S]*?generation=\{generation\.code\}/);
  assert.equal((view.match(/<PokedexBulkLauncher/g) ?? []).length, 1);
  assert.match(sky, /href=\{generationHref\(g\)\}/);
});

test("só o titular: R1 decide; não titular/participante → 404; entrada só com coleções próprias", () => {
  assert.match(page, /getMyCollection\(supabase, collectionId\)/);
  assert.match(page, /if \(!summary \|\| !isPokedexCollection\(summary\)\) notFound\(\);/);
  assert.doesNotMatch(page, /SharedCollectionScreen|get_shared_/);
  assert.match(entry, /accessiblePokedexCollections\(owned, \[\]\)/);
});

test("falha ao ler o acervo nunca vira '0 prontos'", () => {
  assert.match(page, /readyState=\{!archived && \(options === null \|\| ready === null\) \? "failed" : "ok"\}/);
  assert.match(view, /readyState === "failed"/);
  // P8-UX: sem saber os prontos, a oportunidade vira aviso e nenhum número de prontos aparece.
  assert.match(view, /const readyKnown = readyState === "ok" && !archived;/);
  assert.match(view, /<ProgressHeader collectionId=\{collectionId\} model=\{model\} showReady=\{readyKnown\}/);
  assert.match(view, /<Skyline model=\{model\} summary=\{summary\} showReady=\{readyKnown\}/);
});
