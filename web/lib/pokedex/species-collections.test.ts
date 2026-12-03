import assert from "node:assert/strict";
import { test } from "node:test";
import type { PokedexPosition } from "../colecoes/pokedex.ts";
import {
  CONQUER_PARAM,
  copiesText,
  ownedPokedexCollections,
  parseConquerIntent,
  speciesPositionHref,
  speciesStateFromPosition,
  speciesStateText,
} from "./species-collections.ts";

function pos(state: PokedexPosition["state"], extra: Partial<PokedexPosition> = {}): PokedexPosition {
  return {
    positionId: "p",
    number: 25,
    speciesId: "s",
    speciesName: "Pikachu",
    generationCode: "GENERATION_I",
    artworkPath: null,
    isSatisfied: state === "OWNED",
    copiesInCollection: state === "OWNED" ? 1 : 0,
    copiesAvailable: 0,
    copiesElsewhere: 0,
    state,
    representative: null,
    ...extra,
  };
}

test("situação = acervo_state da 5204, sem classificação própria; conquista só por OWNED", () => {
  const rep = { cardName: "Pikachu", collectorNumber: "025", setCode: "SV1", imagePath: null };
  assert.deepEqual(speciesStateFromPosition({ position: pos("OWNED", { representative: rep }) }), { kind: "conquered", representative: rep, copiesInCollection: 1 });
  assert.deepEqual(speciesStateFromPosition({ position: pos("AVAILABLE", { copiesAvailable: 2 }) }), { kind: "ready", free: 2 });
  assert.deepEqual(speciesStateFromPosition({ position: pos("ELSEWHERE", { copiesElsewhere: 3 }) }), { kind: "elsewhere", elsewhere: 3 });
  assert.deepEqual(speciesStateFromPosition({ position: pos("NOT_FOUND") }), { kind: "none" });
  // Exemplar na própria coleção sem vínculo não conquista: a 5204 diria NOT_FOUND/AVAILABLE, nunca OWNED.
  assert.equal(speciesStateFromPosition({ position: pos("NOT_FOUND", { copiesInCollection: 0 }) }).kind, "none");
});

test("fora do objetivo (leitura ok, sem posição) é diferente de falha de leitura", () => {
  assert.deepEqual(speciesStateFromPosition({ position: null }), { kind: "outside" });
  assert.deepEqual(speciesStateFromPosition(null), { kind: "error" });
});

test("só coleções Pokédex próprias: ativas primeiro, arquivadas depois, sem repetição", () => {
  const list = ownedPokedexCollections([
    { id: "a", name: "Arquivada", completionPolicy: "REFERENCE_POSITION", lifecycleStatus: "ARCHIVED" },
    { id: "s", name: "Set", completionPolicy: "SET_STANDARD", lifecycleStatus: "ACTIVE" },
    { id: "b", name: "Minha Pokédex", completionPolicy: "REFERENCE_POSITION", lifecycleStatus: "ACTIVE" },
    { id: "b", name: "Minha Pokédex", completionPolicy: "REFERENCE_POSITION", lifecycleStatus: "ACTIVE" },
  ]);
  assert.deepEqual(list, [
    { id: "b", name: "Minha Pokédex", archived: false },
    { id: "a", name: "Arquivada", archived: true },
  ]);
  assert.deepEqual(ownedPokedexCollections([]), []);
});

test("link da posição: navegação comum sem intenção; conquista com o sinal explícito", () => {
  assert.equal(speciesPositionHref("ABC", "GENERATION_I", 25, false), "/pokedex/minha-colecao/abc?geracao=GENERATION_I&n=25");
  assert.equal(speciesPositionHref("abc", "GENERATION_I", 25, true), `/pokedex/minha-colecao/abc?geracao=GENERATION_I&n=25&${CONQUER_PARAM}=1`);
  assert.equal(parseConquerIntent({ conquistar: "1" }), true);
  assert.equal(parseConquerIntent({ conquistar: ["1", "0"] }), true);
  assert.equal(parseConquerIntent({ conquistar: "true" }), false);
  assert.equal(parseConquerIntent({}), false);
});

test("textos: exemplares (físicos) com plural; fora do objetivo nomeia a geração", () => {
  assert.equal(copiesText(1), "1 exemplar");
  assert.equal(copiesText(1200), "1.200 exemplares");
  assert.equal(speciesStateText({ kind: "ready", free: 1 }, "Geração I"), "Pronta para conquistar: 1 exemplar livre no acervo");
  assert.equal(speciesStateText({ kind: "elsewhere", elsewhere: 2 }, "Geração I"), "Você tem 2 exemplares, mas todos estão em outras coleções");
  assert.equal(speciesStateText({ kind: "outside" }, "Geração IV"), "Fora do objetivo desta coleção (Geração IV não incluída)");
  assert.equal(speciesStateText({ kind: "conquered", representative: null, copiesInCollection: 1 }, ""), "Conquistada");
});
