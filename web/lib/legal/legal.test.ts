// CI-01B-3b — documentos legais publicados: leitor mínimo de Markdown e catálogo (trava dupla do site).
// Executar: node --experimental-strip-types --test lib/legal/legal.test.ts (a partir de web/)

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { LEGAL_CATALOG, approvedDocumentVersions, findBySlug, legalHref } from "./catalog.ts";
import { hasUnconfirmed, parseInline, parseMarkdown } from "./markdown.ts";

test("leitor: títulos, parágrafo, listas, citação, tabela, negrito e código", () => {
  const md = "# T\n\nPar **forte** e `cod`.\n\n- a\n- b\n\n1. um\n2. dois\n\n> **Declaro.**\n\n| A | B |\n|---|---|\n| 1 | **2** |\n";
  const b = parseMarkdown(md);
  assert.deepEqual(b.map((x) => x.kind), ["heading", "paragraph", "list", "list", "quote", "table"]);
  assert.deepEqual(parseInline("a **b** `c`").map((x) => x.kind), ["text", "strong", "text", "code"]);
  const t = b[5] as Extract<(typeof b)[number], { kind: "table" }>;
  assert.equal(t.rows.length, 1);
  assert.equal(t.rows[0]![1]![0]!.kind, "strong");
});

test("catálogo: documentos da Rede, endereços estáveis por versão (CI-OPEN-02: 2026-12.2 e WISHLIST_MATCHING)", () => {
  assert.deepEqual(LEGAL_CATALOG.map((e) => `${e.purpose}@${e.version}`), [
    "TERMS_OF_USE@2026-12", "PRIVACY_POLICY@2026-12", "AGE_DECLARATION@2026-12",
    "TERMS_OF_USE@2026-12.2", "PRIVACY_POLICY@2026-12.2", "WISHLIST_MATCHING@2026-12",
  ]);
  assert.equal(findBySlug(["rede", "termos", "2026-12.2"])?.file, "rede-termos-2026-12.2.md");
  assert.equal(findBySlug(["rede", "lista-de-desejos", "2026-12"])?.purpose, "WISHLIST_MATCHING");
  assert.equal(new Set(LEGAL_CATALOG.map((e) => e.slug.join("/"))).size, LEGAL_CATALOG.length);
  assert.equal(legalHref(LEGAL_CATALOG[1]!), "/legal/privacidade/2026-12");
  assert.equal(findBySlug(["rede", "termos", "2026-12"])?.purpose, "TERMS_OF_USE");
  assert.equal(findBySlug(["x"]), null);
});

test("trava do site: só versões com sha256 aprovado entram no registro", () => {
  assert.deepEqual(approvedDocumentVersions({}), { TERMS_OF_USE: {}, PRIVACY_POLICY: {}, AGE_DECLARATION: {}, WISHLIST_MATCHING: {} });
  const r = approvedDocumentVersions({ "rede-termos-2026-12.md": "a".repeat(64) });
  assert.deepEqual(r.TERMS_OF_USE, { "2026-12": "/legal/rede/termos/2026-12" });
  assert.deepEqual(r.PRIVACY_POLICY, {});
});

test("textos canônicos existem e são lidos sem erro; marcadores pendentes são detectáveis", () => {
  for (const e of LEGAL_CATALOG) {
    const src = readFileSync(new URL(`../../content/legal/${e.file}`, import.meta.url), "utf8");
    const blocks = parseMarkdown(src);
    assert.equal(blocks[0]!.kind, "heading", e.file);
    assert.ok(!/MINUTA|PENDENTE|RASCUNHO/.test(src), `${e.file}: sem MINUTA/PENDENTE/RASCUNHO`);
    if (e.version !== "2026-12" || e.purpose === "WISHLIST_MATCHING") {
      // Textos publicados junto com a abertura (CI-OPEN-02): nenhuma frase de "descoberta fechada".
      assert.ok(!/descoberta (está|ainda está) fechada|quando a descoberta for aberta/i.test(src), `${e.file}: coerente com a Rede aberta`);
    }
  }
  assert.equal(hasUnconfirmed("x [[CONFIRMAR: y]]"), true);
  assert.equal(hasUnconfirmed("x"), false);
});

test("registro gerado confere com o sha256 dos textos canônicos (bytes do arquivo)", async () => {
  const { createHash } = await import("node:crypto");
  const { PUBLISHED_LEGAL_SHA256 } = await import("./published.generated.ts");
  for (const e of LEGAL_CATALOG) {
    const raw = readFileSync(new URL(`../../content/legal/${e.file}`, import.meta.url));
    assert.equal(PUBLISHED_LEGAL_SHA256[e.file], createHash("sha256").update(raw).digest("hex"), e.file);
    assert.equal(hasUnconfirmed(raw.toString("utf8")), false, e.file);
  }
});
