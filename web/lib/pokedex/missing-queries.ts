import type { SupabaseClient } from "@supabase/supabase-js";
import { MISSING_PAGE_SIZE, type MissingPage, type MissingSummary, type MissingTypes, type Situation, parseMissingPage, parseMissingSummary, pickTypes } from "./missing";
import { getPokedexSpeciesTypeIndex } from "./queries";

/**
 * Pokédex P8-B — leituras da interface "O que falta" (5399/5400), com a sessão do titular.
 * A autorização é do banco (titular, coleção Pokédex ativa); outra conta recebe zero linhas.
 *
 * `null` = falha ou resposta incoerente: a tela mostra erro e "Tentar novamente", nunca zero.
 * `"unavailable"` = o banco não devolveu linhas (arquivada, alheia, não Pokédex).
 */
export async function readMissingSummary(supabase: SupabaseClient, collectionId: string): Promise<MissingSummary | "unavailable" | null> {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("get_my_pokedex_missing_summary", { p_collection_id: collectionId });
  if (error) return fail("get_my_pokedex_missing_summary", startedAt, error.code);
  const parsed = parseMissingSummary(data);
  if (parsed === "invalid") return fail("get_my_pokedex_missing_summary", startedAt, "BAD_SHAPE");
  return parsed ?? "unavailable";
}

export async function readMissingPage(
  supabase: SupabaseClient,
  collectionId: string,
  situation: Situation,
  generation: string | null,
  offset: number,
): Promise<MissingPage | null> {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("get_my_pokedex_missing_positions", {
    p_collection_id: collectionId,
    p_situation: situation,
    p_generation_code: generation,
    p_limit: MISSING_PAGE_SIZE,
    p_offset: Math.max(0, Math.trunc(offset)),
  });
  if (error) return fail("get_my_pokedex_missing_positions", startedAt, error.code);
  const page = parseMissingPage(data, situation);
  if (!page) return fail("get_my_pokedex_missing_positions", startedAt, "BAD_SHAPE");
  return page;
}

function fail(fn: string, startedAt: number, code: string | undefined): null {
  console.error(JSON.stringify({ scope: "pokedex.missing", fn, ms: Date.now() - startedAt, code: code ?? "UNKNOWN" }));
  return null;
}

/**
 * Tipos das espécies da página, para o card no padrão da Pokédex Nacional — mesma leitura de
 * tipos da galeria (6135). Opcional: em falha, os cards seguem no tom neutro.
 */
export async function readTypesFor(supabase: SupabaseClient, items: MissingPage["items"]): Promise<Record<number, MissingTypes>> {
  if (items.length === 0) return {};
  return pickTypes(await getPokedexSpeciesTypeIndex(supabase), items);
}
