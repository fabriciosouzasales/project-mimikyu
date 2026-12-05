// CI-01A — Consulta de CEP (ViaCEP, https://viacep.com.br) para CONFERIR e SUGERIR a localização.
// Dado externo não confiável: toda resposta é validada; qualquer falha de rede, tempo esgotado,
// HTTP inesperado ou formato estranho vira "unavailable" (nunca "CEP inexistente"). O cadastro
// não depende do serviço: indisponível → a pessoa pode salvar e o CEP fica sem conferência.
// Só é chamado no servidor (server action), nunca do navegador.

import { normalizeNeighborhood, postalCodeDigits, validateNeighborhood, type PostalLookup } from "./location-core.ts";

export const POSTAL_LOOKUP_TIMEOUT_MS = 3500;

type FetchLike = (input: string, init?: { signal?: AbortSignal; headers?: Record<string, string>; cache?: "no-store" }) => Promise<{
  ok: boolean;
  status: number;
  json: () => Promise<unknown>;
}>;

/** Interpreta a resposta do ViaCEP (pura; testável sem rede). */
export function parseViaCep(status: number, body: unknown): PostalLookup {
  if (status === 400) return { kind: "not_found" }; // formato recusado pelo serviço (não deveria ocorrer: validamos antes)
  if (status !== 200 || typeof body !== "object" || body === null) return { kind: "unavailable" };
  const b = body as Record<string, unknown>;
  if (b.erro === true || b.erro === "true") return { kind: "not_found" };
  const ibge = typeof b.ibge === "string" ? b.ibge : "";
  const uf = typeof b.uf === "string" ? b.uf.trim().toUpperCase() : "";
  const city = typeof b.localidade === "string" ? b.localidade.trim() : "";
  if (!/^\d{7}$/.test(ibge) || !/^[A-Z]{2}$/.test(uf) || city.length < 2 || city.length > 80) return { kind: "unavailable" };
  const rawBairro = typeof b.bairro === "string" ? normalizeNeighborhood(b.bairro) : "";
  const neighborhood = rawBairro !== "" && validateNeighborhood(rawBairro) === null ? rawBairro : null;
  return { kind: "found", municipalityCode: Number(ibge), stateAcronym: uf, cityName: city, neighborhood };
}

export async function lookupPostalCode(
  rawPostalCode: string,
  fetchImpl: FetchLike = fetch as unknown as FetchLike,
  timeoutMs = POSTAL_LOOKUP_TIMEOUT_MS,
): Promise<PostalLookup> {
  const digits = postalCodeDigits(rawPostalCode);
  if (digits.length !== 8 || digits === "00000000") return { kind: "not_found" };
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetchImpl(`https://viacep.com.br/ws/${digits}/json/`, {
      signal: controller.signal,
      headers: { Accept: "application/json" },
      cache: "no-store",
    });
    let body: unknown = null;
    try {
      body = await res.json();
    } catch {
      return res.status === 400 ? { kind: "not_found" } : { kind: "unavailable" };
    }
    return parseViaCep(res.status, body);
  } catch {
    return { kind: "unavailable" };
  } finally {
    clearTimeout(timer);
  }
}
