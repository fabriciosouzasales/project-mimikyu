"use client";

import { useRef, useState } from "react";
import { useRouter } from "next/navigation";
import { BarChart3 } from "lucide-react";
import { CardBookletOverlay } from "./card-booklet-overlay";
import { PokedexSpeciesOverlay } from "./pokedex-species-overlay";
import { PokedexPlaceholdersOverlay } from "./pokedex-placeholders-overlay";
import { POKEDEX_EVOLUTION_REPORT_ID, type ReportMenuItem } from "@/lib/reports/collection-checklist";
import { CollectionReportOverlay } from "./collection-report-overlay";
import { CollectionValueOverlay } from "./collection-value-overlay";
import { CollectionCompositionOverlay } from "./collection-composition-overlay";
import { CompletionHistoryOverlay } from "./completion-history-overlay";
import { RarityDistributionOverlay } from "./rarity-distribution-overlay";
import { MissingCardsOverlay } from "./missing-cards-overlay";
import { SetFavoritesOverlay } from "./set-favorites-overlay";
import { SetWishlistOverlay } from "./set-wishlist-overlay";
import { ReportMenu } from "./report-menu";

/**
 * Ação "Relatórios" da cápsula do cabeçalho da coleção (V1-14 R1-A UX REDIRECTION-02).
 *
 * Gatilho → menu compacto (`ReportMenu`) → o relatório escolhido abre em SOBREPOSIÇÃO sobre a
 * coleção (`CollectionReportOverlay`, casca do Fichário digital): a página de origem fica
 * montada atrás, com rolagem e estado intactos, e volta exatamente como estava ao fechar.
 * A rota `/relatorios/checklist` continua existindo só como acesso direto. R2-B: "Cartas faltantes"
 * (`MissingCardsOverlay`) abre na casca única dos relatórios contextuais.
 */
export function CollectionReportsAction({
  collectionId,
  items,
  className,
  labelClassName,
}: {
  collectionId: string;
  items: ReportMenuItem[];
  className?: string;
  labelClassName?: string;
}) {
  const triggerRef = useRef<HTMLButtonElement>(null);
  const [menuOpen, setMenuOpen] = useState(false);
  const [report, setReport] = useState<string | null>(null);
  const router = useRouter();
  // P8-H: a "Evolução da completude" da Pokédex é uma página própria (Minha evolução), não sobreposição.
  const select = (id: string) => {
    const target = id === POKEDEX_EVOLUTION_REPORT_ID ? items.find((item) => item.id === id)?.href : null;
    if (target) router.push(target);
    else setReport(id);
  };

  return (
    <>
      <button
        ref={triggerRef}
        type="button"
        className={className}
        aria-haspopup="menu"
        aria-expanded={menuOpen}
        onClick={() => setMenuOpen((value) => !value)}
        onKeyDown={(event) => {
          if (event.key === "ArrowDown" && !menuOpen) {
            event.preventDefault();
            setMenuOpen(true);
          }
        }}
      >
        <BarChart3 aria-hidden="true" />
        <span className={labelClassName}>Relatórios</span>
      </button>
      <ReportMenu
        contextLabel="Desta coleção"
        items={items}
        triggerRef={triggerRef}
        open={menuOpen}
        onOpenChange={setMenuOpen}
        onSelect={select}
      />
      {report === "checklist" ? <CollectionReportOverlay collectionId={collectionId} onClose={() => setReport(null)} /> : null}
      {report === "missing" ? <MissingCardsOverlay collectionId={collectionId} onClose={() => setReport(null)} /> : null}
      {report === "set-wishlist" ? <SetWishlistOverlay collectionId={collectionId} onClose={() => setReport(null)} /> : null}
      {report === "set-favorites" ? <SetFavoritesOverlay collectionId={collectionId} onClose={() => setReport(null)} /> : null}
      {report === "collection-value" ? <CollectionValueOverlay collectionId={collectionId} onClose={() => setReport(null)} /> : null}
      {report === "completion-history" ? <CompletionHistoryOverlay collectionId={collectionId} onClose={() => setReport(null)} /> : null}
      {report === "rarity-distribution" ? <RarityDistributionOverlay collectionId={collectionId} onClose={() => setReport(null)} /> : null}
      {report === "card-booklet" ? <CardBookletOverlay collectionId={collectionId} onClose={() => setReport(null)} /> : null}
      {report === "pokedex-checklist" ? <PokedexSpeciesOverlay collectionId={collectionId} mode="checklist" onClose={() => setReport(null)} /> : null}
      {report === "pokedex-missing" ? <PokedexSpeciesOverlay collectionId={collectionId} mode="missing" onClose={() => setReport(null)} /> : null}
      {report === "collection-composition" ? <CollectionCompositionOverlay collectionId={collectionId} onClose={() => setReport(null)} /> : null}
      {report === "pokedex-placeholders" ? <PokedexPlaceholdersOverlay collectionId={collectionId} onClose={() => setReport(null)} /> : null}
    </>
  );
}
