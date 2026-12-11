// CI-03a — núcleo puro das Solicitações de Conexão e da Central mínima (sem I/O; testado em requests-core.test.ts).
//
// Lê de forma ESTRITA as respostas da 5424: chave desconhecida, estado fora do contrato ou campo do tipo errado recusa a
// resposta inteira (nada é exibido). Assim nenhum dado além do aprovado chega à tela — em especial, nunca uma data de
// resposta, id de usuário, e-mail ou entrada da Lista de desejos.
//
// CI03A-D02 (recusa silenciosa): o solicitante só conhece AWAITING → NO_RESPONSE; não existe "recusada" do lado dele.

import { PROXIMITY_BANDS, type ProximityBand, type StateCopy, isUuid } from "./opportunities-core.ts";

export const CONDITION_CODES = ["M", "NM", "LP", "MP", "HP", "DMG"] as const;

export type RequestCard = {
  cardVariantId: string;
  cardName: string;
  collectorNumber: string | null;
  collectorTotal: number | null;
  cardSetCode: string;
  cardSetName: string | null;
  variantLabel: string | null;
  languageCode: string | null;
  conditionCode: string;
  imagePathPt: string | null;
  imagePathEn: string | null;
};

export const SENT_STATUSES = ["AWAITING", "NO_RESPONSE", "ACCEPTED", "CANCELLED", "UNAVAILABLE"] as const;
export const RECEIVED_STATUSES = ["PENDING", "EXPIRED", "REFUSED", "ACCEPTED"] as const;
export type SentStatus = (typeof SENT_STATUSES)[number];
export type ReceivedStatus = (typeof RECEIVED_STATUSES)[number];
export type RequestBox = "SENT" | "RECEIVED";

export type ConnectionRequest = {
  requestId: string;
  status: SentStatus | ReceivedStatus;
  createdAt: string;
  expiresAt: string;
  counterpartNickname: string | null;
  withinReach: boolean;
  /** Faixa de proximidade (§5.2, D-26): só em Recebidas pendentes e só quando o banco a libera (k >= 5). */
  proximityBand: ProximityBand | null;
  card: RequestCard;
  connectionId: string | null;
  canAccept: boolean;
  canRefuse: boolean;
  canCancel: boolean;
};

export type Connection = { connectionId: string; connectedAt: string; counterpartNickname: string | null; card: RequestCard | null };

export type NetworkNotification = {
  notificationId: string;
  kind: "REQUEST_RECEIVED" | "REQUEST_ACCEPTED";
  createdAt: string;
  read: boolean;
  actionable: boolean;
  requestId: string;
  connectionId: string | null;
  counterpartNickname: string | null;
  card: RequestCard | null;
};

/** Estados sem lista: não participa (ou saiu), suspensão administrativa, resposta fora do contrato, falha, 5424 ausente. */
export type ListIssue = "NOT_PARTICIPANT" | "SUSPENDED" | "UNEXPECTED" | "FAILED" | "NOT_DEPLOYED";

export type RequestListResult =
  | { kind: "list"; box: RequestBox; requests: ConnectionRequest[]; hasMore: boolean; discoveryOpen: boolean }
  | { kind: "issue"; issue: ListIssue };
export type ConnectionListResult = { kind: "list"; connections: Connection[]; hasMore: boolean } | { kind: "issue"; issue: ListIssue };
export type NotificationListResult = { kind: "list"; unread: number; items: NetworkNotification[] } | { kind: "issue"; issue: ListIssue };

export const SEND_STATUSES = [
  "SENT", "ALREADY_PENDING", "REVERSE_PENDING", "ALREADY_CONNECTED", "COOLDOWN", "DAILY_LIMIT", "PENDING_LIMIT",
  "UNAVAILABLE", "PAIR_UNAVAILABLE", "DISCOVERY_CLOSED", "SUSPENDED",
] as const;
export type SendStatus = (typeof SEND_STATUSES)[number] | "NOT_PARTICIPANT" | "UNEXPECTED" | "FAILED" | "NOT_DEPLOYED";
export type SendResult = { status: SendStatus; requestId: string | null; retryAt: string | null };

export const ACTION_STATUSES = ["ACCEPTED", "REFUSED", "CANCELLED", "NOT_PENDING", "NOT_FOUND", "NOT_ELIGIBLE", "UNAVAILABLE", "DISCOVERY_CLOSED", "SUSPENDED"] as const;
export type ActionStatus = (typeof ACTION_STATUSES)[number] | "NOT_PARTICIPANT" | "UNEXPECTED" | "FAILED" | "NOT_DEPLOYED";
export type ActionResult = { status: ActionStatus; connectionId: string | null };

const ISO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?([+-]\d{2}:\d{2}|Z)$/;

function isObject(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

function exactKeys(o: Record<string, unknown>, keys: readonly string[]): boolean {
  const got = Object.keys(o);
  return got.length === keys.length && keys.every((k) => Object.prototype.hasOwnProperty.call(o, k));
}

function text(v: unknown, max = 160): v is string {
  return typeof v === "string" && v.length > 0 && v.length <= max;
}

function optText(v: unknown, max = 300): v is string | null {
  return v === null || (typeof v === "string" && v.length <= max);
}

function isIso(v: unknown): v is string {
  return typeof v === "string" && ISO.test(v) && !Number.isNaN(Date.parse(v));
}

const CARD_KEYS = [
  "card_variant_id", "card_name", "collector_number", "collector_total", "card_set_code", "card_set_name", "variant_label",
  "language_code", "condition_code", "image_path_pt", "image_path_en",
] as const;

export function parseRequestCard(raw: unknown): RequestCard | null {
  if (!isObject(raw) || !exactKeys(raw, CARD_KEYS)) return null;
  const r = raw;
  if (!isUuid(r.card_variant_id) || !text(r.card_name, 200) || !text(r.card_set_code, 40)) return null;
  if (!optText(r.collector_number, 20) || !optText(r.card_set_name, 200) || !optText(r.variant_label, 200)) return null;
  if (!optText(r.language_code, 10) || !optText(r.image_path_pt) || !optText(r.image_path_en)) return null;
  if (!(r.collector_total === null || (typeof r.collector_total === "number" && Number.isInteger(r.collector_total) && r.collector_total >= 0))) return null;
  if (typeof r.condition_code !== "string" || !(CONDITION_CODES as readonly string[]).includes(r.condition_code)) return null;
  return {
    cardVariantId: r.card_variant_id,
    cardName: r.card_name,
    collectorNumber: r.collector_number,
    collectorTotal: r.collector_total as number | null,
    cardSetCode: r.card_set_code,
    cardSetName: r.card_set_name,
    variantLabel: r.variant_label,
    languageCode: r.language_code,
    conditionCode: r.condition_code,
    imagePathPt: r.image_path_pt,
    imagePathEn: r.image_path_en,
  };
}

const REQUEST_KEYS = [
  "request_id", "status", "created_at", "expires_at", "counterpart_nickname", "area", "proximity_band", "card", "connection_id",
  "can_accept", "can_refuse", "can_cancel",
] as const;

export function parseConnectionRequest(raw: unknown, box: RequestBox): ConnectionRequest | null {
  if (!isObject(raw) || !exactKeys(raw, REQUEST_KEYS)) return null;
  const r = raw;
  const statuses: readonly string[] = box === "SENT" ? SENT_STATUSES : RECEIVED_STATUSES;
  if (!isUuid(r.request_id) || typeof r.status !== "string" || !statuses.includes(r.status)) return null;
  if (!isIso(r.created_at) || !isIso(r.expires_at)) return null;
  if (!(r.counterpart_nickname === null || text(r.counterpart_nickname, 60))) return null;
  // Área antes do aceite: só "dentro do seu alcance" (nunca município, faixa, bairro ou distância).
  const withinReach = isObject(r.area) && exactKeys(r.area, ["level"]) && r.area.level === "WITHIN_REACH";
  if (!(r.area === null || withinReach)) return null;
  if (box === "SENT" && r.area !== null) return null;
  if (!(r.proximity_band === null || (typeof r.proximity_band === "string" && (PROXIMITY_BANDS as readonly string[]).includes(r.proximity_band)))) return null;
  // Faixa só antes do aceite, nas Recebidas, junto da área "dentro do alcance".
  if (r.proximity_band !== null && (box !== "RECEIVED" || r.status !== "PENDING" || !withinReach)) return null;
  const card = parseRequestCard(r.card);
  if (!card) return null;
  if (!(r.connection_id === null || isUuid(r.connection_id))) return null;
  if (typeof r.can_accept !== "boolean" || typeof r.can_refuse !== "boolean" || typeof r.can_cancel !== "boolean") return null;
  if (box === "SENT" && (r.can_accept || r.can_refuse)) return null;
  if (box === "RECEIVED" && r.can_cancel) return null;
  return {
    requestId: r.request_id,
    status: r.status as SentStatus | ReceivedStatus,
    createdAt: r.created_at,
    expiresAt: r.expires_at,
    counterpartNickname: r.counterpart_nickname,
    withinReach,
    proximityBand: r.proximity_band as ProximityBand | null,
    card,
    connectionId: r.connection_id,
    canAccept: r.can_accept,
    canRefuse: r.can_refuse,
    canCancel: r.can_cancel,
  };
}

function issueOf(o: Record<string, unknown>): ListIssue | null {
  if (exactKeys(o, ["status"]) && (o.status === "NOT_PARTICIPANT" || o.status === "SUSPENDED")) return o.status;
  return null;
}

export function parseRequestList(raw: unknown, box: RequestBox): RequestListResult {
  if (!isObject(raw)) return { kind: "issue", issue: "UNEXPECTED" };
  const issue = issueOf(raw);
  if (issue) return { kind: "issue", issue };
  if (!exactKeys(raw, ["status", "box", "requests", "has_more", "discovery_open"]) || raw.status !== "OK" || raw.box !== box) {
    return { kind: "issue", issue: "UNEXPECTED" };
  }
  if (!Array.isArray(raw.requests) || raw.requests.length > 50 || typeof raw.has_more !== "boolean" || typeof raw.discovery_open !== "boolean") {
    return { kind: "issue", issue: "UNEXPECTED" };
  }
  const requests: ConnectionRequest[] = [];
  const seen = new Set<string>();
  for (const item of raw.requests) {
    const parsed = parseConnectionRequest(item, box);
    if (!parsed || seen.has(parsed.requestId)) return { kind: "issue", issue: "UNEXPECTED" };
    seen.add(parsed.requestId);
    requests.push(parsed);
  }
  return { kind: "list", box, requests, hasMore: raw.has_more, discoveryOpen: raw.discovery_open };
}

export function parseConnectionList(raw: unknown): ConnectionListResult {
  if (!isObject(raw)) return { kind: "issue", issue: "UNEXPECTED" };
  const issue = issueOf(raw);
  if (issue) return { kind: "issue", issue };
  if (!exactKeys(raw, ["status", "connections", "has_more"]) || raw.status !== "OK" || !Array.isArray(raw.connections) || typeof raw.has_more !== "boolean") {
    return { kind: "issue", issue: "UNEXPECTED" };
  }
  const connections: Connection[] = [];
  for (const c of raw.connections) {
    if (!isObject(c) || !exactKeys(c, ["connection_id", "connected_at", "counterpart_nickname", "card"])) return { kind: "issue", issue: "UNEXPECTED" };
    if (!isUuid(c.connection_id) || !isIso(c.connected_at) || !(c.counterpart_nickname === null || text(c.counterpart_nickname, 60))) {
      return { kind: "issue", issue: "UNEXPECTED" };
    }
    const card = c.card === null ? null : parseRequestCard(c.card);
    if (c.card !== null && !card) return { kind: "issue", issue: "UNEXPECTED" };
    connections.push({ connectionId: c.connection_id, connectedAt: c.connected_at, counterpartNickname: c.counterpart_nickname, card });
  }
  return { kind: "list", connections, hasMore: raw.has_more };
}

const NOTE_KEYS = ["notification_id", "kind", "created_at", "read", "actionable", "request_id", "connection_id", "counterpart_nickname", "card"] as const;

export function parseNotificationList(raw: unknown): NotificationListResult {
  if (!isObject(raw)) return { kind: "issue", issue: "UNEXPECTED" };
  const issue = issueOf(raw);
  if (issue) return { kind: "issue", issue };
  if (!exactKeys(raw, ["status", "unread", "items"]) || raw.status !== "OK" || !Array.isArray(raw.items) || raw.items.length > 50) {
    return { kind: "issue", issue: "UNEXPECTED" };
  }
  if (typeof raw.unread !== "number" || !Number.isInteger(raw.unread) || raw.unread < 0) return { kind: "issue", issue: "UNEXPECTED" };
  const items: NetworkNotification[] = [];
  for (const n of raw.items) {
    if (!isObject(n) || !exactKeys(n, NOTE_KEYS)) return { kind: "issue", issue: "UNEXPECTED" };
    if (!isUuid(n.notification_id) || (n.kind !== "REQUEST_RECEIVED" && n.kind !== "REQUEST_ACCEPTED") || !isIso(n.created_at)) {
      return { kind: "issue", issue: "UNEXPECTED" };
    }
    if (typeof n.read !== "boolean" || typeof n.actionable !== "boolean" || !isUuid(n.request_id)) return { kind: "issue", issue: "UNEXPECTED" };
    if (!(n.connection_id === null || isUuid(n.connection_id)) || (n.kind === "REQUEST_RECEIVED" && n.connection_id !== null)) {
      return { kind: "issue", issue: "UNEXPECTED" };
    }
    if (!(n.counterpart_nickname === null || text(n.counterpart_nickname, 60))) return { kind: "issue", issue: "UNEXPECTED" };
    const card = n.card === null ? null : parseRequestCard(n.card);
    if (n.card !== null && !card) return { kind: "issue", issue: "UNEXPECTED" };
    items.push({
      notificationId: n.notification_id,
      kind: n.kind,
      createdAt: n.created_at,
      read: n.read,
      actionable: n.actionable,
      requestId: n.request_id,
      connectionId: n.connection_id,
      counterpartNickname: n.counterpart_nickname,
      card,
    });
  }
  // Não lidas acima do que existe para ver = resposta incoerente.
  if (raw.unread > 0 && !items.some((i) => !i.read && i.actionable) && items.length < 50) return { kind: "issue", issue: "UNEXPECTED" };
  return { kind: "list", unread: raw.unread, items };
}

export function parseSendResponse(raw: unknown): SendResult {
  const bad: SendResult = { status: "UNEXPECTED", requestId: null, retryAt: null };
  if (!isObject(raw) || typeof raw.status !== "string" || !(SEND_STATUSES as readonly string[]).includes(raw.status)) return bad;
  const status = raw.status as SendResult["status"];
  if (status === "SENT" || status === "REVERSE_PENDING") {
    return exactKeys(raw, ["status", "request_id"]) && isUuid(raw.request_id) ? { status, requestId: raw.request_id, retryAt: null } : bad;
  }
  if (status === "COOLDOWN") {
    return exactKeys(raw, ["status", "retry_at"]) && isIso(raw.retry_at) ? { status, requestId: null, retryAt: raw.retry_at } : bad;
  }
  return exactKeys(raw, ["status"]) ? { status, requestId: null, retryAt: null } : bad;
}

export function parseActionResponse(raw: unknown, expected: "ACCEPTED" | "REFUSED" | "CANCELLED"): ActionResult {
  const bad: ActionResult = { status: "UNEXPECTED", connectionId: null };
  if (!isObject(raw) || typeof raw.status !== "string" || !(ACTION_STATUSES as readonly string[]).includes(raw.status)) return bad;
  const status = raw.status as ActionResult["status"];
  if (status === "ACCEPTED") {
    if (expected !== "ACCEPTED") return bad;
    return exactKeys(raw, ["status", "connection_id"]) && isUuid(raw.connection_id) ? { status, connectionId: raw.connection_id } : bad;
  }
  if ((status === "REFUSED" || status === "CANCELLED") && status !== expected) return bad;
  return exactKeys(raw, ["status"]) ? { status, connectionId: null } : bad;
}

/** Erro da chamada: função ausente (5424 não implantada) é distinto de falha. */
export function issueFromError(error: { code?: string | null } | null): "NOT_DEPLOYED" | "FAILED" {
  return error?.code === "PGRST202" || error?.code === "42883" ? "NOT_DEPLOYED" : "FAILED";
}

// ---------------------------------------------------------------- textos (linguagem do colecionador)

export const SENT_LABEL: Readonly<Record<SentStatus, string>> = {
  AWAITING: "Aguardando resposta",
  NO_RESPONSE: "Sem resposta",
  ACCEPTED: "Conexão aceita",
  CANCELLED: "Cancelada",
  UNAVAILABLE: "Não disponível",
};

export const RECEIVED_LABEL: Readonly<Record<ReceivedStatus, string>> = {
  PENDING: "Aguardando sua resposta",
  EXPIRED: "Expirada",
  REFUSED: "Recusada por você",
  ACCEPTED: "Conexão aceita",
};

export function requestStatusLabel(box: RequestBox, status: ConnectionRequest["status"]): string {
  return box === "SENT" ? (SENT_LABEL[status as SentStatus] ?? "—") : (RECEIVED_LABEL[status as ReceivedStatus] ?? "—");
}

export function formatDayLabel(iso: string): string {
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? "—" : d.toLocaleDateString("pt-BR", { day: "2-digit", month: "short", year: "numeric" });
}

/** Resultado do envio, como o painel mostra. `tone` segue os avisos do painel de Troca de Cartas. */
export function sendCopy(result: SendResult): StateCopy {
  switch (result.status) {
    case "SENT":
      return { tone: "info", title: "Solicitação enviada", text: "Você acompanha a resposta em Conexão Inteligente → Solicitações. Ela fica aberta por 14 dias." };
    case "ALREADY_PENDING":
      return { tone: "info", title: "Solicitação já enviada", text: "Você já tem uma solicitação aguardando resposta deste colecionador." };
    case "REVERSE_PENDING":
      return { tone: "info", title: "Este colecionador já enviou uma solicitação para você", text: "Responda em Solicitações → Recebidas." };
    case "ALREADY_CONNECTED":
      return { tone: "info", title: "Vocês já estão conectados", text: "A conexão aparece em Solicitações → Conexões." };
    case "COOLDOWN":
      return {
        tone: "warning",
        title: "Ainda não é possível enviar outra solicitação",
        text: result.retryAt ? `Você poderá enviar uma nova solicitação a este colecionador a partir de ${formatDayLabel(result.retryAt)}.` : "Tente novamente mais tarde.",
      };
    case "DAILY_LIMIT":
      return { tone: "warning", title: "Limite de solicitações de hoje atingido", text: "Você pode enviar novas solicitações nas próximas 24 horas." };
    case "PENDING_LIMIT":
      return { tone: "warning", title: "Muitas solicitações aguardando resposta", text: "Espere algumas respostas, ou cancele uma solicitação, antes de enviar outra." };
    case "DISCOVERY_CLOSED":
      return { tone: "closed", title: "Solicitações ainda não disponíveis", text: "A Rede está em preparação. Nada foi enviado." };
    case "SUSPENDED":
      return { tone: "closed", title: "Solicitações temporariamente suspensas", text: "Por segurança, a Rede está suspensa no momento. Nada foi enviado." };
    case "NOT_PARTICIPANT":
      return { tone: "warning", title: "Participação na Rede necessária", text: "Ative sua participação em Configurações → Rede." };
    case "NOT_DEPLOYED":
      return { tone: "closed", title: "Solicitações ainda não disponíveis", text: "Esta função ainda não foi liberada. Nada foi enviado." };
    case "UNAVAILABLE":
    case "PAIR_UNAVAILABLE":
      return { tone: "warning", title: "Esta possibilidade de troca não está mais disponível", text: "Consulte a carta de novo para ver quem tem disponível agora." };
    default:
      return { tone: "error", title: "Não foi possível enviar agora", text: "Nada foi enviado. Tente novamente em instantes." };
  }
}

export function actionCopy(result: ActionResult): StateCopy {
  switch (result.status) {
    case "ACCEPTED":
      return { tone: "info", title: "Conexão aceita", text: "A conversa entre vocês fica em Conexão Inteligente → Conversas." };
    case "REFUSED":
      return { tone: "info", title: "Solicitação recusada", text: "A outra pessoa não é avisada da recusa." };
    case "CANCELLED":
      return { tone: "info", title: "Solicitação cancelada", text: "Ela deixa de aparecer para o outro colecionador." };
    case "NOT_PENDING":
    case "NOT_FOUND":
    case "UNAVAILABLE":
      return { tone: "warning", title: "Esta solicitação não está mais disponível", text: "Ela pode ter expirado, sido cancelada ou a carta pode não estar mais disponível." };
    case "NOT_ELIGIBLE":
      return { tone: "warning", title: "Participação na Rede necessária", text: "Confira sua participação em Configurações → Rede." };
    case "DISCOVERY_CLOSED":
      return { tone: "closed", title: "Aceite ainda não disponível", text: "A Rede está em preparação. Você pode recusar ou aguardar." };
    case "SUSPENDED":
      return { tone: "closed", title: "Solicitações temporariamente suspensas", text: "Por segurança, a Rede está suspensa no momento." };
    case "NOT_DEPLOYED":
      return { tone: "closed", title: "Solicitações ainda não disponíveis", text: "Esta função ainda não foi liberada." };
    default:
      return { tone: "error", title: "Não foi possível concluir agora", text: "Nada foi alterado. Tente novamente em instantes." };
  }
}

export function listIssueCopy(issue: ListIssue): StateCopy {
  switch (issue) {
    case "NOT_PARTICIPANT":
      return { tone: "warning", title: "Participação na Rede necessária", text: "Suas solicitações ficam disponíveis enquanto você participa da Rede." };
    case "SUSPENDED":
      return { tone: "closed", title: "Solicitações temporariamente suspensas", text: "Por segurança, a Rede está suspensa no momento. Nada foi perdido." };
    case "NOT_DEPLOYED":
      return { tone: "closed", title: "Solicitações ainda não disponíveis", text: "Esta área será liberada com a próxima etapa da Rede." };
    default:
      return { tone: "error", title: "Não conseguimos carregar suas solicitações", text: "Nada foi perdido. Tente novamente em instantes." };
  }
}

export const REQUESTS_PAGE_SIZE = 30;
export const REQUEST_TABS = ["recebidas", "enviadas", "conexoes"] as const;
export type RequestTab = (typeof REQUEST_TABS)[number];

export function parseRequestTab(raw: unknown): RequestTab {
  const v = Array.isArray(raw) ? raw[0] : raw;
  return (REQUEST_TABS as readonly string[]).includes(v as string) ? (v as RequestTab) : "recebidas";
}

/** Destino de uma notificação: N1 → Recebidas; N2 → Conexões. */
export function notificationHref(n: Pick<NetworkNotification, "kind">): string {
  return n.kind === "REQUEST_RECEIVED" ? "/conexao-inteligente/solicitacoes?aba=recebidas" : "/conexao-inteligente/solicitacoes?aba=conexoes";
}

export function notificationTitle(n: Pick<NetworkNotification, "kind" | "counterpartNickname">): string {
  const who = n.counterpartNickname ?? "Um colecionador";
  return n.kind === "REQUEST_RECEIVED" ? `${who} enviou uma solicitação de conexão` : `${who} aceitou sua solicitação de conexão`;
}
