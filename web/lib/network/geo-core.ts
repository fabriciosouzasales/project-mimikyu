// CI-01B-2 — Rede de Conexão Inteligente: reconferência do CEP e distância aproximada (regras puras).
// Espelho exato das funções internas da 5410 (network_haversine_km, network_geo_uncertainty_km,
// network_distance_classify, network_distance_band, collector_postal_check_due). Os mesmos vetores
// (geo-vectors.json) alimentam estes testes e a validação 5904 no banco. A autoridade é o banco.
//
// RF-CI-GEO-01: distância geográfica APROXIMADA, em linha reta, entre referências derivadas das
// localidades cadastradas (hoje: o ponto de referência do MUNICÍPIO, IBGE). Nunca GPS, nunca endereço,
// nunca latitude/longitude ou CEP expostos; mesmo município nunca vira "0 km".

export const EARTH_RADIUS_KM = 6371.0088;

const rad = (deg: number) => (deg * Math.PI) / 180;
const round1 = (x: number) => Math.round(x * 10) / 10;

/** Distância em linha reta (grande círculo), em km. */
export function haversineKm(latA: number, lonA: number, latB: number, lonB: number): number {
  const dLat = rad(latB - latA);
  const dLon = rad(lonB - lonA);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(latA)) * Math.cos(rad(latB)) * Math.sin(dLon / 2) ** 2;
  return 2 * EARTH_RADIUS_KM * Math.asin(Math.min(1, Math.sqrt(h)));
}

/** Raio equivalente da área do município (km): incerteza de usar um único ponto para todo o território. */
export function uncertaintyKm(areaKm2: number): number {
  return Math.sqrt(areaKm2 / Math.PI);
}

export type ReferencePoint = { municipalityCode: number; latitude: number; longitude: number; areaKm2: number };

export type DistanceEstimate =
  | { available: false; reason: "REFERENCE_MISSING" }
  | {
      available: true;
      relation: "SAME_MUNICIPALITY";
      precision: "MUNICIPALITY";
      distanceKm: null;
      /** Teto aproximado (diâmetro equivalente): mesmo município NÃO significa distância zero. */
      upperBoundKm: number;
      confidence: "LOW";
    }
  | {
      available: true;
      relation: "DISTINCT_MUNICIPALITIES";
      precision: "MUNICIPALITY";
      distanceKm: number;
      uncertaintyKm: number;
      confidence: "NORMAL" | "LOW";
    };

/** Classifica a distância entre duas referências municipais. Sem referência, não inventa valor. */
export function classifyDistance(a: ReferencePoint | null, b: ReferencePoint | null): DistanceEstimate {
  if (!a || !b) return { available: false, reason: "REFERENCE_MISSING" };
  if (a.municipalityCode === b.municipalityCode) {
    return {
      available: true,
      relation: "SAME_MUNICIPALITY",
      precision: "MUNICIPALITY",
      distanceKm: null,
      upperBoundKm: round1(2 * uncertaintyKm(a.areaKm2)),
      confidence: "LOW",
    };
  }
  const d = haversineKm(a.latitude, a.longitude, b.latitude, b.longitude);
  const u = uncertaintyKm(a.areaKm2) + uncertaintyKm(b.areaKm2);
  return {
    available: true,
    relation: "DISTINCT_MUNICIPALITIES",
    precision: "MUNICIPALITY",
    distanceKm: round1(d),
    uncertaintyKm: round1(u),
    confidence: u >= d ? "LOW" : "NORMAL",
  };
}

/**
 * Faixa para EXIBIÇÃO futura (CI-04): nunca o número. Limiares propostos, revisáveis antes do CI-04
 * junto com os critérios quantitativos de D-16.
 */
export type DistanceBand = "SAME_CITY" | "UP_TO_25" | "UP_TO_50" | "UP_TO_100" | "UP_TO_250" | "OVER_250";

export function distanceBand(e: DistanceEstimate): DistanceBand | null {
  if (!e.available) return null;
  if (e.relation === "SAME_MUNICIPALITY") return "SAME_CITY";
  const d = e.distanceKm;
  if (d < 25) return "UP_TO_25";
  if (d < 50) return "UP_TO_50";
  if (d < 100) return "UP_TO_100";
  if (d < 250) return "UP_TO_250";
  return "OVER_250";
}

// ---- reconferência do CEP (política de quando consultar) ----

export const POSTAL_CHECK_RESULTS = ["CONFIRMED", "MISMATCH", "NOT_FOUND", "UNAVAILABLE"] as const;
export type PostalCheckResult = (typeof POSTAL_CHECK_RESULTS)[number];
export const POSTAL_CHECK_DAILY_LIMIT = 5;
export const POSTAL_CHECK_RETRY_HOURS = 6;
/** Reserva sem resultado: em andamento por até 5 min; depois conta como indisponível. */
export const POSTAL_CHECK_PENDING_MINUTES = 5;

export type PostalCheckDue =
  | { due: true; reason: "FIRST_CHECK" | "VALUES_CHANGED" | "RETRY" }
  | { due: false; reason: "LOCATION_MISSING" | "ALREADY_CONFIRMED" | "DAILY_LIMIT" | "NEEDS_CORRECTION" | "IN_PROGRESS" | "RETRY_LATER" };

export const POSTAL_CHECK_WINDOW_MS = 24 * 3600_000;

/** Janela MÓVEL: tentativas iniciadas há menos de 24 h (exatamente 24 h já não conta). */
export function attemptsInWindow(attempts: readonly number[], now: number): number {
  return attempts.filter((t) => now - t < POSTAL_CHECK_WINDOW_MS).length;
}

/** Reserva: poda o que já saiu da janela e acrescenta a tentativa de agora (mesma regra da 5410). */
export function reserveAttempt(attempts: readonly number[], now: number): number[] {
  return [...attempts.filter((t) => now - t < POSTAL_CHECK_WINDOW_MS)].sort((a, b) => a - b).concat(now);
}

/**
 * Decide se vale consultar o serviço externo agora. `last` = última consulta registrada (com os valores
 * consultados); `window` = janela móvel de 24 h de consultas do titular. Datas em ms.
 */
export function postalCheckDue(input: {
  hasLocation: boolean;
  status: string | null;
  postalCode: string | null;
  municipalityCode: number | null;
  last: { postalCode: string; municipalityCode: number; result: PostalCheckResult | "PENDING"; checkedAt: number } | null;
  /** Instantes (ms) das tentativas registradas; contam só as iniciadas nas 24 h anteriores a `now`. */
  attempts: readonly number[];
  now: number;
}): PostalCheckDue {
  if (!input.hasLocation) return { due: false, reason: "LOCATION_MISSING" };
  if (input.status === "CONFIRMED") return { due: false, reason: "ALREADY_CONFIRMED" };
  if (attemptsInWindow(input.attempts, input.now) >= POSTAL_CHECK_DAILY_LIMIT) return { due: false, reason: "DAILY_LIMIT" };
  const last = input.last;
  if (!last) return { due: true, reason: "FIRST_CHECK" };
  const same = last.postalCode === input.postalCode && last.municipalityCode === input.municipalityCode;
  if (!same) return { due: true, reason: "VALUES_CHANGED" };
  if (last.result === "MISMATCH" || last.result === "NOT_FOUND") return { due: false, reason: "NEEDS_CORRECTION" };
  if (last.result === "PENDING" && input.now - last.checkedAt < POSTAL_CHECK_PENDING_MINUTES * 60_000) {
    return { due: false, reason: "IN_PROGRESS" };
  }
  // Reserva sem resultado há mais de 5 min (falha depois da reserva) conta como indisponível.
  if ((last.result === "UNAVAILABLE" || last.result === "PENDING") && input.now - last.checkedAt < POSTAL_CHECK_RETRY_HOURS * 3600_000) {
    return { due: false, reason: "RETRY_LATER" };
  }
  return { due: true, reason: "RETRY" };
}

/** Resultado da consulta ao ViaCEP frente ao município declarado. O bairro nunca é conferido. */
export function postalCheckResult(
  lookup: { kind: "found"; municipalityCode: number } | { kind: "not_found" } | { kind: "unavailable" },
  declaredMunicipalityCode: number,
): PostalCheckResult {
  if (lookup.kind === "unavailable") return "UNAVAILABLE";
  if (lookup.kind === "not_found") return "NOT_FOUND";
  return lookup.municipalityCode === declaredMunicipalityCode ? "CONFIRMED" : "MISMATCH";
}
