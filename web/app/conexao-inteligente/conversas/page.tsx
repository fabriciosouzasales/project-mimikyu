import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { MessagesSquare } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { OpportunitiesGate } from "@/components/conexao/opportunities-view";
import { ConversationsView } from "@/components/conexao/conversations-view";
import { RestrictionBanner } from "@/components/conexao/restriction-banner";
import { cardViewFromRequestCard } from "@/lib/conexao/card-view";
import { getCachedNetworkStatus } from "@/lib/conexao/opportunities-access";
import { getMyConversations } from "@/lib/conexao/conversations-queries";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";
import { parsePageParam } from "@/lib/wishlist/wishlist";

export const metadata: Metadata = { title: "Conversas · Conexão Inteligente" };

/**
 * Conversas — /conexao-inteligente/conversas (CI-03b). Só conversas reais do próprio titular (5425), sem conteúdo na
 * lista. Uma conexão aceita entra aqui depois da primeira mensagem. Com a descoberta fechada o histórico continua legível.
 */
export default async function ConversationsPage({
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
      <AppShell title="Conversas" icon={MessagesSquare}>
        <OpportunitiesGate />
      </AppShell>
    );
  }
  const page = parsePageParam((await searchParams).pagina);
  const supabase = await createClient();
  const result = await getMyConversations(supabase, page);
  const listing =
    result.kind === "issue"
      ? result
      : { ...result, page, conversations: result.conversations.map((c) => ({ ...c, card: cardViewFromRequestCard(supabase, c.card) })) };
  return (
    <AppShell title="Conversas" icon={MessagesSquare}>
      {/* CI-03c-2b: restrição individual — lê, não envia (DR1). */}
      <RestrictionBanner restriction={network.restriction} />
      <ConversationsView listing={listing} />
    </AppShell>
  );
}
