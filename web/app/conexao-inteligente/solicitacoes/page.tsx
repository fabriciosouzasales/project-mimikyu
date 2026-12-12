import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { UserPlus } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { OpportunitiesGate } from "@/components/conexao/opportunities-view";
import { type RequestCardView, RequestsView, type RequestsListing } from "@/components/conexao/requests-view";
import { RestrictionBanner } from "@/components/conexao/restriction-banner";
import { formatCollectorNumber } from "@/lib/colecoes/acervo";
import { getCachedNetworkStatus } from "@/lib/conexao/opportunities-access";
import { type RequestCard, parseRequestTab } from "@/lib/conexao/requests-core";
import { getMyConnections, getMyRequests } from "@/lib/conexao/requests-queries";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";
import { parsePageParam } from "@/lib/wishlist/wishlist";

export const metadata: Metadata = { title: "Solicitações · Conexão Inteligente" };

/**
 * Solicitações — /conexao-inteligente/solicitacoes (CI-03a).
 *
 * - Recebidas, Enviadas e Conexões do próprio titular, lidas só pelas funções da 5424 (o banco decide o que é visível).
 * - CI03A-D04: o histórico é legível também com a descoberta fechada; enviar e aceitar dependem da abertura.
 * - Acesso: quem tem participação na Rede (ativa, pausada ou em preparação). Quem nunca participou ou saiu vê só a
 *   explicação — o banco devolveria NOT_PARTICIPANT de qualquer modo.
 * - CI03A-D02: a aba Enviadas nunca distingue recusa de falta de resposta.
 */
export default async function RequestsPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const {
    data: { user },
  } = await getCachedUser();
  if (!user) redirect("/login");

  const network = await getCachedNetworkStatus();
  if (!network || network.status === "NOT_PARTICIPANT" || network.status === "LEFT") {
    return (
      <AppShell title="Solicitações" icon={UserPlus}>
        <OpportunitiesGate />
      </AppShell>
    );
  }

  const params = await searchParams;
  const tab = parseRequestTab(params.aba);
  const page = parsePageParam(params.pagina);
  const supabase = await createClient();
  const publicUrl = (path: string | null) => (path ? supabase.storage.from("card-front").getPublicUrl(path).data.publicUrl : null);
  const cardView = (c: RequestCard | null): RequestCardView | null =>
    c
      ? {
          cardName: c.cardName,
          caption: [c.cardSetCode.toUpperCase(), c.collectorNumber ? formatCollectorNumber(c.collectorNumber, c.collectorTotal) : null]
            .filter(Boolean)
            .join(" · "),
          variantLabel: c.variantLabel,
          languageCode: c.languageCode,
          conditionCode: c.conditionCode,
          imageUrl: publicUrl(c.imagePathPt) ?? publicUrl(c.imagePathEn),
        }
      : null;

  let listing: RequestsListing;
  if (tab === "conexoes") {
    const r = await getMyConnections(supabase, page);
    listing =
      r.kind === "issue"
        ? { kind: "issue", issue: r.issue }
        : { kind: "connections", page, hasMore: r.hasMore, connections: r.connections.map((c) => ({ ...c, card: cardView(c.card) })) };
  } else {
    const box = tab === "enviadas" ? "SENT" : "RECEIVED";
    const r = await getMyRequests(supabase, box, page);
    listing =
      r.kind === "issue"
        ? { kind: "issue", issue: r.issue }
        : {
            kind: "requests",
            box,
            page,
            hasMore: r.hasMore,
            discoveryOpen: r.discoveryOpen,
            requests: r.requests.map((q) => ({ ...q, card: cardView(q.card) as RequestCardView })),
          };
  }

  return (
    <AppShell title="Solicitações" icon={UserPlus}>
      {/* CI-03c-2b: restrição individual — consulta, sem enviar nem aceitar. */}
      <RestrictionBanner restriction={network.restriction} />
      <RequestsView tab={tab} listing={listing} discoveryOpen={network.discoveryOpen} />
    </AppShell>
  );
}
