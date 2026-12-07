"use client";

// CI-01B-3b — Documentos da Rede: três registros distintos (aceite dos Termos, ciência da Política,
// declaração de maioridade), cada um com a sua versão visível e o seu próprio botão. Enquanto os textos
// estiverem em revisão (APPROVED_DOCUMENT_VERSIONS vazio) ou não publicados no banco, nenhum botão fica
// disponível e nada é registrado. A regra está em lib/network/network-documents.ts; o servidor repete a
// checagem antes de chamar grant_my_network_consent (5409).

import { useId, useState, useTransition } from "react";
import type { LucideIcon } from "lucide-react";
import { Check, Clock, FileText, Lock, ShieldCheck, UserCheck } from "lucide-react";
import { SettingsCard } from "@/components/configuracoes/settings-card";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { InlineFeedback } from "@/components/ui/feedback";
import type { NetworkStatus } from "@/lib/network/network-core";
import { type DocumentAct, type DocumentRow, actionErrorMessage, documentRows } from "@/lib/network/network-documents";
import { grantNetworkDocumentAction } from "@/app/configuracoes/network-actions";

const ACT_ICONS: Record<DocumentAct, LucideIcon> = { ACCEPT: FileText, ACKNOWLEDGE: ShieldCheck, DECLARE: UserCheck };

const DATE = new Intl.DateTimeFormat("pt-BR", { day: "2-digit", month: "2-digit", year: "numeric" });

export function NetworkDocumentsCard({
  status,
  onStatus,
}: {
  status: NetworkStatus;
  onStatus: (next: NetworkStatus) => void;
}) {
  const rows = documentRows(status);
  const inReview = rows.some((r) => r.state === "in_review");
  const doneCount = rows.filter((r) => r.state === "done").length;
  const badge = inReview ? (
    <Badge variant="outline">Em revisão</Badge>
  ) : doneCount === rows.length ? (
    <Badge variant="success">Concluído</Badge>
  ) : (
    <Badge variant="primary">{`${doneCount} de ${rows.length}`}</Badge>
  );

  return (
    <SettingsCard
      id="documentos-da-rede"
      title="Documentos da Rede"
      description="Para participar, você aceita os Termos, confirma que leu a Política de privacidade e declara ter 18 anos ou mais. São três registros separados, cada um com a versão do texto."
      badge={badge}
      footer={
        <span className="flex items-center gap-1.5">
          <Lock className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
          {inReview
            ? "Os textos estão em revisão. Nada é registrado até a publicação."
            : "Cada registro guarda a versão do texto e a data."}
        </span>
      }
    >
      <ul className="divide-y divide-border/60">
        {rows.map((row) => (
          <DocumentItem key={row.purpose} row={row} onStatus={onStatus} />
        ))}
      </ul>
    </SettingsCard>
  );
}

function DocumentItem({ row, onStatus }: { row: DocumentRow; onStatus: (next: NetworkStatus) => void }) {
  const ids = useId();
  const [pending, startTransition] = useTransition();
  const [error, setError] = useState<string | null>(null);
  const Icon = ACT_ICONS[row.act];
  const actionable = row.state === "ready" || row.state === "update";

  function register() {
    setError(null);
    startTransition(async () => {
      const result = await grantNetworkDocumentAction(row.purpose, row.version);
      if (result.ok) onStatus(result.status);
      else setError(actionErrorMessage(result.error));
    });
  }

  return (
    <li className="flex flex-col gap-3 py-4 first:pt-0 last:pb-0 sm:flex-row sm:items-start sm:justify-between sm:gap-6">
      <div className="flex min-w-0 gap-3">
        <span
          className="mt-0.5 flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-primary/10 text-primary"
          aria-hidden="true"
        >
          <Icon className="h-4 w-4" />
        </span>
        <div className="min-w-0">
          <p className="flex flex-wrap items-center gap-2">
            <span id={`${ids}-title`} className="text-sm font-semibold text-foreground">
              {row.title}
            </span>
            <Badge variant="outline">{row.actLabel}</Badge>
          </p>
          <p className="mt-1 text-sm text-muted-foreground">{row.about}</p>
          {row.statement && actionable && (
            <p className="mt-2 rounded-md border border-border/70 bg-surface-muted/40 px-3 py-2 text-sm font-medium text-foreground">
              “{row.statement}”
            </p>
          )}
          <p className="mt-1.5 text-xs tabular-nums text-muted-foreground">
            {row.versionLabel}
            {row.grantedAt && ` · registrado em ${DATE.format(new Date(row.grantedAt))}`}
            {row.href && (
              <>
                {" · "}
                <a
                  href={row.href}
                  target="_blank"
                  rel="noopener"
                  className="font-medium text-primary-ink underline-offset-4 hover:underline"
                >
                  Ler o texto
                </a>
              </>
            )}
          </p>
          {error && (
            <div className="mt-2" aria-live="polite">
              <InlineFeedback tone="error">{error}</InlineFeedback>
            </div>
          )}
        </div>
      </div>

      <div className="flex shrink-0 items-center gap-2 pl-11 sm:pl-0">
        {row.state === "done" ? (
          <span className="flex items-center gap-1.5 text-sm font-medium text-success">
            <Check className="h-4 w-4" strokeWidth={3} aria-hidden="true" />
            {row.doneLabel}
          </span>
        ) : actionable ? (
          <Button type="button" size="sm" disabled={pending} onClick={register} aria-describedby={`${ids}-title`}>
            {pending ? "Registrando…" : row.actionLabel}
          </Button>
        ) : (
          <span className="flex items-center gap-1.5 text-xs text-muted-foreground">
            <Clock className="h-3.5 w-3.5" aria-hidden="true" />
            Aguardando publicação
          </span>
        )}
      </div>
    </li>
  );
}
