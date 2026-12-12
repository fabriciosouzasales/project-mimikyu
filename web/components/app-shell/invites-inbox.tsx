"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useCallback, useEffect, useId, useRef, useState } from "react";
import { Bell, ChevronRight, Inbox, Library, Loader2, MessagesSquare, UserPlus } from "lucide-react";
import { Button } from "@/components/ui/button";
import { COLECOES_PATH, collectionKindLabel } from "@/lib/colecoes/colecoes";
import { answerInvite, invitesStore, useInvites } from "@/lib/colecoes/invites-client";
import { ROLE_LABEL, type ReceivedInvite, inviteRoleCopy, invitedAgoLabel, sharedCollectionHref, sharingFailureMessage } from "@/lib/colecoes/sharing";
import { centralIdentity, messageNotesStore, networkNotesStore, useMessageNotes, useNetworkNotes } from "@/lib/conexao/notifications-client";
import { type MessageNotification, conversationHref, messageNotificationTitle } from "@/lib/conexao/conversations-core";
import { type NetworkNotification, formatDayLabel, notificationHref, notificationTitle } from "@/lib/conexao/requests-core";
import { usePrefersReducedMotion } from "@/lib/use-prefers-reduced-motion";
import styles from "./invites-inbox.module.css";

/** Ao abrir, relê se o que está na tela tem mais que isto. */
const OPEN_REFRESH_MS = 5_000;
const CLOSE_MS = 140;
const LEAVE_MS = 220;
const NOTICE_MS = 4_000;

type Notice = { tone: "success" | "warning" | "error"; text: string };

/**
 * Inbox global de convites (V1-12 SHARED EXPERIENCE & GLOBAL INBOX-01), no
 * cabeçalho do app, ao lado do avatar. Só convites de coleção — não é um
 * sistema de notificações.
 *
 * Indicador dourado discreto quando há convite pendente (sem pulsar). Clique
 * abre uma superfície flutuante com os convites: "Aceitar e ver" leva direto à
 * coleção compartilhada; "Recusar" tira o convite com uma saída suave e um
 * aviso curto. Estado vazio dedicado.
 *
 * Leitura: a mesma RPC da caixa de Minhas coleções (5309), via estado
 * compartilhado (`invitesStore`) — ao montar (adiado um tique para a página
 * poder semear o estado já lido no servidor), ao abrir e ao recuperar o foco
 * da aba, sempre com TTL. Nada de polling, nada no caminho crítico do
 * cabeçalho (Server Component): a página não espera o Inbox.
 *
 * Acessível: botão com `aria-expanded`/`aria-controls`, painel `role="dialog"`
 * não modal, Esc fecha e devolve o foco, clique fora fecha, foco que sai do
 * Inbox fecha. Movimento só com opacidade/transform; nenhum com
 * prefers-reduced-motion. No celular, o painel ocupa a largura da tela.
 */
export function InvitesInbox({ networkParticipant = false, viewerId }: { networkParticipant?: boolean; viewerId: string }) {
  const router = useRouter();
  // CI-03a (Central mínima): seção "Rede" só para participantes; os demais não fazem nenhuma leitura da Rede.
  // CI-03b-AUDIT-FIX-01: só o estado da identidade autenticada desta página (nunca o de uma conta anterior).
  const network = useNetworkNotes(viewerId);
  // CI-03b (N3): uma por conversa com mensagens não lidas, sem conteúdo; contador próprio.
  const messages = useMessageNotes(viewerId);
  const pathname = usePathname();
  const reducedMotion = usePrefersReducedMotion();
  const { invites, loadedAt, loading } = useInvites();
  const [open, setOpen] = useState(false);
  const [closing, setClosing] = useState(false);
  const [busy, setBusy] = useState<{ id: string; accept: boolean } | null>(null);
  const [leaving, setLeaving] = useState<Set<string>>(() => new Set());
  const [notice, setNotice] = useState<Notice | null>(null);
  const rootRef = useRef<HTMLDivElement>(null);
  const buttonRef = useRef<HTMLButtonElement>(null);
  const panelRef = useRef<HTMLDivElement>(null);
  const panelId = useId();
  const titleId = useId();

  const count = invites?.length ?? 0;
  const networkUnread = networkParticipant ? network.unread + messages.unreadNotifications : 0;
  const total = count + networkUnread;

  // Identidade da Central: vinculada antes de qualquer leitura (efeito declarado primeiro). Trocar zera o estado e
  // descarta leituras em voo; sessão divergente detectada numa leitura atualiza a página (o servidor decide a conta).
  useEffect(() => {
    centralIdentity.bind(viewerId);
  }, [viewerId]);
  useEffect(() => {
    centralIdentity.setMismatchHandler(() => router.refresh());
    return () => centralIdentity.setMismatchHandler(null);
  }, [router]);

  // Leituras: ao montar/navegar e ao recuperar o foco da aba (TTL decide).
  useEffect(() => {
    const timer = window.setTimeout(() => {
      void invitesStore.refresh();
      if (networkParticipant) {
        void networkNotesStore.refresh();
        void messageNotesStore.refresh();
      }
    }, 0);
    return () => window.clearTimeout(timer);
  }, [pathname, networkParticipant]);
  useEffect(() => {
    const onFocus = () => {
      if (document.visibilityState === "visible") {
        void invitesStore.refresh();
        if (networkParticipant) {
          void networkNotesStore.refresh();
          void messageNotesStore.refresh();
        }
      }
    };
    window.addEventListener("focus", onFocus);
    document.addEventListener("visibilitychange", onFocus);
    return () => {
      window.removeEventListener("focus", onFocus);
      document.removeEventListener("visibilitychange", onFocus);
    };
  }, [networkParticipant]);

  useEffect(() => {
    if (!notice) return;
    const timer = window.setTimeout(() => setNotice(null), NOTICE_MS);
    return () => window.clearTimeout(timer);
  }, [notice]);

  const close = useCallback(
    (returnFocus: boolean) => {
      if (!open || closing) return;
      const finish = () => {
        setOpen(false);
        setClosing(false);
        if (returnFocus) buttonRef.current?.focus();
      };
      if (reducedMotion) return finish();
      setClosing(true);
      window.setTimeout(finish, CLOSE_MS);
    },
    [open, closing, reducedMotion],
  );

  const toggle = () => {
    if (open) return close(false);
    setNotice(null);
    setOpen(true);
    void invitesStore.refresh({ force: Date.now() - loadedAt > OPEN_REFRESH_MS });
    if (networkParticipant) {
      void networkNotesStore.refresh({ force: Date.now() - network.loadedAt > OPEN_REFRESH_MS });
      void messageNotesStore.refresh({ force: Date.now() - messages.loadedAt > OPEN_REFRESH_MS });
    }
  };

  const openMessageNote = (note: MessageNotification) => {
    if (!note.read) void messageNotesStore.markRead([note.connectionId]);
    setOpen(false);
    router.push(conversationHref(note.connectionId));
  };

  const openNote = (note: NetworkNotification) => {
    if (!note.read) void networkNotesStore.markRead([note.notificationId]);
    setOpen(false);
    router.push(notificationHref(note));
  };

  // Foco no painel ao abrir; Esc, clique fora e foco fora fecham.
  useEffect(() => {
    if (!open || closing) return;
    panelRef.current?.focus({ preventScroll: true });
    const onKey = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        event.preventDefault();
        close(true);
      }
    };
    const onPointer = (event: PointerEvent) => {
      if (!rootRef.current?.contains(event.target as Node)) close(false);
    };
    const onFocusIn = (event: FocusEvent) => {
      if (!rootRef.current?.contains(event.target as Node)) close(false);
    };
    document.addEventListener("keydown", onKey);
    document.addEventListener("pointerdown", onPointer);
    document.addEventListener("focusin", onFocusIn);
    return () => {
      document.removeEventListener("keydown", onKey);
      document.removeEventListener("pointerdown", onPointer);
      document.removeEventListener("focusin", onFocusIn);
    };
  }, [open, closing, close]);

  const respond = async (invite: ReceivedInvite, accept: boolean) => {
    setBusy({ id: invite.membershipId, accept });
    setNotice(null);
    const result = await answerInvite(invite, accept);
    setBusy(null);
    if (!result.ok) {
      if (result.settled) invitesStore.remove(invite.membershipId);
      setNotice({ tone: result.settled ? "warning" : "error", text: sharingFailureMessage(result.reason) });
      return;
    }
    if (accept) {
      invitesStore.remove(invite.membershipId);
      setOpen(false);
      router.push(sharedCollectionHref(invite.collectionId));
      return;
    }
    setNotice({ tone: "success", text: `Convite de ${invite.ownerDisplayName} recusado. Nada foi compartilhado com você.` });
    if (reducedMotion) {
      invitesStore.remove(invite.membershipId);
      return;
    }
    setLeaving((prev) => new Set(prev).add(invite.membershipId));
    window.setTimeout(() => {
      invitesStore.remove(invite.membershipId);
      setLeaving((prev) => {
        const next = new Set(prev);
        next.delete(invite.membershipId);
        return next;
      });
    }, LEAVE_MS);
  };

  const panelTitle = networkParticipant ? "Notificações" : "Convites";
  // Tudo vazio (Rede + mensagens + convites carregados e sem itens): um só estado vazio, sem seções vazias empilhadas.
  const networkEmpty = network.items !== null && network.items.length === 0 && !(messages.items && messages.items.length > 0);
  const allEmpty = networkParticipant && networkEmpty && invites !== null && invites.length === 0;
  const buttonLabel = total > 0 ? `${panelTitle}: ${total} ${total === 1 ? "pendente" : "pendentes"}` : panelTitle;

  return (
    <div ref={rootRef} className={styles.root}>
      <button
        ref={buttonRef}
        type="button"
        className={`${styles.trigger} touch-target`}
        data-open={open || undefined}
        aria-label={buttonLabel}
        title={panelTitle}
        aria-haspopup="dialog"
        aria-expanded={open}
        aria-controls={open ? panelId : undefined}
        onClick={toggle}
      >
        <Bell className="h-4 w-4" aria-hidden="true" />
        {total > 0 ? <span className={styles.dot} aria-hidden="true" /> : null}
      </button>

      {open ? (
        <div
          ref={panelRef}
          id={panelId}
          role="dialog"
          aria-labelledby={titleId}
          tabIndex={-1}
          className={styles.panel}
          data-closing={closing || undefined}
        >
          <header className={styles.head}>
            <h2 id={titleId} className={styles.title}>
              {panelTitle}
            </h2>
            {total > 0 ? <span className={styles.count}>{total}</span> : null}
            {loading && invites !== null ? <Loader2 className={styles.syncing} aria-label="Atualizando" /> : null}
          </header>

          <div className={styles.live} role="status" aria-live="polite">
            {notice ? (
              <p className={styles.notice} data-tone={notice.tone}>
                {notice.text}
              </p>
            ) : null}
          </div>

          <div className={styles.scroll}>
          {allEmpty ? (
            <div className={styles.empty}>
              <span className={styles.emptyMark} aria-hidden="true">
                <Inbox />
              </span>
              <p className={styles.emptyTitle}>Tudo em dia</p>
              <p className={styles.emptyText}>Solicitações e mensagens da Rede e convites de coleções aparecem aqui.</p>
            </div>
          ) : null}

          {networkParticipant && !allEmpty ? (
            <section aria-label="Rede" className={styles.section}>
              <div className={styles.sectionHead}>
                <p className={styles.sectionTitle}>Rede</p>
                {networkUnread > 0 ? (
                  <button
                    type="button"
                    className={styles.sectionAction}
                    onClick={() => {
                      void networkNotesStore.markRead(null);
                      void messageNotesStore.markRead(null);
                    }}
                  >
                    Marcar como lidas
                  </button>
                ) : null}
              </div>
              {messages.items && messages.items.length > 0 ? (
                <ul className={styles.list} aria-label="Novas mensagens">
                  {messages.items.map((note) => (
                    <li key={note.connectionId} className={styles.item}>
                      <button type="button" className={styles.noteButton} data-unread={!note.read || undefined} onClick={() => openMessageNote(note)}>
                        <span className={styles.mark} aria-hidden="true">
                          <MessagesSquare />
                        </span>
                        <span className={styles.body}>
                          <span className={styles.name}>{messageNotificationTitle(note)}</span>
                          <span className={styles.meta}>{formatDayLabel(note.latestAt)}</span>
                        </span>
                        {!note.read ? <span className="sr-only">(não lida)</span> : null}
                      </button>
                    </li>
                  ))}
                </ul>
              ) : null}
              {network.items === null ? (
                <p className={styles.sectionEmpty}>{network.loading ? "Carregando…" : "Não foi possível ver as novidades da Rede agora."}</p>
              ) : network.items.length === 0 && !(messages.items && messages.items.length > 0) ? (
                <p className={styles.sectionEmpty}>Nenhuma novidade na Rede.</p>
              ) : (
                <ul className={styles.list} aria-label="Novidades da Rede">
                  {network.items.map((note) => (
                    <li key={note.notificationId} className={styles.item}>
                      <button
                        type="button"
                        className={styles.noteButton}
                        data-unread={(!note.read && note.actionable) || undefined}
                        onClick={() => openNote(note)}
                      >
                        <span className={styles.mark} aria-hidden="true">
                          <UserPlus />
                        </span>
                        <span className={styles.body}>
                          <span className={styles.name}>{notificationTitle(note)}</span>
                          <span className={styles.meta}>
                            {note.card ? `${note.card.cardName} · ` : ""}
                            {formatDayLabel(note.createdAt)}
                            {note.actionable ? "" : " · não está mais disponível"}
                          </span>
                        </span>
                        {!note.read && note.actionable ? <span className="sr-only">(não lida)</span> : null}
                      </button>
                    </li>
                  ))}
                </ul>
              )}
            </section>
          ) : null}

          {allEmpty ? null : (
          <section aria-label="Convites" className={styles.section}>
          {networkParticipant ? (
            <div className={styles.sectionHead}>
              <p className={styles.sectionTitle}>Convites</p>
            </div>
          ) : null}
          {invites === null ? (
            loading ? (
              <ul className={styles.list} aria-busy="true" aria-label="Carregando convites">
                {[0, 1].map((row) => (
                  <li key={row} className={styles.skeleton}>
                    <span />
                    <span />
                  </li>
                ))}
              </ul>
            ) : (
              <div className={styles.empty}>
                <p className={styles.emptyTitle}>Não conseguimos ver seus convites agora</p>
                <p className={styles.emptyText}>Nada foi perdido. Tente de novo em instantes.</p>
                <Button variant="outline" size="sm" className="mt-3" onClick={() => void invitesStore.refresh({ force: true })}>
                  Tentar de novo
                </Button>
              </div>
            )
          ) : invites.length === 0 && networkParticipant ? (
            <p className={styles.sectionEmpty}>Nenhum convite pendente.</p>
          ) : invites.length === 0 ? (
            <div className={styles.empty}>
              <span className={styles.emptyMark} aria-hidden="true">
                <Inbox />
              </span>
              <p className={styles.emptyTitle}>Tudo em dia</p>
              <p className={styles.emptyText}>Quando alguém compartilhar uma coleção com você, o convite aparece aqui.</p>
            </div>
          ) : (
            <ul className={styles.list} aria-label="Convites para você">
              {invites.map((invite) => {
                const working = busy?.id === invite.membershipId;
                const ago = invitedAgoLabel(invite.invitedAt);
                const kind = invite.cardSetName ?? collectionKindLabel(invite.completionPolicy);
                return (
                  <li key={invite.membershipId} className={styles.item} data-leaving={leaving.has(invite.membershipId) || undefined}>
                    <div className={styles.itemInner}>
                      <span className={styles.mark} aria-hidden="true">
                        <Library />
                      </span>
                      <div className={styles.body}>
                        <p className={styles.name}>{invite.collectionName}</p>
                        <p className={styles.meta}>
                          <strong>{invite.ownerDisplayName}</strong>
                          {invite.ownerUsername ? ` @${invite.ownerUsername}` : ""} · {kind}
                          {ago ? ` · ${ago}` : ""}
                        </p>
                        {/* V1-13 · E3-1: papel oferecido, lido do convite (5309). */}
                        <p className={styles.meta}>{ROLE_LABEL[invite.role]}</p>
                        <div className={styles.actions}>
                          <Button size="sm" disabled={busy !== null} onClick={() => void respond(invite, true)} aria-busy={(working && busy?.accept) || undefined}>
                            {working && busy?.accept ? <Loader2 className="mr-1.5 h-3.5 w-3.5 animate-spin" aria-hidden="true" /> : null}
                            {inviteRoleCopy(invite.role).accept}
                          </Button>
                          <Button variant="ghost" size="sm" disabled={busy !== null} onClick={() => void respond(invite, false)} aria-busy={(working && !busy?.accept) || undefined}>
                            {working && !busy?.accept ? <Loader2 className="mr-1.5 h-3.5 w-3.5 animate-spin" aria-hidden="true" /> : null}
                            Recusar
                          </Button>
                        </div>
                      </div>
                    </div>
                  </li>
                );
              })}
            </ul>
          )}
          </section>
          )}
          </div>

          <footer className={styles.foot}>
            <Link href={COLECOES_PATH} className={styles.footLink} onClick={() => setOpen(false)}>
              Coleções compartilhadas com você
              <ChevronRight aria-hidden="true" />
            </Link>
          </footer>
        </div>
      ) : null}
    </div>
  );
}
