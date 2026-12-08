import type { Metadata } from "next";
import { ArrowLeftRight } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { AvailableTradeView } from "@/components/troca/trade-groups-view";
import { loadTradeGroupsPage } from "@/lib/troca/load-groups-page";

export const metadata: Metadata = { title: "Disponíveis para troca · Coleções" };

/**
 * Disponíveis para troca — /colecoes/disponiveis-para-troca (CI-02B-4a). Leitura: 5421 (ver loadTradeGroupsPage).
 * As ações (retirar, "Não negociar") usam só a escrita canônica da 5419; a descoberta da Rede está fechada.
 */
export default async function AvailableForTradePage({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  const props = await loadTradeGroupsPage("AVAILABLE", await searchParams);
  return (
    <AppShell title="Disponíveis para troca" icon={ArrowLeftRight}>
      <AvailableTradeView {...props} />
    </AppShell>
  );
}
