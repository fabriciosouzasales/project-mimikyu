// Pokédex P7 — "Minha coleção" no módulo Pokédex (contrato P7-01 a P7-08).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { pokedexHref } from "../colecoes/pokedex.ts";
import { MY_POKEDEX_COLLECTION_PATH, accessiblePokedexCollections, myPokedexCollectionHref, myPokedexEntry } from "./my-collection.ts";

const read = (path: string) => readFileSync(new URL(`../../${path}`, import.meta.url), "utf8");
const A = "11111111-1111-4111-8111-111111111111";
const B = "22222222-2222-4222-8222-222222222222";
const C = "33333333-3333-4333-8333-333333333333";

test("P7-02: só coleções Pokédex ativas, próprias primeiro e depois as compartilhadas, sem duplicar", () => {
  const owned = [
    { id: A, completionPolicy: "REFERENCE_POSITION", lifecycleStatus: "ACTIVE" },
    { id: "x", completionPolicy: "STANDARD_SET", lifecycleStatus: "ACTIVE" },
    { id: "y", completionPolicy: "REFERENCE_POSITION", lifecycleStatus: "ARCHIVED" },
  ];
  const shared = [
    { collectionId: B, completionPolicy: "REFERENCE_POSITION", archived: false, role: "EDITOR" },
    { collectionId: C, completionPolicy: "REFERENCE_POSITION", archived: false, role: "VIEWER" },
    { collectionId: "z", completionPolicy: "MASTER_SET", archived: false, role: "VIEWER" },
    { collectionId: "w", completionPolicy: "REFERENCE_POSITION", archived: true, role: "VIEWER" },
    { collectionId: A, completionPolicy: "REFERENCE_POSITION", archived: false, role: "VIEWER" },
  ];
  assert.deepEqual(accessiblePokedexCollections(owned, shared), [
    { id: A, access: "OWNER" },
    { id: B, access: "EDITOR" },
    { id: C, access: "VIEWER" },
  ]);
});

test("P7-06/P7-07: nenhuma → vazio; uma → direto; várias → escolha", () => {
  assert.deepEqual(myPokedexEntry([]), { kind: "none" });
  assert.deepEqual(myPokedexEntry([{ id: A, access: "VIEWER" }]), { kind: "single", id: A });
  const many = myPokedexEntry([
    { id: A, access: "OWNER" },
    { id: B, access: "EDITOR" },
  ]);
  assert.equal(many.kind, "choose");
});

test("P7-03: endereço no módulo Pokédex; filtros e busca na mesma base; padrão da Collection intacto", () => {
  assert.equal(MY_POKEDEX_COLLECTION_PATH, "/pokedex/minha-colecao");
  assert.equal(myPokedexCollectionHref(A.toUpperCase()), `/pokedex/minha-colecao/${A}`);
  const base = myPokedexCollectionHref(A);
  assert.equal(pokedexHref(A, "faltam", "GENERATION_I", null, base), `${base}?ver=faltam&geracao=GENERATION_I`);
  assert.equal(pokedexHref(A, "todas", null, 25, base), `${base}?n=25`);
  assert.equal(pokedexHref(A, "tenho", null), `/colecoes/colecoes/${A}?ver=tenho`);
});

test("P7-04/P7-05: sem segunda implementação — as mesmas telas da Collection, acesso decidido pelo banco", () => {
  const item = read("app/pokedex/minha-colecao/[id]/page.tsx");
  assert.match(item, /<PokedexCollectionScreen/);
  assert.match(item, /<SharedCollectionScreen/);
  assert.match(item, /getMyCollection\(supabase, collectionId\)/, "titular decidido pela R1");
  assert.match(item, /requirePolicy="REFERENCE_POSITION"/);
  assert.doesNotMatch(item, /\.rpc\(|service_role/, "nenhuma leitura nova nem privilégio");
  const owner = read("app/colecoes/colecoes/[id]/page.tsx");
  assert.match(owner, /<PokedexCollectionScreen collectionId=\{collectionId\} summary=\{summary\} binder=\{binder\} query=\{query\} userId=\{user\.id\} \/>/);
  const shared = read("app/colecoes/compartilhada/[id]/page.tsx");
  assert.match(shared, /<SharedCollectionScreen collectionId=\{id\.toLowerCase\(\)\} query=\{query\} icon=\{Users\} \/>/);
  const sharedScreen = read("components/colecoes/sharing/shared-collection-screen.tsx");
  assert.match(sharedScreen, /if \(collection\?\.access === "OWNER"\) redirect\(ownerHref \?\? collectionHref\(collectionId\)\);/);
  assert.match(sharedScreen, /if \(!collection \|\| collection\.access !== "VIEWER"\)/, "participação decidida pela 5312, como antes");
  const entry = read("app/pokedex/minha-colecao/page.tsx");
  assert.match(entry, /readMyPokedexSources\(supabase\)/);
  assert.match(entry, /kind="pokedex"/, "criação reaproveitada, já no tipo Pokédex");
  const queries = read("lib/pokedex/my-collection-queries.ts");
  assert.match(queries, /getMyCollections\(supabase, 1\)/);
  assert.match(queries, /getCollectionsSharedWithMe\(supabase\)/);
});

test("P7-01: entrada no menu do módulo e no cabeçalho da Pokédex Nacional", () => {
  const nav = read("components/app-shell/nav-config.ts");
  assert.match(nav, /href: "\/pokedex\/minha-colecao", label: "Minha coleção", section: "Minha Pokédex"/);
  const national = read("components/pokedex/pokedex-national-view.tsx");
  assert.match(national, /<Link href=\{MY_POKEDEX_COLLECTION_PATH\} className=\{styles\.myCollectionLink\}>/);
});
