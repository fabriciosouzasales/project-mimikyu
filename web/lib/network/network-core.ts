// CI-01B-1 — Rede de Conexão Inteligente: regras puras da participação (sem rede, sem banco).
// Espelho exato das funções internas da 5409 (network_nickname_*, network_missing_requirements,
// network_derived_status, network_effective_reach, network_transition). Os mesmos vetores
// (network-vectors.json) alimentam estes testes e a validação 5903 no banco — se um lado mudar sem o
// outro, um dos dois falha. A autoridade é o banco; isto antecipa a UX do CI-01B-3.

// ---- apelido (D-17) ----

export const NICKNAME_MIN = 3;
export const NICKNAME_MAX = 24;
export const NICKNAME_CHANGE_INTERVAL_DAYS = 30;

const ACCENTED = "ÀÁÂÃÄÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝàáâãäçèéêëìíîïñòóôõöùúûüýÿ";
const ACCENT_PLAIN = "AAAAACEEEEIIIINOOOOOUUUUYaaaaaceeeeiiiinooooouuuuyy";
const LETTER = `A-Za-z${ACCENTED}`;
const NICKNAME_SHAPE = new RegExp(`^[${LETTER}0-9]([${LETTER}0-9 ._-]*[${LETTER}0-9])?$`);
const HAS_LETTER = new RegExp(`[${LETTER}]`);

/**
 * Termos reservados (na forma da chave). Bloqueiam quando o apelido INTEIRO ou uma de suas PALAVRAS é o
 * termo; a marca ("mmkyu") bloqueia em qualquer posição. "Badminton" passa; "Admin Ash", "AdminAsh",
 * "Ad.min" e "Pikachu Oficial" não.
 */
export const RESERVED_NICKNAME_KEYS = [
  "mmkyu",
  "admin",
  "administrador",
  "moderador",
  "moderacao",
  "suporte",
  "oficiai", // "oficial" na forma da chave (l → i)
  "staff",
  "sistema",
] as const;
export const BRAND_NICKNAME_KEY = "mmkyu";
const WORD_LOWER = "a-z0-9àáâãäçèéêëìíîïñòóôõöùúûüýÿ";
const WORD_UPPER = "A-ZÀÁÂÃÄÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝ";
const CAMEL_BOUNDARY = new RegExp(`([${WORD_LOWER}])([${WORD_UPPER}])`, "g");

/** Palavras do apelido: separadas por espaço, ponto, sublinhado, hífen ou mudança minúscula → maiúscula. */
export function nicknameWords(normalized: string): string[] {
  return normalized.replace(CAMEL_BOUNDARY, "$1 $2").split(/[ ._-]+/).filter((w) => w !== "");
}

/** Status cujas participações reservam o apelido (rascunho em PREPARING não reserva). */
export const NICKNAME_RESERVING_STATUSES = ["ACTIVE", "PAUSED"] as const;

function translate(value: string, from: string, to: string): string {
  let out = "";
  for (const ch of value) {
    const i = from.indexOf(ch);
    out += i >= 0 ? to[i] : ch;
  }
  return out;
}

/** NFC, espaços aparados e colapsados. */
export function normalizeNickname(raw: string): string {
  return raw.normalize("NFC").replace(/\s+/g, " ").trim();
}

/**
 * Chave de unicidade: sem acento, minúsculas, sem espaço/ponto/sublinhado/hífen e com as trocas
 * visuais mais comuns (0→o, 1→i, l→i, 3→e, 5→s). "Ash.K", "ash k" e "A5HK" colidem de propósito.
 */
export function nicknameKey(raw: string): string {
  const plain = translate(normalizeNickname(raw), ACCENTED, ACCENT_PLAIN).toLowerCase();
  return translate(plain.replace(/[ ._-]/g, ""), "01l35", "oiies");
}

export type NicknameIssue =
  | "NICKNAME_LENGTH"
  | "NICKNAME_CHARACTERS"
  | "NICKNAME_NO_LETTER"
  | "NICKNAME_DIGITS"
  | "NICKNAME_RESERVED";

export function nicknameIssue(raw: string): NicknameIssue | null {
  const n = normalizeNickname(raw);
  const len = [...n].length;
  if (len < NICKNAME_MIN || len > NICKNAME_MAX) return "NICKNAME_LENGTH";
  if (!NICKNAME_SHAPE.test(n) || /[ ._-]{2,}/.test(n)) return "NICKNAME_CHARACTERS";
  if (!HAS_LETTER.test(n)) return "NICKNAME_NO_LETTER";
  if (/[0-9]{6,}/.test(n)) return "NICKNAME_DIGITS";
  const key = nicknameKey(n);
  const reserved: readonly string[] = RESERVED_NICKNAME_KEYS;
  if (
    reserved.includes(key) ||
    key.includes(BRAND_NICKNAME_KEY) ||
    nicknameWords(n).some((w) => reserved.includes(nicknameKey(w)))
  ) {
    return "NICKNAME_RESERVED";
  }
  return null;
}

/** Apelido igual ao username (mesma chave): permitido, mas o CI-01B-3 avisa que torna o titular identificável. */
export function nicknameMatchesUsername(nickname: string, username: string): boolean {
  return nicknameKey(nickname) === nicknameKey(username);
}

// ---- alcance (D-03) ----

// Do menor para o maior (D-03; COUNTRY = "Todo o Brasil", 5412). Entre dois participantes vale o menor (CI-04).
export const REACHES = ["NEIGHBORHOOD", "CITY", "REGION", "STATE", "COUNTRY"] as const;
export type Reach = (typeof REACHES)[number];
export const DEFAULT_REACH: Reach = "CITY";

/** Bairro só vale com CEP confirmado (CI-01B-2) e permissão de exibir bairro; senão, cidade. */
export function effectiveReach(reach: Reach, postalCodeStatus: string | null, showNeighborhood: boolean): Reach {
  if (reach === "NEIGHBORHOOD" && (postalCodeStatus !== "CONFIRMED" || !showNeighborhood)) return "CITY";
  return reach;
}

// ---- autorizações ----

export const REQUIRED_PURPOSES = ["TERMS_OF_USE", "PRIVACY_POLICY", "AGE_DECLARATION"] as const;
export const OPTIONAL_PURPOSES = ["WISHLIST_MATCHING", "SHOW_NEIGHBORHOOD", "SHOW_PHOTO"] as const;
export const CONSENT_PURPOSES = [...REQUIRED_PURPOSES, ...OPTIONAL_PURPOSES] as const;
export type ConsentPurpose = (typeof CONSENT_PURPOSES)[number];

// ---- elegibilidade ----

export type Requirement =
  | "EMAIL_NOT_CONFIRMED"
  | "LOCATION_MISSING"
  | "NICKNAME_MISSING"
  | "REACH_MISSING"
  | `${(typeof REQUIRED_PURPOSES)[number]}_UNAVAILABLE`
  | `${(typeof REQUIRED_PURPOSES)[number]}_MISSING`
  /** CI-03c-2b (5428): restrição individual vigente da moderação — nem ativa nem retoma enquanto durar. */
  | "NETWORK_RESTRICTED";

/**
 * O que falta para ativar, em ordem fixa. `published` = finalidades com versão publicada;
 * `granted` = finalidades autorizadas NA versão publicada vigente (versão antiga não conta).
 */
export function missingRequirements(input: {
  emailConfirmed: boolean;
  hasLocation: boolean;
  nickname: string | null;
  reach: string | null;
  published: readonly string[];
  granted: readonly string[];
}): Requirement[] {
  const out: Requirement[] = [];
  if (!input.emailConfirmed) out.push("EMAIL_NOT_CONFIRMED");
  if (!input.hasLocation) out.push("LOCATION_MISSING");
  if (!input.nickname || input.nickname.trim() === "") out.push("NICKNAME_MISSING");
  if (!input.reach) out.push("REACH_MISSING");
  for (const p of REQUIRED_PURPOSES) {
    if (!input.published.includes(p)) out.push(`${p}_UNAVAILABLE`);
    else if (!input.granted.includes(p)) out.push(`${p}_MISSING`);
  }
  return out;
}

// ---- estados ----

/** Persistidos: PREPARING, ACTIVE, PAUSED, LEFT. Ausência de registro = NOT_PARTICIPANT. */
export type PersistedStatus = "PREPARING" | "ACTIVE" | "PAUSED" | "LEFT";
/** RESTRICTED (CI-03c-2b, 5428): participante ativo ou pausado sob restrição individual da moderação (só a Rede). */
export type DerivedStatus = "NOT_PARTICIPANT" | PersistedStatus | "REQUIRES_ATTENTION" | "RESTRICTED";

/** Restrição individual vigente (dados do próprio titular): encerramento sem fim ou suspensão/cautelar até endsAt. */
export type NetworkRestriction = { kind: "TERMINATION" | "SUSPENSION" | "PRECAUTION"; endsAt: string | null };

export function derivedStatus(persisted: PersistedStatus | null, missing: readonly string[]): DerivedStatus {
  if (persisted === null) return "NOT_PARTICIPANT";
  if ((persisted === "ACTIVE" || persisted === "PAUSED") && missing.length > 0) return "REQUIRES_ATTENTION";
  return persisted;
}

export type NetworkAction = "SAVE_PROFILE" | "ACTIVATE" | "PAUSE" | "RESUME" | "LEAVE";

/** Próximo estado persistido, ou null se a transição não existe. ACTIVATE e RESUME ainda exigem elegibilidade. */
export function transition(current: PersistedStatus | null, action: NetworkAction): PersistedStatus | null {
  switch (current) {
    case null:
      return action === "SAVE_PROFILE" ? "PREPARING" : null;
    case "PREPARING":
      return action === "SAVE_PROFILE" ? "PREPARING" : action === "ACTIVATE" ? "ACTIVE" : action === "LEAVE" ? "LEFT" : null;
    case "ACTIVE":
      return action === "PAUSE" ? "PAUSED" : action === "LEAVE" ? "LEFT" : "ACTIVE";
    case "PAUSED":
      return action === "SAVE_PROFILE" || action === "PAUSE"
        ? "PAUSED"
        : action === "RESUME"
          ? "ACTIVE"
          : action === "LEAVE"
            ? "LEFT"
            : null;
    case "LEFT":
      return action === "SAVE_PROFILE" ? "PREPARING" : action === "LEAVE" ? "LEFT" : null;
  }
}

// ---- erros das funções do titular (5409) ----

export const NETWORK_ERROR_CODES = [
  "NOT_AUTHENTICATED",
  "NICKNAME_LENGTH",
  "NICKNAME_CHARACTERS",
  "NICKNAME_NO_LETTER",
  "NICKNAME_DIGITS",
  "NICKNAME_RESERVED",
  "NICKNAME_TAKEN",
  "NICKNAME_CHANGE_TOO_SOON",
  "INVALID_REACH",
  "INVALID_PURPOSE",
  "DOCUMENT_UNAVAILABLE",
  "DOCUMENT_VERSION_MISMATCH",
  "PARTICIPATION_NOT_STARTED",
  "INVALID_TRANSITION",
  "NOT_ELIGIBLE",
  "AGE_RESTRICTED",
] as const;
export type NetworkErrorCode = (typeof NETWORK_ERROR_CODES)[number] | "UNAVAILABLE" | "UNKNOWN";

export function classifyNetworkError(error: { code?: string | null; message?: string | null } | null): NetworkErrorCode {
  if (!error) return "UNKNOWN";
  const msg = (error.message ?? "").trim();
  if (error.code === "PGRST202" || error.code === "42883") return "UNAVAILABLE";
  if (error.code === "28000") return "NOT_AUTHENTICATED";
  const hit = NETWORK_ERROR_CODES.find((c) => msg === c);
  return hit ?? "UNKNOWN";
}

// ---- estado devolvido por get_my_network_status() e pelas transições (5409) ----

export type NetworkStatus = {
  status: DerivedStatus;
  persistedStatus: PersistedStatus | null;
  nickname: string | null;
  reach: Reach | null;
  effectiveReach: Reach | null;
  eligible: boolean;
  missing: Requirement[];
  documents: Partial<Record<ConsentPurpose, string>>;
  consents: Partial<Record<ConsentPurpose, { version: string; grantedAt: string; current: boolean }>>;
  emailConfirmed: boolean;
  hasLocation: boolean;
  postalCodeStatus: string | null;
  nicknameChangeAvailableAt: string | null;
  activatedAt: string | null;
  pausedAt: string | null;
  leftAt: string | null;
  /** Sempre false até CI-02, CI-03 e CI-04 homologados: participar não torna ninguém visível. */
  discoveryOpen: boolean;
  /** CI-03c-2b: restrição individual vigente (null sem restrição ou antes da 5428). */
  restriction?: NetworkRestriction | null;
  /** CI-03c-2b (A2): a saída atual foi o encerramento compulsório da moderação (não a saída voluntária). */
  leftByModeration?: boolean;
};

const DERIVED: readonly string[] = ["NOT_PARTICIPANT", "PREPARING", "ACTIVE", "PAUSED", "LEFT", "REQUIRES_ATTENTION", "RESTRICTED"];

function parseRestriction(raw: unknown): NetworkRestriction | null {
  if (!raw || typeof raw !== "object") return null;
  const r = raw as Record<string, unknown>;
  if (r.kind !== "TERMINATION" && r.kind !== "SUSPENSION" && r.kind !== "PRECAUTION") return null;
  return { kind: r.kind, endsAt: typeof r.ends_at === "string" ? r.ends_at : null };
}

/** Converte o jsonb do banco, recusando forma inesperada (null = tratar como indisponível). */
export function parseNetworkStatus(raw: unknown): NetworkStatus | null {
  if (!raw || typeof raw !== "object") return null;
  const o = raw as Record<string, unknown>;
  if (typeof o.status !== "string" || !DERIVED.includes(o.status) || !Array.isArray(o.missing)) return null;
  const str = (v: unknown) => (typeof v === "string" ? v : null);
  const consents: NetworkStatus["consents"] = {};
  if (o.consents && typeof o.consents === "object") {
    for (const [k, v] of Object.entries(o.consents as Record<string, Record<string, unknown>>)) {
      if ((CONSENT_PURPOSES as readonly string[]).includes(k) && v && typeof v.version === "string") {
        consents[k as ConsentPurpose] = { version: v.version, grantedAt: String(v.granted_at ?? ""), current: v.current === true };
      }
    }
  }
  const documents: NetworkStatus["documents"] = {};
  if (o.documents && typeof o.documents === "object") {
    for (const [k, v] of Object.entries(o.documents as Record<string, unknown>)) {
      if ((CONSENT_PURPOSES as readonly string[]).includes(k) && typeof v === "string") documents[k as ConsentPurpose] = v;
    }
  }
  return {
    status: o.status as DerivedStatus,
    persistedStatus: (str(o.persisted_status) as PersistedStatus | null) ?? null,
    nickname: str(o.nickname),
    reach: (str(o.reach) as Reach | null) ?? null,
    effectiveReach: (str(o.effective_reach) as Reach | null) ?? null,
    eligible: o.eligible === true,
    missing: (o.missing as unknown[]).filter((m): m is Requirement => typeof m === "string"),
    documents,
    consents,
    emailConfirmed: o.email_confirmed === true,
    hasLocation: o.has_location === true,
    postalCodeStatus: str(o.postal_code_status),
    nicknameChangeAvailableAt: str(o.nickname_change_available_at),
    activatedAt: str(o.activated_at),
    pausedAt: str(o.paused_at),
    leftAt: str(o.left_at),
    discoveryOpen: o.discovery_open === true,
    restriction: parseRestriction(o.restriction),
    leftByModeration: o.left_by_moderation === true,
  };
}
