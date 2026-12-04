// DASH-V1-02 — "Valor do acervo" da Visão geral: uma leitura, duas projeções idênticas às dos
// relatórios homologados R1-C (Valor estimado total) e R1-F (Top 10 cartas mais valiosas).
// Executar: node --experimental-strip-types --test lib/dashboard/value-showcase.test.ts (a partir de web/)

import assert from "node:assert/strict";
import { test } from "node:test";
import { getAcervoValueReport } from "../reports/acervo-set-inventory-queries.ts";
import { getTopCardsReport } from "../reports/top-cards-queries.ts";
import { SHOWCASE_LIMIT, readValueShowcase, showcaseIdentity, showcaseLines } from "./value-showcase.ts";

const NOW = Date.parse("2026-12-03T12:00:00Z");
const uuid = (i: number) => `00000000-0000-4000-8000-${i.toString(16).padStart(12, "0")}`;

type Call = { fn: string; args: Record<string, unknown> };
function fakeClient(groups: number, calls: Call[], options: { failPricesFor?: string; failItems?: boolean } = {}) {
  const rows = Array.from({ length: groups }, (_, i) => ({
    card_variant_id: uuid(1 + (i % 120)),
    language_code: i < 120 ? "en" : "pt-BR",
    language_name: i < 120 ? "Inglês" : "Português",
    card_name: `Carta ${i}`,
    collector_number: String(i + 1),
    collector_total: 999,
    card_set_code: "sv1",
    card_set_name: "Escarlate e Violeta",
    is_default_variant: true,
    variant_label: null,
    copies_count: 1 + (i % 3),
    image_path: `cards/${i}.webp`,
    total_count: groups,
  }));
  const copies = rows.reduce((sum, row) => sum + row.copies_count, 0);
  return {
    rpc: async (fn: string, args: Record<string, unknown> = {}) => {
      calls.push({ fn, args });
      if (fn === "get_my_inventory_summary") {
        return { data: [{ total_copies: copies, distinct_items: groups, distinct_sets: groups ? 1 : 0, duplicate_copies: copies - groups }], error: null };
      }
      if (fn === "get_my_inventory_items") {
        if (options.failItems) return { data: null, error: { code: "XX000" } };
        const offset = Number(args.p_offset);
        return { data: rows.slice(offset, offset + Number(args.p_limit)), error: null };
      }
      if (fn === "get_card_variants_pricing_summary") {
        const ids = args.p_card_variant_ids as string[];
        if (options.failPricesFor && ids.includes(options.failPricesFor)) return { data: null, error: { code: "42501" } };
        return {
          data: ids.map((id, k) => ({
            card_variant_id: id,
            has_pricing: Number.parseInt(id.slice(-4), 16) % 17 !== 0, // algumas sem cotação
            brl_amount: Number.parseInt(id.slice(-4), 16) * 1.37,
            price_basis: k % 5 === 0 ? "CARD_FALLBACK" : "VARIANT",
            price_origin: "AUTOMATIC",
            fx_status: "CONVERTED",
            observed_at: "2026-11-01T00:00:00Z",
          })),
          error: null,
        };
      }
      return { data: null, error: { code: "PGRST202" } };
    },
  };
}

const img = (path: string) => `https://img/${path}`;

test("uma leitura: valor e Top idênticos aos relatórios R1-C e R1-F", async () => {
  const calls: Call[] = [];
  const showcase = await readValueShowcase(fakeClient(150, calls) as never, new Date(NOW), img);
  const value = await getAcervoValueReport(fakeClient(150, []) as never, new Date(NOW));
  const top = await getTopCardsReport(fakeClient(150, []) as never, new Date(NOW), img);
  assert.ok(showcase && value.status === "ready" && top.status === "ready");
  assert.deepEqual(showcase.value, value.data.report);
  assert.deepEqual(showcase.top, top.data.report);
  // Uma única leitura do acervo e dos preços (os relatórios separados fariam duas).
  assert.equal(calls.filter((c) => c.fn === "get_my_inventory_summary").length, 1);
  assert.equal(calls.filter((c) => c.fn === "get_card_variants_pricing_summary").length, 2);
  // Somente leitura e sem identificar o titular.
  assert.deepEqual([...new Set(calls.map((c) => c.fn))].sort(), ["get_card_variants_pricing_summary", "get_my_inventory_items", "get_my_inventory_summary"]);
  assert.ok(calls.every((c) => Object.keys(c.args).every((key) => !/user|owner|profile/i.test(key))));
});

test("vitrine: as 3 primeiras posições do Top 10, na mesma ordem, com imagem e identificação curta", async () => {
  const showcase = await readValueShowcase(fakeClient(150, []) as never, new Date(NOW), img);
  assert.ok(showcase);
  const lines = showcaseLines(showcase.top);
  assert.equal(SHOWCASE_LIMIT, 3);
  assert.equal(lines.length, 3);
  assert.deepEqual(lines, showcase.top.lines.slice(0, 3));
  assert.deepEqual(lines.map((l) => l.rank), [1, 2, 3]);
  assert.ok(lines[0]!.unitBrl >= lines[1]!.unitBrl && lines[1]!.unitBrl >= lines[2]!.unitBrl);
  assert.match(lines[0]!.imageUrl ?? "", /^https:\/\/img\/cards\//);
  assert.equal(showcaseIdentity({ cardSetCode: "cel", cardSetName: "Celebrações", collectorNumber: "4", collectorTotal: 25 }), "CEL · 4/25");
  assert.equal(showcaseIdentity({ cardSetCode: "sv1", cardSetName: "x", collectorNumber: "SV001", collectorTotal: null }), "SV1 · SV001");
  assert.equal(showcaseIdentity({ cardSetCode: "sv1", cardSetName: "x", collectorNumber: null, collectorTotal: null }), "SV1");
  // Menos de 3 cartas cotadas: mostra só as que existem (nada inventado).
  const small = await readValueShowcase(fakeClient(2, []) as never, new Date(NOW), img);
  assert.ok(small && showcaseLines(small.top).length <= 2);
});

test("falhas: acervo → null; preço parcial → valor indisponível (R1-C) e Top provisório (R1-F)", async () => {
  assert.equal(await readValueShowcase(fakeClient(10, [], { failItems: true }) as never), null);
  const partial = await readValueShowcase(fakeClient(150, [], { failPricesFor: uuid(101) }) as never, new Date(NOW));
  assert.ok(partial);
  assert.equal(partial.value, null); // nunca um total parcial
  assert.equal(partial.top.complete, false);
  assert.equal(partial.top.incompleteReason, "prices_unavailable");
  assert.ok(partial.top.lines.length > 0); // dados válidos preservados, sinalizados
  const value = await getAcervoValueReport(fakeClient(150, [], { failPricesFor: uuid(101) }) as never);
  assert.equal(value.status, "error"); // a mesma decisão do relatório
  const empty = await readValueShowcase(fakeClient(0, []) as never);
  assert.ok(empty);
  assert.equal(empty.top.lines.length, 0);
  assert.equal(empty.value?.totalCopies, 0);
});
