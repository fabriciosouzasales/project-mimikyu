// CI-01B-2 — reconferência privilegiada do CEP (handler puro).
// Executar (Node, sem Deno): node --experimental-strip-types --test supabase/functions/confirm-collector-postal-code/handler.test.ts

import assert from "node:assert/strict";
import { test } from "node:test";
import { handleConfirmPostalCode, parseViaCepMunicipality, resultFor, type Deps } from "./handler.ts";

function deps(over: Partial<Deps> = {}) {
  const calls: string[] = [];
  const d: Deps = {
    userIdFromRequest: async () => "u1",
    begin: async () => ({ due: true, reason: "FIRST_CHECK", postal_code: "01310100", municipality_code: 2704302 }),
    lookup: async () => {
      calls.push("lookup");
      return { kind: "found", municipalityCode: 2704302 };
    },
    finish: async (_u, _p, _m, result) => {
      calls.push(`finish:${result}`);
      return { applied: result === "CONFIRMED", result, status: result === "CONFIRMED" ? "CONFIRMED" : "UNVERIFIED" };
    },
    ...over,
  };
  return { d, calls };
}

test("só POST e só com titular identificado pelo JWT", async () => {
  assert.equal((await handleConfirmPostalCode("GET", deps().d)).status, 405);
  assert.equal((await handleConfirmPostalCode("POST", deps({ userIdFromRequest: async () => null }).d)).status, 401);
});

test("confirma quando o ViaCEP devolve o mesmo município", async () => {
  const { d, calls } = deps();
  const r = await handleConfirmPostalCode("POST", d);
  assert.deepEqual(calls, ["lookup", "finish:CONFIRMED"]);
  assert.deepEqual(r.body, { checked: true, result: "CONFIRMED", status: "CONFIRMED", applied: true, reason: null });
  assert.equal("postal_code" in r.body, false);
});

test("sem consulta quando não é a hora (limite, correção pendente, já confirmado)", async () => {
  const { d, calls } = deps({ begin: async () => ({ due: false, reason: "DAILY_LIMIT" }) });
  const r = await handleConfirmPostalCode("POST", d);
  assert.deepEqual(calls, []);
  assert.deepEqual(r.body, { checked: false, reason: "DAILY_LIMIT" });
});

test("divergente, inexistente e indisponível são registrados sem confirmar", async () => {
  for (const [lookup, expected] of [
    [{ kind: "found", municipalityCode: 2700300 }, "MISMATCH"],
    [{ kind: "not_found" }, "NOT_FOUND"],
    [{ kind: "unavailable" }, "UNAVAILABLE"],
  ] as const) {
    const { d, calls } = deps({ lookup: async () => lookup });
    const r = await handleConfirmPostalCode("POST", d);
    assert.deepEqual(calls, [`finish:${expected}`]);
    assert.equal(r.body.applied, false);
  }
});

test("falha do banco não vira confirmação", async () => {
  const r1 = await handleConfirmPostalCode("POST", deps({ begin: async () => { throw new Error("x"); } }).d);
  assert.equal(r1.status, 503);
  const r2 = await handleConfirmPostalCode("POST", deps({ finish: async () => { throw new Error("x"); } }).d);
  assert.equal(r2.status, 503);
  const r3 = await handleConfirmPostalCode("POST", deps({ begin: async () => ({ due: true, reason: "FIRST_CHECK" }) }).d);
  assert.equal(r3.status, 500);
});

test("ViaCEP: interpretação defensiva", () => {
  assert.deepEqual(parseViaCepMunicipality(200, { ibge: "2704302", localidade: "Maceió" }), { kind: "found", municipalityCode: 2704302 });
  assert.deepEqual(parseViaCepMunicipality(200, { erro: true }), { kind: "not_found" });
  assert.deepEqual(parseViaCepMunicipality(200, { erro: "true" }), { kind: "not_found" });
  assert.deepEqual(parseViaCepMunicipality(400, null), { kind: "not_found" });
  assert.deepEqual(parseViaCepMunicipality(500, {}), { kind: "unavailable" });
  assert.deepEqual(parseViaCepMunicipality(200, { ibge: "27043" }), { kind: "unavailable" });
  assert.equal(resultFor({ kind: "found", municipalityCode: 1 }, 1), "CONFIRMED");
});
