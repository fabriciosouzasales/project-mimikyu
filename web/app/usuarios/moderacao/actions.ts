"use server";

// CI-03c-2a — ações da fila de moderação da Rede (5427). A autorização é do banco: cada função confere o papel
// network_moderator (separado de admin_user), a justificativa e o estado do caso, e registra a auditoria antes de
// devolver conteúdo. Aqui só se valida o formato. Nenhum id de usuário; logs sem conteúdo nem justificativa.

import { isUuid } from "@/lib/conexao/opportunities-core";
import { getCachedModerationRole } from "@/lib/conexao/moderation-access";
import { type CaseRow, type ModerationRole, type Priority, parseCaseList, validJustification } from "@/lib/conexao/reporting-core";
import { createClient } from "@/lib/supabase/server";

function logFailure(fn: string, startedAt: number, code: string | null) {
  console.error(JSON.stringify({ scope: "moderation", fn, ms: Date.now() - startedAt, code: code ?? "BAD_SHAPE" }));
}

type Raw = { ok: true; data: Record<string, unknown> } | { ok: false; status: string };

async function call(fn: string, args: Record<string, unknown>): Promise<Raw> {
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc(fn, args);
  if (error) {
    logFailure(fn, startedAt, error.code ?? null);
    return { ok: false, status: error.code === "PGRST202" || error.code === "42883" ? "NOT_DEPLOYED" : "FAILED" };
  }
  if (typeof data !== "object" || data === null) return { ok: false, status: "UNEXPECTED" };
  const d = data as Record<string, unknown>;
  return d.status === "OK" || d.status === "IN_REVIEW" || d.status === "CLOSED" ? { ok: true, data: d } : { ok: false, status: String(d.status ?? "UNEXPECTED") };
}

export async function whoAmI(): Promise<ModerationRole> {
  return getCachedModerationRole();
}

export async function listCases(status: "ACTIVE" | "CLOSED"): Promise<{ kind: "list"; cases: CaseRow[] } | { kind: "denied" } | { kind: "issue" }> {
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("moderation_list_cases", { p_status: status, p_limit: 100, p_offset: 0 });
  if (error) {
    logFailure("moderation_list_cases", startedAt, error.code ?? null);
    return { kind: "issue" };
  }
  const r = parseCaseList(data);
  return r.kind === "list" ? { kind: "list", cases: r.cases } : r;
}

function guard(caseId: string, justification: string): Raw | null {
  if (!isUuid(caseId)) return { ok: false, status: "NOT_FOUND" };
  if (!validJustification(justification)) return { ok: false, status: "JUSTIFICATION_REQUIRED" };
  return null;
}

export async function getCase(caseId: string, justification: string): Promise<Raw> {
  return guard(caseId, justification) ?? call("moderation_get_case", { p_case: caseId, p_justification: justification.trim() });
}

export async function startReview(caseId: string, justification: string): Promise<Raw> {
  return guard(caseId, justification) ?? call("moderation_start_review", { p_case: caseId, p_justification: justification.trim() });
}

export async function setPriority(caseId: string, priority: Priority, justification: string): Promise<Raw> {
  if (!["CRITICAL", "HIGH", "NORMAL"].includes(priority)) return { ok: false, status: "INVALID" };
  return guard(caseId, justification) ?? call("moderation_set_priority", { p_case: caseId, p_priority: priority, p_justification: justification.trim() });
}

export async function getEvidence(caseId: string, reportId: string, justification: string): Promise<Raw> {
  if (!isUuid(reportId)) return { ok: false, status: "NOT_FOUND" };
  return guard(caseId, justification) ?? call("moderation_get_evidence", { p_case: caseId, p_report: reportId, p_justification: justification.trim() });
}

export async function revealReporter(caseId: string, reportId: string, justification: string): Promise<Raw> {
  if (!isUuid(reportId)) return { ok: false, status: "NOT_FOUND" };
  return guard(caseId, justification) ?? call("moderation_reveal_reporter", { p_case: caseId, p_report: reportId, p_justification: justification.trim() });
}

export async function addNote(caseId: string, note: string): Promise<Raw> {
  if (!isUuid(caseId) || typeof note !== "string" || note.trim().length === 0 || note.trim().length > 2000) return { ok: false, status: "INVALID" };
  return call("moderation_add_note", { p_case: caseId, p_note: note.trim() });
}

export async function closeCase(caseId: string, justification: string): Promise<Raw> {
  return guard(caseId, justification) ?? call("moderation_close_case", { p_case: caseId, p_justification: justification.trim() });
}

export async function readIndicators(): Promise<Raw> {
  return call("moderation_indicators", {});
}
