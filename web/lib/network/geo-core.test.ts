// CI-01B-2 — reconferência do CEP e distância aproximada (regras puras).
// Executar: node --experimental-strip-types --test lib/network/geo-core.test.ts (a partir de web/)
// Os vetores são os mesmos que geram a validação 5904 no banco.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  classifyDistance,
  distanceBand,
  haversineKm,
  attemptsInWindow,
  postalCheckDue,
  postalCheckResult,
  reserveAttempt,
  uncertaintyKm,
  type ReferencePoint,
} from "./geo-core.ts";

const v = JSON.parse(readFileSync(new URL("./geo-vectors.json", import.meta.url), "utf8"));
const point = (k: string | null): ReferencePoint | null => (k ? (v.points[k] as ReferencePoint) : null);
const H = 3600_000;

test("distância: classificação e faixa (vetores compartilhados)", () => {
  for (const c of v.classify) {
    const e = classifyDistance(point(c.a), point(c.b));
    assert.deepEqual(e, c.expected, `${c.a} × ${c.b}`);
    assert.equal(distanceBand(e), c.band, `faixa ${c.a} × ${c.b}`);
  }
});

test("distância: simetria, mesmo município nunca é zero, referência ausente não inventa valor", () => {
  const a = point("maceio");
  const b = point("arapiraca");
  assert.deepEqual(classifyDistance(a, b), classifyDistance(b, a));
  const same = classifyDistance(a, a);
  assert.equal(same.available && same.relation, "SAME_MUNICIPALITY");
  assert.ok(same.available && same.distanceKm === null && same.upperBoundKm > 0);
  assert.deepEqual(classifyDistance(a, null), { available: false, reason: "REFERENCE_MISSING" });
});

test("haversine e incerteza: valores de referência", () => {
  assert.equal(haversineKm(0, 0, 0, 0), 0);
  assert.ok(Math.abs(haversineKm(0, 0, 0, 1) - 111.195) < 0.01); // 1° no equador
  assert.ok(Math.abs(uncertaintyKm(Math.PI * 100) - 10) < 1e-9);
});

test("reconferência: quando consultar o serviço (vetores compartilhados)", () => {
  for (const c of v.due) {
    const got = postalCheckDue({
      hasLocation: c.hasLocation,
      status: c.status,
      postalCode: c.postalCode,
      municipalityCode: c.municipalityCode,
      last: c.last
        ? { postalCode: c.last.postalCode, municipalityCode: c.last.municipalityCode, result: c.last.result, checkedAt: c.last.checkedAtH * H }
        : null,
      attempts: (c.attemptsMin as number[]).map((m) => m * 60_000),
      now: c.nowH * H,
    });
    assert.deepEqual(got, c.expected, c.name);
  }
});

test("reconferência: resultado frente ao município declarado (vetores compartilhados)", () => {
  for (const c of v.result) assert.equal(postalCheckResult(c.lookup, c.declared), c.expected);
});

test("reconferência: modelo da janela móvel com reserva serializada (modelo, não prova em banco)", () => {
  // Espelha svc_begin/svc_finish da 5410 sob a trava do titular: cada chamada vê o estado deixado pela
  // anterior. Prova a política, não a concorrência real do PostgreSQL (pendente de homologação).
  const M = 60_000;
  type Last = { postalCode: string; municipalityCode: number; result: "PENDING" | "UNAVAILABLE"; checkedAt: number } | null;
  let last: Last = null;
  let attempts: number[] = [];
  const call = (cep: string, now: number, failAfterReserve = true) => {
    const d = postalCheckDue({ hasLocation: true, status: "UNVERIFIED", postalCode: cep, municipalityCode: 2704302, last, attempts, now });
    if (d.due) {
      attempts = reserveAttempt(attempts, now); // conta antes da consulta externa
      last = { postalCode: cep, municipalityCode: 2704302, result: failAfterReserve ? "UNAVAILABLE" : "PENDING", checkedAt: now };
    }
    return d.reason;
  };
  // t0: 1ª tentativa; t0 + 23h55: mais 4 (CEPs diferentes) → 5 na janela
  assert.equal(call("01310100", 0), "FIRST_CHECK");
  const t1 = 23 * H + 55 * M;
  assert.deepEqual(["01310101", "01310102", "01310103", "01310104"].map((c) => call(c, t1)), ["VALUES_CHANGED", "VALUES_CHANGED", "VALUES_CHANGED", "VALUES_CHANGED"]);
  assert.equal(attemptsInWindow(attempts, t1), 5);
  assert.equal(call("01310105", t1 + M), "DAILY_LIMIT"); // sexta na janela: negada
  // t0 + 24h: só a 1ª expira → exatamente UMA nova tentativa
  assert.equal(attemptsInWindow(attempts, 24 * H), 4);
  assert.equal(call("01310106", 24 * H), "VALUES_CHANGED");
  assert.equal(call("01310107", 24 * H + M), "DAILY_LIMIT");
  assert.equal(attempts.length, 5); // poda na reserva: nunca guarda mais de 5
  // t0 + 23h55 + 24h: as quatro do meio expiram juntas
  assert.equal(attemptsInWindow(attempts, t1 + 24 * H), 1);
  // novo período com tudo expirado
  assert.equal(attemptsInWindow(attempts, 72 * H), 0);
  // reserva em andamento: chamada concorrente não consome cota
  attempts = [];
  last = null;
  assert.equal(call("01310100", 100 * H, false), "FIRST_CHECK");
  assert.equal(call("01310100", 100 * H + M), "IN_PROGRESS");
  assert.equal(attempts.length, 1);
  // ViaCEP falhou depois da reserva: a tentativa conta e a próxima espera 6 h
  assert.equal(call("01310100", 100 * H + 10 * M), "RETRY_LATER");
  assert.equal(attempts.length, 1);
});
