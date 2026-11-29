import type { ComponentProps } from "react";
import { notFound, redirect } from "next/navigation";
import { AppShell } from "@/components/app-shell/app-shell";
import { SharedCollectionView } from "@/components/colecoes/sharing/shared-collection-view";
import { collectionHref } from "@/lib/colecoes/colecoes";
import { getSetLogoUrls } from "@/lib/colecoes/colecoes-queries";
import { type SharedPositionFilter, publicBinderHref, sharedCollectionHref } from "@/lib/colecoes/sharing";
import {
  getPublicCollectionBinder,
  getSharedCollection,
  getSharedCollectionBinder,
  getSharedCollectionCards,
  getSharedCollectionCover,
  getSharedCollectionPositions,
} from "@/lib/colecoes/sharing-queries";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";
import { canShowEditorCuration, editorCurationFlagOn } from "@/lib/colecoes/editor-binder";
import { editorPokedexPanelOpenable } from "@/lib/colecoes/editor-pokedex-panel";
import type { SharedModality } from "@/components/colecoes/sharing/shared-modality-gallery";
import { SHARED_MASTER_SET_PAGE_SIZE, sharedModalityRead } from "@/lib/colecoes/shared-modalities";
import { getSharedMasterSetPositions, getSharedPokedexPositions } from "@/lib/colecoes/shared-modalities-queries";
import { getPokedexGenerationOptions } from "@/lib/colecoes/colecoes-queries";
import { type PokedexHeroPokemon, pokedexHeroLineup, pokedexHeroPicks, sharedPokedexHeroOptions } from "@/lib/colecoes/pokedex";
import { getMyPokedexFavorites, getPokedexSpeciesByNumbers } from "@/lib/pokedex/queries";

type Query = Record<string, string | string[] | undefined>;

/**
 * Coleção vista pelo participante (VIEWER/EDITOR) — leituras e composição (V1-12, V1-13 E3-6).
 *
 * Extraída sem mudança de comportamento de `/colecoes/compartilhada/[id]` para a P7 abrir a MESMA
 * coleção compartilhada dentro do módulo Pokédex. Acesso decidido só pelo banco (5312): titular →
 * `ownerHref` (ou a página dele); quem não participa → vitrine pública, se houver, senão 404.
 * `basePath`/`backLink` mudam só a navegação; `icon` é o do módulo que hospeda.
 */
export async function SharedCollectionScreen({
  collectionId,
  query,
  icon,
  basePath = null,
  backLink = null,
  ownerHref = null,
  requirePolicy = null,
}: {
  collectionId: string;
  query: Query;
  icon: ComponentProps<typeof AppShell>["icon"];
  basePath?: string | null;
  backLink?: { href: string; label: string } | null;
  ownerHref?: string | null;
  /** P7: só esta política nesta página; outra → a página compartilhada de sempre. `null` = qualquer. */
  requirePolicy?: string | null;
}) {
  const rawPage = Number(Array.isArray(query.pagina) ? query.pagina[0] : query.pagina);
  const page = Number.isInteger(rawPage) && rawPage >= 1 && rawPage <= 2000 ? rawPage : 1;

  const supabase = await createClient();
  const {
    data: { user },
  } = await getCachedUser();

  const ver = Array.isArray(query.ver) ? query.ver[0] : query.ver;
  const filter: SharedPositionFilter = ver === "tenho" || ver === "faltam" ? ver : "todas";

  // Participante só existe com sessão (5312/5313/5314/5320 sem EXECUTE para anon).
  // Em paralelo: cabeçalho, fichário e a grade do Set (5320 devolve zero
  // linhas para coleção sem Set — custo desprezível). Só se a 5320 ainda não
  // existir no banco (ou a coleção não tiver Set) a galeria de cartas (5313)
  // é lida, depois.
  const [collection, binder, positionsRead, heroRead] = user
    ? await Promise.all([
        getSharedCollection(supabase, collectionId),
        getSharedCollectionBinder(supabase, collectionId),
        getSharedCollectionPositions(supabase, collectionId, filter),
        filter === "todas" ? Promise.resolve(null) : getSharedCollectionPositions(supabase, collectionId, "todas"),
      ])
    : [null, null, null, null];
  if (collection?.access === "OWNER") redirect(ownerHref ?? collectionHref(collectionId));
  if (!collection || collection.access !== "VIEWER") {
    // Não participa: a única coisa que pode ver é a vitrine pública, se houver.
    const published = await getPublicCollectionBinder(supabase, collectionId);
    if (published) redirect(publicBinderHref(collectionId));
    notFound();
  }
  if (requirePolicy && collection.completionPolicy !== requirePolicy) redirect(sharedCollectionHref(collectionId));

  const setGrid =
    collection.completionPolicy === "STANDARD_SET" && collection.cardSetCode !== null && positionsRead !== null && positionsRead.status !== "unavailable";
  const positions = setGrid
    ? {
        filter,
        page: positionsRead.status === "ok" ? positionsRead.page : null,
        hero:
          filter === "todas"
            ? positionsRead.status === "ok"
              ? positionsRead.page.items
              : []
            : heroRead?.status === "ok"
              ? heroRead.page.items
              : [],
      }
    : null;
  // V1-13 · E3-6: Master Set (5323) e Pokédex (5324) do participante, só com a configuração D-E3-1.
  // Zero linhas sem prova de vazio (progresso da 5312) = leitura indisponível (barreira, papel) → galeria de sempre.
  const flagOn = editorCurationFlagOn(process.env);
  // Reteste E4: palco da Pokédex igual ao do titular (Mimikyu + equipe de 6). Catálogo de gerações
  // e favoritos de QUEM VÊ saem junto com a grade; os favoritos do titular nunca são lidos.
  const pokedexHeroRead =
    collection.completionPolicy === "REFERENCE_POSITION"
      ? Promise.all([getPokedexGenerationOptions(supabase, null), getMyPokedexFavorites(supabase)])
      : null;
  let modality: SharedModality | null = null;
  if (flagOn && !setGrid && collection.completionPolicy === "MASTER_SET") {
    const data = await getSharedMasterSetPositions(supabase, collectionId, filter, page);
    const offset = (page - 1) * SHARED_MASTER_SET_PAGE_SIZE;
    if (data === null || sharedModalityRead(data.items.length, filter, offset, collection.progress) === "ok") modality = { kind: "MASTER_SET", filter, page, data };
  } else if (flagOn && !setGrid && collection.completionPolicy === "REFERENCE_POSITION") {
    const data = await getSharedPokedexPositions(supabase, collectionId, filter, 0);
    if (data === null || sharedModalityRead(data.items.length, filter, 0, collection.progress) === "ok") modality = { kind: "POKEDEX", filter, data };
  }
  let pokedexLineup: PokedexHeroPokemon[] | null = null;
  if (pokedexHeroRead) {
    const [catalog, favorites] = await pokedexHeroRead;
    const present = modality?.kind === "POKEDEX" && modality.data ? modality.data.items.map((item) => item.generationCode) : [];
    const picks = pokedexHeroPicks(favorites, sharedPokedexHeroOptions(catalog, present, collection.progress?.total ?? null), null);
    if (picks.length > 0) pokedexLineup = pokedexHeroLineup(await getPokedexSpeciesByNumbers(supabase, picks), picks);
  }
  const cards = setGrid || modality ? null : await getSharedCollectionCards(supabase, collectionId, page);

  const logoPath = collection.cardSetLogoPath;
  // Capa enviada pela titular (5328/5329) prevalece sobre o logo do Set, como na página dela.
  const [setLogoUrl, cover] = await Promise.all([
    logoPath ? getSetLogoUrls(supabase, [logoPath]).then((urls) => urls.get(logoPath) ?? null) : Promise.resolve(null),
    getSharedCollectionCover(supabase, collectionId),
  ]);
  const logoUrl = cover.logoUrl ?? setLogoUrl;

  const view = (
    <SharedCollectionView
      collection={collection}
      cards={cards}
      positions={positions}
      page={page}
      logoUrl={logoUrl}
      coverCode={cover.code}
      signedIn={Boolean(user)}
      editMetadata={canShowEditorCuration({ flagOn: editorCurationFlagOn(process.env), role: collection.role, archived: collection.archived })}
      activity={flagOn}
      editPokedex={modality?.kind === "POKEDEX" && editorPokedexPanelOpenable({ flagOn, role: collection.role, archived: collection.archived })}
      modality={modality}
      pokedexLineup={pokedexLineup}
      basePath={basePath}
      backLink={backLink}
      binder={
        collection.access === "VIEWER" && binder?.hasBinder
          ? { columns: binder.columns, rows: binder.rows, pageCount: binder.pageCount, ownFilled: binder.ownFilled, identity: binder.identity }
          : null
      }
    />
  );

  return (
    <AppShell title={collection.name} icon={icon}>
      {view}
    </AppShell>
  );
}
