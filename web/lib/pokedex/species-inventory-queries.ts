import type { SupabaseClient } from "@supabase/supabase-js";
import { logReadFailure } from "@/lib/colecoes/colecoes-queries";
import {
  type CardVariantSpecies,
  type SpeciesInventoryPage,
  parseCardVariantSpecies,
  parseSpeciesInventoryPage,
} from "./species-inventory";

/**
 * Pokédex P9-2B — leituras de "No meu acervo" (5403) e carta → espécie (5404). Nenhum SQL novo:
 * os dois contratos da P9-2A, como implantados. Sempre com a sessão do próprio usuário
 * (`auth.uid()` no banco resolve o acervo); nenhum id de usuário sai daqui e nada é guardado em
 * cache compartilhado. Falha = `null` (a interface mostra erro localizado, nunca um vazio
 * enganoso); a causa vai para o log do servidor sem dados do usuário.
 */
export async function readSpeciesInventoryPage(
  supabase: SupabaseClient,
  nationalNumber: number,
  limit: number,
  offset: number,
): Promise<SpeciesInventoryPage | null> {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("get_my_species_inventory_items", {
    p_national_dex_number: nationalNumber,
    p_limit: limit,
    p_offset: offset,
    p_sort: "SET_NUMBER",
  });
  const page = error ? null : parseSpeciesInventoryPage(data);
  if (!page) logReadFailure("get_my_species_inventory_items", startedAt, error ?? { code: "UNEXPECTED_SHAPE" });
  return page;
}

/** `{ species: null }` = carta sem espécie principal; `null` = falha (nada é exibido). */
export async function readCardVariantSpecies(
  supabase: SupabaseClient,
  cardVariantId: string,
): Promise<{ species: CardVariantSpecies | null } | null> {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("get_card_variant_species", { p_card_variant_id: cardVariantId });
  const result = error ? null : parseCardVariantSpecies(data);
  if (!result) logReadFailure("get_card_variant_species", startedAt, error ?? { code: "UNEXPECTED_SHAPE" });
  return result;
}
