import type { SupabaseClient } from "@supabase/supabase-js";
import type { GenerationOption } from "@/lib/colecoes/pokedex";
import { type EvolutionHistory, type EvolutionModel, type EvolutionNow, buildEvolution, parseEvolutionHistory } from "./evolution";

/**
 * Pokédex P8-H — leitura do histórico do titular (5401 `get_my_pokedex_progress_history`).
 * Somente leitura: consultar nunca grava fechamento. A função recusa coleção alheia, compartilhada
 * com você, de outro tipo ou inexistente (P0002) — a página já confere a titularidade antes (R1).
 *
 * Retorno: histórico coerente · `"invalid"` (resposta sem a forma/coerência do contrato) · `null`
 * (falha de leitura). A tela trata os dois últimos como erro, sem nunca inventar série.
 */
export async function readEvolutionHistory(supabase: SupabaseClient, collectionId: string): Promise<EvolutionHistory | "invalid" | null> {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("get_my_pokedex_progress_history", { p_collection_id: collectionId });
  if (error) {
    console.error(JSON.stringify({ scope: "pokedex.evolution", rpc: "get_my_pokedex_progress_history", ms: Date.now() - startedAt, code: error.code ?? null }));
    return null;
  }
  return parseEvolutionHistory(data) ?? "invalid";
}

/** Estado atual canônico (R1 + 5201, as mesmas leituras da P8-A) no formato do núcleo. */
export function evolutionNow(
  summary: { totalPositions: number; satisfiedPositions: number },
  options: readonly GenerationOption[] | null,
): EvolutionNow {
  return {
    total: summary.totalPositions,
    conquered: summary.satisfiedPositions,
    generations: options
      ? options.map((o) => ({ code: o.code, ordinal: o.ordinal, region: o.region, species: o.speciesCount, conquered: o.satisfied ?? 0, selected: o.selected === true }))
      : null,
  };
}

/** Histórico + agora → modelo; `"failed"` quando a leitura falha ou vem incoerente (nunca série inventada). */
export async function loadEvolution(
  supabase: SupabaseClient,
  collectionId: string,
  now: EvolutionNow,
  archived: boolean,
  at: Date,
): Promise<EvolutionModel | "failed"> {
  const history = await readEvolutionHistory(supabase, collectionId);
  if (history === null || history === "invalid") return "failed";
  return buildEvolution({ history, now, archived, at });
}
