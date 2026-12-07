// 5415 — regularização assistida (regras do formulário do suporte).
// Executar: node --experimental-strip-types --test lib/platform/guardian-core.test.ts (a partir de web/)

import assert from "node:assert/strict";
import { test } from "node:test";
import {
  GUARDIAN_ERROR_MESSAGES,
  type GuardianForm,
  guardianErrorMessage,
  guardianFormIssue,
  guardianScopeFor,
  procedureComplete,
  parseGuardianLookup,
  reasonIssue,
} from "./guardian-core.ts";

const ok: GuardianForm = {
  guardianName: "Maria Souza",
  guardianEmail: "Maria@Exemplo.com ",
  relationship: "MOTHER",
  documentVersion: "2026-12",
  confirmedOn: "2026-12-07",
  requestReference: "privacidade#0001",
};

test("escopo pela faixa: menor de 12 = consentimento; 12–16 = vínculo; demais = não se aplica", () => {
  assert.equal(guardianScopeFor("UNDER_12"), "CHILD_CONSENT");
  assert.equal(guardianScopeFor("TEEN_12_16"), "TEEN_LINK");
  for (const b of ["MINOR_17", "ADULT", "UNKNOWN"] as const) assert.equal(guardianScopeFor(b), null);
});

test("formulário: mesmas regras do banco", () => {
  assert.equal(guardianFormIssue(ok, "2026-12-07"), null);
  assert.equal(guardianFormIssue({ ...ok, guardianName: " M " }, "2026-12-07"), "INVALID_GUARDIAN_NAME");
  assert.equal(guardianFormIssue({ ...ok, guardianEmail: "sem-arroba" }, "2026-12-07"), "INVALID_GUARDIAN_EMAIL");
  assert.equal(guardianFormIssue({ ...ok, relationship: "TIO" }, "2026-12-07"), "INVALID_RELATIONSHIP");
  assert.equal(guardianFormIssue({ ...ok, documentVersion: "" }, "2026-12-07"), "INVALID_DOCUMENT_VERSION");
  assert.equal(guardianFormIssue({ ...ok, confirmedOn: "2026-12-08" }, "2026-12-07"), "INVALID_CONFIRMATION_DATE");
  assert.equal(guardianFormIssue({ ...ok, requestReference: "ab" }, "2026-12-07"), "INVALID_REQUEST_REFERENCE");
  assert.equal(reasonIssue("curto"), true);
  assert.equal(reasonIssue("Pedido do responsável por e-mail"), false);
});

test("consulta: forma inesperada vira null; vínculo ausente = null", () => {
  assert.equal(parseGuardianLookup({}), null);
  const l = parseGuardianLookup({
    user_id: "u1",
    username: "ash",
    display_name: "Ash",
    age: { declared: true, birth_year: 2016, birth_month: 3, band: "UNDER_12", source: "SUPPORT" },
    guardian: null,
    history: 0,
    regularization_open: false,
  })!;
  assert.equal(l.age.band, "UNDER_12");
  assert.equal(l.guardian, null);
  assert.equal(l.regularizationOpen, false);
});

test("mensagens: códigos do banco viram frase; regularização fechada explicada", () => {
  assert.match(guardianErrorMessage({ message: "REGULARIZATION_CLOSED" }), /fechada/);
  assert.equal(guardianErrorMessage({ code: "PGRST202" }), GUARDIAN_ERROR_MESSAGES.UNAVAILABLE);
  assert.equal(guardianErrorMessage({ message: "X" }), GUARDIAN_ERROR_MESSAGES.UNKNOWN);
});

test("procedimento: registro só com os três requisitos confirmados", () => {
  assert.equal(procedureComplete({}), false);
  assert.equal(procedureComplete({ informed: true, confirmed: true }), false);
  assert.equal(procedureComplete({ informed: true, confirmed: true, verified: true }), true);
});
