"use server";

// CI-03c-2b — ações de decisão e revisão da moderação da Rede (5428). A autoridade é do banco: papel de moderador,
// revisor independente (diferente de quem decidiu e fora das partes), conflito de interesses, vigências e prazos.
// Aqui só se valida o formato. Nenhum id de usuário; logs sem conteúdo nem fundamentação.

import { isUuid } from "@/lib/conexao/opportunities-core";
import { isReportCategory } from "@/lib/conexao/reporting-core";
import {
  DECISION_KINDS,
  type DecisionKind,
  type DecisionOptions,
  PRECAUTION_MAX_DAYS,
  REDUCIBLE_TO,
  type ReviewItem,
  parseDecisionOptions,
  parseReviews,
  validRationale,
} from "@/lib/conexao/sanctions-core";
import { createClient } from "@/lib/supabase/server";

function logFailure(fn: string, startedAt: number, code: string | null) {
  console.error(JSON.stringify({ scope: "sanctions-moderation", fn, ms: Date.now() - startedAt, code: code ?? "BAD_SHAPE" }));
}

async function rpc(fn: string, args: Record<string, unknown>): Promise<{ ok: true; data: unknown } | { ok: false; status: string }> {
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc(fn, args);
  if (error) {
    logFailure(fn, startedAt, error.code ?? null);
    return { ok: false, status: error.code === "PGRST202" || error.code === "42883" ? "NOT_DEPLOYED" : "FAILED" };
  }
  return { ok: true, data };
}

/** Status do banco; recusa do texto comunicado vira "PUBLIC_TEXT_REJECTED:<motivo>" (sem ecoar o texto). */
function statusOf(r: { ok: true; data: unknown } | { ok: false; status: string }): string {
  if (!r.ok) return r.status;
  const d = r.data as { status?: unknown; reason?: unknown } | null;
  if (typeof d !== "object" || d === null || typeof d.status !== "string") return "UNEXPECTED";
  return d.status === "PUBLIC_TEXT_REJECTED" && typeof d.reason === "string" ? `${d.status}:${d.reason}` : d.status;
}

export async function getDecisionOptions(caseId: string): Promise<{ kind: "ok"; options: DecisionOptions } | { kind: "issue"; status: string }> {
  if (!isUuid(caseId)) return { kind: "issue", status: "NOT_FOUND" };
  const r = await rpc("moderation_decision_options", { p_case: caseId });
  return r.ok ? parseDecisionOptions(r.data) : { kind: "issue", status: r.status };
}

export async function decide(caseId: string, kind: DecisionKind, category: string, ruleCode: string, rationale: string,
                             publicRationale: string, reclassification: string | null, precautionDays: number | null,
                             decisionKey: string): Promise<string> {
  if (!isUuid(caseId) || !isUuid(decisionKey)) return "NOT_FOUND";
  if (!(DECISION_KINDS as readonly string[]).includes(kind) || !isReportCategory(category) || !/^[A-Z][A-Z_]{2,39}$/.test(ruleCode)) return "INVALID";
  if ((kind === "PRECAUTION") !== (precautionDays !== null)) return "INVALID";
  if (precautionDays !== null && (!Number.isInteger(precautionDays) || precautionDays < 1 || precautionDays > PRECAUTION_MAX_DAYS)) return "INVALID";
  if (!validRationale(rationale) || !validRationale(publicRationale)) return "JUSTIFICATION_REQUIRED";
  if (reclassification !== null && (kind === "PRECAUTION" || !validRationale(reclassification))) return "INVALID";
  return statusOf(await rpc("moderation_decide", {
    p_case: caseId, p_kind: kind, p_category: category, p_rule_code: ruleCode, p_rationale: rationale.trim(),
    p_public_rationale: publicRationale.trim(), p_reclassification: reclassification?.trim() ?? null,
    p_precaution_days: precautionDays, p_decision_key: decisionKey,
  }));
}

export async function listReviews(): Promise<{ kind: "list"; items: ReviewItem[] } | { kind: "issue"; status: string }> {
  const r = await rpc("moderation_list_reviews", {});
  return r.ok ? parseReviews(r.data) : { kind: "issue", status: r.status };
}

export async function reviewPrecaution(decisionId: string, outcome: "MAINTAIN" | "LIFT", rationale: string): Promise<string> {
  if (!isUuid(decisionId) || !["MAINTAIN", "LIFT"].includes(outcome)) return "INVALID";
  if (!validRationale(rationale)) return "JUSTIFICATION_REQUIRED";
  return statusOf(await rpc("moderation_review_precaution", { p_decision: decisionId, p_outcome: outcome, p_rationale: rationale.trim() }));
}

export async function reviewAppeal(appealId: string, outcome: "UPHOLD" | "REDUCE" | "ANNUL", reduceTo: string | null, rationale: string,
                                   publicRationale: string): Promise<string> {
  if (!isUuid(appealId) || !["UPHOLD", "REDUCE", "ANNUL"].includes(outcome)) return "INVALID";
  if ((outcome === "REDUCE") !== (reduceTo !== null) || (reduceTo !== null && !(REDUCIBLE_TO as readonly string[]).includes(reduceTo))) return "INVALID";
  if (!validRationale(rationale) || !validRationale(publicRationale)) return "JUSTIFICATION_REQUIRED";
  return statusOf(await rpc("moderation_review_appeal", {
    p_appeal: appealId, p_outcome: outcome, p_reduce_to: reduceTo, p_rationale: rationale.trim(), p_public_rationale: publicRationale.trim(),
  }));
}

export async function reviewReturn(requestId: string, outcome: "GRANT" | "DENY", rationale: string, publicRationale: string): Promise<string> {
  if (!isUuid(requestId) || !["GRANT", "DENY"].includes(outcome)) return "INVALID";
  if (!validRationale(rationale) || !validRationale(publicRationale)) return "JUSTIFICATION_REQUIRED";
  return statusOf(await rpc("moderation_review_return", {
    p_request: requestId, p_outcome: outcome, p_rationale: rationale.trim(), p_public_rationale: publicRationale.trim(),
  }));
}

export async function holdEvidence(caseId: string, purpose: "APPEAL_REVIEW" | "LEGAL_OBLIGATION" | "SAFETY_INVESTIGATION", justification: string, days: number): Promise<string> {
  if (!isUuid(caseId) || !["APPEAL_REVIEW", "LEGAL_OBLIGATION", "SAFETY_INVESTIGATION"].includes(purpose)) return "INVALID";
  if (!Number.isInteger(days) || days < 1 || days > 90) return "INVALID";
  if (!validRationale(justification)) return "JUSTIFICATION_REQUIRED";
  return statusOf(await rpc("moderation_hold_evidence", { p_case: caseId, p_purpose: purpose, p_justification: justification.trim(), p_days: days }));
}
