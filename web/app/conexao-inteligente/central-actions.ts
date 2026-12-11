"use server";

// CI-03b-AUDIT-FIX-01 (achado B) — leituras e marcações da Central (N1/N2 e N3) etiquetadas com a identidade da sessão
// desta requisição, para o navegador descartar o que não for da conta vinculada à aba.
//
// - A etiqueta é o `sub` do JWT da própria sessão (cookie desta requisição), o mesmo token que as funções usam;
//   lida localmente, sem chamada extra de rede. Ela NÃO autoriza nada: quem decide o acesso é o banco (auth.uid()).
// - Marcar como lida só acontece se a sessão ainda for a identidade que a aba esperava.
// - Não registra identificadores em log.

import type { MessageNotificationResult } from "@/lib/conexao/conversations-core";
import type { NotificationListResult } from "@/lib/conexao/requests-core";
import { type Scoped, viewerFromAccessToken } from "@/lib/conexao/central-store";
import { createClient } from "@/lib/supabase/server";
import { markNetworkNotificationsRead, readMyNetworkNotifications } from "./solicitacoes/actions";
import { markMessageNotificationsRead, readMessageNotifications } from "./conversas/actions";

async function sessionViewer(): Promise<string | null> {
  const supabase = await createClient();
  const { data } = await supabase.auth.getSession();
  return viewerFromAccessToken(data.session?.access_token ?? null);
}

export async function readNetworkNotesScoped(): Promise<Scoped<NotificationListResult>> {
  const viewer = await sessionViewer();
  if (viewer === null) return { viewer: null, result: null };
  return { viewer, result: await readMyNetworkNotifications() };
}

export async function readMessageNotesScoped(): Promise<Scoped<MessageNotificationResult>> {
  const viewer = await sessionViewer();
  if (viewer === null) return { viewer: null, result: null };
  return { viewer, result: await readMessageNotifications() };
}

export async function markNetworkNotesScoped(ids: string[] | null, expectedViewer: string): Promise<boolean> {
  const viewer = await sessionViewer();
  if (viewer === null || typeof expectedViewer !== "string" || viewer !== expectedViewer.toLowerCase()) return false;
  return markNetworkNotificationsRead(ids);
}

export async function markMessageNotesScoped(connectionIds: string[] | null, expectedViewer: string): Promise<boolean> {
  const viewer = await sessionViewer();
  if (viewer === null || typeof expectedViewer !== "string" || viewer !== expectedViewer.toLowerCase()) return false;
  return markMessageNotificationsRead(connectionIds);
}
