// CI-03b — leituras das páginas de Conversas (servidor). Só funções da 5425; o banco decide o que é visível.

import type { SupabaseClient } from "@supabase/supabase-js";
import {
  CONVERSATIONS_PAGE_SIZE,
  type ConversationListResult,
  MESSAGES_PAGE_SIZE,
  type MessagePageResult,
  issueFromError,
  parseConversationList,
  parseMessagePage,
} from "./conversations-core";

function logFailure(fn: string, startedAt: number, code: string | null) {
  console.error(JSON.stringify({ scope: "conversations", fn, ms: Date.now() - startedAt, code: code ?? "BAD_SHAPE" }));
}

export async function getMyConversations(supabase: SupabaseClient, page: number): Promise<ConversationListResult> {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_conversations", {
    p_limit: CONVERSATIONS_PAGE_SIZE,
    p_offset: (page - 1) * CONVERSATIONS_PAGE_SIZE,
  });
  if (error) {
    logFailure("list_my_conversations", startedAt, error.code ?? null);
    return { kind: "issue", issue: issueFromError(error) };
  }
  return parseConversationList(data);
}

export async function getMyMessages(supabase: SupabaseClient, connectionId: string): Promise<MessagePageResult> {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_messages", { p_connection_id: connectionId, p_before: null, p_limit: MESSAGES_PAGE_SIZE });
  if (error) {
    logFailure("list_my_messages", startedAt, error.code ?? null);
    return { kind: "issue", issue: issueFromError(error) };
  }
  return parseMessagePage(data);
}
