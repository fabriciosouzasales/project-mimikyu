import type { BinderHeader } from "@/lib/colecoes/binder";
import { parsePositionFilter } from "@/lib/colecoes/colecoes";
import { type CollectionSummary, attachCoverLogos, getCoverLogoUrls, getMyPokedexPositions, getPokedexGenerationOptions } from "@/lib/colecoes/colecoes-queries";
import { wantsRegister } from "@/lib/colecoes/collection-add";
import { parseGenerationFilter, parseJumpNumber, pokedexHeroLineup, pokedexHeroPicks } from "@/lib/colecoes/pokedex";
import { parseConquerIntent } from "@/lib/pokedex/species-collections";
import { getMyPokedexFavorites, getPokedexSpeciesByNumbers } from "@/lib/pokedex/queries";
import { getPokedexPositionPrices } from "@/lib/pricing/position-pricing-queries";
import { createClient } from "@/lib/supabase/server";
import { PokedexCollectionView } from "./pokedex-collection-view";

type Query = Record<string, string | string[] | undefined>;

/**
 * Coleção Pokédex do titular — leituras e composição da página (PKX-02, UX-07, V1-09 Fase B).
 *
 * Extraída sem mudança de comportamento da página da coleção (`/colecoes/colecoes/[id]`) para a
 * P7 abrir a MESMA coleção dentro do módulo Pokédex (`/pokedex/minha-colecao/[id]`): mesmas
 * leituras, mesma visão, mesmas ações. Só a base dos filtros (`basePath`) e o link de volta
 * (`backLink`) mudam conforme o módulo. O resumo (R1) e o fichário (5223) chegam já lidos.
 */
export async function PokedexCollectionScreen({
  collectionId,
  summary,
  binder,
  query,
  userId,
  basePath = null,
  backLink = null,
}: {
  collectionId: string;
  summary: CollectionSummary;
  binder: BinderHeader | null;
  query: Query;
  userId: string;
  basePath?: string | null;
  backLink?: { href: string; label: string } | null;
}) {
  const supabase = await createClient();
  const filter = parsePositionFilter(query);
  const generation = parseGenerationFilter(query);
  // UX-07: palco do hero — a equipe de 6 (favoritos do colecionador,
  // sorteados, completados pelos iniciais da geração). Favoritos em paralelo;
  // depois uma leitura curta só dos 6 números (sem SQL novo).
  const [positionsPage, options, [withCover], favorites] = await Promise.all([
    getMyPokedexPositions(supabase, collectionId, filter, generation),
    getPokedexGenerationOptions(supabase, collectionId),
    attachCoverLogos(supabase, [summary]),
    getMyPokedexFavorites(supabase),
  ]);
  const heroPicks = pokedexHeroPicks(favorites, options, generation);
  const pokedexSummary = withCover ?? summary;
  const coverPath = pokedexSummary.coverLogoPath;
  // AUDIT CORRECTION-01 (C2): a equipe do palco e a URL da capa dependem só
  // da primeira rodada — saem juntas, sem uma ida-e-volta extra em série.
  // V1-09 Fase B: preço do exemplar representante (5334 + 3983) sai junto, sem nova rodada em série.
  const [heroSpecies, pokedexCoverUrl, pokedexPrices] = await Promise.all([
    getPokedexSpeciesByNumbers(supabase, heroPicks),
    coverPath ? getCoverLogoUrls(supabase, [coverPath]).then((urls) => urls.get(coverPath) ?? null) : Promise.resolve(null),
    positionsPage ? getPokedexPositionPrices(supabase, collectionId, positionsPage.items) : Promise.resolve(null),
  ]);
  const heroLineup = pokedexHeroLineup(heroSpecies, heroPicks);
  return (
    <PokedexCollectionView
      collection={pokedexSummary}
      coverLogoUrl={pokedexCoverUrl}
      userId={userId}
      filter={filter}
      generation={generation}
      focusNumber={parseJumpNumber(query)}
      openFocused={parseConquerIntent(query)}
      positions={positionsPage}
      options={options}
      heroLineup={heroLineup}
      binder={binder}
      registerMode={wantsRegister(query)}
      positionPrices={pokedexPrices?.prices ?? null}
      priceStatus={pokedexPrices?.status ?? null}
      priceNow={Date.now()}
      basePath={basePath}
      backLink={backLink}
    />
  );
}
