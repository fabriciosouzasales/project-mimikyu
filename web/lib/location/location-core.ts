// CI-01A — Onde você coleciona: regras puras da localização do colecionador.
// Espelham as regras do banco (5408 set_my_collector_location): o banco é a autoridade; aqui só
// antecipamos o erro para a pessoa e normalizamos do mesmo jeito.

/** Só dígitos, no máximo 8. */
export function postalCodeDigits(raw: string): string {
  return raw.replace(/\D/g, "").slice(0, 8);
}

/** Máscara de digitação: "01310100" → "01310-100"; parcial "0131" → "0131". */
export function formatPostalCode(raw: string): string {
  const d = postalCodeDigits(raw);
  return d.length > 5 ? `${d.slice(0, 5)}-${d.slice(5)}` : d;
}

export type PostalCodeIssue = "EMPTY" | "INCOMPLETE" | "INVALID";

/** CEP brasileiro completo: 8 dígitos, não todos zero. */
export function validatePostalCode(raw: string): PostalCodeIssue | null {
  const trimmed = raw.trim();
  if (trimmed === "") return "EMPTY";
  if (!/^\d{5}-?\d{3}$/.test(trimmed)) {
    return /^[\d-]*$/.test(trimmed) && postalCodeDigits(trimmed).length < 8 ? "INCOMPLETE" : "INVALID";
  }
  return postalCodeDigits(trimmed) === "00000000" ? "INVALID" : null;
}

export const NEIGHBORHOOD_MIN = 2;
export const NEIGHBORHOOD_MAX = 80;

/** Apara e colapsa espaços (inclusive quebras de linha); preserva a grafia. */
export function normalizeNeighborhood(raw: string): string {
  return raw.normalize("NFC").replace(/\s+/g, " ").trim();
}

export type NeighborhoodIssue = "EMPTY" | "TOO_SHORT" | "TOO_LONG" | "NO_LETTER" | "FORBIDDEN_CHAR";

const LETTER = /[A-Za-zÀ-ÖØ-öø-ÿ]/;
// eslint-disable-next-line no-control-regex
const FORBIDDEN = /[\u0000-\u001f\u007f<>{}[\]\\@]/;

export function validateNeighborhood(raw: string): NeighborhoodIssue | null {
  const v = normalizeNeighborhood(raw);
  if (v === "") return "EMPTY";
  if (v.length < NEIGHBORHOOD_MIN) return "TOO_SHORT";
  if (v.length > NEIGHBORHOOD_MAX) return "TOO_LONG";
  if (FORBIDDEN.test(v)) return "FORBIDDEN_CHAR";
  if (!LETTER.test(v)) return "NO_LETTER";
  return null;
}

/** Chave de busca de município: mesma regra de name_search (5407). */
export function searchKey(raw: string): string {
  return raw.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase().replace(/\s+/g, " ").trim();
}

/** Escapa curingas de LIKE para uso em ilike. */
export function escapeLike(raw: string): string {
  return raw.replace(/[\\%_]/g, (c) => `\\${c}`);
}

export type MunicipalityOption = { code: number; name: string };

/** Prefixo primeiro, depois ordem alfabética pela chave. */
export function rankMunicipalities<T extends { name: string }>(items: T[], query: string): T[] {
  const q = searchKey(query);
  return [...items].sort((a, b) => {
    const ka = searchKey(a.name);
    const kb = searchKey(b.name);
    const pa = ka.startsWith(q) ? 0 : 1;
    const pb = kb.startsWith(q) ? 0 : 1;
    return pa - pb || ka.localeCompare(kb, "pt-BR") || a.name.localeCompare(b.name, "pt-BR");
  });
}

// ---------------------------------------------------------------------------
// Conferência do CEP (consulta externa) × seleção da pessoa

export type PostalLookup =
  | { kind: "found"; municipalityCode: number; stateAcronym: string; cityName: string; neighborhood: string | null }
  | { kind: "not_found" }
  | { kind: "unavailable" };

export type PostalCheck =
  | { status: "match" }
  | { status: "state_mismatch"; lookup: Extract<PostalLookup, { kind: "found" }> }
  | { status: "municipality_mismatch"; lookup: Extract<PostalLookup, { kind: "found" }> }
  | { status: "not_found" }
  | { status: "unverified" };

export function checkPostalAgainstSelection(
  lookup: PostalLookup,
  selection: { stateCode: number | null; municipalityCode: number | null },
): PostalCheck {
  if (lookup.kind === "unavailable") return { status: "unverified" };
  if (lookup.kind === "not_found") return { status: "not_found" };
  const lookupState = Math.trunc(lookup.municipalityCode / 100000);
  if (selection.stateCode !== null && selection.stateCode !== lookupState) return { status: "state_mismatch", lookup };
  if (selection.municipalityCode !== null && selection.municipalityCode !== lookup.municipalityCode) {
    return { status: "municipality_mismatch", lookup };
  }
  return { status: "match" };
}

// ---------------------------------------------------------------------------
// Erros do servidor (5408) → mensagem para a pessoa

export type LocationErrorCode =
  | "NOT_AUTHENTICATED"
  | "INVALID_STATE"
  | "INVALID_MUNICIPALITY"
  | "MUNICIPALITY_STATE_MISMATCH"
  | "INVALID_NEIGHBORHOOD"
  | "INVALID_POSTAL_CODE"
  | "AGE_RESTRICTED"
  | "UNAVAILABLE"
  | "UNKNOWN";

/** Classifica o erro do Supabase/PostgREST sem expor detalhes técnicos. */
export function classifyLocationError(error: { code?: string | null; message?: string | null } | null): LocationErrorCode {
  if (!error) return "UNKNOWN";
  const code = error.code ?? "";
  const message = (error.message ?? "").trim();
  // Função/tabela ainda não implantada (PGRST202/PGRST205, 42883/42P01): recurso indisponível neste ambiente.
  if (code === "PGRST202" || code === "PGRST205" || code === "42883" || code === "42P01") return "UNAVAILABLE";
  if (code === "28000") return "NOT_AUTHENTICATED";
  if (message === "AGE_RESTRICTED") return "AGE_RESTRICTED";
  if (code === "22023") {
    const known: LocationErrorCode[] = [
      "INVALID_STATE",
      "INVALID_MUNICIPALITY",
      "MUNICIPALITY_STATE_MISMATCH",
      "INVALID_NEIGHBORHOOD",
      "INVALID_POSTAL_CODE",
    ];
    return known.find((k) => message === k) ?? "UNKNOWN";
  }
  return "UNKNOWN";
}

export const LOCATION_ERROR_MESSAGES: Record<LocationErrorCode, string> = {
  NOT_AUTHENTICATED: "Sua sessão expirou. Entre novamente para salvar sua localização.",
  INVALID_STATE: "Escolha um estado da lista.",
  INVALID_MUNICIPALITY: "Escolha um município da lista.",
  MUNICIPALITY_STATE_MISMATCH: "O município escolhido não pertence a este estado.",
  INVALID_NEIGHBORHOOD: "Confira o bairro: use de 2 a 80 caracteres, com ao menos uma letra.",
  INVALID_POSTAL_CODE: "Informe um CEP com 8 dígitos.",
  AGE_RESTRICTED: "A localização com CEP está disponível a partir de 18 anos.",
  UNAVAILABLE: "O cadastro de localização ainda não está disponível. Tente novamente mais tarde.",
  UNKNOWN: "Não foi possível salvar agora. Tente novamente em instantes.",
};

export const NEIGHBORHOOD_MESSAGES: Record<NeighborhoodIssue, string> = {
  EMPTY: "Informe o bairro.",
  TOO_SHORT: "O bairro precisa ter ao menos 2 caracteres.",
  TOO_LONG: "Use no máximo 80 caracteres.",
  NO_LETTER: "O bairro precisa ter ao menos uma letra.",
  FORBIDDEN_CHAR: "Remova os caracteres < > { } [ ] \\ @.",
};

export const POSTAL_CODE_MESSAGES: Record<PostalCodeIssue, string> = {
  EMPTY: "Informe o CEP.",
  INCOMPLETE: "O CEP tem 8 dígitos.",
  INVALID: "CEP inválido. Use o formato 00000-000.",
};

/** Localização salva, como devolvida por get/set_my_collector_location. */
export type CollectorLocation = {
  countryCode: "BR";
  stateCode: number;
  stateAcronym: string;
  stateName: string;
  municipalityCode: number;
  municipalityName: string;
  neighborhood: string;
  postalCode: string; // 8 dígitos
  /**
   * Conferência geográfica do CEP no banco (5408 v1.1). O titular só grava "UNVERIFIED"; "CONFIRMED"
   * virá de uma reconferência no servidor (antes do CI-01B). Formato válido não é confirmação: a
   * Conexão Inteligente só pode usar equivalência por CEP/bairro quando "CONFIRMED".
   */
  postalCodeStatus: "UNVERIFIED" | "CONFIRMED";
  updatedAt: string;
};

export function mapLocationRow(row: Record<string, unknown> | null | undefined): CollectorLocation | null {
  if (!row) return null;
  const n = (v: unknown) => (typeof v === "number" ? v : Number(v));
  const s = (v: unknown) => (typeof v === "string" ? v : "");
  const location: CollectorLocation = {
    countryCode: "BR",
    stateCode: n(row.federative_unit_code),
    stateAcronym: s(row.federative_unit_acronym),
    stateName: s(row.federative_unit_name),
    municipalityCode: n(row.municipality_code),
    municipalityName: s(row.municipality_name),
    neighborhood: s(row.neighborhood),
    postalCode: s(row.postal_code),
    postalCodeStatus: row.postal_code_status === "CONFIRMED" ? "CONFIRMED" : "UNVERIFIED",
    updatedAt: s(row.updated_at),
  };
  if (!Number.isInteger(location.stateCode) || !Number.isInteger(location.municipalityCode)) return null;
  return location;
}

/** Estado inicial da seção "Onde você coleciona" (carregado no servidor). */
export type CollectorLocationInitial =
  | { status: "ready"; location: CollectorLocation | null }
  | { status: "unavailable" }
  | { status: "error" };
