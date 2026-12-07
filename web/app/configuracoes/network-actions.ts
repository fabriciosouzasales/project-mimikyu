"use server";

// CI-01B-3a — Rede de Conexão Inteligente: ações do titular na preparação.
// Só salva o rascunho privado (save_my_network_profile, 5409) e reenvia a confirmação de e-mail.
// Ativação, autorizações e demais transições NÃO existem nesta etapa. Tudo opera sobre a sessão
// (auth.uid() no banco); nenhum id vem do cliente.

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
