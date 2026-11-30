import type { Metadata } from "next";
import { notFound, redirect } from "next/navigation";
import { AppShell } from "@/components/app-shell/app-shell";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { MissingView } from "@/components/pokedex/progress/missing-view";
import { isCollectionId } from "@/lib/colecoes/colecoes";
import { getMyCollection, getPokedexGenerationOptions } from "@/lib/colecoes/colecoes-queries";
import { isPokedexCollection } from "@/lib/colecoes/pokedex";
import { missingHref, parseMissingGeneration, parseSituation, pickTypes } from "@/lib/pokedex/missing";
import { readMissingPage, readMissingSummary } from "@/lib/pokedex/missing-queries";
import { getPokedexSpeciesTypeIndex } from "@/lib/pokedex/queries";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";

export const metadata: Metadata = { title: "O que falta · Meu progresso", robots: { index: false, follow: false } };

/**
 * Pokédex P8-B — "O que falta, por situação" de UMA coleção Pokédex do titular (D1–D6).
 *
 * Autorização: R1 (`get_my_collection`) devolve a coleção só ao titular → participante, outra conta
 * ou id inexistente recebem 404, sem ler acervo. A 5399/5400 conferem o titular de novo no banco.
 * Situação e geração ficam no endereço (`?situacao=&geracao=`); geração fora do escopo volta ao
 * endereço canônico sem geração. Arquivada: mesmo tratamento da P8-A (só o caminho para reativar).
 */
export default async function OQueFaltaPage({
  params,
  searchParams,
}: {
  params: Promise<{ id: string }>;
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const [{ id }, query] = await Promise.all([params, searchParams]);
  if (!isCollectionId(id)) notFound();
  const collectionId = id.toLowerCase();

  const {
    data: { user },
  } = await getCachedUser();
  if (!user) redirect("/login");

  const situation = parseSituation(query);
  const requested = parseMissingGeneration(query);
  const supabase = await createClient();
  const collection = await getMyCollection(supabase, collectionId);
  if (collection === null) throw new Error("Leitura da coleção indisponível");
  if (!collection || !isPokedexCollection(collection)) notFound();

  if (collection.lifecycleStatus !== "ACTIVE") {
    return (
      <AppShell title="O que falta" icon={Pokeball}>
        <MissingView collectionId={collectionId} collectionName={collection.name} state={{ kind: "archived" }} />
      </AppShell>
    );
  }

  // Resumo e primeira página em paralelo (a geração pedida ainda não foi conferida no escopo).
  // Tipos (6135) e regiões (5201) só enriquecem a apresentação; falha neles não bloqueia a página.
  const [summary, page, options, typeIndex] = await Promise.all([
    readMissingSummary(supabase, collectionId),
    readMissingPage(supabase, collectionId, situation, requested, 0),
    getPokedexGenerationOptions(supabase, collectionId),
    getPokedexSpeciesTypeIndex(supabase),
  ]);

  if (summary !== null && summary !== "unavailable" && requested && !summary.generations.some((g) => g.code === requested)) {
    redirect(missingHref(collectionId, situation));
  }

  // Harmonização: tipos (card no padrão da Pokédex Nacional) e regiões (chips no padrão da Minha Pokédex).
  const types = page ? pickTypes(typeIndex, page.items) : {};
  const regions = Object.fromEntries((options ?? []).map((option) => [option.code, option.region]));

  return (
    <AppShell title="O que falta" icon={Pokeball}>
      <MissingView
        collectionId={collectionId}
        collectionName={collection.name}
        state={
          summary === null || summary === "unavailable"
            ? { kind: "error", retryHref: missingHref(collectionId, situation, requested) }
            : { kind: "ready", summary, situation, generation: requested, page, types, regions }
        }
      />
    </AppShell>
  );
}
