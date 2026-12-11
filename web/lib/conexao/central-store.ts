// CI-03b-AUDIT-FIX-01 (achado B) — estado da Central (N1/N2 da Rede e N3 de mensagens) com escopo por identidade.
//
// Regras puras, sem React e sem ações de servidor (testáveis com node --test). `notifications-client.ts` liga as ações.
//
// - Cada leitura volta etiquetada com a identidade que o servidor usou (`viewer`). Só é aceita se for a identidade
//   vinculada a esta aba no momento em que a leitura começou E se nenhuma troca de identidade aconteceu no meio
//   (época). Resposta antiga nunca repovoa o estado da conta nova.
// - Trocar a identidade vinculada (login, logout, outra conta) zera as duas seções na hora e invalida leituras em voo.
// - Etiqueta divergente (a sessão mudou fora desta aba): zera e avisa uma vez por época (a aba se atualiza).
// - Marcar como lida leva a identidade esperada; o servidor recusa se a sessão não for a mesma.
// - A autorização continua no banco (auth.uid() nas funções); a etiqueta só decide o que esta aba pode exibir.
// - Mesmo ritmo de antes: lê ao montar, ao abrir o sino e ao recuperar o foco, com TTL. Sem polling.

import type { MessageNotification, MessageNotificationResult } from "./conversations-core.ts";
import type { NetworkNotification, NotificationListResult } from "./requests-core.ts";

/** Resposta de leitura etiquetada com a identidade usada pelo servidor (null = sem sessão). */
export type Scoped<R> = { viewer: string | null; result: R | null };

export type NetworkNotesSnapshot = {
  viewer: string | null;
  items: NetworkNotification[] | null;
  unread: number;
  loadedAt: number;
  loading: boolean;
};

export type MessageNotesSnapshot = {
  viewer: string | null;
  items: MessageNotification[] | null;
  unreadNotifications: number;
  unreadMessages: number;
  loadedAt: number;
  loading: boolean;
};

export const CENTRAL_TTL_MS = 30_000;

export function emptyNetworkNotes(viewer: string | null): NetworkNotesSnapshot {
  return { viewer, items: null, unread: 0, loadedAt: 0, loading: false };
}

export function emptyMessageNotes(viewer: string | null): MessageNotesSnapshot {
  return { viewer, items: null, unreadNotifications: 0, unreadMessages: 0, loadedAt: 0, loading: false };
}

/** O que a interface de `viewer` pode exibir: nunca o estado de outra identidade. */
export function visibleFor<S extends { viewer: string | null }>(snapshot: S, viewer: string | null, empty: S): S {
  return viewer !== null && snapshot.viewer === viewer ? snapshot : empty;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** `sub` do JWT da própria sessão (só a etiqueta; nenhuma decisão de acesso depende disto). */
export function viewerFromAccessToken(token: string | null | undefined): string | null {
  if (typeof token !== "string") return null;
  const part = token.split(".")[1];
  if (!part) return null;
  try {
    const b64 = part.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(part.length / 4) * 4, "=");
    const payload: unknown = JSON.parse(atob(b64));
    const sub = typeof payload === "object" && payload !== null ? (payload as { sub?: unknown }).sub : null;
    return typeof sub === "string" && UUID.test(sub) ? sub.toLowerCase() : null;
  } catch {
    return null;
  }
}

export type CentralDeps = {
  readNetwork: () => Promise<Scoped<NotificationListResult>>;
  readMessages: () => Promise<Scoped<MessageNotificationResult>>;
  markNetwork: (ids: string[] | null, expectedViewer: string) => Promise<boolean>;
  markMessages: (connectionIds: string[] | null, expectedViewer: string) => Promise<boolean>;
  now?: () => number;
  ttlMs?: number;
};

type Slot<S> = {
  getSnapshot: () => S;
  subscribe: (listener: () => void) => () => void;
  refresh: (opts?: { force?: boolean }) => Promise<void>;
  update: (fn: (s: S) => S) => boolean;
  reset: (viewer: string | null) => void;
};

export function createCentral(deps: CentralDeps) {
  const now = deps.now ?? Date.now;
  const ttl = deps.ttlMs ?? CENTRAL_TTL_MS;
  let viewer: string | null = null;
  let epoch = 0;
  let mismatchEpoch = -1;
  let onMismatch: (() => void) | null = null;

  function slot<S extends { viewer: string | null; items: unknown[] | null; loadedAt: number; loading: boolean }, R>(
    empty: (v: string | null) => S,
    read: () => Promise<Scoped<R>>,
    apply: (r: R, v: string, at: number) => S | null,
  ): Slot<S> {
    let snap = empty(null);
    let inflight: { epoch: number; promise: Promise<void> } | null = null;
    const listeners = new Set<() => void>();
    const emit = (next: S) => {
      snap = next;
      for (const l of listeners) l();
    };
    return {
      getSnapshot: () => snap,
      subscribe(listener) {
        listeners.add(listener);
        return () => listeners.delete(listener);
      },
      refresh({ force = false } = {}) {
        if (viewer === null) return Promise.resolve();
        if (inflight && inflight.epoch === epoch) return inflight.promise;
        if (!force && snap.viewer === viewer && snap.items !== null && now() - snap.loadedAt < ttl) return Promise.resolve();
        const myEpoch = epoch;
        const expected = viewer;
        emit({ ...snap, loading: true });
        const promise = read()
          .catch(() => null)
          .then((r) => {
            // A identidade mudou enquanto a leitura estava em voo: a resposta é descartada.
            if (myEpoch !== epoch) return;
            inflight = null;
            if (r === null) {
              emit({ ...snap, loading: false });
              return;
            }
            if (r.viewer !== expected) {
              // A sessão do navegador não é mais a desta aba: nada é exibido; a aba se atualiza (uma vez por época).
              emit(empty(expected));
              if (mismatchEpoch !== epoch) {
                mismatchEpoch = epoch;
                onMismatch?.();
              }
              return;
            }
            // Falha ou estado sem lista: mantém o que havia (nada some por erro de rede) e não inventa contador.
            const next = r.result === null ? null : apply(r.result, expected, now());
            emit(next ?? { ...snap, loading: false });
          });
        inflight = { epoch: myEpoch, promise };
        return promise;
      },
      update(fn) {
        if (viewer === null || snap.viewer !== viewer || snap.items === null) return false;
        emit(fn(snap));
        return true;
      },
      reset(v) {
        inflight = null;
        emit(empty(v));
      },
    };
  }

  const network = slot<NetworkNotesSnapshot, NotificationListResult>(emptyNetworkNotes, deps.readNetwork, (r, v, at) =>
    r.kind === "list" ? { viewer: v, items: r.items, unread: r.unread, loadedAt: at, loading: false } : null,
  );
  const messages = slot<MessageNotesSnapshot, MessageNotificationResult>(emptyMessageNotes, deps.readMessages, (r, v, at) =>
    r.kind === "list"
      ? { viewer: v, items: r.items, unreadNotifications: r.unreadNotifications, unreadMessages: r.unreadMessages, loadedAt: at, loading: false }
      : null,
  );

  return {
    /** Vincula a identidade desta aba (id do usuário autenticado, ou null). Trocar zera tudo na hora. */
    bind(next: string | null) {
      const v = next === null ? null : next.toLowerCase();
      if (v === viewer) return;
      viewer = v;
      epoch += 1;
      network.reset(v);
      messages.reset(v);
    },
    viewer: () => viewer,
    setMismatchHandler(fn: (() => void) | null) {
      onMismatch = fn;
    },
    network: {
      getSnapshot: network.getSnapshot,
      subscribe: network.subscribe,
      refresh: network.refresh,
      /** Marca como lidas (todas, ou as indicadas) e atualiza o contador na hora; a próxima leitura confirma. */
      async markRead(ids: string[] | null): Promise<void> {
        const v = viewer;
        if (v === null) return;
        const target = ids === null ? null : new Set(ids);
        network.update((s) => {
          const items = (s.items ?? []).map((n) => (target === null || target.has(n.notificationId) ? { ...n, read: true } : n));
          return { ...s, items, unread: items.filter((n) => !n.read && n.actionable).length };
        });
        await deps.markNetwork(ids, v).catch(() => false);
      },
    },
    messages: {
      getSnapshot: messages.getSnapshot,
      subscribe: messages.subscribe,
      refresh: messages.refresh,
      /** Só a leitura da notificação: as mensagens continuam não lidas. */
      async markRead(connectionIds: string[] | null): Promise<void> {
        const v = viewer;
        if (v === null) return;
        const target = connectionIds === null ? null : new Set(connectionIds);
        messages.update((s) => {
          const items = (s.items ?? []).map((n) => (target === null || target.has(n.connectionId) ? { ...n, read: true } : n));
          return { ...s, items, unreadNotifications: items.filter((n) => !n.read).length };
        });
        await deps.markMessages(connectionIds, v).catch(() => false);
      },
    },
  };
}

export type Central = ReturnType<typeof createCentral>;
