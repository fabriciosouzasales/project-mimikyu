import { cache } from "react";
import { getAcervoSummary } from "@/lib/colecoes/acervo-queries";
import { getMyArchivedCount, getMyCollections } from "@/lib/colecoes/colecoes-queries";
import { parseCompletionHistory } from "@/lib/reports/completion-history";
import { MY_POKEDEX_MAX_LIBRARY_PAGES } from "@/lib/pokedex/my-collection";
import { createClient } from "@/lib/supabase/server";
import { type CollectionInput, POKEDEX_POLICY, collectionsOverview } from "./overview";
import { readEvolutionHistory } from "@/lib/pokedex/evolution-queries";
import { readValueShowcase } from "./value-showcase";
import { type EvolutionModel, type ExtraEvolution, type HistoryInput, evolutionModel, pokedexEvolution } from "./collections-panel";

/**
 * Dashboard do Colecionador — DASH-V1-01: leituras da Visão geral. **Nenhum SQL novo**: só
 * contratos já homologados, sempre com a sessão do próprio usuário (`auth.uid()` no banco resolve
 * o titular; nenhum identificador vem do cliente; nada vai para cache compartilhado).
 *
 *  - Acervo: 5160 `get_my_inventory_summary` (o mesmo resumo do Meu acervo).
 *  - Valor do acervo (DASH-V1-02): UMA leitura do acervo com preços (5160 + 5159 + 3989) projetada
 *    como R1-C "Valor estimado total" e R1-F "Top 10 cartas mais valiosas" (`value-showcase.ts`) —
 *    os mesmos números dos relatórios do Meu acervo, sem ler o acervo duas vezes.
 *  - Coleções e Pokédex: `get_my_collections` (R1, a mesma leitura da Biblioteca; só próprias,
 *    ativas), todas as páginas até o teto da Biblioteca.
 *  (DASH-V1-03: "Prontas para conquistar" saiu da Visão geral por decisão do proprietário — pertence
 *  ao Dashboard Pokédex; a Visão geral deixou de chamar a 5211 e `get_pokedex_generation_options`.)
 *
 * Cada leitura devolve `null` em falha: o bloco correspondente mostra erro localizado e o resto do
 * Dashboard continua (`<Suspense>` por bloco). `React.cache` evita repetir a mesma leitura entre
 * blocos na mesma requisição.
 */

export const readInventorySummary = cache(async () => {
  const supabase = await createClient();
  return getAcervoSummary(supabase);
});

export const readAcervoShowcase = cache(async () => {
  const supabase = await createClient();
  try {
    // Miniaturas: mesma origem pública das imagens do Meu acervo e do Top 10 (bucket `card-front`).
    const imageUrl = (path: string) => supabase.storage.from("card-front").getPublicUrl(path).data.publicUrl ?? null;
    return await readValueShowcase(supabase, new Date(), imageUrl);
  } catch {
    return null;
  }
});

/** Todas as coleções próprias ativas (`null` = falha; `complete = false` se passar do teto). */
export const readOwnActiveCollections = cache(async (): Promise<{ items: CollectionInput[]; complete: boolean } | null> => {
  const supabase = await createClient();
  const first = await getMyCollections(supabase, 1);
  if (!first) return null;
  const all = [...first.items];
  const perPage = Math.max(first.items.length, 1);
  const pages = Math.ceil(first.total / perPage);
  const readable = Math.min(MY_POKEDEX_MAX_LIBRARY_PAGES, pages);
  if (readable > 1 && first.items.length > 0) {
    const rest = await Promise.all(Array.from({ length: readable - 1 }, (_, i) => getMyCollections(supabase, i + 2)));
    if (rest.some((page) => page === null)) return null;
    for (const page of rest) all.push(...(page?.items ?? []));
  }
  return { items: all, complete: pages <= MY_POKEDEX_MAX_LIBRARY_PAGES };
});

export const readCollectionsOverview = cache(async () => {
  const read = await readOwnActiveCollections();
  return read ? { ...collectionsOverview(read.items), readComplete: read.complete } : null;
});

// ---------------------------------------------------------------------------
// DASH-V1-04 — painel Coleções
// ---------------------------------------------------------------------------

/** Coleções arquivadas do titular (duas leituras de uma linha da 5182; `null` = falha). */
export const readArchivedCollections = cache(async (): Promise<number | null> => {
  const [supabase, read] = await Promise.all([createClient(), readOwnActiveCollections()]);
  return getMyArchivedCount(supabase, read && read.complete ? read.items.length : undefined);
});

/** Leituras simultâneas da 5358 (uma por objetivo) — teto para não disputar com o resto da página. */
const HISTORY_PARALLEL = 4;

/**
 * Evolução da completude de cada objetivo (Set/Master Set e, desde DASH-V1-04D, Pokédex) — 5358 `get_my_collection_completion_history`
 * com o id de uma coleção PRÓPRIA (vinda da 5182 do titular; a 5358 ainda confere o dono por
 * `auth.uid()` e devolve P0002 para alheia). Forma incoerente ou falha → `history: null` só para
 * aquela coleção (o gráfico segue com as demais). Somente leitura; sem SQL nova.
 */
export const readCollectionsEvolution = cache(async (): Promise<EvolutionModel | null> => {
  const [supabase, read] = await Promise.all([createClient(), readOwnActiveCollections()]);
  if (!read) return null;
  const overview = collectionsOverview(read.items);
  const byId = new Map(read.items.map((item) => [item.id, item]));
  const startedAt = Date.now();
  const inputs: HistoryInput[] = new Array(overview.completion.length);
  let next = 0;
  const worker = async () => {
    while (next < overview.completion.length) {
      const index = next++;
      const bar = overview.completion[index]!;
      let history = null;
      try {
        const res = await supabase.rpc("get_my_collection_completion_history", { p_collection_id: bar.id });
        history = res.error ? null : parseCompletionHistory(res.data);
      } catch {
        history = null;
      }
      const item = byId.get(bar.id);
      inputs[index] = { bar, history, cardSetId: item?.cardSetId ?? null, lifecycle: item?.lifecycleStatus ?? "ACTIVE" };
    }
  };
  // DASH-V1-04D — Pokédex: 5401 `get_my_pokedex_progress_history` (contrato homologado da P8-H;
  // recusa coleção alheia com P0002) com o id de cada coleção de Pokédex PRÓPRIA e ativa (5182).
  // Coleções Livres não têm histórico gravado e não entram.
  const pokedexItems = read.items.filter((c) => c.completionPolicy === POKEDEX_POLICY);
  const extra: ExtraEvolution[] = [];
  let pokedexFailed = 0;
  let nextDex = 0;
  const at = new Date();
  const today = todaySaoPaulo(at);
  const dexWorker = async () => {
    while (nextDex < pokedexItems.length) {
      const item = pokedexItems[nextDex++]!;
      try {
        const history = await readEvolutionHistory(supabase, item.id);
        if (history === null || history === "invalid") pokedexFailed += 1;
        else {
          const e = pokedexEvolution(item, history, today);
          if (e) extra.push(e);
        }
      } catch {
        pokedexFailed += 1;
      }
    }
  };
  await Promise.all([
    ...Array.from({ length: Math.min(HISTORY_PARALLEL, overview.completion.length) }, worker),
    ...Array.from({ length: Math.min(2, pokedexItems.length) }, dexWorker),
  ]);
  const built = evolutionModel(inputs, at, today, extra);
  const model = { ...built, failed: built.failed + pokedexFailed };
  if (model.failed > 0) console.warn("[dashboard] evolução da completude parcial", { failed: model.failed, ms: Date.now() - startedAt });
  return model;
});

/** Dia de hoje em Brasília (AAAA-MM-DD) — o ponto "agora" do gráfico. */
function todaySaoPaulo(at: Date): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone: "America/Sao_Paulo", year: "numeric", month: "2-digit", day: "2-digit" }).format(at);
}
