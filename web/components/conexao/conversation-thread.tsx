"use client";

import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { AlertCircle, Info, Lock } from "lucide-react";
import { hideConversation, loadOlderMessages, markConversationRead, sendMessage } from "@/app/conexao-inteligente/conversas/actions";
import { CardArt } from "@/components/colecoes/acervo/card-art";
import { BlockCollectorAction } from "@/components/conexao/block-collector-action";
import { ReportAction } from "@/components/conexao/report-action";
import { Button } from "@/components/ui/button";
import type { CardView } from "@/lib/conexao/card-view";
import {
  type ConversationHeader,
  type ListIssue,
  MESSAGE_MAX_LENGTH,
  type Message,
  PRIVACY_NOTICE,
  type SendResult,
  listIssueCopy,
  sendCopy,
  stateCopy,
  validateMessageBody,
} from "@/lib/conexao/conversations-core";
import type { StateCopy } from "@/lib/conexao/opportunities-core";
import { messageNotesStore } from "@/lib/conexao/notifications-client";
import styles from "./conversations.module.css";
import tradeStyles from "./opportunities.module.css";

export type ThreadView =
  | { kind: "page"; conversation: Omit<ConversationHeader, "card"> & { card: CardView | null }; messages: Message[]; hasMore: boolean }
  | { kind: "closed" }
  | { kind: "not-found" }
  | { kind: "issue"; issue: ListIssue };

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

function timeLabel(iso: string): string {
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? "" : d.toLocaleString("pt-BR", { day: "2-digit", month: "short", hour: "2-digit", minute: "2-digit" });
}

/**
 * Uma conversa (CI-03b): histórico paginado (mais antigas sob demanda), composição só de texto (1.000 caracteres), aviso
 * fixo de privacidade, estados neutros (pausa, indisponível, encerrada) e "Apagar conversa para mim". Abrir a conversa a
 * marca como lida (encerra a N3). Nada é simulado: o que aparece veio da 5425.
 */
export function ConversationThread({ view }: { view: ThreadView }) {
  if (view.kind !== "page") {
    const copy: StateCopy =
      view.kind === "issue"
        ? listIssueCopy(view.issue)
        : view.kind === "closed"
          ? { tone: "closed", title: "Conversa encerrada", text: "Esta conversa não está mais disponível." }
          : { tone: "warning", title: "Conversa não encontrada", text: "Ela não existe ou não está disponível para você." };
    return (
      <div className={styles.thread}>
        <Link href="/conexao-inteligente/conversas" className={styles.back}>
          ← Conversas
        </Link>
        <Notice copy={copy} />
      </div>
    );
  }
  return <ThreadPage view={view} />;
}

function ThreadPage({ view }: { view: Extract<ThreadView, { kind: "page" }> }) {
  const router = useRouter();
  const { conversation } = view;
  const [messages, setMessages] = useState<Message[]>(() => [...view.messages].reverse());
  const [hasMore, setHasMore] = useState(view.hasMore);
  const [loadingOlder, setLoadingOlder] = useState(false);
  const [draft, setDraft] = useState("");
  const [sending, setSending] = useState(false);
  const [feedback, setFeedback] = useState<StateCopy | null>(null);
  const [confirmHide, setConfirmHide] = useState(false);
  const [announcement, setAnnouncement] = useState("");
  // Chave de idempotência do rascunho atual: reenviar após uma falha não duplica; nova chave depois de enviada.
  const keyRef = useRef<string>("");
  const endRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    keyRef.current = crypto.randomUUID();
  }, []);

  useEffect(() => {
    if (view.messages.length === 0) return;
    void markConversationRead(conversation.connectionId).then(() => messageNotesStore.refresh({ force: true }));
  }, [conversation.connectionId, view.messages.length]);

  const state = stateCopy(conversation.state, conversation.readOnlyUntil);
  const validity = validateMessageBody(draft);
  const length = [...draft].length;

  async function send() {
    if (sending || validity !== "OK") return;
    setSending(true);
    setFeedback(null);
    let result: SendResult;
    try {
      result = await sendMessage(conversation.connectionId, draft, keyRef.current);
    } catch {
      result = { status: "FAILED", messageId: null, createdAt: null };
    }
    setSending(false);
    if (result.status === "SENT" && result.messageId && result.createdAt) {
      const sent: Message = { messageId: result.messageId, mine: true, body: draft, createdAt: result.createdAt };
      setMessages((prev) => (prev.some((m) => m.messageId === sent.messageId) ? prev : [...prev, sent]));
      setDraft("");
      keyRef.current = crypto.randomUUID();
      setAnnouncement("Mensagem enviada");
      requestAnimationFrame(() => endRef.current?.scrollIntoView({ block: "end" }));
      return;
    }
    const copy = sendCopy(result);
    setFeedback(copy);
    setAnnouncement(copy?.title ?? "");
  }

  async function older() {
    const oldest = messages[0];
    if (!oldest || loadingOlder) return;
    setLoadingOlder(true);
    const r = await loadOlderMessages(conversation.connectionId, oldest.createdAt).catch(() => null);
    setLoadingOlder(false);
    if (r && r.kind === "page") {
      const known = new Set(messages.map((m) => m.messageId));
      setMessages((prev) => [...[...r.messages].reverse().filter((m) => !known.has(m.messageId)), ...prev]);
      setHasMore(r.hasMore);
    } else {
      setFeedback({ tone: "error", title: "Não foi possível carregar mensagens anteriores", text: "Tente novamente em instantes." });
    }
  }

  async function hide() {
    const ok = await hideConversation(conversation.connectionId).catch(() => false);
    if (ok) {
      router.push("/conexao-inteligente/conversas");
      return;
    }
    setConfirmHide(false);
    setFeedback({ tone: "error", title: "Não foi possível apagar agora", text: "Nada foi alterado. Tente novamente em instantes." });
  }

  const card = conversation.card;
  return (
    <div className={styles.thread}>
      <Link href="/conexao-inteligente/conversas" className={styles.back}>
        ← Conversas
      </Link>
      <header className={styles.threadHead}>
        <div>{card ? <CardArt src={card.imageUrl} alt={card.cardName} name={card.cardName} caption={card.caption} sizes="3.5rem" /> : null}</div>
        <div className="min-w-0">
          <h1 className="truncate text-base font-semibold">{conversation.counterpartNickname ?? "Colecionador indisponível"}</h1>
          {card ? (
            <p className="text-[13px] text-muted-foreground">
              Carta da conexão: {card.cardName}
              {card.variantLabel ? ` · ${card.variantLabel}` : ""} · {card.caption}
            </p>
          ) : null}
        </div>
      </header>

      {state ? <Notice copy={state} /> : null}

      <section aria-label="Mensagens">
        {hasMore ? (
          <Button type="button" variant="ghost" size="sm" onClick={() => void older()} disabled={loadingOlder} aria-busy={loadingOlder || undefined}>
            {loadingOlder ? "Carregando…" : "Carregar mensagens anteriores"}
          </Button>
        ) : null}
        {messages.length === 0 ? (
          <p className={styles.privacy}>Nenhuma mensagem ainda.</p>
        ) : (
          <ol className={styles.messages}>
            {messages.map((m) => (
              <li key={m.messageId} className={styles.bubble} data-mine={m.mine || undefined}>
                <span className="sr-only">{m.mine ? "Você:" : `${conversation.counterpartNickname ?? "Colecionador"}:`}</span>
                {m.body}
                <time className={styles.bubbleTime} dateTime={m.createdAt}>
                  {timeLabel(m.createdAt)}
                </time>
                {/* CI-03c-2a: denunciar só mensagens recebidas (o servidor recusa as próprias). */}
                {!m.mine ? (
                  <span className={styles.bubbleAction}>
                    <ReportAction
                      target={{ kind: "message", connectionId: conversation.connectionId, messageId: m.messageId }}
                      nickname={conversation.counterpartNickname}
                    />
                  </span>
                ) : null}
              </li>
            ))}
          </ol>
        )}
        <div ref={endRef} />
      </section>

      {conversation.canSend ? (
        <form
          className={styles.composer}
          onSubmit={(event) => {
            event.preventDefault();
            void send();
          }}
        >
          <label htmlFor="mensagem" className="text-[13px] font-medium">
            Mensagem
          </label>
          <textarea
            id="mensagem"
            className={styles.textarea}
            value={draft}
            maxLength={MESSAGE_MAX_LENGTH}
            onChange={(event) => setDraft(event.target.value)}
            aria-describedby="mensagem-aviso mensagem-contagem"
          />
          <p id="mensagem-aviso" className={styles.privacy}>
            {PRIVACY_NOTICE}
          </p>
          <div className={styles.composerFoot}>
            <span id="mensagem-contagem">
              {length}/{MESSAGE_MAX_LENGTH}
            </span>
            <Button type="submit" size="sm" disabled={sending || validity !== "OK"} aria-busy={sending || undefined}>
              {sending ? "Enviando…" : "Enviar"}
            </Button>
          </div>
        </form>
      ) : conversation.state === "ACTIVE" ? (
        <Notice copy={{ tone: "closed", title: "Conversas ainda não disponíveis", text: "A Rede está em preparação: o histórico fica legível, novas mensagens ainda não." }} />
      ) : null}

      {feedback ? <Notice copy={feedback} /> : null}

      <div className={styles.danger}>
        {messages.length > 0 ? (
          confirmHide ? (
            <>
              <span>Apagar esta conversa só para você? O outro colecionador continua com o histórico.</span>
              <Button type="button" size="sm" variant="outline" onClick={() => void hide()}>
                Apagar para mim
              </Button>
              <Button type="button" size="sm" variant="ghost" onClick={() => setConfirmHide(false)}>
                Voltar
              </Button>
            </>
          ) : (
            <Button type="button" size="sm" variant="ghost" onClick={() => setConfirmHide(true)}>
              Apagar conversa para mim
            </Button>
          )
        ) : null}
        {/* CI-03c-1: bloquear a partir da conversa (chave da conexão; nenhum id de usuário). */}
        {!confirmHide ? (
          <ReportAction target={{ kind: "collector", context: "CONNECTION", reference: conversation.connectionId }} nickname={conversation.counterpartNickname} />
        ) : null}
        {!confirmHide ? (
          <BlockCollectorAction
            context="CONNECTION"
            reference={conversation.connectionId}
            nickname={conversation.counterpartNickname}
            onBlocked={() => messageNotesStore.refresh({ force: true })}
          />
        ) : null}
      </div>

      <p className="sr-only" aria-live="polite">
        {announcement}
      </p>
    </div>
  );
}
