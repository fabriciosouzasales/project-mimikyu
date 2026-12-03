"use client";

import Link from "next/link";
import { type ReactNode, useCallback, useEffect, useRef, useState, useTransition } from "react";
import { Check, Loader2, Plus } from "lucide-react";
import { CaptureBurst } from "./capture-burst";
import { loadMorePokedexPositions } from "@/app/colecoes/colecoes/actions";
import { CardZoomProvider, CardZoomTrigger } from "@/components/card/card-zoom";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { SpeciesArtwork } from "@/components/pokedex/species-artwork";
import { Button } from "@/components/ui/button";
import { InlineFeedback } from "@/components/ui/feedback";
import { cardFrontUrl, formatCount } from "@/lib/colecoes/acervo";
import {
  type PokedexFilter,
  type PokedexPosition,
  appendPositions,
  formatDex,
  nextOffset,
  stateDescription,
  stateTag,
} from "@/lib/colecoes/pokedex";
import { speciesArtworkUrl } from "@/lib/pokedex/artwork";
import { CONQUER_PARAM } from "@/lib/pokedex/species-collections";
import { CARD_GRID_SIZES as GRID_SIZES, CardArt } from "../acervo/card-art";
import { POKEDEX_DIALOG_CLOSED_EVENT } from "./pokedex-bulk-link";
import { PokedexPositionPanel } from "./pokedex-position-panel";
import acervoStyles from "../acervo/acervo.module.css";
import styles from "./pokedex.module.css";
import freeStyles from "./free-collection.module.css";
import { VariantPriceSummary } from "@/components/card/variant-price-summary";
import { priceAccessibleText } from "@/lib/pricing/variant-pricing";
import type { PositionPrice, PositionPrices } from "@/lib/pricing/position-pricing-queries";
import { type VariantPricesStatus, combinePriceIssue } from "@/lib/pricing/variant-pricing";
import { PriceReadNotice } from "./price-read-notice";

const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL;
/** Mesmo teto de prioridade da grade da Pokédex: só o topo visível carrega cedo. */
const PRIORITY_COUNT = 12;

/**
 * Grade da coleção Pokédex (PKX-02). A primeira página chega pronta do
 * servidor (5204); "Mostrar mais" busca a próxima página da MESMA leitura
 * (mesmo filtro, ordem nacional) e acrescenta sem repetir — nunca a Pokédex
 * inteira de uma vez. Trocar de filtro é navegação (URL), então a grade
 * recomeça do servidor.
 *
 * Conquistada → a carta representante (ampliável, mesmo preview do
 * Catálogo). Não conquistada → a arte oficial da espécie numa moldura de
 * carta, mais apagada quanto mais longe ela está: "No seu acervo" (cor cheia),
 * "Em outra coleção" e "Falta".
 *
 * Vínculo (PKX-03, só com `linkable`): tocar um Pokémon abre o painel da
 * posição — cartas vinculadas, representante, adicionar da mesma espécie ou
 * como exceção confirmada. Sem `linkable` (flag desligada ou coleção
 * arquivada) a grade fica como na PKX-02: carta ampliável ou ficha da Pokédex.
 */
export function PokedexGrid({
  collectionId,
  filter,
  generation,
  initial,
  total,
  label,
  linkable = false,
  focusNumber = null,
  openFocused = false,
  prices = null,
  priceStatus = null,
  priceNow = 0,
  loadMoreAction = loadMorePokedexPositions,
  showQuantities = true,
  renderPanel = null,
}: {
  collectionId: string;
  filter: PokedexFilter;
  generation: string | null;
  initial: PokedexPosition[];
  total: number;
  label: string;
  /** Painel de vínculo disponível (flag PKX + coleção ativa). */
  linkable?: boolean;
  /** Número nacional para levar à vista e destacar (busca, UX-04). */
  focusNumber?: number | null;
  /**
   * P9-1 (D6): intenção explícita de conquista vinda da ficha da espécie (`?conquistar=1`). Além de
   * destacar, abre o painel EXISTENTE da posição — uma vez — e tira o sinal da URL, para que fechar,
   * recarregar ou voltar não reabra. Não vincula nada: o painel segue o fluxo de sempre (5208/5210).
   */
  openFocused?: boolean;
  /** V1-09 Fase B: preço do exemplar representante (chave = posição). */
  prices?: PositionPrices | null;
  /** Estado da leitura de preços da página do servidor (CORRECTION-01). */
  priceStatus?: VariantPricesStatus | null;
  priceNow?: number;
  /** V1-13 · E3-6: "Mostrar mais" de outra leitura (participante, 5324). Padrão: a do titular (5204). */
  loadMoreAction?: (input: { collectionId: string; filter: PokedexFilter; generation: string | null; offset: number }) => Promise<
    { ok: true; page: { items: PokedexPosition[]; total: number }; prices?: PositionPrices | null; priceStatus?: VariantPricesStatus | null } | { ok: false; reason: string }
  >;
  /** V1-13 · E3-6: `false` = sem "×N" e sem quantidade no rótulo (participante). */
  showQuantities?: boolean;
  /**
   * V1-13 · E3 / F3-2: painel alternativo da posição (EDITOR na Pokédex compartilhada). Com ele,
   * tocar um Pokémon abre ESTE painel, nunca o do titular (`linkable` continua desligado).
   */
  renderPanel?: ((position: PokedexPosition, onClose: () => void) => ReactNode) | null;
}) {
  const [items, setItems] = useState(initial);
  const [priceMap, setPriceMap] = useState<PositionPrices>(prices ?? {});
  // Alguma leitura (página do servidor ou "Mostrar mais") não foi completa → aviso.
  const [priceIssue, setPriceIssue] = useState<VariantPricesStatus | null>(priceStatus === "complete" ? null : priceStatus);
  const [count, setCount] = useState(total);
  const [error, setError] = useState(false);
  const [pending, startTransition] = useTransition();
  const [announce, setAnnounce] = useState("");
  const firstNewRef = useRef<string | null>(null);
  // Instantâneo da posição aberta: o painel continua aberto mesmo que, depois de um
  // vínculo, ela saia do filtro atual (ex.: "Faltam") com o refresh da página.
  const [openPosition, setOpenPosition] = useState<PokedexPosition | null>(null);

  // Momento de conquista (UX-05): compara o estado anterior de cada Pokémon com a
  // página nova (refresh depois de um vínculo). Quem passou a "conquistado" é
  // celebrado quando nenhum painel está aberto — senão, ao fechar o painel.
  const knownStateRef = useRef(new Map(initial.map((item) => [item.positionId, item.state])));
  const pendingCelebrationRef = useRef<PokedexPosition[]>([]);
  const [celebrating, setCelebrating] = useState<ReadonlySet<string>>(new Set());

  const flushCelebration = useCallback(function flush(attempt: number = 0) {
    const conquered = pendingCelebrationRef.current;
    if (conquered.length === 0) return;
    // Qualquer painel aberto — posição, lote ou "Cartas novas" (diálogo do cadastro) — adia a
    // captura: ela só acontece depois de "Ver a coleção"/fechar, quando o usuário vê a grade.
    // Espera enquanto o painel estiver aberto (até ~10 min; o fechamento do painel da posição e do
    // lote também chama de novo).
    if (document.querySelector('[data-pkx-dialog], [role="dialog"]')) {
      if (attempt < 3000) window.setTimeout(() => flush(attempt + 1), 200);
      return;
    }
    pendingCelebrationRef.current = [];
    const start = () => {
      setCelebrating(new Set(conquered.map((item) => item.positionId)));
      setAnnounce(
        conquered.length === 1
          ? `${conquered[0]?.speciesName ?? "Pokémon"} capturado!`
          : `${formatCount(conquered.length)} Pokémon capturados!`,
      );
      // Duração da sequência de captura (capture-burst.module.css, ~3,2 s).
      window.setTimeout(() => setCelebrating(new Set()), 3300);
    };
    // Leva a (primeira) carta capturada à vista e dá o foco a ela; a captura começa quando a
    // rolagem termina — fora da tela, o efeito não seria visto.
    const first = conquered[0];
    const element = first ? document.getElementById(tileId(first.positionId)) : null;
    if (!element) {
      start();
      return;
    }
    element.focus({ preventScroll: true });
    const rect = element.getBoundingClientRect();
    if (rect.top >= 0 && rect.bottom <= window.innerHeight) {
      start();
      return;
    }
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    element.scrollIntoView({ behavior: reduce ? "auto" : "smooth", block: "center" });
    if (reduce) {
      start();
      return;
    }
    let started = false;
    const go = () => {
      if (started) return;
      started = true;
      window.removeEventListener("scrollend", go);
      start();
    };
    window.addEventListener("scrollend", go, { once: true });
    window.setTimeout(go, 900); // navegador sem `scrollend` ou rolagem já parada
  }, []);

  // Nova navegação (filtro/geração/refresh): recomeça da página do servidor.
  useEffect(() => {
    const known = knownStateRef.current;
    const conquered = initial.filter((item) => item.state === "OWNED" && known.has(item.positionId) && known.get(item.positionId) !== "OWNED");
    for (const item of initial) known.set(item.positionId, item.state);
    if (conquered.length > 0) pendingCelebrationRef.current = [...pendingCelebrationRef.current, ...conquered];
    setItems(initial);
    setPriceMap(prices ?? {});
    setPriceIssue(priceStatus === "complete" ? null : priceStatus);
    setCount(total);
    setError(false);
    // Depois do commit do React: só celebra se nenhum painel estiver aberto.
    const frame = window.requestAnimationFrame(() => flushCelebration());
    return () => window.cancelAnimationFrame(frame);
  }, [initial, total, prices, priceStatus, flushCelebration]);

  useEffect(() => {
    const onClosed = () => flushCelebration();
    window.addEventListener(POKEDEX_DIALOG_CLOSED_EVENT, onClosed);
    return () => window.removeEventListener(POKEDEX_DIALOG_CLOSED_EVENT, onClosed);
  }, [flushCelebration]);

  // Foco acompanha a carga: vai para o primeiro card novo (teclado e leitor de tela).
  useEffect(() => {
    const id = firstNewRef.current;
    if (!id) return;
    firstNewRef.current = null;
    document.getElementById(tileId(id))?.focus({ preventScroll: true });
  }, [items]);

  // Busca (UX-04): leva o Pokémon procurado à vista, dá o foco ao card e o
  // destaca por um instante. Uma vez por número/navegação.
  const [highlighted, setHighlighted] = useState<string | null>(null);
  const handledFocusRef = useRef<string | null>(null);
  useEffect(() => {
    if (focusNumber === null) return;
    const target = items.find((item) => item.number === focusNumber);
    const key = `${focusNumber}:${initial[0]?.positionId ?? ""}`;
    if (!target || handledFocusRef.current === key) return;
    handledFocusRef.current = key;
    const element = document.getElementById(tileId(target.positionId));
    if (!element) return;
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    element.scrollIntoView({ behavior: reduce ? "auto" : "smooth", block: "center" });
    element.focus({ preventScroll: true });
    setHighlighted(target.positionId);
    setAnnounce(`#${formatDex(target.number)} ${target.speciesName}.`);
    if (openFocused) {
      // Consome o sinal: a URL fica com a navegação comum (`?geracao=&n=`), sem nova entrada no histórico.
      const url = new URL(window.location.href);
      url.searchParams.delete(CONQUER_PARAM);
      window.history.replaceState(window.history.state, "", url.pathname + url.search + url.hash);
      if (linkable && !renderPanel) setOpenPosition(target);
    }
    const timer = window.setTimeout(() => setHighlighted(null), 2400);
    return () => window.clearTimeout(timer);
  }, [focusNumber, items, initial, openFocused, linkable, renderPanel]);

  const offset = nextOffset(items.length, count);

  const loadMore = () => {
    if (offset === null || pending) return;
    setError(false);
    startTransition(async () => {
      const result = await loadMoreAction({ collectionId, filter, generation, offset }).catch(
        () => ({ ok: false, reason: "unavailable" }) as const,
      );
      if (!result.ok) {
        setError(true);
        return;
      }
      const merged = appendPositions(items, result.page.items);
      const added = merged.length - items.length;
      firstNewRef.current = result.page.items.find((item) => !items.some((current) => current.positionId === item.positionId))?.positionId ?? null;
      setItems(merged);
      if (result.prices) setPriceMap((current) => ({ ...current, ...result.prices }));
      // Falha nas páginas novas não apaga as etiquetas já lidas: o aviso passa a valer para o conjunto.
      setPriceIssue((current) => (result.priceStatus ? combinePriceIssue(current, result.priceStatus) : current));
      // O total pode ter mudado entre as leituras (outra aba): vale o mais recente.
      setCount(result.page.total || merged.length);
      setAnnounce(added > 0 ? `${formatCount(added)} Pokémon a mais carregados.` : "Não há mais Pokémon para mostrar.");
    });
  };

  return (
    <CardZoomProvider>
      <PriceReadNotice status={priceIssue} className="mb-4" />
      <ul className={acervoStyles.grid} aria-label={label}>
        {items.map((position, index) => (
          <li
            key={position.positionId}
            id={tileId(position.positionId)}
            tabIndex={-1}
            className={`outline-none ${styles.tileItem}`}
            data-highlight={highlighted === position.positionId || undefined}
          >
            <PokedexTile
              position={position}
              priority={index < PRIORITY_COUNT}
              onOpen={linkable || renderPanel ? () => setOpenPosition(position) : null}
              celebrating={celebrating.has(position.positionId)}
              price={priceMap[position.positionId.toLowerCase()] ?? null}
              priceNow={priceNow}
              showQuantities={showQuantities}
            />
          </li>
        ))}
      </ul>
      <p className="sr-only" role="status" aria-live="polite">
        {announce}
      </p>
      {offset !== null || error ? (
        <div className={styles.more}>
          <span>
            Mostrando {formatCount(items.length)} de {formatCount(count)}
          </span>
          {error ? (
            <InlineFeedback tone="error">Não conseguimos carregar mais Pokémon agora. Nada foi perdido — tente de novo.</InlineFeedback>
          ) : null}
          <Button variant="outline" className="min-h-11 md:min-h-9" onClick={loadMore} disabled={pending || offset === null} aria-busy={pending}>
            {pending ? <Loader2 className="mr-1.5 h-4 w-4 animate-spin" aria-hidden="true" /> : null}
            {pending ? "Carregando…" : error ? "Tentar novamente" : "Mostrar mais Pokémon"}
          </Button>
        </div>
      ) : null}
      {openPosition && renderPanel ? (
        renderPanel(openPosition, () => {
          setOpenPosition(null);
          window.requestAnimationFrame(() => window.requestAnimationFrame(() => flushCelebration()));
        })
      ) : openPosition && linkable ? (
        <PokedexPositionPanel
          collectionId={collectionId}
          position={openPosition}
          onClose={() => {
            setOpenPosition(null);
            // O painel sai do DOM no próximo quadro; aí a conquista aparece na grade.
            window.requestAnimationFrame(() => window.requestAnimationFrame(() => flushCelebration()));
          }}
        />
      ) : null}
    </CardZoomProvider>
  );
}

function tileId(positionId: string): string {
  return `pokedex-pos-${positionId}`;
}

function PokedexTile({
  position,
  priority,
  onOpen,
  celebrating = false,
  price = null,
  priceNow = 0,
  showQuantities = true,
}: {
  position: PokedexPosition;
  priority: boolean;
  /** Abre o painel da posição (PKX-03); `null` = comportamento da PKX-02. */
  onOpen: (() => void) | null;
  /** Acabou de ser conquistado (UX-05): revelação da carta + selo. */
  celebrating?: boolean;
  /** Preço da variante do exemplar representante (a carta exibida). */
  price?: PositionPrice | null;
  priceNow?: number;
  showQuantities?: boolean;
}) {
  const dex = `#${formatDex(position.number)}`;
  const description = showQuantities ? stateDescription(position) : position.isSatisfied ? "capturado" : "falta na coleção";
  const representative = position.representative;
  const cardUrl = representative ? cardFrontUrl(SUPABASE_URL, representative.imagePath) : null;
  const artUrl = speciesArtworkUrl(position.artworkPath);
  const showCard = position.state === "OWNED" && representative !== null && cardUrl !== null;
  const caption = representative
    ? [representative.setCode?.toUpperCase(), representative.collectorNumber].filter(Boolean).join(" · ")
    : "";
  const shownPrice = showCard ? price : null;

  return (
    <article
      className={acervoStyles.tile}
      data-conquered={celebrating || undefined}
      aria-label={[`${dex} ${position.speciesName}, ${description}`, shownPrice ? priceAccessibleText(shownPrice.price, priceNow) : null]
        .filter(Boolean)
        .join(", ")}
    >
      <div className={acervoStyles.artWrap} data-priced={shownPrice ? true : undefined}>
        {onOpen ? (
          <button
            type="button"
            className={`${styles.tileLink} ${styles.tileButton}`}
            onClick={onOpen}
            aria-haspopup="dialog"
            aria-label={`${dex} ${position.speciesName}, ${description}. Abrir para ${position.state === "OWNED" ? "ver e gerenciar as cartas" : "adicionar uma carta"}`}
          >
            {showCard && representative ? (
              <div className={styles.card}>
                <CardArt src={cardUrl} alt="" name={representative.cardName} caption={caption || dex} priority={priority} sizes={GRID_SIZES} />
                <span className={styles.dexBadge} aria-hidden="true">
                  {formatDex(position.number)}
                </span>
              </div>
            ) : (
              <SpeciesSlot position={position} artUrl={artUrl} priority={priority} addable />
            )}
          </button>
        ) : showCard && representative ? (
          <CardZoomTrigger id={position.positionId} imageUrl={cardUrl} name={representative.cardName} className={styles.tileLink}>
            <div className={styles.card}>
              <CardArt src={cardUrl} alt="" name={representative.cardName} caption={caption || dex} priority={priority} sizes={GRID_SIZES} />
              <span className={styles.dexBadge} aria-hidden="true">
                {formatDex(position.number)}
              </span>
            </div>
          </CardZoomTrigger>
        ) : (
          <Link href={`/pokedex/${position.number}`} className={styles.tileLink} prefetch={false}>
            <SpeciesSlot position={position} artUrl={artUrl} priority={priority} addable={false} />
          </Link>
        )}
        {shownPrice && representative ? (
          // V1-09 Fase B: etiqueta irmã do botão/zoom, nunca aninhada. UX-05: na Pokédex fica no
          // canto inferior direito; o número nacional ocupa o rodapé à esquerda (pokedex.module.css).
          <VariantPriceSummary
            price={shownPrice.price}
            cardName={representative.cardName}
            variantName={shownPrice.variantLabel}
            languageCode={shownPrice.languageCode}
            now={priceNow}
            interactive
            appearance="overlay"
            className={`${acervoStyles.priceTag} ${freeStyles.priceTagButton} ${styles.priceTagRight}`}
            glyphClassName={acervoStyles.priceTagGlyph}
          />
        ) : null}
        {/* Momento de captura: esfera MMKYU (substitui o selo com troféu). */}
        {celebrating ? <CaptureBurst /> : null}
        {showQuantities && position.copiesInCollection > 1 ? (
          <span className={`${acervoStyles.qty} ${styles.qtyFooter}`} aria-hidden="true">
            ×{formatCount(position.copiesInCollection)}
          </span>
        ) : null}
      </div>
      {/* UX-01 (ajuste do proprietário): o número nacional vive só dentro do card, como na
          Pokédex; abaixo, só o nome. O nome da carta conquistada continua no zoom, no
          painel e no rótulo acessível. */}
      <div className={acervoStyles.meta} aria-hidden="true">
        <div className={acervoStyles.name}>{position.speciesName}</div>
      </div>
    </article>
  );
}

/**
 * Moldura de carta com a arte oficial da espécie (posição sem carta representante).
 *
 * UX-01: o número nacional fica dentro do card, em contorno, no mesmo padrão da
 * grade da Pokédex (species-grid). Etiqueta
 * visível só onde informa algo acionável ou incomum — "No seu acervo" e "Em outra
 * coleção"; "Falta" é o estado padrão, comunicado pela arte apagada e, para leitor
 * de tela, pela descrição completa do card (`stateDescription`).
 */
function SpeciesSlot({
  position,
  artUrl,
  priority,
  addable,
}: {
  position: PokedexPosition;
  artUrl: string | null;
  priority: boolean;
  addable: boolean;
}) {
  const tagged = position.state === "AVAILABLE" || position.state === "ELSEWHERE";
  return (
    <div className={styles.slot} data-state={position.state}>
      <span className={styles.dexNumber} aria-hidden="true">
        {formatDex(position.number)}
      </span>
      <span className={styles.slotArt}>
        {artUrl ? (
          <SpeciesArtwork src={artUrl} priority={priority} />
        ) : (
          <Pokeball className="h-1/3 w-1/3 text-foreground/[0.08]" strokeWidth={1.25} aria-hidden="true" />
        )}
      </span>
      {position.state === "OWNED" ? (
        <span className={styles.owned} aria-hidden="true">
          <Check className="h-3.5 w-3.5" strokeWidth={3} />
        </span>
      ) : tagged ? (
        <span className={styles.stateTag} data-state={position.state} aria-hidden="true">
          {stateTag(position.state)}
        </span>
      ) : null}
      {addable && position.state !== "OWNED" ? (
        <span className={styles.addHint} data-state={position.state} aria-hidden="true">
          <Plus className="h-4 w-4" strokeWidth={2.5} />
        </span>
      ) : null}
    </div>
  );
}
