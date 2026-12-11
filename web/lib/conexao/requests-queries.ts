// CI-03a — leituras da página Solicitações (servidor). Só funções da 5424; o banco decide o que é visível.

import type { SupabaseClient } from "@supabase/supabase-js";
import {
  type ConnectionListResult,
  REQUESTS_PAGE_SIZE,
  type RequestBox,
  type RequestListResult,
  issueFromError,
  parseConnectionList,
  parseRequestList,
} from "./requests-core";

function logFailure(fn: string, startedAt: number, code: string | null) {
  console.error(JSON.stringify({ scope: "connection-requests", fn, ms: Date.now() - startedAt, code: code ?? "BAD_SHAPE" }));
}

export async function getMyRequests(supabase: SupabaseClient, box: RequestBox, page: number): Promise<RequestListResult> {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_connection_requests", {
    p_box: box,
    p_limit: REQUESTS_PAGE_SIZE,
    p_offset: (page - 1) * REQUESTS_PAGE_SIZE,
  });
  if (error) {
    logFailure("list_my_connection_requests", startedAt, error.code ?? null);
    return { kind: "issue", issue: issueFromError(error) };
  }
  const parsed = parseRequestList(data, box);
  if (parsed.kind === "issue" && parsed.issue === "UNEXPECTED") logFailure("list_my_connection_requests", startedAt, null);
  return parsed;
}

export async function getMyConnections(supabase: SupabaseClient, page: number): Promise<ConnectionListResult> {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_connections", { p_limit: REQUESTS_PAGE_SIZE, p_offset: (page - 1) * REQUESTS_PAGE_SIZE });
  if (error) {
    logFailure("list_my_connections", startedAt, error.code ?? null);
    return { kind: "issue", issue: issueFromError(error) };
  }
  return parseConnectionList(data);
}
