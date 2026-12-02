import { progressPercentText } from "../colecoes/colecoes.ts";
import { generationTitle } from "../colecoes/pokedex.ts";
import { dayFromIndex, dayIndex, dayText, expectedLastClosingDay, readAtText, shortDayText } from "../reports/completion-history.ts";
import { myPokedexProgressHref } from "./progress.ts";

/**
 * Pokédex P8-H — "Minha evolução" (interface). Núcleo PURO: interpreta a leitura do titular
 * `get_my_pokedex_progress_history` (5401) e o estado atual canônico (R1 + 5201, as mesmas leituras
 * da P8-A) e monta o que a tela mostra. Nada aqui calcula completude: os totais de cada fechamento
 * vêm da 5188/5201 gravados pela captura; o "agora" vem das leituras atuais.
 *
 * Regras (05d §P8-H D1–D4 e integridade temporal):
 * - Fechamento ≠ agora: o último fechamento é histórico; o agora é atual e nunca vira fechamento.
 * - Conquistadas ≠ objetivo: sempre separados.
 * - Mudança de objetivo: efeito das gerações incluídas/removidas separado da "Variação nas
 *   gerações mantidas" (nunca "novas conquistas").
 * - Mudança da regra de cálculo: sinalizada como quebra de comparabilidade, sem ganho/perda.
 * - Lacunas: nunca ligadas nem estimadas; o gráfico interrompe a linha.
 */

export const EVOLUTION_SEGMENT = "evolucao";

/** Âncora da área histórica dentro de "Meu progresso" (P8-UX: o histórico é nativo da página). */
export const EVOLUTION_ANCHOR = "evolucao";

/** Destino do histórico: a seção de "Meu progresso" (a rota antiga `/evolucao` redireciona para cá). */
export function myPokedexEvolutionHref(collectionId: string): string {
  return `${myPokedexProgressHref(collectionId)}#${EVOLUTION_ANCHOR}`;
}

const N = new Intl.NumberFormat("pt-BR");
const PP = new Intl.NumberFormat("pt-BR", { minimumFractionDigits: 1, maximumFractionDigits: 1 });

// ---------------------------------------------------------------------------------------------
// Leitura (5401)
// ---------------------------------------------------------------------------------------------

export type EvolutionGeneration = { code: string; ordinal: number; species: number; conquered: number; selected: boolean };

export type EvolutionSnapshot = {
  /** Dia de referência do fechamento (AAAA-MM-DD, Brasília). */
  day: string;
  /** Instante efetivo da leitura. */
  capturedAt: string;
  archived: boolean;
  total: number;
  conquered: number;
  /** Percentual gravado (5188). */
  progress: number;
  /** Versão da regra de cálculo (impressão das fontes canônicas). */
  rule: string;
  opensCoverage: boolean;
  generations: EvolutionGeneration[];
};

export type EvolutionInterval = { from: string; to: string };

export type EvolutionHistory = {
  trackingSince: string | null;
  lastCoveredDay: string | null;
  coverage: EvolutionInterval[];
  snapshots: EvolutionSnapshot[];
};

const DAY = /^\d{4}-\d{2}-\d{2}$/;

function count(value: unknown): number | null {
  const v = typeof value === "string" && value.trim() !== "" ? Number(value) : value;
  return typeof v === "number" && Number.isInteger(v) && v >= 0 ? v : null;
}

function day(value: unknown): string | null {
  return typeof value === "string" && DAY.test(value) && Number.isFinite(dayIndex(value)) ? value : null;
}

function parseGeneration(raw: unknown): EvolutionGeneration | null {
  if (!raw || typeof raw !== "object") return null;
  const g = raw as Record<string, unknown>;
  const species = count(g.species);
  const conquered = count(g.conquered);
  const ordinal = count(g.ordinal);
  if (typeof g.code !== "string" || g.code.trim() === "" || species === null || conquered === null || ordinal === null || ordinal < 1) return null;
  if (typeof g.selected !== "boolean" || conquered > species) return null;
  return { code: g.code, ordinal, species, conquered, selected: g.selected };
}

function parseSnapshot(raw: unknown): EvolutionSnapshot | null {
  if (!raw || typeof raw !== "object") return null;
  const s = raw as Record<string, unknown>;
  const d = day(s.day);
  const total = count(s.total);
  const conquered = count(s.conquered);
  const progress = typeof s.progress === "number" ? s.progress : typeof s.progress === "string" ? Number(s.progress) : NaN;
  if (!d || total === null || conquered === null || conquered > total || !Number.isFinite(progress)) return null;
  if (typeof s.captured_at !== "string" || Number.isNaN(Date.parse(s.captured_at))) return null;
  if (s.lifecycle_status !== "ACTIVE" && s.lifecycle_status !== "ARCHIVED") return null;
  if (typeof s.rule_fingerprint !== "string" || !/^[0-9a-f]{32}$/.test(s.rule_fingerprint)) return null;
  if (typeof s.opens_coverage !== "boolean" || !Array.isArray(s.generations) || s.generations.length === 0) return null;
  const generations: EvolutionGeneration[] = [];
  for (const g of s.generations) {
    const parsed = parseGeneration(g);
    if (!parsed) return null;
    generations.push(parsed);
  }
  if (new Set(generations.map((g) => g.code)).size !== generations.length) return null;
  const selected = generations.filter((g) => g.selected);
  // A soma das gerações do objetivo É o total do fechamento (gravado assim pela captura).
  if (selected.reduce((a, g) => a + g.species, 0) !== total || selected.reduce((a, g) => a + g.conquered, 0) !== conquered) return null;
  return {
    day: d,
    capturedAt: s.captured_at,
    archived: s.lifecycle_status === "ARCHIVED",
    total,
    conquered,
    progress,
    rule: s.rule_fingerprint,
    opensCoverage: s.opens_coverage,
    generations: [...generations].sort((a, b) => a.ordinal - b.ordinal || a.code.localeCompare(b.code)),
  };
}

/**
 * Interpreta a resposta da leitura do titular. `null` = forma ou coerência inválida (fotografia fora
 * da cobertura, intervalo sem a observação que o abre, ordem/sobreposição inválida, vetor que não
 * soma o total) → a tela mostra erro, nunca uma série inventada.
 */
export function parseEvolutionHistory(raw: unknown): EvolutionHistory | null {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null;
  const obj = raw as Record<string, unknown>;
  if (!Array.isArray(obj.coverage) || !Array.isArray(obj.snapshots)) return null;

  const coverage: EvolutionInterval[] = [];
  for (const k of obj.coverage) {
    if (!k || typeof k !== "object") return null;
    const from = day((k as Record<string, unknown>).from);
    const to = day((k as Record<string, unknown>).to);
    if (!from || !to || to < from) return null;
    const prev = coverage[coverage.length - 1];
    if (prev && dayIndex(from) <= dayIndex(prev.to) + 1) return null; // ordem + intervalos separados por lacuna
    coverage.push({ from, to });
  }

  const snapshots: EvolutionSnapshot[] = [];
  for (const s of obj.snapshots) {
    const parsed = parseSnapshot(s);
    if (!parsed) return null;
    const prev = snapshots[snapshots.length - 1];
    if (prev && parsed.day <= prev.day) return null;
    snapshots.push(parsed);
  }

  for (const s of snapshots) {
    const k = coverage.find((c) => s.day >= c.from && s.day <= c.to);
    if (!k || s.opensCoverage !== (s.day === k.from)) return null;
  }
  for (const k of coverage) {
    if (!snapshots.some((s) => s.day === k.from && s.opensCoverage)) return null;
  }

  const trackingSince = obj.tracking_since === null ? null : day(obj.tracking_since);
  const lastCoveredDay = obj.last_covered_day === null ? null : day(obj.last_covered_day);
  if (trackingSince !== (coverage[0]?.from ?? null) || lastCoveredDay !== (coverage[coverage.length - 1]?.to ?? null)) return null;
  return { trackingSince, lastCoveredDay, coverage, snapshots };
}

// ---------------------------------------------------------------------------------------------
// Estado atual (R1 + 5201) — informação ATUAL, nunca fechamento
// ---------------------------------------------------------------------------------------------

export type EvolutionNowGeneration = {
  code: string;
  ordinal: number;
  region: string | null;
  species: number;
  conquered: number;
  selected: boolean;
};

export type EvolutionNow = {
  total: number;
  conquered: number;
  /** `null` = a 5201 não respondeu (a tabela por geração mostra só os fechamentos). */
  generations: EvolutionNowGeneration[] | null;
};

// ---------------------------------------------------------------------------------------------
// Modelo
// ---------------------------------------------------------------------------------------------

export type ObjectiveEffect = {
  added: { code: string; species: number; conquered: number }[];
  removed: { code: string; species: number; conquered: number }[];
};

export type EvolutionChange = {
  day: string;
  capturedAt: string;
  /** Primeiro fechamento (início do acompanhamento) ou retomada depois de período sem registro. */
  kind: "start" | "change";
  /** A diferença atravessa um período sem registro: "entre dd/mm e dd/mm", nunca uma data exata. */
  since: string | null;
  conquered: { before: number | null; after: number };
  total: { before: number | null; after: number };
  progress: { before: number | null; after: number };
  objective: ObjectiveEffect | null;
  /** Variação observada nas gerações do objetivo nas duas observações (só quando o objetivo mudou). */
  keptVariation: number | null;
  /** Espécies das gerações mantidas mudaram (catálogo) — observado, sem causa. */
  keptSpeciesChange: number | null;
  ruleChanged: boolean;
  lifecycle: "archived" | "reactivated" | null;
};

export type EvolutionGap = { from: string; to: string; days: number; open: boolean };

export type GenerationRow = {
  code: string;
  ordinal: number;
  label: string;
  first: EvolutionGeneration | null;
  last: EvolutionGeneration | null;
  now: EvolutionNowGeneration | null;
  /** Situação no objetivo entre o primeiro fechamento e agora. */
  status: "kept" | "added" | "removed" | "outside";
  /** Variação de conquistadas (agora − primeiro fechamento) quando a geração está no objetivo nos dois. */
  delta: number | null;
  /** Diferença em pontos percentuais da geração, quando aplicável (mesmo número de espécies). */
  deltaPp: number | null;
};

export type ChartSegment = { from: string; to: string; points: { day: string; conquered: number; total: number }[] };

export type EvolutionModel = {
  state: "none" | "single" | "multi";
  trackingSince: string | null;
  lastCoveredDay: string | null;
  first: EvolutionSnapshot | null;
  last: EvolutionSnapshot | null;
  /** Fotografias em ordem (para leituras visuais: marcos cruzados). */
  snapshots: EvolutionSnapshot[];
  now: EvolutionNow;
  archivedNow: boolean;
  /** Dias comprovados (soma da cobertura). */
  coveredDays: number;
  /** Indicadores contra o PRIMEIRO fechamento (só com histórico). */
  sinceStart: {
    conquered: number;
    objective: number;
    pp: number;
    /** Variação nas gerações do objetivo hoje e no primeiro fechamento (`null` sem vetor atual). */
    kept: number | null;
    objectiveChanged: boolean;
  } | null;
  /** Agora × último fechamento (`null` sem histórico). */
  sinceLastClosing: { conquered: number; objective: number } | null;
  /** A regra de cálculo mudou em algum fechamento depois do primeiro. */
  ruleBreaks: string[];
  changes: EvolutionChange[];
  gaps: EvolutionGap[];
  generations: GenerationRow[];
  segments: ChartSegment[];
  /** Dia mais recente sem mudança registrada depois da última fotografia (período estável). */
  stableSince: string | null;
  /** O fechamento esperado já passou e não foi registrado (aviso neutro, sem prometer horário). */
  overdue: boolean;
};

function selectedCodes(s: EvolutionSnapshot): Set<string> {
  return new Set(s.generations.filter((g) => g.selected).map((g) => g.code));
}

function genOf(s: EvolutionSnapshot, code: string): EvolutionGeneration | null {
  return s.generations.find((g) => g.code === code) ?? null;
}

function round1(n: number): number {
  return Math.round(n * 10) / 10;
}

/** Percentual exato (2 casas, mesma convenção da 5188) para comparar com os fechamentos. */
export function exactPercent(conquered: number, total: number): number {
  return total > 0 ? Math.round((conquered / total) * 10000) / 100 : 0;
}

function compare(prev: EvolutionSnapshot, cur: EvolutionSnapshot, coverage: EvolutionInterval[]): EvolutionChange {
  const a = selectedCodes(prev);
  const b = selectedCodes(cur);
  const added = [...b].filter((c) => !a.has(c)).map((c) => genOf(cur, c)!).map((g) => ({ code: g.code, species: g.species, conquered: g.conquered }));
  const removed = [...a].filter((c) => !b.has(c)).map((c) => genOf(prev, c)!).map((g) => ({ code: g.code, species: g.species, conquered: g.conquered }));
  const objectiveChanged = added.length > 0 || removed.length > 0;
  const kept = [...a].filter((c) => b.has(c));
  const sum = (s: EvolutionSnapshot, f: "conquered" | "species") => kept.reduce((acc, c) => acc + (genOf(s, c)?.[f] ?? 0), 0);
  const keptSpeciesChange = sum(cur, "species") - sum(prev, "species");
  // Retomada: a observação abre um intervalo novo — a diferença vale "entre" o último dia comprovado antes e ela.
  const prevInterval = coverage.find((k) => prev.day >= k.from && prev.day <= k.to);
  return {
    day: cur.day,
    capturedAt: cur.capturedAt,
    kind: "change",
    since: cur.opensCoverage && prevInterval ? prevInterval.to : null,
    conquered: { before: prev.conquered, after: cur.conquered },
    total: { before: prev.total, after: cur.total },
    progress: { before: prev.progress, after: cur.progress },
    objective: objectiveChanged ? { added, removed } : null,
    keptVariation: objectiveChanged ? sum(cur, "conquered") - sum(prev, "conquered") : null,
    keptSpeciesChange: keptSpeciesChange !== 0 ? keptSpeciesChange : null,
    ruleChanged: prev.rule !== cur.rule,
    lifecycle: prev.archived === cur.archived ? null : cur.archived ? "archived" : "reactivated",
  };
}

export function buildEvolution(input: { history: EvolutionHistory; now: EvolutionNow; archived: boolean; at: Date }): EvolutionModel {
  const { history, now, archived, at } = input;
  const { snapshots, coverage } = history;
  const first = snapshots[0] ?? null;
  const last = snapshots[snapshots.length - 1] ?? null;
  const state: EvolutionModel["state"] = !first ? "none" : snapshots.length === 1 ? "single" : "multi";

  const changes: EvolutionChange[] = [];
  snapshots.forEach((s, i) => {
    if (i === 0) {
      changes.push({
        day: s.day, capturedAt: s.capturedAt, kind: "start", since: null,
        conquered: { before: null, after: s.conquered }, total: { before: null, after: s.total }, progress: { before: null, after: s.progress },
        objective: null, keptVariation: null, keptSpeciesChange: null, ruleChanged: false, lifecycle: null,
      });
    } else {
      changes.push(compare(snapshots[i - 1]!, s, coverage));
    }
  });
  changes.reverse();

  const gaps: EvolutionGap[] = [];
  for (let i = 1; i < coverage.length; i += 1) {
    const from = dayIndex(coverage[i - 1]!.to) + 1;
    const to = dayIndex(coverage[i]!.from) - 1;
    gaps.push({ from: dayFromIndex(from), to: dayFromIndex(to), days: to - from + 1, open: false });
  }
  let overdue = false;
  if (history.lastCoveredDay) {
    const expected = expectedLastClosingDay(at);
    if (history.lastCoveredDay < expected) {
      const from = dayIndex(history.lastCoveredDay) + 1;
      const to = dayIndex(expected);
      gaps.push({ from: dayFromIndex(from), to: expected, days: to - from + 1, open: true });
      overdue = true;
    }
  }

  const segments: ChartSegment[] = coverage.map((k) => {
    const inside = snapshots.filter((s) => s.day >= k.from && s.day <= k.to);
    const points = inside.map((s) => ({ day: s.day, conquered: s.conquered, total: s.total }));
    const tail = inside[inside.length - 1];
    if (tail && tail.day !== k.to) points.push({ day: k.to, conquered: tail.conquered, total: tail.total });
    return { from: k.from, to: k.to, points };
  });

  const nowPct = exactPercent(now.conquered, now.total);
  let sinceStart: EvolutionModel["sinceStart"] = null;
  if (first) {
    const startSel = selectedCodes(first);
    const nowSel = now.generations ? new Set(now.generations.filter((g) => g.selected).map((g) => g.code)) : null;
    const objectiveChanged = nowSel ? startSel.size !== nowSel.size || [...startSel].some((c) => !nowSel.has(c)) : first.total !== now.total;
    let kept: number | null = null;
    if (now.generations && nowSel) {
      const keptCodes = [...startSel].filter((c) => nowSel.has(c));
      kept = keptCodes.reduce((acc, c) => acc + (now.generations!.find((g) => g.code === c)?.conquered ?? 0) - (genOf(first, c)?.conquered ?? 0), 0);
    }
    sinceStart = {
      conquered: now.conquered - first.conquered,
      objective: now.total - first.total,
      pp: round1(nowPct - first.progress),
      kept,
      objectiveChanged,
    };
  }

  const ruleBreaks = snapshots.filter((s, i) => i > 0 && s.rule !== snapshots[i - 1]!.rule).map((s) => s.day);

  // Tabela por geração: união das gerações do primeiro fechamento, do último e de agora.
  const codes = new Map<string, number>();
  for (const g of first?.generations ?? []) codes.set(g.code, g.ordinal);
  for (const g of last?.generations ?? []) codes.set(g.code, g.ordinal);
  for (const g of now.generations ?? []) codes.set(g.code, g.ordinal);
  const generations: GenerationRow[] = first
    ? [...codes.entries()]
        .sort((x, y) => x[1] - y[1] || x[0].localeCompare(y[0]))
        .map(([code, ordinal]) => {
          const f = genOf(first, code);
          const l = last ? genOf(last, code) : null;
          const n = now.generations?.find((g) => g.code === code) ?? null;
          const endSelected = n ? n.selected : (l?.selected ?? false);
          const startSelected = f?.selected ?? false;
          const status: GenerationRow["status"] = startSelected && endSelected ? "kept" : !startSelected && endSelected ? "added" : startSelected && !endSelected ? "removed" : "outside";
          const endConquered = n ? n.conquered : (l?.conquered ?? null);
          const delta = status === "kept" && f && endConquered !== null ? endConquered - f.conquered : null;
          const endSpecies = n ? n.species : (l?.species ?? null);
          const deltaPp = status === "kept" && f && endSpecies !== null && endConquered !== null && f.species > 0 && endSpecies > 0
            ? round1((endConquered / endSpecies) * 100 - (f.conquered / f.species) * 100)
            : null;
          const label = n?.region ? `${generationTitle(code)} · ${n.region}` : generationTitle(code);
          return { code, ordinal, label, first: f, last: l, now: n, status, delta, deltaPp };
        })
    : [];

  const coveredDays = coverage.reduce((acc, k) => acc + dayIndex(k.to) - dayIndex(k.from) + 1, 0);
  const stableSince = last && history.lastCoveredDay && history.lastCoveredDay > last.day ? last.day : null;

  return {
    state,
    trackingSince: history.trackingSince,
    lastCoveredDay: history.lastCoveredDay,
    first,
    last,
    snapshots: [...snapshots],
    now,
    archivedNow: archived,
    coveredDays,
    sinceStart,
    sinceLastClosing: last ? { conquered: now.conquered - last.conquered, objective: now.total - last.total } : null,
    ruleBreaks,
    changes,
    gaps,
    generations,
    segments,
    stableSince,
    overdue,
  };
}

// ---------------------------------------------------------------------------------------------
// Textos (pt-BR, linguagem do colecionador)
// ---------------------------------------------------------------------------------------------

export { dayText, readAtText, shortDayText };

export function speciesText(n: number): string {
  return `${N.format(Math.abs(n))} ${Math.abs(n) === 1 ? "espécie" : "espécies"}`;
}

export function signedCount(n: number): string {
  if (n === 0) return "0";
  return `${n > 0 ? "+" : "−"}${N.format(Math.abs(n))}`;
}

export function signedPpText(pp: number): string {
  if (pp === 0) return "0,0 p.p.";
  return `${pp > 0 ? "+" : "−"}${PP.format(Math.abs(pp))} p.p.`;
}

export function ofText(conquered: number, total: number): string {
  return `${N.format(conquered)} de ${N.format(total)}`;
}

export function percentOf(conquered: number, total: number): string {
  return progressPercentText(conquered, total);
}

/** "08/11/2026 a 12/11/2026" (ou um dia só). */
export function periodText(from: string, to: string): string {
  return from === to ? dayText(from) : `${dayText(from)} a ${dayText(to)}`;
}

export function gapText(gap: EvolutionGap): string {
  const days = gap.days === 1 ? "1 dia" : `${N.format(gap.days)} dias`;
  return gap.open ? `Sem registro desde ${dayText(gap.from)} (${days})` : `Sem registro de ${periodText(gap.from, gap.to)} (${days})`;
}

export function objectiveEffectText(effect: ObjectiveEffect): string {
  const parts: string[] = [];
  for (const g of effect.added) parts.push(`+${generationTitle(g.code)} (${speciesText(g.species)}, ${N.format(g.conquered)} conquistadas)`);
  for (const g of effect.removed) parts.push(`−${generationTitle(g.code)} (${speciesText(g.species)}, ${N.format(g.conquered)} conquistadas)`);
  return parts.join(" · ");
}

/** Leitura de uma mudança registrada, só com o que foi gravado (nenhuma causa inferida). */
export function changeSummary(change: EvolutionChange): string[] {
  if (change.kind === "start") {
    return [`Início do acompanhamento: ${ofText(change.conquered.after, change.total.after)} espécies conquistadas.`];
  }
  const lines: string[] = [];
  if (change.objective) {
    lines.push(`Objetivo ajustado: ${objectiveEffectText(change.objective)}.`);
    lines.push(`Variação nas gerações mantidas: ${signedCount(change.keptVariation ?? 0)}.`);
  } else if (change.conquered.before !== change.conquered.after) {
    lines.push(`Conquistadas: ${N.format(change.conquered.before ?? 0)} → ${N.format(change.conquered.after)}.`);
  }
  if (change.keptSpeciesChange) lines.push(`Espécies nas gerações mantidas: ${signedCount(change.keptSpeciesChange)} (catálogo).`);
  if (!change.objective && change.total.before !== change.total.after && !change.keptSpeciesChange) {
    lines.push(`Objetivo: ${N.format(change.total.before ?? 0)} → ${N.format(change.total.after)} espécies.`);
  }
  if (change.ruleChanged) lines.push("Regra de cálculo atualizada: a comparação com os fechamentos anteriores pode refletir o método, não o acervo.");
  if (change.lifecycle === "archived") lines.push("Coleção arquivada.");
  if (change.lifecycle === "reactivated") lines.push("Coleção reativada.");
  if (change.since) lines.push(`Primeira observação depois de um período sem registro (último dia registrado: ${dayText(change.since)}).`);
  if (lines.length === 0) lines.push("Nova observação, sem diferença nos números.");
  return lines;
}

export function changeWhen(change: EvolutionChange): string {
  return change.since ? `Entre ${dayText(change.since)} e ${dayText(change.day)}` : `Fechamento de ${dayText(change.day)}`;
}

/** Dia civil de Brasília (AAAA-MM-DD) do instante dado — o "agora" do gráfico. */
export function brasiliaDay(date: Date): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone: "America/Sao_Paulo", year: "numeric", month: "2-digit", day: "2-digit" }).format(date);
}

// ---------------------------------------------------------------------------------------------
// P8-UX — leituras visuais do histórico (só do que foi registrado)
// ---------------------------------------------------------------------------------------------

/**
 * Marcos (25/50/75/100%) cruzados ENTRE registros: o primeiro registro em que o percentual gravado
 * (5188) chegou ao marco, vindo de um registro anterior abaixo dele. Marco já alcançado no primeiro
 * registro não é "cruzado" (aconteceu antes do acompanhamento). Através de lacuna, o dia é o da
 * observação — a frase diz "registrado em", nunca "alcançado em".
 */
export function milestonesCrossed(snapshots: readonly EvolutionSnapshot[]): { percent: number; day: string; acrossGap: boolean }[] {
  const out: { percent: number; day: string; acrossGap: boolean }[] = [];
  for (let i = 1; i < snapshots.length; i += 1) {
    const prev = snapshots[i - 1]!;
    const cur = snapshots[i]!;
    for (const percent of [25, 50, 75, 100]) {
      if (prev.progress < percent && cur.progress >= percent) out.push({ percent, day: cur.day, acrossGap: cur.opensCoverage });
    }
  }
  return out;
}

export type GenerationSlope = {
  code: string;
  label: string;
  /** Percentual conquistado no primeiro registro e agora (0–100, frações exatas para a escala). */
  from: number;
  to: number;
  delta: number;
  status: GenerationRow["status"];
};

/**
 * Comparação por geração (primeiro registro → agora) para a visualização de "halteres": só gerações
 * com número de espécies conhecido nos dois pontos; incluída/removida aparecem com a situação, sem
 * variação calculada.
 */
export function generationSlopes(model: EvolutionModel): GenerationSlope[] {
  return model.generations
    .filter((row) => row.first && row.now && row.first.species > 0 && row.now.species > 0 && row.status !== "outside")
    .map((row) => ({
      code: row.code,
      label: row.label,
      from: (row.first!.conquered / row.first!.species) * 100,
      to: (row.now!.conquered / row.now!.species) * 100,
      delta: row.delta ?? 0,
      status: row.status,
    }));
}
