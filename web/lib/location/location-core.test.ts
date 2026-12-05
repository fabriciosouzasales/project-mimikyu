// CI-01A — localização do colecionador: regras puras e consulta de CEP (sem rede).
// Executar: node --experimental-strip-types --test lib/location/location-core.test.ts (a partir de web/)

import assert from "node:assert/strict";
import { test } from "node:test";
import {
  checkPostalAgainstSelection,
  classifyLocationError,
  escapeLike,
  formatPostalCode,
  mapLocationRow,
  normalizeNeighborhood,
  postalCodeDigits,
  rankMunicipalities,
  searchKey,
  validateNeighborhood,
  validatePostalCode,
} from "./location-core.ts";
import { lookupPostalCode, parseViaCep } from "./postal-lookup.ts";
import { FEDERATIVE_UNITS, federativeUnitByAcronym, federativeUnitByCode } from "./states.ts";

test("CEP: máscara, dígitos e validação", () => {
  assert.equal(formatPostalCode("01310100"), "01310-100");
  assert.equal(formatPostalCode("0131"), "0131");
  assert.equal(formatPostalCode("01310-1009"), "01310-100");
  assert.equal(postalCodeDigits(" 01.310-100 "), "01310100");
  assert.equal(validatePostalCode(""), "EMPTY");
  assert.equal(validatePostalCode("0131"), "INCOMPLETE");
  assert.equal(validatePostalCode("0131-01"), "INCOMPLETE");
  assert.equal(validatePostalCode("abc01310100"), "INVALID");
  assert.equal(validatePostalCode("00000-000"), "INVALID");
  assert.equal(validatePostalCode("01310-1000"), "INVALID");
  assert.equal(validatePostalCode("01310-100"), null);
  assert.equal(validatePostalCode(" 01310100 "), null);
});

test("bairro: normalização preserva a grafia e valida como o banco", () => {
  assert.equal(normalizeNeighborhood("  Jardim   São\n José  II "), "Jardim São José II");
  assert.equal(validateNeighborhood("   "), "EMPTY");
  assert.equal(validateNeighborhood("A"), "TOO_SHORT");
  assert.equal(validateNeighborhood("x".repeat(81)), "TOO_LONG");
  assert.equal(validateNeighborhood("12345"), "NO_LETTER");
  assert.equal(validateNeighborhood("Centro<b>"), "FORBIDDEN_CHAR");
  assert.equal(validateNeighborhood("contato@x"), "FORBIDDEN_CHAR");
  for (const ok of ["Bela Vista", "Vila 7 de Setembro", "Parque D'Ávila", "Setor Sul (Quadra 10)", "Água Verde", "Ó"]) {
    assert.equal(validateNeighborhood(ok === "Ó" ? "Óo" : ok), null, ok);
  }
});

test("busca: chave sem acento, curingas escapados, prefixo primeiro", () => {
  assert.equal(searchKey("  São  JOSÉ dos Pinhais "), "sao jose dos pinhais");
  assert.equal(searchKey("Alta Floresta D'Oeste"), "alta floresta d'oeste");
  assert.equal(escapeLike("50%_a\\b"), "50\\%\\_a\\\\b");
  const ranked = rankMunicipalities([{ name: "Guarujá" }, { name: "Santos" }, { name: "São Paulo" }, { name: "Paulínia" }], "pau");
  assert.deepEqual(ranked.map((m) => m.name), ["Paulínia", "Guarujá", "Santos", "São Paulo"]);
});

test("UFs: 27, únicas e consultáveis", () => {
  assert.equal(FEDERATIVE_UNITS.length, 27);
  assert.equal(new Set(FEDERATIVE_UNITS.map((u) => u.code)).size, 27);
  assert.equal(federativeUnitByCode(35)?.acronym, "SP");
  assert.equal(federativeUnitByAcronym(" rj ")?.code, 33);
  assert.equal(federativeUnitByCode(99), null);
});

test("ViaCEP: encontrado, inexistente, indisponível e resposta estranha", () => {
  const found = parseViaCep(200, { cep: "01310-100", bairro: " Bela  Vista ", localidade: "São Paulo", uf: "SP", ibge: "3550308" });
  assert.deepEqual(found, { kind: "found", municipalityCode: 3550308, stateAcronym: "SP", cityName: "São Paulo", neighborhood: "Bela Vista" });
  const semBairro = parseViaCep(200, { bairro: "", localidade: "Cidade", uf: "MG", ibge: "3100104" });
  assert.equal(semBairro.kind === "found" && semBairro.neighborhood, null);
  assert.deepEqual(parseViaCep(200, { erro: true }), { kind: "not_found" });
  assert.deepEqual(parseViaCep(200, { erro: "true" }), { kind: "not_found" });
  assert.deepEqual(parseViaCep(400, null), { kind: "not_found" });
  assert.deepEqual(parseViaCep(500, {}), { kind: "unavailable" });
  assert.deepEqual(parseViaCep(429, {}), { kind: "unavailable" });
  assert.deepEqual(parseViaCep(200, { ibge: "35", uf: "SP", localidade: "X" }), { kind: "unavailable" });
  assert.deepEqual(parseViaCep(200, { ibge: "3550308", uf: "S P", localidade: "São Paulo" }), { kind: "unavailable" });
  const comTag = parseViaCep(200, { bairro: "<script>", localidade: "São Paulo", uf: "SP", ibge: "3550308" });
  assert.equal(comTag.kind === "found" && comTag.neighborhood, null);
});

test("ViaCEP: rede falha ou demora → indisponível; nunca consulta CEP inválido", async () => {
  let calls = 0;
  const failing = async () => {
    calls += 1;
    throw new Error("network");
  };
  assert.deepEqual(await lookupPostalCode("01310-100", failing), { kind: "unavailable" });
  const slow = (_url: string, init?: { signal?: AbortSignal }) =>
    new Promise<never>((_, reject) => init?.signal?.addEventListener("abort", () => reject(new Error("abort"))));
  assert.deepEqual(await lookupPostalCode("01310100", slow, 20), { kind: "unavailable" });
  calls = 0;
  assert.deepEqual(await lookupPostalCode("0000", failing), { kind: "not_found" });
  assert.equal(calls, 0);
  const ok = async (url: string) => {
    assert.equal(url, "https://viacep.com.br/ws/01310100/json/");
    return { ok: true, status: 200, json: async () => ({ bairro: "Bela Vista", localidade: "São Paulo", uf: "SP", ibge: "3550308" }) };
  };
  assert.equal((await lookupPostalCode("01310-100", ok)).kind, "found");
  const badJson = async () => ({ ok: false, status: 502, json: async () => { throw new Error("x"); } });
  assert.deepEqual(await lookupPostalCode("01310-100", badJson), { kind: "unavailable" });
});

test("conferência CEP × seleção", () => {
  const sp = { kind: "found" as const, municipalityCode: 3550308, stateAcronym: "SP", cityName: "São Paulo", neighborhood: null };
  assert.equal(checkPostalAgainstSelection(sp, { stateCode: 35, municipalityCode: 3550308 }).status, "match");
  assert.equal(checkPostalAgainstSelection(sp, { stateCode: 33, municipalityCode: 3304557 }).status, "state_mismatch");
  assert.equal(checkPostalAgainstSelection(sp, { stateCode: 35, municipalityCode: 3509502 }).status, "municipality_mismatch");
  assert.equal(checkPostalAgainstSelection(sp, { stateCode: null, municipalityCode: null }).status, "match");
  assert.equal(checkPostalAgainstSelection({ kind: "not_found" }, { stateCode: 35, municipalityCode: 1 }).status, "not_found");
  assert.equal(checkPostalAgainstSelection({ kind: "unavailable" }, { stateCode: 35, municipalityCode: 1 }).status, "unverified");
});

test("erros do servidor: classificados sem detalhe técnico", () => {
  assert.equal(classifyLocationError({ code: "PGRST202", message: "Could not find the function" }), "UNAVAILABLE");
  assert.equal(classifyLocationError({ code: "42P01", message: "relation does not exist" }), "UNAVAILABLE");
  assert.equal(classifyLocationError({ code: "28000", message: "NOT_AUTHENTICATED" }), "NOT_AUTHENTICATED");
  assert.equal(classifyLocationError({ code: "22023", message: "MUNICIPALITY_STATE_MISMATCH" }), "MUNICIPALITY_STATE_MISMATCH");
  assert.equal(classifyLocationError({ code: "22023", message: "outra coisa" }), "UNKNOWN");
  assert.equal(classifyLocationError({ code: "23505", message: "dup" }), "UNKNOWN");
  assert.equal(classifyLocationError(null), "UNKNOWN");
});

test("linha do banco → localização", () => {
  const row = {
    country_code: "BR", federative_unit_code: 35, federative_unit_acronym: "SP", federative_unit_name: "São Paulo",
    municipality_code: 3550308, municipality_name: "São Paulo", neighborhood: "Bela Vista", postal_code: "01310100",
    updated_at: "2026-12-05T12:00:00Z",
  };
  assert.equal(mapLocationRow(row)?.municipalityName, "São Paulo");
  assert.equal(mapLocationRow(row)?.postalCodeStatus, "UNVERIFIED"); // ausente ou desconhecido nunca vira confirmado
  assert.equal(mapLocationRow({ ...row, postal_code_status: "CONFIRMED" })?.postalCodeStatus, "CONFIRMED");
  assert.equal(mapLocationRow({ ...row, postal_code_status: "confirmed" })?.postalCodeStatus, "UNVERIFIED");
  assert.equal(mapLocationRow(null), null);
  assert.equal(mapLocationRow({ ...row, municipality_code: "x" }), null);
});
