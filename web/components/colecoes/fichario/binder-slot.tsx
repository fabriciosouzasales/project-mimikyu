"use client";

import { createContext, useCallback, useContext, useEffect, useRef, useState, type RefObject } from "react";
import * as TooltipPrimitive from "@radix-ui/react-tooltip";
import { useDndContext, useDraggable, useDroppable, type DraggableSyntheticListeners } from "@dnd-kit/core";
import {
  BetweenVerticalStart,
  Bookmark,
  BookmarkPlus,
  BookmarkX,
  Check,
  Crop,
  ImageOff,
  Inbox,
  Lock,
  LockOpen,
  Maximize2,
  Plus,
  RefreshCw,
  Replace,
  Shuffle,
  Trash2,
  Undo2,
  Ungroup,
  ZoomIn,
  type LucideIcon,
} from "lucide-react";
import { cardFrontUrl, formatCollectorNumber } from "@/lib/colecoes/acervo";
import { type BinderSlot, type RegionImage, type SlotImage, canReserveCurrent, hasReservation, isOccupied, slotDescription } from "@/lib/colecoes/binder";
import { canViewCard, cardViewTransitionName } from "@/lib/colecoes/binder-card-view";
import { regionObjectPosition } from "@/lib/colecoes/binder-region";
import { type SpeciesReference, formatNationalNumber, shouldShowSpeciesReference, speciesReferenceLabel } from "@/lib/colecoes/binder-species";
import { speciesArtworkUrl } from "@/lib/pokedex/artwork";
import { type VariantPrice, formatBrl, isPriceMuted, isPriceShown, priceAccessibleText, priceIndicator, priceState } from "@/lib/pricing/variant-pricing";
import { StateGlyph } from "@/components/card/variant-price-summary";
import { editorPocketActions } from "@/lib/colecoes/editor-binder";
import { cn } from "@/lib/utils";
import { type BinderWishTarget, binderWishState, binderWishTarget, wishToggleLabel } from "@/lib/wishlist/wishlist";
import { PocketArt } from "./binder-page";
import { BinderWishContext } from "./binder-wish";
import { BinderFavoriteContext } from "./binder-favorites";
import { FavoriteHeartIcon } from "@/components/pokedex/favorite-heart";
import { favoriteToggleLabel } from "@/lib/favorites/card-favorites";
import { binderFavoriteCardId, binderFavoriteCornerSize, binderMarkerLayout } from "@/lib/colecoes/binder-favorites";

const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL;

/**
 * POKEDEX-BINDER-SPECIES-REFERENCE: exibição das referências de espécie do
 * fichário (preferência persistida, ajuste A). `false` em todo fichário que
 * não é de Pokédex — o bolso vazio segue exatamente como antes.
 */
export const SpeciesReferenceVisibleContext = createContext(false);

/**
 * P2 UI E3: bolsos que a PRÉVIA da organização automática preencheria (ids
 * da 5343). Projeção local, só visual: nunca é posição gravada, não muda
 * seleção, arrasto nem navegação. `null` = sem prévia ativa.
 */
export const AutoArrangeProjectionContext = createContext<ReadonlySet<string> | null>(null);

/**
 * V1-09: preço NM por variante para a etiqueta do bolso. Só o fichário do
 * DONO fornece (preferência "Exibir preços" ligada); fichário compartilhado e
 * vitrine pública usam o valor padrão `null` — nenhuma etiqueta (D3).
 */
export const BinderPriceContext = createContext<{ prices: ReadonlyMap<string, VariantPrice>; now: number } | null>(null);

/**
 * V1-08: bolso que empresta o `view-transition-name` à carta durante o morph
 * para a lupa ("Ver carta") — o mesmo princípio da miniatura do Catálogo.
 * `null` (padrão) = nenhum bolso marcado.
 */
export const CardViewTransitionContext = createContext<string | null>(null);

/** Onde menus flutuantes são montados: dentro do diálogo do fichário (foco e tela cheia). */
export const BinderPortalContext = createContext<RefObject<HTMLElement | null> | null>(null);

/** `available`: carta ainda sem bolso (Cartas disponíveis) — `slotId` carrega a alocação. */
export type SlotDragData = { kind: "slot" | "tray" | "available"; slotId: string };

export type SlotHandlers = {
  /**
   * Clique, toque ou Enter/Espaço na carta. `open` (UX-03A): o gesto pede a
   * ampliação — clique de mouse, teclado, ou toque num bolso cujas ações já
   * estavam à mostra. No primeiro toque (celular/tablet) é falso: o toque só
   * revela as ações do bolso, como antes (E4 · D-E4-7).
   */
  onActivate: (slot: BinderSlot, additive: boolean, open?: boolean) => void;
  onToggleSelect: (slot: BinderSlot) => void;
  onToggleLock: (slot: BinderSlot) => void;
  onToTray: (slot: BinderSlot) => void;
  /** Devolve a carta que está na Bandeja ao próprio bolso (nada é gravado). */
  onReturnFromTray: (slot: BinderSlot) => void;
  onReserve: (slot: BinderSlot) => void;
  onClearReserve: (slot: BinderSlot) => void;
  /** Pede confirmação antes de tirar do fichário (o "Desfazer" continua depois). */
  onRemove: (slot: BinderSlot) => void;
  /** Bolso vazio (ou só reservado) e solto: abre "Adicionar carta" (P2-BINDER-CAPACITY-AND-EMPTY-SLOT-01). */
  onAddCard: (slot: BinderSlot) => void;
  /** Bolso com imagem personalizada (C-198): ver, ajustar, substituir ou remover. */
  onOpenImage: (slot: BinderSlot, mode: "view" | "frame" | "replace" | "remove") => void;
  /** Inserir espaço antes deste bolso (5243): prévia do banco → confirmação quando atravessa página. */
  onInsertGap: (slot: BinderSlot) => void;
  /** Imagem em 2 bolsos (5240): ver, ajustar, substituir ou separar. */
  onOpenRegion: (regionId: string, mode: RegionDialogMode) => void;
  /**
   * V1-07: qual ação de reserva por carta escolhida o bolso oferece ("reserve" no
   * vazio, "change" no reservado da proprietária). Opcional: fichário
   * compartilhado / somente leitura não fornece — nada aparece.
   */
  reserveForMode?: (slot: BinderSlot) => "reserve" | "change" | null;
  /** V1-07: abre o seletor "Reservar para uma carta" / "Trocar carta reservada". */
  onReserveFor?: (slot: BinderSlot) => void;
  /**
   * V1-08: "Ver carta" — lupa da carta presente ou da reservada (só consulta).
   * Opcional: sem ele, nenhuma ação nova aparece.
   */
  onViewCard?: (slot: BinderSlot) => void;
  /**
   * V1-13 · E2-1: fichário compartilhado aberto pelo EDITOR. Só as ações do
   * incremento aparecem — Bandeja, Adicionar carta, Tirar do fichário e Ver
   * carta. Nada de reserva, fixação, espaço, imagem ou mesclagem (exclusivos
   * do titular ou de incrementos seguintes). Ausente = comportamento do titular.
   * Esconder um botão não é autorização: o servidor decide cada chamada.
   */
  editorCore?: boolean;
};

export type RegionDialogMode = "view" | "frame" | "replace" | "separate";

const SHEEN = "linear-gradient(115deg, hsl(0 0% 100% / 0.2) 0%, transparent 32%, transparent 68%, hsl(0 0% 100% / 0.06) 100%)";
const RING = "focus:outline-none focus-visible:ring-2 focus-visible:ring-[hsl(40_70%_62%)] focus-visible:ring-offset-1 focus-visible:ring-offset-black/80";

/**
 * Bolso do fichário — recuperado do spike `binder-nav-01/binder-slot-full.tsx`
 * e `slot-quick-actions.tsx` (P2-B-SPIKE-RECOVERY-01), ligado aos dados reais
 * da 5223 e só às ações com contrato:
 *
 *  - bolso escuro com abertura e reflexo do plástico, carta ocupando o bolso;
 *  - selos persistentes: cadeado (azul-frio) e divergência da reserva no
 *    canto direito;
 *  - P2-B-CARD-QUICK-ACTIONS-01: o menu "…" saiu. No canto superior
 *    ESQUERDO, um botão circular de seleção (um clique marca/desmarca,
 *    dourado quando marcada). Na BASE, a cápsula do spike com ações diretas,
 *    nesta ordem: Bandeja (levar/devolver) · Reserva (reservar/liberar) ·
 *    Fixação (fixar/soltar) · Retirada (pede confirmação; "Desfazer" depois).
 *    Aparece em hover/foco; no toque, tocar a carta dá foco e revela, tocar
 *    fora esconde. Cada botão reflete o estado real do bolso e fica
 *    indisponível (aria-disabled + tooltip com o motivo) quando não se aplica;
 *    bolso sem carta só mostra o que vale para ele (reserva e fixação).
 *    Do spike ficam de fora, sem botão fictício: Favoritar e Substituir (sem
 *    contrato). "Adicionar carta" no bolso vazio voltou em P2-BINDER-
 *    CAPACITY-AND-EMPTY-SLOT-01 (5230 lista as cartas sem bolso; 5131
 *    posiciona) e "Adicionar imagem" (o `ImagePlus` do spike) em
 *    P2-BINDER-CUSTOM-IMAGES-CLOSEOUT-AND-FRONTEND-01, como aba do mesmo
 *    seletor (5231–5236);
 *  - bolso com imagem personalizada (C-198): a imagem cobre o bolso com o
 *    enquadramento salvo, sob o mesmo plástico; não arrasta, não recebe
 *    carta, não é selecionável nem fixável. Cápsula própria: Ver · Ajustar ·
 *    Substituir · Remover;
 *  - com seleção ativa, as ações individuais somem e clicar alterna a
 *    seleção (regra do spike, BINDER-MULTISELECT-UX-01); bolso vazio nunca
 *    é selecionável.
 */
export function BinderSlotView({
  slot,
  sizes,
  priority,
  editable,
  selected,
  selectionActive,
  inTray,
  placing,
  isSource,
  pocket,
  handlers,
  dimmed = false,
  placingAvailable = false,
  canInsertGap = false,
}: {
  slot: BinderSlot;
  sizes: string;
  priority: boolean;
  editable: boolean;
  selected: boolean;
  selectionActive: boolean;
  inTray: boolean;
  /** Há uma carta "na mão" (arrastando ou escolhida na Bandeja). */
  placing: boolean;
  isSource: boolean;
  /** Largura do bolso em px (encaixe): dimensiona os controles para caber em 4×5 e 5×4. */
  pocket: number;
  handlers: SlotHandlers;
  /** "Só desta coleção": bolso de outra coleção do fichário compartilhado (só visual). */
  dimmed?: boolean;
  /** A carta "na mão" é uma carta disponível: só bolso vazio recebe (nunca substitui). */
  placingAvailable?: boolean;
  /** "Abrir espaço antes deste bolso" vale aqui (bolso com conteúdo, sem barreira, fora de "Só desta coleção"). */
  canInsertGap?: boolean;
}) {
  const occupied = isOccupied(slot);
  const reserved = !occupied && slot.state === "RESERVED_EMPTY";
  const image = !occupied && !reserved ? (slot.image ?? null) : null;
  // D3: só o bolso visualmente vazio mostra a referência (carta, reserva, imagem e mesclagem têm prioridade).
  const speciesVisible = useContext(SpeciesReferenceVisibleContext);
  const speciesRef = shouldShowSpeciesReference(slot, speciesVisible) ? (slot.speciesRef ?? null) : null;
  // Prévia: só o bolso que aqui também está reservado e vazio (se a tela já diverge, não projeta).
  const projection = useContext(AutoArrangeProjectionContext);
  const projected = reserved && !slot.image && projection !== null && projection.has(slot.slotId);
  const canDrag = editable && occupied && !slot.locked && !inTray && !selectionActive;
  // Bolso com imagem nunca recebe carta (o banco recusa com SLOT_HAS_IMAGE).
  const canDrop = editable && !slot.locked && !image && (!inTray || isSource) && !(placingAvailable && occupied);
  const drag = useDraggable({
    id: `slot:${slot.slotId}`,
    data: { kind: "slot", slotId: slot.slotId } satisfies SlotDragData,
    disabled: !canDrag,
  });
  const drop = useDroppable({ id: `pocket:${slot.slotId}`, disabled: !canDrop });
  const { active: anyDrag } = useDndContext();
  const setRefs = useCallback(
    (node: HTMLDivElement | null) => {
      drag.setNodeRef(node);
      drop.setNodeRef(node);
    },
    [drag, drop],
  );

  const face = occupied ? slot.present : slot.expected;
  // V1-09: etiqueta de preço só para a carta presente (nunca reserva, imagem ou bolso vazio).
  const priceCtx = useContext(BinderPriceContext);
  const variantId = occupied && !image ? (slot.present?.cardVariantId ?? null) : null;
  const price = priceCtx && variantId ? (priceCtx.prices.get(variantId.toLowerCase()) ?? null) : null;
  const priceShown = price !== null && priceCtx !== null && isPriceShown(priceState(price, priceCtx.now));
  const src = cardFrontUrl(SUPABASE_URL, face?.imagePath ?? null);
  const number = face?.collectorNumber ? formatCollectorNumber(face.collectorNumber, face.collectorTotal) : null;
  // V1-11 W5: Lista de desejos — só no fichário do titular (contexto), só com referência legível e estado lido.
  const wishCtx = useContext(BinderWishContext);
  const wishTarget = wishCtx && !image ? binderWishTarget(slot) : null;
  const wished = wishTarget && wishCtx ? binderWishState(wishTarget, wishCtx) : null;
  const wishShown = wishTarget !== null && wished !== null;
  // V1-10 (extensão): Favorito — só no fichário do titular (contexto), carta inequívoca e estado lido.
  const favCtx = useContext(BinderFavoriteContext);
  const favCardId = favCtx ? binderFavoriteCardId(slot) : null;
  const favShown = favCardId !== null && favCtx !== null && favCtx.known.has(favCardId);
  const favorited = favShown && favCtx !== null && favCardId !== null && favCtx.favorites.has(favCardId);
  // Spike binder-nav-01 (EmptySlotQuickActions): bolso vazio e solto convida a "Adicionar carta".
  const addable = editable && !occupied && !image && !slot.locked && !selectionActive && !placing && !inTray;
  const label = [slotDescription(slot), projected ? "prévia: receberia uma carta na organização automática" : null, priceShown && priceCtx ? priceAccessibleText(price, priceCtx.now) : null, speciesRef ? speciesReferenceLabel(speciesRef) : null, addable ? "Enter para adicionar carta" : null, handlers.onViewCard && canViewCard(slot) && (!editable || occupied) ? "Enter para ver a carta" : null, dimmed ? "de outra coleção" : null, slot.locked ? "bolso fixado" : null, inTray ? "carta na Bandeja" : null, selected ? "selecionada" : null]
    .filter(Boolean)
    .join(", ");
  const validDrop = drop.isOver && canDrop && !isSource;
  const lockedDuringDrag = slot.locked && (!!anyDrag || placing);
  // Selecionar não depende de editar (é só tela); as ações gravam e respeitam o modo leitura.
  const canSelect = occupied && !inTray;
  const showActions = editable && !selectionActive;
  // Controles proporcionais ao bolso: legíveis em 2×2, sem cobrir a arte em 5×4.
  const control = Math.round(Math.min(26, Math.max(18, pocket * 0.2)));
  // Canto superior direito: Favorito ao lado do Desejos; em bolso estreito, abaixo dele, com os selos
  // (cadeado, divergência) passando para a coluna esquerda, sob o "Selecionar" — mesmas alturas de antes.
  const marks = binderMarkerLayout({ control, pocket, wish: wishShown, favorite: favShown });
  const badgeShift = marks.shift;

  // V1-08: morph bolso → lupa (só enquanto o fichário marca este bolso).
  const viewTransitionSource = useContext(CardViewTransitionContext) === slot.slotId;

  // UX-03A: toque que só revela as ações do bolso (o grupo ainda não tinha o foco).
  const touchReveal = useRef(false);
  const activate = (event: React.MouseEvent | React.KeyboardEvent, viaKeyboard = false) => {
    const additive = "ctrlKey" in event && (event.ctrlKey || event.metaKey || event.shiftKey);
    const open = viaKeyboard || !touchReveal.current;
    touchReveal.current = false;
    handlers.onActivate(slot, additive, open);
  };

  return (
    <div
      ref={setRefs}
      role="group"
      aria-label={label}
      className="group/slot relative overflow-hidden rounded-[4px] transition-[opacity,filter] duration-200 ease-out motion-reduce:transition-none"
      style={{
        aspectRatio: "8 / 11",
        background: occupied || image ? "hsl(0 0% 3% / 0.4)" : "hsl(0 0% 0% / 0.32)",
        boxShadow: ["inset 1px 1px 0 hsl(0 0% 100% / 0.14)", "inset -1px -1px 0 hsl(0 0% 0% / 0.4)", "inset 0 3px 7px rgba(0,0,0,0.55)"].join(", "),
        opacity: drag.isDragging ? 0.35 : dimmed ? 0.3 : selectionActive && occupied && !selected ? 0.7 : 1,
        filter: dimmed ? "saturate(0.35)" : undefined,
      }}
    >
      {!occupied && !reserved && !image ? (
        <div
          className="pointer-events-none absolute inset-[10%]"
          style={{ backgroundImage: "repeating-linear-gradient(0deg, hsl(0 0% 100% / 0.03) 0px, hsl(0 0% 100% / 0.03) 1px, transparent 1px, transparent 6px)" }}
          aria-hidden
        />
      ) : null}

      {/* Área principal: a carta (ou a reserva). Clique: colocar a carta da mão, alternar seleção ou só focar. */}
      <div
        role="button"
        tabIndex={0}
        aria-label={label}
        // UX-03A: "pressionado" só no modo de seleção — fora dele, Enter/Espaço amplia a carta.
        aria-pressed={occupied && selectionActive ? selected : undefined}
        // Captura (não é sobrescrita pelos listeners do arraste): no toque, se as ações
        // do bolso ainda não estavam à mostra, este toque só as revela.
        onPointerDownCapture={(event) => {
          const group = event.currentTarget.parentElement;
          touchReveal.current = event.pointerType === "touch" && !(group?.contains(document.activeElement) ?? false);
        }}
        onClick={(event) => activate(event)}
        onKeyDown={(event) => {
          if (event.key === "Enter" || event.key === " ") {
            event.preventDefault();
            activate(event, true);
          }
        }}
        className={cn(
          "absolute inset-0 overflow-hidden outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-[hsl(40_70%_62%)]",
          canDrag ? "cursor-grab active:cursor-grabbing" : image && placing ? "cursor-not-allowed" : "cursor-pointer",
        )}
        style={viewTransitionSource ? ({ viewTransitionName: cardViewTransitionName(slot.slotId) } as React.CSSProperties) : undefined}
        {...(canDrag ? (drag.listeners as DraggableSyntheticListeners) : undefined)}
      >
        {occupied ? (
          <PocketArt src={src} name={face?.cardName ?? null} number={number} priority={priority} sizes={sizes} />
        ) : image ? (
          <SlotImageArt image={image} priority={priority} />
        ) : speciesRef ? (
          <SpeciesReferenceArt reference={speciesRef} />
        ) : reserved ? (
          <span className="absolute inset-0 block">
            <span className="absolute inset-0 block opacity-25 grayscale-[0.7]">
              <PocketArt src={src} name={null} number={null} priority={false} sizes={sizes} />
            </span>
            <span
              className="absolute inset-x-[6%] bottom-[6%] rounded-[3px] px-1 py-0.5 text-center text-[9px] font-semibold leading-tight text-white/80 sm:text-[10px]"
              style={{ background: "hsl(0 0% 0% / 0.55)" }}
              aria-hidden
            >
              <span className="block truncate">{face?.cardName ?? "Reservado"}</span>
              <span className="block text-white/55">Falta{number ? ` · ${number}` : ""}</span>
            </span>
          </span>
        ) : null}
      </div>

      {addable ? (
        <div
          className="pointer-events-none absolute inset-0 flex items-center justify-center opacity-0 transition-opacity duration-150 group-hover/slot:opacity-100 group-focus-within/slot:opacity-100 motion-reduce:transition-none"
          aria-hidden
        >
          <span
            className="flex items-center justify-center rounded-full text-white/80"
            style={{ width: control + 6, height: control + 6, background: "hsl(0 0% 0% / 0.5)", boxShadow: "inset 0 0 0 1px hsl(0 0% 100% / 0.22)" }}
          >
            <Plus style={{ width: control * 0.55, height: control * 0.55 }} />
          </span>
        </div>
      ) : null}

      {projected ? (
        <div className="pointer-events-none absolute inset-0 z-[5] rounded-[4px]" style={{ outline: "1.5px dashed hsl(40 70% 62% / 0.9)", outlineOffset: -3 }} aria-hidden>
          <span
            className="absolute left-[6%] top-[6%] rounded-full px-1.5 py-px text-[9px] font-bold uppercase tracking-wide sm:text-[10px]"
            style={{ background: "hsl(0 0% 0% / 0.65)", color: "hsl(40 80% 78%)" }}
          >
            Prévia
          </span>
        </div>
      ) : null}

      {priceShown && price && priceCtx ? (
        <PriceTag price={price} now={priceCtx.now} pocket={pocket} yieldToActions={showActions && !placing && !selectionActive} />
      ) : null}

      {/* Abertura e reflexo do plástico (spike). */}
      <div className="pointer-events-none absolute inset-x-0 top-[7%] h-[2px]" style={{ background: "hsl(0 0% 100% / 0.16)" }} aria-hidden />
      <div className="pointer-events-none absolute inset-0" style={{ backgroundImage: SHEEN, opacity: occupied || image ? 0.35 : 0.75 }} aria-hidden />
      <div className="pointer-events-none absolute inset-0 rounded-[4px]" style={{ boxShadow: "inset 0 0 0 1px hsl(0 0% 100% / 0.1)" }} aria-hidden />

      {inTray ? (
        <div
          className="pointer-events-none absolute inset-0 z-10 flex flex-col items-center justify-center gap-1 text-[10px] font-semibold text-[hsl(40_80%_78%)]"
          style={{ background: "hsl(0 0% 0% / 0.72)", boxShadow: "inset 0 0 0 1px hsl(40 70% 62% / 0.6)" }}
          aria-hidden
        >
          <Inbox className="h-4 w-4" />
          Na Bandeja
        </div>
      ) : null}

      {slot.locked ? (
        <Badge side={marks.badgeSide} tone="hsl(205 80% 75%)" shift={badgeShift}>
          <Lock className="h-2 w-2 sm:h-2.5 sm:w-2.5" fill="currentColor" aria-hidden />
        </Badge>
      ) : null}
      {slot.state === "OCCUPIED_MISMATCH" ? (
        <Badge side={marks.badgeSide} offset={slot.locked ? 1 : 0} shift={badgeShift} tone="hsl(38 92% 70%)" title="Diferente da carta reservada">
          <Shuffle className="h-2 w-2 sm:h-2.5 sm:w-2.5" aria-hidden />
        </Badge>
      ) : null}

      {!selected ? (
        <div
          className="pointer-events-none absolute inset-0 rounded-[4px] opacity-0 transition-opacity duration-150 group-hover/slot:opacity-100 group-focus-within/slot:opacity-100"
          style={{ boxShadow: "0 0 0 1px hsl(0 0% 100% / 0.35)" }}
          aria-hidden
        />
      ) : (
        <>
          <div className="pointer-events-none absolute inset-0 rounded-[4px]" style={{ background: "hsl(40 70% 62% / 0.06)" }} aria-hidden />
          <div
            className="pointer-events-none absolute inset-0 rounded-[4px]"
            style={{ boxShadow: "0 0 0 2px hsl(40 70% 62% / 0.85), 0 6px 12px -4px rgba(0,0,0,0.45)" }}
            aria-hidden
          />
        </>
      )}

      {validDrop || (placing && canDrop && !isSource && !anyDrag) ? (
        <div
          className="pointer-events-none absolute inset-0 z-20 rounded-[4px]"
          style={
            validDrop
              ? { background: "hsl(40 70% 62% / 0.12)", boxShadow: "0 0 0 2px hsl(40 70% 62% / 0.85), 0 0 14px 2px hsl(40 70% 62% / 0.3)" }
              : { boxShadow: "inset 0 0 0 1px hsl(40 70% 62% / 0.45)" }
          }
          aria-hidden
        />
      ) : null}
      {lockedDuringDrag ? (
        <div
          className="pointer-events-none absolute inset-0 z-20 rounded-[4px]"
          style={{
            background: "hsl(0 0% 0% / 0.45)",
            backgroundImage: "repeating-linear-gradient(135deg, hsl(0 0% 100% / 0.06) 0px, hsl(0 0% 100% / 0.06) 2px, transparent 2px, transparent 8px)",
            boxShadow: "inset 0 0 0 1px hsl(205 40% 70% / 0.3)",
          }}
          aria-hidden
        />
      ) : null}

      {canSelect && (editable || selectionActive) ? (
        <SelectButton
          selected={selected}
          visible={selected || selectionActive}
          size={control}
          name={face?.cardName ?? "carta"}
          onToggle={() => handlers.onToggleSelect(slot)}
        />
      ) : null}

      {wishShown && wishTarget && face ? (
        <WishMark
          target={wishTarget}
          wished={wished === true}
          inert={selectionActive || placing}
          size={marks.size}
          name={[face.cardName, [face.setCode?.toUpperCase(), number].filter(Boolean).join(" · ")].filter(Boolean).join(" — ")}
          // Reserva só da carta ("*"): sem rótulo de acabamento — a escolha vem depois, explícita.
          variantLabel={
            occupied ? (slot.present?.variantLabel ?? null) : wishTarget.kind === "position" && wishTarget.finish === "*" ? null : (slot.expected?.finishName ?? null)
          }
        />
      ) : null}

      {favShown && favCardId && face ? (
        <FavoriteMark
          cardId={favCardId}
          favorited={favorited}
          inert={selectionActive || placing}
          size={marks.size}
          beside={wishShown && !marks.stacked ? marks.size + marks.gap : 0}
          below={wishShown && marks.stacked ? marks.size + STACK_GAP : 0}
          corner={binderFavoriteCornerSize(pocket)}
          name={[face.cardName, [face.setCode?.toUpperCase(), number].filter(Boolean).join(" · ")].filter(Boolean).join(" — ")}
        />
      ) : null}

      {showActions && !placing && !selectionActive ? (
        <>
          <div
            className="pointer-events-none absolute inset-x-0 bottom-0 h-[30%] opacity-0 transition-opacity duration-150 group-hover/slot:opacity-100 group-focus-within/slot:opacity-100"
            style={{ background: "linear-gradient(0deg, hsl(0 0% 0% / 0.42) 0%, transparent 100%)" }}
            aria-hidden
          />
          <div
            className={cn(
              "pointer-events-none absolute inset-x-0 bottom-0 z-30 h-[30%] opacity-0 transition-opacity duration-150 motion-reduce:transition-none",
              "group-hover/slot:pointer-events-auto group-hover/slot:opacity-100",
              "group-focus-within/slot:pointer-events-auto group-focus-within/slot:opacity-100",
            )}
          >
            {image ? (
              handlers.editorCore ? null : <ImageQuickActions slot={slot} size={control} handlers={handlers} canInsertGap={canInsertGap} />
            ) : (
              handlers.editorCore ? (
                <EditorQuickActions slot={slot} occupied={occupied} reserved={reserved} inTray={inTray} size={control} handlers={handlers} canInsertGap={canInsertGap} />
              ) : (
                <QuickActions slot={slot} occupied={occupied} reserved={reserved} inTray={inTray} size={control} handlers={handlers} canInsertGap={canInsertGap} />
              )
            )}
          </div>
        </>
      ) : null}
    </div>
  );
}

/**
 * Etiqueta de preço NM (V1-09, referência Delphox): pequena, escura, no canto
 * inferior ESQUERDO da carta — livre de selos (cadeado e divergência ficam no
 * canto direito superior; seleção no esquerdo superior). Fica sob o plástico,
 * não intercepta toque/arraste e cede a base às ações rápidas: some enquanto
 * a cápsula aparece (hover/foco) e volta em seguida. Valor unitário; preço
 * antigo ou sem data confirmada aparece atenuado E com o ícone do estado
 * (relógio com seta / calendário cortado) — a cor não é o único sinal (C1;
 * contraste ≥ 5,4:1 mesmo atenuado). O valor e o estado entram no nome
 * acessível do bolso.
 */
function PriceTag({ price, now, pocket, yieldToActions }: { price: VariantPrice; now: number; pocket: number; yieldToActions: boolean }) {
  const state = priceState(price, now);
  const muted = isPriceMuted(state);
  const indicator = priceIndicator(state);
  // Legível em 2×2 sem cobrir a arte em 5×4.
  const fontSize = Math.round(Math.min(11, Math.max(8, pocket * 0.075)));
  return (
    <span
      className={cn(
        "pointer-events-none absolute bottom-[4%] left-[4%] z-[5] inline-flex items-center gap-[2px] rounded-[3px] px-1 py-[2px] font-semibold leading-none tabular-nums transition-opacity duration-150 motion-reduce:transition-none",
        yieldToActions && "group-hover/slot:opacity-0 group-focus-within/slot:opacity-0",
      )}
      style={{
        fontSize,
        color: muted ? "hsl(0 0% 100% / 0.62)" : "hsl(0 0% 100% / 0.95)",
        background: "hsl(0 0% 4% / 0.78)",
        boxShadow: "0 1px 3px rgba(0,0,0,0.45), inset 0 0 0 1px hsl(0 0% 100% / 0.08)",
      }}
      data-price-state={state}
      aria-hidden
    >
      {indicator && indicator.glyph !== "current" ? (
        <StateGlyph indicator={indicator} className="shrink-0" style={{ width: fontSize, height: fontSize }} />
      ) : null}
      {formatBrl(price.brlAmount as number)}
    </span>
  );
}

/**
 * Referência de espécie no bolso vazio (POKEDEX-BINDER-SPECIES-REFERENCE):
 * de cima para baixo, arte oficial atenuada, nome oficial centralizado
 * (`pokemon_species.canonical_name`, via 5259) e número nacional discreto.
 * Não é carta — sem moldura, selo ou brilho de carta possuída.
 *
 * Tipografia escala com a largura do próprio bolso (container query, `cqw`),
 * com piso legível para a grade 4×4 e teto para grades largas. Nome longo
 * trunca com reticências numa única linha (o nome completo segue no rótulo
 * acessível do bolso). Arte de 320 px (WebP endereçado por conteúdo),
 * carregada sob demanda; se não houver arte ou ela falhar, ficam nome e
 * número (o bolso continua vazio).
 */
const SPECIES_REFERENCE_CONTAINER = { containerType: "inline-size" } as const;
const SPECIES_NAME_SIZE = { fontSize: "clamp(8px, 10.5cqw, 12px)" } as const;
const SPECIES_NUMBER_SIZE = { fontSize: "clamp(7px, 8.5cqw, 10px)" } as const;

function SpeciesReferenceArt({ reference }: { reference: SpeciesReference }) {
  const url = speciesArtworkUrl(reference.artworkPath);
  const [failed, setFailed] = useState(false);
  useEffect(() => setFailed(false), [url]);
  return (
    <span
      className="pointer-events-none absolute inset-0 flex flex-col items-center px-[6%] pb-[6%] pt-[10%]"
      style={SPECIES_REFERENCE_CONTAINER}
      aria-hidden
    >
      <span className="flex min-h-0 w-full flex-1 items-center justify-center">
        {url && !failed ? (
          // eslint-disable-next-line @next/next/no-img-element -- arte pública e imutável (hash no caminho); sem otimizador para 1.025 bolsos
          <img
            src={url}
            alt=""
            width={320}
            height={320}
            draggable={false}
            decoding="async"
            loading="lazy"
            className="aspect-square h-auto max-h-full w-[82%] max-w-full object-contain opacity-[0.26] grayscale-[0.35]"
            onError={() => setFailed(true)}
          />
        ) : null}
      </span>
      <span
        className="mt-[4%] block w-full truncate text-center font-semibold leading-tight text-white/55"
        style={SPECIES_NAME_SIZE}
      >
        {reference.speciesName}
      </span>
      <span
        className="block w-full text-center font-semibold leading-tight tabular-nums tracking-wide text-white/40"
        style={SPECIES_NUMBER_SIZE}
      >
        {formatNationalNumber(reference.nationalNumber)}
      </span>
    </span>
  );
}

/**
 * Imagem personalizada no bolso: cobre o bolso com o enquadramento salvo
 * (`object-position` 50% foco%). URL assinada de 1 h ou prévia local; se não
 * carregar, aviso discreto — o bolso continua "com imagem" (nunca vira vazio).
 */
function SlotImageArt({ image, priority }: { image: SlotImage; priority: boolean }) {
  const [failed, setFailed] = useState(false);
  useEffect(() => setFailed(false), [image.url]);
  if (!image.url || failed) {
    return (
      <span
        className="absolute inset-0 flex flex-col items-center justify-center gap-1 px-1 text-center text-[9px] font-semibold leading-tight text-white/55 sm:text-[10px]"
        style={{ background: "linear-gradient(160deg, hsl(0 0% 14%), hsl(0 0% 7%))" }}
        aria-hidden
      >
        <ImageOff className="h-3.5 w-3.5 opacity-70" />
        Imagem indisponível
      </span>
    );
  }
  return (
    // eslint-disable-next-line @next/next/no-img-element -- URL assinada do bucket privado (1 h) ou prévia local blob:
    <img
      src={image.url}
      alt=""
      draggable={false}
      decoding="async"
      loading={priority ? "eager" : "lazy"}
      className="absolute inset-0 h-full w-full object-cover"
      style={{ objectPosition: `50% ${image.focalY}%` }}
      onError={() => setFailed(true)}
    />
  );
}

function Badge({
  side,
  tone,
  title,
  offset = 0,
  shift = 0,
  children,
}: {
  side: "left" | "right";
  tone: string;
  title?: string;
  offset?: number;
  /** px extras (W5: espaço do marcador da Lista de desejos acima dos selos). */
  shift?: number;
  children: React.ReactNode;
}) {
  return (
    <div
      className={cn(
        "pointer-events-none absolute z-10 flex h-3.5 w-3.5 items-center justify-center rounded-full sm:h-4 sm:w-4",
        side === "left" ? "left-[6%]" : "right-[6%]",
      )}
      style={{ top: `calc(6% + ${offset * 1.25}rem + ${shift}px)`, background: "hsl(0 0% 0% / 0.55)", color: tone }}
      title={title}
      aria-hidden
    >
      {children}
    </div>
  );
}

/** Tooltip escuro do spike, montado dentro do diálogo (funciona em tela cheia). */
function Tip({ label, children }: { label: string; children: React.ReactNode }) {
  const portal = useContext(BinderPortalContext);
  return (
    <TooltipPrimitive.Root>
      <TooltipPrimitive.Trigger asChild>{children}</TooltipPrimitive.Trigger>
      <TooltipPrimitive.Portal container={portal?.current ?? undefined}>
        <TooltipPrimitive.Content
          side="top"
          sideOffset={6}
          collisionPadding={8}
          className="z-[95] select-none rounded-md px-2 py-1 text-[11px] font-medium text-white/90"
          style={{ background: "hsl(0 0% 6% / 0.96)", boxShadow: "0 6px 16px -4px rgba(0,0,0,0.6), 0 0 0 1px hsl(0 0% 100% / 0.1)" }}
        >
          {label}
          <TooltipPrimitive.Arrow style={{ fill: "hsl(0 0% 6% / 0.96)" }} />
        </TooltipPrimitive.Content>
      </TooltipPrimitive.Portal>
    </TooltipPrimitive.Root>
  );
}

/**
 * V1-11 W5 — marcador da Lista de desejos no bolso. Mesmo bookmark da W1 (identidade
 * única da Lista no produto), mas separado de "Reservar bolso": fica SOZINHO no canto
 * superior DIREITO, fora da cápsula de ações da base (onde a reserva mora com o rótulo
 * "Reservar este bolso"), e o nome acessível/tooltip dizem "Lista de desejos". Desejada
 * = bookmark dourado preenchido, sempre visível; não desejada = aparece só em hover/foco
 * do bolso (no toque, tocar o bolso revela, como as demais ações).
 *
 * O clique é tratado pelo `WishlistController` do Fichário (delegação por `data-wish-*`);
 * nunca chega ao bolso, ao arrasto nem à seleção. Com seleção ativa ou carta na mão, o
 * marcador fica inerte (o estado continua visível; o clique vai para o bolso).
 */
function WishMark({
  target,
  wished,
  inert,
  size,
  name,
  variantLabel,
}: {
  target: BinderWishTarget;
  wished: boolean;
  inert: boolean;
  size: number;
  name: string;
  variantLabel: string | null;
}) {
  const label = wishToggleLabel(name, variantLabel);
  return (
    <TooltipPrimitive.Provider delayDuration={300}>
      <Tip label={wished ? "Na Lista de desejos — clique para tirar" : "Adicionar à Lista de desejos"}>
        <button
          type="button"
          className={cn(
            "group/wish absolute right-[4%] top-[4%] z-30 flex items-center justify-center rounded-full transition-opacity duration-150 motion-reduce:transition-none",
            "opacity-0 aria-pressed:opacity-100",
            !inert && "group-hover/slot:opacity-100 group-focus-within/slot:opacity-100 focus-visible:opacity-100",
            inert && "pointer-events-none",
            RING,
          )}
          style={{ width: size + 8, height: size + 8, margin: -4 }}
          data-wish-variant={target.kind === "variant" ? target.variantId : undefined}
          data-wish-card={target.kind === "position" ? target.cardId : undefined}
          data-wish-finish={target.kind === "position" ? target.finish : undefined}
          data-wish-name={name}
          aria-pressed={wished}
          aria-label={label}
          disabled={inert}
          tabIndex={inert ? -1 : undefined}
          onPointerDown={(event) => event.stopPropagation()}
        >
          <span
            className={cn(
              "flex items-center justify-center rounded-full transition-[background-color,color,transform] duration-150 group-active/wish:scale-90 group-data-[pending]/wish:opacity-70 motion-reduce:transition-none",
              "bg-[hsl(0_0%_0%/0.55)] text-white/90 shadow-[0_1px_3px_rgba(0,0,0,0.45),inset_0_0_0_1.5px_hsl(0_0%_100%/0.6)]",
              "group-aria-pressed/wish:bg-[hsl(0_0%_0%/0.62)] group-aria-pressed/wish:text-[hsl(40_80%_62%)] group-aria-pressed/wish:shadow-[0_1px_3px_rgba(0,0,0,0.5),inset_0_0_0_1.5px_hsl(40_70%_62%/0.85)]",
            )}
            style={{ width: size, height: size }}
          >
            <Bookmark
              className="fill-transparent group-aria-pressed/wish:fill-current"
              style={{ width: size * 0.56, height: size * 0.56 }}
              strokeWidth={2.2}
              aria-hidden
            />
          </span>
        </button>
      </Tip>
    </TooltipPrimitive.Provider>
  );
}

/**
 * V1-10 (extensão) — coração de Favorito no bolso: o mesmo coração e a mesma cor
 * (`FavoriteHeartIcon`, `--favorite`) do Acervo e da Pesquisa, no tamanho
 * proporcional do bolso (como o marcador de Desejos), sem encolher. Fica à ESQUERDA do
 * marcador de Desejos quando a linha cabe; em bolso estreito, logo ABAIXO dele
 * (`binderMarkerLayout`), sem nenhuma área de toque sobreposta. Favorita = preenchido, sempre
 * visível; não favorita = contorno só em hover/foco do bolso (no toque, tocar o bolso
 * revela, como as demais ações).
 *
 * O clique é do `CardFavoritesController` da V1-10 (delegação por `data-card-fav`):
 * nunca chega ao bolso, ao arrasto, à seleção nem à lupa. Com seleção ativa ou carta
 * na mão, fica inerte (o estado continua visível).
 */
/** Vão vertical entre Desejos e Favorito em coluna (as áreas de toque encostam, sem sobrepor). */
const STACK_GAP = 4;

function FavoriteMark({
  cardId,
  favorited,
  inert,
  size,
  beside,
  below,
  corner,
  name,
}: {
  cardId: string;
  favorited: boolean;
  inert: boolean;
  size: number;
  /** px à esquerda do canto (o marcador de Desejos ao lado, em linha). */
  beside: number;
  /** px abaixo do topo (o marcador de Desejos acima, em coluna — bolso estreito). */
  below: number;
  /** Cateto do triângulo indicador na moldura (px). */
  corner: number;
  name: string;
}) {
  return (
    <>
    <TooltipPrimitive.Provider delayDuration={300}>
      <Tip label={favorited ? "Favorita — clique para tirar" : "Favoritar"}>
        <button
          type="button"
          className={cn(
            // Coração interativo: só com as ações reveladas (hover, foco, toque); o estado em repouso é o triângulo.
            // Invisível = não clicável: no toque, o 1º toque revela (foco no bolso), só o 2º alterna — nunca desfavorita "às cegas".
            "peer/fav group/fav pointer-events-none absolute z-30 flex items-center justify-center rounded-full opacity-0 transition-opacity duration-150 motion-reduce:transition-none",
            !inert &&
              "group-hover/slot:pointer-events-auto group-hover/slot:opacity-100 group-focus-within/slot:pointer-events-auto group-focus-within/slot:opacity-100 focus-visible:opacity-100",
            RING,
          )}
          // Em coluna (bolso estreito), a área de toque cresce só para os lados: não invade o Desejos acima nem a cápsula abaixo.
          style={
            below > 0
              ? { top: `calc(4% + ${below}px)`, right: `calc(4% + ${beside}px)`, width: size + 8, height: size, margin: "0 -4px" }
              : { top: "4%", right: `calc(4% + ${beside}px)`, width: size + 8, height: size + 8, margin: -4 }
          }
          data-card-fav={cardId}
          aria-pressed={favorited}
          aria-label={favoriteToggleLabel(name)}
          disabled={inert}
          tabIndex={inert ? -1 : undefined}
          onPointerDown={(event) => event.stopPropagation()}
        >
          <span
            className={cn(
              "flex items-center justify-center rounded-full transition-[background-color,color,transform] duration-150 group-active/fav:scale-90 group-data-[pending]/fav:opacity-70 motion-reduce:transition-none",
              "bg-[hsl(0_0%_0%/0.55)] text-white/90 shadow-[0_1px_3px_rgba(0,0,0,0.45),inset_0_0_0_1.5px_hsl(0_0%_100%/0.6)]",
              "group-aria-pressed/fav:bg-[hsl(0_0%_0%/0.62)] group-aria-pressed/fav:text-[hsl(var(--favorite))] group-aria-pressed/fav:shadow-[0_1px_3px_rgba(0,0,0,0.5),inset_0_0_0_1.5px_hsl(var(--favorite)/0.85)]",
            )}
            style={{ width: size, height: size }}
          >
            <FavoriteHeartIcon className="h-[58%] w-[58%] fill-transparent stroke-current group-aria-pressed/fav:fill-current" />
          </span>
        </button>
      </Tip>
    </TooltipPrimitive.Provider>
    {/*
      Indicador passivo (FAVORITES CORNER INDICATOR CORRECTION-01): triângulo `--favorite` no vértice
      superior direito da moldura, com coração vazado. Segue o `aria-pressed` do botão (inclusive a
      atualização otimista do controlador); some quando o coração interativo aparece — exceto com
      seleção ativa ou carta na mão, quando a ação está indisponível e só o indicador fica. Sem área
      de toque (pointer-events: none): não interfere em arrasto, seleção, lupa nem nos marcadores.
    */}
    <span
      className={cn(
        "pointer-events-none absolute right-0 top-0 z-[25] hidden peer-aria-pressed/fav:block",
        !inert && "group-hover/slot:!hidden group-focus-within/slot:!hidden",
      )}
      style={{ width: corner, height: corner, background: "hsl(var(--favorite))", clipPath: "polygon(0 0, 100% 0, 100% 100%)" }}
      aria-hidden
    >
      <span className="absolute block" style={{ width: corner * 0.46, height: corner * 0.46, top: corner * 0.08, right: corner * 0.08 }}>
        <FavoriteHeartIcon className="block h-full w-full fill-transparent stroke-white" />
      </span>
    </span>
    </>
  );
}

/**
 * Seleção individual: círculo no canto superior esquerdo. Um clique marca ou
 * desmarca. Fica visível em hover/foco, quando marcada ou com seleção ativa.
 * `pointerdown` não chega ao arrasto (o botão é irmão da área arrastável).
 */
function SelectButton({ selected, visible, size, name, onToggle }: { selected: boolean; visible: boolean; size: number; name: string; onToggle: () => void }) {
  return (
    <TooltipPrimitive.Provider delayDuration={300}>
      <Tip label={selected ? "Desmarcar" : "Selecionar"}>
        <button
          type="button"
          aria-pressed={selected}
          aria-label={selected ? `Desmarcar ${name}` : `Selecionar ${name}`}
          onPointerDown={(event) => event.stopPropagation()}
          onClick={(event) => {
            event.stopPropagation();
            onToggle();
          }}
          className={cn(
            "absolute left-[4%] top-[4%] z-30 flex items-center justify-center rounded-full transition-opacity duration-150 motion-reduce:transition-none",
            visible ? "opacity-100" : "opacity-0 group-hover/slot:opacity-100 group-focus-within/slot:opacity-100 focus-visible:opacity-100",
            RING,
          )}
          // Área de toque maior que o círculo visível.
          style={{ width: size + 8, height: size + 8, margin: -4 }}
        >
          <span
            className="flex items-center justify-center rounded-full"
            style={{
              width: size,
              height: size,
              background: selected ? "hsl(40 70% 55%)" : "hsl(0 0% 0% / 0.55)",
              boxShadow: selected ? "0 1px 3px rgba(0,0,0,0.5)" : "inset 0 0 0 1.5px hsl(0 0% 100% / 0.75), 0 1px 3px rgba(0,0,0,0.45)",
            }}
          >
            {selected ? <Check className="text-black" style={{ width: size * 0.6, height: size * 0.6 }} strokeWidth={3} aria-hidden /> : null}
          </span>
        </button>
      </Tip>
    </TooltipPrimitive.Provider>
  );
}

function QuickButton({
  icon: Icon,
  label,
  onClick,
  size,
  active,
  tone = "neutral",
  disabled = false,
}: {
  icon: LucideIcon;
  label: string;
  onClick: () => void;
  size: number;
  active?: boolean;
  tone?: "neutral" | "tray" | "reserve" | "lock" | "danger";
  disabled?: boolean;
}) {
  const activeClass =
    tone === "lock"
      ? "bg-[hsl(205_70%_58%_/_0.22)] text-[hsl(205_80%_75%)] hover:bg-[hsl(205_70%_58%_/_0.32)]"
      : "bg-[hsl(40_70%_62%_/_0.22)] text-[hsl(40_80%_78%)] hover:bg-[hsl(40_70%_62%_/_0.32)]";
  return (
    <Tip label={label}>
      <button
        type="button"
        onPointerDown={(event) => event.stopPropagation()}
        onClick={(event) => {
          event.stopPropagation();
          if (!disabled) onClick();
        }}
        aria-label={label}
        aria-pressed={active}
        aria-disabled={disabled || undefined}
        className={cn(
          "flex flex-shrink-0 items-center justify-center rounded-full transition-colors",
          disabled
            ? "cursor-not-allowed text-white/25"
            : active
              ? activeClass
              : tone === "danger"
                ? "text-white/60 hover:bg-red-500/15 hover:text-red-400"
                : "text-white/75 hover:bg-white/15 hover:text-white",
          !disabled && "active:scale-90",
          RING,
        )}
        style={{ width: size, height: size }}
      >
        <Icon style={{ width: size * 0.52, height: size * 0.52 }} aria-hidden />
      </button>
    </Tip>
  );
}

/** Cápsula do bolso com imagem: Ver · Ajustar · Substituir · Remover. */
function ImageQuickActions({ slot, size, handlers, canInsertGap }: { slot: BinderSlot; size: number; handlers: SlotHandlers; canInsertGap: boolean }) {
  return (
    <TooltipPrimitive.Provider delayDuration={250} skipDelayDuration={100}>
      <div className="absolute inset-x-0 bottom-[6%] flex items-center justify-center">
        <div
          role="toolbar"
          aria-label="Ações da imagem do bolso"
          className="flex items-center gap-px rounded-full px-0.5 py-0.5"
          style={{ background: "hsl(0 0% 0% / 0.62)", boxShadow: "0 2px 8px rgba(0,0,0,0.5), inset 0 1px 0 hsl(0 0% 100% / 0.06)" }}
        >
          {canInsertGap ? <QuickButton icon={BetweenVerticalStart} label="Abrir espaço antes deste bolso" onClick={() => handlers.onInsertGap(slot)} size={size} /> : null}
          <QuickButton icon={Maximize2} label="Ver imagem" onClick={() => handlers.onOpenImage(slot, "view")} size={size} />
          <QuickButton icon={Crop} label="Ajustar enquadramento" onClick={() => handlers.onOpenImage(slot, "frame")} size={size} />
          <QuickButton icon={RefreshCw} label="Substituir imagem" onClick={() => handlers.onOpenImage(slot, "replace")} size={size} />
          <QuickButton icon={Trash2} label="Remover imagem" onClick={() => handlers.onOpenImage(slot, "remove")} size={size} tone="danger" />
        </div>
      </div>
    </TooltipPrimitive.Provider>
  );
}

/**
 * Cápsula de ações diretas na base da carta (spike `FilledSlotQuickActions`):
 * Bandeja · Reserva · Fixação · Retirada. Só entra o que vale para o bolso.
 */
function QuickActions({
  slot,
  occupied,
  reserved,
  inTray,
  size,
  handlers,
  canInsertGap,
}: {
  slot: BinderSlot;
  occupied: boolean;
  reserved: boolean;
  inTray: boolean;
  size: number;
  handlers: SlotHandlers;
  canInsertGap: boolean;
}) {
  const reservation = hasReservation(slot);
  const canReserve = canReserveCurrent(slot);
  // V1-07: reservar bolso vazio para uma carta escolhida / trocar a reservada (só o fichário do dono fornece).
  const reserveFor = !occupied && !inTray ? (handlers.reserveForMode?.(slot) ?? null) : null;
  return (
    <TooltipPrimitive.Provider delayDuration={250} skipDelayDuration={100}>
      <div className="absolute inset-x-0 bottom-[6%] flex items-center justify-center">
        <div
          role="toolbar"
          aria-label="Ações do bolso"
          className="flex items-center gap-px rounded-full px-0.5 py-0.5"
          style={{ background: "hsl(0 0% 0% / 0.62)", boxShadow: "0 2px 8px rgba(0,0,0,0.5), inset 0 1px 0 hsl(0 0% 100% / 0.06)" }}
        >
          {canInsertGap ? <QuickButton icon={BetweenVerticalStart} label="Abrir espaço antes deste bolso" onClick={() => handlers.onInsertGap(slot)} size={size} /> : null}
          {/* UX-03A: a carta presente amplia ao clicar/tocar nela; a lupa fica só no bolso reservado, cujo clique é "Adicionar carta". */}
          {handlers.onViewCard && !occupied && canViewCard(slot) ? <QuickButton icon={ZoomIn} label="Ver carta" onClick={() => handlers.onViewCard?.(slot)} size={size} /> : null}
          {occupied ? (
            inTray ? (
              <QuickButton icon={Undo2} label="Devolver da Bandeja a este bolso" onClick={() => handlers.onReturnFromTray(slot)} size={size} active tone="tray" />
            ) : (
              <QuickButton
                icon={Inbox}
                label={slot.locked ? "Levar para a Bandeja — solte o bolso primeiro" : "Levar para a Bandeja"}
                onClick={() => handlers.onToTray(slot)}
                size={size}
                tone="tray"
                disabled={slot.locked}
              />
            )
          ) : null}
          {!occupied && !slot.locked && !inTray ? (
            <QuickButton icon={Plus} label="Adicionar carta" onClick={() => handlers.onAddCard(slot)} size={size} />
          ) : null}
          {reserveFor === "reserve" && handlers.onReserveFor ? (
            <QuickButton icon={BookmarkPlus} label="Reservar este bolso para uma carta…" onClick={() => handlers.onReserveFor?.(slot)} size={size} tone="reserve" />
          ) : null}
          {occupied || reserved || reservation ? (
            reservation ? (
              <>
                {reserveFor === "change" && handlers.onReserveFor ? (
                  <QuickButton icon={Replace} label="Trocar carta reservada…" onClick={() => handlers.onReserveFor?.(slot)} size={size} tone="reserve" />
                ) : null}
                <QuickButton icon={BookmarkX} label="Liberar reserva deste bolso" onClick={() => handlers.onClearReserve(slot)} size={size} active tone="reserve" />
              </>
            ) : (
              <QuickButton
                icon={Bookmark}
                label={canReserve ? "Reservar este bolso para a carta" : "Reservar — sem carta para reservar"}
                onClick={() => handlers.onReserve(slot)}
                size={size}
                tone="reserve"
                disabled={!canReserve}
              />
            )
          ) : null}
          <QuickButton
            icon={slot.locked ? Lock : LockOpen}
            label={inTray ? "Fixar — devolva a carta da Bandeja primeiro" : slot.locked ? "Soltar bolso" : "Fixar bolso"}
            onClick={() => handlers.onToggleLock(slot)}
            size={size}
            active={slot.locked}
            tone="lock"
            disabled={inTray && !slot.locked}
          />
          {occupied ? (
            <QuickButton
              icon={Trash2}
              label={slot.locked ? "Tirar do fichário — solte o bolso primeiro" : inTray ? "Tirar do fichário — devolva da Bandeja primeiro" : "Tirar do fichário"}
              onClick={() => handlers.onRemove(slot)}
              size={size}
              tone="danger"
              disabled={slot.locked || inTray}
            />
          ) : null}
        </div>
      </div>
    </TooltipPrimitive.Provider>
  );
}

/**
 * V1-13 · E2-1/E2-2 — cápsula do bolso para o EDITOR no fichário
 * compartilhado. Só as ações do incremento, e só sobre conteúdo desta coleção
 * visível (`editorPocketActions`, C-237): Ver carta · Bandeja · Adicionar carta
 * · Reservar/Trocar/Liberar reserva · Fixar/Soltar · Tirar do fichário.
 * `slot.locked` aqui é o que a sessão APRENDEU (P1/P2); falso pode ser
 * desconhecido — oferecer não é autorizar: o servidor decide cada chamada.
 */
function EditorQuickActions({
  slot,
  occupied,
  reserved,
  inTray,
  size,
  handlers,
  canInsertGap = false,
}: {
  slot: BinderSlot;
  occupied: boolean;
  reserved: boolean;
  inTray: boolean;
  size: number;
  handlers: SlotHandlers;
  /** E2-3B: abrir espaço antes deste bolso (a fenda do ponteiro tem o mesmo comando; aqui, teclado e toque). */
  canInsertGap?: boolean;
}) {
  const can = editorPocketActions(slot, slot.locked ? "LOCKED" : "UNKNOWN", inTray);
  return (
    <TooltipPrimitive.Provider delayDuration={250} skipDelayDuration={100}>
      {/* E4 (D-E4-8): em bolso estreito (celular) a cápsula do EDITOR quebra linha em vez de cortar "Ver carta" e "Retirar". */}
      <div className="absolute inset-x-[4%] bottom-[6%] flex items-end justify-center">
        <div
          role="toolbar"
          aria-label="Ações do bolso"
          className="flex max-w-full flex-wrap items-center justify-center gap-px rounded-[10px] px-0.5 py-0.5"
          style={{ background: "hsl(0 0% 0% / 0.62)", boxShadow: "0 2px 8px rgba(0,0,0,0.5), inset 0 1px 0 hsl(0 0% 100% / 0.06)" }}
        >
          {/* UX-03A: a carta presente amplia ao clicar/tocar nela; a lupa fica só no bolso reservado, cujo clique é "Adicionar carta". */}
          {handlers.onViewCard && !occupied && canViewCard(slot) ? <QuickButton icon={ZoomIn} label="Ver carta" onClick={() => handlers.onViewCard?.(slot)} size={size} /> : null}
          {occupied ? (
            inTray ? (
              <QuickButton icon={Undo2} label="Devolver da Bandeja a este bolso" onClick={() => handlers.onReturnFromTray(slot)} size={size} active tone="tray" />
            ) : (
              <QuickButton
                icon={Inbox}
                label={slot.locked ? "Levar para a Bandeja — solte o bolso primeiro" : "Levar para a Bandeja"}
                onClick={() => handlers.onToTray(slot)}
                size={size}
                tone="tray"
                disabled={slot.locked}
              />
            )
          ) : null}
          {!occupied && !slot.locked && !inTray ? <QuickButton icon={Plus} label="Adicionar carta" onClick={() => handlers.onAddCard(slot)} size={size} /> : null}
          {can.reserve && handlers.onReserveFor ? (
            <QuickButton icon={BookmarkPlus} label="Reservar este bolso para uma carta…" onClick={() => handlers.onReserveFor?.(slot)} size={size} tone="reserve" />
          ) : null}
          {reserved && can.changeReserve && handlers.onReserveFor ? (
            <QuickButton icon={Replace} label="Trocar carta reservada…" onClick={() => handlers.onReserveFor?.(slot)} size={size} tone="reserve" />
          ) : null}
          {can.release ? <QuickButton icon={BookmarkX} label="Liberar reserva deste bolso" onClick={() => handlers.onClearReserve(slot)} size={size} active tone="reserve" /> : null}
          {can.lock || can.unlock ? (
            <QuickButton
              icon={slot.locked ? Lock : LockOpen}
              label={slot.locked ? "Soltar bolso" : "Fixar bolso"}
              onClick={() => handlers.onToggleLock(slot)}
              size={size}
              active={slot.locked}
              tone="lock"
            />
          ) : null}
          {canInsertGap ? <QuickButton icon={BetweenVerticalStart} label="Abrir espaço antes deste bolso" onClick={() => handlers.onInsertGap(slot)} size={size} /> : null}
          {occupied ? (
            <QuickButton
              icon={Trash2}
              label={slot.locked ? "Tirar do fichário — solte o bolso primeiro" : inTray ? "Tirar do fichário — devolva da Bandeja primeiro" : "Tirar do fichário"}
              onClick={() => handlers.onRemove(slot)}
              size={size}
              tone="danger"
              disabled={slot.locked || inTray}
            />
          ) : null}
        </div>
      </div>
    </TooltipPrimitive.Provider>
  );
}

/**
 * Fenda entre dois bolsos (referência aprovada "Insert slot"): no hover,
 * um fio dourado e um "+" marcam onde o espaço abre. Só ponteiro — teclado
 * e toque usam o mesmo comando na cápsula do bolso ("Abrir espaço antes
 * deste bolso"), por isso fica fora da ordem de Tab.
 */
export function GapGutter({ gap, height, size, label, onInsert }: { gap: number; height: number; size: number; label: string; onInsert: () => void }) {
  const zone = Math.max(14, gap + 8);
  return (
    <button
      type="button"
      tabIndex={-1}
      aria-label={label}
      title={label}
      onPointerDown={(event) => event.stopPropagation()}
      onClick={(event) => {
        event.stopPropagation();
        onInsert();
      }}
      className="group/gutter absolute top-0 z-40 flex cursor-pointer items-center justify-center outline-none"
      style={{ left: -(gap / 2) - zone / 2, width: zone, height }}
    >
      <span
        aria-hidden
        className="pointer-events-none absolute inset-y-[8%] left-1/2 w-[2px] -translate-x-1/2 rounded-full opacity-0 transition-opacity duration-150 group-hover/gutter:opacity-100 motion-reduce:transition-none"
        style={{ background: "linear-gradient(180deg, transparent, hsl(40 70% 62% / 0.9) 18%, hsl(40 70% 62% / 0.9) 82%, transparent)", boxShadow: "0 0 10px hsl(40 70% 62% / 0.45)" }}
      />
      <span
        aria-hidden
        className="pointer-events-none relative flex scale-90 items-center justify-center rounded-full opacity-0 transition-[opacity,transform] duration-150 group-hover/gutter:scale-100 group-hover/gutter:opacity-100 motion-reduce:transition-none"
        style={{ width: size, height: size, background: "hsl(40 70% 55%)", color: "hsl(0 0% 6%)", boxShadow: "0 2px 8px rgba(0,0,0,0.55)" }}
      >
        <Plus style={{ width: size * 0.6, height: size * 0.6 }} strokeWidth={2.6} />
      </span>
    </button>
  );
}

/**
 * Imagem em 2 bolsos (5239–5241): uma única peça cobrindo os bolsos lado a
 * lado, com o vão entre eles — mesmo plástico, reflexo e abertura do bolso.
 * Barreira para cartas e para "Abrir espaço". Cápsula: Ver · Ajustar ·
 * Substituir · Separar. Sem imagem lida (assinatura falhou, leitura
 * atrasada), a área continua visível e protegida.
 */
export function RegionPocketView({
  regionId,
  region,
  anchor,
  width,
  pocket,
  gap,
  pageNumber,
  priority,
  editable,
  showActions,
  placing,
  dimmed = false,
  handlers,
}: {
  regionId: string;
  region: RegionImage | null;
  anchor: BinderSlot;
  width: number;
  pocket: number;
  gap: number;
  pageNumber: number;
  priority: boolean;
  editable: boolean;
  showActions: boolean;
  placing: boolean;
  dimmed?: boolean;
  handlers: SlotHandlers;
}) {
  const [failed, setFailed] = useState(false);
  useEffect(() => setFailed(false), [region?.url]);
  const control = Math.round(Math.min(26, Math.max(18, pocket * 0.2)));
  const label = `Imagem em ${width} bolsos, página ${pageNumber}, linha ${anchor.row}, colunas ${anchor.column} a ${anchor.column + width - 1}`;
  return (
    <div
      role="group"
      aria-label={label}
      className="group/slot relative h-full overflow-hidden rounded-[4px] transition-[opacity,filter] duration-200 ease-out motion-reduce:transition-none"
      style={{
        width: pocket * width + gap * (width - 1),
        background: "hsl(0 0% 3% / 0.4)",
        boxShadow: ["inset 1px 1px 0 hsl(0 0% 100% / 0.14)", "inset -1px -1px 0 hsl(0 0% 0% / 0.4)", "inset 0 3px 7px rgba(0,0,0,0.55)"].join(", "),
        opacity: dimmed ? 0.3 : 1,
        filter: dimmed ? "saturate(0.35)" : undefined,
      }}
    >
      <div
        role="button"
        tabIndex={0}
        aria-label={`${label}. Enter para ver`}
        aria-haspopup="dialog"
        onClick={() => handlers.onOpenRegion(regionId, "view")}
        onKeyDown={(event) => {
          if (event.key === "Enter" || event.key === " ") {
            event.preventDefault();
            handlers.onOpenRegion(regionId, "view");
          }
        }}
        className={cn(
          "absolute inset-0 overflow-hidden outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-[hsl(40_70%_62%)]",
          placing ? "cursor-not-allowed" : "cursor-pointer",
        )}
      >
        {region?.url && !failed ? (
          // eslint-disable-next-line @next/next/no-img-element -- URL assinada do bucket privado (1 h) ou prévia local blob:
          <img
            src={region.url}
            alt=""
            draggable={false}
            decoding="async"
            loading={priority ? "eager" : "lazy"}
            className="absolute inset-0 h-full w-full object-cover"
            style={{ objectPosition: regionObjectPosition(region.focalX, region.focalY) }}
            onError={() => setFailed(true)}
          />
        ) : (
          <span
            className="absolute inset-0 flex flex-col items-center justify-center gap-1 px-1 text-center text-[9px] font-semibold leading-tight text-white/55 sm:text-[10px]"
            style={{ background: "linear-gradient(160deg, hsl(0 0% 14%), hsl(0 0% 7%))" }}
            aria-hidden
          >
            <ImageOff className="h-3.5 w-3.5 opacity-70" />
            {region ? "Imagem indisponível" : "Imagem em 2 bolsos"}
          </span>
        )}
      </div>

      {/* Costura discreta entre os bolsos: a peça é uma só, mas o fichário continua tendo bolsos. */}
      {Array.from({ length: width - 1 }).map((_, index) => (
        <div
          key={index}
          className="pointer-events-none absolute inset-y-[3%]"
          style={{ left: pocket * (index + 1) + gap * index + gap / 2 - 0.5, width: 1, background: "hsl(0 0% 100% / 0.07)" }}
          aria-hidden
        />
      ))}
      <div className="pointer-events-none absolute inset-x-0 top-[7%] h-[2px]" style={{ background: "hsl(0 0% 100% / 0.16)" }} aria-hidden />
      <div className="pointer-events-none absolute inset-0" style={{ backgroundImage: SHEEN, opacity: 0.35 }} aria-hidden />
      <div className="pointer-events-none absolute inset-0 rounded-[4px]" style={{ boxShadow: "inset 0 0 0 1px hsl(0 0% 100% / 0.1)" }} aria-hidden />
      <div
        className="pointer-events-none absolute inset-0 rounded-[4px] opacity-0 transition-opacity duration-150 group-hover/slot:opacity-100 group-focus-within/slot:opacity-100"
        style={{ boxShadow: "0 0 0 1px hsl(0 0% 100% / 0.35)" }}
        aria-hidden
      />

      {showActions && !placing ? (
        <>
          <div
            className="pointer-events-none absolute inset-x-0 bottom-0 h-[30%] opacity-0 transition-opacity duration-150 group-hover/slot:opacity-100 group-focus-within/slot:opacity-100"
            style={{ background: "linear-gradient(0deg, hsl(0 0% 0% / 0.42) 0%, transparent 100%)" }}
            aria-hidden
          />
          <div
            className={cn(
              "pointer-events-none absolute inset-x-0 bottom-0 z-30 h-[30%] opacity-0 transition-opacity duration-150 motion-reduce:transition-none",
              "group-hover/slot:pointer-events-auto group-hover/slot:opacity-100",
              "group-focus-within/slot:pointer-events-auto group-focus-within/slot:opacity-100",
            )}
          >
            <TooltipPrimitive.Provider delayDuration={250} skipDelayDuration={100}>
              <div className="absolute inset-x-0 bottom-[6%] flex items-center justify-center">
                <div
                  role="toolbar"
                  aria-label="Ações da imagem em 2 bolsos"
                  className="flex items-center gap-px rounded-full px-0.5 py-0.5"
                  style={{ background: "hsl(0 0% 0% / 0.62)", boxShadow: "0 2px 8px rgba(0,0,0,0.5), inset 0 1px 0 hsl(0 0% 100% / 0.06)" }}
                >
                  <QuickButton icon={Maximize2} label="Ver imagem" onClick={() => handlers.onOpenRegion(regionId, "view")} size={control} />
                  {editable ? (
                    <>
                      <QuickButton icon={Crop} label="Ajustar enquadramento" onClick={() => handlers.onOpenRegion(regionId, "frame")} size={control} disabled={!region} />
                      <QuickButton icon={RefreshCw} label="Substituir imagem" onClick={() => handlers.onOpenRegion(regionId, "replace")} size={control} disabled={!region} />
                      <QuickButton icon={Ungroup} label="Separar os bolsos" onClick={() => handlers.onOpenRegion(regionId, "separate")} size={control} tone="danger" />
                    </>
                  ) : null}
                </div>
              </div>
            </TooltipPrimitive.Provider>
          </div>
        </>
      ) : null}
    </div>
  );
}
