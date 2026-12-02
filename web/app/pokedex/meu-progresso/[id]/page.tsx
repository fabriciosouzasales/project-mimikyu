import type { Metadata } from "next";
import { notFound, redirect } from "next/navigation";
import { AppShell } from "@/components/app-shell/app-shell";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { MyProgressView } from "@/components/pokedex/progress/my-progress-view";
import { isCollectionId } from "@/lib/colecoes/colecoes";
import { getMyCollection, getPokedexGenerationOptions } from "@/lib/colecoes/colecoes-queries";
import { isPokedexCollection } from "@/lib/colecoes/pokedex";
import { accessiblePokedexCollections } from "@/lib/pokedex/my-collection";
import { readMyPokedexSources } from "@/lib/pokedex/my-collection-queries";
import { buildProgress } from "@/lib/pokedex/progress";
import { readReadyToConquer } from "@/lib/pokedex/progress-queries";
import { readMissingPage, readMissingSummary } from "@/lib/pokedex/missing-queries";
import { brasiliaDay } from "@/lib/pokedex/evolution";
import { evolutionNow, loadEvolution } from "@/lib/pokedex/evolution-queries";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";

export const metadata: Metadata = { title: "Meu progresso · Pokédex", robots: { index: false, follow: false } };

/**
 * Pokédex P8-A — progresso de UMA coleção Pokédex do titular (P8-01, P8-02).
 *
 * Autorização: só o titular. R1 (`get_my_collection`) devolve a coleção apenas a quem a possui;
 * participante (EDITOR/VIEWER), outro usuário ou id inexistente recebem 404 — nada do acervo de
 * ninguém é lido. A 5211 confere o dono de novo no banco.
 *
 * Leituras (sem SQL novo): R1 (conquistados/total, o mesmo do cabeçalho da coleção), 5201
 * (escopo e conquistados por geração) e 5211 (prontos para conquistar — a mesma prévia do
 * "Completar com o acervo"). Arquivada: só o progresso atual, sem oportunidades.
 */
export default async function MeuProgressoColecaoPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!isCollectionId(id)) notFound();
  const collectionId = id.toLowerCase();

  const {
    data: { user },
  } = await getCachedUser();
  if (!user) redirect("/login");

  const supabase = await createClient();
  const [summary, options, sources] = await Promise.all([
    getMyCollection(supabase, collectionId),
    getPokedexGenerationOptions(supabase, collectionId),
    readMyPokedexSources(supabase),
  ]);
  if (summary === null) throw new Error("Leitura da coleção indisponível");
  if (!summary || !isPokedexCollection(summary)) notFound();

  const archived = summary.lifecycleStatus !== "ACTIVE";
  const scope = (options ?? []).filter((option) => option.selected === true);
  // P8-B (5399) em paralelo com a 5211: o resumo do que falta não muda nenhuma leitura da P8-A.
  // P8-H (5401) em paralelo: o histórico só acrescenta o bloco "Minha evolução"; falha nele não afeta a P8-A.
  const at = new Date();
  const [ready, missingRead, evolution] = await Promise.all([
    archived || options === null ? Promise.resolve(null) : readReadyToConquer(supabase, collectionId, scope),
    archived ? Promise.resolve(null) : readMissingSummary(supabase, collectionId),
    loadEvolution(supabase, collectionId, evolutionNow(summary, options), archived, at),
  ]);
  const missing = missingRead === null ? (archived ? null : "failed") : missingRead === "unavailable" ? null : missingRead;

  const model = buildProgress({
    total: summary.totalPositions,
    owned: summary.satisfiedPositions,
    options: options ?? [],
    readyByCode: ready?.byCode ?? new Map(),
    readyTotal: ready?.total ?? 0,
  });
  // P8-UX: rostos das espécies prontas da geração recomendada (5400, a mesma leitura da P8-B). Só
  // apresentação; falha = sem rostos, nunca altera a recomendação.
  const rec = model.recommendation;
  const readyFaces =
    !archived && ready !== null && (rec.kind === "complete_with_ready" || rec.kind === "advance_with_ready")
      ? await readMissingPage(supabase, collectionId, "AVAILABLE", rec.generation.code, 0)
      : null;
  const ownedPokedex = sources.owned ? accessiblePokedexCollections(sources.owned, []).length : 0;

  return (
    <AppShell title="Meu progresso" icon={Pokeball}>
      <MyProgressView
        collectionId={collectionId}
        collectionName={summary.name}
        model={model}
        readyState={!archived && (options === null || ready === null) ? "failed" : "ok"}
        archived={archived}
        canSwitch={ownedPokedex > 1}
        missing={missing}
        evolution={evolution}
        readyFaces={readyFaces}
        nowDay={brasiliaDay(at)}
        nationalTotal={options === null ? null : options.reduce((sum, option) => sum + option.speciesCount, 0)}
      />
    </AppShell>
  );
}
