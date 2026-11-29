/**
 * Pokédex P7 — "Minha coleção" no módulo Pokédex (2026-11-29, contrato P7-01 a P7-08).
 *
 * Regras puras: quais coleções Pokédex a pessoa pode abrir aqui e o que a entrada faz. A coleção
 * em si é a MESMA da Collection (PKX-01/02/03): mesmas leituras, mesma tela, mesmas permissões,
 * decididas no banco. Este módulo só escolhe o caminho.
 */

/** Entrada do módulo Pokédex para a coleção pessoal. */
export const MY_POKEDEX_COLLECTION_PATH = "/pokedex/minha-colecao";

/** Página de uma coleção Pokédex dentro do módulo Pokédex (base dos filtros e da busca). */
export function myPokedexCollectionHref(collectionId: string): string {
  return `${MY_POKEDEX_COLLECTION_PATH}/${collectionId.toLowerCase()}`;
}

/** Política de completude das coleções Pokédex (PKX-01, `REFERENCE_POSITION`). */
const POKEDEX_POLICY = "REFERENCE_POSITION";

export type MyPokedexAccess = "OWNER" | "EDITOR" | "VIEWER";

export type MyPokedexCollection = { id: string; access: MyPokedexAccess };

/**
 * Coleções Pokédex acessíveis: as próprias (na ordem da Biblioteca) e, depois, as compartilhadas
 * com a pessoa (VIEWER/EDITOR, como o banco devolve). Arquivadas ficam fora da entrada (continuam
 * consultáveis pela Biblioteca, como sempre). Sem duplicatas.
 */
export function accessiblePokedexCollections(
  owned: readonly { id: string; completionPolicy: string | null; lifecycleStatus: string }[],
  shared: readonly { collectionId: string; completionPolicy: string | null; archived: boolean; role: string | null }[],
): MyPokedexCollection[] {
  const out: MyPokedexCollection[] = [];
  const seen = new Set<string>();
  for (const item of owned) {
    if (item.completionPolicy !== POKEDEX_POLICY || item.lifecycleStatus !== "ACTIVE" || seen.has(item.id)) continue;
    seen.add(item.id);
    out.push({ id: item.id, access: "OWNER" });
  }
  for (const item of shared) {
    if (item.completionPolicy !== POKEDEX_POLICY || item.archived || seen.has(item.collectionId)) continue;
    seen.add(item.collectionId);
    out.push({ id: item.collectionId, access: item.role === "EDITOR" ? "EDITOR" : "VIEWER" });
  }
  return out;
}

/** P7-06/P7-07: nenhuma → estado vazio; uma → abre direto; várias → escolha. */
export type MyPokedexEntry = { kind: "none" } | { kind: "single"; id: string } | { kind: "choose"; items: MyPokedexCollection[] };

export function myPokedexEntry(items: readonly MyPokedexCollection[]): MyPokedexEntry {
  if (items.length === 0) return { kind: "none" };
  if (items.length === 1) return { kind: "single", id: (items[0] as MyPokedexCollection).id };
  return { kind: "choose", items: [...items] };
}

/** Teto de páginas da Biblioteca lidas para achar as coleções Pokédex (48 por página → até 960 coleções). */
export const MY_POKEDEX_MAX_LIBRARY_PAGES = 20;
