"use server";

// CI-03c-2a — ações de denúncia do colecionador (5427). A autoridade é o banco: a 5427 confere o vínculo com o alvo,
// as permissões de leitura, a idempotência e os limites, e copia a evidência no servidor. Aqui só se valida o formato.
// Nenhum id de usuário entra ou sai; logs sem identificadores nem conteúdo.

import { issueFromError } from "@/lib/conexao/conversations-core";
import { isUuid } from "@/lib/conexao/opportunities-core";
import {
  type MyReportsResult,
  type ReportContext,
  type ReportResult,
  isReportCategory,
  parseMyReports,
  parseReport,
  validateDetails,
} from "@/lib/conexao/reporting-core";
import { createClient } from "@/lib/supabase/server";

function logFailure(fn: string, startedAt: number, code: string | null) {
  console.error(JSON.stringify({ scope: "reports", fn, ms: Date.now() - startedAt, code: code ?? "BAD_SHAPE" }));
}

function cleanDetails(details: unknown): string | null | false {
  if (details === null || details === undefined) return null;
  if (typeof details !== "string" || validateDetails(details) !== "OK") return false;
  const t = details.trim();
  return t === "" ? null : t;
}

export async function reportCollector(context: ReportContext, reference: string, category: string, details: string | null, reportKey: string): Promise<ReportResult> {
  const d = cleanDetails(details);
  if (!["CONNECTION", "REQUEST", "OPPORTUNITY"].includes(context) || !isUuid(reference) || !isUuid(reportKey)) return { status: "NOT_FOUND", reportId: null };
  if (!isReportCategory(category) || d === false) return { status: "INVALID", reportId: null };
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("report_collector", {
    p_context: context, p_ref: reference, p_category: category, p_details: d, p_report_key: reportKey,
  });
  if (error) {
    logFailure("report_collector", startedAt, error.code ?? null);
    return { status: issueFromError(error), reportId: null };
  }
  return parseReport(data);
}

export async function reportMessage(connectionId: string, messageId: string, category: string, details: string | null, reportKey: string): Promise<ReportResult> {
  const d = cleanDetails(details);
  if (!isUuid(connectionId) || !isUuid(messageId) || !isUuid(reportKey)) return { status: "NOT_FOUND", reportId: null };
  if (!isReportCategory(category) || d === false) return { status: "INVALID", reportId: null };
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("report_message", {
    p_connection_id: connectionId, p_message_id: messageId, p_category: category, p_details: d, p_report_key: reportKey,
  });
  if (error) {
    logFailure("report_message", startedAt, error.code ?? null);
    return { status: issueFromError(error), reportId: null };
  }
  return parseReport(data);
}

export async function readMyReports(): Promise<MyReportsResult> {
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_reports", { p_limit: 50, p_offset: 0 });
  if (error) {
    logFailure("list_my_reports", startedAt, error.code ?? null);
    return { kind: "issue", issue: issueFromError(error) };
  }
  return parseMyReports(data);
}
