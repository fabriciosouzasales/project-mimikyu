"use server";

// CI-03c-2b — ações do colecionador sobre decisões da moderação (5428): ler decisões e avisos, pedir revisão (um pedido
// por decisão, até 15 dias) e pedir retorno depois de encerramento (a partir de 12 meses). Funcionam em qualquer estado
// de participação (A2). A autoridade é o banco; aqui só se valida o formato. Logs sem identificadores nem conteúdo.

import { issueFromError } from "@/lib/conexao/conversations-core";
import { isUuid } from "@/lib/conexao/opportunities-core";
import { type MyDecisionsResult, parseMyDecisions, validStatement } from "@/lib/conexao/sanctions-core";
import { createClient } from "@/lib/supabase/server";

function logFailure(fn: string, startedAt: number, code: string | null) {
  console.error(JSON.stringify({ scope: "sanctions", fn, ms: Date.now() - startedAt, code: code ?? "BAD_SHAPE" }));
}

export async function readMyDecisions(): Promise<MyDecisionsResult> {
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_moderation_decisions");
  if (error) {
    logFailure("list_my_moderation_decisions", startedAt, error.code ?? null);
    return { kind: "issue", issue: issueFromError(error) };
  }
  const r = parseMyDecisions(data);
  if (r.kind === "issue") logFailure("list_my_moderation_decisions", startedAt, null);
  return r;
}

async function status(fn: string, args: Record<string, unknown>): Promise<string> {
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc(fn, args);
  if (error) {
    logFailure(fn, startedAt, error.code ?? null);
    return issueFromError(error);
  }
  return typeof data === "object" && data !== null && typeof (data as { status?: unknown }).status === "string"
    ? String((data as { status: string }).status)
    : "UNEXPECTED";
}

export async function fileAppeal(decisionId: string, statement: string): Promise<string> {
  if (!isUuid(decisionId)) return "NOT_FOUND";
  if (typeof statement !== "string" || !validStatement(statement)) return "INVALID";
  return status("file_my_appeal", { p_decision: decisionId, p_statement: statement.trim() });
}

export async function requestReturn(decisionId: string, statement: string): Promise<string> {
  if (!isUuid(decisionId)) return "NOT_FOUND";
  if (typeof statement !== "string" || !validStatement(statement)) return "INVALID";
  return status("request_my_return", { p_decision: decisionId, p_statement: statement.trim() });
}

export async function markNoticesRead(): Promise<string> {
  return status("mark_my_moderation_notices_read", { p_ids: null });
}
