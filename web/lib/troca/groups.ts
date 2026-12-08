/**
 * CI-02B-4a — núcleo puro das páginas de gestão de troca ("Disponíveis para troca"; a mesma base servirá a
 * "Cartas protegidas", CI-02B-4b).
 *
 * A leitura é a 5421 (`get_my_trade_groups` / `get_my_trade_group_facets`): o banco filtra, agrupa (carta + variante
 * + idioma), conta e pagina; aqui só se valida a URL, se interpreta a resposta e se calcula a seleção da página.
 * A 5419 continua a única autoridade das classificações: nenhuma regra de elegibilidade é repetida aqui.
 */

import { CARD_CONDITION_CODES, cardConditionLabel } from "../colecoes/card-condition.ts";
import type { TradeState } from "./trade.ts";

export const AVAILABLE_PATH = "/colecoes/disponiveis-para-troca";
export const PROTECTED_PATH = "/colecoes/cartas-protegidas";
export const TRADE_GROUPS_PAGE_SIZE = 60;
export const TRADE_SEARCH_MAX = 100;
/** Maior página que a 5421 aceita (p_offset ≤ 100000). */
export const TRADE_GROUPS_MAX_PAGE = Math.floor(100000 / TRADE_GROUPS_PAGE_SIZE) + 1;

// ---------------------------------------------------------------- filtros na URL

export type TradeGroupFilters = {
  query: string | null;
  cardSetId: string | null;
  language: string | null;
  rarity: string | null;
  /** Códigos canônicos (M, NM, LP, MP, HP, DMG), na ordem canônica; vazio = todas. */
  conditions: string[];
};

export const NO_TRADE_GROUP_FILTERS: TradeGroupFilters = { query: null, cardSetId: null, language: null, rarity: null, conditions: [] };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const LANGUAGE = /^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})?$/;
const RARITY = /^[A-Z0-9][A-Z0-9_]{0,49}$/;

const first = (v: string | string[] | undefined) => (Array.isArray(v) ? v[0] : v);

/** Lê a URL com tolerância: valor inválido é ignorado (nunca erro); o banco revalida tudo. */
export function parseTradeGroupFilters(params: Record<string, string | string[] | undefined>): TradeGroupFilters {
  const q = (first(params.q) ?? "").trim().slice(0, TRADE_SEARCH_MAX);
  const set = (first(params.set) ?? "").trim();
  const lang = (first(params.idioma) ?? "").trim();
  const rarity = (first(params.raridade) ?? "").trim().toUpperCase();
  const wanted = new Set(
    (first(params.condicao) ?? "")
      .split(",")
      .map((c) => c.trim().toUpperCase())
      .filter(Boolean),
  );
  return {
    query: q || null,
    cardSetId: UUID.test(set) ? set.toLowerCase() : null,
    language: LANGUAGE.test(lang) ? lang : null,
    rarity: RARITY.test(rarity) ? rarity : null,
    conditions: CARD_CONDITION_CODES.filter((c) => wanted.has(c)),
  };
}

export function parseTradePage(value: string | string[] | undefined): number {
  const page = Number(first(value));
  return Number.isInteger(page) && page >= 1 && page <= TRADE_GROUPS_MAX_PAGE ? page : 1;
}

export function hasActiveTradeGroupFilters(f: TradeGroupFilters): boolean {
  return Boolean(f.query || f.cardSetId || f.language || f.rarity || f.conditions.length > 0);
}

/** Filtros de seleção (sem a busca), para o rótulo "Filtros · N". */
export function activeTradeSelectCount(f: TradeGroupFilters): number {
  return [f.cardSetId, f.language, f.rarity].filter(Boolean).length + (f.conditions.length > 0 ? 1 : 0);
}

export function tradeGroupsHref(path: string, f: TradeGroupFilters, page = 1): string {
  const params = new URLSearchParams();
  if (f.query) params.set("q", f.query);
  if (f.cardSetId) params.set("set", f.cardSetId);
  if (f.language) params.set("idioma", f.language);
  if (f.rarity) params.set("raridade", f.rarity);
  if (f.conditions.length > 0) params.set("condicao", f.conditions.join(","));
  if (page > 1) params.set("pagina", String(page));
  const query = params.toString();
  return query ? `${path}?${query}` : path;
}

/** Argumentos da 5421 (valores já validados; o banco revalida). */
export function tradeGroupArgs(state: TradeState, f: TradeGroupFilters, page: number) {
  return {
    p_state: state,
    p_search: f.query,
    p_card_set_id: f.cardSetId,
    p_language: f.language,
    p_rarity: f.rarity,
    p_conditions: f.conditions.length > 0 ? f.conditions : null,
    p_limit: TRADE_GROUPS_PAGE_SIZE,
    p_offset: (page - 1) * TRADE_GROUPS_PAGE_SIZE,
  };
}

// ---------------------------------------------------------------- resposta da 5421

export type TradeGroupCopy = { id: string; condition: string; classifiedAt: string };

export type TradeGroup = {
  /** variante + idioma (a mesma chave da 5419 e do painel). */
  key: string;
  cardVariantId: string;
  language: string;
  cardId: string;
  cardName: string;
  number: string;
  total: number | null;
  setId: string;
  setCode: string;
  setName: string;
  rarityCode: string;
  rarityName: string;
  variantLabel: string | null;
  isDefaultVariant: boolean;
  imagePathPt: string | null;
  imagePathEn: string | null;
  /** Exemplares que atendem aos filtros (os listados em `copies`). */
  copyCount: number;
  /** Exemplares do grupo neste estado, sem o filtro de condição. */
  stateCopyCount: number;
  copies: TradeGroupCopy[];
};

export type TradeGroupTotals = { groups: number; copies: number; cards: number; sets: number };
export type TradeGroupPage = { groups: TradeGroup[]; totals: TradeGroupTotals };

const int = (v: unknown): number | null => {
  const n = typeof v === "string" && /^\d+$/.test(v) ? Number(v) : v;
  return typeof n === "number" && Number.isInteger(n) && n >= 0 ? n : null;
};
const str = (v: unknown): string | null => (typeof v === "string" && v.length > 0 ? v : null);
const optStr = (v: unknown): string | null => (typeof v === "string" && v.length > 0 ? v : null);

function parseCopies(v: unknown): TradeGroupCopy[] | null {
  if (!Array.isArray(v) || v.length === 0) return null;
  const out: TradeGroupCopy[] = [];
  for (const c of v as Record<string, unknown>[]) {
    const id = str(c?.physical_card_id);
    const condition = str(c?.condition_code);
    const at = str(c?.classified_at);
    if (!id || !UUID.test(id) || !condition || !at) return null;
    out.push({ id: id.toLowerCase(), condition, classifiedAt: at });
  }
  return out;
}

/** Linhas da 5421 → página. Qualquer linha fora do formato invalida a página inteira (nunca meia resposta). */
export function parseTradeGroups(rows: unknown): TradeGroupPage | null {
  if (!Array.isArray(rows)) return null;
  const groups: TradeGroup[] = [];
  let totals: TradeGroupTotals = { groups: 0, copies: 0, cards: 0, sets: 0 };
  for (const [i, r] of (rows as Record<string, unknown>[]).entries()) {
    const variant = str(r?.card_variant_id);
    const language = str(r?.language_code);
    const cardId = str(r?.card_id);
    const cardName = str(r?.card_name);
    const number = str(r?.collector_number);
    const setId = str(r?.card_set_id);
    const setCode = str(r?.card_set_code);
    const setName = str(r?.card_set_name);
    const rarityCode = str(r?.rarity_code);
    const rarityName = str(r?.rarity_name);
    const copyCount = int(r?.copy_count);
    const stateCopyCount = int(r?.state_copy_count);
    const copies = parseCopies(r?.copies);
    const t = { groups: int(r?.total_groups), copies: int(r?.total_copies), cards: int(r?.total_cards), sets: int(r?.total_sets) };
    if (!variant || !language || !cardId || !cardName || !number || !setId || !setCode || !setName || !rarityCode || !rarityName
        || copyCount === null || stateCopyCount === null || !copies || copies.length !== copyCount
        || t.groups === null || t.copies === null || t.cards === null || t.sets === null) {
      return null;
    }
    if (i === 0) totals = { groups: t.groups, copies: t.copies, cards: t.cards, sets: t.sets };
    groups.push({
      key: `${variant}.${language}`,
      cardVariantId: variant,
      language,
      cardId,
      cardName,
      number,
      total: int(r?.collector_total),
      setId,
      setCode,
      setName,
      rarityCode,
      rarityName,
      variantLabel: optStr(r?.variant_label),
      isDefaultVariant: r?.is_default_variant === true,
      imagePathPt: optStr(r?.image_path_pt),
      imagePathEn: optStr(r?.image_path_en),
      copyCount,
      stateCopyCount,
      copies,
    });
  }
  return { groups, totals };
}

export type TradeFacetOption = { value: string; label: string; count: number; detail?: string };
export type TradeFacets = {
  copies: number;
  groups: number;
  cards: number;
  sets: number;
  cardSets: TradeFacetOption[];
  languages: TradeFacetOption[];
  rarities: TradeFacetOption[];
  conditions: TradeFacetOption[];
};

export function parseTradeFacets(v: unknown, languageLabel: (code: string) => string = (c) => c): TradeFacets | null {
  const o = v as Record<string, unknown> | null;
  if (!o || typeof o !== "object") return null;
  const copies = int(o.copies), groups = int(o.groups), cards = int(o.cards), sets = int(o.sets);
  if (copies === null || groups === null || cards === null || sets === null) return null;
  const list = (x: unknown, map: (r: Record<string, unknown>) => TradeFacetOption | null): TradeFacetOption[] | null => {
    if (!Array.isArray(x)) return null;
    const out: TradeFacetOption[] = [];
    for (const r of x as Record<string, unknown>[]) {
      const m = map(r);
      if (!m) return null;
      out.push(m);
    }
    return out;
  };
  const n = (r: Record<string, unknown>) => int(r.copies);
  const cardSets = list(o.card_sets, (r) => (str(r.id) && str(r.name) && n(r) !== null ? { value: String(r.id), label: String(r.name), detail: optStr(r.code) ?? undefined, count: n(r)! } : null));
  const languages = list(o.languages, (r) => (str(r.code) && n(r) !== null ? { value: String(r.code), label: languageLabel(String(r.code)), count: n(r)! } : null));
  const rarities = list(o.rarities, (r) => (str(r.code) && str(r.name) && n(r) !== null ? { value: String(r.code), label: String(r.name), count: n(r)! } : null));
  const conditions = list(o.conditions, (r) => (str(r.code) && n(r) !== null ? { value: String(r.code), label: cardConditionLabel(r.code)?.short ?? String(r.code), count: n(r)! } : null));
  if (!cardSets || !languages || !rarities || !conditions) return null;
  return { copies, groups, cards, sets, cardSets, languages, rarities, conditions };
}

// ---------------------------------------------------------------- apresentação

/** "2 NM · 1 DM" — na ordem que a 5421 já entrega (condição canônica). */
export function conditionSummary(copies: readonly TradeGroupCopy[]): string {
  const counts = new Map<string, number>();
  for (const c of copies) counts.set(c.condition, (counts.get(c.condition) ?? 0) + 1);
  return [...counts].map(([code, n]) => `${n} ${cardConditionLabel(code)?.short ?? code}`).join(" · ");
}

/** "Exemplar 2 · NM": posição dentro do grupo (a ordem estável da 5421) + condição. */
export function copyLabel(g: TradeGroup, c: TradeGroupCopy): string {
  const index = g.copies.findIndex((x) => x.id === c.id);
  return `Exemplar ${index + 1} · ${cardConditionLabel(c.condition)?.short ?? c.condition}`;
}

export type TradeKpi = { key: string; value: number | null; name: string; hint: string; lead?: boolean };

/** Indicadores do estado inteiro (facetas da 5421), não da página nem do filtro. */
export function stateKpis(f: TradeFacets | null, state: TradeState): TradeKpi[] {
  const plural = (n: number | null, one: string, many: string) => (n === 1 ? one : many);
  const lead =
    state === "AVAILABLE"
      ? { one: "Exemplar disponível", many: "Exemplares disponíveis", hint: "físicos, para troca" }
      : { one: "Exemplar protegido", many: "Exemplares protegidos", hint: "físicos, não negociáveis" };
  return [
    { key: "copies", value: f?.copies ?? null, name: plural(f?.copies ?? null, lead.one, lead.many), hint: f ? lead.hint : "indisponível agora", lead: true },
    { key: "cards", value: f?.cards ?? null, name: plural(f?.cards ?? null, "Carta", "Cartas"), hint: f ? `${f.groups} ${f.groups === 1 ? "variante e idioma" : "variantes e idiomas"}` : "indisponível agora" },
    { key: "sets", value: f?.sets ?? null, name: plural(f?.sets ?? null, "Set", "Sets"), hint: f ? "diferentes" : "indisponível agora" },
  ];
}

export const availableKpis = (f: TradeFacets | null): TradeKpi[] => stateKpis(f, "AVAILABLE");

export function tradeResultSummary(totals: TradeGroupTotals, format: (n: number) => string = String): string {
  if (totals.groups === 0) return "Nenhum exemplar encontrado";
  const cards = totals.groups === 1 ? "1 carta" : `${format(totals.groups)} cartas`;
  const copies = totals.copies === 1 ? "1 exemplar" : `${format(totals.copies)} exemplares`;
  return `${copies} em ${cards}`;
}

// ---------------------------------------------------------------- seleção (página)

/**
 * Seleção EXPRESSA de exemplares físicos desta página: começa vazia, só entra o que o colecionador marcar.
 * Marcar uma carta marca só os exemplares que a 5421 devolveu para ela (os que atendem aos filtros ativos).
 * Página, filtro ou busca diferentes recomeçam a seleção (a página guarda o escopo; ver available-view).
 */
export type CopySelection = ReadonlySet<string>;
export const emptyCopySelection = (): CopySelection => new Set();

export function groupSelectionState(sel: CopySelection, g: TradeGroup): "all" | "some" | "none" {
  const n = g.copies.filter((c) => sel.has(c.id)).length;
  return n === 0 ? "none" : n === g.copies.length ? "all" : "some";
}

export function setSelectedCopies(sel: CopySelection, ids: Iterable<string>, on: boolean): CopySelection {
  const next = new Set(sel);
  for (const id of ids) {
    if (on) next.add(id);
    else next.delete(id);
  }
  return next;
}

/** Carta inteira: se nem todos estão marcados, marca todos; se todos, desmarca todos. */
export function toggleGroupSelection(sel: CopySelection, g: TradeGroup): CopySelection {
  return setSelectedCopies(sel, g.copies.map((c) => c.id), groupSelectionState(sel, g) !== "all");
}

export function pageCopyIds(groups: readonly TradeGroup[]): string[] {
  return groups.flatMap((g) => g.copies.map((c) => c.id));
}

/** Seleção efetiva = recortada pelos exemplares que a página mostra agora (nunca envia id fora da tela). */
export function effectiveSelection(sel: CopySelection, groups: readonly TradeGroup[]): string[] {
  return pageCopyIds(groups).filter((id) => sel.has(id));
}

export function withdrawQuestion(n: number): string {
  return n === 1 ? "Retirar 1 exemplar da troca?" : `Retirar ${n} exemplares da troca?`;
}

// ---------------------------------------------------------------- depois de remover a proteção (Cartas protegidas)

/** Estado de um exemplar segundo a 5419 (`get_my_trade_states`): a única fonte de elegibilidade. */
export type CopyTradeState = { id: string; state: "NONE" | "AVAILABLE" | "NOT_NEGOTIABLE"; blockedBy: "NOT_NEGOTIABLE" | "COLLECTION" | "BINDER" | null };

export function parseTradeStates(rows: unknown): CopyTradeState[] | null {
  if (!Array.isArray(rows)) return null;
  const out: CopyTradeState[] = [];
  for (const r of rows as Record<string, unknown>[]) {
    const id = str(r?.physical_card_id);
    const state = r?.state;
    const blocked = r?.blocked_by ?? null;
    if (!id || !UUID.test(id) || (state !== "NONE" && state !== "AVAILABLE" && state !== "NOT_NEGOTIABLE")) return null;
    if (blocked !== null && blocked !== "NOT_NEGOTIABLE" && blocked !== "COLLECTION" && blocked !== "BINDER") return null;
    out.push({ id: id.toLowerCase(), state, blockedBy: blocked });
  }
  return out;
}

/**
 * Oferta opcional "Disponibilizar para troca" depois de remover a proteção. Não cria regra própria: só repete o que a
 * 5419 já informou (estado do exemplar, motivo de bloqueio e `can_offer` da visão geral). Na dúvida (leitura
 * ausente), NÃO oferece. A gravação continua passando pela 5419, que revalida tudo.
 */
export type MakeAvailableOffer = { offer: true } | { offer: false; reason: string };

export function makeAvailableOffer(copy: CopyTradeState | null | undefined, canOffer: boolean | null): MakeAvailableOffer {
  if (!copy || canOffer === null) return { offer: false, reason: "Não conseguimos confirmar agora se ele pode ser disponibilizado. Você pode fazer isso depois pelo Meu acervo." };
  if (copy.state === "AVAILABLE") return { offer: false, reason: "Ele já está disponível para troca." };
  if (copy.state === "NOT_NEGOTIABLE") return { offer: false, reason: "Ele continua protegido." };
  if (copy.blockedBy === "COLLECTION") return { offer: false, reason: "Ele está numa coleção; exemplares organizados não entram na troca." };
  if (copy.blockedBy === "BINDER") return { offer: false, reason: "Ele está num fichário; exemplares organizados não entram na troca." };
  if (!canOffer) return { offer: false, reason: "Disponibilizar cartas para troca é exclusivo para maiores de 18 anos." };
  return { offer: true };
}
