"use server";

// CI-01B-3a/3b — Rede de Conexão Inteligente: ações do titular.
// 3a: rascunho privado (save_my_network_profile) e reenvio da confirmação de e-mail.
// 3b: registro dos documentos (grant_my_network_consent) e transições (activate/pause/resume/leave), sempre
// pelas funções da 5409. Trava dupla: só registra versão publicada E aprovada no site, e só ativa/retoma
// com activationBlock() nulo no estado lido do banco agora — o cliente não decide. Tudo opera sobre a
// sessão (auth.uid() no banco); nenhum id vem do cliente.

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { getSiteUrl } from "@/lib/site-url";
import {
  type NetworkErrorCode,
  type NetworkStatus,
  REACHES,
  classifyNetworkError,
  nicknameIssue,
  parseNetworkStatus,
} from "@/lib/network/network-core";
import { PREPARE_REACHES } from "@/lib/network/network-ui";
import {
  type ParticipationAction,
  PARTICIPATION_RPC,
  WISHLIST_PURPOSE,
  activationBlock,
  grantableVersion,
  wishlistAuthorization,
} from "@/lib/network/network-documents";

export type SaveNetworkProfileResult = { ok: true; status: NetworkStatus } | { ok: false; error: NetworkErrorCode };

export async function saveNetworkProfileAction(nickname: string, reach: string): Promise<SaveNetworkProfileResult> {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) return { ok: false, error: "NOT_AUTHENTICATED" };

  const nick = String(nickname ?? "");
  const issue = nicknameIssue(nick);
  if (issue) return { ok: false, error: issue };
  // Nesta etapa só cidade, região e estado (bairro depende de autorização própria).
  if (!(PREPARE_REACHES as readonly string[]).includes(reach) || !(REACHES as readonly string[]).includes(reach)) {
    return { ok: false, error: "INVALID_REACH" };
  }

  const { data, error } = await supabase.rpc("save_my_network_profile", { p_nickname: nick, p_reach: reach });
  if (error) return { ok: false, error: classifyNetworkError(error) };
  const status = parseNetworkStatus(data);
  if (!status) return { ok: false, error: "UNKNOWN" };
  revalidatePath("/configuracoes");
  return { ok: true, status };
}

export type ResendConfirmationResult = { ok: true } | { ok: false; error: "NOT_AUTHENTICATED" | "ALREADY_CONFIRMED" | "RATE_LIMITED" | "UNKNOWN" };

/** Reenvia o e-mail de confirmação da conta para o próprio endereço do titular (P0 do CI-01B, §14.8). */
export async function resendConfirmationEmailAction(): Promise<ResendConfirmationResult> {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user || !user.email) return { ok: false, error: "NOT_AUTHENTICATED" };
  if (user.email_confirmed_at) return { ok: false, error: "ALREADY_CONFIRMED" };
  const siteUrl = await getSiteUrl();
  const { error } = await supabase.auth.resend({
    type: "signup",
    email: user.email,
    options: { emailRedirectTo: `${siteUrl}/auth/callback` },
  });
  if (!error) return { ok: true };
  return { ok: false, error: error.status === 429 ? "RATE_LIMITED" : "UNKNOWN" };
}

export type NetworkActionResult = { ok: true; status: NetworkStatus } | { ok: false; error: NetworkErrorCode };

/** Registra aceite, ciência ou declaração na versão vigente — só se publicada no banco e aprovada no site. */
export async function grantNetworkDocumentAction(purpose: string, version: string): Promise<NetworkActionResult> {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) return { ok: false, error: "NOT_AUTHENTICATED" };

  const { data: current, error: readError } = await supabase.rpc("get_my_network_status");
  if (readError) return { ok: false, error: classifyNetworkError(readError) };
  const status = parseNetworkStatus(current);
  if (!status) return { ok: false, error: "UNKNOWN" };
  const allowed = grantableVersion(status, String(purpose ?? ""));
  if (!allowed) return { ok: false, error: "DOCUMENT_UNAVAILABLE" };
  if (allowed !== version) return { ok: false, error: "DOCUMENT_VERSION_MISMATCH" };

  const { data, error } = await supabase.rpc("grant_my_network_consent", { p_purpose: purpose, p_version: allowed });
  if (error) return { ok: false, error: classifyNetworkError(error) };
  const next = parseNetworkStatus(data);
  if (!next) return { ok: false, error: "UNKNOWN" };
  revalidatePath("/configuracoes");
  return { ok: true, status: next };
}

/**
 * CI-OPEN-02 — autorização opcional de uso da Lista de desejos (WISHLIST_MATCHING): conceder na versão vigente
 * (publicada no banco e aprovada no site) ou revogar, pelas funções da 5409. Não muda a participação.
 */
export async function setWishlistAuthorizationAction(enable: boolean, version: string): Promise<NetworkActionResult> {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) return { ok: false, error: "NOT_AUTHENTICATED" };

  if (enable !== true) {
    const { data, error } = await supabase.rpc("revoke_my_network_consent", { p_purpose: WISHLIST_PURPOSE });
    if (error) return { ok: false, error: classifyNetworkError(error) };
    const next = parseNetworkStatus(data);
    if (!next) return { ok: false, error: "UNKNOWN" };
    revalidatePath("/configuracoes");
    return { ok: true, status: next };
  }

  const { data: current, error: readError } = await supabase.rpc("get_my_network_status");
  if (readError) return { ok: false, error: classifyNetworkError(readError) };
  const status = parseNetworkStatus(current);
  if (!status) return { ok: false, error: "UNKNOWN" };
  const auth = wishlistAuthorization(status);
  if (auth.state === "unavailable") return { ok: false, error: "DOCUMENT_UNAVAILABLE" };
  if (auth.version !== String(version ?? "")) return { ok: false, error: "DOCUMENT_VERSION_MISMATCH" };

  const { data, error } = await supabase.rpc("grant_my_network_consent", { p_purpose: WISHLIST_PURPOSE, p_version: auth.version });
  if (error) return { ok: false, error: classifyNetworkError(error) };
  const next = parseNetworkStatus(data);
  if (!next) return { ok: false, error: "UNKNOWN" };
  revalidatePath("/configuracoes");
  return { ok: true, status: next };
}

const ACTIONS: readonly ParticipationAction[] = ["ACTIVATE", "PAUSE", "RESUME", "LEAVE"];

/** Ativar, pausar, retomar ou sair. Ativar e retomar exigem documentos aprovados, publicados e registrados. */
export async function changeNetworkParticipationAction(action: string): Promise<NetworkActionResult> {
  if (!(ACTIONS as readonly string[]).includes(action)) return { ok: false, error: "INVALID_TRANSITION" };
  const act = action as ParticipationAction;
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) return { ok: false, error: "NOT_AUTHENTICATED" };

  if (act === "ACTIVATE" || act === "RESUME") {
    const { data: current, error: readError } = await supabase.rpc("get_my_network_status");
    if (readError) return { ok: false, error: classifyNetworkError(readError) };
    const status = parseNetworkStatus(current);
    if (!status) return { ok: false, error: "UNKNOWN" };
    if (activationBlock(status) !== null) return { ok: false, error: "NOT_ELIGIBLE" };
  }

  const { data, error } = await supabase.rpc(PARTICIPATION_RPC[act]);
  if (error) return { ok: false, error: classifyNetworkError(error) };
  const next = parseNetworkStatus(data);
  if (!next) return { ok: false, error: "UNKNOWN" };
  revalidatePath("/configuracoes");
  return { ok: true, status: next };
}
