"use client";

import Link from "next/link";
import { AlertCircle, Info, Lock, MessagesSquare } from "lucide-react";
import { CardArt } from "@/components/colecoes/acervo/card-art";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import regionStyles from "@/components/colecoes/colecoes/library-modes.module.css";
import { Button } from "@/components/ui/button";
import type { CardView } from "@/lib/conexao/card-view";
import { type ConversationSummary, type ListIssue, PRIVACY_NOTICE, conversationHref, listIssueCopy } from "@/lib/conexao/conversations-core";
import type { StateCopy } from "@/lib/conexao/opportunities-core";
import { formatDayLabel } from "@/lib/conexao/requests-core";
import styles from "./conversations.module.css";
import tradeStyles from "./opportunities.module.css";
import reqStyles from "./requests.module.css";

export type ConversationsListing =
  | { kind: "issue"; issue: ListIssue }
  | { kind: "list"; page: number; hasMore: boolean; canSendAny: boolean; conversations: (Omit<ConversationSummary, "card"> & { card: CardView | null })[] };

const STATE_LABEL: Record<ConversationSummary["state"], string> = {
  ACTIVE: "Ativa",
  PAUSED: "Conversa em pausa",
  UNAVAILABLE: "Indisponível no momento",
  CLOSED: "Encerrada",
};

function Notice({ copy }: { copy: StateCopy }) {
  const Icon = copy.tone === "closed" ? Lock : copy.tone === "error" ? AlertCircle : Info;
  return (
    <div className={tradeStyles.notice} data-tone={copy.tone} role={copy.tone === "error" ? "alert" : "status"}>
      <Icon className={tradeStyles.noticeIcon} aria-hidden="true" />
      <div>
        <p className={tradeStyles.noticeTitle}>{copy.title}</p>
        <p className={tradeStyles.noticeText}>{copy.text}</p>
      </div>
    </div>
  );
}

/** Conversas (CI-03b): só conversas reais; nenhuma prévia de conteúdo (tela compartilhada). */
export function ConversationsView({ listing }: { listing: ConversationsListing }) {
  return (
    <div className={acervoStyles.root}>
      <header className={`${acervoStyles.hero} ${tradeStyles.hero}`}>
        <div className={acervoStyles.stageGlow} aria-hidden="true" />
        <div className={acervoStyles.heroContent}>
          <h1 className={acervoStyles.title}>Conversas</h1>
          <p className={acervoStyles.lede}>
            Conversas privadas com os colecionadores com quem você se conectou. A troca continua combinada entre vocês.
          </p>
        </div>
      </header>
      <div className={`${regionStyles.region} ${tradeStyles.region}`}>
        <aside className={tradeStyles.privacy} aria-label="Privacidade">
          <MessagesSquare className={tradeStyles.privacyIcon} aria-hidden="true" />
          <p>
            <strong>Só vocês dois leem a conversa.</strong> {PRIVACY_NOTICE}
          </p>
        </aside>
        {listing.kind === "issue" ? (
          <Notice copy={listIssueCopy(listing.issue)} />
        ) : (
          <>
            {!listing.canSendAny ? (
              <Notice
                copy={{
                  tone: "closed",
                  title: "A Rede está em preparação",
                  text: "Novas mensagens ficam disponíveis na abertura da Rede. O histórico das suas conversas continua aqui.",
                }}
              />
            ) : null}
            {listing.conversations.length === 0 && listing.page === 1 ? (
              <Notice
                copy={{
                  tone: "info",
                  title: "Nenhuma conversa ainda",
                  text: "Uma conexão aceita aparece aqui depois da primeira mensagem. Comece pela aba Conexões em Solicitações.",
                }}
              />
            ) : (
              <ul className={reqStyles.list} aria-label="Conversas">
                {listing.conversations.map((c) => (
                  <li key={c.connectionId}>
                    <Link href={conversationHref(c.connectionId)} className={`${reqStyles.item} ${styles.itemLink}`}>
                      <div className={reqStyles.thumb}>
                        {c.card ? <CardArt src={c.card.imageUrl} alt={c.card.cardName} name={c.card.cardName} caption={c.card.caption} sizes="4.5rem" /> : null}
                      </div>
                      <div className={reqStyles.body}>
                        <div className={reqStyles.who}>
                          <span className={reqStyles.nickname}>{c.counterpartNickname ?? "Colecionador indisponível"}</span>
                          <span className={reqStyles.status} data-tone={c.state === "ACTIVE" ? "active" : undefined}>
                            {STATE_LABEL[c.state]}
                          </span>
                          {c.unreadCount > 0 ? (
                            <span className={styles.unread} aria-label={`${c.unreadCount} ${c.unreadCount === 1 ? "mensagem não lida" : "mensagens não lidas"}`}>
                              {c.unreadCount}
                            </span>
                          ) : null}
                        </div>
                        {c.card ? <p className={reqStyles.cardName}>{c.card.cardName}</p> : null}
                        <p className={reqStyles.when}>Última mensagem em {formatDayLabel(c.lastMessageAt)}</p>
                      </div>
                    </Link>
                  </li>
                ))}
              </ul>
            )}
            {listing.page > 1 || listing.hasMore ? (
              <nav className={acervoStyles.pagination} aria-label="Páginas de conversas">
                {listing.page > 1 ? (
                  <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
                    <Link href={`/conexao-inteligente/conversas?pagina=${listing.page - 1}`}>Anterior</Link>
                  </Button>
                ) : null}
                <span>Página {listing.page}</span>
                {listing.hasMore ? (
                  <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
                    <Link href={`/conexao-inteligente/conversas?pagina=${listing.page + 1}`}>Próxima</Link>
                  </Button>
                ) : null}
              </nav>
            ) : null}
          </>
        )}
      </div>
    </div>
  );
}
