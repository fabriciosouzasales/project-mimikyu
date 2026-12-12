// CI-03c-2a — regras puras das denúncias e da moderação.
// Executar: node --experimental-strip-types --test lib/conexao/reporting-core.test.ts (a partir de web/)
//
// As respostas abaixo são FIXTURES de teste (formato da 5427), existem só aqui.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  CATEGORY_LABEL,
  REPORT_CATEGORIES,
  REPORT_NOTICE,
  parseCaseList,
  parseModerationRole,
  parseMyReports,
  parseReport,
  reportResultCopy,
  validJustification,
  validateDetails,
} from "./reporting-core.ts";

const ID = "44444444-4444-4444-8444-444444444444";

test("seis categorias aprovadas, com rótulos", () => {
  assert.deepEqual([...REPORT_CATEGORIES], ["HARASSMENT", "FRAUD", "OFFENSIVE", "SPAM", "PERSONAL_DATA", "OTHER"]);
  assert.equal(CATEGORY_LABEL.FRAUD, "Fraude, golpe ou tentativa de fraude");
});

test("denúncia: resposta estrita; qualquer chave extra (ex.: id de usuário) é rejeitada", () => {
  assert.deepEqual(parseReport({ status: "RECEIVED", report_id: ID }), { status: "RECEIVED", reportId: ID });
  assert.equal(parseReport({ status: "RECEIVED", report_id: ID, reported_id: ID }).status, "UNEXPECTED");
  for (const s of ["NOT_FOUND", "LIMIT", "INVALID"]) assert.equal(parseReport({ status: s }).status, s);
  assert.equal(parseReport({ status: "BLOCKED" }).status, "UNEXPECTED");
  assert.equal(validateDetails("x".repeat(500)), "OK");
  assert.equal(validateDetails("x".repeat(501)), "TOO_LONG");
});

test("minhas denúncias: só andamento; sem identidade nem medidas", () => {
  const ok = parseMyReports({ status: "OK", has_more: false, reports: [
    { report_id: ID, target: "MESSAGE", category: "SPAM", status: "IN_REVIEW", created_at: "2026-12-13T10:00:00Z", updated_at: "2026-12-13T11:00:00Z" },
  ] });
  assert.equal(ok.kind, "list");
  assert.equal(parseMyReports({ status: "OK", has_more: false, reports: [
    { report_id: ID, target: "MESSAGE", category: "SPAM", status: "IN_REVIEW", created_at: "x", updated_at: "x", nickname: "Ana" },
  ] }).kind, "issue");
  assert.equal(parseMyReports({ status: "OK", has_more: false, reports: [
    { report_id: ID, target: "MESSAGE", category: "SPAM", status: "SUSPENDED", created_at: "x", updated_at: "x" },
  ] }).kind, "issue");
});

test("fila de moderação: recusa campos com identidade ou texto", () => {
  const row = { case_id: ID, status: "OPEN", priority: "HIGH", categories: ["FRAUD"], reports: 2, independent_reporters: 2, created_at: "x", last_report_at: "x" };
  assert.equal(parseCaseList({ status: "OK", has_more: false, cases: [row] }).kind, "list");
  assert.equal(parseCaseList({ status: "OK", has_more: false, cases: [{ ...row, reported_id: ID }] }).kind, "issue");
  assert.equal(parseCaseList({ status: "OK", has_more: false, cases: [{ ...row, details: "texto" }] }).kind, "issue");
  assert.equal(parseCaseList({ status: "NOT_MODERATOR" }).kind, "denied");
  assert.ok(validJustification("motivo suficiente") && !validJustification("curto") && !validJustification("x".repeat(501)));
});

test("textos: não prometem anonimato absoluto nem resposta imediata; interface sem ids de usuário", () => {
  const all = REPORT_NOTICE.join(" ");
  assert.match(all, /pode deduzir/);
  assert.match(all, /não é imediata/);
  assert.match(all, /não bloqueia/);
  assert.equal(reportResultCopy({ status: "RECEIVED", reportId: ID }).title, "Denúncia recebida");
  for (const f of ["components/conexao/report-action.tsx", "components/configuracoes/my-reports-section.tsx", "components/usuarios/moderation-queue.tsx",
                   "app/conexao-inteligente/denuncias/actions.ts", "app/usuarios/moderacao/actions.ts"]) {
    const src = readFileSync(new URL(`../../${f}`, import.meta.url), "utf-8");
    assert.ok(!/reporter_id|reported_id|user_id|userId/.test(src), f);
  }
});

test("papel de moderação: só true explícito; identificar e revisar exigem ser moderador", () => {
  assert.deepEqual(parseModerationRole({ is_moderator: true, can_identify_reporters: true }), { isModerator: true, canIdentify: true, canReview: false });
  assert.deepEqual(parseModerationRole({ is_moderator: true, can_review_appeals: true }), { isModerator: true, canIdentify: false, canReview: true });
  assert.deepEqual(parseModerationRole({ is_moderator: false, can_identify_reporters: true, can_review_appeals: true }), { isModerator: false, canIdentify: false, canReview: false });
  assert.deepEqual(parseModerationRole({ is_moderator: "true" }), { isModerator: false, canIdentify: false, canReview: false });
  assert.deepEqual(parseModerationRole(null), { isModerator: false, canIdentify: false, canReview: false });
  assert.deepEqual(parseModerationRole([true]), { isModerator: false, canIdentify: false, canReview: false });
});
