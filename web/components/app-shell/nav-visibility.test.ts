// CI-03c-2a (AUDIT-CORRECTION-01) — visibilidade do menu para moderadores sem administração.
// Executar: node --experimental-strip-types --test components/app-shell/nav-visibility.test.ts (a partir de web/)

import assert from "node:assert/strict";
import { test } from "node:test";
import { type VisibilityChild, type VisibilitySection, visibleChildren, visibleSections } from "./nav-visibility.ts";

type S = VisibilitySection<VisibilityChild & { label: string }> & { id: string; href: string };
const usuarios: S = {
  id: "usuarios",
  href: "/usuarios",
  adminOnly: true,
  children: [
    { href: "/usuarios", label: "Lista de usuários" },
    { href: "/usuarios/moderacao", label: "Moderação da Rede", moderatorOnly: true },
  ],
};
const catalogo: S = { id: "catalogo", href: "/catalogo", adminOnly: true, children: [{ href: "/catalogo", label: "Visão" }] };
const conexao: S = { id: "conexao", href: "/conexao-inteligente", networkOnly: true, children: [{ href: "/conexao-inteligente", label: "Op." }] };
const overview: S = { id: "overview", href: "/" };
const all: S[] = [overview, usuarios, catalogo, conexao];
const ids = (xs: { id: string }[]) => xs.map((x) => x.id);
const hrefs = (xs: { href: string }[]) => xs.map((x) => x.href);

test("usuário comum não vê nada administrativo nem de moderação", () => {
  assert.deepEqual(ids(visibleSections(all, false, false, false)), ["overview"]);
  assert.deepEqual(visibleChildren(usuarios, false, false), []);
});

test("moderador sem administração vê só Moderação da Rede, entrando direto nela", () => {
  const s = visibleSections(all, false, false, true);
  assert.deepEqual(ids(s), ["overview", "usuarios"]);
  const mod = s[1];
  assert.ok(mod);
  assert.equal(mod.entryHref, "/usuarios/moderacao");
  assert.deepEqual(hrefs(visibleChildren(mod, false, true)), ["/usuarios/moderacao"]);
  assert.equal(usuarios.hasOwnProperty("entryHref"), false); // a configuração original não é alterada
});

test("administrador sem papel de moderação não vê o item de moderação", () => {
  assert.deepEqual(ids(visibleSections(all, true, false, false)), ["overview", "usuarios", "catalogo"]);
  assert.deepEqual(hrefs(visibleChildren(usuarios, true, false)), ["/usuarios"]);
});

test("administrador e moderador vê os dois itens; regra de Rede independe", () => {
  assert.deepEqual(hrefs(visibleChildren(usuarios, true, true)), ["/usuarios", "/usuarios/moderacao"]);
  assert.deepEqual(ids(visibleSections(all, false, true, true)), ["overview", "usuarios", "conexao"]);
});
