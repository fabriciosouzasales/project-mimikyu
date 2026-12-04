import { cache } from "react";
import { getMyCollection, getPokedexGenerationOptions } from "@/lib/colecoes/colecoes-queries";
import { isPokedexCollection } from "@/lib/colecoes/pokedex";
import type { EvolutionModel } from "@/lib/pokedex/evolution";
import { brasiliaDay } from "@/lib/pokedex/evolution";
import { evolutionNow, loadEvolution } from "@/lib/pokedex/evolution-queries";
import type { MissingSummary } from "@/lib/pokedex/missing";
import { readMissingSummary } from "@/lib/pokedex/missing-queries";
import { type ProgressModel, buildProgress } from "@/lib/pokedex/progress";
import { readReadyToConquer } from "@/lib/pokedex/progress-queries";
import { type TrainerJourney, trainerJourney } from "@/lib/pokedex/trainer-levels";
import { createClient } from "@/lib/supabase/server";
import { POKEDEX_POLICY } from "./overview";
import { readOwnActiveCollections } from "./overview-queries";
import { type PokedexChoice, pickPokedex } from "./pokedex-panel";

/**
 * Dashboard do Colecionador — DASH-V1-06: leituras do painel Pokédex. **Nenhuma SQL nova**: o
 * MESMO pipeline da página homologada "Meu progresso" (P8-A/P8-B/P8-H/P8-UX), com a sessão do
 * titular, para UMA coleção Pokédex própria e ativa (5182):
 *  1. em paralelo: R1 `get_my_collection` (conquistadas/objetivo — o número do cabeçalho; a R1 só
 *     devolve coleção do próprio titular), 5201 `get_my_pokedex_generation_options` (escopo,
 *     espécies e conquistadas por geração) e 5399 `get_my_pokedex_missing_summary` (as três
 *     situações do que falta, partição do banco);
 *  2. em paralelo: 5211 `get_my_pokedex_bulk_link_preview` (prontos para conquistar, por geração)
 *     e 5401 `get_my_pokedex_progress_history` (histórico).
 * `React.cache` por coleção: os blocos do painel compartilham a mesma leitura. Falha de uma leitura
 * secundária vira `null`/"failed" só no bloco que depende dela.
 */

export type PokedexDashboardData =
  | { status: "error" }
  | { status: "none" }
  | {
      status: "ok";
      collections: PokedexChoice[];
      selected: PokedexChoice;
      model: ProgressModel;
      /** Total da Pokédex Nacional (Σ espécies das gerações catalogadas, 5201); `null` sem a 5201. */
      nationalTotal: number | null;
      /** 5211 indisponível → prontos desconhecidos (o painel diz isso; nunca mostra zero). */
      readyFailed: boolean;
      missing: MissingSummary | "failed" | null;
      evolution: EvolutionModel | "failed";
      journey: TrainerJourney | null;
      nowDay: string;
    };

export const readPokedexDashboard = cache(async (requested: string | null): Promise<PokedexDashboardData> => {
  const startedAt = Date.now();
  try {
    const read = await readOwnActiveCollections();
    if (!read) return { status: "error" };
    const collections: PokedexChoice[] = read.items
      .filter((c) => c.completionPolicy === POKEDEX_POLICY)
      .map((c) => ({ id: c.id, name: c.name, satisfiedPositions: c.satisfiedPositions, totalPositions: c.totalPositions }));
    const selected = pickPokedex(collections, requested);
    if (!selected) return { status: "none" };

    const supabase = await createClient();
    const [summary, options, missingRead] = await Promise.all([
      getMyCollection(supabase, selected.id),
      getPokedexGenerationOptions(supabase, selected.id),
      readMissingSummary(supabase, selected.id),
    ]);
    if (!summary || !isPokedexCollection(summary)) return { status: "error" };
    const scope = (options ?? []).filter((o) => o.selected === true);
    const at = new Date();
    const [ready, evolution] = await Promise.all([
      options === null ? Promise.resolve(null) : readReadyToConquer(supabase, selected.id, scope),
      loadEvolution(supabase, selected.id, evolutionNow(summary, options), false, at),
    ]);
    const model = buildProgress({
      total: summary.totalPositions,
      owned: summary.satisfiedPositions,
      options: options ?? [],
      readyByCode: ready?.byCode ?? new Map(),
      readyTotal: ready?.total ?? 0,
    });
    const nationalTotal = options === null ? null : options.reduce((sum, o) => sum + o.speciesCount, 0);
    console.info(JSON.stringify({ scope: "dashboard.pokedex", ms: Date.now() - startedAt, generations: model.generations.length, ready: ready?.total ?? null }));
    return {
      status: "ok",
      collections,
      selected,
      model,
      nationalTotal,
      readyFailed: options === null || ready === null,
      missing: missingRead === null ? "failed" : missingRead === "unavailable" ? null : missingRead,
      evolution,
      // O mesmo número da P8-UX: espécies conquistadas no objetivo × Pokédex Nacional (5201).
      journey: nationalTotal === null ? null : trainerJourney(model.owned, nationalTotal),
      nowDay: brasiliaDay(at),
    };
  } catch {
    return { status: "error" };
  }
});
