"use server";

// Regularização assistida (5415) — ações do suporte, só administradores (o banco confere is_admin()).
// Consulta por nome de usuário; registro da faixa confirmada pelo responsável (admin_correct_user_birth_month,
// 5413); registro e revogação do vínculo, depois do procedimento assistido (termo, confirmação expressa e verificação). Com a regularização
// fechada no banco, o registro do vínculo é recusado (REGULARIZATION_CLOSED).

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { type GuardianForm, type GuardianLookup, guardianErrorMessage, guardianFormIssue, GUARDIAN_ERROR_MESSAGES, parseGuardianLookup, reasonIssue } from "@/lib/platform/guardian-core";
import { birthIssue, parseFormInt, todayParts } from "@/lib/platform/platform-core";

export type GuardianLookupResult = { ok: true; lookup: GuardianLookup } | { ok: false; error: string };
export type GuardianActionResult = { ok: true } | { ok: false; error: string };

export async function lookupGuardianStatusAction(username: string): Promise<GuardianLookupResult> {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("admin_get_user_guardian_status", { p_username: String(username ?? "").replace(/^@/, "") });
  if (error) return { ok: false, error: guardianErrorMessage(error) };
  const lookup = parseGuardianLookup(data);
  return lookup ? { ok: true, lookup } : { ok: false, error: GUARDIAN_ERROR_MESSAGES.UNKNOWN! };
}

export async function recordBirthMonthAction(userId: string, year: unknown, month: unknown, reason: string): Promise<GuardianActionResult> {
  const y = parseFormInt(year);
  const m = parseFormInt(month);
  const issue = birthIssue(y, m, todayParts());
  if (issue === "BIRTH_MONTH_REQUIRED" || issue === "INVALID_BIRTH_MONTH") return { ok: false, error: GUARDIAN_ERROR_MESSAGES.INVALID_BIRTH_MONTH! };
  if (reasonIssue(reason)) return { ok: false, error: GUARDIAN_ERROR_MESSAGES.INVALID_REASON! };
  const supabase = await createClient();
  const { error } = await supabase.rpc("admin_correct_user_birth_month", { p_user_id: userId, p_year: y, p_month: m, p_reason: reason.trim() });
  if (error) return { ok: false, error: guardianErrorMessage(error) };
  revalidatePath("/usuarios");
  return { ok: true };
}

export async function recordGuardianConsentAction(userId: string, form: GuardianForm): Promise<GuardianActionResult> {
  const issue = guardianFormIssue(form, new Date().toISOString().slice(0, 10));
  if (issue) return { ok: false, error: GUARDIAN_ERROR_MESSAGES[issue]! };
  const supabase = await createClient();
  const { error } = await supabase.rpc("admin_record_guardian_consent", {
    p_minor_user_id: userId,
    p_guardian_name: form.guardianName.trim(),
    p_guardian_email: form.guardianEmail.trim().toLowerCase(),
    p_relationship: form.relationship,
    p_document_version: form.documentVersion,
    p_confirmed_on: form.confirmedOn,
    p_request_reference: form.requestReference.trim(),
  });
  if (error) return { ok: false, error: guardianErrorMessage(error) };
  revalidatePath("/usuarios");
  return { ok: true };
}

export async function revokeGuardianConsentAction(userId: string, reason: string): Promise<GuardianActionResult> {
  if (reasonIssue(reason)) return { ok: false, error: GUARDIAN_ERROR_MESSAGES.INVALID_REASON! };
  const supabase = await createClient();
  const { error } = await supabase.rpc("admin_revoke_guardian_consent", { p_minor_user_id: userId, p_reason: reason.trim() });
  if (error) return { ok: false, error: guardianErrorMessage(error) };
  revalidatePath("/usuarios");
  return { ok: true };
}
