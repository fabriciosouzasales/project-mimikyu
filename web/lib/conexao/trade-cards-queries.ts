// CI-04a-R3 — leitura da página Troca de Cartas (servidor). Única chamada a list_my_trade_cards (5423).
// Somente leitura: não revela identidade nova nem consome D-27; o banco revalida tudo a cada leitura.

import type { SupabaseClient } from "@supabase/supabase-js";
import { TRADE_CARDS_PAGE_SIZE, type TradeCardsResult, parseTradeCardsResponse, tradeCardsFromError } from "./opportunities-core";

export async function getMyTradeCards(supabase: SupabaseClient, page: number): Promise<TradeCardsResult> {
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_trade_cards", {
    p_limit: TRADE_CARDS_PAGE_SIZE,
    p_offset: (page - 1) * TRADE_CARDS_PAGE_SIZE,
  });
  if (error) {
    // Sem identificadores de usuário ou carta — só a função, o tempo e o código.
    console.error(JSON.stringify({ scope: "trade-cards", fn: "list_my_trade_cards", ms: Date.now() - startedAt, code: error.code ?? null }));
    return tradeCardsFromError(error);
  }
  return parseTradeCardsResponse(data);
}
