// CI-03c-2a — regras puras das denúncias e da moderação (5427). Sem React e sem ações de servidor (node --test).
//
// - O navegador nunca envia nem recebe id de usuário: denuncia a partir da referência que a tela já tem e acompanha
//   pela referência opaca da própria denúncia. A moderação vê "Denunciante N", nunca ids.
// - Parsers estritos: chave inesperada (ex.: um id de usuário) = resposta rejeitada.

import { isUuid } from "./opportunities-core.ts";

export const REPORT_CATEGORIES = ["HARASSMENT", "FRAUD", "OFFENSIVE", "SPAM", "PERSONAL_DATA", "OTHER"] as const;
export type ReportCategory = (typeof REPORT_CATEGORIES)[number];
export const REPORT_DETAILS_MAX = 500;
export const JUSTIFICATION_MIN = 10;
export const JUSTIFICATION_MAX = 500;

export const CATEGORY_LABEL: Record<ReportCategory, string> = {
  HARASSMENT: "Assédio, ameaças ou intimidação",
  FRAUD: "Fraude, golpe ou tentativa de fraude",
  OFFENSIVE: "Conteúdo ofensivo ou discriminatório",
  SPAM: "Spam ou contato comercial indesejado",
  PERSONAL_DATA: "Compartilhamento indevido de dados pessoais",
  OTHER: "Outros comportamentos contrários às regras da comunidade",
};

export type ReportContext = "CONNECTION" | "REQUEST" | "OPPORTUNITY";
export type ReportStatus = "RECEIVED" | "NOT_FOUND" | "LIMIT" | "INVALID" | "UNEXPECTED" | "FAILED" | "NOT_DEPLOYED";
export type ReportResult = { status: ReportStatus; reportId: string | null };

export function isReportCategory(v: unknown): v is ReportCategory {
  return typeof v === "string" && (REPORT_CATEGORIES as readonly string[]).includes(v);
}

export function validateDetails(details: string): "OK" | "TOO_LONG" {
  return details.trim().length > REPORT_DETAILS_MAX ? "TOO_LONG" : "OK";
}

export function validJustification(text: string): boolean {
  const n = text.trim().length;
  return n >= JUSTIFICATION_MIN && n <= JUSTIFICATION_MAX;
}

function exactKeys(o: object, keys: string[]): boolean {
  return Object.keys(o).sort().join(",") === [...keys].sort().join(",");
}

export function parseReport(raw: unknown): ReportResult {
  if (typeof raw !== "object" || raw === null) return { status: "UNEXPECTED", reportId: null };
  const r = raw as { status?: unknown; report_id?: unknown };
  if (r.status === "RECEIVED") {
    return exactKeys(r, ["status", "report_id"]) && isUuid(r.report_id) ? { status: "RECEIVED", reportId: r.report_id } : { status: "UNEXPECTED", reportId: null };
  }
  if (r.status === "NOT_FOUND" || r.status === "LIMIT" || r.status === "INVALID") return { status: r.status, reportId: null };
  return { status: "UNEXPECTED", reportId: null };
}

export type MyReportStatus = "RECEIVED" | "IN_REVIEW" | "CONCLUDED";
export type MyReport = { reportId: string; target: "MESSAGE" | "COLLECTOR"; category: ReportCategory; status: MyReportStatus; createdAt: string; updatedAt: string };
export type MyReportsResult = { kind: "list"; reports: MyReport[]; hasMore: boolean } | { kind: "issue"; issue: "FAILED" | "NOT_DEPLOYED" | "UNEXPECTED" };

const MY_STATUS = ["RECEIVED", "IN_REVIEW", "CONCLUDED"];

export function parseMyReports(raw: unknown): MyReportsResult {
  if (typeof raw !== "object" || raw === null) return { kind: "issue", issue: "UNEXPECTED" };
  const r = raw as { status?: unknown; reports?: unknown; has_more?: unknown };
  if (r.status !== "OK" || !Array.isArray(r.reports) || typeof r.has_more !== "boolean") return { kind: "issue", issue: "UNEXPECTED" };
  const reports: MyReport[] = [];
  for (const x of r.reports) {
    if (typeof x !== "object" || x === null || !exactKeys(x, ["report_id", "target", "category", "status", "created_at", "updated_at"])) {
      return { kind: "issue", issue: "UNEXPECTED" };
    }
    const i = x as Record<string, unknown>;
    if (!isUuid(i.report_id) || (i.target !== "MESSAGE" && i.target !== "COLLECTOR") || !isReportCategory(i.category)
        || typeof i.status !== "string" || !MY_STATUS.includes(i.status) || typeof i.created_at !== "string" || typeof i.updated_at !== "string") {
      return { kind: "issue", issue: "UNEXPECTED" };
    }
    reports.push({ reportId: i.report_id, target: i.target, category: i.category, status: i.status as MyReportStatus,
                   createdAt: i.created_at, updatedAt: i.updated_at });
  }
  return { kind: "list", reports, hasMore: r.has_more };
}

export const MY_STATUS_LABEL: Record<MyReportStatus, string> = {
  RECEIVED: "Recebida",
  IN_REVIEW: "Em análise",
  CONCLUDED: "Concluída",
};

export function reportResultCopy(r: ReportResult): { tone: "info" | "warning"; title: string; text: string } {
  switch (r.status) {
    case "RECEIVED":
      return { tone: "info", title: "Denúncia recebida", text: "Vamos analisar. Você acompanha o andamento em Configurações → Rede → Minhas denúncias." };
    case "LIMIT":
      return { tone: "warning", title: "Muitas denúncias em pouco tempo", text: "Tente mais tarde. Se for urgente, escreva para suporte@mmkyu.com.br." };
    case "NOT_FOUND":
      return { tone: "warning", title: "Não foi possível denunciar aqui", text: "Este conteúdo não está mais disponível para você." };
    case "INVALID":
      return { tone: "warning", title: "Confira a denúncia", text: "Escolha uma categoria e use até 500 caracteres na descrição." };
    case "NOT_DEPLOYED":
      return { tone: "warning", title: "Denúncias ainda não disponíveis", text: "Esta opção chega com a próxima etapa da Rede." };
    default:
      return { tone: "warning", title: "Não foi possível enviar", text: "Tente de novo em instantes." };
  }
}

/** Aviso exibido antes do envio (D3, D5): sem prometer anonimato absoluto nem resposta em tempo real. */
export const REPORT_NOTICE = [
  "Guardamos uma cópia do que você denunciar (no caso de uma mensagem, ela e até cinco anteriores da conversa) só para a análise, por tempo limitado.",
  "O MMKYU não informa ao outro colecionador quem fez a denúncia. Ainda assim, pelo contexto, ele pode deduzir.",
  "A análise não é imediata. Denunciar não bloqueia — você pode bloquear separadamente.",
];

// ---------------------------------------------------------------- moderação
export type Priority = "CRITICAL" | "HIGH" | "NORMAL";
export const PRIORITY_LABEL: Record<Priority, string> = { CRITICAL: "Crítica", HIGH: "Alta", NORMAL: "Normal" };
export type CaseStatus = "OPEN" | "IN_REVIEW" | "CLOSED";
export const CASE_STATUS_LABEL: Record<CaseStatus, string> = { OPEN: "Aberto", IN_REVIEW: "Em apuração", CLOSED: "Encerrado" };

export type CaseRow = {
  caseId: string;
  status: CaseStatus;
  priority: Priority;
  categories: ReportCategory[];
  reports: number;
  independentReporters: number;
  createdAt: string;
  lastReportAt: string;
};

export function parseCaseList(raw: unknown): { kind: "list"; cases: CaseRow[]; hasMore: boolean } | { kind: "denied" } | { kind: "issue" } {
  if (typeof raw !== "object" || raw === null) return { kind: "issue" };
  const r = raw as { status?: unknown; cases?: unknown; has_more?: unknown };
  if (r.status === "NOT_MODERATOR") return { kind: "denied" };
  if (r.status !== "OK" || !Array.isArray(r.cases)) return { kind: "issue" };
  const cases: CaseRow[] = [];
  for (const x of r.cases) {
    const i = x as Record<string, unknown>;
    if (typeof x !== "object" || x === null || !isUuid(i.case_id) || typeof i.status !== "string" || typeof i.priority !== "string") return { kind: "issue" };
    if (Object.keys(i).some((k) => /(_id$|nickname|details|body)/.test(k) && k !== "case_id")) return { kind: "issue" };
    cases.push({
      caseId: i.case_id,
      status: i.status as CaseStatus,
      priority: i.priority as Priority,
      categories: (Array.isArray(i.categories) ? i.categories : []).filter(isReportCategory),
      reports: Number(i.reports ?? 0),
      independentReporters: Number(i.independent_reporters ?? 0),
      createdAt: String(i.created_at ?? ""),
      lastReportAt: String(i.last_report_at ?? ""),
    });
  }
  return { kind: "list", cases, hasMore: r.has_more === true };
}

export function moderationStatusCopy(status: unknown): string | null {
  switch (status) {
    case "JUSTIFICATION_REQUIRED":
      return `Informe uma justificativa (de ${JUSTIFICATION_MIN} a ${JUSTIFICATION_MAX} caracteres). Ela fica registrada.`;
    case "NOT_MODERATOR":
      return "Seu usuário não tem o papel de moderação da Rede.";
    case "NOT_AUTHORIZED":
      return "Identificar denunciantes exige autorização adicional.";
    case "NOT_FOUND":
      return "Não disponível: o caso precisa estar em apuração e a denúncia deve pertencer a ele.";
    case "INVALID":
      return "Dados inválidos.";
    default:
      return null;
  }
}

/**
 * Papel de moderação do próprio titular (moderation_whoami, 5427; revisão desde a 5428). Qualquer forma inesperada =
 * sem papel. Revisar exige ser moderador (o banco garante; aqui só se reflete).
 */
export type ModerationRole = { isModerator: boolean; canIdentify: boolean; canReview: boolean };
export function parseModerationRole(raw: unknown): ModerationRole {
  if (typeof raw !== "object" || raw === null || Array.isArray(raw)) return { isModerator: false, canIdentify: false, canReview: false };
  const d = raw as { is_moderator?: unknown; can_identify_reporters?: unknown; can_review_appeals?: unknown };
  const isModerator = d.is_moderator === true;
  return { isModerator, canIdentify: isModerator && d.can_identify_reporters === true, canReview: isModerator && d.can_review_appeals === true };
}
