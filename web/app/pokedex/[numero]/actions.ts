"use server";

import { type SpeciesInventoryPage, validLoadMoreInput } from "@/lib/pokedex/species-inventory";
import { readSpeciesInventoryPage } from "@/lib/pokedex/species-inventory-queries";
import { createClient } from "@/lib/supabase/server";

/**
 * Pokédex P9-2B — "Mostrar mais" e "Atualizar" de "No meu acervo". Só leitura (5403) com a sessão
 * do próprio usuário: o cliente informa espécie, deslocamento e lote — nunca um usuário ou acervo;
 * o banco resolve o titular por `auth.uid()` e recusa sem sessão (28000). Entrada fora dos limites
 * da 5403 é recusada aqui, antes da chamada. Nada é gravado nem revalidado.
 */
export async function loadSpeciesInventoryPage(
  nationalNumber: number,
  offset: number,
  limit: number,
): Promise<{ ok: true; page: SpeciesInventoryPage } | { ok: false }> {
  if (!validLoadMoreInput(nationalNumber, offset, limit)) return { ok: false };
  const supabase = await createClient();
  const page = await readSpeciesInventoryPage(supabase, nationalNumber, limit, offset);
  return page ? { ok: true, page } : { ok: false };
}
