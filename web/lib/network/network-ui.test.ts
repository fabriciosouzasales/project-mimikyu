// CI-01B-3a — textos e modelo de tela da preparação na Rede.
// Executar: node --experimental-strip-types --test lib/network/network-ui.test.ts (a partir de web/)

import assert from "node:assert/strict";
import { test } from "node:test";
import { NETWORK_ERROR_CODES, type NetworkStatus } from "./network-core.ts";
import {
  NICKNAME_ISSUE_MESSAGES,
  PREPARE_REACHES,
  buildChecklist,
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
