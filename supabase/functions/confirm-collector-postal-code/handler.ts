// Project Mimikyu — supabase/functions/confirm-collector-postal-code/handler.ts
// CI-01B-2 — reconferência PRIVILEGIADA do CEP do titular (lógica pura, sem Deno; testável no Node).
//
// Fluxo: identidade pelo JWT do próprio titular (nunca um id enviado pelo cliente) → svc_begin decide e
// RESERVA a tentativa (no máximo 5 em qualquer janela móvel de 24 h; divergente/inexistente exige
// correção; indisponível tenta de novo após 6 h) → consulta ao ViaCEP (só município, via código IBGE; o bairro nunca é
// conferido) → svc_finish grava o resultado e, se CONFIRMED, confirma por compare-and-set (só se CEP e
// município ainda forem os consultados). Indisponibilidade nunca bloqueia nada: o CEP fica UNVERIFIED e
// a participação segue no nível de cidade. A resposta ao cliente traz só o estado, nunca o CEP.

export type PostalCheckResult = "CONFIRMED" | "MISMATCH" | "NOT_FOUND" | "UNAVAILABLE";

export type ViaCepLookup = { kind: "found"; municipalityCode: number } | { kind: "not_found" } | { kind: "unavailable" };

export type Deps = {
  /** Resolve o titular pelo JWT da requisição; null se ausente ou inválido. */
  userIdFromRequest: () => Promise<string | null>;
  /** RPC svc_begin_collector_postal_check (service_role). */
  begin: (userId: string) => Promise<{ due: boolean; reason: string; postal_code?: string; municipality_code?: number }>;
  /** Consulta ao serviço externo. Deve respeitar o tempo-limite e nunca lançar. */
  lookup: (postalCode: string) => Promise<ViaCepLookup>;
  /** RPC svc_finish_collector_postal_check (service_role). */
  finish: (userId: string, postalCode: string, municipalityCode: number, result: PostalCheckResult) => Promise<{
    applied: boolean;
    result: PostalCheckResult;
    status: string | null;
    reason?: string | null;
  }>;
};

export type HandlerResponse = { status: number; body: Record<string, unknown> };

/** Interpreta a resposta do ViaCEP (mesmas regras de web/lib/location/postal-lookup.ts, só o necessário). */
export function parseViaCepMunicipality(httpStatus: number, body: unknown): ViaCepLookup {
  if (httpStatus === 400) return { kind: "not_found" };
  if (httpStatus !== 200 || typeof body !== "object" || body === null) return { kind: "unavailable" };
  const b = body as Record<string, unknown>;
  if (b.erro === true || b.erro === "true") return { kind: "not_found" };
  const ibge = typeof b.ibge === "string" ? b.ibge : "";
  if (!/^\d{7}$/.test(ibge)) return { kind: "unavailable" };
  return { kind: "found", municipalityCode: Number(ibge) };
}

export function resultFor(lookup: ViaCepLookup, declaredMunicipalityCode: number): PostalCheckResult {
  if (lookup.kind === "unavailable") return "UNAVAILABLE";
  if (lookup.kind === "not_found") return "NOT_FOUND";
  return lookup.municipalityCode === declaredMunicipalityCode ? "CONFIRMED" : "MISMATCH";
}

export async function handleConfirmPostalCode(method: string, deps: Deps): Promise<HandlerResponse> {
  if (method !== "POST") return { status: 405, body: { error: "METHOD_NOT_ALLOWED" } };
  const userId = await deps.userIdFromRequest();
  if (!userId) return { status: 401, body: { error: "NOT_AUTHENTICATED" } };

  let begin: Awaited<ReturnType<Deps["begin"]>>;
  try {
    begin = await deps.begin(userId);
  } catch {
    return { status: 503, body: { error: "UNAVAILABLE" } };
  }
  if (!begin.due) return { status: 200, body: { checked: false, reason: begin.reason } };
  if (typeof begin.postal_code !== "string" || !/^\d{8}$/.test(begin.postal_code) || typeof begin.municipality_code !== "number") {
    return { status: 500, body: { error: "UNEXPECTED_STATE" } };
  }

  const lookup = await deps.lookup(begin.postal_code);
  const result = resultFor(lookup, begin.municipality_code);
  try {
    const fin = await deps.finish(userId, begin.postal_code, begin.municipality_code, result);
    return { status: 200, body: { checked: true, result: fin.result, status: fin.status, applied: fin.applied, reason: fin.reason ?? null } };
  } catch {
    return { status: 503, body: { error: "UNAVAILABLE" } };
  }
}
