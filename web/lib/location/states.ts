// CI-01A — Unidades federativas (IBGE). Mesmo conteúdo de public.geo_br_federative_unit (5407);
// gerado do retrato database/proposals/2026-12-05-ci-01a-collector-location/source/. Não editar à mão.

export type FederativeUnit = { code: number; acronym: string; name: string };

export const FEDERATIVE_UNITS: readonly FederativeUnit[] = [
  { code: 12, acronym: "AC", name: "Acre" },
  { code: 27, acronym: "AL", name: "Alagoas" },
  { code: 16, acronym: "AP", name: "Amapá" },
  { code: 13, acronym: "AM", name: "Amazonas" },
  { code: 29, acronym: "BA", name: "Bahia" },
  { code: 23, acronym: "CE", name: "Ceará" },
  { code: 53, acronym: "DF", name: "Distrito Federal" },
  { code: 32, acronym: "ES", name: "Espírito Santo" },
  { code: 52, acronym: "GO", name: "Goiás" },
  { code: 21, acronym: "MA", name: "Maranhão" },
  { code: 51, acronym: "MT", name: "Mato Grosso" },
  { code: 50, acronym: "MS", name: "Mato Grosso do Sul" },
  { code: 31, acronym: "MG", name: "Minas Gerais" },
  { code: 41, acronym: "PR", name: "Paraná" },
  { code: 25, acronym: "PB", name: "Paraíba" },
  { code: 15, acronym: "PA", name: "Pará" },
  { code: 26, acronym: "PE", name: "Pernambuco" },
  { code: 22, acronym: "PI", name: "Piauí" },
  { code: 24, acronym: "RN", name: "Rio Grande do Norte" },
  { code: 43, acronym: "RS", name: "Rio Grande do Sul" },
  { code: 33, acronym: "RJ", name: "Rio de Janeiro" },
  { code: 11, acronym: "RO", name: "Rondônia" },
  { code: 14, acronym: "RR", name: "Roraima" },
  { code: 42, acronym: "SC", name: "Santa Catarina" },
  { code: 28, acronym: "SE", name: "Sergipe" },
  { code: 35, acronym: "SP", name: "São Paulo" },
  { code: 17, acronym: "TO", name: "Tocantins" },
];

const BY_CODE = new Map(FEDERATIVE_UNITS.map((uf) => [uf.code, uf]));
const BY_ACRONYM = new Map(FEDERATIVE_UNITS.map((uf) => [uf.acronym, uf]));

export function federativeUnitByCode(code: number): FederativeUnit | null {
  return BY_CODE.get(code) ?? null;
}

export function federativeUnitByAcronym(acronym: string): FederativeUnit | null {
  return BY_ACRONYM.get(acronym.trim().toUpperCase()) ?? null;
}
