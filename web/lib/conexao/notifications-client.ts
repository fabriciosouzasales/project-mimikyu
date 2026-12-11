"use client";

import { useSyncExternalStore } from "react";
import {
  markMessageNotesScoped,
  markNetworkNotesScoped,
  readMessageNotesScoped,
  readNetworkNotesScoped,
} from "@/app/conexao-inteligente/central-actions";
import {
  type MessageNotesSnapshot,
  type NetworkNotesSnapshot,
  createCentral,
  emptyMessageNotes,
  emptyNetworkNotes,
  visibleFor,
} from "./central-store";

export type { MessageNotesSnapshot, NetworkNotesSnapshot } from "./central-store";

/**
 * Central mínima (CI-03a, CI03A-D05) e N3 (CI-03b): estado da seção "Rede" do sino, uma instância por aba. Mesmo ritmo
 * dos convites: lê ao montar, ao abrir o sino e ao recuperar o foco da aba, com TTL — sem polling, sem push, sem e-mail.
 * Só é acionado para participantes da Rede (o sino não chama nada para os demais).
 *
 * CI-03b-AUDIT-FIX-01 (achado B): o estado tem escopo por identidade (`central-store.ts`). O sino vincula o id do
 * usuário autenticado (`centralIdentity.bind`); trocar de conta, sair ou entrar zera tudo e descarta leituras em voo;
 * cada leitura volta etiquetada pelo servidor e só é aceita se for da identidade vinculada.
 */
const central = createCentral({
  readNetwork: readNetworkNotesScoped,
  readMessages: readMessageNotesScoped,
  markNetwork: markNetworkNotesScoped,
  markMessages: markMessageNotesScoped,
});

export const centralIdentity = { bind: central.bind, setMismatchHandler: central.setMismatchHandler };
export const networkNotesStore = central.network;
export const messageNotesStore = central.messages;

const N_EMPTY: NetworkNotesSnapshot = emptyNetworkNotes(null);
const M_EMPTY: MessageNotesSnapshot = emptyMessageNotes(null);

/** Estado N1/N2 da identidade informada — nunca o de outra conta, nem no primeiro render depois da troca. */
export function useNetworkNotes(viewer: string | null): NetworkNotesSnapshot {
  const s = useSyncExternalStore(networkNotesStore.subscribe, networkNotesStore.getSnapshot, () => N_EMPTY);
  return visibleFor(s, viewer?.toLowerCase() ?? null, N_EMPTY);
}

/** Estado N3 da identidade informada — mesma regra. */
export function useMessageNotes(viewer: string | null): MessageNotesSnapshot {
  const s = useSyncExternalStore(messageNotesStore.subscribe, messageNotesStore.getSnapshot, () => M_EMPTY);
  return visibleFor(s, viewer?.toLowerCase() ?? null, M_EMPTY);
}
