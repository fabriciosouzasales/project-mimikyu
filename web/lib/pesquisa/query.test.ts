// BUG-CATALOG-SEARCH-01 — normalização do termo de busca de cartas.
// Executar: node --experimental-strip-types --test lib/pesquisa/query.test.ts (a partir de web/)

import assert from "node:assert/strict";
import { test } from "node:test";
import { normalizeCardSearchQuery as n } from "./query.ts";

test("número alfanumérico (Eevee SWSH095, SWSH Black Star Promos) em todas as formas digitadas", () => {
  for (const typed of ["SWSH095", "#SWSH095", "#SWSH095/307", "swsh095", "  #swsh095 / 307 ", "SWSH095/307", "# SWSH095"]) {
    assert.equal(n(typed), "SWSH095", typed);
  }
});

test("outros prefixos legítimos do Pokémon TCG", () => {
  assert.equal(n("tg05"), "TG05");
  assert.equal(n("#TG05/TG30"), "TG05"); // total também alfanumérico (Trainer Gallery)
  assert.equal(n("sv001"), "SV001");
  assert.equal(n("h1"), "H1");
});

test("regressão: números só com dígitos ficam como o banco já entende", () => {
  assert.equal(n("25"), "25");
  assert.equal(n("025"), "025");
  assert.equal(n("58/102"), "58/102");
  assert.equal(n("125/094"), "125/094");
  assert.equal(n("#58/102"), "58/102");
  assert.equal(n("095/307"), "095/307");
});

test("nome e código de Set preservados (o banco compara sem diferenciar maiúsculas)", () => {
  assert.equal(n("eevee"), "eevee");
  assert.equal(n("Mega Charizard X ex"), "Mega Charizard X ex");
  assert.equal(n("me2"), "ME2");
  assert.equal(n("Porygon2"), "PORYGON2");
  assert.equal(n("Mr. Mime"), "Mr. Mime");
  assert.equal(n("Farfetch'd"), "Farfetch'd");
  assert.equal(n(""), "");
  assert.equal(n("#"), "");
});
