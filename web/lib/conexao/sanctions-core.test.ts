// CI-03c-2b — regras puras das decisões, recursos e retorno.
// Executar: node --experimental-strip-types --test lib/conexao/sanctions-core.test.ts (a partir de web/)
//
// As respostas abaixo são FIXTURES de teste (formato da 5428), existem só aqui.

import assert from "node:assert/strict";
import { test } from "node:test";
import {
  DECISION_KINDS,
  framing,
  rulesFor,
  DECISION_KIND_EFFECT,
  SCOPE_NOTE,
  appealOpen,
  availableKinds,
  memberActionCopy,
  moderatorActionCopy,
  parseDecisionOptions,
  parseMyDecisions,
  parseReviews,
  restrictionBanner,
  returnOpen,
  validRationale,
  validStatement,
} from "./sanctions-core.ts";

const D = "11111111-1111-4111-8111-111111111111";
const N = "22222222-2222-4222-8222-222222222222";
const decision = {
  decision_id: D, kind: "SUSPENSION_30", effective_kind: "SUSPENSION_7", category: "HARASSMENT",
  rule: { code: "HARASSMENT_THREAT", version: "2026-12", title: "Assédio, ameaça ou discriminação", terms_ref: "§10.1 (c)", summary: "x" },
  public_rationale: "Fundamentação comunicada suficientemente longa para o teste.", decided_at: "2027-01-01T00:00:00Z", starts_at: "2027-01-01T00:00:00Z",
  ends_at: "2027-01-08T00:00:00Z", state: "IN_EFFECT", appeal_deadline: "2027-01-16T00:00:00Z", can_appeal: false,
  appeal: { status: "REDUCED", filed_at: "2027-01-02T00:00:00Z", reviewed_at: "2027-01-03T00:00:00Z", reduced_to: "SUSPENSION_7", public_rationale: "ok" },
  return_available_from: null, return: null,
};

test("decisões do titular: forma estrita; identidades, caso e evidências recusados", () => {
  const ok = parseMyDecisions({ status: "OK", unread: 1, notices: [{ notice_id: N, kind: "APPEAL_RESULT", decision_id: D, created_at: "x", read: false }], decisions: [decision] });
  assert.equal(ok.kind, "list");
  if (ok.kind === "list") {
    assert.equal(ok.decisions[0]!.effectiveKind, "SUSPENSION_7");
    assert.equal(ok.decisions[0]!.appeal!.reducedTo, "SUSPENSION_7");
    assert.equal(ok.decisions[0]!.rule!.termsRef, "§10.1 (c)");
    assert.equal(ok.unread, 1);
    assert.equal(ok.decisions[0]!.rationale, "Fundamentação comunicada suficientemente longa para o teste.");
    assert.equal(ok.decisions[0]!.appeal!.reviewRationale, "ok");
  }
  // AUDIT-CORRECTION-01 (A3): a fundamentação interna, o reenquadramento e a revisão interna nunca chegam ao colecionador.
  assert.equal(parseMyDecisions({ status: "OK", unread: 0, notices: [], decisions: [{ ...decision, appeal: { ...decision.appeal, review_rationale: "x" } }] }).kind, "issue");
  for (const leak of ["case_id", "decided_by", "reporter_alias", "subject_id", "evidence", "rationale", "reclassification", "case_categories"]) {
    assert.equal(parseMyDecisions({ status: "OK", unread: 0, notices: [], decisions: [{ ...decision, [leak]: "x" }] }).kind, "issue", leak);
  }
  assert.equal(parseMyDecisions({ status: "OK", unread: 0, notices: [], decisions: [{ ...decision, kind: "BAN" }] }).kind, "issue");
  assert.equal(parseMyDecisions(null).kind, "issue");
});

test("recurso e retorno: o botão só aparece no prazo; o banco decide", () => {
  const now = new Date("2027-01-10T00:00:00Z");
  assert.equal(appealOpen({ canAppeal: true, appealDeadline: "2027-01-16T00:00:00Z" }, now), true);
  assert.equal(appealOpen({ canAppeal: true, appealDeadline: "2027-01-09T00:00:00Z" }, now), false);
  assert.equal(appealOpen({ canAppeal: false, appealDeadline: "2027-01-16T00:00:00Z" }, now), false);
  assert.equal(returnOpen({ returnAvailableFrom: "2027-01-01T00:00:00Z", returnRequest: null }, now), true);
  assert.equal(returnOpen({ returnAvailableFrom: "2028-01-01T00:00:00Z", returnRequest: null }, now), false);
  assert.equal(returnOpen({ returnAvailableFrom: "2027-01-01T00:00:00Z", returnRequest: { status: "PENDING", filedAt: "", reviewedAt: null, reviewRationale: null } }, now), false);
  assert.equal(validStatement("curto"), false);
  assert.equal(validStatement("x".repeat(20)), true);
  assert.equal(validRationale("x".repeat(29)), false);
  assert.equal(validRationale("x".repeat(30)), true);
});

test("textos: escopo só da Rede, sem promessa indevida; faixa de restrição", () => {
  assert.match(SCOPE_NOTE, /não afetam sua conta, seu acervo, suas coleções nem a Pokédex/);
  for (const k of DECISION_KINDS) assert.ok(DECISION_KIND_EFFECT[k].length > 20);
  assert.match(DECISION_KIND_EFFECT.TERMINATION, /nada anterior é restaurado/);
  assert.match(memberActionCopy("FILED").text, /continua valendo/);
  assert.equal(memberActionCopy("DEADLINE_PASSED").tone, "warning");
  const fmt = (s: string) => s.slice(0, 10);
  assert.equal(restrictionBanner(null, fmt), null);
  assert.match(restrictionBanner({ kind: "SUSPENSION", endsAt: "2027-01-08T00:00:00Z" }, fmt)!, /até 2027-01-08.*ler suas conversas/);
  assert.match(restrictionBanner({ kind: "TERMINATION", endsAt: null }, fmt)!, /encerrada/);
  assert.match(moderatorActionCopy("NO_REVIEWER"), /revisor independente/);
});

test("moderador: medidas disponíveis refletem revisor, gravidade, evidência e cadeia", () => {
  const base = { canDecide: true, reviewerAvailable: true, categories: ["HARASSMENT"] as const, evidenceConsulted: true, precautionInCase: false, precautionRecent: false };
  const all = availableKinds({ ...base, categories: [...base.categories] });
  for (const k of DECISION_KINDS) assert.equal(all[k], null, k);
  const noRev = availableKinds({ ...base, categories: [...base.categories], reviewerAvailable: false });
  assert.equal(noRev.WARNING, null);
  for (const k of ["SUSPENSION_7", "SUSPENSION_30", "TERMINATION", "PRECAUTION"] as const) assert.match(noRev[k]!, /revisor independente/);
  assert.match(availableKinds({ ...base, categories: ["SPAM"] }).PRECAUTION!, /assédio/);
  assert.match(availableKinds({ ...base, categories: [...base.categories], evidenceConsulted: false }).PRECAUTION!, /evidência/);
  assert.match(availableKinds({ ...base, categories: [...base.categories], precautionRecent: true }).PRECAUTION!, /30 dias/);
  assert.match(availableKinds({ ...base, categories: [...base.categories], canDecide: false }).WARNING!, /apuração/);
});

test("opções e fila de revisão: sem identidades de pessoas", () => {
  const opt = { status: "OK", case_status: "IN_REVIEW", can_decide: true, reviewer_available: true, categories: ["FRAUD"], evidence_consulted: true,
    precaution_in_case: false, precaution_recent: false, subject_restricted: false, rules: [decision.rule], decisions: [], history: { WARNING: 1 } };
  const r = parseDecisionOptions(opt);
  assert.equal(r.kind, "ok");
  if (r.kind === "ok") assert.equal(r.options.history.WARNING, 1);
  assert.equal(parseDecisionOptions({ ...opt, reported_id: D }).kind, "issue");
  assert.deepEqual(parseDecisionOptions({ status: "NOT_FOUND" }), { kind: "issue", status: "NOT_FOUND" });
  const item = { type: "APPEAL", appeal_id: N, decision_id: D, case_id: D, kind: "SUSPENSION_7", category: "SPAM", rule: decision.rule,
    rationale: "r", decided_at: "x", starts_at: "x", ends_at: null, statement: "s", filed_at: "x", due_by: "y" };
  assert.equal(parseReviews({ status: "OK", items: [item] }).kind, "list");
  assert.equal(parseReviews({ status: "OK", items: [{ ...item, subject_id: D }] }).kind, "issue");
  assert.equal(parseReviews({ status: "OK", items: [{ ...item, decided_by: D }] }).kind, "issue");
  assert.deepEqual(parseReviews({ status: "NOT_REVIEWER" }), { kind: "issue", status: "NOT_REVIEWER" });
});

test("A1: vínculo categoria → regra → denúncias do caso; reenquadramento só fora das denúncias e nunca na cautelar", () => {
  const rules = [
    { code: "HARASSMENT_THREAT", version: "2026-12", title: "t", termsRef: "§10.1 (c)", summary: null, categories: ["HARASSMENT", "OFFENSIVE"] as const },
    { code: "SPAM_COMMERCIAL", version: "2026-12", title: "t", termsRef: "§10.1 (d)", summary: null, categories: ["SPAM", "OTHER"] as const },
  ].map((r) => ({ ...r, categories: [...r.categories] }));
  const o = { categories: ["HARASSMENT" as const], rules };
  assert.deepEqual(framing(o, "WARNING", "HARASSMENT", "HARASSMENT_THREAT"), { ok: true, needsReclassification: false, problem: null });
  assert.equal(framing(o, "WARNING", "HARASSMENT", "SPAM_COMMERCIAL").ok, false);
  assert.deepEqual(framing(o, "WARNING", "OFFENSIVE", "HARASSMENT_THREAT"), { ok: true, needsReclassification: true, problem: null });
  assert.equal(framing(o, "PRECAUTION", "OFFENSIVE", "HARASSMENT_THREAT").ok, false);
  assert.deepEqual(rulesFor(rules, "SPAM").map((r) => r.code), ["SPAM_COMMERCIAL"]);
});

test("A3: recusa do texto comunicado vira orientação sem ecoar o texto", () => {
  assert.match(moderatorActionCopy("PUBLIC_TEXT_REJECTED:REPORTER_IDENTITY"), /menciona quem denunciou/);
  assert.match(moderatorActionCopy("PUBLIC_TEXT_REJECTED:PROTECTED_CONTENT"), /reproduz trecho \(12 caracteres ou mais\)/);
  assert.match(moderatorActionCopy("PUBLIC_TEXT_REJECTED:VERIFICATION_LIMIT"), /limite de verificação/);
  // A resposta ao moderador nunca ecoa o texto recusado nem trechos protegidos.
  assert.doesNotMatch(moderatorActionCopy("PUBLIC_TEXT_REJECTED:PROTECTED_CONTENT"), /informa/);
  assert.match(moderatorActionCopy("PUBLIC_TEXT_REJECTED:IDENTIFIER"), /ids, e-mails, telefones/);
  assert.match(moderatorActionCopy("CATEGORY_NOT_IN_CASE"), /reenquadramento/);
  assert.match(moderatorActionCopy("RULE_CATEGORY_MISMATCH"), /não enquadra/);
});
