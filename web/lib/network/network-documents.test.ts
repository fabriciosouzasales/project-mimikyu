// CI-01B-3b — documentos de adesão e ações da participação.
// Executar: node --experimental-strip-types --test lib/network/network-documents.test.ts (a partir de web/)

import assert from "node:assert/strict";
import { test } from "node:test";
import { NETWORK_ERROR_CODES, type NetworkStatus } from "./network-core.ts";
import {
  APPROVED_DOCUMENT_VERSIONS,
  type ApprovedDocuments,
  NETWORK_DOCUMENTS,
  PRELIMINARY_DOCUMENT_VERSION,
  actionErrorMessage,
  activationBlock,
  documentRows,
  grantableVersion,
  participationActions,
  wishlistAuthorization,
} from "./network-documents.ts";

type S = Pick<NetworkStatus, "documents" | "consents" | "eligible">;
const none: S = { documents: {}, consents: {}, eligible: false };
const PUBLISHED = { TERMS_OF_USE: "2027-01", PRIVACY_POLICY: "2027-01", AGE_DECLARATION: "2027-01" } as const;
const APPROVED: ApprovedDocuments = {
  TERMS_OF_USE: { "2027-01": "/legal/termos-rede/2027-01" },
  PRIVACY_POLICY: { "2027-01": "/legal/privacidade/2027-01" },
  AGE_DECLARATION: { "2027-01": "/legal/maioridade/2027-01" },
};
const consent = (version: string, current = true) => ({ version, grantedAt: "2027-01-10T12:00:00Z", current });

test("registro do site (CI-01B-3b + CI-OPEN-02): versões aprovadas, com o endereço da página pública", () => {
  assert.deepEqual(APPROVED_DOCUMENT_VERSIONS, {
    TERMS_OF_USE: { "2026-12": "/legal/rede/termos/2026-12", "2026-12.2": "/legal/rede/termos/2026-12.2" },
    PRIVACY_POLICY: { "2026-12": "/legal/privacidade/2026-12", "2026-12.2": "/legal/privacidade/2026-12.2" },
    AGE_DECLARATION: { "2026-12": "/legal/rede/maioridade/2026-12" },
    WISHLIST_MATCHING: { "2026-12": "/legal/rede/lista-de-desejos/2026-12" },
  });
  // a outra metade da trava: sem versão publicada no banco, nada é registrável
  assert.ok(documentRows({ documents: {}, consents: {} }).every((r) => r.state === "in_review"));
});

test("três atos distintos, na ordem Termos (aceite), Política (ciência), Declaração", () => {
  const rows = documentRows(none);
  assert.deepEqual(rows.map((r) => [r.purpose, r.act]), [
    ["TERMS_OF_USE", "ACCEPT"],
    ["PRIVACY_POLICY", "ACKNOWLEDGE"],
    ["AGE_DECLARATION", "DECLARE"],
  ]);
  assert.equal(new Set(Object.values(NETWORK_DOCUMENTS).map((d) => d.actionLabel)).size, 3);
  assert.equal(NETWORK_DOCUMENTS.AGE_DECLARATION.statement, "Declaro que tenho 18 anos ou mais.");
});

test("estado atual: nada publicado → em revisão, versão preliminar visível, nada registrável", () => {
  for (const r of documentRows(none)) {
    assert.equal(r.state, "in_review");
    assert.equal(r.version, PRELIMINARY_DOCUMENT_VERSION);
    assert.match(r.versionLabel, /2026-12/);
    assert.equal(r.href, null);
    assert.equal(grantableVersion(none, r.purpose), null);
  }
  assert.equal(activationBlock(none), "DOCUMENTS_IN_REVIEW");
});

test("trava dupla: publicado no banco mas sem texto aprovado no site continua bloqueado", () => {
  const s: S = { documents: { ...PUBLISHED }, consents: {}, eligible: false };
  assert.ok(documentRows(s).every((r) => r.state === "in_review"));
  assert.equal(grantableVersion(s, "TERMS_OF_USE"), null);
  assert.equal(activationBlock(s), "DOCUMENTS_IN_REVIEW");
  // aprovado no site, mas não publicado no banco: também bloqueado
  assert.equal(activationBlock(none, APPROVED), "DOCUMENTS_IN_REVIEW");
});

test("publicado e aprovado: pronto, registrado, nova versão", () => {
  const s: S = {
    documents: { ...PUBLISHED },
    consents: { TERMS_OF_USE: consent("2027-01"), PRIVACY_POLICY: consent("2026-12", false) },
    eligible: false,
  };
  const rows = documentRows(s, APPROVED);
  assert.deepEqual(rows.map((r) => r.state), ["done", "update", "ready"]);
  assert.equal(rows[0]!.href, "/legal/termos-rede/2027-01");
  assert.equal(rows[0]!.grantedAt, "2027-01-10T12:00:00Z");
  assert.match(rows[1]!.versionLabel, /2027-01.*2026-12/);
  assert.equal(grantableVersion(s, "TERMS_OF_USE", APPROVED), null);
  assert.equal(grantableVersion(s, "PRIVACY_POLICY", APPROVED), "2027-01");
  assert.equal(grantableVersion(s, "AGE_DECLARATION", APPROVED), "2027-01");
  assert.equal(grantableVersion(s, "SHOW_PHOTO", APPROVED), null);
  assert.equal(activationBlock(s, APPROVED), "DOCUMENTS_PENDING");
});

test("ativação só com os três registrados na versão vigente e o banco elegível", () => {
  const all = { TERMS_OF_USE: consent("2027-01"), PRIVACY_POLICY: consent("2027-01"), AGE_DECLARATION: consent("2027-01") };
  assert.equal(activationBlock({ documents: { ...PUBLISHED }, consents: all, eligible: false }, APPROVED), "REQUIREMENTS");
  assert.equal(activationBlock({ documents: { ...PUBLISHED }, consents: all, eligible: true }, APPROVED), null);
  // mesmo elegível no banco, sem aprovação no site não ativa
  assert.equal(activationBlock({ documents: { ...PUBLISHED }, consents: all, eligible: true }), "DOCUMENTS_IN_REVIEW");
});

test("ações por estado persistido (5409)", () => {
  assert.deepEqual(participationActions(null), []);
  assert.deepEqual(participationActions("PREPARING"), ["ACTIVATE"]);
  assert.deepEqual(participationActions("ACTIVE"), ["PAUSE", "LEAVE"]);
  assert.deepEqual(participationActions("PAUSED"), ["RESUME", "LEAVE"]);
  assert.deepEqual(participationActions("LEFT"), []);
});

test("erros das ações viram frase humana", () => {
  for (const code of [...NETWORK_ERROR_CODES, "UNAVAILABLE", "UNKNOWN"] as const) {
    const msg = actionErrorMessage(code);
    assert.ok(msg.length > 10 && !/[A-Z]{3,}_[A-Z]/.test(msg), code);
  }
});

test("CI-OPEN-02: autorização da Lista de desejos — trava dupla, desligada por padrão, nova versão pede novo registro", () => {
  const A: ApprovedDocuments = { ...APPROVED, WISHLIST_MATCHING: { "2026-12": "/legal/rede/lista-de-desejos/2026-12" } };
  const active = { persistedStatus: "ACTIVE" as const, documents: { WISHLIST_MATCHING: "2026-12" }, consents: {} };
  // sem publicação no banco, ou sem aprovação no site, ou sem participação: não aparece
  assert.deepEqual(wishlistAuthorization({ ...active, documents: {} }, A), { state: "unavailable" });
  assert.deepEqual(wishlistAuthorization(active, APPROVED), { state: "unavailable" });
  assert.deepEqual(wishlistAuthorization({ ...active, persistedStatus: "PREPARING" }, A), { state: "unavailable" });
  assert.deepEqual(wishlistAuthorization({ ...active, persistedStatus: "LEFT" }, A), { state: "unavailable" });
  // desligada por padrão; ligada na versão vigente; versão antiga pede novo registro
  assert.equal(wishlistAuthorization(active, A).state, "off");
  assert.equal(wishlistAuthorization({ ...active, persistedStatus: "PAUSED" }, A).state, "off");
  const on = wishlistAuthorization({ ...active, consents: { WISHLIST_MATCHING: consent("2026-12") } }, A);
  assert.equal(on.state, "on");
  assert.equal("href" in on ? on.href : null, "/legal/rede/lista-de-desejos/2026-12");
  assert.equal(wishlistAuthorization({ ...active, consents: { WISHLIST_MATCHING: consent("2025-01", false) } }, A).state, "update");
});
