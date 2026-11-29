import type { SupabaseClient } from "@supabase/supabase-js";
import type { GenerationOption } from "@/lib/colecoes/pokedex";
import { parseBulkPreview } from "@/lib/colecoes/pokedex-link";
import { previewTruncated, readyByGeneration } from "./progress";

/**
 * Pokédex P8-A — prontos para conquistar (P8-01), lidos da MESMA função do "Completar com o
 * acervo": 5211 `get_my_pokedex_bulk_link_preview`, com a sessão do titular (a 5211 só responde
 * ao dono de coleção Pokédex ativa; outro usuário recebe zero linhas). Nenhum SQL novo.
 *
 * Uma leitura para o escopo inteiro; se ela vier cortada pelo teto de 500, relê por geração
 * (no máximo ~156 posições cada, nunca cortadas) para que cada número da página seja exatamente
 * o que a prévia daquela geração mostra.
 *
 * `null` = falha: a página diz que não conseguiu verificar o acervo, nunca mostra "0 prontos".
 */
export async function readReadyToConquer(
  supabase: SupabaseClient,
  collectionId: string,
  scope: readonly GenerationOption[],
): Promise<{ total: number; byCode: Map<string, number> } | null> {
  const startedAt = Date.now();
  const whole = await callPreview(supabase, collectionId, null);
  if (!whole) return fail(startedAt, "scope");
  if (!previewTruncated(whole.total, whole.items.length)) {
    const byCode = readyByGeneration(
      whole.items.map((item) => item.number),
      scope,
    );
    log(startedAt, whole.total, 1);
    return { total: whole.total, byCode };
  }
  const perGeneration = await Promise.all(scope.map((generation) => callPreview(supabase, collectionId, generation.code)));
  if (perGeneration.some((result) => result === null)) return fail(startedAt, "generation");
  const byCode = new Map<string, number>();
  let total = 0;
  scope.forEach((generation, index) => {
    const count = perGeneration[index]?.total ?? 0;
    byCode.set(generation.code, count);
    total += count;
  });
  log(startedAt, total, 1 + scope.length);
  return { total, byCode };
}

async function callPreview(supabase: SupabaseClient, collectionId: string, generation: string | null) {
  const { data, error } = await supabase.rpc("get_my_pokedex_bulk_link_preview", {
    p_collection_id: collectionId,
    p_generation_code: generation,
  });
  if (error || !Array.isArray(data)) return null;
  return parseBulkPreview(data);
}

function fail(startedAt: number, stage: string) {
  console.error(JSON.stringify({ scope: "pokedex.progress", fn: "get_my_pokedex_bulk_link_preview", stage, ms: Date.now() - startedAt }));
  return null;
}

function log(startedAt: number, ready: number, calls: number) {
  console.info(JSON.stringify({ scope: "pokedex.progress", fn: "get_my_pokedex_bulk_link_preview", ms: Date.now() - startedAt, ready, calls }));
}
