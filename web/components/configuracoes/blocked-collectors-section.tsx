"use client";

import { useEffect, useState } from "react";
import { readBlockedCollectors, unblockCollector } from "@/app/conexao-inteligente/bloqueios/actions";
import { SettingsCard } from "@/components/configuracoes/settings-card";
import { Button } from "@/components/ui/button";
import { type BlockedCollector, blockedNickname, unblockConfirmCopy } from "@/lib/conexao/blocking-core";
import { formatDayLabel } from "@/lib/conexao/requests-core";

type View =
  | { kind: "loading" }
  | { kind: "list"; items: BlockedCollector[] }
  | { kind: "issue"; text: string };

/**
 * CI-03c-1 — Configurações → Rede → Colecionadores bloqueados. Só os bloqueios do próprio titular (apelido atual e data;
 * "Colecionador indisponível" se ele saiu da Rede). Desbloquear pede confirmação e não restaura nada (D3).
 */
export function BlockedCollectorsSection() {
  const [view, setView] = useState<View>({ kind: "loading" });
  const [confirming, setConfirming] = useState<string | null>(null);
  const [busy, setBusy] = useState<string | null>(null);
  const [announcement, setAnnouncement] = useState("");

  useEffect(() => {
    let alive = true;
    void readBlockedCollectors()
      .then((r) => {
        if (!alive) return;
        if (r.kind === "list") setView({ kind: "list", items: r.blocked });
        else setView({ kind: "issue", text: r.issue === "NOT_DEPLOYED" ? "Disponível na próxima etapa da Rede." : "Não foi possível carregar agora." });
      })
      .catch(() => {
        if (alive) setView({ kind: "issue", text: "Não foi possível carregar agora." });
      });
    return () => {
      alive = false;
    };
  }, []);

  async function unblock(b: BlockedCollector) {
    if (busy) return;
    setBusy(b.blockId);
    const r = await unblockCollector(b.blockId).catch(() => "FAILED" as const);
    setBusy(null);
    setConfirming(null);
    if (r === "UNBLOCKED" || r === "NOT_FOUND") {
      setView((prev) => (prev.kind === "list" ? { kind: "list", items: prev.items.filter((x) => x.blockId !== b.blockId) } : prev));
      setAnnouncement(`${blockedNickname(b)} desbloqueado.`);
    } else {
      setAnnouncement("Não foi possível desbloquear agora.");
    }
  }

  return (
    <SettingsCard
      id="colecionadores-bloqueados"
      title="Colecionadores bloqueados"
      description="Quem você bloqueou não aparece para você na Rede, e você não aparece para ele. Ele não é avisado."
    >
      {view.kind === "loading" ? (
        <p className="text-sm text-muted-foreground" aria-busy="true">
          Carregando…
        </p>
      ) : view.kind === "issue" ? (
        <p className="text-sm text-muted-foreground">{view.text}</p>
      ) : view.items.length === 0 ? (
        <p className="text-sm text-muted-foreground">Você não bloqueou nenhum colecionador.</p>
      ) : (
        <ul className="divide-y divide-border" aria-label="Colecionadores bloqueados">
          {view.items.map((b) => {
            const copy = unblockConfirmCopy(b.nickname);
            return (
              <li key={b.blockId} className="py-3">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="min-w-0">
                    <p className="truncate text-sm font-medium text-foreground">{blockedNickname(b)}</p>
                    <p className="text-xs text-muted-foreground">Bloqueado em {formatDayLabel(b.blockedAt)}</p>
                  </div>
                  {confirming !== b.blockId ? (
                    <Button type="button" variant="outline" size="sm" disabled={busy !== null} onClick={() => setConfirming(b.blockId)}>
                      Desbloquear
                    </Button>
                  ) : null}
                </div>
                {confirming === b.blockId ? (
                  <div className="mt-2 rounded-md border border-border bg-surface-muted p-3 text-sm" role="group" aria-label={copy.title}>
                    <p className="font-medium text-foreground">{copy.title}</p>
                    <p className="mt-1 text-muted-foreground">{copy.body}</p>
                    <div className="mt-3 flex flex-wrap gap-2">
                      <Button type="button" size="sm" disabled={busy !== null} aria-busy={busy === b.blockId || undefined} onClick={() => void unblock(b)}>
                        {busy === b.blockId ? "Desbloqueando…" : "Desbloquear"}
                      </Button>
                      <Button type="button" size="sm" variant="ghost" disabled={busy !== null} onClick={() => setConfirming(null)}>
                        Voltar
                      </Button>
                    </div>
                  </div>
                ) : null}
              </li>
            );
          })}
        </ul>
      )}
      <p className="sr-only" aria-live="polite">
        {announcement}
      </p>
    </SettingsCard>
  );
}
