/**
 * Pokédex P8-B — "O que falta, por situação" (interface sobre 5399/5400, contrato aprovado D1–D6).
 *
 * Regras PURAS: parse das leituras, endereço (situação e geração na URL), textos. Nenhuma consulta,
 * nenhum React (testável com `node --test`). Nenhuma regra de classificação aqui: a situação de cada
 * Pokémon vem pronta do banco (precedência da 5204; "pronto" = regra da 5211).
 */

import { generationTitle } from "../colecoes/pokedex.ts";
import { myPokedexProgressHref } from "./progress.ts";

// ---------------------------------------------------------------------------
// Situações e endereço
// ---------------------------------------------------------------------------

export type Situation = "AVAILABLE" | "ELSEWHERE" | "NOT_FOUND";

/** As três situações (D2), na ordem de exibição. Não existe quarta (D5 é aviso, não situação). */
export const SITUATIONS: readonly Situation[] = ["AVAILABLE", "ELSEWHERE", "NOT_FOUND"];

const SLUG: Record<Situation, string> = { AVAILABLE: "pronto", ELSEWHERE: "outra-colecao", NOT_FOUND: "sem-carta" };
const FROM_SLUG: Record<string, Situation> = { pronto: "AVAILABLE", "outra-colecao": "ELSEWHERE", "sem-carta": "NOT_FOUND" };

export const SITUATION_PARAM = "situacao";
export const MISSING_GENERATION_PARAM = "geracao";
/** Posições por leitura da 5400 (interface). O banco aceita 1..500. */
export const MISSING_PAGE_SIZE = 60;

export const SITUATION_LABEL: Record<Situation, string> = {
  AVAILABLE: "Pronto no acervo",
  ELSEWHERE: "Em outra coleção",
  NOT_FOUND: "Sem carta reconhecida no acervo",
};

/** Rótulo curto (faixa e abas no celular). */
export const SITUATION_SHORT: Record<Situation, string> = {
  AVAILABLE: "Prontos",
  ELSEWHERE: "Em outra coleção",
  NOT_FOUND: "Sem carta",
};

export const SITUATION_HINT: Record<Situation, string> = {
  AVAILABLE: "Pokémon que faltam e têm carta livre da mesma espécie no seu acervo.",
  ELSEWHERE: "Pokémon que faltam e cujas cartas estão em outras coleções suas.",
  NOT_FOUND: "Pokémon que faltam e para os quais seu acervo não tem nenhuma carta reconhecida.",
};

type Params = Record<string, string | string[] | undefined>;

function first(params: Params, key: string): string | undefined {
  const raw = params[key];
  return Array.isArray(raw) ? raw[0] : raw;
}

/** Situação da URL; ausente ou inválida → a primeira (pronto). */
export function parseSituation(params: Params): Situation {
  const raw = first(params, SITUATION_PARAM);
  return (raw && FROM_SLUG[raw]) || "AVAILABLE";
}

/** Geração da URL (mesmo formato dos códigos da 5201); a página confere se está no escopo. */
export function parseMissingGeneration(params: Params): string | null {
  const raw = first(params, MISSING_GENERATION_PARAM);
  return typeof raw === "string" && /^[A-Z0-9_]{1,40}$/.test(raw) ? raw : null;
}

export function missingHref(collectionId: string, situation: Situation, generation: string | null = null): string {
  const params = new URLSearchParams();
  params.set(SITUATION_PARAM, SLUG[situation]);
  if (generation) params.set(MISSING_GENERATION_PARAM, generation);
  return `${myPokedexProgressHref(collectionId)}/faltam?${params.toString()}`;
}

export function isSituation(value: unknown): value is Situation {
  return value === "AVAILABLE" || value === "ELSEWHERE" || value === "NOT_FOUND";
}

// ---------------------------------------------------------------------------
// 5399 — resumo
// ---------------------------------------------------------------------------

export type MissingCounts = {
  scopeTotal: number;
  owned: number;
  missing: number;
  available: number;
  elsewhere: number;
  notFound: number;
  /** D5: faltantes com carta da espécie nesta coleção sem vínculo (fora da soma). */
  heldUnlinked: number;
};

export type MissingGenerationRow = MissingCounts & { code: string; ordinal: number; title: string };

export type MissingSummary = {
  scope: MissingCounts;
  generations: MissingGenerationRow[];
  /** D4: globais ao acervo (só da linha SCOPE; nunca somadas). */
  unidentifiedCopies: number;
  unidentifiedCards: number;
};

function int(value: unknown): number | null {
  const n = typeof value === "number" ? value : typeof value === "string" ? Number(value) : Number.NaN;
  return Number.isFinite(n) ? Math.trunc(n) : null;
}

function counts(row: Record<string, unknown>): MissingCounts | null {
  const values = [row.scope_total, row.owned_count, row.missing_count, row.available_count, row.elsewhere_count, row.not_found_count, row.held_unlinked_count].map(int);
  if (values.some((v) => v === null || (v as number) < 0)) return null;
  const [scopeTotal, owned, missing, available, elsewhere, notFound, heldUnlinked] = values as number[];
  return { scopeTotal, owned, missing, available, elsewhere, notFound, heldUnlinked } as MissingCounts;
}

/** A partição do contrato vale? Soma das três situações = faltantes e conquistados + faltantes = escopo. */
export function countsConsistent(c: MissingCounts): boolean {
  return c.available + c.elsewhere + c.notFound === c.missing && c.owned + c.missing === c.scopeTotal;
}

/**
 * Linhas da 5399 → resumo. Zero linhas (coleção arquivada, alheia ou não Pokédex) → `null`
 * ("indisponível"); qualquer incoerência (sem linha SCOPE, soma que não fecha, SCOPE ≠ soma das
 * gerações, D4 em linha de geração) → `"invalid"`: a tela trata como falha, nunca como zero.
 */
export function parseMissingSummary(rows: unknown): MissingSummary | null | "invalid" {
  if (!Array.isArray(rows)) return "invalid";
  if (rows.length === 0) return null;
  let scope: MissingCounts | null = null;
  let unidentifiedCopies = 0;
  let unidentifiedCards = 0;
  const generations: MissingGenerationRow[] = [];
  for (const raw of rows) {
    if (!raw || typeof raw !== "object") return "invalid";
    const row = raw as Record<string, unknown>;
    const c = counts(row);
    if (!c || !countsConsistent(c)) return "invalid";
    if (row.row_kind === "SCOPE") {
      if (scope) return "invalid";
      const copies = int(row.unidentified_copies);
      const cards = int(row.unidentified_cards);
      if (copies === null || cards === null || copies < 0 || cards < 0 || cards > copies) return "invalid";
      scope = c;
      unidentifiedCopies = copies;
      unidentifiedCards = cards;
    } else if (row.row_kind === "GENERATION") {
      if (typeof row.generation_code !== "string" || row.generation_code === "") return "invalid";
      if (row.unidentified_copies != null || row.unidentified_cards != null) return "invalid";
      generations.push({ ...c, code: row.generation_code, ordinal: int(row.generation_ordinal) ?? 0, title: generationTitle(row.generation_code) });
    } else {
      return "invalid";
    }
  }
  if (!scope) return "invalid";
  const keys: (keyof MissingCounts)[] = ["scopeTotal", "owned", "missing", "available", "elsewhere", "notFound", "heldUnlinked"];
  for (const key of keys) {
    if (generations.reduce((sum, g) => sum + g[key], 0) !== scope[key]) return "invalid";
  }
  generations.sort((a, b) => a.ordinal - b.ordinal || a.code.localeCompare(b.code));
  return { scope, generations, unidentifiedCopies, unidentifiedCards };
}

export function situationCount(c: MissingCounts, situation: Situation): number {
  return situation === "AVAILABLE" ? c.available : situation === "ELSEWHERE" ? c.elsewhere : c.notFound;
}

/** Contagens do filtro atual: a geração escolhida (se estiver no escopo) ou o escopo inteiro. */
export function countsFor(summary: MissingSummary, generation: string | null): MissingCounts {
  return (generation ? summary.generations.find((g) => g.code === generation) : undefined) ?? summary.scope;
}

// ---------------------------------------------------------------------------
// 5400 — lista
// ---------------------------------------------------------------------------

export type OtherCollection = { name: string; archived: boolean };

export type MissingPosition = {
  positionId: string;
  number: number;
  speciesId: string;
  speciesName: string;
  generationCode: string;
  artworkPath: string | null;
  situation: Situation;
  copiesAvailable: number;
  copiesElsewhere: number;
  heldUnlinked: boolean;
  /** D3/D6: até 3, na ordem do banco (ativas primeiro), nome e indicador alinhados. */
  others: OtherCollection[];
  othersCount: number;
  othersArchivedCount: number;
};

export type MissingPage = { items: MissingPosition[]; total: number };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/**
 * Linhas da 5400 → página. Incoerências tornam a página inválida (`null`), nunca uma lista
 * silenciosamente menor: vetores D6 desalinhados, mais de 3 nomes, situação diferente da pedida.
 */
export function parseMissingPage(rows: unknown, expected: Situation): MissingPage | null {
  if (!Array.isArray(rows)) return null;
  const items: MissingPosition[] = [];
  let total = 0;
  for (const raw of rows) {
    if (!raw || typeof raw !== "object") return null;
    const row = raw as Record<string, unknown>;
    const number = int(row.position_number);
    const names = Array.isArray(row.elsewhere_collection_names) ? row.elsewhere_collection_names : null;
    const archived = Array.isArray(row.elsewhere_collection_archived) ? row.elsewhere_collection_archived : null;
    const othersCount = int(row.elsewhere_collection_count);
    const othersArchivedCount = int(row.elsewhere_archived_count);
    if (
      typeof row.pokedex_position_id !== "string" || !UUID.test(row.pokedex_position_id) ||
      typeof row.species_id !== "string" || number === null || typeof row.species_name !== "string" ||
      row.situation !== expected || !names || !archived || names.length !== archived.length || names.length > 3 ||
      othersCount === null || othersArchivedCount === null || names.length !== Math.min(othersCount, 3) ||
      othersArchivedCount > othersCount ||
      !names.every((n) => typeof n === "string") || !archived.every((a) => typeof a === "boolean")
    ) {
      return null;
    }
    total = Math.max(total, int(row.total_count) ?? 0);
    items.push({
      positionId: row.pokedex_position_id,
      number,
      speciesId: row.species_id,
      speciesName: row.species_name,
      generationCode: typeof row.generation_code === "string" ? row.generation_code : "",
      artworkPath: typeof row.species_artwork_path === "string" && row.species_artwork_path ? row.species_artwork_path : null,
      situation: expected,
      copiesAvailable: Math.max(0, int(row.copies_available) ?? 0),
      copiesElsewhere: Math.max(0, int(row.copies_elsewhere) ?? 0),
      heldUnlinked: row.held_unlinked === true,
      others: (names as string[]).map((name, index) => ({ name, archived: (archived as boolean[])[index] as boolean })),
      othersCount,
      othersArchivedCount,
    });
  }
  return { items, total: Math.max(total, items.length) };
}

/** Próximo deslocamento do "Mostrar mais"; `null` quando acabou. */
export function nextMissingOffset(loaded: number, total: number): number | null {
  return loaded < total ? loaded : null;
}

/** Junta páginas sem repetir posição (defesa: o banco já garante ordem determinística). */
export function appendPage(current: readonly MissingPosition[], next: readonly MissingPosition[]): MissingPosition[] {
  const seen = new Set(current.map((item) => item.positionId));
  return [...current, ...next.filter((item) => !seen.has(item.positionId))];
}

// ---------------------------------------------------------------------------
// Textos
// ---------------------------------------------------------------------------

const N = new Intl.NumberFormat("pt-BR");

/** D3/D6: "+N outras" quando há mais coleções do que as exibidas. */
export function othersOverflow(item: Pick<MissingPosition, "others" | "othersCount">): number {
  return Math.max(0, item.othersCount - item.others.length);
}

/** Arquivadas entre as NÃO exibidas (a ordem do banco põe as ativas primeiro). */
export function hiddenArchived(item: Pick<MissingPosition, "others" | "othersArchivedCount">): number {
  return Math.max(0, item.othersArchivedCount - item.others.filter((o) => o.archived).length);
}

export function othersAccessibleLabel(item: Pick<MissingPosition, "others" | "othersCount" | "othersArchivedCount">): string {
  const shown = item.others.map((o) => (o.archived ? `${o.name} (arquivada)` : o.name)).join(", ");
  const extra = othersOverflow(item);
  const hidden = hiddenArchived(item);
  const tail = extra > 0 ? ` e mais ${N.format(extra)}${hidden > 0 ? ` (${N.format(hidden)} arquivada${hidden === 1 ? "" : "s"})` : ""}` : "";
  return `Cartas em: ${shown}${tail}`;
}

export function copiesLine(item: Pick<MissingPosition, "situation" | "copiesAvailable" | "copiesElsewhere">): string | null {
  if (item.situation === "AVAILABLE") return `${N.format(item.copiesAvailable)} ${item.copiesAvailable === 1 ? "carta livre" : "cartas livres"}`;
  if (item.situation === "ELSEWHERE") return `${N.format(item.copiesElsewhere)} ${item.copiesElsewhere === 1 ? "carta" : "cartas"} em outras coleções`;
  return null;
}

/** D4 — uma vez, no contexto de "Sem carta reconhecida no acervo". `null` quando não há. */
export function unidentifiedNotice(summary: Pick<MissingSummary, "unidentifiedCopies" | "unidentifiedCards">): string | null {
  if (summary.unidentifiedCopies <= 0) return null;
  const copies = `${N.format(summary.unidentifiedCopies)} ${summary.unidentifiedCopies === 1 ? "exemplar" : "exemplares"}`;
  const cards = `${N.format(summary.unidentifiedCards)} ${summary.unidentifiedCards === 1 ? "carta Pokémon" : "cartas Pokémon"}`;
  return `${copies} de ${cards} do seu acervo ainda não têm espécie identificada no catálogo e não entram nesta classificação.`;
}

/** D5 — aviso contextual na linha (não é situação). */
export const HELD_UNLINKED_NOTICE = "Você tem uma carta deste Pokémon nesta coleção, sem vínculo — vincule pelo painel da coleção.";

export function heldUnlinkedSummary(count: number): string | null {
  if (count <= 0) return null;
  return count === 1
    ? "1 Pokémon tem carta nesta coleção sem vínculo."
    : `${N.format(count)} Pokémon têm carta nesta coleção sem vínculo.`;
}

export function emptyListText(situation: Situation, generationTitleText: string | null): string {
  const where = generationTitleText ? ` na ${generationTitleText}` : "";
  if (situation === "AVAILABLE") return `Nenhum Pokémon pronto para conquistar${where}.`;
  if (situation === "ELSEWHERE") return `Nenhum Pokémon que falta tem carta em outra coleção${where}.`;
  return `Todo Pokémon que falta${where} tem alguma carta reconhecida no seu acervo.`;
}

// ---------------------------------------------------------------------------
// Card no padrão da Pokédex Nacional (harmonização visual do módulo)
// ---------------------------------------------------------------------------

/** Tipos da espécie (índice 6135, o mesmo da Pokédex Nacional). Opcional: sem ele, o card fica no tom neutro. */
export type MissingTypes = { primaryCode: string; primaryLabel: string; secondaryCode: string | null; secondaryLabel: string | null };

/** Só os tipos das posições da página (o índice inteiro nunca vai para o cliente). */
export function pickTypes(
  index: ReadonlyMap<number, MissingTypes> | null,
  items: readonly Pick<MissingPosition, "number">[],
): Record<number, MissingTypes> {
  const out: Record<number, MissingTypes> = {};
  if (!index) return out;
  for (const item of items) {
    const t = index.get(item.number);
    if (t) out[item.number] = t;
  }
  return out;
}

/** Rótulo acessível do card inteiro (o card é um link para a posição na coleção). */
export function missingCardLabel(item: MissingPosition, types: MissingTypes | undefined): string {
  const parts = [`Nº ${String(item.number).padStart(4, "0")}, ${item.speciesName}`];
  if (types) parts.push(types.secondaryLabel ? `${types.primaryLabel} e ${types.secondaryLabel}` : types.primaryLabel);
  const copies = copiesLine(item);
  if (copies) parts.push(copies);
  if (item.situation === "ELSEWHERE" && item.others.length > 0) parts.push(othersAccessibleLabel(item));
  if (item.heldUnlinked) parts.push("tem carta nesta coleção sem vínculo");
  parts.push("ver na coleção");
  return parts.join(". ");
}
