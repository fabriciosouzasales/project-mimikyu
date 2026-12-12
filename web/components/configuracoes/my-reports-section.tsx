"use client";

import { useEffect, useState } from "react";
import { readMyReports } from "@/app/conexao-inteligente/denuncias/actions";
import { SettingsCard } from "@/components/configuracoes/settings-card";
import { formatDayLabel } from "@/lib/conexao/requests-core";
import { CATEGORY_LABEL, MY_STATUS_LABEL, type MyReport } from "@/lib/conexao/reporting-core";

type View = { kind: "loading" } | { kind: "list"; items: MyReport[] } | { kind: "issue"; text: string };

/**
 * CI-03c-2a — Configurações → Rede → Minhas denúncias. Só o andamento (Recebida / Em análise / Concluída) das próprias
 * denúncias: sem identidades de terceiros, sem conteúdo de outras denúncias e sem detalhes de medidas.
 */
export function MyReportsSection() {
  const [view, setView] = useState<View>({ kind: "loading" });

  useEffect(() => {
    let alive = true;
    void readMyReports()
      .then((r) => {
        if (!alive) return;
        if (r.kind === "list") setView({ kind: "list", items: r.reports });
        else setView({ kind: "issue", text: r.issue === "NOT_DEPLOYED" ? "Disponível na próxima etapa da Rede." : "Não foi possível carregar agora." });
      })
      .catch(() => {
        if (alive) setView({ kind: "issue", text: "Não foi possível carregar agora." });
      });
    return () => {
      alive = false;
    };
  }, []);

  return (
    <SettingsCard
      id="minhas-denuncias"
      title="Minhas denúncias"
      description="Acompanhe o andamento das denúncias que você fez. A análise não é imediata, e as medidas tomadas não são detalhadas aqui."
    >
      {view.kind === "loading" ? (
        <p className="text-sm text-muted-foreground" aria-busy="true">
          Carregando…
        </p>
      ) : view.kind === "issue" ? (
        <p className="text-sm text-muted-foreground">{view.text}</p>
      ) : view.items.length === 0 ? (
        <p className="text-sm text-muted-foreground">Você não fez nenhuma denúncia.</p>
      ) : (
        <ul className="divide-y divide-border" aria-label="Minhas denúncias">
          {view.items.map((r) => (
            <li key={r.reportId} className="flex flex-wrap items-center justify-between gap-2 py-3">
              <div className="min-w-0">
                <p className="text-sm font-medium text-foreground">{CATEGORY_LABEL[r.category]}</p>
                <p className="text-xs text-muted-foreground">
                  {r.target === "MESSAGE" ? "Mensagem" : "Colecionador"} · enviada em {formatDayLabel(r.createdAt)}
                </p>
              </div>
              <span className="rounded-full border border-border px-2 py-0.5 text-xs text-muted-foreground">{MY_STATUS_LABEL[r.status]}</span>
            </li>
          ))}
        </ul>
      )}
    </SettingsCard>
  );
}
