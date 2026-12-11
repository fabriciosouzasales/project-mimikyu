// CI-03b — regras puras das Conversas e da Central N3.
// Executar: node --experimental-strip-types --test lib/conexao/conversations-core.test.ts (a partir de web/)
//
// As respostas abaixo são FIXTURES de teste (formato da 5425), existem só aqui e nunca chegam à aplicação.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  PRIVACY_NOTICE,
  messageNotificationTitle,
  parseConversationList,
  parseMessageNotifications,
  parseMessagePage,
  parseSendMessage,
  sendCopy,
  stateCopy,
  validateMessageBody,
} from "./conversations-core.ts";

const ID = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
const AT = "2026-12-11T13:29:34.123456+00:00";
const card = {
  card_variant_id: ID(900), card_name: "Carta de Teste", collector_number: "12", collector_total: 100, card_set_code: "tst",
  card_set_name: "Coleção de Teste", variant_label: null, language_code: "pt-BR", condition_code: "NM", image_path_pt: null, image_path_en: null,
};
const summary = (extra: Record<string, unknown> = {}) => ({
  connection_id: ID(1), state: "ACTIVE", can_send: false, counterpart_nickname: "Teste 1", card, last_message_at: AT,
  unread_count: 2, read_only_until: null, ...extra,
});
const header = (extra: Record<string, unknown> = {}) => ({
  connection_id: ID(1), state: "ACTIVE", can_send: true, counterpart_nickname: "Teste 1", card, read_only_until: null, ...extra,
});
const msg = (n: number, extra: Record<string, unknown> = {}) => ({ message_id: ID(n), mine: n % 2 === 0, body: `Olá ${n}`, created_at: AT, ...extra });

test("texto da mensagem: 1..1000, não vazio, sem controle", () => {
  assert.equal(validateMessageBody("Olá"), "OK");
  assert.equal(validateMessageBody("linha 1\nlinha 2\tok"), "OK");
  assert.equal(validateMessageBody("   "), "EMPTY");
  assert.equal(validateMessageBody("x".repeat(1000)), "OK");
  assert.equal(validateMessageBody("x".repeat(1001)), "TOO_LONG");
  assert.equal(validateMessageBody("sino\u0007"), "CONTROL");
});

test("lista de conversas: estrita e SEM conteúdo", () => {
  const ok = parseConversationList({ status: "OK", conversations: [summary()], has_more: false, can_send_any: false });
  assert.equal(ok.kind, "list");
  for (const extra of [{ preview: "Olá" }, { body: "x" }, { other_id: ID(5) }]) {
    assert.equal(parseConversationList({ status: "OK", conversations: [{ ...summary(), ...extra }], has_more: false, can_send_any: false }).kind, "issue", JSON.stringify(extra));
  }
  // Envio só em ACTIVE; encerrada sempre com prazo de leitura.
  assert.equal(parseConversationList({ status: "OK", conversations: [summary({ state: "PAUSED", can_send: true })], has_more: false, can_send_any: true }).kind, "issue");
  assert.equal(parseConversationList({ status: "OK", conversations: [summary({ state: "CLOSED" })], has_more: false, can_send_any: false }).kind, "issue");
  assert.equal(parseConversationList({ status: "OK", conversations: [summary({ state: "CLOSED", read_only_until: AT })], has_more: false, can_send_any: false }).kind, "list");
  assert.deepEqual(parseConversationList({ status: "NOT_PARTICIPANT" }), { kind: "issue", issue: "NOT_PARTICIPANT" });
});

test("histórico: chaves exatas, estados, encerrada e não encontrada", () => {
  const r = parseMessagePage({ status: "OK", conversation: header(), messages: [msg(2), msg(1)], has_more: true });
  assert.equal(r.kind, "page");
  if (r.kind === "page") {
    assert.equal(r.messages.length, 2);
    assert.equal(r.hasMore, true);
  }
  assert.equal(parseMessagePage({ status: "OK", conversation: header(), messages: [msg(1, { author_id: ID(9) })], has_more: false }).kind, "issue");
  assert.equal(parseMessagePage({ status: "OK", conversation: header(), messages: [msg(1, { body: "x".repeat(1001) })], has_more: false }).kind, "issue");
  assert.equal(parseMessagePage({ status: "OK", conversation: header({ email: "x" }), messages: [], has_more: false }).kind, "issue");
  assert.deepEqual(parseMessagePage({ status: "CLOSED" }), { kind: "closed" });
  assert.deepEqual(parseMessagePage({ status: "NOT_FOUND" }), { kind: "not-found" });
});

test("N3: uma por conversa, sem conteúdo, contadores separados", () => {
  const n = { connection_id: ID(1), kind: "MESSAGE_RECEIVED", latest_at: AT, read: false, unread_messages: 3, counterpart_nickname: "Teste 1" };
  const ok = parseMessageNotifications({ status: "OK", unread_notifications: 1, unread_messages: 3, items: [n] });
  assert.equal(ok.kind, "list");
  if (ok.kind === "list") {
    assert.equal(ok.unreadNotifications, 1);
    assert.equal(ok.unreadMessages, 3);
  }
  // Lida a notificação, as mensagens continuam não lidas.
  assert.equal(parseMessageNotifications({ status: "OK", unread_notifications: 0, unread_messages: 3, items: [{ ...n, read: true }] }).kind, "list");
  assert.equal(parseMessageNotifications({ status: "OK", unread_notifications: 1, unread_messages: 3, items: [{ ...n, body: "Olá" }] }).kind, "issue");
  assert.equal(parseMessageNotifications({ status: "OK", unread_notifications: 2, unread_messages: 3, items: [n] }).kind, "issue");
  assert.match(messageNotificationTitle({ counterpartNickname: "Teste 1", unreadMessages: 3 }), /3 novas mensagens/);
});

test("envio: formatos e textos", () => {
  assert.deepEqual(parseSendMessage({ status: "SENT", message_id: ID(1), created_at: AT }), { status: "SENT", messageId: ID(1), createdAt: AT });
  assert.equal(parseSendMessage({ status: "SENT" }).status, "UNEXPECTED");
  for (const s of ["PAUSED", "HOURLY_LIMIT", "MINUTE_LIMIT", "DISCOVERY_CLOSED", "CONVERSATIONS_CLOSED", "UNAVAILABLE", "INVALID_MESSAGE"] as const) {
    assert.equal(parseSendMessage({ status: s }).status, s);
    assert.ok(sendCopy({ status: s, messageId: null, createdAt: null })?.title);
  }
  assert.equal(stateCopy("PAUSED", null)?.title, "Conversa em pausa");
  assert.match(stateCopy("CLOSED", AT)?.text ?? "", /até/);
  assert.equal(PRIVACY_NOTICE, "Não compartilhe dados pessoais além do necessário.");
});

test("ações do servidor: só funções da 5425, sem tabela direta e sem conteúdo nos logs", () => {
  const src = readFileSync(new URL("../../app/conexao-inteligente/conversas/actions.ts", import.meta.url), "utf8");
  for (const fn of ["send_my_message", "list_my_messages", "mark_my_conversation_read", "hide_my_conversation", "list_my_message_notifications",
                    "mark_my_message_notifications_read", "list_my_conversations"]) {
    assert.ok(src.includes(`"${fn}"`), fn);
  }
  assert.ok(!/\.from\(/.test(src));
  assert.ok(!/console\.\w+\([^)]*(body|connectionId|clientKey)/.test(src));
});
