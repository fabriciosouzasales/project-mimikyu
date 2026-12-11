"use server";

// CI-04a-UI-01 — ações explícitas da página Oportunidades. ÚNICO ponto da aplicação que chama a fundação 5422.
//
// - Cada ação só roda por gesto do colecionador (botão); abrir a página não chama nada daqui (C1).
// - Antes de chamar a 5422, a ação confere de novo a participação efetiva (UI-D01); a 5422 revalida tudo por conta
//   própria (auth.uid(), estado ACTIVE, adulto, autorização WISHLIST_MATCHING, descoberta aberta, limites D-27).
// - Nenhuma leitura direta de tabela: só as quatro funções públicas homologadas. A resposta é lida de forma
//   estrita (opportunities-core): só os campos de D-28 chegam ao navegador.
// - Nada é inventado: Rede fechada devolve DISCOVERY_CLOSED e é isso que a tela mostra.

import {
  type HiddenListResult,
  type HideResult,
  type OpportunityQueryResult,
  type UnhideResult,
  conditionsArgument,
  isUuid,
  parseHiddenListResponse,
  parseHideResponse,
  parseQueryResponse,
  parseUnhideResponse,
  stateFromError,
} from "@/lib/conexao/opportunities-core";
import { getCachedOpportunitiesAccess } from "@/lib/conexao/opportunities-access";
import { createClient } from "@/lib/supabase/server";

type StateOnly = { kind: "state"; state: "NOT_PARTICIPANT" | "ENTRY_NOT_FOUND" | "NOT_FOUND" | "FAILED"; retryAfterSeconds: null };
const state = (s: StateOnly["state"]): StateOnly => ({ kind: "state", state: s, retryAfterSeconds: null });

/**
 * CI-04a-R3-CORRECTION-01: busca e ocultar passam pelas funções da 5423 (search_my_wishlist_trade /
 * hide_my_wishlist_trade), que usam o MESMO núcleo, portas e D-27 da 5422 e só acrescentam o registro POR ENTRADA que a
 * página Troca de Cartas lê. Enquanto a 5423 não estiver implantada (função ausente: PGRST202/42883), cai nas funções
 * homologadas da 5422 — a busca continua funcionando, apenas sem alimentar a grade (que também não existe sem a 5423).
 */
const MISSING_FUNCTION = new Set(["PGRST202", "42883"]);

function logFailure(fn: string, startedAt: number, code: string | null) {
  // Sem identificadores de usuário, carta ou participante — só a função, o tempo e o código.
  console.error(JSON.stringify({ scope: "opportunities", fn, ms: Date.now() - startedAt, code: code ?? "BAD_SHAPE" }));
}

/** Consulta explícita de uma carta da própria Lista de desejos. */
export async function queryOpportunities(entryId: string, conditions: string[]): Promise<OpportunityQueryResult> {
  if (!isUuid(entryId)) return state("ENTRY_NOT_FOUND");
  if (!(await getCachedOpportunitiesAccess())) return state("NOT_PARTICIPANT");
  const supabase = await createClient();
  const startedAt = Date.now();
  const args = { p_entry_id: entryId, p_conditions: conditionsArgument(Array.isArray(conditions) ? conditions : []) };
  let { data, error } = await supabase.rpc("search_my_wishlist_trade", args);
  if (error && MISSING_FUNCTION.has(error.code ?? "")) ({ data, error } = await supabase.rpc("get_my_wishlist_opportunities", args));
  if (error) {
    logFailure("get_my_wishlist_opportunities", startedAt, error.code ?? null);
    return { kind: "state", state: stateFromError(), retryAfterSeconds: null };
  }
  const parsed = parseQueryResponse(data);
  if (parsed.kind === "state" && parsed.state === "UNEXPECTED") logFailure("get_my_wishlist_opportunities", startedAt, null);
  return parsed;
}

/** Ocultar um colecionador desta carta; a reposição vem na mesma operação (C2). */
export async function hideOpportunity(entryId: string, ref: string): Promise<HideResult> {
  if (!isUuid(entryId)) return state("ENTRY_NOT_FOUND");
  if (!isUuid(ref)) return state("NOT_FOUND");
  if (!(await getCachedOpportunitiesAccess())) return state("NOT_PARTICIPANT");
  const supabase = await createClient();
  const startedAt = Date.now();
  const args = { p_entry_id: entryId, p_ref: ref };
  let { data, error } = await supabase.rpc("hide_my_wishlist_trade", args);
  if (error && MISSING_FUNCTION.has(error.code ?? "")) ({ data, error } = await supabase.rpc("hide_my_wishlist_opportunity", args));
  if (error) {
    logFailure("hide_my_wishlist_opportunity", startedAt, error.code ?? null);
    return { kind: "state", state: stateFromError(), retryAfterSeconds: null };
  }
  return parseHideResponse(data);
}

/** Reexibir um colecionador ocultado (não reinicia nenhuma janela de D-27). */
export async function unhideOpportunity(entryId: string, ref: string): Promise<UnhideResult> {
  if (!isUuid(entryId)) return state("ENTRY_NOT_FOUND");
  if (!isUuid(ref)) return state("NOT_FOUND");
  if (!(await getCachedOpportunitiesAccess())) return state("NOT_PARTICIPANT");
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("unhide_my_wishlist_opportunity", { p_entry_id: entryId, p_ref: ref });
  if (error) {
    logFailure("unhide_my_wishlist_opportunity", startedAt, error.code ?? null);
    return { kind: "state", state: stateFromError(), retryAfterSeconds: null };
  }
  return parseUnhideResponse(data);
}

/** Lista "Ocultados" desta carta, aberta por gesto explícito. */
export async function listHiddenOpportunities(entryId: string): Promise<HiddenListResult> {
  if (!isUuid(entryId)) return state("ENTRY_NOT_FOUND");
  if (!(await getCachedOpportunitiesAccess())) return state("NOT_PARTICIPANT");
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_hidden_wishlist_opportunities", { p_entry_id: entryId });
  if (error) {
    logFailure("list_my_hidden_wishlist_opportunities", startedAt, error.code ?? null);
    return { kind: "state", state: stateFromError(), retryAfterSeconds: null };
  }
  return parseHiddenListResponse(data);
}
