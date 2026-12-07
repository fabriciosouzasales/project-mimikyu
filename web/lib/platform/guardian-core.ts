// Regularização assistida de contas existentes de menores (5415) — regras puras do formulário do suporte.
// A autoridade é o banco (admin_record_guardian_consent / admin_revoke_guardian_consent /
// admin_correct_user_birth_month); aqui só antecipamos a validação e traduzimos respostas.
//
// Procedimento (decisão do proprietário, 2026-12-07; sem parecer jurídico formal prévio): informação clara
// ao responsável (termo 2026-12), confirmação expressa por escrito, verificação razoável da condição de
// responsável e registro rastreável. A abertura no banco é a 5416 (platform_guardian_regularization_open()).

/** Requisitos que o suporte confirma antes de registrar faixa ou vínculo (todos obrigatórios). */
export const PROCEDURE_STEPS = [
  { id: "informed", label: "Termo do responsável (versão 2026-12) enviado ao responsável" },
  { id: "confirmed", label: "Confirmação expressa recebida por escrito, do e-mail do próprio responsável" },
  { id: "verified", label: "Condição de responsável verificada por um segundo canal (ex.: contato telefônico ou presencial)" },
] as const;
export type ProcedureStepId = (typeof PROCEDURE_STEPS)[number]["id"];

export function procedureComplete(checked: Partial<Record<ProcedureStepId, boolean>>): boolean {
  return PROCEDURE_STEPS.every((s) => checked[s.id] === true);
}

import type { AgeBand } from "./platform-core.ts";

/** Versão da minuta do termo do responsável (docs/domain-modeling/connections/legal/termo-responsavel-2026-12.md). */
export const GUARDIAN_TERM_VERSION = "2026-12";

export const RELATIONSHIPS = ["MOTHER", "FATHER", "LEGAL_GUARDIAN"] as const;
export type Relationship = (typeof RELATIONSHIPS)[number];
export const RELATIONSHIP_LABELS: Record<Relationship, string> = {
  MOTHER: "Mãe",
  FATHER: "Pai",
  LEGAL_GUARDIAN: "Responsável legal",
};

export const BAND_LABELS: Record<AgeBand, string> = {
  UNDER_12: "Menor de 12 anos",
  TEEN_12_16: "12 a 16 anos",
  MINOR_17: "17 anos",
  ADULT: "18 anos ou mais",
  UNKNOWN: "Não informada",
};

export type GuardianScope = "CHILD_CONSENT" | "TEEN_LINK";

/** Escopo do registro pela faixa (o banco decide igual); null = conta não precisa de responsável. */
export function guardianScopeFor(band: AgeBand): GuardianScope | null {
  return band === "UNDER_12" ? "CHILD_CONSENT" : band === "TEEN_12_16" ? "TEEN_LINK" : null;
}

export const SCOPE_LABELS: Record<GuardianScope, string> = {
  CHILD_CONSENT: "Consentimento específico do responsável (LGPD, art. 14 §1)",
  TEEN_LINK: "Vínculo com responsável (Lei 15.211/2025, art. 24)",
};

export type GuardianForm = {
  guardianName: string;
  guardianEmail: string;
  relationship: string;
  documentVersion: string;
  confirmedOn: string; // AAAA-MM-DD
  requestReference: string;
};

export type GuardianFormIssue =
  | "INVALID_GUARDIAN_NAME"
  | "INVALID_GUARDIAN_EMAIL"
  | "INVALID_RELATIONSHIP"
  | "INVALID_DOCUMENT_VERSION"
  | "INVALID_CONFIRMATION_DATE"
  | "INVALID_REQUEST_REFERENCE";

const EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;

/** Primeiro problema do formulário (mesmas regras do banco), ou null. `today` em AAAA-MM-DD (UTC). */
export function guardianFormIssue(f: GuardianForm, today: string): GuardianFormIssue | null {
  const name = f.guardianName.trim();
  if ([...name].length < 2 || [...name].length > 120) return "INVALID_GUARDIAN_NAME";
  const email = f.guardianEmail.trim().toLowerCase();
  if (email.length > 254 || !EMAIL.test(email)) return "INVALID_GUARDIAN_EMAIL";
  if (!(RELATIONSHIPS as readonly string[]).includes(f.relationship)) return "INVALID_RELATIONSHIP";
  if (!/^[A-Za-z0-9._-]{1,32}$/.test(f.documentVersion)) return "INVALID_DOCUMENT_VERSION";
  if (!/^\d{4}-\d{2}-\d{2}$/.test(f.confirmedOn) || f.confirmedOn > today) return "INVALID_CONFIRMATION_DATE";
  const ref = f.requestReference.trim();
  if (ref.length < 3 || ref.length > 200) return "INVALID_REQUEST_REFERENCE";
  return null;
}

export function reasonIssue(reason: string): boolean {
  const r = reason.trim();
  return r.length < 10 || r.length > 500;
}

// ---- consulta do suporte (admin_get_user_guardian_status) ----

export type GuardianLookup = {
  userId: string;
  username: string;
  displayName: string;
  age: { declared: boolean; birthYear: number | null; birthMonth: number | null; band: AgeBand; source: string | null };
  guardian: {
    guardianName: string;
    guardianEmail: string;
    relationship: Relationship;
    scope: GuardianScope;
    documentVersion: string;
    confirmedOn: string;
    requestReference: string;
    recordedAt: string;
  } | null;
  history: number;
  regularizationOpen: boolean;
};

const BANDS: readonly string[] = ["UNDER_12", "TEEN_12_16", "MINOR_17", "ADULT", "UNKNOWN"];

export function parseGuardianLookup(raw: unknown): GuardianLookup | null {
  if (!raw || typeof raw !== "object") return null;
  const o = raw as Record<string, unknown>;
  const a = o.age as Record<string, unknown> | undefined;
  if (typeof o.user_id !== "string" || !a || typeof a.band !== "string" || !BANDS.includes(a.band)) return null;
  const g = o.guardian as Record<string, unknown> | null | undefined;
  const num = (v: unknown) => (typeof v === "number" ? v : null);
  return {
    userId: o.user_id,
    username: String(o.username ?? ""),
    displayName: String(o.display_name ?? ""),
    age: {
      declared: a.declared === true,
      birthYear: num(a.birth_year),
      birthMonth: num(a.birth_month),
      band: a.band as AgeBand,
      source: typeof a.source === "string" ? a.source : null,
    },
    guardian:
      g && typeof g === "object"
        ? {
            guardianName: String(g.guardian_name ?? ""),
            guardianEmail: String(g.guardian_email ?? ""),
            relationship: String(g.relationship ?? "") as Relationship,
            scope: String(g.scope ?? "") as GuardianScope,
            documentVersion: String(g.document_version ?? ""),
            confirmedOn: String(g.confirmed_on ?? ""),
            requestReference: String(g.request_reference ?? ""),
            recordedAt: String(g.recorded_at ?? ""),
          }
        : null,
    history: typeof o.history === "number" ? o.history : 0,
    regularizationOpen: o.regularization_open === true,
  };
}

// ---- mensagens ----

export const GUARDIAN_ERROR_MESSAGES: Record<string, string> = {
  NOT_AUTHORIZED: "Acesso restrito a administradores.",
  USER_NOT_FOUND: "Não encontramos uma conta com esse nome de usuário.",
  REGULARIZATION_CLOSED: "A regularização assistida está fechada no momento.",
  AGE_MISSING: "Registre primeiro a faixa etária confirmada pelo responsável.",
  GUARDIAN_NOT_REQUIRED: "Esta conta não precisa de responsável (17 anos ou mais).",
  GUARDIAN_ALREADY_ACTIVE: "Já existe um vínculo ativo para esta conta. Revogue-o antes de registrar outro.",
  GUARDIAN_NOT_FOUND: "Não há vínculo ativo para revogar.",
  GUARDIAN_EMAIL_IS_ACCOUNT: "O e-mail do responsável não pode ser o mesmo da conta do menor.",
  INVALID_GUARDIAN_NAME: "Informe o nome do responsável (2 a 120 caracteres).",
  INVALID_GUARDIAN_EMAIL: "Informe um e-mail válido do responsável.",
  INVALID_RELATIONSHIP: "Escolha a relação com o menor.",
  INVALID_DOCUMENT_VERSION: "Informe a versão do termo aceito.",
  INVALID_CONFIRMATION_DATE: "Informe a data da confirmação escrita (não pode ser futura).",
  INVALID_REQUEST_REFERENCE: "Informe a referência do pedido (3 a 200 caracteres).",
  INVALID_REASON: "Descreva o motivo (10 a 500 caracteres).",
  INVALID_BIRTH_MONTH: "Confira o mês e o ano de nascimento.",
  UNAVAILABLE: "Recurso ainda não disponível neste ambiente.",
  UNKNOWN: "Não foi possível concluir agora. Tente novamente.",
};

export function guardianErrorMessage(error: { code?: string | null; message?: string | null } | null): string {
  if (!error) return GUARDIAN_ERROR_MESSAGES.UNKNOWN!;
  if (error.code === "PGRST202" || error.code === "42883") return GUARDIAN_ERROR_MESSAGES.UNAVAILABLE!;
  const m = (error.message ?? "").trim();
  return GUARDIAN_ERROR_MESSAGES[m] ?? GUARDIAN_ERROR_MESSAGES.UNKNOWN!;
}
