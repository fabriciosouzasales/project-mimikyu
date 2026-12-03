/**
 * Pokédex P9-2B — "No meu acervo" (P9-01) e carta → espécie (P9-04): regras puras.
 *
 * Sem React, sem Supabase, sem rede: testável com
 * `node --experimental-strip-types --test lib/pokedex/species-inventory.test.ts`.
 *
 * Contratos (P9-2A, implantados no LIVE e validados pela 5900):
 *  - 5403 `get_my_species_inventory_items(p_national_dex_number, p_limit 1..60, p_offset 0..10000,
 *    p_sort SET_NUMBER|RECENT)`: uma linha por ITEM (variante + idioma) do acervo do titular da
 *    sessão cuja carta tem a espécie principal pedida (`card_primary_species`). Totais da espécie
 *    repetidos em todas as linhas — só existem quando a página tem linhas.
 *  - 5404 `get_card_variant_species(p_card_variant_id)`: a espécie principal da carta (catálogo);
 *    zero linhas = sem correspondência reconhecida.
 *
 * Item ≠ exemplar: item é a carta diferente (variante + idioma); exemplar é a carta física.
 * livre + alocado = total (UNIQUE `physical_card_id` na allocation). Alocado ≠ conquistado: a
 * conquista continua com a 5204 ("Nas minhas Pokédex").
 */
import { acervoHref, formatCount } from "../colecoes/acervo.ts";

/** Primeira leitura da seção (a ficha nunca carrega todos os itens da espécie). */
export const SPECIES_INVENTORY_FIRST_PAGE = 12;
/** Cada "Mostrar mais" — dentro do limite por chamada da 5403 (1..60). */
export const SPECIES_INVENTORY_BATCH = 24;
/** Espelha os limites da 5403 (`p_limit` e `p_offset`). */
export const SPECIES_INVENTORY_MAX_LIMIT = 60;
export const SPECIES_INVENTORY_MAX_OFFSET = 10000;

export type SpeciesInventoryItem = {
  cardVariantId: string;
  languageCode: string;
  languageName: string;
  cardName: string;
  collectorNumber: string;
  collectorTotal: number | null;
  cardSetCode: string;
  cardSetName: string;
  isDefaultVariant: boolean;
  variantLabel: string | null;
  imagePath: string | null;
  variantTypeCode: string | null;
  rarityCode: string | null;
  copiesTotal: number;
  copiesFree: number;
  copiesAllocated: number;
  lastAddedAt: string;
};

/** Totais da espécie no acervo do titular (todas as páginas, não a soma da página). */
export type SpeciesInventoryTotals = { items: number; copies: number; free: number; allocated: number };

export type SpeciesInventoryPage = { items: SpeciesInventoryItem[]; totals: SpeciesInventoryTotals | null };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const LANGUAGE_CODE = /^[a-z]{2,3}(-[A-Z]{2})?$/;

function count(value: unknown): number | null {
  const n = typeof value === "string" && value.trim() !== "" ? Number(value) : value;
  return typeof n === "number" && Number.isSafeInteger(n) && n >= 0 ? n : null;
}

function text(value: unknown): string | null {
  return typeof value === "string" && value.trim() !== "" ? value : null;
}

function optionalText(value: unknown): string | null {
  return typeof value === "string" ? value : null;
}

/**
 * Página da 5403 → itens + totais. Qualquer linha fora do contrato (contagem negativa, livre +
 * alocado ≠ total, totais diferentes entre linhas, chave inválida) invalida a página inteira:
 * `null` = falha de leitura — a interface nunca mostra números que não fecham.
 */
export function parseSpeciesInventoryPage(data: unknown): SpeciesInventoryPage | null {
  if (!Array.isArray(data)) return null;
  const items: SpeciesInventoryItem[] = [];
  let totals: SpeciesInventoryTotals | null = null;
  for (const raw of data) {
    if (!raw || typeof raw !== "object") return null;
    const row = raw as Record<string, unknown>;
    const id = text(row.card_variant_id);
    const lang = text(row.language_code);
    const name = text(row.card_name);
    const number = text(row.collector_number);
    const setCode = text(row.card_set_code);
    const total = count(row.copies_total);
    const free = count(row.copies_free);
    const allocated = count(row.copies_allocated);
    const rowTotals = {
      items: count(row.items_total),
      copies: count(row.copies_sum),
      free: count(row.free_sum),
      allocated: count(row.allocated_sum),
    };
    if (!id || !UUID.test(id) || !lang || !LANGUAGE_CODE.test(lang) || !name || !number || !setCode) return null;
    if (total === null || free === null || allocated === null || total < 1 || free + allocated !== total) return null;
    if (rowTotals.items === null || rowTotals.copies === null || rowTotals.free === null || rowTotals.allocated === null) return null;
    const t = rowTotals as SpeciesInventoryTotals;
    if (t.items < 1 || t.copies < t.items || t.free + t.allocated !== t.copies) return null;
    if (totals && !sameTotals(totals, t)) return null;
    totals = t;
    const collectorTotal = row.collector_total === null || row.collector_total === undefined ? null : count(row.collector_total);
    items.push({
      cardVariantId: id.toLowerCase(),
      languageCode: lang,
      languageName: text(row.language_name) ?? lang,
      cardName: name,
      collectorNumber: number,
      collectorTotal: collectorTotal && collectorTotal > 0 ? collectorTotal : null,
      cardSetCode: setCode,
      cardSetName: text(row.card_set_name) ?? setCode,
      isDefaultVariant: row.is_default_variant === true,
      variantLabel: optionalText(row.variant_label),
      imagePath: optionalText(row.image_path),
      variantTypeCode: optionalText(row.variant_type_code),
      rarityCode: optionalText(row.rarity_code),
      copiesTotal: total,
      copiesFree: free,
      copiesAllocated: allocated,
      lastAddedAt: optionalText(row.last_added_at) ?? "",
    });
  }
  if (totals && items.length > totals.items) return null;
  return { items, totals };
}

export function sameTotals(a: SpeciesInventoryTotals, b: SpeciesInventoryTotals): boolean {
  return a.items === b.items && a.copies === b.copies && a.free === b.free && a.allocated === b.allocated;
}

export function itemKey(item: Pick<SpeciesInventoryItem, "cardVariantId" | "languageCode">): string {
  return `${item.cardVariantId}.${item.languageCode}`;
}

/**
 * Lista exibida na seção. `totals` vem da PRIMEIRA página e é preservado durante a expansão (a
 * 5403 não devolve totais numa página vazia). `changed` = o acervo mudou entre leituras (totais
 * diferentes, item repetido ou página vazia antes do fim) — a interface oferece atualizar a seção,
 * sem prometer uma fotografia imutável que a paginação por deslocamento não garante.
 */
export type SpeciesInventoryList = {
  items: SpeciesInventoryItem[];
  totals: SpeciesInventoryTotals;
  /** Próximo deslocamento da 5403 (= linhas já lidas, inclusive repetidas descartadas). */
  nextOffset: number;
  done: boolean;
  changed: boolean;
};

/** Primeira página → lista; `null` = acervo sem itens desta espécie (ausência real). */
export function startSpeciesInventory(page: SpeciesInventoryPage, requested = SPECIES_INVENTORY_FIRST_PAGE): SpeciesInventoryList | null {
  if (!page.totals || page.items.length === 0) return null;
  const nextOffset = page.items.length;
  return {
    items: page.items,
    totals: page.totals,
    nextOffset,
    done: isDone(page.totals, page.items.length, nextOffset, page.items.length < requested),
    changed: false,
  };
}

/** Acrescenta a página seguinte sem perder nem duplicar o que já está na tela. */
export function appendSpeciesInventory(list: SpeciesInventoryList, page: SpeciesInventoryPage, requested: number): SpeciesInventoryList {
  const seen = new Set(list.items.map(itemKey));
  const fresh = page.items.filter((item) => !seen.has(itemKey(item)));
  const repeated = fresh.length !== page.items.length;
  const totalsMoved = page.totals !== null && !sameTotals(page.totals, list.totals);
  const items = [...list.items, ...fresh];
  const nextOffset = list.nextOffset + page.items.length;
  const short = page.items.length < requested;
  // Página vazia (ou curta) antes de alcançar o total conhecido: itens saíram do acervo no meio.
  const endedEarly = short && items.length < list.totals.items;
  return {
    items,
    totals: list.totals,
    nextOffset,
    done: isDone(list.totals, items.length, nextOffset, short),
    changed: list.changed || repeated || totalsMoved || endedEarly || items.length > list.totals.items,
  };
}

function isDone(totals: SpeciesInventoryTotals, shown: number, nextOffset: number, short: boolean): boolean {
  return short || shown >= totals.items || nextOffset > SPECIES_INVENTORY_MAX_OFFSET;
}

/** Tamanho do próximo lote, nunca acima do limite por chamada nem além do total conhecido. */
export function nextBatchSize(list: Pick<SpeciesInventoryList, "items" | "totals">): number {
  const remaining = Math.max(list.totals.items - list.items.length, 1);
  return Math.min(SPECIES_INVENTORY_BATCH, SPECIES_INVENTORY_MAX_LIMIT, remaining);
}

/** Entrada do "Mostrar mais" vinda do cliente: só o que a 5403 aceita. */
export function validLoadMoreInput(nationalNumber: unknown, offset: unknown, limit: unknown): boolean {
  return (
    Number.isSafeInteger(nationalNumber) && (nationalNumber as number) >= 1 && (nationalNumber as number) <= 10000 &&
    Number.isSafeInteger(offset) && (offset as number) >= 0 && (offset as number) <= SPECIES_INVENTORY_MAX_OFFSET &&
    Number.isSafeInteger(limit) && (limit as number) >= 1 && (limit as number) <= SPECIES_INVENTORY_MAX_LIMIT
  );
}

// ---------------------------------------------------------------------------
// Texto
// ---------------------------------------------------------------------------

/** "39 cartas diferentes · 96 exemplares" */
export function inventoryHeadline(totals: SpeciesInventoryTotals): string {
  const items = totals.items === 1 ? "1 carta diferente" : `${formatCount(totals.items)} cartas diferentes`;
  const copies = totals.copies === 1 ? "1 exemplar" : `${formatCount(totals.copies)} exemplares`;
  return `${items} · ${copies}`;
}

/** "58 livres · 38 alocados" (livre + alocado = exemplares). */
export function inventoryBalance(totals: Pick<SpeciesInventoryTotals, "free" | "allocated">): string {
  return `${formatCount(totals.free)} ${totals.free === 1 ? "livre" : "livres"} · ${formatCount(totals.allocated)} ${totals.allocated === 1 ? "alocado" : "alocados"}`;
}

/** Disponibilidade curta do item: "Livre", "2 livres", "Alocado", "1 livre · 2 alocados". */
export function itemAvailability(item: Pick<SpeciesInventoryItem, "copiesFree" | "copiesAllocated" | "copiesTotal">): string {
  if (item.copiesAllocated === 0) return item.copiesTotal === 1 ? "Livre" : `${formatCount(item.copiesFree)} livres`;
  if (item.copiesFree === 0) return item.copiesTotal === 1 ? "Alocado" : `${formatCount(item.copiesAllocated)} alocados`;
  return inventoryBalance({ free: item.copiesFree, allocated: item.copiesAllocated });
}

/** "Mostrando 12 de 39 cartas" */
export function progressText(shown: number, total: number): string {
  return `Mostrando ${formatCount(Math.min(shown, total))} de ${formatCount(total)} ${total === 1 ? "carta" : "cartas"}`;
}

/** Detalhe existente do acervo — `/colecoes/acervo?carta=<variante>.<idioma>`. */
export function speciesItemHref(item: Pick<SpeciesInventoryItem, "cardVariantId" | "languageCode">): string {
  return acervoHref({ detail: { cardVariantId: item.cardVariantId, languageCode: item.languageCode } });
}

// ---------------------------------------------------------------------------
// P9-04 — carta → espécie (5404)
// ---------------------------------------------------------------------------

export type CardVariantSpecies = { nationalNumber: number; speciesName: string };

/**
 * Resposta da 5404. `{ species: null }` = leitura ok e carta sem espécie principal reconhecida;
 * `null` = resposta fora do contrato (tratada como falha: nada é exibido, nunca um vínculo
 * sem confirmação). PK `card_id` → no máximo uma linha.
 */
export function parseCardVariantSpecies(data: unknown): { species: CardVariantSpecies | null } | null {
  if (!Array.isArray(data) || data.length > 1) return null;
  if (data.length === 0) return { species: null };
  const row = data[0] as Record<string, unknown> | null;
  const number = row ? count(row.national_dex_number) : null;
  const name = row ? text(row.species_name) : null;
  if (number === null || number < 1 || number > 10000 || !name) return null;
  return { species: { nationalNumber: number, speciesName: name } };
}

/** "#025 Pikachu" — número nacional com 3 dígitos (4 a partir de 1000). */
export function speciesLinkLabel(species: CardVariantSpecies): string {
  return `#${String(species.nationalNumber).padStart(3, "0")} ${species.speciesName}`;
}

export function cardSpeciesHref(species: CardVariantSpecies): string {
  return `/pokedex/${species.nationalNumber}`;
}
