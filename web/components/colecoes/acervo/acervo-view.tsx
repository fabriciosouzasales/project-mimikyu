import Link from "next/link";
import { Suspense } from "react";
import { AlertTriangle, Box, Globe, Layers, MapPinOff, PackageOpen, SearchX, X } from "lucide-react";
import { AcervoReportsAction } from "@/components/reports/acervo-reports-action";
import { AcervoTradeTrigger } from "./trade-panel";
import { Button } from "@/components/ui/button";
import {
  type AcervoState,
  PRIORITY_CARD_COUNT,
  acervoHref,
  cardFrontUrl,
  formatCollectorNumber,
  formatItemKey,
  formatCount,
  hasActiveFilters,
  pluralize,
  resultSummary,
  storageMatchAccessible,
  storageMatchLabel,
  storageScopeSummary,
  totalPages,
  variantName,
  withoutDetail,
} from "@/lib/colecoes/acervo";
import type { AddLanguage } from "@/lib/colecoes/acervo-add";
import { scopeOf, scopeSignature } from "@/lib/colecoes/acervo-move";
import type { CopyStorageContext } from "@/lib/colecoes/storage-locations-queries";
import {
  type StorageEmptyReason,
  type StorageFilterStatus,
  storageEmptyReason,
  storageFilterChipLabel,
  storageFilterName,
  storageFilterStatus,
} from "@/lib/colecoes/acervo-storage-filter";
import { LOCAIS_PATH, type StorageLocation } from "@/lib/colecoes/storage-locations";
import type {
  AcervoFilterOptions,
  AcervoItem,
  AcervoItemDetail,
  AcervoItemsPage,
  AcervoSummary,
} from "@/lib/colecoes/acervo-queries";
import { AcervoAddActions } from "./acervo-add";
import { AcervoDetailSheet } from "./acervo-detail-sheet";
import {
  AcervoSelectionBar,
  AcervoSelectionProvider,
  AcervoSelectionToggle,
  AcervoTileShell,
  HiddenWhileSelecting,
} from "./acervo-selection";
import { CardFavoriteButton, favoriteHostClass } from "@/components/favorites/card-favorite-button";
import { CardFavoritesController } from "@/components/favorites/card-favorites-controller";
import type { VariantFavorite } from "@/lib/favorites/card-favorites";
import { WishButton, wishHostClass } from "@/components/wishlist/wish-button";
import { WishlistController } from "@/components/wishlist/wishlist-controller";
import { AcervoToolbar } from "./acervo-toolbar";
import { CARD_GRID_SIZES as GRID_SIZES, CardArt } from "./card-art";
import { CardFinishLayers, finishDataAttribute } from "./card-finish-layers";
import { FinishPointer } from "./finish-pointer";
import { CopyQuantityControl } from "./copy-quantity-control";
import { CopyStorageList } from "./copy-storage-list";
import { CardSpeciesLink } from "./card-species-link";
import { AcervoPriceCompact, AcervoPriceTag } from "./acervo-price";
import { type VariantPrice, priceAccessibleText } from "@/lib/pricing/variant-pricing";
import {
  type ConditionTally,
  GRID_CONDITION_CHIPS_NARROW,
  type GridConditionDisplay,
  conditionDistributionAccessible,
  conditionDistributionText,
  conditionGroupKey,
  gridConditionDisplay,
} from "@/lib/colecoes/condition-distribution";
import regionStyles from "../colecoes/library-modes.module.css";
import styles from "./acervo.module.css";
import selectionStyles from "./acervo-selection.module.css";
import conditionStyles from "./copy-storage.module.css";

const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL;

/**
 * Meu acervo — composição da página (Server Component).
 *
 * Camadas, na ordem de percepção: título e números do acervo → busca/filtros →
 * as cartas. Cada carta é um link para o detalhe (`?carta=`); o painel abre
 * por cima da mesma lista, renderizado no servidor.
 *
 * Estados (B6): vazio (acervo novo), sem resultados (filtros), erro de leitura
 * (com "Tentar novamente" — nunca uma lista vazia enganosa) e carregando
 * (`loading.tsx`, esqueleto no formato final).
 *
 * Cadastro (MY-INVENTORY-ACTIONS-01): "Adicionar cartas" e "Adicionar um Set
 * inteiro" (`acervo-add.tsx`), no cabeçalho ou no estado vazio. Só aparecem
 * quando há idiomas disponíveis para cadastro (sem eles a gravação não teria
 * como funcionar). Coleção e local continuam fora: nada visível finge funcionar.
 *
 * Localização física (WHERE-04): filtro "Localização física" na barra, aplicado
 * pelo banco (5220) junto com os demais. Com ele ativo, cada carta mostra
 * "2 aqui · 5 no total" (filtrado × possuído — o possuído nunca é trocado pelo
 * filtrado) e o escopo traz o total de exemplares de todas as páginas
 * (`total_copies`). O detalhe continua com todos os exemplares, destacando os
 * que estão no local filtrado.
 */
export function AcervoView({
  state,
  summary,
  page,
  options,
  detail,
  addLanguages,
  storage = null,
  locations = null,
  prices = null,
  priceNow = 0,
  favorites = null,
  wishedVariants = null,
  conditionMix = null,
}: {
  state: AcervoState;
  summary: AcervoSummary | null;
  page: AcervoItemsPage | null;
  options: AcervoFilterOptions | null;
  /** `undefined` = sem detalhe pedido ou grupo não encontrado; `null` = falha de leitura. */
  detail: AcervoItemDetail | null | undefined;
  /** Idiomas aceitos no cadastro; vazio = ações de adicionar indisponíveis (não aparecem). */
  addLanguages: AddLanguage[];
  /** WHERE-03: local de cada exemplar e locais do usuário (só com o detalhe aberto). */
  storage?: CopyStorageContext | null;
  /** WHERE-04: locais do usuário (5219) para o filtro; `null` = lista indisponível. */
  locations?: StorageLocation[] | null;
  /** V1-09: preço NM por variante (3983) da página e do detalhe; `null` = leitura indisponível. */
  prices?: Map<string, VariantPrice> | null;
  /** Instante de referência da regra de 14 dias (servidor → mesmo texto na hidratação). */
  priceNow?: number;
  /** V1-10: carta e estado favorito por variante (5336); `null` = leitura indisponível (sem corações). */
  favorites?: Map<string, VariantFavorite> | null;
  /** V1-11 W1: variantes com algum desejo (5346); `null` = leitura indisponível (sem marcadores). */
  wishedVariants?: Set<string> | null;
  /**
   * V1-16 UX-C: condições por grupo (variante + idioma) sobre todos os exemplares
   * da identidade (D2), inclusive grupos todos NM (UX-C CORRECTION-01, substitui a D1).
   * Grupo ausente = leitura indisponível, incompleta ou incoerente (sem chips).
   * `null` = leitura indisponível ou incompleta (grade sem chips).
   */
  conditionMix?: Map<string, ConditionTally> | null;
}) {
  const canAdd = addLanguages.length > 0;
  const isEmptyAcervo = summary !== null && summary.totalCopies === 0;
  const filtered = hasActiveFilters(state);
  const pages = page ? totalPages(page.totalGroups) : 1;
  const closeHref = acervoHref(withoutDetail(state));
  const storageStatus = storageFilterStatus(state.storage, locations);
  const storageKind = state.storage.kind === "all" ? null : state.storage.kind;
  // WHERE-05B: cartas desta página para o modo seleção (cópias = recorte atual, indicativo).
  const pageItems = (page?.items ?? []).map((item) => ({
    key: formatItemKey(item),
    name: item.cardName,
    copies: item.copiesCount,
  }));

  return (
    <AcervoSelectionProvider scope={scopeSignature(scopeOf(state))} pageItems={pageItems} locations={locations}>
    <div className={styles.root}>
      {/* Brilho do acabamento: um único rastreio de ponteiro para galeria e detalhe. */}
      <FinishPointer />
      <header className={styles.hero}>
        <div className={styles.stageGlow} aria-hidden="true" />
        <HeroCards />
        {summary && summary.totalCopies > 0 ? (
          <span className={styles.numeral} aria-hidden="true">
            {formatCount(summary.totalCopies)}
          </span>
        ) : null}
        {/* V1-14 R1-B: "Relatórios" no canto superior direito do cabeçalho, como na página da
            coleção (barra do topo do hero); cápsula de vidro da R1-A, relatório em sobreposição. */}
        {summary && !isEmptyAcervo ? (
          <div className={styles.heroBar}>
            {/* CI-02B-2: "Troca" ao lado de "Relatórios" (painel "Preparar cartas para troca"). */}
            <AcervoReportsAction totalCopies={summary.totalCopies} leading={<AcervoTradeTrigger />} />
          </div>
        ) : null}
        <div className={styles.heroContent}>
          <h1 className={styles.title}>Meu acervo</h1>
          <p className={styles.lede}>
            {isEmptyAcervo ? (
              <>
                Cada carta física que você tem, <strong>exemplar por exemplar</strong> — o retrato fiel do que está
                nas suas mãos.
              </>
            ) : (
              <>
                Todas as suas cartas físicas, <strong>estejam ou não em uma coleção</strong>.
              </>
            )}
          </p>
        </div>
        {summary ? (
          <div className={styles.heroRow}>
            <SummaryLedger summary={summary} quiet={isEmptyAcervo} />
            {canAdd && !isEmptyAcervo ? <AcervoAddActions languages={addLanguages} layout="hero" /> : null}
          </div>
        ) : null}
      </header>

      {/* Passagem cabeçalho → área de trabalho: a mesma região editorial de Minhas
          coleções e Meus locais (library-modes .region) — fio de borda a borda,
          marca dourada curta e superfície um tom mais clara. */}
      <div className={`${regionStyles.region} ${styles.workspace}`}>
        {page === null || summary === null ? (
          <ReadError retryHref={acervoHref(state)} />
        ) : summary.totalCopies === 0 ? (
          <EmptyAcervo addLanguages={canAdd ? addLanguages : null} />
        ) : (
          <>
            <AcervoToolbar
              state={state}
              options={options}
              locations={locations}
            />
            <ActiveFilterChips state={state} options={options} storageStatus={storageStatus} />
            {storageKind && page.items.length > 0 ? (
              <p className={styles.scopeNote}>
                {storageScopeSummary(storageKind, storageFilterName(storageStatus), page.totalCopies, page.totalGroups)}
              </p>
            ) : null}
            {page.items.length > 0 ? (
              // Contagem junto da galeria, fora da barra de controles (UX CORRECTION-01).
              <div className={selectionStyles.resultRow}>
                <p className={styles.resultCount} aria-live="polite">
                  {filtered ? resultSummary(page.totalGroups) : pluralize(summary.totalCopies, "carta", "cartas")}
                </p>
                <AcervoSelectionToggle />
              </div>
            ) : null}

            {page.items.length === 0 ? (
              <NoResults
                state={state}
                reason={storageEmptyReason(storageStatus, hasActiveFilters({ ...state, storage: { kind: "all" } }))}
                storageStatus={storageStatus}
              />
            ) : (
              <>
                <CardFavoritesController>
                  <WishlistController>
                    <ul className={styles.grid} aria-label="Cartas do seu acervo">
                      {page.items.map((item, index) => {
                        const favorite = favorites?.get(item.cardVariantId.toLowerCase()) ?? null;
                        return (
                          <li key={`${item.cardVariantId}.${item.languageCode}`} className={`${styles.tileSlot} ${favoriteHostClass} ${wishHostClass}`}>
                            <AcervoTile
                              item={item}
                              state={state}
                              storageKind={storageKind}
                              priority={state.page === 1 && index < PRIORITY_CARD_COUNT}
                              price={prices?.get(item.cardVariantId.toLowerCase()) ?? null}
                              priceNow={priceNow}
                              conditions={conditionMix?.get(conditionGroupKey(item.cardVariantId, item.languageCode)) ?? null}
                            />
                            {/* V1-10: coração irmão do link do cartão (canto superior direito da arte). */}
                            {favorite ? (
                              <HiddenWhileSelecting>
                                <CardFavoriteButton cardId={favorite.cardId} cardName={item.cardName} isFavorite={favorite.isFavorite} />
                              </HiddenWhileSelecting>
                            ) : null}
                            {/* V1-11 W1: "quero outra" — variante conhecida, inclusão direta com qualquer idioma (C-212). */}
                            {wishedVariants ? (
                              <HiddenWhileSelecting>
                                <WishButton
                                  variantId={item.cardVariantId.toLowerCase()}
                                  cardName={item.cardName}
                                  variantLabel={variantName(item.variantLabel)}
                                  isWished={wishedVariants.has(item.cardVariantId.toLowerCase())}
                                />
                              </HiddenWhileSelecting>
                            ) : null}
                          </li>
                        );
                      })}
                    </ul>
                  </WishlistController>
                </CardFavoritesController>
                {pages > 1 ? <Pagination state={state} pages={pages} /> : null}
                <AcervoSelectionBar />
              </>
            )}
          </>
        )}
      </div>

      {state.detail ? (
        <AcervoDetailSheet
          key={`${state.detail.cardVariantId}.${state.detail.languageCode}`}
          title="Detalhe da carta"
          closeHref={closeHref}
        >
          <DetailContent
            detail={detail}
            closeHref={closeHref}
            addLanguages={addLanguages}
            storage={storage}
            price={prices ? (prices.get(state.detail.cardVariantId.toLowerCase()) ?? null) : undefined}
            priceNow={priceNow}
            storageFilter={
              state.storage.kind === "all" ? null : { filter: state.storage, name: storageFilterName(storageStatus) }
            }
          />
        </AcervoDetailSheet>
      ) : null}
    </div>
    </AcervoSelectionProvider>
  );
}

/**
 * Painel de números do acervo — um bloco só, com o total em destaque e as três
 * medidas derivadas, cada uma com a frase do que mede (linguagem do colecionador).
 */
function SummaryLedger({ summary, quiet }: { summary: AcervoSummary; quiet: boolean }) {
  const items = [
    {
      key: "total",
      value: summary.totalCopies,
      name: summary.totalCopies === 1 ? "carta" : "cartas",
      hint: "exemplares físicos no acervo",
      lead: true,
    },
    {
      key: "distinct",
      value: summary.distinctItems,
      name: summary.distinctItems === 1 ? "diferente" : "diferentes",
      hint: "carta, variante e idioma",
    },
    {
      key: "sets",
      value: summary.distinctSets,
      name: summary.distinctSets === 1 ? "Set" : "Sets",
      hint: "edições representadas",
    },
    {
      key: "dupes",
      value: summary.duplicateCopies,
      name: summary.duplicateCopies === 1 ? "repetida" : "repetidas",
      hint: "além da primeira cópia",
    },
  ];
  return (
    <dl className={quiet ? `${styles.ledger} ${styles.ledgerQuiet}` : styles.ledger} aria-label="Resumo do acervo">
      {items.map((item) => (
        <div key={item.key} className={item.lead ? `${styles.ledgerItem} ${styles.ledgerLead}` : styles.ledgerItem}>
          <dt className={styles.ledgerLabel}>
            <span className={styles.ledgerName}>{item.name}</span>
            <span className={styles.ledgerHint}>{item.hint}</span>
          </dt>
          <dd className={styles.ledgerValue}>{formatCount(item.value)}</dd>
        </div>
      ))}
    </dl>
  );
}

/** Três silhuetas de carta em leque — elemento cenográfico do palco (equivale à lente da Pokédex). */
function HeroCards() {
  return (
    <svg className={styles.heroCards} viewBox="0 0 420 320" fill="none" aria-hidden="true" focusable="false">
      <g stroke="currentColor" strokeWidth="1.5">
        <rect x="70" y="70" width="160" height="220" rx="12" transform="rotate(-14 150 180)" />
        <rect x="190" y="40" width="160" height="220" rx="12" transform="rotate(10 270 150)" />
        <rect x="130" y="50" width="160" height="220" rx="12" />
        <rect x="146" y="66" width="128" height="96" rx="6" />
        <path d="M146 182h96M146 198h70M146 214h84" strokeLinecap="round" />
      </g>
    </svg>
  );
}

function AcervoTile({
  item,
  state,
  storageKind,
  priority,
  price,
  priceNow,
  conditions = null,
}: {
  item: AcervoItem;
  state: AcervoState;
  /** WHERE-04: filtro de local ativo → "2 aqui · 5 no total". */
  storageKind: "location" | "none" | null;
  priority: boolean;
  /** V1-09: preço NM da variante (unitário). */
  price: VariantPrice | null;
  priceNow: number;
  /** V1-16 UX-C: condições declaradas da identidade inteira (D2); `null` = indisponível (nunca NM presumido). */
  conditions?: ConditionTally | null;
}) {
  const number = formatCollectorNumber(item.collectorNumber, item.collectorTotal);
  // Variante sempre visível, inclusive a padrão ("Holográfica"), para distinguir versões irmãs.
  const tag = variantName(item.variantLabel);
  const caption = `${item.cardSetCode.toUpperCase()} · ${number}`;
  // Com filtro de local, a pilha e o ×N mostram o que o colecionador TEM (copies_owned);
  // o recorte do local vem na linha própria, sem substituir o total possuído.
  const copies = storageKind ? item.copiesOwned : item.copiesCount;
  // Só apresentação sobre o tally já validado pela leitura G1 (sem dado → sem condição).
  const display = gridConditionDisplay(conditions);
  const accessibleName = [
    item.cardName,
    caption,
    tag,
    item.languageName,
    storageKind
      ? storageMatchAccessible(storageKind, item.copiesCount, item.copiesOwned)
      : copies === 1
        ? "1 exemplar"
        : `${formatCount(copies)} exemplares`,
    priceAccessibleText(price, priceNow),
    conditions ? conditionDistributionAccessible(conditions) : null,
  ]
    .filter(Boolean)
    .join(", ");

  return (
    // WHERE-05B: fora do modo seleção, AcervoTileShell devolve o mesmo <Link> de sempre.
    <AcervoTileShell
      href={acervoHref({ ...state, detail: { cardVariantId: item.cardVariantId, languageCode: item.languageCode } })}
      ariaLabel={accessibleName}
      itemKey={formatItemKey(item)}
      name={item.cardName}
      copies={item.copiesCount}
    >
      <div className={copies > 1 ? `${styles.artWrap} ${styles.stack}` : styles.artWrap}>
        <div className={styles.art} {...finishDataAttribute(item.variantTypeCode, item.rarityCode, item)}>
          <CardArt
            src={cardFrontUrl(SUPABASE_URL, item.imagePath)}
            alt=""
            name={item.cardName}
            caption={caption}
            priority={priority}
            sizes={GRID_SIZES}
          />
          <CardFinishLayers variantTypeCode={item.variantTypeCode} rarityCode={item.rarityCode} numbering={item} />
          {/* V1-09: etiqueta sobre a arte, como no fichário; o preço já está no nome acessível do cartão. */}
          <AcervoPriceTag price={price} now={priceNow} />
        </div>
      </div>
      {/* GRID VISUAL REFINEMENT-01: hierarquia compacta só do Meu acervo (`.meta` compartilhado
          continua igual; `.tileMeta` acrescenta o container da troca 2/3 chips). O bloco é
          decorativo para leitor de tela: tudo (inclusive o que trunca) está no nome acessível. */}
      <div className={`${styles.meta} ${styles.tileMeta}`} aria-hidden="true">
        {/* V1-10 REFINEMENT-06: "×N" na linha do nome, fora da arte (o nome acessível do cartão já diz as cópias). */}
        <div className={styles.nameRow}>
          <div className={styles.name} title={item.cardName}>{item.cardName}</div>
          {copies > 1 ? <span className={styles.qtyInline}>×{formatCount(copies)}</span> : null}
        </div>
        <div className={styles.tileSub} title={`${caption} · ${item.languageName}`}>
          {caption} · {item.languageCode}
        </div>
        <div className={styles.tileVariantRow}>
          <span className={styles.tileVariant} title={tag}>
            {tag}
          </span>
          {display?.kind === "uniform" ? (
            <span className={`${conditionStyles.conditionCode} ${styles.tileCondition}`} title={display.part.name}>
              {display.part.short}
            </span>
          ) : null}
        </div>
        {display?.kind === "mixed" && conditions ? <GridConditionChips display={display} title={conditionDistributionText(conditions)} /> : null}
        {storageKind ? (
          <div className={styles.storageMatch} data-partial={item.copiesCount < item.copiesOwned || undefined}>
            {storageMatchLabel(storageKind, item.copiesCount, item.copiesOwned)}
          </div>
        ) : null}
      </div>
    </AcervoTileShell>
  );
}

/**
 * V1-16 — condições MISTAS na grade (GRID VISUAL REFINEMENT-01): chips com a
 * quantidade (mesmo selo de "Seus exemplares"), ordem M, NM, SP, MP, HP, DM.
 * Cartão estreito: 2 chips + "+n"; largo: 3 + "+n" — o 3º chip e os dois
 * "+n" alternam por container query (`.tileMeta`). "+n" = condições ocultas.
 * Condição uniforme não passa por aqui (só a sigla, na linha da variante).
 * Puramente visual: a leitura completa está no nome acessível do cartão.
 */
function GridConditionChips({ display, title }: { display: Extract<GridConditionDisplay, { kind: "mixed" }>; title: string }) {
  return (
    <div className={styles.conditionChips} title={title}>
      {display.chips.map((chip, index) => (
        <span key={chip.code} className={styles.conditionChip} data-wide-only={index >= GRID_CONDITION_CHIPS_NARROW ? "" : undefined}>
          <span className={conditionStyles.conditionCode}>{chip.short}</span>×{formatCount(chip.count)}
        </span>
      ))}
      {display.moreNarrow > 0 ? (
        <span className={styles.conditionMore} data-width="narrow">
          +{formatCount(display.moreNarrow)}
        </span>
      ) : null}
      {display.moreWide > 0 ? (
        <span className={styles.conditionMore} data-width="wide">
          +{formatCount(display.moreWide)}
        </span>
      ) : null}
    </div>
  );
}

function ActiveFilterChips({
  state,
  options,
  storageStatus,
}: {
  state: AcervoState;
  options: AcervoFilterOptions | null;
  storageStatus: StorageFilterStatus;
}) {
  const chips: { label: string; href: string }[] = [];
  if (state.query) chips.push({ label: `“${state.query}”`, href: acervoHref({ ...state, query: null, page: 1, detail: null }) });
  if (state.setCode) {
    const name = options?.sets.find((option) => option.value === state.setCode)?.label ?? state.setCode.toUpperCase();
    chips.push({ label: `Set: ${name}`, href: acervoHref({ ...state, setCode: null, page: 1, detail: null }) });
  }
  if (state.languageCode) {
    const name = options?.languages.find((option) => option.value === state.languageCode)?.label ?? state.languageCode;
    chips.push({ label: `Idioma: ${name}`, href: acervoHref({ ...state, languageCode: null, page: 1, detail: null }) });
  }
  if (state.collection.kind === "none") {
    chips.push({ label: "Sem coleção", href: acervoHref({ ...state, collection: { kind: "all" }, page: 1, detail: null }) });
  } else if (state.collection.kind === "collection") {
    const id = state.collection.id;
    const name = options?.collections.find((option) => option.value === id)?.label ?? "Coleção";
    chips.push({ label: `Coleção: ${name}`, href: acervoHref({ ...state, collection: { kind: "all" }, page: 1, detail: null }) });
  }
  const storageLabel = storageFilterChipLabel(storageStatus);
  if (storageLabel) {
    chips.push({ label: storageLabel, href: acervoHref({ ...state, storage: { kind: "all" }, page: 1, detail: null }) });
  }
  if (chips.length === 0) return null;

  return (
    <div className={styles.chips}>
      {chips.map((chip) => (
        <span key={chip.label} className={styles.chip}>
          {chip.label}
          <Link href={chip.href} scroll={false} className={styles.chipRemove} aria-label={`Remover filtro ${chip.label}`}>
            <X className="h-3 w-3" aria-hidden="true" />
          </Link>
        </span>
      ))}
      {chips.length > 1 ? (
        <Link href={acervoHref({ sort: state.sort })} scroll={false} className={styles.chipClear}>
          Limpar filtros
        </Link>
      ) : null}
    </div>
  );
}

function Pagination({ state, pages }: { state: AcervoState; pages: number }) {
  const current = Math.min(state.page, pages);
  return (
    <nav className={styles.pagination} aria-label="Páginas do acervo">
      {current > 1 ? (
        <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
          <Link href={acervoHref({ ...state, page: current - 1, detail: null })}>Anterior</Link>
        </Button>
      ) : null}
      <span aria-current="page">
        Página {formatCount(current)} de {formatCount(pages)}
      </span>
      {current < pages ? (
        <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
          <Link href={acervoHref({ ...state, page: current + 1, detail: null })}>Próxima</Link>
        </Button>
      ) : null}
    </nav>
  );
}

function EmptyAcervo({ addLanguages }: { addLanguages: AddLanguage[] | null }) {
  const promises = [
    {
      icon: Layers,
      title: "Repetidas agrupadas",
      text: "Cópias da mesma carta, variante e idioma aparecem juntas, com a contagem à vista.",
    },
    {
      icon: Globe,
      title: "Idioma de cada exemplar",
      text: "Português, inglês, japonês — cada cópia guarda o seu.",
    },
    {
      icon: Box,
      title: "Onde cada uma está guardada",
      text: "Fichário, caixa ou coleção: o lugar físico de cada carta, sem adivinhação.",
    },
  ];
  return (
    <section className={styles.emptyStage} aria-labelledby="acervo-vazio">
      <div className={styles.binderPage} aria-hidden="true">
        {Array.from({ length: 9 }, (_, index) => (
          <span key={index} className={index === 4 ? `${styles.socket} ${styles.socketLit}` : styles.socket} />
        ))}
      </div>
      <div className={styles.emptyCopy}>
        <h2 id="acervo-vazio" className={styles.emptyTitle}>
          Seu acervo começa com a primeira carta
        </h2>
        <p className={styles.emptyText}>
          Aqui fica tudo o que você tem de verdade. Assim que as primeiras cartas forem registradas, elas ocupam esta
          página — e o acervo passa a contar a sua história como colecionador.
        </p>
        {addLanguages ? <AcervoAddActions languages={addLanguages} layout="empty" /> : null}
        <ul className={styles.promiseList}>
          {promises.map(({ icon: Icon, title, text }) => (
            <li key={title} className={styles.promise}>
              <span className={styles.promiseIcon} aria-hidden="true">
                <Icon className="h-4 w-4" />
              </span>
              <div>
                <p className={styles.promiseTitle}>{title}</p>
                <p className={styles.promiseText}>{text}</p>
              </div>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}

/**
 * Sem resultados. Com filtro de local (WHERE-04), o texto diz o porquê na
 * língua do colecionador: local que não existe mais, local ainda vazio, todo o
 * acervo já localizado, ou só a combinação de filtros que não bate. A saída
 * principal remove só o filtro de local (mantém busca e demais filtros).
 */
function NoResults({
  state,
  reason,
  storageStatus,
}: {
  state: AcervoState;
  reason: StorageEmptyReason | null;
  storageStatus: StorageFilterStatus;
}) {
  const withoutStorage = acervoHref({ ...state, storage: { kind: "all" }, page: 1, detail: null });
  const name = storageFilterName(storageStatus);
  const copy: { icon: typeof SearchX; title: string; text: string; action: { href: string; label: string } } =
    reason === "missing"
      ? {
          icon: MapPinOff,
          title: "Este local não está mais disponível",
          text: "Ele pode ter sido excluído em Meus locais. Seus exemplares continuam no acervo — escolha outro local ou veja todos.",
          action: { href: withoutStorage, label: "Ver todos os locais" },
        }
      : reason === "empty_location"
        ? {
            icon: PackageOpen,
            title: `Nada guardado em ${name ?? "este local"} ainda`,
            text: "Abra uma carta e use “Guardar em…” para registrar os exemplares que estão aqui.",
            action: { href: withoutStorage, label: "Ver todos os locais" },
          }
        : reason === "all_located"
          ? {
              icon: Box,
              title: "Todos os seus exemplares têm local",
              text: "Nenhum exemplar está sem localização definida — o acervo inteiro está organizado.",
              action: { href: withoutStorage, label: "Ver todos os locais" },
            }
          : {
              icon: SearchX,
              title: "Nenhuma carta encontrada",
              text: state.query
                ? `Nenhuma carta do seu acervo corresponde a “${state.query}” com esses filtros.`
                : "Nenhuma carta do seu acervo corresponde a esses filtros.",
              action: { href: acervoHref({ sort: state.sort }), label: "Limpar filtros" },
            };
  const Icon = copy.icon;
  return (
    <section className={styles.state} aria-labelledby="acervo-sem-resultados">
      <div className={styles.stateIcon} aria-hidden="true">
        <Icon className="h-6 w-6" />
      </div>
      <h2 id="acervo-sem-resultados" className={styles.stateTitle}>
        {copy.title}
      </h2>
      <p className={styles.stateText}>{copy.text}</p>
      <div className={styles.stateActions}>
        <Button asChild variant="outline" className={styles.stateAction}>
          <Link href={copy.action.href} scroll={false}>
            {copy.action.label}
          </Link>
        </Button>
        {reason === "missing" || reason === "empty_location" ? (
          <Button asChild variant="ghost" className={styles.stateAction}>
            <Link href={LOCAIS_PATH}>Abrir Meus locais</Link>
          </Button>
        ) : null}
      </div>
    </section>
  );
}

function ReadError({ retryHref }: { retryHref: string }) {
  return (
    <section className={styles.state} role="alert" aria-labelledby="acervo-erro">
      <div className={`${styles.stateIcon} ${styles.stateIconDanger}`} aria-hidden="true">
        <AlertTriangle className="h-6 w-6" />
      </div>
      <h2 id="acervo-erro" className={styles.stateTitle}>
        Não conseguimos carregar seu acervo
      </h2>
      <p className={styles.stateText}>
        Suas cartas estão seguras. Foi uma falha ao buscá-las — tente novamente em instantes.
      </p>
      <Button asChild className={styles.stateAction}>
        <Link href={retryHref} prefetch={false}>
          Tentar novamente
        </Link>
      </Button>
    </section>
  );
}

function DetailContent({
  detail,
  closeHref,
  addLanguages,
  storage,
  storageFilter,
  price,
  priceNow,
}: {
  detail: AcervoItemDetail | null | undefined;
  closeHref: string;
  addLanguages: AddLanguage[];
  /** WHERE-03: contexto de localização; `null` = só consulta. */
  storage: CopyStorageContext | null;
  /** WHERE-04: filtro de local da galeria (destaca os exemplares correspondentes). */
  storageFilter: { filter: AcervoState["storage"]; name: string | null } | null;
  /** V1-09: preço da variante; `null` = sem linha; `undefined` = leitura indisponível. */
  price: VariantPrice | null | undefined;
  priceNow: number;
}) {
  if (detail === null) {
    return (
      <div className={styles.state} role="alert">
        <h2 className={styles.stateTitle}>Não conseguimos abrir esta carta</h2>
        <p className={styles.stateText}>Feche o painel e tente de novo em instantes.</p>
      </div>
    );
  }
  if (detail === undefined) {
    return (
      <div className={styles.state}>
        <h2 className={styles.stateTitle}>Carta não encontrada no seu acervo</h2>
        <p className={styles.stateText}>Ela pode ter sido removida, ou o link não é deste acervo.</p>
      </div>
    );
  }

  const { item, copies, copiesTotal } = detail;
  const number = formatCollectorNumber(item.collectorNumber, item.collectorTotal);
  const variant = variantName(item.variantLabel);
  const finishAttr = finishDataAttribute(item.variantTypeCode, item.rarityCode, item);
  const inCollections = copies.filter((copy) => copy.collectionName !== null).length;

  return (
    <>
      <div className={styles.detailHero}>
        {/* Inclinação só quando há acabamento: a padrão fica parada, como no protótipo aprovado. */}
        <div
          className={styles.art}
          style={{ width: "100%" }}
          {...finishAttr}
          data-finish-tilt={finishAttr["data-finish"] ? "" : undefined}
        >
          <CardArt
            src={cardFrontUrl(SUPABASE_URL, item.imagePath)}
            alt={`${item.cardName}, ${item.cardSetName} ${number}`}
            name={item.cardName}
            caption={`${item.cardSetCode.toUpperCase()} · ${number}`}
            priority
            sizes="(max-width: 767px) 68vw, 12.5rem"
          />
          <CardFinishLayers variantTypeCode={item.variantTypeCode} rarityCode={item.rarityCode} numbering={item} />
        </div>
        <div>
          <h2 className={styles.detailName}>{item.cardName}</h2>
          <div className={styles.detailSub}>
            <span>
              {item.cardSetName} · {number}
            </span>
            <span className={styles.tag}>{variant}</span>
          </div>
          <dl className={styles.facts}>
            <dt>Idioma</dt>
            <dd>{item.languageName}</dd>
            <dt>Exemplares</dt>
            <dd>{formatCount(copiesTotal)}</dd>
            <dt>Em coleções</dt>
            <dd>{formatCount(inCollections)}</dd>
            <dt>Sem coleção</dt>
            <dd>{formatCount(copies.length - inCollections)}</dd>
          </dl>
          {/* V1-09: preço de referência NM compacto; fonte, câmbio e avisos sob demanda. */}
          <AcervoPriceCompact price={price} variantName={variant} languageCode={item.languageCode} now={priceNow} />
          {/* P9-04: espécie principal da carta (5404) em streaming — o detalhe não espera; sem
              correspondência confirmada ou com falha de leitura, nada aparece. */}
          <Suspense fallback={null}>
            <CardSpeciesLink cardVariantId={item.cardVariantId} />
          </Suspense>
        </div>
      </div>

      <CopyQuantityControl
        cardVariantId={item.cardVariantId}
        languageId={addLanguages.find((language) => language.code === item.languageCode)?.id ?? null}
        copies={copies.map((copy) => ({
          physicalCardId: copy.physicalCardId,
          copyNumber: copy.copyNumber,
          inCollection: copy.collectionName !== null,
        }))}
        total={copiesTotal}
      />

      <CopyStorageList
        copies={copies.map((copy) => ({
          physicalCardId: copy.physicalCardId,
          copyNumber: copy.copyNumber,
          collectionId: copy.collectionId,
          collectionName: copy.collectionName,
          storageName: copy.storageName,
          conditionCode: copy.conditionCode,
        }))}
        languageName={item.languageName}
        variantName={variant}
        copiesTotal={copiesTotal}
        closeHref={closeHref}
        storage={storage}
        storageFilter={storageFilter}
      />
    </>
  );
}
