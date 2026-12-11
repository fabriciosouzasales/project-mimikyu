"use client";

import { useSyncExternalStore } from "react";
import { markNetworkNotificationsRead, readMyNetworkNotifications } from "@/app/conexao-inteligente/solicitacoes/actions";
import type { NetworkNotification } from "./requests-core";

/**
 * Central mínima (CI-03a, CI03A-D05): estado da seção "Rede" do sino, uma instância por aba. Mesmo ritmo dos convites:
 * lê ao montar, ao abrir o sino e ao recuperar o foco da aba, com TTL — sem polling, sem push, sem e-mail.
 * Só é acionado para participantes da Rede (o sino não chama nada para os demais).
 */
export type NetworkNotesSnapshot = { items: NetworkNotification[] | null; unread: number; loadedAt: number; loading: boolean };

const TTL_MS = 30_000;
let snapshot: NetworkNotesSnapshot = { items: null, unread: 0, loadedAt: 0, loading: false };
let inflight: Promise<void> | null = null;
const listeners = new Set<() => void>();

function emit(next: NetworkNotesSnapshot) {
  snapshot = next;
  for (const l of listeners) l();
}

export const networkNotesStore = {
  getSnapshot: () => snapshot,
  subscribe(listener: () => void) {
    listeners.add(listener);
    return () => listeners.delete(listener);
  },
  refresh({ force = false }: { force?: boolean } = {}): Promise<void> {
    if (inflight) return inflight;
    if (!force && snapshot.items !== null && Date.now() - snapshot.loadedAt < TTL_MS) return Promise.resolve();
    emit({ ...snapshot, loading: true });
    inflight = readMyNetworkNotifications()
      .catch(() => null)
      .then((r) => {
        inflight = null;
        // Falha ou estado sem lista: mantém o que havia (nada some por erro de rede) e não inventa contador.
        if (!r || r.kind !== "list") emit({ ...snapshot, loading: false });
        else emit({ items: r.items, unread: r.unread, loadedAt: Date.now(), loading: false });
      });
    return inflight;
  },
  /** Marca como lidas (todas, ou as indicadas) e atualiza o contador na hora; a próxima leitura confirma. */
  async markRead(ids: string[] | null): Promise<void> {
    if (snapshot.items) {
      const target = ids === null ? null : new Set(ids);
      const items = snapshot.items.map((n) => (target === null || target.has(n.notificationId) ? { ...n, read: true } : n));
      emit({ ...snapshot, items, unread: items.filter((n) => !n.read && n.actionable).length });
    }
    await markNetworkNotificationsRead(ids).catch(() => false);
  },
};

const SERVER: NetworkNotesSnapshot = { items: null, unread: 0, loadedAt: 0, loading: false };

export function useNetworkNotes(): NetworkNotesSnapshot {
  return useSyncExternalStore(networkNotesStore.subscribe, networkNotesStore.getSnapshot, () => SERVER);
}
