"use server";

// CI-03a — ações explícitas das Solicitações de Conexão e da Central mínima. Únicos pontos da aplicação que chamam as
// funções de escrita da 5424; cada uma só roda por gesto do colecionador (botão).
//
// - A autoridade é o banco: as funções da 5424 validam auth.uid(), suspensão, descoberta (envio e aceite), correspondência
//   (5423), D-10, prazos, pausa, saída, bloqueio e disponibilidade. Aqui só se valida o formato e se lê a resposta de
//   forma estrita (requests-core).
// - Nenhuma leitura direta de tabela. Logs sem identificadores (só a função, o tempo e o código).
// - Com a 5424 ainda não implantada (função ausente), o resultado é NOT_DEPLOYED — nada é simulado.

import {
  type ActionResult,
  type NotificationListResult,
  type SendResult,
  issueFromError,
  parseActionResponse,
  parseNotificationList,
  parseSendResponse,
} from "@/lib/conexao/requests-core";
import { isUuid } from "@/lib/conexao/opportunities-core";
import { getCachedOpportunitiesAccess } from "@/lib/conexao/opportunities-access";
import { createClient } from "@/lib/supabase/server";

function logFailure(fn: string, startedAt: number, code: string | null) {
  console.error(JSON.stringify({ scope: "connection-requests", fn, ms: Date.now() - startedAt, code: code ?? "BAD_SHAPE" }));
}

/** Enviar uma solicitação a partir de uma correspondência revelada (ref) de uma carta da própria Lista de desejos. */
export async function sendConnectionRequest(entryId: string, ref: string, requestKey: string): Promise<SendResult> {
  if (!isUuid(entryId) || !isUuid(ref) || !isUuid(requestKey)) return { status: "UNAVAILABLE", requestId: null, retryAt: null };
  if (!(await getCachedOpportunitiesAccess())) return { status: "NOT_PARTICIPANT", requestId: null, retryAt: null };
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("send_my_connection_request", { p_entry_id: entryId, p_ref: ref, p_request_key: requestKey });
  if (error) {
    logFailure("send_my_connection_request", startedAt, error.code ?? null);
    return { status: issueFromError(error), requestId: null, retryAt: null };
  }
  const parsed = parseSendResponse(data);
  if (parsed.status === "UNEXPECTED") logFailure("send_my_connection_request", startedAt, null);
  return parsed;
}

async function act(fn: "accept_my_connection_request" | "refuse_my_connection_request" | "cancel_my_connection_request",
                   expected: "ACCEPTED" | "REFUSED" | "CANCELLED", requestId: string): Promise<ActionResult> {
  if (!isUuid(requestId)) return { status: "NOT_FOUND", connectionId: null };
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc(fn, { p_request_id: requestId });
  if (error) {
    logFailure(fn, startedAt, error.code ?? null);
    return { status: issueFromError(error), connectionId: null };
  }
  const parsed = parseActionResponse(data, expected);
  if (parsed.status === "UNEXPECTED") logFailure(fn, startedAt, null);
  return parsed;
}

/** Aceitar (cria a conexão; a conversa fica para a CI-03b). */
export async function acceptConnectionRequest(requestId: string): Promise<ActionResult> {
  return act("accept_my_connection_request", "ACCEPTED", requestId);
}

/** Recusar em silêncio: o solicitante não é avisado. */
export async function refuseConnectionRequest(requestId: string): Promise<ActionResult> {
  return act("refuse_my_connection_request", "REFUSED", requestId);
}

/** Cancelar uma solicitação enviada que ainda aguarda resposta. */
export async function cancelConnectionRequest(requestId: string): Promise<ActionResult> {
  return act("cancel_my_connection_request", "CANCELLED", requestId);
}

/** Central mínima (sino): N1 e N2 do próprio titular. Só para participantes; os demais nem chamam. */
export async function readMyNetworkNotifications(): Promise<NotificationListResult> {
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_network_notifications", { p_limit: 20 });
  if (error) {
    logFailure("list_my_network_notifications", startedAt, error.code ?? null);
    return { kind: "issue", issue: issueFromError(error) };
  }
  return parseNotificationList(data);
}

/** Marcar como lidas (todas, ou as indicadas). Só o estado de leitura muda. */
export async function markNetworkNotificationsRead(ids: string[] | null): Promise<boolean> {
  const list = ids === null ? null : ids.filter(isUuid).slice(0, 100);
  if (list !== null && list.length === 0) return true;
  const supabase = await createClient();
  const startedAt = Date.now();
  const { error } = await supabase.rpc("mark_my_network_notifications_read", { p_ids: list });
  if (error) {
    logFailure("mark_my_network_notifications_read", startedAt, error.code ?? null);
    return false;
  }
  return true;
}
