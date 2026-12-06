"use server";

// CI-01A — Onde você coleciona: ações do servidor. Tudo passa pela sessão do titular; o banco
// (5408) só deixa cada pessoa ler e gravar a própria localização. Nenhuma ação devolve dado de
// outra pessoa nem detalhe técnico de erro.

import { revalidatePath } from "next/cache";
import { after } from "next/server";
import { createClient } from "@/lib/supabase/server";
import {
  type CollectorLocation,
  type LocationErrorCode,
  type MunicipalityOption,
  checkPostalAgainstSelection,
  classifyLocationError,
  escapeLike,
  mapLocationRow,
  normalizeNeighborhood,
  postalCodeDigits,
  rankMunicipalities,
  searchKey,
  validateNeighborhood,
  validatePostalCode,
} from "@/lib/location/location-core";
import { lookupPostalCode } from "@/lib/location/postal-lookup";
import { federativeUnitByAcronym, federativeUnitByCode } from "@/lib/location/states";

const SEARCH_LIMIT = 30;

// CI-01B-2: reconferência privilegiada do CEP (Edge Function confirm-collector-postal-code, 5410).
// Desligada por padrão: só liga com MMKYU_POSTAL_RECHECK=on (variável ausente = desligada; nada é chamado
// e nenhuma tentativa é consumida). Ligada, roda depois da resposta, nunca atrasa nem bloqueia o
// salvamento; falha é ignorada (o CEP só fica UNVERIFIED).
const POSTAL_RECHECK_ENABLED = process.env.MMKYU_POSTAL_RECHECK === "on";

async function requireUser() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  return { supabase, user };
}

export type MunicipalitySearchResult =
  | { ok: true; items: MunicipalityOption[] }
  | { ok: false; error: "NOT_AUTHENTICATED" | "INVALID_STATE" | "UNAVAILABLE" | "UNKNOWN" };

/** Busca municípios de uma UF por parte do nome (sem acento), no servidor, com limite. */
export async function searchMunicipalitiesAction(stateCode: number, query: string): Promise<MunicipalitySearchResult> {
  const { supabase, user } = await requireUser();
  if (!user) return { ok: false, error: "NOT_AUTHENTICATED" };
  if (!Number.isInteger(stateCode) || !federativeUnitByCode(stateCode)) return { ok: false, error: "INVALID_STATE" };
  const key = searchKey(String(query ?? "")).slice(0, 60);

  let request = supabase
    .from("geo_br_municipality")
    .select("code, name")
    .eq("federative_unit_code", stateCode)
    .order("name_search", { ascending: true })
    .limit(SEARCH_LIMIT);
  if (key !== "") request = request.ilike("name_search", `%${escapeLike(key)}%`);

  const { data, error } = await request;
  if (error) {
    const code = classifyLocationError(error);
    return { ok: false, error: code === "UNAVAILABLE" ? "UNAVAILABLE" : "UNKNOWN" };
  }
  const items = (data ?? [])
    .map((row) => ({ code: Number(row.code), name: String(row.name) }))
    .filter((m) => Number.isInteger(m.code) && Math.trunc(m.code / 100000) === stateCode);
  return { ok: true, items: key === "" ? items : rankMunicipalities(items, key) };
}

export type PostalLookupResult =
  | {
      ok: true;
      kind: "found";
      stateCode: number;
      municipality: MunicipalityOption | null; // null: código do serviço fora da nossa referência
      neighborhood: string | null;
    }
  | { ok: true; kind: "not_found" | "unavailable" }
  | { ok: false; error: "NOT_AUTHENTICATED" | "INVALID_POSTAL_CODE" };

/** Consulta o CEP para conferir e sugerir UF, município e bairro. Nunca grava nada. */
export async function lookupPostalCodeAction(rawPostalCode: string): Promise<PostalLookupResult> {
  const { supabase, user } = await requireUser();
  if (!user) return { ok: false, error: "NOT_AUTHENTICATED" };
  if (validatePostalCode(String(rawPostalCode ?? "")) !== null) return { ok: false, error: "INVALID_POSTAL_CODE" };

  const lookup = await lookupPostalCode(rawPostalCode);
  if (lookup.kind !== "found") return { ok: true, kind: lookup.kind };

  const uf = federativeUnitByAcronym(lookup.stateAcronym);
  const stateCode = Math.trunc(lookup.municipalityCode / 100000);
  if (!uf || uf.code !== stateCode) return { ok: true, kind: "unavailable" }; // resposta incoerente do serviço

  const { data } = await supabase
    .from("geo_br_municipality")
    .select("code, name")
    .eq("code", lookup.municipalityCode)
    .maybeSingle();
  return {
    ok: true,
    kind: "found",
    stateCode,
    municipality: data ? { code: Number(data.code), name: String(data.name) } : null,
    neighborhood: lookup.neighborhood,
  };
}

export type SaveLocationState =
  | { status: "idle" }
  | {
      status: "error";
      error: LocationErrorCode | "POSTAL_NOT_FOUND" | "POSTAL_STATE_MISMATCH" | "POSTAL_MUNICIPALITY_MISMATCH";
      field: "state" | "municipality" | "neighborhood" | "postalCode" | null;
    }
  | { status: "saved"; location: CollectorLocation; postalVerified: boolean };

/**
 * Salva a localização completa. Confere o CEP no serviço externo quando ele responde:
 * CEP de outro estado/município ou inexistente bloqueia; serviço fora do ar NÃO bloqueia
 * (salva e informa que o CEP não pôde ser conferido agora).
 */
export async function saveLocationAction(_prev: SaveLocationState, formData: FormData): Promise<SaveLocationState> {
  const { supabase, user } = await requireUser();
  if (!user) return { status: "error", error: "NOT_AUTHENTICATED", field: null };

  const stateCode = Number(formData.get("state_code"));
  const municipalityCode = Number(formData.get("municipality_code"));
  const neighborhood = normalizeNeighborhood(String(formData.get("neighborhood") ?? ""));
  const postalRaw = String(formData.get("postal_code") ?? "");

  if (!Number.isInteger(stateCode) || !federativeUnitByCode(stateCode)) return { status: "error", error: "INVALID_STATE", field: "state" };
  if (!Number.isInteger(municipalityCode) || municipalityCode <= 0) return { status: "error", error: "INVALID_MUNICIPALITY", field: "municipality" };
  if (Math.trunc(municipalityCode / 100000) !== stateCode) {
    return { status: "error", error: "MUNICIPALITY_STATE_MISMATCH", field: "municipality" };
  }
  if (validatePostalCode(postalRaw) !== null) return { status: "error", error: "INVALID_POSTAL_CODE", field: "postalCode" };
  if (validateNeighborhood(neighborhood) !== null) return { status: "error", error: "INVALID_NEIGHBORHOOD", field: "neighborhood" };

  const lookup = await lookupPostalCode(postalRaw);
  const check = checkPostalAgainstSelection(lookup, { stateCode, municipalityCode });
  if (check.status === "not_found") return { status: "error", error: "POSTAL_NOT_FOUND", field: "postalCode" };
  if (check.status === "state_mismatch") return { status: "error", error: "POSTAL_STATE_MISMATCH", field: "postalCode" };
  if (check.status === "municipality_mismatch") return { status: "error", error: "POSTAL_MUNICIPALITY_MISMATCH", field: "postalCode" };

  const { data, error } = await supabase.rpc("set_my_collector_location", {
    p_federative_unit_code: stateCode,
    p_municipality_code: municipalityCode,
    p_neighborhood: neighborhood,
    p_postal_code: postalCodeDigits(postalRaw),
  });
  if (error) {
    const code = classifyLocationError(error);
    const field =
      code === "INVALID_STATE" ? "state"
      : code === "INVALID_MUNICIPALITY" || code === "MUNICIPALITY_STATE_MISMATCH" ? "municipality"
      : code === "INVALID_NEIGHBORHOOD" ? "neighborhood"
      : code === "INVALID_POSTAL_CODE" ? "postalCode"
      : null;
    return { status: "error", error: code, field };
  }
  const location = mapLocationRow(Array.isArray(data) ? data[0] : data);
  if (!location) return { status: "error", error: "UNKNOWN", field: null };

  revalidatePath("/perfil");
  revalidatePath("/configuracoes");
  // Só quando o ViaCEP acabou de responder com o mesmo município: se ele está fora do ar, uma segunda
  // consulta agora também falharia (evita chamada externa inútil).
  if (POSTAL_RECHECK_ENABLED && check.status === "match" && location.postalCodeStatus !== "CONFIRMED") {
    after(async () => {
      try {
        await supabase.functions.invoke("confirm-collector-postal-code", { method: "POST", timeout: 8000 });
      } catch {
        // indisponível: tenta de novo numa próxima oportunidade (política no banco)
      }
    });
  }
  return { status: "saved", location, postalVerified: check.status === "match" };
}

export type ClearLocationResult = { ok: true } | { ok: false; error: LocationErrorCode };

/** Remove a localização do titular (a conta e o restante do MMKYU não mudam). */
export async function clearLocationAction(): Promise<ClearLocationResult> {
  const { supabase, user } = await requireUser();
  if (!user) return { ok: false, error: "NOT_AUTHENTICATED" };
  const { error } = await supabase.rpc("clear_my_collector_location");
  if (error) return { ok: false, error: classifyLocationError(error) };
  revalidatePath("/perfil");
  revalidatePath("/configuracoes");
  return { ok: true };
}
