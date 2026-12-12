// CI-03c-2a (AUDIT-CORRECTION-01) — papel de moderação da Rede do titular, uma leitura por requisição.
//
// Fonte única: moderation_whoami() (5427), que devolve só os dois booleanos do próprio titular. Decide só o que
// MOSTRAR (item "Moderação da Rede" e a página); a autoridade continua nas funções moderation_*, que conferem o
// papel network_moderator a cada chamada. Sem sessão, sem 5427 ou com erro de leitura: sem papel.

import { cache } from "react";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";
import { parseModerationRole, type ModerationRole } from "./reporting-core";

export const getCachedModerationRole = cache(async (): Promise<ModerationRole> => {
  const {
    data: { user },
  } = await getCachedUser();
  if (!user) return parseModerationRole(null);
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("moderation_whoami");
  return parseModerationRole(error ? null : data);
});
