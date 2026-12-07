// Cadastro geral — documentos da plataforma e perfil etário (puro, sem rede).
// Espelho exato das regras internas da 5413 (platform_age_years, platform_age_band, platform_birth_issue);
// os mesmos vetores (age-vectors.json) alimentam estes testes e o POST do pacote. A autoridade é o banco.
//
// Política etária aprovada (contrato CI-01 §18): cadastro a partir de 12 anos; 12–16 com vínculo de
// responsável (pendente: enquanto isso a conta fica bloqueada); 17 com proteções; 18+ completo. Só mês e
// ano de nascimento: o aniversário conta no último dia do mês, então a faixa muda no 1º dia do mês seguinte.

export const MINIMUM_AGE = 12;
export const GUARDIAN_MAX_AGE = 16;
export const ADULT_AGE = 18;

/**
 * Cadastro de 12–16 anos (exige vínculo com responsável): fechado até o fluxo parental existir (espelho de
 * platform_minor_signup_open() = false na 5413). 17 anos cadastra com as proteções da faixa. Abrir exige nova
 * migration revisada E esta constante.
 */
export const MINOR_SIGNUP_OPEN = false;

export type AgeBand = "UNDER_12" | "TEEN_12_16" | "MINOR_17" | "ADULT" | "UNKNOWN";
export type BirthIssue = "BIRTH_MONTH_REQUIRED" | "INVALID_BIRTH_MONTH" | "UNDER_MINIMUM_AGE";

type DateParts = { year: number; month: number };

/** Ano e mês de uma data ISO (AAAA-MM-DD). */
export function datePartsOf(iso: string): DateParts {
  const [y, m] = iso.split("-").map(Number);
  return { year: y!, month: m! };
}

/** Hoje em UTC — o mesmo calendário de current_date no banco (Supabase em UTC). */
export function todayParts(now: Date = new Date()): DateParts {
  return { year: now.getUTCFullYear(), month: now.getUTCMonth() + 1 };
}

/** Lê um inteiro de formulário ("2010" → 2010); vazio ou inválido → null. */
export function parseFormInt(value: unknown): number | null {
  const s = String(value ?? "").trim();
  return /^[0-9]{1,4}$/.test(s) ? Number(s) : null;
}

/** Idade em anos completos, contando o aniversário no último dia do mês de nascimento. */
export function ageYears(year: number | null, month: number | null, on: DateParts): number | null {
  if (year === null || month === null || month < 1 || month > 12) return null;
  return Math.floor((on.year * 12 + on.month - (year * 12 + month) - 1) / 12);
}

export function ageBand(age: number | null): AgeBand {
  if (age === null) return "UNKNOWN";
  if (age < MINIMUM_AGE) return "UNDER_12";
  if (age <= GUARDIAN_MAX_AGE) return "TEEN_12_16";
  if (age < ADULT_AGE) return "MINOR_17";
  return "ADULT";
}

export function birthIssue(year: number | null, month: number | null, on: DateParts): BirthIssue | null {
  if (year === null || month === null) return "BIRTH_MONTH_REQUIRED";
  if (month < 1 || month > 12 || year < 1900 || year > on.year || year * 12 + month > on.year * 12 + on.month) {
    return "INVALID_BIRTH_MONTH";
  }
  if ((ageYears(year, month, on) ?? 0) < MINIMUM_AGE) return "UNDER_MINIMUM_AGE";
  return null;
}

/** Recusa do cadastro (antecipa o gatilho da 5413): problema na data ou menor de 18 com cadastro de menores fechado. */
export type SignupAgeRefusal = BirthIssue | "MINOR_SIGNUP_CLOSED";

export function signupAgeRefusal(year: number | null, month: number | null, on: DateParts, minorSignupOpen = MINOR_SIGNUP_OPEN): SignupAgeRefusal | null {
  const issue = birthIssue(year, month, on);
  if (issue) return issue;
  if (ageBand(ageYears(year, month, on)) === "TEEN_12_16" && !minorSignupOpen) return "MINOR_SIGNUP_CLOSED";
  return null;
}

export const SIGNUP_AGE_MESSAGES: Record<SignupAgeRefusal, string> = {
  BIRTH_MONTH_REQUIRED: "Informe o mês e o ano de nascimento.",
  INVALID_BIRTH_MONTH: "Confira o mês e o ano de nascimento.",
  UNDER_MINIMUM_AGE: "O MMKYU Collector está disponível a partir de 12 anos.",
  MINOR_SIGNUP_CLOSED:
    "O cadastro de 12 a 16 anos estará disponível em breve, com a participação de um responsável. Por enquanto, a conta precisa ser de quem tem 17 anos ou mais.",
};

/** Anos oferecidos no formulário: de (ano atual − 12) até 1900, do mais recente ao mais antigo. */
export function birthYearOptions(on: DateParts): number[] {
  const out: number[] = [];
  for (let y = on.year - MINIMUM_AGE; y >= 1900; y--) out.push(y);
  return out;
}

export const MONTH_LABELS = [
  "Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho",
  "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro",
] as const;

// ---- documentos gerais ----

export const PLATFORM_PURPOSES = ["GENERAL_TERMS", "PRIVACY_POLICY"] as const;
export type PlatformPurpose = (typeof PLATFORM_PURPOSES)[number];

/** Versão preliminar das minutas em revisão jurídica (docs/domain-modeling/connections/legal/). Não aceitável. */
export const PRELIMINARY_PLATFORM_VERSION = "2026-12";

/**
 * Textos aprovados e incorporados ao site: versão → endereço público do texto. VAZIO até a aprovação
 * jurídica. Trava dupla (mesma regra da Rede): um documento só é exigido/aceitável na interface quando o
 * banco tem a versão PUBLICADA e ela consta aqui.
 */
export type ApprovedPlatformDocuments = Record<PlatformPurpose, Readonly<Record<string, string>>>;
export const APPROVED_PLATFORM_DOCUMENTS: ApprovedPlatformDocuments = { GENERAL_TERMS: {}, PRIVACY_POLICY: {} };

export const PLATFORM_DOCUMENTS: Record<PlatformPurpose, { title: string; act: "ACCEPT" | "ACKNOWLEDGE"; checkbox: string }> = {
  GENERAL_TERMS: { title: "Termos Gerais de Uso", act: "ACCEPT", checkbox: "Li e aceito os Termos Gerais de Uso" },
  PRIVACY_POLICY: { title: "Política de privacidade", act: "ACKNOWLEDGE", checkbox: "Li a Política de privacidade" },
};

export type AcceptableDocument = { purpose: PlatformPurpose; version: string; href: string };

/**
 * Documentos a apresentar para aceite: só quando os DOIS estão publicados no banco e aprovados no site
 * (o aceite é um par, como em accept_my_platform_documents). Senão, null: nada a exigir nem registrar.
 */
export function acceptableDocuments(
  published: Partial<Record<string, string>>,
  approved: ApprovedPlatformDocuments = APPROVED_PLATFORM_DOCUMENTS,
): AcceptableDocument[] | null {
  const out: AcceptableDocument[] = [];
  for (const purpose of PLATFORM_PURPOSES) {
    const version = published[purpose];
    const href = version ? approved[purpose][version] : undefined;
    if (!version || !href) return null;
    out.push({ purpose, version, href });
  }
  return out;
}

// ---- estado devolvido por get_my_platform_status() (5413) ----

export type PlatformStatus = {
  age: { declared: boolean; birthYear: number | null; birthMonth: number | null; band: AgeBand };
  documents: Partial<Record<PlatformPurpose, string>>;
  acceptances: Partial<Record<PlatformPurpose, { version: string; acceptedAt: string; current: boolean }>>;
  missing: string[];
  capabilities: { collection: boolean; location: boolean; publicSharing: boolean; network: boolean };
};

const BANDS: readonly string[] = ["UNDER_12", "TEEN_12_16", "MINOR_17", "ADULT", "UNKNOWN"];

/** Converte o jsonb do banco; forma inesperada → null (tratar como indisponível). Capacidades ausentes = false. */
export function parsePlatformStatus(raw: unknown): PlatformStatus | null {
  if (!raw || typeof raw !== "object") return null;
  const o = raw as Record<string, unknown>;
  const age = o.age as Record<string, unknown> | undefined;
  if (!age || typeof age !== "object" || typeof age.band !== "string" || !BANDS.includes(age.band) || !Array.isArray(o.missing)) return null;
  const num = (v: unknown) => (typeof v === "number" ? v : null);
  const documents: PlatformStatus["documents"] = {};
  const acceptances: PlatformStatus["acceptances"] = {};
  for (const p of PLATFORM_PURPOSES) {
    const d = (o.documents as Record<string, unknown> | undefined)?.[p];
    if (typeof d === "string") documents[p] = d;
    const a = (o.acceptances as Record<string, Record<string, unknown>> | undefined)?.[p];
    if (a && typeof a.version === "string") acceptances[p] = { version: a.version, acceptedAt: String(a.accepted_at ?? ""), current: a.current === true };
  }
  const c = (o.capabilities ?? {}) as Record<string, unknown>;
  return {
    age: { declared: age.declared === true, birthYear: num(age.birth_year), birthMonth: num(age.birth_month), band: age.band as AgeBand },
    documents,
    acceptances,
    missing: (o.missing as unknown[]).filter((m): m is string => typeof m === "string"),
    capabilities: {
      collection: c.collection === true,
      location: c.location === true,
      publicSharing: c.public_sharing === true,
      network: c.network === true,
    },
  };
}

/**
 * O que a tela "Antes de continuar" precisa pedir. Documentos só entram quando aceitáveis (trava dupla);
 * "*_UNAVAILABLE" não exige nada. Faixas sem acesso (menor de 12, 12–16 sem responsável) bloqueiam.
 */
export type PlatformGate =
  | { kind: "none" }
  | { kind: "age" }
  | { kind: "documents"; documents: AcceptableDocument[] }
  | { kind: "blocked"; reason: "UNDER_MINIMUM_AGE" | "GUARDIAN_REQUIRED" };

export function platformGate(status: PlatformStatus | null, approved: ApprovedPlatformDocuments = APPROVED_PLATFORM_DOCUMENTS): PlatformGate {
  if (!status) return { kind: "none" };
  const missing = new Set(status.missing);
  if (missing.has("AGE_MISSING")) return { kind: "age" };
  if (missing.has("UNDER_MINIMUM_AGE")) return { kind: "blocked", reason: "UNDER_MINIMUM_AGE" };
  if (missing.has("GUARDIAN_REQUIRED")) return { kind: "blocked", reason: "GUARDIAN_REQUIRED" };
  if (PLATFORM_PURPOSES.some((p) => missing.has(`${p}_MISSING`))) {
    const docs = acceptableDocuments(status.documents, approved);
    if (docs) return { kind: "documents", documents: docs };
  }
  return { kind: "none" };
}

// ---- erros das funções (5413/5414) ----

/** Recusa AGE_RESTRICTED (5414): localização com CEP, coleção pública e Rede só a partir de 18 anos. */
export const AGE_RESTRICTED_MESSAGE = "Este recurso está disponível a partir de 18 anos.";

export function isAgeRestricted(error: { message?: string | null } | null | undefined): boolean {
  return (error?.message ?? "").trim() === "AGE_RESTRICTED";
}

export const PLATFORM_ERROR_CODES = [
  "NOT_AUTHENTICATED",
  "INVALID_BIRTH_MONTH",
  "UNDER_MINIMUM_AGE",
  "AGE_ALREADY_DECLARED",
  "DOCUMENT_UNAVAILABLE",
  "DOCUMENT_VERSION_MISMATCH",
  "AGE_RESTRICTED",
] as const;
export type PlatformErrorCode = (typeof PLATFORM_ERROR_CODES)[number] | "UNAVAILABLE" | "UNKNOWN";

export function classifyPlatformError(error: { code?: string | null; message?: string | null } | null): PlatformErrorCode {
  if (!error) return "UNKNOWN";
  if (error.code === "PGRST202" || error.code === "42883") return "UNAVAILABLE";
  if (error.code === "28000") return "NOT_AUTHENTICATED";
  const msg = (error.message ?? "").trim();
  return PLATFORM_ERROR_CODES.find((c) => c === msg) ?? "UNKNOWN";
}

export const PLATFORM_ERROR_MESSAGES: Record<PlatformErrorCode, string> = {
  NOT_AUTHENTICATED: "Sua sessão expirou. Entre novamente para continuar.",
  INVALID_BIRTH_MONTH: "Confira o mês e o ano de nascimento.",
  UNDER_MINIMUM_AGE: "O MMKYU Collector está disponível a partir de 12 anos.",
  AGE_ALREADY_DECLARED: "Sua faixa etária já foi registrada. Para corrigir, fale com suporte@mmkyu.com.br.",
  DOCUMENT_UNAVAILABLE: "Os documentos ainda não estão disponíveis. Tente novamente mais tarde.",
  DOCUMENT_VERSION_MISMATCH: "Os documentos foram atualizados. Recarregue a página para ver a versão vigente.",
  AGE_RESTRICTED: AGE_RESTRICTED_MESSAGE,
  UNAVAILABLE: "Não foi possível concluir agora. Tente novamente mais tarde.",
  UNKNOWN: "Não foi possível concluir agora. Tente novamente.",
};
