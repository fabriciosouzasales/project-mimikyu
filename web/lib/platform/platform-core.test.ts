// Cadastro geral — regras etárias e documentos da plataforma (espelho da 5413).
// Executar: node --experimental-strip-types --test lib/platform/platform-core.test.ts (a partir de web/)

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  APPROVED_PLATFORM_DOCUMENTS,
  type ApprovedPlatformDocuments,
  PLATFORM_ERROR_CODES,
  PLATFORM_ERROR_MESSAGES,
  type PlatformStatus,
  acceptableDocuments,
  ageBand,
  ageYears,
  birthIssue,
  birthYearOptions,
  classifyPlatformError,
  datePartsOf,
  parsePlatformStatus,
  platformGate,
  signupAgeRefusal,
} from "./platform-core.ts";

type V = { year: number | null; month: number | null; on: string; age: number | null; band: string; issue: string | null };
const vectors = (JSON.parse(readFileSync(new URL("./age-vectors.json", import.meta.url), "utf8")) as { age: V[] }).age;

test("vetores compartilhados com a 5413: idade, faixa e problema da declaração", () => {
  assert.ok(vectors.length >= 10);
  for (const v of vectors) {
    const on = datePartsOf(v.on);
    const age = ageYears(v.year, v.month, on);
    assert.equal(age, v.age, JSON.stringify(v));
    assert.equal(ageBand(age), v.band, JSON.stringify(v));
    assert.equal(birthIssue(v.year, v.month, on), v.issue, JSON.stringify(v));
  }
});

test("a faixa nunca muda antes do aniversário: só no 1º dia do mês seguinte", () => {
  assert.equal(ageBand(ageYears(2008, 12, datePartsOf("2026-12-31"))), "MINOR_17");
  assert.equal(ageBand(ageYears(2008, 12, datePartsOf("2027-01-01"))), "ADULT");
});

test("cadastro: 17 e 18+ cadastram; 12–16 recusados enquanto o vínculo parental não existir", () => {
  const on = datePartsOf("2026-12-07");
  assert.equal(signupAgeRefusal(1990, 1, on), null);
  assert.equal(signupAgeRefusal(2008, 12, on), null); // 17 anos
  assert.equal(signupAgeRefusal(2009, 11, on), null); // 17 anos
  assert.equal(signupAgeRefusal(2009, 12, on), "MINOR_SIGNUP_CLOSED"); // 16 anos até o fim de dezembro
  assert.equal(signupAgeRefusal(2012, 1, on), "MINOR_SIGNUP_CLOSED");
  assert.equal(signupAgeRefusal(2014, 11, on), "MINOR_SIGNUP_CLOSED"); // 12 anos
  assert.equal(signupAgeRefusal(2016, 1, on), "UNDER_MINIMUM_AGE");
  assert.equal(signupAgeRefusal(null, 1, on), "BIRTH_MONTH_REQUIRED");
  assert.equal(signupAgeRefusal(2008, 12, on, true), null);
  const years = birthYearOptions(on);
  assert.equal(years[0], 2014);
  assert.equal(years.at(-1), 1900);
});

const APPROVED: ApprovedPlatformDocuments = {
  GENERAL_TERMS: { "2027-01": "/termos/2027-01" },
  PRIVACY_POLICY: { "2027-01": "/privacidade/2027-01" },
};

test("documentos: trava dupla (publicado no banco E aprovado no site), sempre em par", () => {
  for (const v of Object.values(APPROVED_PLATFORM_DOCUMENTS)) assert.deepEqual(v, {});
  const both = { GENERAL_TERMS: "2027-01", PRIVACY_POLICY: "2027-01" };
  assert.equal(acceptableDocuments(both), null);
  assert.equal(acceptableDocuments({}, APPROVED), null);
  assert.equal(acceptableDocuments({ GENERAL_TERMS: "2027-01" }, APPROVED), null);
  assert.deepEqual(acceptableDocuments(both, APPROVED)!.map((d) => [d.purpose, d.version, d.href]), [
    ["GENERAL_TERMS", "2027-01", "/termos/2027-01"],
    ["PRIVACY_POLICY", "2027-01", "/privacidade/2027-01"],
  ]);
});

const raw = (over: Record<string, unknown> = {}) => ({
  age: { declared: true, birth_year: 1990, birth_month: 1, band: "ADULT", source: "USER" },
  documents: {},
  acceptances: {},
  missing: ["GENERAL_TERMS_UNAVAILABLE", "PRIVACY_POLICY_UNAVAILABLE"],
  capabilities: { collection: true, location: true, public_sharing: true, network: true },
  ...over,
});

test("estado: forma inesperada vira null; capacidades ausentes ficam desligadas", () => {
  assert.equal(parsePlatformStatus(null), null);
  assert.equal(parsePlatformStatus({ age: { band: "X" }, missing: [] }), null);
  const s = parsePlatformStatus(raw({ capabilities: undefined }))!;
  assert.deepEqual(s.capabilities, { collection: false, location: false, publicSharing: false, network: false });
  assert.equal(parsePlatformStatus(raw())!.capabilities.publicSharing, true);
});

test("tela 'Antes de continuar': idade primeiro, depois bloqueios, depois documentos aceitáveis", () => {
  const p = (o: Record<string, unknown>) => parsePlatformStatus(raw(o)) as PlatformStatus;
  assert.deepEqual(platformGate(null), { kind: "none" });
  assert.deepEqual(platformGate(p({})), { kind: "none" });
  assert.deepEqual(platformGate(p({ missing: ["AGE_MISSING", "GENERAL_TERMS_UNAVAILABLE"], age: { declared: false, band: "UNKNOWN" } })), { kind: "age" });
  assert.deepEqual(platformGate(p({ missing: ["GUARDIAN_REQUIRED"] })), { kind: "blocked", reason: "GUARDIAN_REQUIRED" });
  assert.deepEqual(platformGate(p({ missing: ["UNDER_MINIMUM_AGE"] })), { kind: "blocked", reason: "UNDER_MINIMUM_AGE" });
  const pub = { documents: { GENERAL_TERMS: "2027-01", PRIVACY_POLICY: "2027-01" }, missing: ["GENERAL_TERMS_MISSING", "PRIVACY_POLICY_MISSING"] };
  assert.deepEqual(platformGate(p(pub)), { kind: "none" }); // sem texto aprovado no site: nada exigido
  assert.equal(platformGate(p(pub), APPROVED).kind, "documents");
});

test("erros: códigos conhecidos e frases humanas", () => {
  assert.equal(classifyPlatformError({ code: "PGRST202" }), "UNAVAILABLE");
  assert.equal(classifyPlatformError({ code: "P0001", message: "AGE_ALREADY_DECLARED" }), "AGE_ALREADY_DECLARED");
  for (const c of [...PLATFORM_ERROR_CODES, "UNAVAILABLE", "UNKNOWN"] as const) {
    assert.ok(PLATFORM_ERROR_MESSAGES[c].length > 10 && !/[A-Z]{3,}_[A-Z]/.test(PLATFORM_ERROR_MESSAGES[c]));
  }
});

test("5414: AGE_RESTRICTED reconhecido; 17 anos sem bloqueio de acesso", async () => {
  const { isAgeRestricted } = await import("./platform-core.ts");
  const minor17 = parsePlatformStatus(raw({ age: { declared: true, birth_year: 2008, birth_month: 12, band: "MINOR_17" }, capabilities: { collection: true, location: false, public_sharing: false, network: false } }));
  assert.deepEqual(platformGate(minor17), { kind: "none" });
  assert.equal(minor17!.capabilities.collection, true);
  assert.equal(minor17!.capabilities.network, false);
  assert.equal(isAgeRestricted({ message: "AGE_RESTRICTED" }), true);
  assert.equal(isAgeRestricted({ message: "OUTRA" }), false);
});
