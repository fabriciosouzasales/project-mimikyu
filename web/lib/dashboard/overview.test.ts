import assert from "node:assert/strict";
import { test } from "node:test";
import {
  type CollectionInput,
  DASHBOARD_PANELS,
  collectionsOverview,
  parseSetCode,
  firstName,
  greeting,
  missingText,
  panelHref,
  parsePanel,
  progressPercent,
  progressWidth,
  splitBrl,
} from "./overview.ts";

// Dados SIMULADOS no formato de `get_my_collections` (não são do LIVE).
function c(id: string, policy: string, satisfied: number, total: number, extra: Partial<CollectionInput> = {}): CollectionInput {
  return {
    id,
    name: `Coleção ${id}`,
    completionPolicy: policy,
    lifecycleStatus: "ACTIVE",
    totalPositions: total,
    satisfiedPositions: satisfied,
    isComplete: satisfied >= total && total > 0,
    cardSetCode: "SV1",
    ...extra,
  };
}

test("navegação: cinco painéis na ordem aprovada (DASH-02 + DASH-08); Visão geral é a home sem parâmetro", () => {
  assert.deepEqual(DASHBOARD_PANELS.map((p) => p.label), ["Visão geral", "Acervo", "Coleções", "Pokédex", "Valor"]);
  assert.equal(panelHref("visao-geral"), "/");
  assert.equal(panelHref("valor"), "/?painel=valor");
  assert.equal(parsePanel(undefined), "visao-geral");
  assert.equal(parsePanel("pokedex"), "pokedex");
  assert.equal(parsePanel("acervo"), "acervo", "DASH-08: Acervo é obrigatório na V1");
  assert.equal(parsePanel(["colecoes", "valor"]), "colecoes");
  assert.equal(parsePanel("conexoes"), "visao-geral", "Conexões não existe na V1 (DASH-04)");
  assert.ok(!DASHBOARD_PANELS.some((p) => /conex/i.test(p.label)));
});

test("coleções: completude de cada Set/Master Set ativo, ordem pelo código, destaque = incompleta com maior %", () => {
  const items = [
    c("a", "MASTER_SET", 380, 400, { cardSetCode: "me2" }), // 95%
    c("b", "STANDARD_SET", 6, 10, { cardSetCode: "ME10" }), // 60%
    c("c", "MASTER_SET", 50, 54, { cardSetCode: "me1" }), // 92,6%
    c("d", "STANDARD_SET", 100, 100, { cardSetCode: "me2.5" }), // completa: não concorre ao destaque
    c("e", "MASTER_SET", 1, 2, { lifecycleStatus: "ARCHIVED" }), // arquivada
    c("p", "REFERENCE_POSITION", 521, 1025), // Pokédex → indicador próprio
    c("l", "NONE", 0, 0), // livre, sem objetivo
  ];
  const o = collectionsOverview(items);
  assert.equal(o.active, 6);
  assert.equal(o.withObjective, 4);
  assert.equal(o.complete, 1);
  assert.deepEqual(o.completion.map((x) => x.label), ["ME10", "ME2.5", "ME2", "ME1"]); // mais recente primeiro
  assert.equal(o.closestId, "a"); // 95% > 92,6% > 60%; a completa não conta
  assert.deepEqual(o.completion.find((x) => x.id === "d") && { missing: 0, ratio: 1 }, { missing: 0, ratio: 1 });
  assert.deepEqual(o.pokedex.map((x) => x.id), ["p"]);
});

test("coleções: barras do Set mais recente para o mais antigo (numeração; principal antes do subconjunto)", () => {
  const codes = ["ME1", "ME5.5CC", "ME3", "ME6", "me2.5", "ME5", "ME2", "ME5.5", "ME4"];
  const o = collectionsOverview(codes.map((code, i) => c(String(i), "MASTER_SET", 1, 10, { cardSetCode: code })));
  assert.deepEqual(o.completion.map((x) => x.label), ["ME6", "ME5.5", "ME5.5CC", "ME5", "ME4", "ME3", "ME2.5", "ME2", "ME1"]);
  assert.deepEqual(parseSetCode("ME5.5CC"), { prefix: "ME", number: 5.5, suffix: "CC" });
  assert.equal(parseSetCode("PROMO"), null);
  const odd = collectionsOverview([c("x", "STANDARD_SET", 1, 10, { cardSetCode: null }), c("y", "STANDARD_SET", 1, 10, { cardSetCode: "ME1" })]);
  assert.deepEqual(odd.completion.map((x) => x.id), ["y", "x"]); // sem código no padrão: no fim
});

test("coleções: mesmo código em Set e Master Set ganha sufixo; empate no % → menos faltantes; vazio", () => {
  const o = collectionsOverview([
    c("s", "STANDARD_SET", 9, 10, { cardSetCode: "ME1" }), // 90%, faltam 1
    c("m", "MASTER_SET", 18, 20, { cardSetCode: "ME1" }), // 90%, faltam 2
  ]);
  assert.deepEqual(o.completion.map((x) => x.label), ["ME1", "ME1 M"]);
  assert.equal(o.closestId, "s");
  const none = collectionsOverview([c("l", "NONE", 0, 0)]);
  assert.deepEqual([none.completion, none.closestId], [[], null]);
  assert.equal(collectionsOverview([c("d", "STANDARD_SET", 10, 10)]).closestId, null); // todas completas
});

test("texto: percentual truncado, nunca 100% incompleto; faltantes; barra", () => {
  assert.equal(progressPercent(521, 1025), "50,8%");
  assert.equal(progressPercent(999, 1000), "99,9%");
  assert.equal(progressPercent(10, 10), "100%");
  assert.equal(progressPercent(0, 0), "—");
  assert.equal(progressWidth(1, 4), 25);
  assert.equal(missingText(1), "Falta 1 carta");
  assert.equal(missingText(1200), "Faltam 1.200 cartas");
});

test("saudação em Brasília e primeiro nome", () => {
  assert.equal(greeting(new Date("2026-12-03T12:00:00Z")), "Bom dia"); // 09h BRT
  assert.equal(greeting(new Date("2026-12-03T18:00:00Z")), "Boa tarde"); // 15h BRT
  assert.equal(greeting(new Date("2026-12-04T01:00:00Z")), "Boa noite"); // 22h BRT
  assert.equal(firstName("Fabrício Sales", "fabricio"), "Fabrício");
  assert.equal(firstName(" ", "fabricio"), "fabricio");
  assert.equal(firstName(null, null), null);
});

test("valor herói: centavos separados para atenuar", () => {
  assert.deepEqual(splitBrl("R$ 12.345,67"), { main: "R$ 12.345", cents: ",67" });
  assert.deepEqual(splitBrl("—"), { main: "—", cents: "" });
});
