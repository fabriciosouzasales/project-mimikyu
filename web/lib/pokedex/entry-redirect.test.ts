import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

/**
 * INC-P8-P9-01 — tela preta em "Meu progresso" e "Minha coleção".
 *
 * As duas entradas ficam sob `loading.tsx`. Um `redirect()` do servidor ali acontece depois do
 * esqueleto já enviado; no navegador a fronteira de redirect do Next não renderiza nada até a rota
 * de destino responder e, como o AppShell está dentro da página, a tela inteira some (medido:
 * ~0,7–1,4 s em navegação pelo menu, mais com compilação a frio). A entrada passa a mostrar o
 * esqueleto e trocar a URL no cliente (`EntryRedirect`, `router.replace`).
 */
const read = (path: string) => readFileSync(new URL(path, import.meta.url), "utf8");

test("entradas com uma só coleção não usam redirect() do servidor; mostram o esqueleto e trocam a URL", () => {
  for (const [file, loading] of [
    ["../../app/pokedex/meu-progresso/page.tsx", "MeuProgressoLoading"],
    ["../../app/pokedex/minha-colecao/page.tsx", "MinhaColecaoLoading"],
  ] as const) {
    const src = read(file);
    assert.doesNotMatch(src, /entry\.kind === "single"\) redirect\(/, `${file}: redirect() do servidor na entrada`);
    assert.match(src, new RegExp(`<EntryRedirect href=\\{[^}]+\\}>\\s*<${loading} />\\s*</EntryRedirect>`), `${file}: esqueleto durante a troca`);
  }
});

test("EntryRedirect substitui a URL (sem entrada nova no histórico) e mantém o conteúdo visível", () => {
  const src = read("../../components/pokedex/entry-redirect.tsx");
  assert.match(src, /^"use client";/);
  assert.match(src, /router\.replace\(href\)/);
  assert.doesNotMatch(src, /router\.push\(/);
  assert.match(src, /return <>\{children\}<\/>;/);
});
