import assert from "node:assert/strict";
import { test } from "node:test";
import {
  SPECIES_INVENTORY_BATCH,
  SPECIES_INVENTORY_FIRST_PAGE,
  appendSpeciesInventory,
  cardSpeciesHref,
  inventoryBalance,
  inventoryHeadline,
  itemAvailability,
  nextBatchSize,
  parseCardVariantSpecies,
  parseSpeciesInventoryPage,
  progressText,
  speciesItemHref,
  speciesLinkLabel,
  startSpeciesInventory,
  validLoadMoreInput,
} from "./species-inventory.ts";

// Dados SIMULADOS no formato da 5403 (não são linhas do LIVE).
const TOTALS = { items_total: 39, copies_sum: 96, free_sum: 58, allocated_sum: 38 };

function uuid(n: number): string {
  return `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
}

function row(n: number, extra: Record<string, unknown> = {}) {
  return {
    card_variant_id: uuid(n),
    language_code: "pt-BR",
    language_name: "Português",
    card_name: "Pikachu",
    collector_number: String(n),
    collector_total: 165,
    card_set_code: "sv3pt5",
    card_set_name: "151",
    is_default_variant: true,
    variant_label: "Normal",
    image_path: "sv3pt5/pt-BR/025.webp",
    variant_type_code: "NORMAL",
    rarity_code: "COMMON",
    copies_total: 2,
    copies_free: 1,
    copies_allocated: 1,
    last_added_at: "2026-12-01T00:00:00Z",
    ...TOTALS,
    ...extra,
  };
}

function rows(from: number, count: number, extra: Record<string, unknown> = {}) {
  return Array.from({ length: count }, (_, i) => row(from + i, extra));
}

test("parse: página válida, totais da espécie e contagens por item", () => {
  const page = parseSpeciesInventoryPage(rows(1, 3));
  assert.ok(page);
  assert.equal(page.items.length, 3);
  assert.deepEqual(page.totals, { items: 39, copies: 96, free: 58, allocated: 38 });
  assert.equal(page.items[0]!.copiesFree + page.items[0]!.copiesAllocated, page.items[0]!.copiesTotal);
});

test("parse: bigint como texto (PostgREST) é aceito", () => {
  const page = parseSpeciesInventoryPage([row(1, { items_total: "39", copies_sum: "96", free_sum: "58", allocated_sum: "38" })]);
  assert.equal(page?.totals?.copies, 96);
});

test("parse: página vazia = sem totais (a 5403 não devolve totais sem linhas)", () => {
  assert.deepEqual(parseSpeciesInventoryPage([]), { items: [], totals: null });
});

test("parse: qualquer linha fora do contrato invalida a página (nunca números que não fecham)", () => {
  assert.equal(parseSpeciesInventoryPage(null), null);
  assert.equal(parseSpeciesInventoryPage([row(1, { copies_free: 2 })]), null, "livre + alocado ≠ total");
  assert.equal(parseSpeciesInventoryPage([row(1, { free_sum: 57 })]), null, "totais que não fecham");
  assert.equal(parseSpeciesInventoryPage([row(1), row(2, { items_total: 40 })]), null, "totais diferentes entre linhas");
  assert.equal(parseSpeciesInventoryPage([row(1, { copies_total: -1, copies_free: -1, copies_allocated: 0 })]), null);
  assert.equal(parseSpeciesInventoryPage([row(1, { card_variant_id: "x" })]), null);
  assert.equal(parseSpeciesInventoryPage([row(1, { language_code: "pt_BR" })]), null);
  assert.equal(parseSpeciesInventoryPage(rows(1, 2, { items_total: 1, copies_sum: 2, free_sum: 1, allocated_sum: 1 })), null, "mais linhas que o total");
});

test("lista: primeira página de 12 preserva os totais; ausência real = null", () => {
  const list = startSpeciesInventory(parseSpeciesInventoryPage(rows(1, 12))!);
  assert.ok(list);
  assert.equal(list.items.length, SPECIES_INVENTORY_FIRST_PAGE);
  assert.equal(list.nextOffset, 12);
  assert.equal(list.done, false);
  assert.equal(startSpeciesInventory({ items: [], totals: null }), null);
});

test("lista: poucos itens = fim natural já na primeira página", () => {
  const list = startSpeciesInventory(parseSpeciesInventoryPage(rows(1, 3, { items_total: 3, copies_sum: 6, free_sum: 3, allocated_sum: 3 }))!);
  assert.equal(list?.done, true);
});

test("expansão: lotes sem duplicar, totais preservados, fim natural em 39", () => {
  let list = startSpeciesInventory(parseSpeciesInventoryPage(rows(1, 12))!)!;
  assert.equal(nextBatchSize(list), SPECIES_INVENTORY_BATCH);
  list = appendSpeciesInventory(list, parseSpeciesInventoryPage(rows(13, 24))!, 24);
  assert.equal(list.items.length, 36);
  assert.equal(list.done, false);
  assert.equal(nextBatchSize(list), 3, "último lote só pede o que falta");
  list = appendSpeciesInventory(list, parseSpeciesInventoryPage(rows(37, 3))!, 3);
  assert.equal(list.items.length, 39);
  assert.equal(list.done, true);
  assert.equal(list.changed, false);
  assert.equal(new Set(list.items.map((i) => i.cardVariantId)).size, 39);
  assert.deepEqual(list.totals, { items: 39, copies: 96, free: 58, allocated: 38 });
});

test("expansão: página vazia antes do fim não zera totais e sinaliza mudança", () => {
  const list = startSpeciesInventory(parseSpeciesInventoryPage(rows(1, 12))!)!;
  const next = appendSpeciesInventory(list, { items: [], totals: null }, 24);
  assert.equal(next.items.length, 12);
  assert.deepEqual(next.totals, list.totals);
  assert.equal(next.done, true);
  assert.equal(next.changed, true);
});

test("expansão: item repetido (inclusão no meio) é descartado e sinaliza mudança", () => {
  const list = startSpeciesInventory(parseSpeciesInventoryPage(rows(1, 12))!)!;
  const next = appendSpeciesInventory(list, parseSpeciesInventoryPage([row(12), ...rows(13, 23)])!, 24);
  assert.equal(next.items.length, 35);
  assert.equal(next.nextOffset, 36, "o deslocamento segue a posição lida, não a quantidade exibida");
  assert.equal(next.changed, true);
});

test("expansão: totais diferentes entre páginas sinalizam mudança sem trocar o resumo", () => {
  const list = startSpeciesInventory(parseSpeciesInventoryPage(rows(1, 12))!)!;
  const moved = parseSpeciesInventoryPage(rows(13, 24, { items_total: 40, copies_sum: 97, free_sum: 59, allocated_sum: 38 }))!;
  const next = appendSpeciesInventory(list, moved, 24);
  assert.equal(next.changed, true);
  assert.equal(next.totals.items, 39);
});

test("entrada do 'Mostrar mais' só dentro dos limites da 5403", () => {
  assert.equal(validLoadMoreInput(25, 12, 24), true);
  assert.equal(validLoadMoreInput(25, 12, 61), false);
  assert.equal(validLoadMoreInput(25, 10001, 24), false);
  assert.equal(validLoadMoreInput(0, 0, 12), false);
  assert.equal(validLoadMoreInput("25", 0, 12), false);
  assert.equal(validLoadMoreInput(25, 1.5, 12), false);
});

test("texto: resumo, saldo, disponibilidade e progresso", () => {
  assert.equal(inventoryHeadline({ items: 39, copies: 96, free: 58, allocated: 38 }), "39 cartas diferentes · 96 exemplares");
  assert.equal(inventoryHeadline({ items: 1, copies: 1, free: 1, allocated: 0 }), "1 carta diferente · 1 exemplar");
  assert.equal(inventoryBalance({ free: 58, allocated: 38 }), "58 livres · 38 alocados");
  assert.equal(inventoryBalance({ free: 1, allocated: 1 }), "1 livre · 1 alocado");
  assert.equal(itemAvailability({ copiesTotal: 1, copiesFree: 1, copiesAllocated: 0 }), "Livre");
  assert.equal(itemAvailability({ copiesTotal: 3, copiesFree: 3, copiesAllocated: 0 }), "3 livres");
  assert.equal(itemAvailability({ copiesTotal: 1, copiesFree: 0, copiesAllocated: 1 }), "Alocado");
  assert.equal(itemAvailability({ copiesTotal: 3, copiesFree: 1, copiesAllocated: 2 }), "1 livre · 2 alocados");
  assert.equal(progressText(12, 39), "Mostrando 12 de 39 cartas");
});

test("navegação: detalhe existente do acervo com variante + idioma", () => {
  assert.equal(speciesItemHref({ cardVariantId: uuid(7), languageCode: "pt-BR" }), `/colecoes/acervo?carta=${uuid(7)}.pt-BR`);
});

test("5404: espécie reconhecida, sem correspondência e resposta fora do contrato", () => {
  assert.deepEqual(parseCardVariantSpecies([{ national_dex_number: 25, species_name: "Pikachu" }]), {
    species: { nationalNumber: 25, speciesName: "Pikachu" },
  });
  assert.deepEqual(parseCardVariantSpecies([]), { species: null });
  assert.equal(parseCardVariantSpecies(null), null);
  assert.equal(parseCardVariantSpecies([{ national_dex_number: 25, species_name: "Pikachu" }, { national_dex_number: 26, species_name: "Raichu" }]), null);
  assert.equal(parseCardVariantSpecies([{ national_dex_number: 0, species_name: "X" }]), null);
  assert.equal(parseCardVariantSpecies([{ national_dex_number: 25, species_name: "" }]), null);
  assert.equal(speciesLinkLabel({ nationalNumber: 25, speciesName: "Pikachu" }), "#025 Pikachu");
  assert.equal(speciesLinkLabel({ nationalNumber: 1025, speciesName: "Pecharunt" }), "#1025 Pecharunt");
  assert.equal(cardSpeciesHref({ nationalNumber: 25, speciesName: "Pikachu" }), "/pokedex/25");
});
