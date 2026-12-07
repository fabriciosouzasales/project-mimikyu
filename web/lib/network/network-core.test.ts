// CI-01B-1 — regras puras da participação na Rede de Conexão Inteligente.
// Executar: node --experimental-strip-types --test lib/network/network-core.test.ts (a partir de web/)
// Os vetores são os mesmos que geram a validação 5903 no banco.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  classifyNetworkError,
  derivedStatus,
  effectiveReach,
  missingRequirements,
  nicknameIssue,
  nicknameKey,
  nicknameMatchesUsername,
  normalizeNickname,
  transition,
  type NetworkAction,
  type PersistedStatus,
  type Reach,
} from "./network-core.ts";

const vectors = JSON.parse(readFileSync(new URL("./network-vectors.json", import.meta.url), "utf8"));

test("apelido: normalização, chave e validação (vetores compartilhados)", () => {
  for (const v of vectors.nickname) {
    assert.equal(normalizeNickname(v.input), v.normalized, `normalizado de ${v.input}`);
    assert.equal(nicknameKey(v.input), v.key, `chave de ${v.input}`);
    assert.equal(nicknameIssue(v.input), v.issue, `problema de ${v.input}`);
  }
});

test("apelido: decomposição Unicode vira a mesma forma (NFC)", () => {
  const decomposed = "Mística";
  assert.equal(normalizeNickname(decomposed), "Mística");
  assert.equal(nicknameIssue(decomposed), null);
  assert.equal(nicknameKey(decomposed), nicknameKey("Mística"));
});

test("apelido igual ao username: detectado para aviso, não proibido", () => {
  assert.equal(nicknameMatchesUsername("Fabricio_Sales", "fabriciosales"), true);
  assert.equal(nicknameMatchesUsername("Treinador", "fabriciosales"), false);
  assert.equal(nicknameIssue("fabriciosales"), null);
});

test("elegibilidade: requisitos em ordem fixa (vetores compartilhados)", () => {
  for (const v of vectors.missing) {
    assert.deepEqual(missingRequirements(v), v.expected);
  }
});

test("estado derivado (vetores compartilhados)", () => {
  for (const v of vectors.derived) {
    assert.equal(derivedStatus(v.persisted as PersistedStatus | null, v.missing), v.expected);
  }
});

test("alcance efetivo: bairro só com CEP confirmado e permissão (vetores compartilhados)", () => {
  for (const v of [...vectors.reach, ...vectors.reach_5412]) {
    assert.equal(effectiveReach(v.reach as Reach, v.postal, v.show), v.expected);
  }
});

test("transições: tabela completa (vetores compartilhados)", () => {
  const states: Array<PersistedStatus | null> = [null, "PREPARING", "ACTIVE", "PAUSED", "LEFT"];
  const actions: NetworkAction[] = ["SAVE_PROFILE", "ACTIVATE", "PAUSE", "RESUME", "LEAVE"];
  assert.equal(vectors.transition.length, states.length * actions.length);
  for (const v of vectors.transition) {
    assert.equal(transition(v.current, v.action), v.expected, `${v.current} + ${v.action}`);
  }
});

test("erros das funções do banco", () => {
  assert.equal(classifyNetworkError({ code: "28000", message: "NOT_AUTHENTICATED" }), "NOT_AUTHENTICATED");
  assert.equal(classifyNetworkError({ code: "22023", message: "NICKNAME_TAKEN" }), "NICKNAME_TAKEN");
  assert.equal(classifyNetworkError({ code: "P0001", message: "NOT_ELIGIBLE" }), "NOT_ELIGIBLE");
  assert.equal(classifyNetworkError({ code: "PGRST202", message: "x" }), "UNAVAILABLE");
  assert.equal(classifyNetworkError({ code: "XX000", message: "boom" }), "UNKNOWN");
  assert.equal(classifyNetworkError(null), "UNKNOWN");
});

test("estado do banco: conversão e recusa de forma inesperada", async () => {
  const { parseNetworkStatus } = await import("./network-core.ts");
  const s = parseNetworkStatus({
    status: "PREPARING",
    persisted_status: "PREPARING",
    nickname: "Treinador",
    reach: "NEIGHBORHOOD",
    effective_reach: "CITY",
    eligible: false,
    missing: ["TERMS_OF_USE_UNAVAILABLE"],
    documents: {},
    consents: { WISHLIST_MATCHING: { version: "2026-12", granted_at: "2026-12-05T10:00:00Z", current: true }, BOGUS: { version: "x" } },
    email_confirmed: true,
    has_location: true,
    postal_code_status: "UNVERIFIED",
    discovery_open: false,
  });
  assert.ok(s);
  assert.equal(s.effectiveReach, "CITY");
  assert.deepEqual(Object.keys(s.consents), ["WISHLIST_MATCHING"]);
  assert.equal(s.discoveryOpen, false);
  assert.equal(parseNetworkStatus({ status: "OPEN", missing: [] }), null);
  assert.equal(parseNetworkStatus(null), null);
});

test("apelido: palavras e termos reservados só como palavra inteira", async () => {
  const { nicknameWords, nicknameIssue: issue, NICKNAME_RESERVING_STATUSES } = await import("./network-core.ts");
  assert.deepEqual(nicknameWords("AdminAsh"), ["Admin", "Ash"]);
  assert.deepEqual(nicknameWords("Ash.K_ruivo-2"), ["Ash", "K", "ruivo", "2"]);
  assert.deepEqual(nicknameWords("BadMinton"), ["Bad", "Minton"]);
  assert.equal(issue("Badminton"), null);
  assert.equal(issue("admin"), "NICKNAME_RESERVED");
  assert.equal(issue("Fã do MMKYU"), "NICKNAME_RESERVED");
  // rascunho em preparação não reserva o apelido; ativa e pausada reservam
  assert.deepEqual([...NICKNAME_RESERVING_STATUSES], ["ACTIVE", "PAUSED"]);
});
