// CI-01B-3a — leitura do estado do titular na Rede (servidor). Uma chamada; sem dado de terceiros.

import type { SupabaseClient } from "@supabase/supabase-js";
import { type NetworkStatus, parseNetworkStatus } from "./network-core.ts";

/** Estado do titular, ou null quando a Rede está indisponível (função ausente, erro ou forma inesperada). */
export async function loadMyNetworkStatus(supabase: SupabaseClient): Promise<NetworkStatus | null> {
  const { data, error } = await supabase.rpc("get_my_network_status");
  if (error) return null;
  return parseNetworkStatus(data);
}
