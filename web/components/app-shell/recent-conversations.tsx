"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import { readRecentConversations } from "@/app/conexao-inteligente/conversas/actions";
import { type ConversationSummary, conversationHref } from "@/lib/conexao/conversations-core";
import { cn } from "@/lib/utils";

/**
 * Acesso rápido do submenu "Conexão Inteligente" (D-25, CI-03b): até cinco conversas recentes, pelo apelido e com
 * indicador de não lidas — sem nenhuma prévia de conteúdo (tela compartilhada). Lê ao entrar na seção e a cada
 * navegação dentro dela; nada é lido para quem não participa da Rede.
 */
export function RecentConversations({ pathname }: { pathname: string }) {
  const [items, setItems] = useState<ConversationSummary[] | null>(null);

  useEffect(() => {
    let alive = true;
    void readRecentConversations()
      .then((r) => {
        if (alive) setItems(r.kind === "list" ? r.conversations : []);
      })
      .catch(() => {
        if (alive) setItems([]);
      });
    return () => {
      alive = false;
    };
  }, [pathname]);

  if (!items || items.length === 0) return null;
  return (
    <div aria-label="Conversas recentes" role="group">
      <div className="mt-2 border-t border-border px-3 pb-1 pt-3 text-[11px] font-medium uppercase tracking-wide text-muted-foreground">
        Recentes
      </div>
      {items.map((c) => {
        const href = conversationHref(c.connectionId);
        const active = pathname === href;
        return (
          <Link
            key={c.connectionId}
            href={href}
            aria-current={active ? "page" : undefined}
            className={cn(
              "flex items-center justify-between gap-2 rounded-md border-l-2 px-3 py-1.5 pl-2.5 text-[13px] leading-tight transition-colors duration-200",
              active
                ? "border-nav-gold bg-nav-panel-active-surface font-semibold text-nav-active-ink"
                : "border-transparent text-muted-foreground hover:bg-surface-muted hover:text-foreground",
            )}
          >
            <span className="truncate">{c.counterpartNickname ?? "Colecionador"}</span>
            {c.unreadCount > 0 ? (
              <span className="h-2 w-2 shrink-0 rounded-full bg-primary" aria-label="com mensagens não lidas" />
            ) : null}
          </Link>
        );
      })}
    </div>
  );
}
