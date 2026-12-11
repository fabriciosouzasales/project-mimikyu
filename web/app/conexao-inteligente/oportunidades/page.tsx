import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { Radar } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { OpportunitiesGate, OpportunitiesView, type OpportunityCardView, type TradeView } from "@/components/conexao/opportunities-view";
import { formatCollectorNumber } from "@/lib/colecoes/acervo";
import { getCachedNetworkStatus, getCachedOpportunitiesAccess } from "@/lib/conexao/opportunities-access";
import { tradeListing } from "@/lib/conexao/opportunities-core";
import { getMyTradeCards } from "@/lib/conexao/trade-cards-queries";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";
import { parsePageParam } from "@/lib/wishlist/wishlist";

export const metadata: Metadata = { title: "Troca de Cartas · Conexão Inteligente" };

/**
 * Troca de Cartas — /conexao-inteligente/oportunidades (CI-04a-UI-01; R2-D01: nome editorial; rota técnica mantida).
 *
 * - Acesso (UI-D01): sem sessão → /login; quem não é participante efetivo da Rede vê só a explicação.
 * - Grade (R2-D02 / R3): só cartas com correspondência JÁ REVELADA por uma busca explícita do colecionador nas
 *   últimas 24 h e ainda válida — lidas de list_my_trade_cards (5423), que revalida disponibilidade e elegibilidade
 *   no banco, não revela identidade nova e não consome D-27. A Lista de desejos inteira nunca é listada.
 * - Descoberta fechada: nada é chamado (o indicador vem do get_my_network_status já lido para o acesso).
 * - 5423 ainda não implantada: estado "listagem indisponível" (nunca "não há trocas"). Nada é simulado (UI-D02).
 */
export default async function TradePage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const {
    data: { user },
  } = await getCachedUser();
  if (!user) redirect("/login");

  if (!(await getCachedOpportunitiesAccess())) {
    return (
      <AppShell title="Troca de Cartas" icon={Radar}>
        <OpportunitiesGate />
      </AppShell>
    );
  }

  const gate = tradeListing(await getCachedNetworkStatus());
  let listing: TradeView;
  if (gate.kind === "CLOSED") {
    listing = gate;
  } else {
    const page = parsePageParam((await searchParams).pagina);
    const supabase = await createClient();
    const result = await getMyTradeCards(supabase, page);
    if (result.kind === "no-source") {
      listing = { kind: "NO_SOURCE" };
    } else if (result.kind === "state") {
      listing = { kind: "STATE", state: result.state };
    } else {
      const publicUrl = (path: string | null) => (path ? supabase.storage.from("card-front").getPublicUrl(path).data.publicUrl : null);
      const cards: OpportunityCardView[] = result.cards.map((c) => ({
        entryId: c.entryId,
        cardName: c.cardName,
        caption: [c.cardSetCode.toUpperCase(), c.collectorNumber ? formatCollectorNumber(c.collectorNumber, c.collectorTotal) : null]
          .filter(Boolean)
          .join(" · "),
        cardSetName: c.cardSetName,
        variantLabel: c.variantLabel,
        variantAvailable: c.variantAvailable,
        languageCode: c.languageCode,
        imageUrl: publicUrl(c.imagePathPt) ?? publicUrl(c.imagePathEn),
      }));
      listing = { kind: "CARDS", cards, page, hasMore: result.hasMore };
    }
  }

  return (
    <AppShell title="Troca de Cartas" icon={Radar}>
      <OpportunitiesView listing={listing} />
    </AppShell>
  );
}
