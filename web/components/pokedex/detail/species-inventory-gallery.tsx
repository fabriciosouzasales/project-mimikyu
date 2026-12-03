"use client";

import Link from "next/link";
import { AlertTriangle, Loader2, RefreshCw } from "lucide-react";
import { useEffect, useRef, useState, useTransition } from "react";
import { loadSpeciesInventoryPage } from "@/app/pokedex/[numero]/actions";
import { CardArt } from "@/components/colecoes/acervo/card-art";
import { CardFinishLayers, finishDataAttribute } from "@/components/colecoes/acervo/card-finish-layers";
import { FinishPointer } from "@/components/colecoes/acervo/finish-pointer";
import { Button } from "@/components/ui/button";
import { cardFrontUrl, formatCollectorNumber, formatCount, variantName } from "@/lib/colecoes/acervo";
import {
  SPECIES_INVENTORY_FIRST_PAGE,
  type SpeciesInventoryItem,
  type SpeciesInventoryList,
  appendSpeciesInventory,
  inventoryBalance,
  inventoryHeadline,
  itemAvailability,
  itemKey,
  nextBatchSize,
  progressText,
  speciesItemHref,
  startSpeciesInventory,
} from "@/lib/pokedex/species-inventory";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import styles from "./species-in-my-inventory.module.css";

const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL;
/** Largura real da carta nesta seção (coluna de 40rem da ficha; 2 colunas no celular). */
const TILE_SIZES = "(max-width: 559px) 46vw, 10rem";

type Status = { kind: "idle" } | { kind: "loading"; refresh: boolean } | { kind: "error"; refresh: boolean } | { kind: "empty" };

/**
 * Galeria de "No meu acervo" (P9-2B). Recebe a primeira página já renderizada no servidor e pede
 * os lotes seguintes à server action (5403, sessão do próprio usuário). Regras de mesclagem,
 * totais preservados e detecção de mudança vêm de `lib/pokedex/species-inventory.ts`.
 *
 * - "Mostrar mais": acrescenta sem perder nem duplicar o que já está na tela; o foco vai para a
 *   primeira carta nova (teclado e leitor de tela continuam de onde estavam).
 * - Falha num lote: aviso no rodapé com "Tentar novamente"; a lista e os totais continuam.
 * - Acervo mudou no meio (totais diferentes, item repetido, fim antes do total): aviso com
 *   "Atualizar" — relê a primeira página e substitui tudo por um resumo novo e consistente.
 */
export function SpeciesInventoryGallery({
  nationalNumber,
  speciesName,
  initial,
}: {
  nationalNumber: number;
  speciesName: string;
  initial: SpeciesInventoryList;
}) {
  const [list, setList] = useState(initial);
  const [status, setStatus] = useState<Status>({ kind: "idle" });
  const [announcement, setAnnouncement] = useState("");
  const [, startTransition] = useTransition();
  const focusKey = useRef<string | null>(null);
  const gridRef = useRef<HTMLUListElement>(null);

  useEffect(() => {
    if (!focusKey.current || !gridRef.current) return;
    const target = gridRef.current.querySelector<HTMLAnchorElement>(`[data-key="${focusKey.current}"]`);
    focusKey.current = null;
    target?.focus({ preventScroll: false });
  }, [list]);

  const busy = status.kind === "loading";

  function loadMore() {
    if (busy || list.done) return;
    const limit = nextBatchSize(list);
    const offset = list.nextOffset;
    setStatus({ kind: "loading", refresh: false });
    startTransition(async () => {
      const result = await loadSpeciesInventoryPage(nationalNumber, offset, limit).catch(() => ({ ok: false as const }));
      if (!result.ok) {
        setStatus({ kind: "error", refresh: false });
        setAnnouncement("Não foi possível carregar mais cartas.");
        return;
      }
      const next = appendSpeciesInventory(list, result.page, limit);
      const added = next.items.length - list.items.length;
      focusKey.current = added > 0 ? itemKey(next.items[list.items.length]!) : null;
      setList(next);
      setStatus({ kind: "idle" });
      setAnnouncement(added > 0 ? `${formatCount(added)} ${added === 1 ? "carta carregada" : "cartas carregadas"}. ${progressText(next.items.length, next.totals.items)}.` : "Não há mais cartas.");
    });
  }

  function refresh() {
    if (busy) return;
    setStatus({ kind: "loading", refresh: true });
    startTransition(async () => {
      const result = await loadSpeciesInventoryPage(nationalNumber, 0, SPECIES_INVENTORY_FIRST_PAGE).catch(() => ({ ok: false as const }));
      if (!result.ok) {
        setStatus({ kind: "error", refresh: true });
        setAnnouncement("Não foi possível atualizar a seção.");
        return;
      }
      const fresh = startSpeciesInventory(result.page);
      if (!fresh) {
        setStatus({ kind: "empty" });
        setAnnouncement("Seu acervo não tem mais cartas desta espécie.");
        return;
      }
      setList(fresh);
      setStatus({ kind: "idle" });
      setAnnouncement(`Seção atualizada. ${inventoryHeadline(fresh.totals)}.`);
    });
  }

  if (status.kind === "empty") {
    return <p className={styles.emptyAfterRefresh}>Você ainda não possui cartas de {speciesName} no seu acervo.</p>;
  }

  const { totals } = list;
  const remaining = list.done ? 0 : Math.max(totals.items - list.items.length, 0);

  return (
    <div className={styles.gallery}>
      <FinishPointer />
      <p className={styles.summary}>
        <span className={styles.headline}>{inventoryHeadline(totals)}</span>
        <span className={styles.balance}>{inventoryBalance(totals)}</span>
      </p>

      <ul ref={gridRef} className={styles.grid} aria-label={`Cartas de ${speciesName} no seu acervo`}>
        {list.items.map((item) => (
          <li key={itemKey(item)}>
            <InventoryTile item={item} />
          </li>
        ))}
      </ul>

      {list.changed ? (
        <div className={styles.notice} role="status">
          <RefreshCw className={styles.noticeIcon} aria-hidden="true" />
          <span className={styles.noticeText}>Seu acervo mudou enquanto você navegava. Atualize para ver os números de agora.</span>
          <Button type="button" variant="outline" size="sm" className="min-h-11 rounded-full md:min-h-9" onClick={refresh} disabled={busy}>
            {busy && status.refresh ? <Loader2 className="h-4 w-4 animate-spin" aria-hidden="true" /> : null}
            Atualizar
          </Button>
        </div>
      ) : null}

      {status.kind === "error" ? (
        <div className={styles.notice} role="alert">
          <AlertTriangle className={`${styles.noticeIcon} ${styles.noticeIconDanger}`} aria-hidden="true" />
          <span className={styles.noticeText}>
            {status.refresh ? "Não conseguimos atualizar a seção agora." : "Não conseguimos carregar mais cartas agora."} As que já estão aqui continuam
            valendo.
          </span>
          <Button type="button" variant="outline" size="sm" className="min-h-11 rounded-full md:min-h-9" onClick={status.refresh ? refresh : loadMore}>
            Tentar novamente
          </Button>
        </div>
      ) : null}

      {totals.items > SPECIES_INVENTORY_FIRST_PAGE || !list.done ? (
        <div className={styles.footer}>
          <span className={styles.progress}>{list.done && !list.changed ? `Todas as ${formatCount(list.items.length)} cartas exibidas` : progressText(list.items.length, totals.items)}</span>
          {!list.done && status.kind !== "error" ? (
            <Button type="button" variant="outline" className="min-h-11 gap-2 rounded-full px-5 md:min-h-10" onClick={loadMore} disabled={busy} aria-busy={busy && !status.refresh}>
              {busy && !status.refresh ? <Loader2 className="h-4 w-4 animate-spin" aria-hidden="true" /> : null}
              {busy && !status.refresh ? "Carregando…" : `Mostrar mais ${formatCount(Math.min(remaining, nextBatchSize(list)))}`}
            </Button>
          ) : null}
        </div>
      ) : null}

      <p className={styles.srOnly} aria-live="polite">
        {announcement}
      </p>
    </div>
  );
}

function InventoryTile({ item }: { item: SpeciesInventoryItem }) {
  const number = formatCollectorNumber(item.collectorNumber, item.collectorTotal);
  const caption = `${item.cardSetCode.toUpperCase()} · ${number}`;
  const variant = variantName(item.variantLabel);
  const availability = itemAvailability(item);
  const copies = item.copiesTotal;
  const accessibleName = [
    item.cardName,
    `${item.cardSetName} ${number}`,
    variant,
    item.languageName,
    copies === 1 ? "1 exemplar" : `${formatCount(copies)} exemplares`,
    availability,
  ].join(", ");

  return (
    <Link href={speciesItemHref(item)} className={`${acervoStyles.tile} ${styles.tile}`} aria-label={accessibleName} data-key={itemKey(item)} prefetch={false}>
      <div className={copies > 1 ? `${acervoStyles.artWrap} ${acervoStyles.stack}` : acervoStyles.artWrap}>
        <div className={acervoStyles.art} {...finishDataAttribute(item.variantTypeCode, item.rarityCode, item)}>
          <CardArt src={cardFrontUrl(SUPABASE_URL, item.imagePath)} alt="" name={item.cardName} caption={caption} sizes={TILE_SIZES} />
          <CardFinishLayers variantTypeCode={item.variantTypeCode} rarityCode={item.rarityCode} numbering={item} />
        </div>
      </div>
      <div className={styles.meta} aria-hidden="true">
        <div className={acervoStyles.nameRow}>
          <div className={acervoStyles.name} title={item.cardName}>
            {item.cardName}
          </div>
          {copies > 1 ? <span className={acervoStyles.qtyInline}>×{formatCount(copies)}</span> : null}
        </div>
        <div className={acervoStyles.tileSub} title={`${item.cardSetName} · ${number} · ${item.languageName}`}>
          {caption} · {item.languageCode}
        </div>
        <div className={acervoStyles.tileSub} title={variant}>
          {variant}
        </div>
        <div className={styles.availability} data-state={item.copiesAllocated === 0 ? "free" : item.copiesFree === 0 ? "allocated" : "mixed"}>
          {availability}
        </div>
      </div>
    </Link>
  );
}
