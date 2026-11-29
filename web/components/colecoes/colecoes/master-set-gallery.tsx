import type { ReactNode } from "react";
import Link from "next/link";
import { AlertTriangle, Check, Sparkles, Trophy } from "lucide-react";
import { Button } from "@/components/ui/button";
import { CardZoomProvider, CardZoomTrigger } from "@/components/card/card-zoom";
import { PRIORITY_CARD_COUNT, cardFrontUrl, formatCollectorNumber, formatCount } from "@/lib/colecoes/acervo";
import { type PositionFilter, collectionHref } from "@/lib/colecoes/colecoes";
import {
  MASTER_SET_ADD_FROM_ACERVO_ENABLED,
  type MasterSetPosition,
  type MasterSetPositionsPage,
  finishBadge,
  masterSetTotalPages,
  positionStatusText,
} from "@/lib/colecoes/master-set";
import { CARD_GRID_SIZES as GRID_SIZES, CardArt } from "../acervo/card-art";
import acervoStyles from "../acervo/acervo.module.css";
import { ManageCopiesButton } from "./collection-manage";
import styles from "./colecoes.module.css";
import { AddFromAcervoButton, OutOfScopeSection } from "./master-set-client";
import msStyles from "./master-set.module.css";
import freeStyles from "./free-collection.module.css";
import { VariantPriceSummary } from "@/components/card/variant-price-summary";
import { priceAccessibleText } from "@/lib/pricing/variant-pricing";
import type { PositionPrice, PositionPrices } from "@/lib/pricing/position-pricing-queries";
import { WishButton, wishHostClass } from "@/components/wishlist/wish-button";
import { CardFavoriteButton, favoriteHostClass } from "@/components/favorites/card-favorite-button";
import { CardFavoritesController } from "@/components/favorites/card-favorites-controller";
import { WishlistController } from "@/components/wishlist/wishlist-controller";
import { wishFinishKey, wishPositionKey } from "@/lib/wishlist/wishlist";

const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL;

/**
 * Grade do Master Set (MASTER-SET-FRONTEND-PHASE-02), Server Component.
 *
 * Mesma grade, arte, ampliação e etiquetas da coleção de Set padrão; cada item
 * é uma POSIÇÃO (carta + acabamento, ou carta secreta genérica) vinda de
 * 5189/5198 — uma página por vez (`?pagina=`), nunca o Set inteiro. Idioma,
 * contexto de edição e impressão não multiplicam posições (C-187): a grade só
 * mostra o que o banco devolve. O acabamento aparece como uma linha discreta
 * sob o número da carta.
 *
 * V1-11 W3: marcador da Lista de desejos por POSIÇÃO (carta + acabamento), no canto
 * superior esquerdo (Card Grid UX). Só aparece quando a leitura do estado respondeu
 * (`wishedPositions` ≠ `null`); a decisão de variante fica restrita ao acabamento.
 */
export function MasterSetGallery({
  collectionId,
  collectionName,
  filter,
  page,
  positions,
  outOfScopeCount,
  setCode,
  manageable,
  prices = null,
  priceNow = 0,
  wishedPositions = null,
  favoriteCards = null,
  hrefFor = null,
  showQuantities = true,
}: {
  collectionId: string;
  collectionName: string;
  filter: PositionFilter;
  page: number;
  positions: MasterSetPositionsPage | null;
  outOfScopeCount: number | null;
  setCode: string | null;
  /** Coleção ativa com gerenciamento ligado: botões de exemplares/adicionar. */
  manageable: boolean;
  /** V1-09 Fase B: preço por posição (chave = `positionKey`). */
  prices?: PositionPrices | null;
  priceNow?: number;
  /** V1-11 W3: posições (carta|acabamento) com desejo. `null` = sem leitura → sem marcador. */
  wishedPositions?: ReadonlySet<string> | null;
  /** V1-10 (extensão): cartas favoritas entre as exibidas — o Favorito é da CARTA, igual em qualquer acabamento (C-82). */
  favoriteCards?: ReadonlySet<string> | null;
  /**
   * V1-13 · E3-6: links da grade (abas, páginas, "tentar de novo") de outra
   * rota — a coleção compartilhada. `null` = rota do titular, como sempre.
   */
  hrefFor?: ((filter: PositionFilter, page: number) => string) | null;
  /** V1-13 · E3-6: `false` = sem "×N" (participante não vê quantidades de exemplares). */
  showQuantities?: boolean;
}) {
  const pages = positions ? masterSetTotalPages(positions.total) : 1;
  const href = hrefFor ?? ((f: PositionFilter, p: number) => pageHref(collectionId, f, p));
  const retryHref = href(filter, page);

  return (
    <>
      {positions === null ? (
        <ReadError retryHref={retryHref} />
      ) : positions.items.length === 0 ? (
        <MasterEmpty filter={filter} collectionName={collectionName} href={href} />
      ) : (
        <>
          <CardZoomProvider>
            <FavoriteGrid enabled={favoriteCards !== null}>
            <WishGrid enabled={wishedPositions !== null}>
              <ul className={acervoStyles.grid} aria-label="Posições do Master Set">
                {positions.items.map((position, index) => (
                  <li key={position.key}>
                    <MasterTile
                      collectionId={collectionId}
                      position={position}
                      priority={page === 1 && index < PRIORITY_CARD_COUNT}
                      setCode={setCode}
                      manageable={manageable}
                      price={prices?.[position.key] ?? null}
                      priceNow={priceNow}
                      wished={positionWished(position, wishedPositions)}
                      favorite={favoriteCards ? favoriteCards.has(position.cardId.toLowerCase()) : undefined}
                      showQuantities={showQuantities}
                    />
                  </li>
                ))}
              </ul>
            </WishGrid>
            </FavoriteGrid>
          </CardZoomProvider>
          {pages > 1 ? <Pager href={href} filter={filter} page={page} pages={pages} /> : null}
        </>
      )}
      {outOfScopeCount !== null && outOfScopeCount > 0 ? (
        <OutOfScopeSection collectionId={collectionId} total={outOfScopeCount} />
      ) : null}
    </>
  );
}

function WishGrid({ enabled, children }: { enabled: boolean; children: ReactNode }) {
  return enabled ? <WishlistController>{children}</WishlistController> : <>{children}</>;
}

/** V1-10 (extensão): o mesmo controlador dos corações do Acervo e da Pesquisa (mesma carta em vários acabamentos = pintadas juntas). */
function FavoriteGrid({ enabled, children }: { enabled: boolean; children: ReactNode }) {
  return enabled ? <CardFavoritesController>{children}</CardFavoritesController> : <>{children}</>;
}

/** Estado do marcador da posição; `undefined` = sem marcador (sem leitura ou acabamento inválido). */
function positionWished(position: MasterSetPosition, wishedPositions: ReadonlySet<string> | null): boolean | undefined {
  if (!wishedPositions) return undefined;
  const finish = wishFinishKey(position.variantTypeId);
  return finish ? wishedPositions.has(wishPositionKey(position.cardId, finish)) : undefined;
}

function MasterTile({
  collectionId,
  position,
  priority,
  setCode,
  manageable,
  price,
  priceNow,
  wished,
  favorite,
  showQuantities,
}: {
  collectionId: string;
  position: MasterSetPosition;
  priority: boolean;
  setCode: string | null;
  manageable: boolean;
  /** Preço da única variante desta posição (carta + acabamento). */
  price: PositionPrice | null;
  priceNow: number;
  /** V1-11 W3: estado do marcador da Lista de desejos; `undefined` = sem marcador. */
  wished?: boolean;
  /** V1-10 (extensão): estado do Favorito da carta; `undefined` = sem coração. */
  favorite?: boolean;
  showQuantities: boolean;
}) {
  const number = formatCollectorNumber(position.collectorNumber, position.collectorTotal);
  const caption = setCode ? `${setCode.toUpperCase()} · ${number}` : number;
  const imageUrl = cardFrontUrl(SUPABASE_URL, position.imagePath);
  const finish = finishBadge(position);
  const canAdd =
    MASTER_SET_ADD_FROM_ACERVO_ENABLED && manageable && !position.isSatisfied && position.copiesAvailable > 0;
  const shownPrice = position.isSatisfied ? price : null;
  const wishFinish = wishFinishKey(position.variantTypeId);

  return (
    <article
      className={[acervoStyles.tile, wished === undefined ? null : wishHostClass, favorite === undefined ? null : favoriteHostClass].filter(Boolean).join(" ")}
      aria-label={[
        `${position.cardName}, ${caption}, ${position.isSecret ? "carta secreta, " : ""}${finish}, ${positionStatusText(position)}`,
        shownPrice ? priceAccessibleText(shownPrice.price, priceNow) : null,
      ]
        .filter(Boolean)
        .join(", ")}
    >
      <div className={acervoStyles.artWrap}>
        <CardZoomTrigger id={position.key} imageUrl={imageUrl} name={position.cardName} className={styles.zoomTrigger}>
          <div className={position.isSatisfied ? acervoStyles.art : `${acervoStyles.art} ${styles.missing}`}>
            <CardArt src={imageUrl} alt="" name={position.cardName} caption={caption} priority={priority} sizes={GRID_SIZES} />
            {!position.isSatisfied ? (
              <span
                className={position.copiesAvailable > 0 ? `${styles.missingTag} ${styles.availableTag}` : styles.missingTag}
                aria-hidden="true"
              >
                {position.copiesAvailable > 0 ? "No seu acervo" : "Falta"}
              </span>
            ) : null}
          </div>
        </CardZoomTrigger>
        {wished !== undefined && wishFinish ? (
          <WishButton
            cardId={position.cardId}
            finish={wishFinish}
            cardName={`${position.cardName} (${caption} · ${finish})`}
            isWished={wished}
          />
        ) : null}
        {favorite !== undefined ? (
          <CardFavoriteButton
            cardId={position.cardId}
            cardName={`${position.cardName} (${caption} · ${finish})`}
            isFavorite={favorite}
            indicator="corner"
          />
        ) : null}
        {shownPrice ? (
          // V1-09 Fase B: etiqueta da variante desta posição (carta + acabamento) — nunca de outro acabamento.
          <VariantPriceSummary
            price={shownPrice.price}
            cardName={position.cardName}
            variantName={shownPrice.variantLabel}
            languageCode={shownPrice.languageCode}
            now={priceNow}
            interactive
            appearance="overlay"
            className={`${acervoStyles.priceTag} ${freeStyles.priceTagButton}`}
            glyphClassName={acervoStyles.priceTagGlyph}
          />
        ) : null}
        {showQuantities && position.copiesInCollection > 1 ? (
          <span className={favorite === undefined ? acervoStyles.qty : `${acervoStyles.qty} ${styles.qtyBelowFavorite}`} aria-hidden="true">
            ×{formatCount(position.copiesInCollection)}
          </span>
        ) : null}
        {manageable && setCode && position.copiesInCollection > 0 ? (
          <ManageCopiesButton
            target={{
              query: { kind: "set_card", setCode, collectorNumber: position.collectorNumber },
              cardName: position.cardName,
              caption,
              imageUrl,
            }}
          />
        ) : null}
      </div>
      <div className={acervoStyles.meta}>
        <div className={acervoStyles.name} aria-hidden="true">
          {position.cardName}
        </div>
        <div className={acervoStyles.sub} aria-hidden="true">
          <span>{caption}</span>
          {position.isSatisfied ? (
            <span className={acervoStyles.tag}>
              <Check className="mr-0.5 inline h-3 w-3" />
              Tenho
            </span>
          ) : null}
        </div>
        <div className={msStyles.finishLine} data-secret={position.isSecret || undefined} aria-hidden="true">
          {position.isSecret ? <Sparkles className={msStyles.secretIcon} /> : null}
          <span className={msStyles.finishText}>
            {position.isSecret && position.variantTypeId === null ? `Secreta · ${finish.toLowerCase()}` : finish}
          </span>
        </div>
        {canAdd ? (
          <AddFromAcervoButton
            collectionId={collectionId}
            cardId={position.cardId}
            variantTypeId={position.variantTypeId}
            cardName={position.cardName}
            caption={caption}
            finish={finish}
            imageUrl={imageUrl}
            available={position.copiesAvailable}
          />
        ) : null}
      </div>
    </article>
  );
}

function pageHref(collectionId: string, filter: PositionFilter, page: number): string {
  const base = collectionHref(collectionId, filter);
  if (page <= 1) return base;
  return `${base}${base.includes("?") ? "&" : "?"}pagina=${page}`;
}

function Pager({ href, filter, page, pages }: { href: (filter: PositionFilter, page: number) => string; filter: PositionFilter; page: number; pages: number }) {
  const current = Math.min(page, pages);
  return (
    <nav className={acervoStyles.pagination} aria-label="Páginas do Master Set">
      {current > 1 ? (
        <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
          <Link href={href(filter, current - 1)} scroll={false}>
            Anterior
          </Link>
        </Button>
      ) : null}
      <span aria-current="page">
        Página {formatCount(current)} de {formatCount(pages)}
      </span>
      {current < pages ? (
        <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
          <Link href={href(filter, current + 1)} scroll={false}>
            Próxima
          </Link>
        </Button>
      ) : null}
    </nav>
  );
}

function MasterEmpty({ filter, collectionName, href }: { filter: PositionFilter; collectionName: string; href: (filter: PositionFilter, page: number) => string }) {
  if (filter === "faltam") {
    return (
      <section className={acervoStyles.state} aria-labelledby="master-completo">
        <div className={acervoStyles.stateIcon} aria-hidden="true">
          <Trophy className="h-6 w-6" />
        </div>
        <h2 id="master-completo" className={acervoStyles.stateTitle}>
          Master Set completo
        </h2>
        <p className={acervoStyles.stateText}>
          {collectionName} tem todas as posições do objetivo — cada carta em cada acabamento escolhido.
        </p>
      </section>
    );
  }
  if (filter === "tenho") {
    return (
      <section className={acervoStyles.state} aria-labelledby="master-vazio">
        <h2 id="master-vazio" className={acervoStyles.stateTitle}>
          Nenhuma posição preenchida ainda
        </h2>
        <p className={acervoStyles.stateText}>
          As cartas que entrarem nesta coleção no acabamento certo aparecem aqui. Veja em “Faltam” o que ainda precisa.
        </p>
        <Button asChild variant="outline" className={acervoStyles.stateAction}>
          <Link href={href("faltam", 1)}>Ver o que falta</Link>
        </Button>
      </section>
    );
  }
  return (
    <section className={acervoStyles.state} aria-labelledby="master-sem-posicoes">
      <h2 id="master-sem-posicoes" className={acervoStyles.stateTitle}>
        Esta página não tem posições
      </h2>
      <p className={acervoStyles.stateText}>O objetivo pode ter mudado. Volte ao início da coleção.</p>
      <Button asChild variant="outline" className={acervoStyles.stateAction}>
        <Link href={href("todas", 1)}>Ver a coleção</Link>
      </Button>
    </section>
  );
}

function ReadError({ retryHref }: { retryHref: string }) {
  return (
    <section className={acervoStyles.state} role="alert" aria-labelledby="master-erro">
      <div className={`${acervoStyles.stateIcon} ${acervoStyles.stateIconDanger}`} aria-hidden="true">
        <AlertTriangle className="h-6 w-6" />
      </div>
      <h2 id="master-erro" className={acervoStyles.stateTitle}>
        Não conseguimos carregar as posições
      </h2>
      <p className={acervoStyles.stateText}>Nada foi perdido. Tente novamente em instantes.</p>
      <Button asChild className={acervoStyles.stateAction}>
        <Link href={retryHref} prefetch={false}>
          Tentar novamente
        </Link>
      </Button>
    </section>
  );
}
