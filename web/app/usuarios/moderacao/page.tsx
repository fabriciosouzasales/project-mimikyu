import { redirect } from "next/navigation";
import { ShieldAlert } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { ModerationQueue } from "@/components/usuarios/moderation-queue";
import { ModerationReviews } from "@/components/usuarios/moderation-reviews";
import { Alert } from "@/components/ui/alert";
import { createClient } from "@/lib/supabase/server";
import { listCases, whoAmI } from "./actions";

/**
 * CI-03c-2a — Moderação da Rede (área administrativa). Acesso só com o papel network_moderator, conferido no banco;
 * ser administrador não basta. Sem moderador designado, a página só informa — nada é concedido automaticamente.
 */
export default async function ModeracaoPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect("/login");

  const me = await whoAmI();
  const listing = me.isModerator ? await listCases("ACTIVE") : null;

  return (
    <AppShell title="Moderação da Rede" icon={ShieldAlert}>
      <div className="mx-auto max-w-4xl space-y-4">
        <div>
          <h1 className="font-heading text-xl font-semibold">Moderação da Rede</h1>
          <p className="text-sm text-muted-foreground">
            Denúncias de colecionadores e mensagens. A fila mostra só metadados; cada consulta de conteúdo exige justificativa e fica
            registrada. Decisões são sempre fundamentadas por uma pessoa, afetam só a Rede e podem ser revistas por outra pessoa;
            nada é aplicado automaticamente.
          </p>
        </div>
        {!me.isModerator ? (
          <Alert>Seu usuário não tem o papel de moderação da Rede. O papel é concedido por um administrador, nunca a si mesmo.</Alert>
        ) : listing?.kind === "list" ? (
          <>
            {/* CI-03c-2b: fila de revisão só para quem tem a autorização de revisão (conferida no banco). */}
            {me.canReview ? <ModerationReviews /> : null}
            <ModerationQueue initial={listing.cases} canIdentify={me.canIdentify} />
          </>
        ) : (
          <Alert>Não foi possível carregar a fila agora.</Alert>
        )}
      </div>
    </AppShell>
  );
}
