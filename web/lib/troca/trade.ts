// CI-02B-2 — "Preparar cartas para troca": núcleo puro (sem rede, sem React).
//
// Fonte única das regras: a 5419 (elegibilidade, estratégias, classificação, paginação por chave e contagens
// reais de cada lote). A 5420 só identifica os exemplares que a 5419 devolveu. Aqui ficam apenas: conversão das
// respostas, agrupamento para exibição (variante + idioma, a chave canônica da 5419 e de "Cartas repetidas"),
// a seleção da prévia (todos marcados, desmarcar é local), filtros, divisão em lotes de 500 e o resumo honesto
// de cada operação — nada é dado como feito antes do retorno do banco.

export const TRADE_BATCH_MAX = 500;
export const TRADE_PAGE_LIMIT = 500;

export type TradeStrategy = "KEEP_ONE" | "ALL_FREE";
export type TradeAction = "MAKE_AVAILABLE" | "WITHDRAW" | "PROTECT" | "UNPROTECT";
export type TradeState = "AVAILABLE" | "NOT_NEGOTIABLE";

// ---------------------------------------------------------------- visão geral (5419)

export type TradeOverview = {
  canOffer: boolean;
  copies: number;
  available: number;
  notNegotiable: number;
  /** Livres e sem marcação: candidatos de "todos os livres". */
  free: number;
  /** Sem marcação, mas em coleção ou fichário (nunca elegíveis). */
  organized: number;
  candidates: Record<TradeStrategy, number>;
  revocations: number;
  discoveryOpen: boolean;
};

const int = (v: unknown): number | null => (typeof v === "number" && Number.isInteger(v) && v >= 0 ? v : null);
const str = (v: unknown): string | null => (typeof v === "string" && v.length > 0 ? v : null);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const isUuid = (v: unknown): v is string => typeof v === "string" && UUID.test(v);

export function parseOverview(raw: unknown): TradeOverview | null {
  if (!raw || typeof raw !== "object") return null;
  const o = raw as Record<string, unknown>;
  const c = (o.candidates ?? {}) as Record<string, unknown>;
  const n = [o.copies, o.available, o.not_negotiable, o.free, o.organized, c.KEEP_ONE, c.ALL_FREE, o.revocations].map(int);
  if (n.some((x) => x === null) || typeof o.can_offer !== "boolean") return null;
  const [copies, available, notNegotiable, free, organized, keepOne, allFree, revocations] = n as number[];
  return {
    canOffer: o.can_offer,
    copies: copies!,
    available: available!,
    notNegotiable: notNegotiable!,
    free: free!,
    organized: organized!,
    candidates: { KEEP_ONE: keepOne!, ALL_FREE: allFree! },
    revocations: revocations!,
    discoveryOpen: o.discovery_open === true,
  };
}

/**
 * As quatro situações em que um exemplar pode estar — partição do acervo, sem dupla contagem:
 * livres (sem marcação), organizados (sem marcação, em coleção/fichário), disponíveis e protegidos.
 * Um protegido em coleção conta só como protegido (a marcação vence).
 */
export function overviewPartition(o: TradeOverview): { free: number; organized: number; available: number; notNegotiable: number; total: number; consistent: boolean } {
  const total = o.free + o.organized + o.available + o.notNegotiable;
  return { free: o.free, organized: o.organized, available: o.available, notNegotiable: o.notNegotiable, total, consistent: total === o.copies };
}

// ---------------------------------------------------------------- linhas da 5419 e da 5420

export type CandidateRow = { id: string; groupCopies: number; groupPreserved: number };
export type ClassifiedRow = { id: string; state: TradeState; classifiedAt: string };
export type RevocationRow = { id: string; reason: "COLLECTION" | "BINDER"; revokedAt: string };

export function parseCandidates(rows: unknown): CandidateRow[] | null {
  if (!Array.isArray(rows)) return null;
  const out: CandidateRow[] = [];
  for (const r of rows as Record<string, unknown>[]) {
    const gc = int(r?.group_copies);
    const gp = int(r?.group_preserved);
    if (!isUuid(r?.physical_card_id) || gc === null || gp === null) return null;
    out.push({ id: r.physical_card_id.toLowerCase(), groupCopies: gc, groupPreserved: gp });
  }
  return out;
}

export function parseClassified(rows: unknown): ClassifiedRow[] | null {
  if (!Array.isArray(rows)) return null;
  const out: ClassifiedRow[] = [];
  for (const r of rows as Record<string, unknown>[]) {
    if (!isUuid(r?.physical_card_id) || (r.state !== "AVAILABLE" && r.state !== "NOT_NEGOTIABLE")) return null;
    out.push({ id: r.physical_card_id.toLowerCase(), state: r.state, classifiedAt: str(r.classified_at) ?? "" });
  }
  return out;
}

export function parseRevocations(rows: unknown): RevocationRow[] | null {
  if (!Array.isArray(rows)) return null;
  const out: RevocationRow[] = [];
  for (const r of rows as Record<string, unknown>[]) {
    if (!isUuid(r?.physical_card_id) || (r.reason !== "COLLECTION" && r.reason !== "BINDER")) return null;
    out.push({ id: r.physical_card_id.toLowerCase(), reason: r.reason, revokedAt: str(r.revoked_at) ?? "" });
  }
  return out;
}

/** Identificação de um exemplar físico (5420). `imageUrl` é resolvida no servidor. */
export type CopyDetail = {
  id: string;
  cardId: string;
  cardName: string;
  number: string;
  total: number | null;
  setCode: string;
  setName: string;
  setReleaseDate: string | null;
  setReleaseOrder: number;
  collectorOrder: number;
  variantId: string;
  variantLabel: string | null;
  isDefaultVariant: boolean;
  language: string;
  condition: string;
  imageUrl: string | null;
};

export function parseDetails(rows: unknown, imageUrl: (pt: string | null, en: string | null) => string | null): CopyDetail[] | null {
  if (!Array.isArray(rows)) return null;
  const out: CopyDetail[] = [];
  for (const r of rows as Record<string, unknown>[]) {
    const ro = int(r?.card_set_release_order);
    const co = int(r?.collector_order);
    if (!isUuid(r?.physical_card_id) || !isUuid(r?.card_id) || !isUuid(r?.card_variant_id) || ro === null || co === null) return null;
    const name = str(r.card_name), number = str(r.collector_number), setCode = str(r.card_set_code), setName = str(r.card_set_name);
    const language = str(r.language_code), condition = str(r.condition_code);
    if (!name || !number || !setCode || !setName || !language || !condition) return null;
    out.push({
      id: r.physical_card_id.toLowerCase(),
      cardId: r.card_id.toLowerCase(),
      cardName: name,
      number,
      total: int(r.collector_total),
      setCode,
      setName,
      setReleaseDate: str(r.card_set_release_date),
      setReleaseOrder: ro,
      collectorOrder: co,
      variantId: r.card_variant_id.toLowerCase(),
      variantLabel: str(r.variant_label),
      isDefaultVariant: r.is_default_variant === true,
      language,
      condition,
      imageUrl: imageUrl(str(r.image_path_pt), str(r.image_path_en)),
    });
  }
  return out;
}

// ---------------------------------------------------------------- agrupamento (variante + idioma)

export type CopyGroup = {
  /** Chave canônica: variante + idioma (a mesma da 5419 e de "Cartas repetidas"). */
  key: string;
  card: Pick<CopyDetail, "cardId" | "cardName" | "number" | "total" | "setCode" | "setName" | "variantId" | "variantLabel" | "isDefaultVariant" | "language" | "imageUrl">;
  /** Exemplares físicos do grupo — nunca fundidos: cada um com o seu id e a sua condição. */
  copies: CopyDetail[];
  /** Da 5419 (só candidatos): exemplares do grupo no acervo inteiro e quantos já estão preservados. */
  groupCopies: number | null;
  groupPreserved: number | null;
  sort: [string, number, number, string];
};

const CONDITION_ORDER: Record<string, number> = { M: 1, NM: 2, LP: 3, MP: 4, HP: 5, DMG: 6 };

export function groupCopies(details: CopyDetail[], candidates?: Map<string, CandidateRow>): CopyGroup[] {
  const groups = new Map<string, CopyGroup>();
  for (const d of details) {
    const key = `${d.variantId}.${d.language}`;
    let g = groups.get(key);
    if (!g) {
      const c = candidates?.get(d.id);
      g = {
        key,
        card: {
          cardId: d.cardId, cardName: d.cardName, number: d.number, total: d.total, setCode: d.setCode, setName: d.setName,
          variantId: d.variantId, variantLabel: d.variantLabel, isDefaultVariant: d.isDefaultVariant, language: d.language, imageUrl: d.imageUrl,
        },
        copies: [],
        groupCopies: c ? c.groupCopies : null,
        groupPreserved: c ? c.groupPreserved : null,
        // Ordem canônica do Acervo: Set mais recente primeiro, depois a ordem do checklist, depois o idioma.
        sort: [d.setReleaseDate ?? "", d.setReleaseOrder, d.collectorOrder, d.language],
      };
      groups.set(key, g);
    }
    g.copies.push(d);
  }
  const list = [...groups.values()];
  for (const g of list) {
    g.copies.sort((a, b) => (CONDITION_ORDER[a.condition] ?? 9) - (CONDITION_ORDER[b.condition] ?? 9) || a.id.localeCompare(b.id));
  }
  return list.sort(
    (a, b) =>
      b.sort[0].localeCompare(a.sort[0]) || b.sort[1] - a.sort[1] || a.sort[2] - b.sort[2] || a.sort[3].localeCompare(b.sort[3]) || a.key.localeCompare(b.key),
  );
}

// ---------------------------------------------------------------- filtros da prévia

export type GroupFilter = {
  set: string | null;
  language: string | null;
  text: string;
  rarity?: string | null;
  /** Condições do EXEMPLAR (códigos canônicos M, NM, LP, MP, HP, DMG). Vazio ou ausente = todas. */
  conditions?: ReadonlySet<string> | null;
};

/** Ordem canônica da escala de condição (card_condition.condition_order, C-105). */
export const CONDITION_CODES = ["M", "NM", "LP", "MP", "HP", "DMG"] as const;

/** Condições presentes nos exemplares, na ordem canônica. */
export function conditionOptions(groups: CopyGroup[]): string[] {
  const present = new Set<string>();
  for (const g of groups) for (const c of g.copies) present.add(c.condition);
  return [...CONDITION_CODES.filter((c) => present.has(c)), ...[...present].filter((c) => !(CONDITION_CODES as readonly string[]).includes(c)).sort()];
}

/**
 * Aplica os filtros: os de carta (busca, Set, idioma, raridade) escolhem os grupos; o de condição age POR EXEMPLAR,
 * deixando em cada grupo só os exemplares das condições escolhidas (grupo sem nenhum sai). Só apresentação: devolve
 * cópias dos grupos, nunca mexe na seleção nem no estado de negociação.
 */
export function applyFilters(groups: CopyGroup[], f: GroupFilter, rarity?: RarityIndex): CopyGroup[] {
  const conds = f.conditions && f.conditions.size > 0 ? f.conditions : null;
  const out: CopyGroup[] = [];
  for (const g of groups) {
    if (!groupMatches(g, f, rarity)) continue;
    if (!conds) {
      out.push(g);
      continue;
    }
    const copies = g.copies.filter((c) => conds.has(c.condition));
    if (copies.length > 0) out.push(copies.length === g.copies.length ? g : { ...g, copies });
  }
  return out;
}

// ---------------------------------------------------------------- raridade (somente apresentação)
//
// Fonte canônica: card.rarity_id → rarity (code, name, display_order). Chega ao painel por leituras já existentes do
// titular, sem migration nova: 5159 (get_my_inventory_items: rarity_code por variante + idioma — a mesma chave dos
// grupos) e 5355 (get_rarity_catalog: nome canônico e ordem). Nunca deduzida de número, nome ou acabamento.

export const NO_RARITY = "__none__";
export type RarityEntry = { code: string; name: string; order: number };
/** `byKey`: chave do grupo → código (ou null = carta sem raridade definida). Chave ausente = desconhecida. */
export type RarityIndex = { byKey: ReadonlyMap<string, string | null>; catalog: RarityEntry[]; complete: boolean };

export function rarityIndex(entries: Array<[string, string | null]>, catalog: RarityEntry[], complete: boolean): RarityIndex {
  return { byKey: new Map(entries), catalog: [...catalog].sort((a, b) => a.order - b.order || a.code.localeCompare(b.code)), complete };
}

/** Raridades presentes nos grupos, na ordem canônica do catálogo; código fora do catálogo aparece com o próprio código. */
export function rarityOptions(groups: CopyGroup[], idx: RarityIndex): Array<{ value: string; label: string }> {
  const present = new Set<string>();
  let none = false;
  for (const g of groups) {
    const r = idx.byKey.get(g.key);
    if (r === null) none = true;
    else if (r !== undefined) present.add(r);
  }
  const known = idx.catalog.filter((e) => present.has(e.code)).map((e) => ({ value: e.code, label: e.name }));
  const unknown = [...present].filter((c) => !idx.catalog.some((e) => e.code === c)).sort().map((c) => ({ value: c, label: c }));
  return [...known, ...unknown, ...(none ? [{ value: NO_RARITY, label: "Sem raridade definida" }] : [])];
}

function rarityMatches(g: CopyGroup, wanted: string, idx: RarityIndex | undefined): boolean {
  const r = idx?.byKey.get(g.key);
  if (r === undefined) return false;
  return wanted === NO_RARITY ? r === null : r === wanted;
}

const fold = (s: string) => s.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();

/**
 * Nome (sem acento/caixa), número ou Set.
 * - Número completo, com ou sem "#", zeros e total: "SWSH095", "#swsh095/307", "58/102", "058".
 * - Número com letras também por início, para digitar aos poucos: "swsh", "swsh09", "tg" (só com letras: "1" não
 *   traz 10–199).
 * - Set por código ou nome: "swshp", "Reinado Delta".
 * Os números vêm da 5420 exatamente como gravados no catálogo (ex.: "SWSH095", "TG05", "58").
 */
export function groupMatches(g: CopyGroup, f: GroupFilter, rarity?: RarityIndex): boolean {
  if (f.set && g.card.setCode !== f.set) return false;
  if (f.language && g.card.language !== f.language) return false;
  if (f.rarity && !rarityMatches(g, f.rarity, rarity)) return false;
  const raw = f.text.trim().replace(/^#+\s*/, "");
  if (raw === "") return true;
  if (fold(g.card.cardName).includes(fold(raw))) return true;
  const [numPart = "", totalPart] = raw.split("/").map((s) => s.trim().replace(/^#+\s*/, ""));
  const norm = (s: string) => s.toUpperCase().replace(/^0+(?=\d)/, "");
  const number = norm(g.card.number);
  if (numPart !== "") {
    const exact = norm(numPart) === number;
    const prefix = totalPart === undefined && /[A-Za-z]/.test(numPart) && /\d/.test(g.card.number) && number.startsWith(numPart.toUpperCase());
    if (exact || prefix) {
      return totalPart === undefined || totalPart === "" || (g.card.total !== null && norm(totalPart) === String(g.card.total));
    }
  }
  if (totalPart === undefined && (g.card.setCode.toLowerCase().startsWith(raw.toLowerCase()) || fold(g.card.setName).includes(fold(raw)))) return true;
  return false;
}

export function filterOptions(groups: CopyGroup[]): { sets: Array<{ code: string; name: string }>; languages: string[] } {
  const sets = new Map<string, string>();
  const langs = new Set<string>();
  for (const g of groups) {
    sets.set(g.card.setCode, g.card.setName);
    langs.add(g.card.language);
  }
  return { sets: [...sets].map(([code, name]) => ({ code, name })), languages: [...langs].sort() };
}

// ---------------------------------------------------------------- seleção da prévia

/**
 * Seleção EXPRESSA: toda preparação começa com nada marcado; só entra o que o colecionador marcar (por exemplar,
 * por carta, "Marcar filtrados" ou "Marcar todos"). Filtros só mudam o que se vê, nunca a seleção. Marcar e
 * desmarcar são locais e não gravam nada — diferente de "Não negociar", que é uma ação do banco.
 */
export type Selection = { included: ReadonlySet<string> };

export const emptySelection = (): Selection => ({ included: new Set() });

export function isCopySelected(sel: Selection, id: string): boolean {
  return sel.included.has(id);
}

export function groupSelectionState(sel: Selection, g: CopyGroup): "all" | "some" | "none" {
  const n = g.copies.filter((c) => sel.included.has(c.id)).length;
  return n === g.copies.length && n > 0 ? "all" : n === 0 ? "none" : "some";
}

export function setCopies(sel: Selection, ids: Iterable<string>, selected: boolean): Selection {
  const next = new Set(sel.included);
  for (const id of ids) {
    if (selected) next.add(id);
    else next.delete(id);
  }
  return { included: next };
}

export function toggleGroup(sel: Selection, g: CopyGroup): Selection {
  return setCopies(sel, g.copies.map((c) => c.id), groupSelectionState(sel, g) !== "all");
}

/** Ids marcados que ainda estão na prévia, na ordem dos grupos (estável): exatamente o que a confirmação envia. */
export function selectedIds(sel: Selection, groups: CopyGroup[]): string[] {
  const ids: string[] = [];
  for (const g of groups) for (const c of g.copies) if (sel.included.has(c.id)) ids.push(c.id);
  return ids;
}

export function selectionCounts(sel: Selection, groups: CopyGroup[]): { copies: number; cards: number; total: number } {
  let copies = 0, cards = 0, total = 0;
  for (const g of groups) {
    const n = g.copies.filter((c) => sel.included.has(c.id)).length;
    total += g.copies.length;
    copies += n;
    if (n > 0) cards += 1;
  }
  return { copies, cards, total };
}

// ---------------------------------------------------------------- lotes e resultado

export function chunk<T>(items: T[], size = TRADE_BATCH_MAX): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < items.length; i += size) out.push(items.slice(i, i + size));
  return out;
}

export type BatchCounts = {
  requested: number;
  changed: number;
  unchanged: number;
  ineligible: number;
  ineligibleProtected: number;
  ineligibleCollection: number;
  ineligibleBinder: number;
};

export function parseBatchCounts(rows: unknown): BatchCounts | null {
  const r = (Array.isArray(rows) ? rows[0] : rows) as Record<string, unknown> | undefined;
  if (!r) return null;
  const v = [r.requested_count, r.changed_count, r.unchanged_count, r.ineligible_count, r.ineligible_protected, r.ineligible_collection, r.ineligible_binder].map(int);
  if (v.some((x) => x === null)) return null;
  const [requested, changed, unchanged, ineligible, p, c, b] = v as number[];
  // O banco já garante (TRADE_COUNT_MISMATCH); conferido de novo aqui: contagem incoerente não é exibida.
  if (changed! + unchanged! + ineligible! !== requested! || p! + c! + b! !== ineligible!) return null;
  return { requested: requested!, changed: changed!, unchanged: unchanged!, ineligible: ineligible!, ineligibleProtected: p!, ineligibleCollection: c!, ineligibleBinder: b! };
}

export type TradeErrorCode =
  | "NOT_AUTHENTICATED"
  | "AGE_RESTRICTED"
  | "PHYSICAL_CARD_NOT_FOUND"
  | "INVALID_BATCH"
  | "BATCH_TOO_LARGE"
  | "TRADE_COUNT_MISMATCH"
  | "UNAVAILABLE";

export function tradeErrorCode(message: string | undefined | null): TradeErrorCode {
  const m = message ?? "";
  for (const code of ["NOT_AUTHENTICATED", "AGE_RESTRICTED", "PHYSICAL_CARD_NOT_FOUND", "INVALID_BATCH", "BATCH_TOO_LARGE", "TRADE_COUNT_MISMATCH"] as const) {
    if (m.includes(code)) return code;
  }
  return "UNAVAILABLE";
}

export const TRADE_ERROR_MESSAGES: Record<TradeErrorCode, string> = {
  NOT_AUTHENTICATED: "Sua sessão expirou. Entre novamente para continuar.",
  AGE_RESTRICTED: "Disponibilizar cartas para troca é exclusivo para maiores de 18 anos.",
  PHYSICAL_CARD_NOT_FOUND: "Algum exemplar deste lote saiu do seu acervo. Atualize a prévia e tente de novo.",
  INVALID_BATCH: "Não foi possível enviar este lote. Atualize a prévia e tente de novo.",
  BATCH_TOO_LARGE: "Lote grande demais. Atualize a prévia e tente de novo.",
  TRADE_COUNT_MISMATCH: "Não conseguimos conferir o resultado deste lote. Tentar de novo é seguro: o que já estiver feito não muda.",
  // Sem resposta não dá para saber se o banco gravou (a conexão pode cair depois da gravação): nunca dizer "nada foi gravado".
  UNAVAILABLE: "Não conseguimos confirmar este lote. Tentar de novo é seguro: o que já estiver feito não muda.",
};

/** Estado de cada lote de uma operação: só "done" conta como feito (o banco confirmou). */
export type BatchState =
  | { status: "pending" }
  | { status: "running" }
  | { status: "done"; counts: BatchCounts }
  | { status: "failed"; code: TradeErrorCode };

export type RunSummary = {
  batches: number;
  done: number;
  failed: number;
  pending: number;
  totals: BatchCounts;
  /** Ids dos lotes que ainda não foram confirmados (falhos ou não enviados): é o que "Tentar de novo" envia. */
  remainingIds: string[];
  firstError: TradeErrorCode | null;
};

export function summarizeRun(batches: string[][], states: BatchState[]): RunSummary {
  const totals: BatchCounts = { requested: 0, changed: 0, unchanged: 0, ineligible: 0, ineligibleProtected: 0, ineligibleCollection: 0, ineligibleBinder: 0 };
  let done = 0, failed = 0, pending = 0;
  let firstError: TradeErrorCode | null = null;
  const remainingIds: string[] = [];
  batches.forEach((ids, i) => {
    const s = states[i] ?? { status: "pending" };
    if (s.status === "done") {
      done += 1;
      for (const k of Object.keys(totals) as Array<keyof BatchCounts>) totals[k] += s.counts[k];
    } else {
      remainingIds.push(...ids);
      if (s.status === "failed") {
        failed += 1;
        firstError ??= s.code;
      } else pending += 1;
    }
  });
  return { batches: batches.length, done, failed, pending, totals, remainingIds, firstError };
}

const plural = (n: number, one: string, many: string) => `${new Intl.NumberFormat("pt-BR").format(n)} ${n === 1 ? one : many}`;

const ACTION_DONE: Record<TradeAction, [string, string]> = {
  MAKE_AVAILABLE: ["disponibilizado", "disponibilizados"],
  WITHDRAW: ["retirado da troca", "retirados da troca"],
  PROTECT: ["protegido", "protegidos"],
  UNPROTECT: ["sem proteção", "sem proteção"],
};

const ACTION_UNCHANGED: Record<TradeAction, [string, string]> = {
  MAKE_AVAILABLE: ["já estava disponível", "já estavam disponíveis"],
  WITHDRAW: ["não estava disponível", "não estavam disponíveis"],
  PROTECT: ["já estava protegido", "já estavam protegidos"],
  UNPROTECT: ["não estava protegido", "não estavam protegidos"],
};

/** Frase do resultado, só com o que o banco confirmou. Ex.: "398 disponibilizados · 3 já estavam disponíveis · 2 ignorados (1 protegido, 1 em coleção)". */
export function resultSentence(action: TradeAction, t: BatchCounts): string {
  const parts = [plural(t.changed, ...ACTION_DONE[action])];
  if (t.unchanged > 0) parts.push(plural(t.unchanged, ...ACTION_UNCHANGED[action]));
  if (t.ineligible > 0) {
    const why = [
      t.ineligibleProtected > 0 ? plural(t.ineligibleProtected, "protegido", "protegidos") : null,
      t.ineligibleCollection > 0 ? plural(t.ineligibleCollection, "em coleção", "em coleções") : null,
      t.ineligibleBinder > 0 ? plural(t.ineligibleBinder, "em fichário", "em fichários") : null,
    ].filter(Boolean);
    parts.push(`${plural(t.ineligible, "ignorado", "ignorados")} (${why.join(", ")})`);
  }
  return parts.join(" · ");
}

/**
 * Nova tentativa dos lotes pendentes: o resultado mostrado soma o que JÁ estava confirmado com o que a nova
 * tentativa confirmou (os lotes confirmados antes não são reenviados nem esquecidos).
 */
export function mergeRuns(previous: RunSummary, retry: RunSummary): RunSummary {
  const totals = { ...previous.totals };
  for (const k of Object.keys(totals) as Array<keyof BatchCounts>) totals[k] += retry.totals[k];
  return {
    batches: previous.done + retry.batches,
    done: previous.done + retry.done,
    failed: retry.failed,
    pending: retry.pending,
    totals,
    remainingIds: retry.remainingIds,
    firstError: retry.firstError,
  };
}

/**
 * Tira da lista SÓ os exemplares indicados (ex.: o exemplar recém-protegido) — os irmãos do grupo continuam; grupo
 * vazio sai. Devolve também o novo total, para as contagens da tela fecharem.
 */
export function removeCopies(groups: CopyGroup[], ids: Iterable<string>): { groups: CopyGroup[]; total: number } {
  const gone = new Set(ids);
  const next = groups.map((g) => ({ ...g, copies: g.copies.filter((c) => !gone.has(c.id)) })).filter((g) => g.copies.length > 0);
  return { groups: next, total: next.reduce((n, g) => n + g.copies.length, 0) };
}

/** Remove repetições mantendo a primeira ocorrência (defesa: um exemplar nunca aparece duas vezes na prévia). */
export function uniqueById<T extends { id: string }>(items: T[]): T[] {
  const seen = new Set<string>();
  return items.filter((x) => (seen.has(x.id) ? false : (seen.add(x.id), true)));
}

/** Marcados que o filtro atual esconde — continuam marcados e entram no envio; a interface avisa. */
export function hiddenSelected(sel: Selection, all: CopyGroup[], visible: CopyGroup[]): number {
  // Por exemplar: um grupo visível pode ter exemplares escondidos pelo filtro de condição.
  const shown = new Set<string>();
  for (const g of visible) for (const c of g.copies) shown.add(c.id);
  let n = 0;
  for (const g of all) for (const c of g.copies) if (!shown.has(c.id) && sel.included.has(c.id)) n += 1;
  return n;
}

export const REVOCATION_REASON: Record<RevocationRow["reason"], string> = {
  COLLECTION: "Saiu da troca ao entrar em uma coleção",
  BINDER: "Saiu da troca ao ser colocado num fichário",
};

const LANGUAGE_LABEL: Readonly<Record<string, string>> = { "pt-BR": "Português", en: "Inglês", ja: "Japonês" };

export function tradeLanguageLabel(code: string): string {
  return LANGUAGE_LABEL[code] ?? code;
}
