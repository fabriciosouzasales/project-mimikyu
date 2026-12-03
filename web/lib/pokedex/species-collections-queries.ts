import type { SupabaseClient } from "@supabase/supabase-js";
import { getMyCollections, logReadFailure } from "@/lib/colecoes/colecoes-queries";
import { POKEDEX_GENERATION_PAGE_SIZE, type PokedexPosition, parsePokedexPositions } from "@/lib/colecoes/pokedex";
import { MY_POKEDEX_MAX_LIBRARY_PAGES } from "./my-collection";
import { type OwnedPokedex, ownedPokedexCollections } from "./species-collections";

/**
 * Pokédex P9-1 — leituras de "Nas minhas Pokédex". Nenhum SQL novo (D4):
 *  - coleções PRÓPRIAS: `get_my_collections` paginada (a mesma da Biblioteca e da P7); a 5311
 *    (compartilhadas) NÃO é lida — participante nunca entra (D3);
 *  - situação por coleção: 5204 `get_my_pokedex_positions` com a geração da espécie e o
 *    deslocamento dela na geração — uma linha por coleção. Se a linha não for a espécie (geração
 *    com posições fora da ordem esperada), relê a geração inteira (≤ 156) e procura pelo número.
 * Sessão do próprio usuário (auth.uid() no banco); nada é compartilhado entre usuários.
 */

/** `null` = falha na leitura das próprias (a seção mostra erro, nunca um vazio enganoso). */
export async function readOwnedPokedexCollections(supabase: SupabaseClient): Promise<OwnedPokedex[] | null> {
  const first = await getMyCollections(supabase, 1);
  if (!first) return null;
  const all = [...first.items];
  const pages = Math.min(MY_POKEDEX_MAX_LIBRARY_PAGES, Math.ceil(first.total / Math.max(first.items.length, 1)));
  if (pages > 1 && first.items.length > 0) {
    const rest = await Promise.all(Array.from({ length: pages - 1 }, (_, index) => getMyCollections(supabase, index + 2)));
    if (rest.some((page) => page === null)) return null;
    for (const page of rest) all.push(...(page?.items ?? []));
  }
  return ownedPokedexCollections(all);
}

async function positionsPage(supabase: SupabaseClient, collectionId: string, generationCode: string, limit: number, offset: number) {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("get_my_pokedex_positions", {
    p_collection_id: collectionId,
    p_filter: "ALL",
    p_generation_code: generationCode,
    p_limit: limit,
    p_offset: offset,
  });
  if (error || !Array.isArray(data)) {
    logReadFailure("get_my_pokedex_positions", startedAt, error);
    return null;
  }
  return parsePokedexPositions(data);
}

/**
 * Posição da espécie numa coleção. `{ position: null }` = leitura ok e a geração fora do objetivo
 * (a 5204 devolve zero linhas); `null` = falha de leitura.
 */
export async function readSpeciesPosition(
  supabase: SupabaseClient,
  collectionId: string,
  species: { nationalNumber: number; generationCode: string; generationFirstNumber: number | null },
): Promise<{ position: PokedexPosition | null } | null> {
  const offset = species.generationFirstNumber !== null ? species.nationalNumber - species.generationFirstNumber : -1;
  if (offset >= 0 && offset < POKEDEX_GENERATION_PAGE_SIZE) {
    const page = await positionsPage(supabase, collectionId, species.generationCode, 1, offset);
    if (page === null) return null;
    if (page.total === 0) return { position: null };
    const hit = page.items.find((item) => item.number === species.nationalNumber);
    if (hit) return { position: hit };
  }
  const whole = await positionsPage(supabase, collectionId, species.generationCode, POKEDEX_GENERATION_PAGE_SIZE, 0);
  if (whole === null) return null;
  return { position: whole.items.find((item) => item.number === species.nationalNumber) ?? null };
}
