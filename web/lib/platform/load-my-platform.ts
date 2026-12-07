// Cadastro geral (5413) — leitura do estado do titular, memoizada por requisição (mesma disciplina de
// request-auth-cache.ts). Função ausente (5413 não instalada) ou erro → null: nada é exigido pela interface;
// a autoridade sobre o que pode ou não ser feito continua nas funções do banco.

import { cache } from "react";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";
import { type PlatformStatus, parsePlatformStatus } from "./platform-core";

export const getCachedPlatformStatus = cache(async (): Promise<PlatformStatus | null> => {
  const {
    data: { user },
  } = await getCachedUser();
  if (!user) return null;
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("get_my_platform_status");
  if (error) return null;
  return parsePlatformStatus(data);
});
