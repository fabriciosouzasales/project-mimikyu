"use server";

// Cadastro geral (5413) — ações do titular na tela "Antes de continuar": primeira declaração de mês e ano
// de nascimento e aceite dos documentos gerais (só versões publicadas no banco E aprovadas no site).

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import {
  type PlatformErrorCode,
  acceptableDocuments,
  birthIssue,
  classifyPlatformError,
  parseFormInt,
  parsePlatformStatus,
  todayParts,
} from "@/lib/platform/platform-core";

export type PlatformActionResult = { ok: true } | { ok: false; error: PlatformErrorCode };

export async function declareBirthMonthAction(year: unknown, month: unknown): Promise<PlatformActionResult> {
  const y = parseFormInt(year);
  const m = parseFormInt(month);
  const issue = birthIssue(y, m, todayParts());
  if (issue) return { ok: false, error: issue === "UNDER_MINIMUM_AGE" ? "UNDER_MINIMUM_AGE" : "INVALID_BIRTH_MONTH" };
  const supabase = await createClient();
  const { error } = await supabase.rpc("declare_my_birth_month", { p_year: y, p_month: m });
  if (error) return { ok: false, error: classifyPlatformError(error) };
  revalidatePath("/", "layout");
  return { ok: true };
}

export async function acceptPlatformDocumentsAction(termsVersion: string, privacyVersion: string): Promise<PlatformActionResult> {
  const supabase = await createClient();
  const { data: current, error: readError } = await supabase.rpc("get_my_platform_status");
  if (readError) return { ok: false, error: classifyPlatformError(readError) };
  const status = parsePlatformStatus(current);
  const docs = status ? acceptableDocuments(status.documents) : null;
  if (!docs) return { ok: false, error: "DOCUMENT_UNAVAILABLE" };
  const [terms, privacy] = docs;
  if (terms!.version !== termsVersion || privacy!.version !== privacyVersion) return { ok: false, error: "DOCUMENT_VERSION_MISMATCH" };
  const { error } = await supabase.rpc("accept_my_platform_documents", { p_terms_version: terms!.version, p_privacy_version: privacy!.version });
  if (error) return { ok: false, error: classifyPlatformError(error) };
  revalidatePath("/", "layout");
  return { ok: true };
}
