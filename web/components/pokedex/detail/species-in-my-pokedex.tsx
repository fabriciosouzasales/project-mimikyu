import Link from "next/link";
import { AlertTriangle, ArrowLeftRight, ArrowRight, Check, CircleDashed, CircleSlash, Layers } from "lucide-react";
import { Button } from "@/components/ui/button";
import { cardFrontUrl } from "@/lib/colecoes/acervo";
import { POKEDEX_COLLECTION_ENABLED, generationTitle } from "@/lib/colecoes/pokedex";
import { MY_POKEDEX_COLLECTION_PATH } from "@/lib/pokedex/my-collection";
import {
  type OwnedPokedex,
  type SpeciesInCollection,
  speciesPositionHref,
  speciesStateFromPosition,
  speciesStateText,
} from "@/lib/pokedex/species-collections";
import { readOwnedPokedexCollections, readSpeciesPosition } from "@/lib/pokedex/species-collections-queries";
import { createClient } from "@/lib/supabase/server";
import styles from "./species-in-my-pokedex.module.css";

const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL;

type Species = { nationalNumber: number; speciesName: string; generationCode: string; generationFirstNumber: number | null };

/**
 * Pokédex P9-1 — "Nas minhas Pokédex" na ficha da espécie (P9-02 + P9-03). Componente de servidor
 * renderizado dentro de um <Suspense> (a ficha comum não espera por ele). Lê com a sessão do
 * próprio usuário: as coleções Pokédex PRÓPRIAS e, para cada uma, a posição da espécie na 5204.
 * Nada é gravado; a única ação ("Conquistar nesta coleção") leva ao painel existente (5208/5210).
 */
export async function SpeciesInMyPokedex({ species, retryHref }: { species: Species; retryHref: string }) {
  const supabase = await createClient();
  const collections = await readOwnedPokedexCollections(supabase);

  if (collections === null) {
    return (
      <Shell>
        <p className={styles.notice} role="status">
          <AlertTriangle className={styles.noticeIcon} aria-hidden="true" />
          <span>
            Não conseguimos ler suas coleções agora.{" "}
            <Link href={retryHref} className={styles.inlineLink}>
              Tentar novamente
            </Link>
          </span>
        </p>
      </Shell>
    );
  }

  if (collections.length === 0) {
    return (
      <Shell>
        <p className={styles.empty}>
          Você ainda não tem uma coleção Pokédex. Com ela, esta ficha mostra se {species.speciesName} já foi conquistado e se há um exemplar no seu acervo
          para conquistá-lo.
        </p>
        <Link href={MY_POKEDEX_COLLECTION_PATH} className={styles.inlineLink}>
          Criar minha coleção Pokédex
        </Link>
      </Shell>
    );
  }

  const states = await Promise.all(collections.map((collection) => readSpeciesPosition(supabase, collection.id, species).then(speciesStateFromPosition)));

  return <SpeciesPokedexList species={species} rows={collections.map((collection, index) => ({ collection, state: states[index]! }))} />;
}

/** Apresentação pura das linhas (uma por coleção própria). */
export function SpeciesPokedexList({ species, rows }: { species: Species; rows: { collection: OwnedPokedex; state: SpeciesInCollection }[] }) {
  return (
    <Shell>
      <ul className={styles.list}>
        {rows.map(({ collection, state }) => (
          <Row key={collection.id} collection={collection} state={state} species={species} />
        ))}
      </ul>
    </Shell>
  );
}

function Shell({ children }: { children: React.ReactNode }) {
  return (
    <section className={styles.mine} aria-labelledby="nas-minhas-pokedex">
      <h2 id="nas-minhas-pokedex" className={styles.title}>
        Nas minhas Pokédex
      </h2>
      {children}
    </section>
  );
}

function Row({ collection, state, species }: { collection: OwnedPokedex; state: SpeciesInCollection; species: Species }) {
  const positionHref = speciesPositionHref(collection.id, species.generationCode, species.nationalNumber, false);
  const conquerHref = speciesPositionHref(collection.id, species.generationCode, species.nationalNumber, true);
  const rep = state.kind === "conquered" ? state.representative : null;
  const cardUrl = rep ? cardFrontUrl(SUPABASE_URL, rep.imagePath) : null;
  const repDetail = rep ? [rep.setCode, rep.collectorNumber].filter(Boolean).join(" ") : "";
  // Mesma condição da grade para abrir o painel de vínculo (flag PKX + coleção ativa).
  const canConquer = state.kind === "ready" && !collection.archived && POKEDEX_COLLECTION_ENABLED;
  // Arquivada: só consulta, sem atalhos (D3). Fora do objetivo/erro: não há posição a mostrar.
  const showPositionLink = !collection.archived && (state.kind === "conquered" || state.kind === "elsewhere" || state.kind === "none");

  return (
    <li className={styles.row} data-kind={state.kind} data-archived={collection.archived || undefined}>
      <span className={styles.mark} aria-hidden="true">
        {cardUrl ? (
          // eslint-disable-next-line @next/next/no-img-element -- miniatura pública do bucket de frentes, mesmo padrão da grade
          <img src={cardUrl} alt="" width={40} height={56} loading="lazy" decoding="async" className={styles.card} />
        ) : (
          <StateIcon kind={state.kind} />
        )}
      </span>
      <div className={styles.body}>
        <p className={styles.name}>
          <span className={styles.nameText}>{collection.name}</span>
          {collection.archived ? <span className={styles.tag}>Arquivada</span> : null}
        </p>
        <p className={styles.status}>
          {speciesStateText(state, generationTitle(species.generationCode))}
          {repDetail ? <span className={styles.detail}> ({repDetail})</span> : null}
        </p>
      </div>
      {canConquer ? (
        <Button asChild size="sm" className={`${styles.action} min-h-11 gap-1.5 rounded-full px-4 md:min-h-9`}>
          <Link href={conquerHref} aria-label={`Conquistar ${species.speciesName} em ${collection.name}`}>
            Conquistar nesta coleção
            <ArrowRight className="h-4 w-4" aria-hidden="true" />
          </Link>
        </Button>
      ) : showPositionLink ? (
        <Link href={positionHref} className={styles.positionLink} aria-label={`Ver ${species.speciesName} em ${collection.name}`}>
          Ver na coleção
        </Link>
      ) : null}
    </li>
  );
}

function StateIcon({ kind }: { kind: SpeciesInCollection["kind"] }) {
  switch (kind) {
    case "conquered":
      return <Check className={styles.icon} strokeWidth={2.75} />;
    case "ready":
      return <Layers className={styles.icon} />;
    case "elsewhere":
      return <ArrowLeftRight className={styles.icon} />;
    case "none":
      return <CircleDashed className={styles.icon} />;
    case "outside":
      return <CircleSlash className={styles.icon} />;
    default:
      return <AlertTriangle className={styles.icon} />;
  }
}

/** Esqueleto do <Suspense>: mesma moldura, sem números inventados. */
export function SpeciesInMyPokedexSkeleton() {
  return (
    <section className={styles.mine} aria-labelledby="nas-minhas-pokedex" aria-busy="true">
      <h2 id="nas-minhas-pokedex" className={styles.title}>
        Nas minhas Pokédex
      </h2>
      <div className={styles.skeletonRow} aria-hidden="true">
        <span className={styles.skeletonMark} />
        <span className={styles.skeletonLines}>
          <span />
          <span />
        </span>
      </div>
      <span className={styles.srOnly}>Carregando a situação nas suas coleções…</span>
    </section>
  );
}
