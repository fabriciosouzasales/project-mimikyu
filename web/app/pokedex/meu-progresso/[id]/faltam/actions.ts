"use server";

import { isCollectionId } from "@/lib/colecoes/colecoes";
import { type MissingPage, type MissingTypes, isSituation } from "@/lib/pokedex/missing";
import { readMissingPage, readTypesFor } from "@/lib/pokedex/missing-queries";
import { createClient } from "@/lib/supabase/server";

/**
 * P8-B — "Mostrar mais" do detalhamento: a próxima página (60) da 5400, com a sessão do titular.
 * Só leitura; o banco decide o acesso. Parâmetros inválidos nem chegam ao banco.
 */
export async function loadMoreMissing(input: {
  collectionId: string;
  situation: string;
  generation: string | null;
  offset: number;
}): Promise<{ ok: true; page: MissingPage; types: Record<number, MissingTypes> } | { ok: false }> {
  if (
    !isCollectionId(input?.collectionId) ||
    !isSituation(input.situation) ||
    (input.generation !== null && !(typeof input.generation === "string" && /^[A-Z0-9_]{1,40}$/.test(input.generation))) ||
    !Number.isInteger(input.offset) || input.offset < 0 || input.offset > 2000
  ) {
    return { ok: false };
  }
  const supabase = await createClient();
  const page = await readMissingPage(supabase, input.collectionId.toLowerCase(), input.situation, input.generation, input.offset);
  if (!page) return { ok: false };
  return { ok: true, page, types: await readTypesFor(supabase, page.items) };
}
