"use server";

// CI-03b — ações das Conversas e da Central N3. Únicos pontos da aplicação que chamam as funções de escrita da 5425; cada
// uma só roda por gesto do colecionador.
//
// - A autoridade é o banco: a 5425 valida auth.uid(), suspensão, descoberta, conversas liberadas, conexão ativa, pausa,
//   saída, bloqueio, limites e tamanho. Aqui só se valida o formato e se lê a resposta de forma estrita.
// - Nenhuma leitura direta de tabela. Logs sem identificadores nem conteúdo (só a função, o tempo e o código).
// - Com a 5425 ainda não implantada (função ausente), o resultado é NOT_DEPLOYED — nada é simulado.

import {
  type ConversationListResult,
  type MessageNotificationResult,
  type MessagePageResult,
  type SendResult,
  MESSAGES_PAGE_SIZE,
  issueFromError,
  parseConversationList,
  parseMessageNotifications,
  parseMessagePage,
  parseSendMessage,
  validateMessageBody,
} from "@/lib/conexao/conversations-core";
import { isUuid } from "@/lib/conexao/opportunities-core";
import { createClient } from "@/lib/supabase/server";

function logFailure(fn: string, startedAt: number, code: string | null) {
  console.error(JSON.stringify({ scope: "conversations", fn, ms: Date.now() - startedAt, code: code ?? "BAD_SHAPE" }));
}

/** Enviar uma mensagem de texto. A chave nasce no navegador ao compor: repetir o envio não duplica. */
export async function sendMessage(connectionId: string, body: string, clientKey: string): Promise<SendResult> {
  if (!isUuid(connectionId) || !isUuid(clientKey)) return { status: "NOT_FOUND", messageId: null, createdAt: null };
  if (typeof body !== "string" || validateMessageBody(body) !== "OK") return { status: "INVALID_MESSAGE", messageId: null, createdAt: null };
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("send_my_message", { p_connection_id: connectionId, p_body: body, p_client_key: clientKey });
  if (error) {
    logFailure("send_my_message", startedAt, error.code ?? null);
    return { status: issueFromError(error), messageId: null, createdAt: null };
  }
  const parsed = parseSendMessage(data);
  if (parsed.status === "UNEXPECTED") logFailure("send_my_message", startedAt, null);
  return parsed;
}

/** Página anterior do histórico (cursor = data da mensagem mais antiga já exibida). */
export async function loadOlderMessages(connectionId: string, before: string): Promise<MessagePageResult> {
  if (!isUuid(connectionId) || Number.isNaN(Date.parse(before))) return { kind: "not-found" };
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_messages", { p_connection_id: connectionId, p_before: before, p_limit: MESSAGES_PAGE_SIZE });
  if (error) {
    logFailure("list_my_messages", startedAt, error.code ?? null);
    return { kind: "issue", issue: issueFromError(error) };
  }
  return parseMessagePage(data);
}

/** Marcar a conversa como lida (zera as não lidas e encerra a N3 até a próxima mensagem). */
export async function markConversationRead(connectionId: string): Promise<boolean> {
  if (!isUuid(connectionId)) return false;
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("mark_my_conversation_read", { p_connection_id: connectionId });
  if (error) {
    logFailure("mark_my_conversation_read", startedAt, error.code ?? null);
    return false;
  }
  return typeof data === "object" && data !== null && (data as { status?: unknown }).status === "OK";
}

/** "Apagar conversa para mim": some só para quem apagou. */
export async function hideConversation(connectionId: string): Promise<boolean> {
  if (!isUuid(connectionId)) return false;
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("hide_my_conversation", { p_connection_id: connectionId });
  if (error) {
    logFailure("hide_my_conversation", startedAt, error.code ?? null);
    return false;
  }
  return typeof data === "object" && data !== null && (data as { status?: unknown }).status === "OK";
}

/** Central N3 (sino). Só para participantes; sem conteúdo. */
export async function readMessageNotifications(): Promise<MessageNotificationResult> {
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_message_notifications", { p_limit: 50 });
  if (error) {
    logFailure("list_my_message_notifications", startedAt, error.code ?? null);
    return { kind: "issue", issue: issueFromError(error) };
  }
  return parseMessageNotifications(data);
}

/** Marca N3 como lidas (as mensagens continuam não lidas). */
export async function markMessageNotificationsRead(connectionIds: string[] | null): Promise<boolean> {
  const list = connectionIds === null ? null : connectionIds.filter(isUuid).slice(0, 100);
  if (list !== null && list.length === 0) return true;
  const supabase = await createClient();
  const startedAt = Date.now();
  const { error } = await supabase.rpc("mark_my_message_notifications_read", { p_connection_ids: list });
  if (error) {
    logFailure("mark_my_message_notifications_read", startedAt, error.code ?? null);
    return false;
  }
  return true;
}

/** Acesso rápido do menu (D-25): até cinco conversas recentes, sem conteúdo. */
export async function readRecentConversations(): Promise<ConversationListResult> {
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_conversations", { p_limit: 5, p_offset: 0 });
  if (error) {
    logFailure("list_my_conversations", startedAt, error.code ?? null);
    return { kind: "issue", issue: issueFromError(error) };
  }
  return parseConversationList(data);
}
