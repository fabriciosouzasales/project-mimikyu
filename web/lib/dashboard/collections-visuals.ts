/**
 * Dashboard do Colecionador — DASH-V1-04C: dados das visualizações novas do painel Coleções
 * (calendário de conquistas e pequenos múltiplos). Regras puras, sem banco e sem rede:
 * `node --experimental-strip-types --test lib/dashboard/collections-visuals.test.ts`.
 *
 * Tudo deriva do `EvolutionModel` já lido (Set/Master Set 5358 + Pokédex 5401 + 5182) — nenhuma
 * leitura nova. Integridade:
 *  - dia "com avanço" = fechamento registrado com posições conquistadas (soma das coleções);
 *  - dia "sem avanço" = dia coberto por fechamento, sem conquista (evidência de nada novo);
 *  - dia "sem registro" = fora da cobertura (lacuna ou ainda sem fechamento) — NUNCA tratado como
 *    inatividade;
 *  - nada antes do primeiro fechamento.
 */
import type { EvolutionModel, EvolutionSeries } from "./collections-panel.ts";

const DAY = 86_400_000;
const toMs = (day: string) => Date.parse(`${day}T00:00:00Z`);
const toDay = (ms: number) => new Date(ms).toISOString().slice(0, 10);

// ---------------------------------------------------------------------------
// Calendário de conquistas (heatmap)
// ---------------------------------------------------------------------------

export type CalendarState = "advance" | "objective" | "quiet" | "unrecorded" | "outside";

export type CalendarCell = {
  day: string;
  state: CalendarState;
  /** Posições conquistadas no dia (soma); 0 fora de "advance". */
  gained: number;
  /** 1–4: intensidade relativa ao maior avanço do período (só "advance"). */
  level: 0 | 1 | 2 | 3 | 4;
};

export type CalendarModel = {
  /** Semanas (colunas) de segunda a domingo; células "outside" completam a primeira e a última. */
  weeks: CalendarCell[][];
  advanceDays: number;
  /** Posições conquistadas no período (soma dos dias com conquista, todas as fontes). */
  gainedTotal: number;
  quietDays: number;
  unrecordedDays: number;
  from: string | null;
  to: string | null;
};

/** Segunda-feira = 0 … domingo = 6 (dia civil, sem fuso). */
function weekday(day: string): number {
  return (new Date(toMs(day)).getUTCDay() + 6) % 7;
}

/**
 * DASH-V1-04D — fonte do calendário: dias COBERTOS por fechamento e dias com acontecimento. Vem do
 * mesmo modelo da "Evolução da completude", que reúne Set/Master Set (5358) e Pokédex (5401, regra
 * das gerações mantidas da P8-H) — pedido do proprietário: conquistas de todas as coleções. Coleções
 * Livres não têm histórico gravado e por isso não entram — nada é estimado.
 */
export type CaptureSource = {
  covered: readonly string[];
  days: readonly { day: string; gained: number; objectiveOnly: boolean }[];
};

/** A cobertura e os acontecimentos que o gráfico de evolução já usa (Set/Master Set + Pokédex). */
export function evolutionCaptureSource(model: Pick<EvolutionModel, "gains" | "events">): CaptureSource {
  return {
    covered: model.gains.flat().map((p) => p.day),
    days: model.events.map((e) => ({ day: e.day, gained: e.gained, objectiveOnly: e.objectiveOnly })),
  };
}

/**
 * Une as fontes: dia coberto por QUALQUER fonte conta como registrado; conquista do dia = soma das
 * variações positivas de cada fonte (perda numa coleção não apaga conquista noutra).
 */
export function calendarModel(sources: readonly CaptureSource[], nowDay: string): CalendarModel {
  const empty: CalendarModel = { weeks: [], advanceDays: 0, gainedTotal: 0, quietDays: 0, unrecordedDays: 0, from: null, to: null };
  const covered = new Set(sources.flatMap((s) => s.covered));
  if (covered.size === 0) return empty;
  const gainedBy = new Map<string, number>();
  const objectiveBy = new Set<string>();
  for (const s of sources) {
    for (const d of s.days) {
      if (d.gained > 0) gainedBy.set(d.day, (gainedBy.get(d.day) ?? 0) + d.gained);
      if (d.objectiveOnly) objectiveBy.add(d.day);
    }
  }
  const maxGain = Math.max(1, ...gainedBy.values());
  const from = [...covered].sort()[0]!;
  const to = nowDay >= from ? nowDay : from;
  const cells: CalendarCell[] = [];
  for (let i = 0; i < weekday(from); i += 1) cells.push({ day: toDay(toMs(from) - (weekday(from) - i) * DAY), state: "outside", gained: 0, level: 0 });
  let advanceDays = 0;
  let quietDays = 0;
  let unrecordedDays = 0;
  for (let t = toMs(from); t <= toMs(to); t += DAY) {
    const day = toDay(t);
    const gained = gainedBy.get(day) ?? 0;
    if (gained > 0) {
      // Conquista registrada conta mesmo em dia de retomada (diferença do período sem registro).
      advanceDays += 1;
      const ratio = gained / maxGain;
      cells.push({ day, state: "advance", gained, level: ratio > 0.75 ? 4 : ratio > 0.5 ? 3 : ratio > 0.25 ? 2 : 1 });
    } else if (!covered.has(day)) {
      unrecordedDays += 1;
      cells.push({ day, state: "unrecorded", gained: 0, level: 0 });
    } else if (objectiveBy.has(day)) {
      quietDays += 1;
      cells.push({ day, state: "objective", gained: 0, level: 0 });
    } else {
      quietDays += 1;
      cells.push({ day, state: "quiet", gained: 0, level: 0 });
    }
  }
  while (cells.length % 7 !== 0) {
    const last = cells[cells.length - 1]!.day;
    cells.push({ day: toDay(toMs(last) + DAY), state: "outside", gained: 0, level: 0 });
  }
  const weeks: CalendarCell[][] = [];
  for (let i = 0; i < cells.length; i += 7) weeks.push(cells.slice(i, i + 7));
  const gainedTotal = cells.reduce((sum, c) => sum + (c.state === "advance" ? c.gained : 0), 0);
  return { weeks, advanceDays, gainedTotal, quietDays, unrecordedDays, from, to };
}

// ---------------------------------------------------------------------------
// Pequenos múltiplos (sparkline em degraus por coleção)
// ---------------------------------------------------------------------------

export type Sparkline = {
  id: string;
  label: string;
  name: string;
  /** Caminhos SVG (um por trecho de cobertura; lacuna nunca ligada), em viewBox 0..W × 0..H. */
  paths: string[];
  /** Ponto "agora" (posição no viewBox). */
  now: { x: number; y: number } | null;
  nowPercent: number;
  /** Posições conquistadas desde o primeiro fechamento da coleção. */
  delta: number | null;
};

export const SPARK_W = 120;
export const SPARK_H = 28;

/**
 * Eixo X comum a todas as coleções (do primeiro fechamento de todas até hoje) — compara "quando"
 * cada uma avançou. Eixo Y por coleção (percentual), com faixa mínima de 2 p.p. para que uma
 * variação pequena não pareça enorme; o número ao lado traz a grandeza real.
 */
export function sparklines(series: readonly EvolutionSeries[], from: string | null, nowDay: string): Sparkline[] {
  if (!from) return [];
  const x0 = toMs(from);
  const span = Math.max(DAY, toMs(nowDay) - x0);
  const x = (day: string) => Math.round(((toMs(day) - x0) / span) * SPARK_W * 10) / 10;
  return series.map((s) => {
    const values = [...s.segments.flat().map((p) => p.percent), s.now.percent];
    let lo = Math.min(...values);
    let hi = Math.max(...values);
    if (hi - lo < 2) {
      const mid = (hi + lo) / 2;
      lo = mid - 1;
      hi = mid + 1;
    }
    const y = (pct: number) => Math.round((SPARK_H - 2 - ((pct - lo) / (hi - lo)) * (SPARK_H - 4)) * 10) / 10;
    const paths = s.segments
      .filter((seg) => seg.length > 0)
      .map((seg) => {
        let d = `M${x(seg[0]!.day)},${y(seg[0]!.percent)}`;
        for (let i = 1; i < seg.length; i += 1) {
          // Degrau: o valor anterior vale até o dia do fechamento seguinte.
          d += ` H${x(seg[i]!.day)} V${y(seg[i]!.percent)}`;
        }
        return d;
      });
    return {
      id: s.id,
      label: s.label,
      name: s.name,
      paths,
      now: s.segments.length ? { x: x(s.now.day), y: y(s.now.percent) } : null,
      nowPercent: s.now.percent,
      delta: s.delta,
    };
  });
}
