// CI-03b-AUDIT-FIX-01 (achado B) — Central com escopo por identidade.
// Executar: node --experimental-strip-types --test lib/conexao/central-store.test.ts (a partir de web/)
//
// Respostas abaixo são FIXTURES de teste; existem só aqui.

import assert from "node:assert/strict";
import { test } from "node:test";
import {
  type CentralDeps,
  type Scoped,
  createCentral,
  emptyMessageNotes,
  emptyNetworkNotes,
  visibleFor,
  viewerFromAccessToken,
} from "./central-store.ts";
import type { MessageNotificationResult } from "./conversations-core.ts";
import type { NetworkNotification, NotificationListResult } from "./requests-core.ts";

const X = "11111111-1111-4111-8111-111111111111";
const Y = "22222222-2222-4222-8222-222222222222";

function note(id: string, nick: string, read = false): NetworkNotification {
  return {
    notificationId: id, kind: "REQUEST_RECEIVED", createdAt: "2026-12-11T10:00:00Z", read, actionable: true,
    requestId: id, connectionId: null, counterpartNickname: nick,
  } as NetworkNotification;
}
const netList = (nick: string): NotificationListResult => ({ kind: "list", unread: 2, items: [note("a" + nick, nick), note("b" + nick, nick)] });
const msgList = (nick: string): MessageNotificationResult => ({
  kind: "list", unreadNotifications: 1, unreadMessages: 3,
  items: [{ connectionId: "c-" + nick, latestAt: "2026-12-11T10:00:00Z", read: false, unreadMessages: 3, counterpartNickname: nick }],
});

function deferred<T>() {
  let resolve!: (v: T) => void;
  const promise = new Promise<T>((r) => (resolve = r));
  return { promise, resolve };
}

/** Servidor simulado: a sessão do navegador é `session`; cada leitura devolve os dados DESSA sessão, etiquetados. */
function fakeServer() {
  const state = { session: X as string | null, reads: 0, marks: [] as { kind: string; ids: string[] | null; expected: string }[] };
  const data = (v: string | null) => (v === X ? "Ana" : v === Y ? "Bia" : "");
  const deps: CentralDeps = {
    readNetwork: async () => {
      state.reads += 1;
      return { viewer: state.session, result: state.session ? netList(data(state.session)) : null };
    },
    readMessages: async () => {
      state.reads += 1;
      return { viewer: state.session, result: state.session ? msgList(data(state.session)) : null };
    },
    markNetwork: async (ids, expected) => {
      state.marks.push({ kind: "net", ids, expected });
      return state.session === expected;
    },
    markMessages: async (ids, expected) => {
      state.marks.push({ kind: "msg", ids, expected });
      return state.session === expected;
    },
  };
  return { state, deps };
}

test("5. troca de conta: nada da conta anterior é exibido nem fica no estado", async () => {
  const { state, deps } = fakeServer();
  const c = createCentral(deps);
  c.bind(X);
  await Promise.all([c.network.refresh(), c.messages.refresh()]);
  assert.equal(c.network.getSnapshot().items?.[0]?.counterpartNickname, "Ana");
  assert.equal(c.messages.getSnapshot().items?.[0]?.counterpartNickname, "Ana");

  // Outra conta entra no mesmo navegador: o primeiro render da conta nova já não vê nada da anterior…
  state.session = Y;
  assert.deepEqual(visibleFor(c.network.getSnapshot(), Y, emptyNetworkNotes(null)), emptyNetworkNotes(null));
  assert.deepEqual(visibleFor(c.messages.getSnapshot(), Y, emptyMessageNotes(null)), emptyMessageNotes(null));
  // …e o vínculo zera as duas seções (N1/N2 e N3) na hora.
  c.bind(Y);
  assert.deepEqual(c.network.getSnapshot(), emptyNetworkNotes(Y));
  assert.deepEqual(c.messages.getSnapshot(), emptyMessageNotes(Y));
  await Promise.all([c.network.refresh(), c.messages.refresh()]);
  assert.equal(c.network.getSnapshot().items?.[0]?.counterpartNickname, "Bia");
  assert.equal(c.messages.getSnapshot().items?.[0]?.counterpartNickname, "Bia");
  assert.ok(!JSON.stringify([c.network.getSnapshot(), c.messages.getSnapshot()]).includes("Ana"));

  // Sair: tudo vazio e nenhuma leitura.
  const before = state.reads;
  c.bind(null);
  await c.network.refresh({ force: true });
  assert.equal(state.reads, before);
  assert.deepEqual(c.network.getSnapshot(), emptyNetworkNotes(null));
  assert.deepEqual(c.messages.getSnapshot(), emptyMessageNotes(null));
});

test("6. resposta assíncrona antiga não repovoa o estado da conta nova", async () => {
  const pendingNet = deferred<Scoped<NotificationListResult>>();
  const pendingMsg = deferred<Scoped<MessageNotificationResult>>();
  let calls = 0;
  const c = createCentral({
    readNetwork: () => (++calls === 1 ? pendingNet.promise : Promise.resolve({ viewer: Y, result: netList("Bia") })),
    readMessages: () => (calls <= 1 ? pendingMsg.promise : Promise.resolve({ viewer: Y, result: msgList("Bia") })),
    markNetwork: async () => true,
    markMessages: async () => true,
  });
  c.bind(X);
  const oldNet = c.network.refresh();
  const oldMsg = c.messages.refresh();
  c.bind(Y); // troca durante as leituras
  // A conta nova não reaproveita a leitura em voo da anterior.
  const fresh = c.network.refresh();
  assert.notEqual(fresh, oldNet);
  await fresh;
  // Agora chegam as respostas antigas (de X): descartadas.
  pendingNet.resolve({ viewer: X, result: netList("Ana") });
  pendingMsg.resolve({ viewer: X, result: msgList("Ana") });
  await Promise.all([oldNet, oldMsg]);
  assert.equal(c.network.getSnapshot().viewer, Y);
  assert.equal(c.network.getSnapshot().items?.[0]?.counterpartNickname, "Bia");
  assert.deepEqual(c.messages.getSnapshot(), emptyMessageNotes(Y));
  assert.ok(!JSON.stringify([c.network.getSnapshot(), c.messages.getSnapshot()]).includes("Ana"));
});

test("6b. sessão trocada fora da aba: resposta de outra identidade é descartada e a aba se atualiza uma vez", async () => {
  const { state, deps } = fakeServer();
  const c = createCentral(deps);
  let refreshed = 0;
  c.setMismatchHandler(() => (refreshed += 1));
  c.bind(X);
  await c.network.refresh();
  state.session = Y; // login de outra conta em outra aba
  await c.network.refresh({ force: true });
  await c.messages.refresh({ force: true });
  assert.deepEqual(c.network.getSnapshot(), emptyNetworkNotes(X));
  assert.deepEqual(c.messages.getSnapshot(), emptyMessageNotes(X));
  assert.equal(refreshed, 1);
  // Sessão encerrada no servidor: idem (nada exibido).
  state.session = null;
  c.bind(Y);
  c.bind(X);
  await c.network.refresh({ force: true });
  assert.deepEqual(c.network.getSnapshot(), emptyNetworkNotes(X));
  assert.equal(refreshed, 2);
});

test("6c. marcar como lida leva a identidade esperada; o servidor recusa outra sessão", async () => {
  const { state, deps } = fakeServer();
  const c = createCentral(deps);
  c.bind(X);
  await Promise.all([c.network.refresh(), c.messages.refresh()]);
  state.session = Y;
  await c.network.markRead(null);
  await c.messages.markRead(null);
  assert.deepEqual(state.marks.map((m) => m.expected), [X, X]);
  assert.equal(await deps.markNetwork(null, X), false); // sessão Y ≠ X: recusado
  c.bind(null);
  await c.network.markRead(null);
  assert.equal(state.marks.length, 3); // sem identidade: nenhuma chamada nova
});

test("7. regressão N1/N2 e N3: TTL, falha preserva, otimista, contadores separados", async () => {
  let t = 1_000;
  let fail = false;
  let reads = 0;
  const c = createCentral({
    now: () => t,
    readNetwork: async () => {
      reads += 1;
      if (fail) throw new Error("rede");
      return { viewer: X, result: netList("Ana") };
    },
    readMessages: async () => {
      reads += 1;
      return { viewer: X, result: fail ? { kind: "issue", issue: "FAILED" } as MessageNotificationResult : msgList("Ana") };
    },
    markNetwork: async () => true,
    markMessages: async () => true,
  });
  c.bind(X);
  await c.network.refresh();
  await c.network.refresh(); // dentro do TTL: sem leitura
  assert.equal(reads, 1);
  t += 31_000;
  await c.network.refresh();
  assert.equal(reads, 2);
  await c.network.refresh({ force: true });
  assert.equal(reads, 3);
  fail = true;
  await c.network.refresh({ force: true });
  assert.equal(c.network.getSnapshot().items?.length, 2); // falha: nada some
  assert.equal(c.network.getSnapshot().loading, false);
  fail = false;
  await c.network.markRead(["aAna"]);
  assert.equal(c.network.getSnapshot().unread, 1); // N1/N2: só as acionáveis não lidas
  await c.messages.refresh();
  await c.messages.markRead(null);
  assert.equal(c.messages.getSnapshot().unreadNotifications, 0);
  assert.equal(c.messages.getSnapshot().unreadMessages, 3); // N3: ler a notificação não lê as mensagens
  fail = true;
  await c.messages.refresh({ force: true });
  assert.equal(c.messages.getSnapshot().items?.length, 1); // estado sem lista: mantém o que havia
});

test("etiqueta: sub do JWT da sessão, só uuid", () => {
  const enc = (o: unknown) => Buffer.from(JSON.stringify(o)).toString("base64url");
  assert.equal(viewerFromAccessToken(`h.${enc({ sub: X.toUpperCase(), role: "authenticated" })}.s`), X);
  assert.equal(viewerFromAccessToken(`h.${enc({ sub: "não-uuid" })}.s`), null);
  assert.equal(viewerFromAccessToken("lixo"), null);
  assert.equal(viewerFromAccessToken("a.%%%.b"), null);
  assert.equal(viewerFromAccessToken(null), null);
});
