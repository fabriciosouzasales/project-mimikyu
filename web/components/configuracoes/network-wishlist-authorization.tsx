"use client";

// CI-OPEN-02 — autorização opcional de uso da Lista de desejos na Rede (WISHLIST_MATCHING, contrato CI-01 §21.2).
// Texto literal aprovado, desligada por padrão, revogável sem sair da Rede. Só aparece para quem participa
// (ativa ou pausada) e quando a versão está publicada no banco E aprovada no site (trava dupla); fora disso,
// não é renderizada. Conceder e revogar passam por setWishlistAuthorizationAction (grant_/revoke_my_network_consent, 5409).

import { useId, useState, useTransition } from "react";
import { InlineFeedback } from "@/components/ui/feedback";
import { Switch } from "@/components/ui/switch";
import type { NetworkStatus } from "@/lib/network/network-core";
import { actionErrorMessage, wishlistAuthorization } from "@/lib/network/network-documents";
import { setWishlistAuthorizationAction } from "@/app/configuracoes/network-actions";
import { DOCUMENT_DATE } from "./network-documents-card";

export const WISHLIST_AUTHORIZATION_TEXT =
  "Autorizo o MMKYU Collector a utilizar as cartas da minha Lista de Desejos para identificar oportunidades de troca com outros participantes elegíveis da Rede. Minha lista completa não será exibida a outros colecionadores. Posso retirar essa autorização nas Configurações.";

export function NetworkWishlistAuthorization({
  status,
  onStatus,
}: {
  status: NetworkStatus;
  onStatus: (next: NetworkStatus) => void;
}) {
  const ids = useId();
  const [pending, startTransition] = useTransition();
  const [feedback, setFeedback] = useState<{ tone: "success" | "error"; text: string } | null>(null);
  const auth = wishlistAuthorization(status);
  if (auth.state === "unavailable") return null;
  const checked = auth.state === "on";

  function toggle(next: boolean) {
    if (auth.state === "unavailable") return;
    setFeedback(null);
    startTransition(async () => {
      const result = await setWishlistAuthorizationAction(next, auth.version);
      if (result.ok) {
        onStatus(result.status);
        setFeedback({
          tone: "success",
          text: next ? "Autorização registrada. Use Buscar troca nas cartas da sua Lista de desejos." : "Autorização retirada. Você continua na Rede.",
        });
      } else {
        setFeedback({ tone: "error", text: actionErrorMessage(result.error) });
      }
    });
  }

  return (
    <section className="mt-5 border-t border-border/60 pt-5" aria-labelledby={`${ids}-title`}>
      <h3 id={`${ids}-title`} className="text-sm font-semibold text-foreground">
        Autorização opcional
      </h3>
      <div className="mt-3 flex items-start gap-3">
        <Switch
          id={`${ids}-switch`}
          checked={checked}
          onCheckedChange={toggle}
          disabled={pending}
          aria-labelledby={`${ids}-label`}
          aria-describedby={`${ids}-help`}
          className="mt-0.5"
        />
        <div className="min-w-0">
          <p id={`${ids}-label`} className="text-sm font-medium text-foreground">
            Usar minha Lista de desejos para encontrar oportunidades de troca
          </p>
          <p className="mt-1.5 rounded-md border border-border/70 bg-surface px-3 py-2 text-sm text-foreground">“{WISHLIST_AUTHORIZATION_TEXT}”</p>
          <p id={`${ids}-help`} className="mt-1.5 text-xs tabular-nums text-muted-foreground">
            {auth.state === "update"
              ? `Há uma nova versão (${auth.version}): confirme de novo para continuar usando.`
              : `Versão ${auth.version}`}
            {auth.state === "on" && auth.grantedAt ? ` · autorizada em ${DOCUMENT_DATE.format(new Date(auth.grantedAt))}` : ""}
            {" · "}
            <a href={auth.href} target="_blank" rel="noopener" className="font-medium text-primary-ink underline-offset-4 hover:underline">
              Ler o texto
            </a>
            {" · Sem ela, você continua na Rede, mas não busca oportunidades nem envia solicitações a partir delas."}
          </p>
          {feedback ? (
            <div className="mt-2" aria-live="polite">
              <InlineFeedback tone={feedback.tone}>{feedback.text}</InlineFeedback>
            </div>
          ) : null}
        </div>
      </div>
    </section>
  );
}
