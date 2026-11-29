import type { SupabaseClient } from "@supabase/supabase-js";
import { type CollectionSummary, getMyCollections } from "@/lib/colecoes/colecoes-queries";
import type { SharedWithMe } from "@/lib/colecoes/sharing";
import { getCollectionsSharedWithMe } from "@/lib/colecoes/sharing-queries";
import { MY_POKEDEX_MAX_LIBRARY_PAGES } from "./my-collection";

/**
 * Pokédex P7 — leituras da entrada "Minha coleção". Só as leituras que a Biblioteca já faz
 * (`get_my_collections` paginada, 5311 `get_collections_shared_with_me`), com a sessão do usuário;
 * o banco limita ao que a pessoa possui ou de que participa. Nenhum SQL novo.
 *
 * `owned === null` = falha na leitura das próprias (a página mostra erro, nunca um vazio enganoso).
 */
export async function readMyPokedexSources(
  supabase: SupabaseClient,
): Promise<{ owned: CollectionSummary[] | null; shared: SharedWithMe[] }> {
  const [first, shared] = await Promise.all([getMyCollections(supabase, 1), getCollectionsSharedWithMe(supabase)]);
  if (!first) return { owned: null, shared };
  const owned = [...first.items];
  const pages = Math.min(MY_POKEDEX_MAX_LIBRARY_PAGES, Math.ceil(first.total / Math.max(first.items.length, 1)));
  if (pages > 1 && first.items.length > 0) {
    const rest = await Promise.all(Array.from({ length: pages - 1 }, (_, index) => getMyCollections(supabase, index + 2)));
    if (rest.some((page) => page === null)) return { owned: null, shared };
    for (const page of rest) owned.push(...(page?.items ?? []));
  }
  return { owned, shared };
}
