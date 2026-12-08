"use server";

import { cardFrontUrl } from "@/lib/colecoes/acervo";
import { readRarityCatalog } from "@/lib/reports/distribution-queries";
import { readInventoryItems } from "@/lib/reports/acervo-set-inventory-queries";
import { createClient } from "@/lib/supabase/server";
import { type CopyTradeState, parseTradeStates } from "@/lib/troca/groups";
import {
  type BatchCounts,
  type CandidateRow,
  type ClassifiedRow,
  type CopyDetail,
  type RarityEntry,
  type RevocationRow,
  type TradeAction,
  type TradeErrorCode,
  type TradeOverview,
  type TradeState,
  type TradeStrategy,
  TRADE_BATCH_MAX,
  TRADE_PAGE_LIMIT,
  isUuid,
  parseBatchCounts,
  parseCandidates,
  parseClassified,
  parseDetails,
  parseOverview,
  parseRevocations,
  tradeErrorCode,
} from "@/lib/troca/trade";

/**
 * CI-02B-2 — ações do painel "Preparar cartas para troca".
 *
 * Só chamam as funções já implantadas no LIVE, com a sessão do usuário (cookies), nunca `service_role`:
 * 5419 (visão geral, candidatos, classificados, avisos e a ÚNICA escrita, `set_my_trade_classification`) e
 * 5420 (identificação dos exemplares). Nenhuma regra de elegibilidade é repetida aqui; esta camada só valida o
 * formato, traduz o resultado e devolve exatamente o que o banco confirmou.
 */

type Fail = { ok: false; code: TradeErrorCode };
const fail = (message?: string | null): Fail => ({ ok: false, code: tradeErrorCode(message) });

function validIds(ids: unknown, max: number): string[] | null {
  if (!Array.isArray(ids) || ids.length === 0 || ids.length > max || !ids.every(isUuid)) return null;
  return [...new Set(ids.map((id) => id.toLowerCase()))];
}

export async function readTradeOverview(): Promise<{ ok: true; overview: TradeOverview } | Fail> {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("get_my_trade_overview");
  if (error) return fail(error.message);
  const overview = parseOverview(data);
  return overview ? { ok: true, overview } : fail(null);
}

/** Uma página da 5419 (chave = último id da página anterior). `next` nulo = acabou. */
export async function readTradeCandidates(
  strategy: TradeStrategy,
  after: string | null,
): Promise<{ ok: true; rows: CandidateRow[]; next: string | null } | Fail> {
  if (strategy !== "KEEP_ONE" && strategy !== "ALL_FREE") return fail("INVALID_BATCH");
  if (after !== null && !isUuid(after)) return fail("INVALID_BATCH");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("get_my_trade_candidates", { p_strategy: strategy, p_after: after, p_limit: TRADE_PAGE_LIMIT });
  if (error) return fail(error.message);
  const rows = parseCandidates(data);
  if (!rows) return fail(null);
  return { ok: true, rows, next: rows.length === TRADE_PAGE_LIMIT ? rows[rows.length - 1]!.id : null };
}

export async function readTradeClassified(
  state: TradeState,
  after: string | null,
): Promise<{ ok: true; rows: ClassifiedRow[]; next: string | null } | Fail> {
  if (state !== "AVAILABLE" && state !== "NOT_NEGOTIABLE") return fail("INVALID_BATCH");
  if (after !== null && !isUuid(after)) return fail("INVALID_BATCH");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("get_my_trade_classified", { p_state: state, p_after: after, p_limit: TRADE_PAGE_LIMIT });
  if (error) return fail(error.message);
  const rows = parseClassified(data);
  if (!rows) return fail(null);
  return { ok: true, rows, next: rows.length === TRADE_PAGE_LIMIT ? rows[rows.length - 1]!.id : null };
}

export async function readTradeRevocations(): Promise<{ ok: true; rows: RevocationRow[] } | Fail> {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("get_my_trade_revocations", { p_limit: TRADE_PAGE_LIMIT });
  if (error) return fail(error.message);
  const rows = parseRevocations(data);
  return rows ? { ok: true, rows } : fail(null);
}

/** Identificação (5420) de até 500 exemplares; alheios ou inexistentes simplesmente não voltam. */
export async function readTradeDetails(ids: string[]): Promise<{ ok: true; details: CopyDetail[] } | Fail> {
  const valid = validIds(ids, TRADE_BATCH_MAX);
  if (!valid) return fail("INVALID_BATCH");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("get_my_trade_copy_details", { p_physical_card_ids: valid });
  if (error) return fail(error.message);
  const base = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const details = parseDetails(data, (pt, en) => cardFrontUrl(base, pt) ?? cardFrontUrl(base, en));
  return details ? { ok: true, details } : fail(null);
}

/** Um lote (até 500). Devolve as contagens EFETIVAS do banco; nunca presume sucesso. */
export async function applyTradeBatch(ids: string[], action: TradeAction): Promise<{ ok: true; counts: BatchCounts } | Fail> {
  if (!["MAKE_AVAILABLE", "WITHDRAW", "PROTECT", "UNPROTECT"].includes(action)) return fail("INVALID_BATCH");
  const valid = validIds(ids, TRADE_BATCH_MAX);
  if (!valid) return fail("INVALID_BATCH");
  const startedAt = Date.now();
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("set_my_trade_classification", { p_physical_card_ids: valid, p_action: action });
  if (error) {
    console.error(JSON.stringify({ scope: "troca.write", fn: "set_my_trade_classification", action, ms: Date.now() - startedAt, code: tradeErrorCode(error.message) }));
    return fail(error.message);
  }
  const counts = parseBatchCounts(data);
  if (!counts) return fail("TRADE_COUNT_MISMATCH");
  console.info(JSON.stringify({ scope: "troca.write", action, ms: Date.now() - startedAt, requested: counts.requested, changed: counts.changed, ineligible: counts.ineligible }));
  return { ok: true, counts };
}

/** Estado de exemplares segundo a 5419 (`get_my_trade_states`): estado e motivo de bloqueio; alheios não voltam. */
export async function readTradeStates(ids: string[]): Promise<{ ok: true; states: CopyTradeState[] } | Fail> {
  const valid = validIds(ids, TRADE_BATCH_MAX);
  if (!valid) return fail("INVALID_BATCH");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("get_my_trade_states", { p_physical_card_ids: valid });
  if (error) return fail(error.message);
  const states = parseTradeStates(data);
  return states ? { ok: true, states } : fail(null);
}

export async function dismissTradeRevocations(ids: string[] | null): Promise<{ ok: true; dismissed: number } | Fail> {
  const valid = ids === null ? null : validIds(ids, TRADE_BATCH_MAX);
  if (ids !== null && !valid) return fail("INVALID_BATCH");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("dismiss_my_trade_revocations", { p_physical_card_ids: valid });
  if (error) return fail(error.message);
  return { ok: true, dismissed: typeof data === "number" ? data : 0 };
}

/**
 * Raridade por grupo (variante + idioma) do acervo do titular — leituras existentes e homologadas dos relatórios:
 * 5159 (get_my_inventory_items, todas as páginas, rarity_code) e 5355 (get_rarity_catalog, nome e ordem).
 * Somente apresentação: não participa de elegibilidade nem de classificação. `complete=false` quando o acervo passa
 * do teto de leitura dos relatórios (5.000 grupos): os grupos não lidos ficam com raridade desconhecida.
 */
export async function readTradeRarities(): Promise<
  { ok: true; entries: Array<[string, string | null]>; catalog: RarityEntry[]; complete: boolean } | Fail
> {
  const supabase = await createClient();
  const [items, catalog] = await Promise.all([readInventoryItems(supabase), readRarityCatalog(supabase)]);
  if (items.status !== "ok" || catalog.status !== "ok") return fail(null);
  return {
    ok: true,
    entries: items.items.map((i) => [`${i.cardVariantId}.${i.languageCode}`, i.rarityCode ?? null]),
    catalog: catalog.entries.map((e) => ({ code: e.code, name: e.name, order: e.displayOrder })),
    complete: items.complete,
  };
}
