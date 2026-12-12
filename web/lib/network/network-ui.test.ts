// CI-01B-3a — textos e modelo de tela da preparação na Rede.
// Executar: node --experimental-strip-types --test lib/network/network-ui.test.ts (a partir de web/)

import assert from "node:assert/strict";
import { test } from "node:test";
import { NETWORK_ERROR_CODES, type NetworkStatus } from "./network-core.ts";
import {
  NICKNAME_ISSUE_MESSAGES,
  PREPARE_REACHES,
  buildChecklist,
  journeyLede,
  networkJourney,
  networkPhase,
  reachExample,
  saveErrorField,
  saveErrorMessage,
} from "./network-ui.ts";

const base: NetworkStatus = {
  status: "NOT_PARTICIPANT",
  persistedStatus: null,
  nickname: null,
  reach: null,
  effectiveReach: null,
  eligible: false,
  missing: [],
  documents: {},
  consents: {},
  emailConfirmed: true,
  hasLocation: true,
  postalCodeStatus: null,
  nicknameChangeAvailableAt: null,
  activatedAt: null,
  pausedAt: null,
  leftAt: null,
  discoveryOpen: false,
};

const DOCS_UNAVAILABLE = ["TERMS_OF_USE_UNAVAILABLE", "PRIVACY_POLICY_UNAVAILABLE", "AGE_DECLARATION_UNAVAILABLE"] as const;

test("checklist: estado atual do LIVE (sem documentos publicados) — documentos ficam 'aguardando', não culpa do colecionador", () => {
  const items = buildChecklist({ missing: ["NICKNAME_MISSING", "REACH_MISSING", ...DOCS_UNAVAILABLE] });
  assert.deepEqual(items.map((i) => [i.id, i.state]), [
    ["email", "done"],
    ["location", "done"],
    ["profile", "todo"],
    ["documents", "waiting"],
  ]);
});

test("checklist: e-mail e localização pendentes; perfil salvo; documentos publicados e não aceitos", () => {
  const items = buildChecklist({ missing: ["EMAIL_NOT_CONFIRMED", "LOCATION_MISSING", "TERMS_OF_USE_MISSING"] });
  assert.deepEqual(items.map((i) => i.state), ["todo", "todo", "done", "todo"]);
  assert.equal(buildChecklist({ missing: [] }).every((i) => i.state === "done"), true);
});

test("fases: intro (sem registro ou depois de sair), rascunho, participante, indisponível", () => {
  assert.equal(networkPhase(null), "unavailable");
  assert.equal(networkPhase(base), "intro");
  assert.equal(networkPhase({ ...base, status: "LEFT" }), "intro");
  assert.equal(networkPhase({ ...base, status: "PREPARING" }), "draft");
  for (const s of ["ACTIVE", "PAUSED", "REQUIRES_ATTENTION"] as const) assert.equal(networkPhase({ ...base, status: s }), "participant");
});

test("erros: toda recusa do servidor vira frase humana, sem código técnico", () => {
  for (const code of [...NETWORK_ERROR_CODES, "UNAVAILABLE", "UNKNOWN"] as const) {
    const msg = saveErrorMessage(code);
    assert.ok(msg.length > 10 && !/[A-Z]{3,}_[A-Z]/.test(msg), code);
  }
  assert.equal(saveErrorMessage("NICKNAME_TAKEN"), "Esse apelido já está em uso na Rede. Escolha outro.");
  assert.equal(saveErrorField("NICKNAME_TAKEN"), "nickname");
  assert.equal(saveErrorField("INVALID_REACH"), "reach");
  assert.equal(saveErrorField("UNAVAILABLE"), null);
  assert.equal(Object.keys(NICKNAME_ISSUE_MESSAGES).length, 5);
});

test("alcances oferecidos: cidade, região, estado e Todo o Brasil (bairro exige autorização própria, fora desta etapa)", () => {
  assert.deepEqual([...PREPARE_REACHES], ["CITY", "REGION", "STATE", "COUNTRY"]);
  assert.match(reachExample("COUNTRY", { municipality: "Maceió", stateAcronym: "AL" }), /qualquer estado/);
});

test("alcance explicado com o lugar do colecionador (só município e UF)", () => {
  const place = { municipality: "Maceió", stateAcronym: "AL" };
  assert.match(reachExample("CITY", place), /Maceió/);
  assert.match(reachExample("STATE", place), /AL/);
  assert.equal(reachExample("REGION", null), "Inclui municípios vizinhos da sua região (IBGE).");
  assert.equal(buildChecklist({ missing: [] }).map((i) => i.short).join(" · "), "E-mail · Localização · Apelido e alcance · Termos da Rede");
});

// ---- CI-01-UX-01: jornada em três etapas ----
const APPROVED = {
  TERMS_OF_USE: { "2026-12": "/legal/rede/termos/2026-12" },
  PRIVACY_POLICY: { "2026-12": "/legal/privacidade/2026-12" },
  AGE_DECLARATION: { "2026-12": "/legal/rede/maioridade/2026-12" },
};
const PUB = { TERMS_OF_USE: "2026-12", PRIVACY_POLICY: "2026-12", AGE_DECLARATION: "2026-12" };
const c = (current = true) => ({ version: "2026-12", grantedAt: "2026-12-07T12:00:00Z", current });
const ALL = { TERMS_OF_USE: c(), PRIVACY_POLICY: c(), AGE_DECLARATION: c() };
const states = (s: NetworkStatus) => networkJourney(s, APPROVED).steps.map((x) => x.state);

test("jornada: sem participação ou depois de sair → desligada, etapa 1 é a atual", () => {
  const j = networkJourney({ ...base, missing: ["NICKNAME_MISSING", "REACH_MISSING"], documents: PUB }, APPROVED);
  assert.equal(j.stage, "off");
  assert.equal(j.current, "profile");
  assert.deepEqual(j.steps.map((x) => x.state), ["current", "upcoming", "upcoming"]);
  const left = { ...base, status: "LEFT" as const, persistedStatus: "LEFT" as const, nickname: "Ash", reach: "CITY" as const, documents: PUB };
  assert.deepEqual(states(left), ["current", "upcoming", "upcoming"]);
  assert.match(journeyLede(networkJourney(left, APPROVED), left), /saiu da Rede/);
});

test("jornada: rascunho com e-mail ou localização pendente fica na etapa 1", () => {
  const s = { ...base, status: "PREPARING" as const, persistedStatus: "PREPARING" as const, missing: ["LOCATION_MISSING" as const], documents: PUB };
  const j = networkJourney(s, APPROVED);
  assert.equal(j.stage, "preparing");
  assert.equal(j.current, "profile");
  assert.match(journeyLede(j, s), /Etapa 1 de 3/);
});

test("jornada: perfil pronto → etapa 2 atual; documentos em revisão → aguardando o MMKYU", () => {
  const draft = { ...base, status: "PREPARING" as const, persistedStatus: "PREPARING" as const, documents: PUB };
  assert.deepEqual(states(draft), ["done", "current", "upcoming"]);
  const partial = { ...draft, consents: { TERMS_OF_USE: c() } };
  assert.deepEqual(states(partial), ["done", "current", "upcoming"]);
  const review = networkJourney({ ...draft, documents: {} }, APPROVED);
  assert.deepEqual(review.steps.map((x) => x.state), ["done", "waiting", "upcoming"]);
  assert.equal(review.current, "documents");
  assert.match(journeyLede(review, draft), /em revisão/);
});

test("jornada: perfil e documentos concluídos → pronto para ativar (só com o banco elegível)", () => {
  const ready = { ...base, status: "PREPARING" as const, persistedStatus: "PREPARING" as const, documents: PUB, consents: ALL, eligible: true };
  const j = networkJourney(ready, APPROVED);
  assert.equal(j.stage, "ready");
  assert.equal(j.current, "activation");
  assert.deepEqual(j.steps.map((x) => x.state), ["done", "done", "current"]);
  assert.equal(networkJourney({ ...ready, eligible: false }, APPROVED).stage, "preparing");
});

test("jornada: participando, pausada e requer atenção", () => {
  const active = { ...base, status: "ACTIVE" as const, persistedStatus: "ACTIVE" as const, documents: PUB, consents: ALL, eligible: true };
  const a = networkJourney(active, APPROVED);
  assert.equal(a.stage, "active");
  assert.equal(a.current, null);
  assert.deepEqual(a.steps.map((x) => x.state), ["done", "done", "done"]);
  assert.match(journeyLede(a, active), /descoberta ainda está fechada/);
  assert.match(journeyLede(a, { ...active, discoveryOpen: true }), /apelido pode aparecer/, "CI-OPEN-01: com a descoberta aberta, nada de \"ninguém vê\"");
  assert.doesNotMatch(journeyLede(a, { ...active, discoveryOpen: true }), /ninguém vê/);
  assert.equal(networkJourney({ ...active, status: "PAUSED", persistedStatus: "PAUSED" }, APPROVED).stage, "paused");
  const att = { ...active, status: "REQUIRES_ATTENTION" as const, consents: { ...ALL, PRIVACY_POLICY: { ...c(false), version: "2026-11" } } };
  const j = networkJourney(att, APPROVED);
  assert.equal(j.stage, "attention");
  assert.equal(j.current, "documents");
  assert.deepEqual(j.steps.map((x) => x.state), ["done", "current", "done"]);
  assert.match(journeyLede(j, att), /nova versão/);
});

test("CI-03c-2b (A2): saída compulsória não é apresentada como saída voluntária", async () => {
  const { journeyLede, networkJourney } = await import("./network-ui.ts");
  const left = { ...base, status: "LEFT" as const, persistedStatus: "LEFT" as const };
  const j = networkJourney(left);
  assert.match(journeyLede(j, left), /Você saiu da Rede/);
  assert.match(journeyLede(j, { ...left, missing: ["NETWORK_RESTRICTED"] }), /encerrada pela moderação/);
  const reverted = journeyLede(j, { ...left, leftByModeration: true });
  assert.match(reverted, /encerrada pela moderação e a medida não está mais em vigor/);
  assert.match(reverted, /não são restauradas/);
  assert.doesNotMatch(reverted, /Você saiu da Rede/);
});
