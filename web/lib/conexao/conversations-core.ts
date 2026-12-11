// CI-03b — núcleo puro das Conversas entre Colecionadores e da Central N3 (sem I/O; testado em
// conversations-core.test.ts).
//
// Lê de forma ESTRITA as respostas da 5425: chave desconhecida, estado fora do contrato ou tipo errado recusa a resposta
// inteira. A lista de conversas e a Central N3 nunca trazem conteúdo de mensagem; o conteúdo só existe no histórico.

import { type StateCopy, isUuid } from "./opportunities-core.ts";
import { type RequestCard, formatDayLabel, parseRequestCard } from "./requests-core.ts";

export const MESSAGE_MAX_LENGTH = 1000;
export const MESSAGES_PAGE_SIZE = 50;
export const CONVERSATIONS_PAGE_SIZE = 20;
/** Aviso fixo da conversa (CI03B, §3). */
export const PRIVACY_NOTICE = "Não compartilhe dados pessoais além do necessário.";

export const CONVERSATION_STATES = ["ACTIVE", "PAUSED", "UNAVAILABLE", "CLOSED"] as const;
export type ConversationState = (typeof CONVERSATION_STATES)[number];

export type ConversationSummary = {
  connectionId: string;
  state: ConversationState;
  canSend: boolean;
  counterpartNickname: string | null;
  card: RequestCard | null;
  lastMessageAt: string;
  unreadCount: number;
  readOnlyUntil: string | null;
};

export type ConversationHeader = Omit<ConversationSummary, "lastMessageAt" | "unreadCount">;

export type Message = { messageId: string; mine: boolean; body: string; createdAt: string };

export type ListIssue = "NOT_PARTICIPANT" | "SUSPENDED" | "UNEXPECTED" | "FAILED" | "NOT_DEPLOYED";

export type ConversationListResult =
  | { kind: "list"; conversations: ConversationSummary[]; hasMore: boolean; canSendAny: boolean }
  | { kind: "issue"; issue: ListIssue };

export type MessagePageResult =
  | { kind: "page"; conversation: ConversationHeader; messages: Message[]; hasMore: boolean }
  | { kind: "closed" }
  | { kind: "not-found" }
  | { kind: "issue"; issue: ListIssue };

export type MessageNotification = {
  connectionId: string;
  latestAt: string;
  read: boolean;
  unreadMessages: number;
  counterpartNickname: string | null;
};

export type MessageNotificationResult =
  | { kind: "list"; unreadNotifications: number; unreadMessages: number; items: MessageNotification[] }
  | { kind: "issue"; issue: ListIssue };

export const SEND_STATUSES = [
  "SENT", "INVALID_MESSAGE", "NOT_FOUND", "PAUSED", "UNAVAILABLE", "HOURLY_LIMIT", "MINUTE_LIMIT", "DISCOVERY_CLOSED",
  "CONVERSATIONS_CLOSED", "SUSPENDED",
] as const;
export type SendStatus = (typeof SEND_STATUSES)[number] | "UNEXPECTED" | "FAILED" | "NOT_DEPLOYED";
export type SendResult = { status: SendStatus; messageId: string | null; createdAt: string | null };

const ISO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?([+-]\d{2}:\d{2}|Z)$/;

function isObject(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

function exactKeys(o: Record<string, unknown>, keys: readonly string[]): boolean {
  const got = Object.keys(o);
  return got.length === keys.length && keys.every((k) => Object.prototype.hasOwnProperty.call(o, k));
}

function isIso(v: unknown): v is string {
  return typeof v === "string" && ISO.test(v) && !Number.isNaN(Date.parse(v));
}

function nickname(v: unknown): v is string | null {
  return v === null || (typeof v === "string" && v.length > 0 && v.length <= 60);
}

function isState(v: unknown): v is ConversationState {
  return typeof v === "string" && (CONVERSATION_STATES as readonly string[]).includes(v);
}

function issueOf(o: Record<string, unknown>): ListIssue | null {
  if (exactKeys(o, ["status"]) && (o.status === "NOT_PARTICIPANT" || o.status === "SUSPENDED")) return o.status;
  return null;
}

/** Texto que o envio aceita: 1..1000 caracteres, não vazio, sem caracteres de controle além de quebra de linha e tabulação. */
export function validateMessageBody(body: string): "OK" | "EMPTY" | "TOO_LONG" | "CONTROL" {
  if (body.trim().length === 0) return "EMPTY";
  if ([...body].length > MESSAGE_MAX_LENGTH) return "TOO_LONG";
  // eslint-disable-next-line no-control-regex
  if (/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/.test(body)) return "CONTROL";
  return "OK";
}

const SUMMARY_KEYS = ["connection_id", "state", "can_send", "counterpart_nickname", "card", "last_message_at", "unread_count", "read_only_until"] as const;

function parseCard(raw: unknown): RequestCard | null | undefined {
  if (raw === null) return null;
  const card = parseRequestCard(raw);
  return card ?? undefined;
}

export function parseConversationList(raw: unknown): ConversationListResult {
  if (!isObject(raw)) return { kind: "issue", issue: "UNEXPECTED" };
  const issue = issueOf(raw);
  if (issue) return { kind: "issue", issue };
  if (!exactKeys(raw, ["status", "conversations", "has_more", "can_send_any"]) || raw.status !== "OK"
      || !Array.isArray(raw.conversations) || raw.conversations.length > 50
      || typeof raw.has_more !== "boolean" || typeof raw.can_send_any !== "boolean") {
    return { kind: "issue", issue: "UNEXPECTED" };
  }
  const conversations: ConversationSummary[] = [];
  const seen = new Set<string>();
  for (const c of raw.conversations) {
    if (!isObject(c) || !exactKeys(c, SUMMARY_KEYS)) return { kind: "issue", issue: "UNEXPECTED" };
    const card = parseCard(c.card);
    if (!isUuid(c.connection_id) || seen.has(c.connection_id) || !isState(c.state) || typeof c.can_send !== "boolean"
        || !nickname(c.counterpart_nickname) || card === undefined || !isIso(c.last_message_at)
        || typeof c.unread_count !== "number" || !Number.isInteger(c.unread_count) || c.unread_count < 0 || c.unread_count > 99
        || !(c.read_only_until === null || isIso(c.read_only_until))
        || (c.can_send && c.state !== "ACTIVE") || ((c.state === "CLOSED") !== (c.read_only_until !== null))) {
      return { kind: "issue", issue: "UNEXPECTED" };
    }
    seen.add(c.connection_id);
    conversations.push({
      connectionId: c.connection_id,
      state: c.state,
      canSend: c.can_send,
      counterpartNickname: c.counterpart_nickname,
      card,
      lastMessageAt: c.last_message_at,
      unreadCount: c.unread_count,
      readOnlyUntil: c.read_only_until,
    });
  }
  return { kind: "list", conversations, hasMore: raw.has_more, canSendAny: raw.can_send_any };
}

const HEADER_KEYS = ["connection_id", "state", "can_send", "counterpart_nickname", "card", "read_only_until"] as const;

export function parseMessagePage(raw: unknown): MessagePageResult {
  if (!isObject(raw)) return { kind: "issue", issue: "UNEXPECTED" };
  const issue = issueOf(raw);
  if (issue) return { kind: "issue", issue };
  if (exactKeys(raw, ["status"]) && raw.status === "CLOSED") return { kind: "closed" };
  if (exactKeys(raw, ["status"]) && raw.status === "NOT_FOUND") return { kind: "not-found" };
  if (!exactKeys(raw, ["status", "conversation", "messages", "has_more"]) || raw.status !== "OK"
      || !isObject(raw.conversation) || !Array.isArray(raw.messages) || raw.messages.length > 100 || typeof raw.has_more !== "boolean") {
    return { kind: "issue", issue: "UNEXPECTED" };
  }
  const h = raw.conversation;
  const card = parseCard(h.card);
  if (!exactKeys(h, HEADER_KEYS) || !isUuid(h.connection_id) || !isState(h.state) || typeof h.can_send !== "boolean"
      || !nickname(h.counterpart_nickname) || card === undefined || !(h.read_only_until === null || isIso(h.read_only_until))
      || (h.can_send && h.state !== "ACTIVE") || ((h.state === "CLOSED") !== (h.read_only_until !== null))) {
    return { kind: "issue", issue: "UNEXPECTED" };
  }
  const messages: Message[] = [];
  const seen = new Set<string>();
  for (const m of raw.messages) {
    if (!isObject(m) || !exactKeys(m, ["message_id", "mine", "body", "created_at"]) || !isUuid(m.message_id) || seen.has(m.message_id)
        || typeof m.mine !== "boolean" || typeof m.body !== "string" || m.body.length === 0 || [...m.body].length > MESSAGE_MAX_LENGTH
        || !isIso(m.created_at)) {
      return { kind: "issue", issue: "UNEXPECTED" };
    }
    seen.add(m.message_id);
    messages.push({ messageId: m.message_id, mine: m.mine, body: m.body, createdAt: m.created_at });
  }
  return {
    kind: "page",
    conversation: {
      connectionId: h.connection_id,
      state: h.state,
      canSend: h.can_send,
      counterpartNickname: h.counterpart_nickname,
      card,
      readOnlyUntil: h.read_only_until,
    },
    messages,
    hasMore: raw.has_more,
  };
}

export function parseMessageNotifications(raw: unknown): MessageNotificationResult {
  if (!isObject(raw)) return { kind: "issue", issue: "UNEXPECTED" };
  const issue = issueOf(raw);
  if (issue) return { kind: "issue", issue };
  if (!exactKeys(raw, ["status", "unread_notifications", "unread_messages", "items"]) || raw.status !== "OK" || !Array.isArray(raw.items)) {
    return { kind: "issue", issue: "UNEXPECTED" };
  }
  const count = (v: unknown) => typeof v === "number" && Number.isInteger(v) && v >= 0;
  if (!count(raw.unread_notifications) || !count(raw.unread_messages) || raw.items.length > 50) return { kind: "issue", issue: "UNEXPECTED" };
  const items: MessageNotification[] = [];
  for (const n of raw.items) {
    // Nunca conteúdo: só estas cinco chaves (mais o tipo).
    if (!isObject(n) || !exactKeys(n, ["connection_id", "kind", "latest_at", "read", "unread_messages", "counterpart_nickname"])
        || n.kind !== "MESSAGE_RECEIVED" || !isUuid(n.connection_id) || !isIso(n.latest_at) || typeof n.read !== "boolean"
        || !count(n.unread_messages) || (n.unread_messages as number) < 1 || (n.unread_messages as number) > 99 || !nickname(n.counterpart_nickname)) {
      return { kind: "issue", issue: "UNEXPECTED" };
    }
    items.push({ connectionId: n.connection_id, latestAt: n.latest_at, read: n.read, unreadMessages: n.unread_messages as number, counterpartNickname: n.counterpart_nickname });
  }
  if ((raw.unread_notifications as number) !== items.filter((i) => !i.read).length && items.length < 50) return { kind: "issue", issue: "UNEXPECTED" };
  return { kind: "list", unreadNotifications: raw.unread_notifications as number, unreadMessages: raw.unread_messages as number, items };
}

export function parseSendMessage(raw: unknown): SendResult {
  const bad: SendResult = { status: "UNEXPECTED", messageId: null, createdAt: null };
  if (!isObject(raw) || typeof raw.status !== "string" || !(SEND_STATUSES as readonly string[]).includes(raw.status)) return bad;
  if (raw.status === "SENT") {
    return exactKeys(raw, ["status", "message_id", "created_at"]) && isUuid(raw.message_id) && isIso(raw.created_at)
      ? { status: "SENT", messageId: raw.message_id, createdAt: raw.created_at }
      : bad;
  }
  return exactKeys(raw, ["status"]) ? { status: raw.status as SendStatus, messageId: null, createdAt: null } : bad;
}

export function issueFromError(error: { code?: string | null } | null): "NOT_DEPLOYED" | "FAILED" {
  return error?.code === "PGRST202" || error?.code === "42883" ? "NOT_DEPLOYED" : "FAILED";
}

// ---------------------------------------------------------------- textos

export function stateCopy(state: ConversationState, readOnlyUntil: string | null): StateCopy | null {
  switch (state) {
    case "ACTIVE":
      return null;
    case "PAUSED":
      // Aviso neutro: não diz quem pausou.
      return { tone: "info", title: "Conversa em pausa", text: "O histórico continua disponível para leitura. Novas mensagens voltam quando a pausa terminar." };
    case "UNAVAILABLE":
      return { tone: "info", title: "Conversa indisponível no momento", text: "O histórico continua disponível para leitura." };
    case "CLOSED":
      return {
        tone: "closed",
        title: "Conversa encerrada",
        text: readOnlyUntil ? `O histórico fica disponível para leitura até ${formatDayLabel(readOnlyUntil)}.` : "O histórico não está mais disponível.",
      };
  }
}

export function sendCopy(result: SendResult): StateCopy | null {
  switch (result.status) {
    case "SENT":
      return null;
    case "INVALID_MESSAGE":
      return { tone: "warning", title: "Mensagem não enviada", text: "Escreva de 1 a 1.000 caracteres, só texto." };
    case "PAUSED":
      return { tone: "info", title: "Conversa em pausa", text: "Novas mensagens voltam quando a pausa terminar. Nada foi enviado." };
    case "HOURLY_LIMIT":
      return { tone: "warning", title: "Limite de mensagens desta hora atingido", text: "Você pode voltar a enviar em instantes. Nada foi enviado." };
    case "MINUTE_LIMIT":
      return { tone: "warning", title: "Muitas mensagens seguidas", text: "Aguarde um instante antes de enviar outra." };
    case "DISCOVERY_CLOSED":
    case "CONVERSATIONS_CLOSED":
    case "NOT_DEPLOYED":
      return { tone: "closed", title: "Conversas ainda não disponíveis", text: "A Rede está em preparação. Nada foi enviado." };
    case "SUSPENDED":
      return { tone: "closed", title: "Conversas temporariamente suspensas", text: "Por segurança, a Rede está suspensa no momento." };
    case "NOT_FOUND":
    case "UNAVAILABLE":
      return { tone: "warning", title: "Esta conversa não aceita novas mensagens", text: "Ela pode ter sido encerrada. Nada foi enviado." };
    default:
      return { tone: "error", title: "Não foi possível enviar agora", text: "Tente de novo — a mesma mensagem não será duplicada." };
  }
}

export function listIssueCopy(issue: ListIssue): StateCopy {
  switch (issue) {
    case "NOT_PARTICIPANT":
      return { tone: "warning", title: "Participação na Rede necessária", text: "Suas conversas ficam disponíveis enquanto você participa da Rede." };
    case "SUSPENDED":
      return { tone: "closed", title: "Conversas temporariamente suspensas", text: "Por segurança, a Rede está suspensa no momento. Nada foi perdido." };
    case "NOT_DEPLOYED":
      return { tone: "closed", title: "Conversas ainda não disponíveis", text: "Esta área será liberada com a próxima etapa da Rede." };
    default:
      return { tone: "error", title: "Não conseguimos carregar suas conversas", text: "Nada foi perdido. Tente novamente em instantes." };
  }
}

export function conversationHref(connectionId: string): string {
  return `/conexao-inteligente/conversas/${connectionId}`;
}

export function messageNotificationTitle(n: Pick<MessageNotification, "counterpartNickname" | "unreadMessages">): string {
  const who = n.counterpartNickname ?? "Um colecionador";
  return n.unreadMessages === 1 ? `Nova mensagem de ${who}` : `${n.unreadMessages} novas mensagens de ${who}`;
}
