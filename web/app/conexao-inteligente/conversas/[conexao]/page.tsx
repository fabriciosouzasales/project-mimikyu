import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { MessagesSquare } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { RestrictionBanner } from "@/components/conexao/restriction-banner";
import { OpportunitiesGate } from "@/components/conexao/opportunities-view";
import { ConversationThread } from "@/components/conexao/conversation-thread";
import { cardViewFromRequestCard } from "@/lib/conexao/card-view";
import { isUuid } from "@/lib/conexao/opportunities-core";
import { getCachedNetworkStatus } from "@/lib/conexao/opportunities-access";
import { getMyMessages } from "@/lib/conexao/conversations-queries";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";

export const metadata: Metadata = { title: "Conversa · Conexão Inteligente" };

/**
 * Uma conversa (CI-03b), endereçada pela conexão aceita (5424). O banco decide quem lê e quem envia: estranho à conexão
 * recebe "não encontrada"; bloqueado ou fora da janela de 30 dias, "encerrada" sem conteúdo.
 */
export default async function ConversationPage({ params }: { params: Promise<{ conexao: string }> }) {
  const {
    data: { user },
  } = await getCachedUser();
  if (!user) redirect("/login");
  const network = await getCachedNetworkStatus();
  if (!network || network.status === "NOT_PARTICIPANT" || network.status === "LEFT") {
    return (
      <AppShell title="Conversa" icon={MessagesSquare}>
        <OpportunitiesGate />
      </AppShell>
    );
  }
  const { conexao } = await params;
  const supabase = await createClient();
  const result = isUuid(conexao) ? await getMyMessages(supabase, conexao) : ({ kind: "not-found" } as const);
  const view =
    result.kind === "page"
      ? { ...result, conversation: { ...result.conversation, card: cardViewFromRequestCard(supabase, result.conversation.card) } }
      : result;
  return (
    <AppShell title="Conversa" icon={MessagesSquare}>
      {/* CI-03c-2b: restrição individual — lê, não envia (DR1). */}
      <RestrictionBanner restriction={network.restriction} />
      <ConversationThread key={conexao} view={view} />
    </AppShell>
  );
}
