/**
 * Dashboard do Colecionador — DASH-V1-04: painel Coleções. Regras puras (sem banco, sem rede):
 * `node --experimental-strip-types --test lib/dashboard/collections-panel.test.ts`.
 *
 * Nenhuma regra de completude é redefinida aqui. Tudo parte de leituras homologadas:
 *  - `get_my_collections` (5182/R1): coleções próprias ativas, modalidade, posições satisfeitas e
 *    total (a completude canônica — a mesma da Biblioteca e da página da coleção);
 *  - `get_my_collection_completion_history` (5358/R2-F): fechamentos diários gravados desde
 *    2026-11-08, interpretados por `buildCompletionReport` (o mesmo núcleo do relatório
 *    "Evolução da completude": trechos por cobertura, nada antes do primeiro fechamento, lacuna
 *    nunca ligada).
 * Este módulo só agrega, ordena e prepara o que o painel desenha.
 *
 * Semântica:
 *  - "Objetivos" = coleções ativas de Set padrão ou Master Set (as que têm completude). Pokédex
 *    (espécies) e coleção livre (sem objetivo) NÃO entram nas somas de posições.
 *  - Somas de posições: Σ satisfeitas ÷ Σ total dos objetivos — é posição do objetivo, não
 *    exemplar físico nem carta única entre coleções (a mesma carta pode valer em duas coleções).
 */
import {
  type CompletionHistory,
  type CompletionNow,
  type CompletionReport,
  buildCompletionReport,
  exactPercent,
} from "../reports/completion-history.ts";
import type { CollectionInput, CompletionBar } from "./overview.ts";

// ---------------------------------------------------------------------------
// Modalidades
// ---------------------------------------------------------------------------

export type ModalityId = "STANDARD_SET" | "MASTER_SET" | "REFERENCE_POSITION" | "NONE" | "OTHER";

export const MODALITY_LABEL: Record<ModalityId, string> = {
  STANDARD_SET: "Set",
  MASTER_SET: "Master Set",
  REFERENCE_POSITION: "Pokédex",
  NONE: "Livre",
  OTHER: "Outra",
};

export type ModalitySlice = { id: ModalityId; label: string; count: number; share: number };

/** Coleções ATIVAS por modalidade (ordem fixa; modalidade vazia some). */
export function modalityBreakdown(items: readonly Pick<CollectionInput, "completionPolicy" | "lifecycleStatus">[]): ModalitySlice[] {
  const active = items.filter((c) => c.lifecycleStatus === "ACTIVE");
  const counts = new Map<ModalityId, number>();
  for (const c of active) {
    const id: ModalityId = (["STANDARD_SET", "MASTER_SET", "REFERENCE_POSITION", "NONE"] as const).includes(c.completionPolicy as never)
      ? (c.completionPolicy as ModalityId)
      : "OTHER";
    counts.set(id, (counts.get(id) ?? 0) + 1);
  }
  const order: ModalityId[] = ["STANDARD_SET", "MASTER_SET", "REFERENCE_POSITION", "NONE", "OTHER"];
  return order
    .filter((id) => (counts.get(id) ?? 0) > 0)
    .map((id) => ({ id, label: MODALITY_LABEL[id], count: counts.get(id)!, share: counts.get(id)! / active.length }));
}

// ---------------------------------------------------------------------------
// Objetivos (Set / Master Set)
// ---------------------------------------------------------------------------

export type ObjectiveSummary = {
  objectives: number;
  complete: number;
  satisfied: number;
  total: number;
  missing: number;
  /** Σ satisfeitas ÷ Σ total (0–1); `null` sem objetivos. */
  ratio: number | null;
};

export function objectiveSummary(bars: readonly CompletionBar[]): ObjectiveSummary {
  let satisfied = 0;
  let total = 0;
  let missing = 0;
  let complete = 0;
  for (const b of bars) {
    satisfied += b.satisfied;
    total += b.total;
    missing += b.missing;
    if (b.missing === 0) complete += 1;
  }
  return { objectives: bars.length, complete, satisfied, total, missing, ratio: total > 0 ? satisfied / total : null };
}

// ---------------------------------------------------------------------------
// Completude comparada — ordenação explícita (uma dimensão por vez, sempre dita)
// ---------------------------------------------------------------------------

export type CompareOrder = "recentes" | "percentual" | "faltantes";

export const COMPARE_ORDERS: readonly { id: CompareOrder; label: string; criterion: string }[] = [
  // Sem nota de critério: a ordem pelo código do Set é evidente no próprio eixo (pedido do proprietário).
  { id: "recentes", label: "Lançamento", criterion: "" },
  { id: "percentual", label: "Avanço", criterion: "Maior percentual concluído primeiro. Percentual alto não significa menor custo." },
  { id: "faltantes", label: "Faltantes", criterion: "Menos cartas faltando primeiro. Menos cartas não significa menor custo." },
];

export function parseCompareOrder(raw: string | string[] | undefined): CompareOrder {
  const value = Array.isArray(raw) ? raw[0] : raw;
  return COMPARE_ORDERS.some((o) => o.id === value) ? (value as CompareOrder) : "recentes";
}

const collator = new Intl.Collator("pt-BR", { sensitivity: "base", numeric: true });

/**
 * `bars` chega na ordem "recentes" (`collectionsOverview`). As outras ordens desempatam pela
 * posição original (estável) — nunca por um critério escondido.
 */
export function sortBars(bars: readonly CompletionBar[], order: CompareOrder): CompletionBar[] {
  const indexed = bars.map((bar, index) => ({ bar, index }));
  if (order === "percentual") indexed.sort((a, b) => b.bar.ratio - a.bar.ratio || a.bar.missing - b.bar.missing || a.index - b.index);
  if (order === "faltantes") {
    // Completas (0 faltantes) vão para o fim: não há o que completar nelas.
    const key = (b: CompletionBar) => (b.missing === 0 ? Number.POSITIVE_INFINITY : b.missing);
    indexed.sort((a, b) => key(a.bar) - key(b.bar) || b.bar.ratio - a.bar.ratio || a.index - b.index);
  }
  return indexed.map((x) => x.bar);
}

// ---------------------------------------------------------------------------
// Onde estão as faltantes — composição das posições faltantes por coleção
// ---------------------------------------------------------------------------

export type MissingShare = Pick<CompletionBar, "id" | "label" | "name" | "missing" | "total"> & { share: number };

export type MissingComposition = { top: MissingShare[]; others: { count: number; missing: number; share: number } | null; totalMissing: number };

export const MISSING_COMPOSITION_LIMIT = 4;

export function missingComposition(bars: readonly CompletionBar[], limit = MISSING_COMPOSITION_LIMIT): MissingComposition {
  const incomplete = bars.filter((b) => b.missing > 0).sort((a, b) => b.missing - a.missing || collator.compare(a.label, b.label));
  const totalMissing = incomplete.reduce((s, b) => s + b.missing, 0);
  if (totalMissing === 0) return { top: [], others: null, totalMissing: 0 };
  const top = incomplete.slice(0, limit).map((b) => ({ id: b.id, label: b.label, name: b.name, missing: b.missing, total: b.total, share: b.missing / totalMissing }));
  const rest = incomplete.slice(limit);
  const restMissing = rest.reduce((s, b) => s + b.missing, 0);
  return { top, others: rest.length > 0 ? { count: rest.length, missing: restMissing, share: restMissing / totalMissing } : null, totalMissing };
}

// ---------------------------------------------------------------------------
// Evolução da completude (R2-F) — séries para o gráfico e mudanças registradas
// ---------------------------------------------------------------------------

export type HistoryInput = { bar: CompletionBar; history: CompletionHistory | null; cardSetId: string | null; lifecycle: string };

export type EvolutionPoint = { day: string; percent: number; satisfied: number; total: number };

export type EvolutionSeries = {
  id: string;
  label: string;
  name: string;
  /** Trechos contínuos de cobertura (nunca ligados entre si). */
  segments: EvolutionPoint[][];
  /** Completude canônica agora (ponto "agora", fora dos fechamentos). */
  now: EvolutionPoint;
  /** Variação agora × primeiro fechamento (posições), `null` sem acompanhamento. */
  delta: number | null;
  trackingSince: string | null;
};

export type RecentChange = { id: string; label: string; name: string; day: string; diff: number; satisfied: number; total: number; prevTotal: number; kind: "change" | "resume"; since: string | null };

/** Avanço acumulado num dia: Σ (satisfeitas no dia − satisfeitas no 1º fechamento) das coleções já acompanhadas. */
export type GainPoint = { day: string; gained: number };

export type EvolutionModel = {
  series: EvolutionSeries[];
  changes: RecentChange[];
  /** Primeiro dia com fechamento entre todas as coleções. */
  trackingSince: string | null;
  /** Coleções cuja leitura do histórico falhou (o resto segue). */
  failed: number;
  /** Maior avanço de posições desde o início do acompanhamento (destaque no gráfico). */
  leaderId: string | null;
  /**
   * Avanço acumulado por dia (trechos contínuos): cada coleção contribui com a própria diferença
   * desde o SEU primeiro fechamento — coleção nova entra com zero (nunca como salto); mudança de
   * objetivo não conta como avanço (só posições satisfeitas). Dia em que alguma coleção já
   * acompanhada está em lacuna interrompe a série (nunca se liga através de lacuna).
   */
  gains: GainPoint[][];
  /** Avanço acumulado agora (completude canônica lida agora). */
  gainedNow: number | null;
  /** Dia de hoje (Brasília) — posição do ponto "agora". */
  nowDay: string;
  /** Todos os acontecimentos registrados, por dia, em ordem crescente (anotações do gráfico). */
  events: DayEvent[];
};

export const RECENT_CHANGES_LIMIT = 6;

/**
 * Acontecimentos de um fechamento (DASH-V1-04A, anotações do gráfico): todas as mudanças
 * registradas naquele dia, somadas. `gained` = Σ posições (avanço); `objectiveOnly` = o dia só
 * teve mudança de total de posições (objetivo), sem avanço.
 */
export type DayEvent = {
  day: string;
  gained: number;
  objectiveChanges: number;
  objectiveOnly: boolean;
  /** Trecho retomado depois de lacuna (diferença vale para o período, não para o dia). */
  afterGap: boolean;
  items: { id: string; label: string; name: string; diff: number; prevTotal: number; total: number }[];
};

export function dayEvents(changes: readonly RecentChange[]): DayEvent[] {
  const byDay = new Map<string, DayEvent>();
  for (const c of changes) {
    const e = byDay.get(c.day) ?? { day: c.day, gained: 0, objectiveChanges: 0, objectiveOnly: false, afterGap: false, items: [] };
    e.gained += c.diff;
    if (c.total !== c.prevTotal) e.objectiveChanges += 1;
    if (c.kind === "resume") e.afterGap = true;
    e.items.push({ id: c.id, label: c.label, name: c.name, diff: c.diff, prevTotal: c.prevTotal, total: c.total });
    byDay.set(c.day, e);
  }
  return [...byDay.values()]
    .map((e) => ({ ...e, objectiveOnly: e.gained === 0 && e.objectiveChanges > 0 }))
    .sort((a, b) => (a.day < b.day ? -1 : a.day > b.day ? 1 : 0));
}

const toPoint = (p: { day: string; satisfied: number; total: number }): EvolutionPoint => ({
  day: p.day,
  satisfied: p.satisfied,
  total: p.total,
  percent: Math.round(exactPercent(p.satisfied, p.total) * 10) / 10,
});

/** Série já pronta de outra família de coleções (Pokédex), somada ao avanço geral. */
export type ExtraEvolution = { series: EvolutionSeries; changes: RecentChange[] };

/** Fatia mínima do histórico da Pokédex (5401, já validado por `parseEvolutionHistory` da P8-H). */
export type PokedexHistoryInput = {
  coverage: readonly { from: string; to: string }[];
  snapshots: readonly { day: string; total: number; rule: string; generations: readonly { code: string; conquered: number; selected: boolean }[] }[];
};

/**
 * DASH-V1-04D — Pokédex na "Evolução da completude" (pedido do proprietário: todas as coleções).
 * O avanço só soma a variação das espécies nas gerações mantidas no objetivo entre dois fechamentos
 * (a mesma regra da P8-H): geração incluída/removida é mudança de objetivo (diff 0, total muda) e
 * mudança da regra de cálculo não compara. Por isso `satisfied` da série é um contador de avanço
 * acumulado (parte do valor real do 1º fechamento) e `percent` é o percentual real gravado — o
 * gráfico geral usa o primeiro, os pequenos múltiplos o segundo. "Agora" = último fechamento mais a
 * diferença lida agora (5182) quando o objetivo não mudou desde ele; senão, o último fechamento.
 */
export function pokedexEvolution(
  item: { id: string; name: string; satisfiedPositions: number; totalPositions: number },
  history: PokedexHistoryInput,
  todayDay: string,
): ExtraEvolution | null {
  const snaps = history.snapshots;
  if (snaps.length === 0) return null;
  const label = "Pokédex";
  const realConquered = (sn: PokedexHistoryInput["snapshots"][number]) => sn.generations.filter((g) => g.selected).reduce((a, g) => a + g.conquered, 0);
  const pct = (sat: number, tot: number) => Math.round(exactPercent(sat, tot) * 10) / 10;
  const counter: number[] = [realConquered(snaps[0]!)];
  const changes: RecentChange[] = [];
  for (let i = 1; i < snaps.length; i += 1) {
    const prev = snaps[i - 1]!;
    const cur = snaps[i]!;
    let diff = 0;
    if (cur.rule === prev.rule) {
      const before = new Map(prev.generations.filter((g) => g.selected).map((g) => [g.code, g.conquered]));
      for (const g of cur.generations) if (g.selected && before.has(g.code)) diff += g.conquered - before.get(g.code)!;
    }
    counter.push(counter[i - 1]! + diff);
    const resumed = history.coverage.some((k) => k.from === cur.day) && i > 0;
    if (diff !== 0 || cur.total !== prev.total) {
      changes.push({ id: item.id, label, name: item.name, day: cur.day, diff, satisfied: counter[i]!, total: cur.total, prevTotal: prev.total, kind: resumed ? "resume" : "change", since: resumed ? prev.day : null });
    }
  }
  // Trechos por cobertura: cada fechamento no seu intervalo; o último valor vale até o fim do trecho.
  const segments: EvolutionPoint[][] = [];
  for (const k of history.coverage) {
    const seg: EvolutionPoint[] = [];
    snaps.forEach((sn, i) => {
      if (sn.day >= k.from && sn.day <= k.to) seg.push({ day: sn.day, satisfied: counter[i]!, total: sn.total, percent: pct(realConquered(sn), sn.total) });
    });
    const last = seg[seg.length - 1];
    if (last && last.day < k.to) seg.push({ ...last, day: k.to });
    if (seg.length > 0) segments.push(seg);
  }
  const lastSnap = snaps[snaps.length - 1]!;
  const lastCounter = counter[counter.length - 1]!;
  const sameObjective = item.totalPositions === lastSnap.total;
  const nowCounter = lastCounter + (sameObjective ? item.satisfiedPositions - realConquered(lastSnap) : 0);
  const series: EvolutionSeries = {
    id: item.id,
    label,
    name: item.name,
    segments,
    now: { day: todayDay, satisfied: nowCounter, total: item.totalPositions, percent: pct(item.satisfiedPositions, item.totalPositions) },
    delta: nowCounter - counter[0]!,
    trackingSince: history.coverage[0]?.from ?? null,
  };
  return { series, changes };
}

export function evolutionModel(inputs: readonly HistoryInput[], at: Date, todayDay: string, extra: readonly ExtraEvolution[] = []): EvolutionModel {
  const series: EvolutionSeries[] = [];
  const changes: RecentChange[] = [];
  let failed = 0;
  for (const { bar, history, cardSetId, lifecycle } of inputs) {
    if (!history) {
      failed += 1;
      continue;
    }
    const now: CompletionNow = { satisfied: bar.satisfied, total: bar.total, policy: bar.policy, lifecycle, cardSetId };
    const report: CompletionReport = buildCompletionReport({ history, now, at });
    series.push({
      id: bar.id,
      label: bar.label,
      name: bar.name,
      segments: report.segments.map((s) => s.points.map(toPoint)),
      now: toPoint({ day: todayDay, satisfied: bar.satisfied, total: bar.total }),
      delta: report.delta ? report.delta.satisfied : null,
      trackingSince: report.trackingSince,
    });
    for (const c of report.changes) {
      if (c.kind === "start") continue;
      const diff = c.satisfied - c.prevSatisfied;
      if (diff === 0 && c.total === c.prevTotal) continue;
      changes.push({
        id: bar.id,
        label: bar.label,
        name: bar.name,
        day: c.day,
        diff,
        satisfied: c.satisfied,
        total: c.total,
        prevTotal: c.prevTotal,
        kind: c.kind,
        since: c.kind === "resume" ? c.since : null,
      });
    }
  }
  for (const e of extra) {
    series.push(e.series);
    changes.push(...e.changes);
  }
  changes.sort((a, b) => (a.day < b.day ? 1 : a.day > b.day ? -1 : collator.compare(a.label, b.label)));
  const tracked = series.map((s) => s.trackingSince).filter((d): d is string => d !== null).sort();
  const leader = series.filter((s) => (s.delta ?? 0) > 0).sort((a, b) => (b.delta ?? 0) - (a.delta ?? 0) || collator.compare(a.label, b.label))[0];
  const { gains, gainedNow } = cumulativeGains(series);
  return {
    series,
    changes: changes.slice(0, RECENT_CHANGES_LIMIT),
    trackingSince: tracked[0] ?? null,
    failed,
    leaderId: leader?.id ?? null,
    gains,
    gainedNow,
    nowDay: todayDay,
    events: dayEvents(changes),
  };
}

const DAY = 86_400_000;
const dayMs = (day: string) => Date.parse(`${day}T00:00:00Z`);
const msDay = (ms: number) => new Date(ms).toISOString().slice(0, 10);

/** Valor (satisfeitas) de uma série num dia: o último fechamento do trecho que cobre o dia; `undefined` = lacuna. */
function satisfiedAt(series: EvolutionSeries, day: string): number | undefined {
  for (const segment of series.segments) {
    const first = segment[0];
    const last = segment[segment.length - 1];
    if (!first || !last || day < first.day || day > last.day) continue;
    let value = first.satisfied;
    for (const p of segment) if (p.day <= day) value = p.satisfied;
    return value;
  }
  return undefined;
}

export function cumulativeGains(series: readonly EvolutionSeries[]): { gains: GainPoint[][]; gainedNow: number | null } {
  const tracked = series.filter((s) => s.segments.length > 0 && s.segments[0]!.length > 0);
  if (tracked.length === 0) return { gains: [], gainedNow: null };
  const base = new Map(tracked.map((s) => [s.id, s.segments[0]![0]!.satisfied]));
  const start = tracked.map((s) => s.segments[0]![0]!.day).sort()[0]!;
  const end = tracked
    .map((s) => s.segments[s.segments.length - 1]!)
    .map((seg) => seg[seg.length - 1]!.day)
    .sort()
    .at(-1)!;
  const gains: GainPoint[][] = [];
  let current: GainPoint[] = [];
  for (let t = dayMs(start); t <= dayMs(end); t += DAY) {
    const day = msDay(t);
    let sum = 0;
    let gap = false;
    for (const s of tracked) {
      const since = s.segments[0]![0]!.day;
      if (day < since) continue; // ainda não acompanhada: não contribui
      const value = satisfiedAt(s, day);
      if (value === undefined) {
        gap = true;
        break;
      }
      sum += value - base.get(s.id)!;
    }
    if (gap) {
      if (current.length > 0) gains.push(current);
      current = [];
      continue;
    }
    current.push({ day, gained: sum });
  }
  if (current.length > 0) gains.push(current);
  const gainedNow = tracked.reduce((sum, s) => sum + (s.now.satisfied - base.get(s.id)!), 0);
  return { gains, gainedNow };
}
