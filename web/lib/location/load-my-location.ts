// CI-01A — leitura da localização do titular no servidor (Meu perfil e Configurações).
// Recurso ainda não implantado no banco → "unavailable" (a página segue funcionando).

import type { SupabaseClient } from "@supabase/supabase-js";
import { type CollectorLocationInitial, classifyLocationError, mapLocationRow } from "./location-core.ts";

export async function loadMyCollectorLocation(supabase: SupabaseClient): Promise<CollectorLocationInitial> {
  const { data, error } = await supabase.rpc("get_my_collector_location");
  if (error) return classifyLocationError(error) === "UNAVAILABLE" ? { status: "unavailable" } : { status: "error" };
  const row = Array.isArray(data) ? data[0] : data;
  return { status: "ready", location: row ? mapLocationRow(row) : null };
}
