"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { type MouseEvent, useEffect, useRef, useState, useTransition } from "react";
import { AlertTriangle, Archive, Info, Link2, Loader2 } from "lucide-react";
import { loadMoreMissing } from "@/app/pokedex/meu-progresso/[id]/faltam/actions";
import { PokedexBulkLauncher } from "@/components/colecoes/colecoes/pokedex-bulk-link";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { PokemonTypeSprite, PokemonTypeStyles, pokemonTypeSymbolId } from "@/components/pokedex/pokemon-type-assets";
import { SpeciesArtwork } from "@/components/pokedex/species-artwork";
import { Button } from "@/components/ui/button";
import colecoesStyles from "@/components/colecoes/colecoes/colecoes.module.css";
import galleryStyles from "@/components/colecoes/colecoes/collection-hero.module.css";
import pkxStyles from "@/components/colecoes/colecoes/pokedex.module.css";
import speciesStyles from "@/components/pokedex/species-grid.module.css";
import { formatDex, generationTitle, pokedexHref } from "@/lib/colecoes/pokedex";
import { speciesArtworkUrl } from "@/lib/pokedex/artwork";
import {
  HELD_UNLINKED_NOTICE,
  type MissingPage,
  type MissingPosition,
  type MissingTypes,
  SITUATION_HINT,
  SITUATION_LABEL,
  SITUATION_SHORT,
  type Situation,
  appendPage,
  copiesLine,
  emptyListText,
  hiddenArchived,
  missingCardLabel,
  nextMissingOffset,
  othersOverflow,
} from "@/lib/pokedex/missing";
import { myPokedexCollectionHref } from "@/lib/pokedex/my-collection";
import styles from "./missing.module.css";

const N = new Intl.NumberFormat("pt-BR");

type Tab = { situation: Situation; count: number; href: string };
type Chip = { code: string | null; title: string; region: string | null; count: number; missing: number; href: string };

/**
 * P8-B — conteúdo de "O que falta" na gramática da Minha Pokédex: régua com a marca dourada
 * (`gallery`), cabeçalho da galeria com as ações e as abas de texto (situações), trilho de
 * gerações (`genRail`/`genChip`) e a grade com os cards da Pokédex Nacional (`species-grid`).
 * Trocar filtro navega com transição (a grade fica ocupada até a resposta, sem piscar vazio).
 * Nenhuma escrita nova: "pronto" abre o lote existente; cada card leva à posição na coleção.
 */
export function MissingBrowser({
  collectionId,
  situation,
  generation,
  tabs,
  chips,
  unidentified,
  initial,
  initialTypes,
  retryHref,
}: {
  collectionId: string;
  situation: Situation;
  generation: string | null;
  tabs: Tab[];
  chips: Chip[];
  unidentified: string | null;
  initial: MissingPage | null;
  initialTypes: Record<number, MissingTypes>;
  retryHref: string;
}) {
  const router = useRouter();
  const tabsRef = useRef<HTMLElement>(null);
  // Celular: as abas rolam na horizontal; a ativa entra na faixa visível sem mover a página.
  useEffect(() => {
    const nav = tabsRef.current;
    const active = nav?.querySelector<HTMLElement>('[aria-current="page"]');
    if (!nav || !active || nav.scrollWidth <= nav.clientWidth) return;
    const overflowRight = active.offsetLeft + active.offsetWidth - (nav.scrollLeft + nav.clientWidth);
    if (overflowRight > 0) nav.scrollLeft += overflowRight + 8;
    else if (active.offsetLeft < nav.scrollLeft) nav.scrollLeft = active.offsetLeft;
  }, [situation]);
  const [navigating, startNavigation] = useTransition();
  const [loading, startLoading] = useTransition();
  const [items, setItems] = useState<MissingPosition[]>(initial?.items ?? []);
  const [types, setTypes] = useState<Record<number, MissingTypes>>(initialTypes);
  const [total, setTotal] = useState<number>(initial?.total ?? 0);
  const [moreError, setMoreError] = useState(false);
  const collectionBase = myPokedexCollectionHref(collectionId);
  const genTitle = generation ? generationTitle(generation) : null;
  const offset = nextMissingOffset(items.length, total);

  const go = (event: MouseEvent<HTMLAnchorElement>, href: string) => {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || event.button !== 0) return;
    event.preventDefault();
    startNavigation(() => router.push(href, { scroll: false }));
  };

  const loadMore = () => {
    if (offset === null || loading) return;
    setMoreError(false);
    startLoading(async () => {
      const result = await loadMoreMissing({ collectionId, situation, generation, offset }).catch(() => ({ ok: false }) as const);
      if (!result.ok) {
        setMoreError(true);
        return;
      }
      setItems((current) => appendPage(current, result.page.items));
      setTypes((current) => ({ ...current, ...result.types }));
      setTotal(result.page.total);
    });
  };

  return (
    <section className={`${galleryStyles.gallery} ${pkxStyles.gallery}`} aria-labelledby="faltam-lista" aria-busy={navigating || undefined}>
      <div className={galleryStyles.galleryHead}>
        <div className={galleryStyles.galleryHeadText}>
          <h2 id="faltam-lista" className={galleryStyles.galleryTitle}>
            {SITUATION_LABEL[situation]}
            {genTitle ? <span className={styles.titleGen}> · {genTitle}</span> : null}
          </h2>
          <p className={galleryStyles.galleryMeta}>{SITUATION_HINT[situation]}</p>
        </div>
        <div className={galleryStyles.galleryTools}>
          {navigating ? <Loader2 className={`${styles.pending} h-4 w-4 animate-spin`} aria-label="Atualizando" /> : null}
          {situation === "AVAILABLE" && total > 0 && initial ? (
            <PokedexBulkLauncher collectionId={collectionId} generation={generation} label={genTitle ? `Completar a ${genTitle} com o acervo` : "Completar com o acervo"} />
          ) : null}
          <nav ref={tabsRef} className={`${colecoesStyles.filterTabs} ${styles.tabs}`} aria-label="Situação">
            {tabs.map((tab) => (
              <Link
                key={tab.situation}
                href={tab.href}
                scroll={false}
                onClick={(event) => go(event, tab.href)}
                className={`${colecoesStyles.filterTab} ${styles.tab}`}
                aria-current={tab.situation === situation ? "page" : undefined}
                aria-label={`${SITUATION_LABEL[tab.situation]}: ${N.format(tab.count)} Pokémon`}
              >
                {SITUATION_SHORT[tab.situation]}
                <span className={colecoesStyles.filterTabCount}>{N.format(tab.count)}</span>
              </Link>
            ))}
          </nav>
        </div>
      </div>

      <nav className={pkxStyles.genRail} aria-label="Geração">
        {chips.map((chip) => (
          <Link
            key={chip.code ?? "todas"}
            href={chip.href}
            scroll={false}
            onClick={(event) => go(event, chip.href)}
            className={pkxStyles.genChip}
            aria-current={chip.code === generation ? "page" : undefined}
            aria-label={`${chip.code ? generationTitle(chip.code) : "Todas as gerações"}${chip.region ? `, ${chip.region}` : ""}: ${N.format(chip.count)} de ${N.format(chip.missing)} Pokémon que faltam`}
          >
            <span className={pkxStyles.genChipBody} aria-hidden="true">
              <span className={pkxStyles.genChipHead}>
                <span className={pkxStyles.genChipTitle}>{chip.title}</span>
                {chip.region ? <span className={pkxStyles.genChipRegion}>{chip.region}</span> : null}
              </span>
              <span className={pkxStyles.genChipNumbers}>
                <span className={pkxStyles.genChipMeta}>
                  {N.format(chip.count)} de {N.format(chip.missing)}
                </span>
              </span>
              <span className={pkxStyles.genChipTrack}>
                <span className={pkxStyles.genChipFill} style={{ width: `${chip.missing > 0 ? Math.round((chip.count / chip.missing) * 100) : 0}%` }} />
              </span>
            </span>
          </Link>
        ))}
      </nav>

      {unidentified ? (
        <p className={pkxStyles.notice}>
          <Info className="mt-0.5 h-4 w-4 shrink-0" aria-hidden="true" />
          {unidentified}
        </p>
      ) : null}

      <div className={styles.body} data-pending={navigating || undefined}>
        {initial === null ? (
          <div className={styles.error} role="alert">
            <AlertTriangle className="h-4 w-4 shrink-0" aria-hidden="true" />
            <div>
              <p>Não conseguimos carregar esta lista agora. Seu progresso não mudou.</p>
              <Link href={retryHref} className={styles.inlineLink} onClick={(event) => go(event, retryHref)}>
                Tentar novamente
              </Link>
            </div>
          </div>
        ) : items.length === 0 ? (
          <p className={styles.empty}>{emptyListText(situation, genTitle)}</p>
        ) : (
          <div data-pk-types="">
            <PokemonTypeStyles />
            <PokemonTypeSprite />
            <ul className={speciesStyles.grid} aria-label={`${SITUATION_LABEL[situation]}: ${N.format(total)} Pokémon`}>
              {items.map((item, index) => (
                <MissingCard
                  key={item.positionId}
                  item={item}
                  types={types[item.number]}
                  priority={index < 6}
                  collectionId={collectionId}
                  collectionBase={collectionBase}
                />
              ))}
            </ul>
            <div className={styles.more}>
              <p className={styles.moreCount} aria-live="polite">
                Mostrando {N.format(items.length)} de {N.format(total)}
              </p>
              {moreError ? (
                <p className={styles.moreError} role="alert">
                  Não conseguimos carregar mais agora.
                </p>
              ) : null}
              {offset !== null ? (
                <Button variant="outline" className="min-h-11 rounded-full px-5 md:min-h-9" onClick={loadMore} disabled={loading} aria-busy={loading || undefined}>
                  {loading ? <Loader2 className="mr-1.5 h-4 w-4 animate-spin" aria-hidden="true" /> : null}
                  {loading ? "Carregando…" : moreError ? "Tentar de novo" : "Mostrar mais"}
                </Button>
              ) : null}
            </div>
          </div>
        )}
      </div>
    </section>
  );
}

/** Card no padrão da Pokédex Nacional (`species-grid`): placa com número de contorno, arte, nome e tipos; o card inteiro leva à posição na coleção. */
function MissingCard({
  item,
  types,
  priority,
  collectionId,
  collectionBase,
}: {
  item: MissingPosition;
  types: MissingTypes | undefined;
  priority: boolean;
  collectionId: string;
  collectionBase: string;
}) {
  const art = speciesArtworkUrl(item.artworkPath);
  const copies = copiesLine(item);
  const overflow = othersOverflow(item);
  const hidden = hiddenArchived(item);
  const openHref = pokedexHref(collectionId, "faltam", item.generationCode || null, item.number, collectionBase);
  return (
    <li className={speciesStyles.item}>
      <Link
        href={openHref}
        className={speciesStyles.card}
        data-t1={types?.primaryCode}
        data-t2={types?.secondaryCode ?? undefined}
        aria-label={missingCardLabel(item, types)}
      >
        <span className={speciesStyles.plate} aria-hidden="true">
          <span className={speciesStyles.number}>{formatDex(item.number)}</span>
          <span className={speciesStyles.floor} />
          <span className={speciesStyles.art}>
            {art ? (
              <SpeciesArtwork src={art} priority={priority} className={speciesStyles.artImage} fallbackClassName={speciesStyles.fallback} />
            ) : (
              <Pokeball className={speciesStyles.fallback} strokeWidth={1.25} />
            )}
          </span>
        </span>
        <span className={speciesStyles.meta} aria-hidden="true">
          <span className={speciesStyles.name} title={item.speciesName}>
            {item.speciesName}
          </span>
          {types ? (
            <span className={speciesStyles.types}>
              <TypeChip code={types.primaryCode} label={types.primaryLabel} />
              {types.secondaryCode && types.secondaryLabel ? <TypeChip code={types.secondaryCode} label={types.secondaryLabel} secondary /> : null}
            </span>
          ) : null}
          {copies ? <span className={styles.detail}>{copies}</span> : null}
          {item.situation === "ELSEWHERE" && item.others.length > 0 ? (
            <span className={styles.others}>
              {item.others.map((other, index) => (
                <span key={`${other.name}-${index}`} className={styles.other}>
                  <span className={styles.otherName}>{other.name}</span>
                  {other.archived ? (
                    <span className={styles.archived}>
                      <Archive className="h-3 w-3" aria-hidden="true" />
                      arquivada
                    </span>
                  ) : null}
                </span>
              ))}
              {overflow > 0 ? (
                <span className={styles.otherMore}>
                  +{N.format(overflow)} {overflow === 1 ? "outra" : "outras"}
                  {hidden > 0 ? ` (${N.format(hidden)} arquivada${hidden === 1 ? "" : "s"})` : ""}
                </span>
              ) : null}
            </span>
          ) : null}
          {item.heldUnlinked ? (
            <span className={styles.held}>
              <Link2 className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
              <span>{HELD_UNLINKED_NOTICE}</span>
            </span>
          ) : null}
        </span>
      </Link>
    </li>
  );
}

function TypeChip({ code, label, secondary = false }: { code: string; label: string; secondary?: boolean }) {
  return (
    <span className={secondary ? `${speciesStyles.chip} ${speciesStyles.chipSecondary}` : speciesStyles.chip}>
      <svg className={speciesStyles.chipIcon} aria-hidden="true" focusable="false">
        <use href={`#${pokemonTypeSymbolId(code)}`} />
      </svg>
      {label}
    </span>
  );
}
