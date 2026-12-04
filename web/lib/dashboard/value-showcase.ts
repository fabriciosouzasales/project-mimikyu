/**
 * Dashboard do Colecionador — DASH-V1-02: "Valor do acervo" da Visão geral (valor estimado + as 3
 * cartas mais valiosas) a partir de UMA leitura do acervo com preços.
 *
 * Nenhum SQL novo e nenhuma regra nova — só a composição de peças já homologadas na V1-14:
 *  - leitura comum do acervo `readInventoryItems` (5160 + 5159 em `SET_NUMBER`, teto 5.000 grupos);
 *  - preços por variante distinta `readVariantPrices` (3989, Pricing Resilience: blocos de 100,
 *    no máximo 2 simultâneos, uma nova tentativa só para 57014);
 *  - referência NM `inventoryPriceInput` + cálculo monetário único `buildSetInventoryReport` (centavos);
 *  - projeção R1-C `buildAcervoValueReport` (Valor estimado total) e R1-F `buildTopCardsReport`
 *    (Top 10 cartas mais valiosas — o Dashboard mostra as 3 primeiras posições).
 *
 * Por que compor em vez de chamar `getAcervoValueReport` e `getTopCardsReport`: cada um lê o acervo
 * inteiro e todos os preços; chamados juntos, o Dashboard faria a leitura mais cara da página DUAS
 * vezes. Aqui ela acontece uma vez e as duas projeções saem do mesmo inventário (mesmos números do
 * Meu acervo — conferido nos testes contra as funções dos relatórios).
 *
 * Semântica preservada de cada relatório:
 *  - Valor (R1-C) é tudo ou nada: qualquer bloco de preço indisponível → `value = null` (erro
 *    localizado), nunca um total parcial;
 *  - Top (R1-F) tolera falha parcial de preço: ranking provisório, sinalizado (`complete = false`).
 * Falha do acervo → `null` (os dois blocos mostram erro). Só o titular (`auth.uid()` no banco;
 * nenhum identificador vem do cliente); somente leitura.
 */
import { readVariantPrices } from "../pricing/variant-pricing-queries.ts";
import { type Rpc, inventoryPriceInput, readInventoryItems } from "../reports/acervo-set-inventory-queries.ts";
import { type SetInventoryPriceInput, type SetInventoryReport, buildSetInventoryReport } from "../reports/acervo-set-inventory.ts";
import { type AcervoValueReport, buildAcervoValueReport } from "../reports/acervo-value.ts";
import { type TopCardLine, type TopCardsReport, buildTopCardsReport } from "../reports/top-cards.ts";

/** Quantas posições do Top 10 (R1-F) a Visão geral mostra. */
export const SHOWCASE_LIMIT = 3;

export type ValueShowcase = {
  /** R1-C; `null` = algum preço não pôde ser lido agora (o relatório também não mostraria total). */
  value: AcervoValueReport | null;
  /** R1-F completo (o Dashboard usa `showcaseLines`). */
  top: TopCardsReport;
  /** DASH-V1-07A: o inventário com preços por item (mesma leitura) — base do painel Valor. */
  inventory: SetInventoryReport;
};

export async function readValueShowcase(
  supabase: Rpc,
  now: Date = new Date(),
  imageUrl?: (path: string) => string | null,
): Promise<ValueShowcase | null> {
  const startedAt = Date.now();
  const read = await readInventoryItems(supabase);
  if (read.status === "error") {
    console.error("[dashboard] valor do acervo falhou", { stage: read.stage, code: read.code ?? "BAD_SHAPE", ms: Date.now() - startedAt });
    return null;
  }
  const priceRead = await readVariantPrices(supabase, read.items.map((item) => item.cardVariantId));
  const prices = new Map<string, SetInventoryPriceInput>();
  for (const [id, price] of priceRead.prices) {
    const input = inventoryPriceInput(price);
    if (input) prices.set(id, input);
  }
  const inventory = buildSetInventoryReport({ summary: read.summary, items: read.items, prices, itemsComplete: read.complete });
  const value = priceRead.status === "complete" ? buildAcervoValueReport(inventory) : null;
  const top = buildTopCardsReport({ inventory, prices, unavailable: new Set(priceRead.unavailableIds), now: now.getTime(), imageUrl });
  if (!value || !top.complete) {
    console.warn("[dashboard] valor do acervo parcial", { prices: priceRead.status, top: top.incompleteReason, ms: Date.now() - startedAt });
  }
  return { value, top, inventory };
}

/** As posições exibidas na Visão geral (as 3 primeiras do Top 10, na mesma ordem). */
export function showcaseLines(top: Pick<TopCardsReport, "lines">): TopCardLine[] {
  return top.lines.slice(0, SHOWCASE_LIMIT);
}

/** "CEL · 4/25" — código do Set e número de colecionador (identificação curta das grades do acervo). */
export function showcaseIdentity(line: Pick<TopCardLine, "cardSetName" | "cardSetCode" | "collectorNumber" | "collectorTotal">): string {
  const number = line.collectorNumber ? (line.collectorTotal ? `${line.collectorNumber}/${line.collectorTotal}` : line.collectorNumber) : null;
  return [line.cardSetCode.toUpperCase(), number].filter(Boolean).join(" · ");
}
