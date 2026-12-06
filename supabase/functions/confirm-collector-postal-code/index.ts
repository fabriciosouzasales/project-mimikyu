// Project Mimikyu — supabase/functions/confirm-collector-postal-code/index.ts
// CI-01B-2 — adapter fino da reconferência privilegiada do CEP (lógica em handler.ts).
//
// Identidade: verify_jwt=true e auth.getUser() com o JWT do próprio titular (mesmo padrão das funções
// de importação). As duas funções de banco são só de service_role e recebem o id resolvido aqui —
// nunca um id vindo do corpo da requisição. Implantada no LIVE em 2026-12-06 (v1, Gate 4); esta versão
// do repositório difere da publicada só nestes comentários.

import { createClient } from "@supabase/supabase-js";
import { handleConfirmPostalCode, parseViaCepMunicipality, type ViaCepLookup } from "./handler.ts";

const VIACEP_TIMEOUT_MS = 3500;

async function lookupViaCep(postalCode: string): Promise<ViaCepLookup> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), VIACEP_TIMEOUT_MS);
  try {
    const res = await fetch(`https://viacep.com.br/ws/${postalCode}/json/`, {
      signal: controller.signal,
      headers: { Accept: "application/json" },
    });
    let body: unknown = null;
    try {
      body = await res.json();
    } catch {
      return res.status === 400 ? { kind: "not_found" } : { kind: "unavailable" };
    }
    return parseViaCepMunicipality(res.status, body);
  } catch {
    return { kind: "unavailable" };
  } finally {
    clearTimeout(timer);
  }
}

Deno.serve(async (req) => {
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return Response.json({ error: "SERVER_MISCONFIGURED" }, { status: 500 });
  }
  const admin = createClient(supabaseUrl, serviceRoleKey, { auth: { persistSession: false } });
  const authHeader = req.headers.get("Authorization");

  const out = await handleConfirmPostalCode(req.method, {
    userIdFromRequest: async () => {
      if (!authHeader) return null;
      const userClient = createClient(supabaseUrl, anonKey, {
        global: { headers: { Authorization: authHeader } },
        auth: { persistSession: false },
      });
      const { data, error } = await userClient.auth.getUser();
      return error || !data.user ? null : data.user.id;
    },
    begin: async (userId) => {
      const { data, error } = await admin.rpc("svc_begin_collector_postal_check", { p_user_id: userId });
      if (error) throw new Error(error.code ?? "RPC");
      return data;
    },
    lookup: lookupViaCep,
    finish: async (userId, postalCode, municipalityCode, result) => {
      const { data, error } = await admin.rpc("svc_finish_collector_postal_check", {
        p_user_id: userId,
        p_postal_code: postalCode,
        p_municipality_code: municipalityCode,
        p_result: result,
      });
      if (error) throw new Error(error.code ?? "RPC");
      return data;
    },
  });
  return Response.json(out.body, { status: out.status });
});
