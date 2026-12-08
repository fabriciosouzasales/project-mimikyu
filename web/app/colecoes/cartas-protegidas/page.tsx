import type { Metadata } from "next";
import { ShieldCheck } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { ProtectedCardsView } from "@/components/troca/trade-groups-view";
import { loadTradeGroupsPage } from "@/lib/troca/load-groups-page";

export const metadata: Metadata = { title: "Cartas protegidas · Coleções" };

/**
 * Cartas protegidas — /colecoes/cartas-protegidas (CI-02B-4b). Exemplares que o colecionador marcou como não
 * negociáveis. Leitura: 5421 (ver loadTradeGroupsPage). Única ação: "Remover proteção", um exemplar por vez, pela
 * 5419; depois, a oferta opcional de disponibilizar (confirmada à parte, conforme a própria 5419). Sem ação em lote.
 */
export default async function ProtectedCardsPage({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  const props = await loadTradeGroupsPage("NOT_NEGOTIABLE", await searchParams);
  return (
    <AppShell title="Cartas protegidas" icon={ShieldCheck}>
      <ProtectedCardsView {...props} />
    </AppShell>
  );
}
