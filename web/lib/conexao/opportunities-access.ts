// CI-04a-UI-01 — quem vê "Conexão Inteligente → Oportunidades" (UI-D01), memoizado por requisição.
//
// Fontes canônicas, sem estado novo: get_my_network_status() (5409: participação derivada e elegibilidade) e
// get_my_platform_status() (5413/5414: capacidade "Rede", só adultos). Nenhuma das duas revela dado de terceiros.
// Decide só o que MOSTRAR (menu e página); a autoridade continua nas funções da 5422, que revalidam tudo a cada chamada.

import { cache } from "react";
import { loadMyNetworkStatus } from "@/lib/network/load-my-network";
import type { NetworkStatus } from "@/lib/network/network-core";
import { getCachedPlatformStatus } from "@/lib/platform/load-my-platform";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";
import { canSeeOpportunities } from "./opportunities-core";

/** Estado do titular na Rede, uma leitura por requisição. Sem sessão ou leitura indisponível = null. */
export const getCachedNetworkStatus = cache(async (): Promise<NetworkStatus | null> => {
  const {
    data: { user },
  } = await getCachedUser();
  if (!user) return null;
  const supabase = await createClient();
  return loadMyNetworkStatus(supabase);
});

/** Participante efetivo (ACTIVE, elegível, adulto). Independe da descoberta estar aberta. */
export const getCachedOpportunitiesAccess = cache(async (): Promise<boolean> => {
  const [network, platform] = await Promise.all([getCachedNetworkStatus(), getCachedPlatformStatus()]);
  return canSeeOpportunities(network, platform);
});
