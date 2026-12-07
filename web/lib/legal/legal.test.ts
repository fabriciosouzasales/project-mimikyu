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

test("catálogo: três documentos da Rede, endereços estáveis por versão", () => {
  assert.deepEqual(LEGAL_CATALOG.map((e) => e.purpose), ["TERMS_OF_USE", "PRIVACY_POLICY", "AGE_DECLARATION"]);
  assert.equal(legalHref(LEGAL_CATALOG[1]!), "/legal/privacidade/2026-12");
  assert.equal(findBySlug(["rede", "termos", "2026-12"])?.purpose, "TERMS_OF_USE");
  assert.equal(findBySlug(["x"]), null);
});

test("trava do site: só versões com sha256 aprovado entram no registro", () => {
  assert.deepEqual(approvedDocumentVersions({}), { TERMS_OF_USE: {}, PRIVACY_POLICY: {}, AGE_DECLARATION: {} });
  const r = approvedDocumentVersions({ "rede-termos-2026-12.md": "a".repeat(64) });
  assert.deepEqual(r.TERMS_OF_USE, { "2026-12": "/legal/rede/termos/2026-12" });
  assert.deepEqual(r.PRIVACY_POLICY, {});
});

test("textos canônicos existem e são lidos sem erro; marcadores pendentes são detectáveis", () => {
  for (const e of LEGAL_CATALOG) {
    const src = readFileSync(new URL(`../../content/legal/${e.file}`, import.meta.url), "utf8");
    const blocks = parseMarkdown(src);
    assert.equal(blocks[0]!.kind, "heading", e.file);
    assert.ok(!/MINUTA|PENDENTE/.test(src), `${e.file}: sem MINUTA/PENDENTE`);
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
