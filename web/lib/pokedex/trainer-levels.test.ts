import assert from "node:assert/strict";
import { test } from "node:test";
import { TRAINER_LEVELS, levelThresholds, trainerJourney } from "./trainer-levels.ts";

test("dez níveis oficiais, nesta ordem", () => {
  assert.deepEqual([...TRAINER_LEVELS], ["Iniciante", "Aprendiz", "Explorador", "Pesquisador", "Colecionador", "Treinador", "Especialista", "Mestre", "Elite", "Lendário"]);
});

test("limiares com a Pokédex Nacional de 1.025 = proposta aprovada", () => {
  assert.deepEqual(levelThresholds(1025), [0, 103, 205, 308, 410, 513, 615, 718, 820, 1025]);
});

test("fronteiras: zero, véspera e entrada exata de cada nível; Elite; Lendário só com todas", () => {
  const lv = (c: number) => trainerJourney(c, 1025)!.current.level;
  assert.equal(lv(0), 1);
  assert.equal(lv(102), 1);
  assert.equal(lv(103), 2);
  assert.equal(lv(409), 4);
  assert.equal(lv(410), 5);
  assert.equal(lv(819), 8);
  assert.equal(lv(820), 9);
  assert.equal(lv(1024), 9); // 99,9% ainda é Elite
  assert.equal(lv(1025), 10);
  assert.equal(trainerJourney(1025, 1025)!.legendary, true);
  assert.equal(trainerJourney(1025, 1025)!.next, null);
  assert.equal(trainerJourney(1025, 1025)!.withinPercent, 100);
});

test("exemplo: 459 espécies → Colecionador; faltam 54 para Treinador", () => {
  const j = trainerJourney(459, 1025)!;
  assert.deepEqual([j.current.level, j.current.name], [5, "Colecionador"]);
  assert.deepEqual([j.next!.level, j.next!.name, j.next!.remaining], [6, "Treinador", 54]);
  assert.equal(j.withinPercent, Math.floor(((459 - 410) / (513 - 410)) * 100));
});

test("objetivo parcial nunca vira Lendário; progresso pode cair; sem total nacional → sem jornada", () => {
  // Só a Geração I completa (151 de 151 no objetivo): conta as espécies conquistadas, não o percentual.
  assert.equal(trainerJourney(151, 1025)!.current.name, "Aprendiz");
  assert.equal(trainerJourney(900, 1025)!.current.level, 9);
  assert.equal(trainerJourney(819, 1025)!.current.level, 8); // queda: o nível acompanha
  assert.equal(trainerJourney(5000, 1025)!.current.level, 10); // valor acima do total é limitado ao total
  assert.equal(trainerJourney(10, 0), null);
});
