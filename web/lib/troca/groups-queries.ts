import type { SupabaseClient } from "@supabase/supabase-js";
import {
  type TradeFacets,
  type TradeGroupFilters,
  type TradeGroupPage,
  parseTradeFacets,
  parseTradeGroups,
  tradeGroupArgs,
} from "./groups";
import { type TradeState, tradeLanguageLabel } from "./trade";

/**
 * CI-02B-4a — leituras da 5421 com a sessão do usuário (cookies), nunca `service_role`. Cada uma falha sozinha
 * (`null` = indisponível) e registra só o nome da função, o tempo e o código do erro (sem dados do colecionador).
 */

function logFailure(fn: string, startedAt: number, error: { code?: string } | null) {
  console.error(JSON.stringify({ scope: "troca.read", fn, ms: Date.now() - startedAt, code: error?.code ?? "BAD_SHAPE" }));
}

export async function getMyTradeGroups(
  supabase: SupabaseClient,
  state: TradeState,
  filters: TradeGroupFilters,
  page: number,
): Promise<TradeGroupPage | null> {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("get_my_trade_groups", tradeGroupArgs(state, filters, page));
  const parsed = error ? null : parseTradeGroups(data);
  if (!parsed) logFailure("get_my_trade_groups", startedAt, error);
  return parsed;
}

export async function getMyTradeGroupFacets(supabase: SupabaseClient, state: TradeState): Promise<TradeFacets | null> {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("get_my_trade_group_facets", { p_state: state });
  const parsed = error ? null : parseTradeFacets(data, tradeLanguageLabel);
  if (!parsed) logFailure("get_my_trade_group_facets", startedAt, error);
  return parsed;
}
