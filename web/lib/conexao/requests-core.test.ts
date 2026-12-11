// CI-03a — regras puras das Solicitações de Conexão e da Central mínima.
// Executar: node --experimental-strip-types --test lib/conexao/requests-core.test.ts (a partir de web/)
//
// As respostas abaixo são FIXTURES de teste (formato da 5424), existem só aqui e nunca chegam à aplicação.
// Apelidos e cartas são marcadores de teste, não pessoas nem participantes reais.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  actionCopy,
  issueFromError,
  notificationHref,
  notificationTitle,
  parseActionResponse,
  parseConnectionList,
  parseNotificationList,
  parseRequestList,
  parseRequestTab,
  parseSendResponse,
  requestStatusLabel,
  sendCopy,
} from "./requests-core.ts";

const ID = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
const AT = "2026-12-11T13:29:34.123456+00:00";
const AT2 = "2026-12-25T13:29:34.123456+00:00";
const card = (extra: Record<string, unknown> = {}) => ({
  card_variant_id: ID(900),
  card_name: "Carta de Teste",
  collector_number: "12",
  collector_total: 100,
  card_set_code: "tst",
  card_set_name: "Coleção de Teste",
  variant_label: null,
  language_code: "pt-BR",
  condition_code: "NM",
  image_path_pt: null,
  image_path_en: null,
  ...extra,
});
const item = (n: number, extra: Record<string, unknown> = {}) => ({
  request_id: ID(n),
  status: "AWAITING",
  created_at: AT,
  expires_at: AT2,
  counterpart_nickname: `Teste ${n}`,
  area: null,
  proximity_band: null,
  card: card(),
  connection_id: null,
  can_accept: false,
  can_refuse: false,
  can_cancel: true,
  ...extra,
});
const sentList = (requests: unknown[]) => ({ status: "OK", box: "SENT", requests, has_more: false, discovery_open: false });
const receivedItem = (n: number, extra: Record<string, unknown> = {}) =>
  item(n, { status: "PENDING", area: { level: "WITHIN_REACH" }, can_accept: true, can_refuse: true, can_cancel: false, ...extra });

test("lista de enviadas: leitura estrita, só os estados do solicitante", () => {
  const r = parseRequestList(sentList([item(1), item(2, { status: "NO_RESPONSE", can_cancel: false })]), "SENT");
  assert.equal(r.kind, "list");
  if (r.kind !== "list") return;
  assert.equal(r.requests.length, 2);
  assert.equal(r.requests[0]?.status, "AWAITING");
  assert.equal(r.discoveryOpen, false);
  // CI03A-D02: o solicitante nunca recebe "REFUSED" — se vier, a resposta inteira é recusada.
  assert.deepEqual(parseRequestList(sentList([item(1, { status: "REFUSED" })]), "SENT"), { kind: "issue", issue: "UNEXPECTED" });
  assert.deepEqual(parseRequestList(sentList([item(1, { status: "PENDING" })]), "SENT"), { kind: "issue", issue: "UNEXPECTED" });
});

test("recusa silenciosa: nenhuma data de resposta nem chave extra passa", () => {
  for (const extra of [{ responded_at: AT }, { requester_id: ID(5) }, { email: "x@example.invalid" }, { entry_id: ID(6) }]) {
    assert.deepEqual(parseRequestList(sentList([{ ...item(1), ...extra }]), "SENT"), { kind: "issue", issue: "UNEXPECTED" }, JSON.stringify(extra));
  }
  // A carta em comum também é estrita (11 campos).
  assert.equal(parseRequestList(sentList([item(1, { card: card({ owner_id: ID(7) }) })]), "SENT").kind, "issue");
  assert.equal(parseRequestList(sentList([item(1, { card: card({ condition_code: "XX" }) })]), "SENT").kind, "issue");
});

test("recebidas: antes do aceite, área só 'dentro do alcance'; enviadas não têm área", () => {
  const ok = parseRequestList({ ...sentList([receivedItem(1)]), box: "RECEIVED" }, "RECEIVED");
  assert.equal(ok.kind, "list");
  if (ok.kind === "list") {
    assert.equal(ok.requests[0]?.withinReach, true);
    assert.equal(ok.requests[0]?.canAccept, true);
  }
  const city = receivedItem(1, { area: { level: "MUNICIPALITY", municipality: "X", uf: "SP" } });
  assert.equal(parseRequestList({ ...sentList([city]), box: "RECEIVED" }, "RECEIVED").kind, "issue");
  assert.equal(parseRequestList(sentList([item(1, { area: { level: "WITHIN_REACH" } })]), "SENT").kind, "issue");
  // Ações coerentes com a caixa.
  assert.equal(parseRequestList(sentList([item(1, { can_accept: true })]), "SENT").kind, "issue");
  assert.equal(parseRequestList({ ...sentList([receivedItem(1, { can_cancel: true })]), box: "RECEIVED" }, "RECEIVED").kind, "issue");
  // Caixa trocada ou item repetido.
  assert.equal(parseRequestList(sentList([item(1)]), "RECEIVED").kind, "issue");
  assert.equal(parseRequestList(sentList([item(1), item(1)]), "SENT").kind, "issue");
});

test("faixa de proximidade: só Recebidas pendentes, valores canônicos", () => {
  const ok = parseRequestList({ ...sentList([receivedItem(1, { proximity_band: "SAME_CITY" })]), box: "RECEIVED" }, "RECEIVED");
  assert.equal(ok.kind, "list");
  if (ok.kind === "list") assert.equal(ok.requests[0]?.proximityBand, "SAME_CITY");
  assert.equal(parseRequestList({ ...sentList([receivedItem(1, { proximity_band: "12 km" })]), box: "RECEIVED" }, "RECEIVED").kind, "issue");
  assert.equal(parseRequestList(sentList([item(1, { proximity_band: "SAME_CITY" })]), "SENT").kind, "issue");
  const accepted = receivedItem(1, { status: "ACCEPTED", area: null, can_accept: false, can_refuse: false, proximity_band: "UP_TO_25" });
  assert.equal(parseRequestList({ ...sentList([accepted]), box: "RECEIVED" }, "RECEIVED").kind, "issue");
});

test("estados sem lista", () => {
  assert.deepEqual(parseRequestList({ status: "NOT_PARTICIPANT" }, "SENT"), { kind: "issue", issue: "NOT_PARTICIPANT" });
  assert.deepEqual(parseRequestList({ status: "SUSPENDED" }, "SENT"), { kind: "issue", issue: "SUSPENDED" });
  assert.deepEqual(parseRequestList({ status: "DISCOVERY_CLOSED" }, "SENT"), { kind: "issue", issue: "UNEXPECTED" });
  assert.equal(issueFromError({ code: "PGRST202" }), "NOT_DEPLOYED");
  assert.equal(issueFromError({ code: "42883" }), "NOT_DEPLOYED");
  assert.equal(issueFromError({ code: "XX000" }), "FAILED");
});

test("envio: cada estado com o formato próprio", () => {
  assert.deepEqual(parseSendResponse({ status: "SENT", request_id: ID(1) }), { status: "SENT", requestId: ID(1), retryAt: null });
  assert.deepEqual(parseSendResponse({ status: "COOLDOWN", retry_at: AT2 }), { status: "COOLDOWN", requestId: null, retryAt: AT2 });
  assert.equal(parseSendResponse({ status: "ALREADY_PENDING" }).status, "ALREADY_PENDING");
  assert.equal(parseSendResponse({ status: "SENT" }).status, "UNEXPECTED");
  assert.equal(parseSendResponse({ status: "ALREADY_PENDING", request_id: ID(1) }).status, "UNEXPECTED");
  assert.equal(parseSendResponse({ status: "REFUSED" }).status, "UNEXPECTED");
  assert.equal(parseSendResponse(null).status, "UNEXPECTED");
  for (const s of ["DAILY_LIMIT", "PENDING_LIMIT", "UNAVAILABLE", "PAIR_UNAVAILABLE", "DISCOVERY_CLOSED", "SUSPENDED", "ALREADY_CONNECTED"] as const) {
    assert.equal(parseSendResponse({ status: s }).status, s);
    assert.ok(sendCopy({ status: s, requestId: null, retryAt: null }).title.length > 0);
  }
  assert.match(sendCopy({ status: "COOLDOWN", requestId: null, retryAt: AT2 }).text, /2026/);
});

test("aceitar, recusar, cancelar: só o estado esperado", () => {
  assert.deepEqual(parseActionResponse({ status: "ACCEPTED", connection_id: ID(3) }, "ACCEPTED"), { status: "ACCEPTED", connectionId: ID(3) });
  assert.equal(parseActionResponse({ status: "ACCEPTED", connection_id: ID(3) }, "REFUSED").status, "UNEXPECTED");
  assert.equal(parseActionResponse({ status: "REFUSED" }, "REFUSED").status, "REFUSED");
  assert.equal(parseActionResponse({ status: "REFUSED" }, "CANCELLED").status, "UNEXPECTED");
  assert.equal(parseActionResponse({ status: "NOT_PENDING" }, "ACCEPTED").status, "NOT_PENDING");
  assert.equal(parseActionResponse({ status: "DISCOVERY_CLOSED" }, "ACCEPTED").status, "DISCOVERY_CLOSED");
  assert.match(actionCopy({ status: "REFUSED", connectionId: null }).text, /não é avisada/);
});

test("Central: N1 e N2, contador coerente, destinos", () => {
  const n1 = { notification_id: ID(10), kind: "REQUEST_RECEIVED", created_at: AT, read: false, actionable: true, request_id: ID(1), connection_id: null, counterpart_nickname: "Teste 1", card: card() };
  const n2 = { notification_id: ID(11), kind: "REQUEST_ACCEPTED", created_at: AT, read: true, actionable: true, request_id: ID(2), connection_id: ID(3), counterpart_nickname: "Teste 2", card: card() };
  const r = parseNotificationList({ status: "OK", unread: 1, items: [n1, n2] });
  assert.equal(r.kind, "list");
  if (r.kind === "list") assert.equal(r.unread, 1);
  assert.equal(parseNotificationList({ status: "OK", unread: 1, items: [{ ...n1, kind: "REQUEST_REFUSED" }] }).kind, "issue");
  assert.equal(parseNotificationList({ status: "OK", unread: 1, items: [{ ...n1, connection_id: ID(4) }] }).kind, "issue");
  assert.equal(parseNotificationList({ status: "OK", unread: 2, items: [n2] }).kind, "issue");
  assert.equal(parseNotificationList({ status: "OK", unread: 0, items: [{ ...n1, text: "x" }] }).kind, "issue");
  assert.equal(notificationHref({ kind: "REQUEST_RECEIVED" }), "/conexao-inteligente/solicitacoes?aba=recebidas");
  assert.equal(notificationHref({ kind: "REQUEST_ACCEPTED" }), "/conexao-inteligente/solicitacoes?aba=conexoes");
  assert.match(notificationTitle({ kind: "REQUEST_ACCEPTED", counterpartNickname: "Teste 2" }), /aceitou/);
});

test("conexões: leitura estrita", () => {
  const ok = parseConnectionList({ status: "OK", connections: [{ connection_id: ID(3), connected_at: AT, counterpart_nickname: "Teste 3", card: card() }], has_more: false });
  assert.equal(ok.kind, "list");
  assert.equal(parseConnectionList({ status: "OK", connections: [{ connection_id: ID(3), connected_at: AT, counterpart_nickname: "Teste 3", card: card(), contact: "x" }], has_more: false }).kind, "issue");
});

test("rótulos e abas", () => {
  assert.equal(requestStatusLabel("SENT", "AWAITING"), "Aguardando resposta");
  assert.equal(requestStatusLabel("SENT", "NO_RESPONSE"), "Sem resposta");
  assert.equal(requestStatusLabel("RECEIVED", "REFUSED"), "Recusada por você");
  assert.equal(parseRequestTab("enviadas"), "enviadas");
  assert.equal(parseRequestTab(["conexoes"]), "conexoes");
  assert.equal(parseRequestTab("qualquer"), "recebidas");
});

test("ações do servidor: só funções da 5424, nada de tabela direta", () => {
  const src = readFileSync(new URL("../../app/conexao-inteligente/solicitacoes/actions.ts", import.meta.url), "utf8");
  for (const fn of ["send_my_connection_request", "accept_my_connection_request", "refuse_my_connection_request",
                    "cancel_my_connection_request", "list_my_network_notifications", "mark_my_network_notifications_read"]) {
    assert.ok(src.includes(`"${fn}"`), fn);
  }
  assert.ok(!/\.from\(/.test(src), "nenhuma leitura direta de tabela");
  assert.ok(!/console\.\w+\([^)]*(entryId|ref|requestId|user)/.test(src), "logs sem identificadores");
});
