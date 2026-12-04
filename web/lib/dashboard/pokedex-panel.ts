/**
 * Dashboard do Colecionador — DASH-V1-06: painel Pokédex. Regras puras (sem banco, sem React):
 * `node --experimental-strip-types --test lib/dashboard/pokedex-panel.test.ts`.
 *
 * Nenhuma regra nova de conquista, geração ou situação: tudo vem dos modelos homologados da
 * Etapa 2 — `buildProgress` (P8-A: R1/5188 + 5201 + 5211), `MissingSummary` (P8-B: 5399, partição
 * do banco), `EvolutionModel` (P8-H: 5401) e `trainerJourney` (P8-UX: dez níveis). Aqui só se
 * escolhe a coleção exibida e se prepara a apresentação.
 */

import { type GenerationProgress, type Recommendation, percentOneDecimal, recommendationComparison } from "../pokedex/progress.ts";

export type PokedexChoice = { id: string; name: string; satisfiedPositions: number; totalPositions: number };

/**
 * Coleção Pokédex mostrada no Dashboard (só PRÓPRIAS e ativas, as mesmas que "Meu progresso"
 * oferece ao titular): a pedida na URL, se for uma delas; senão a com mais espécies conquistadas
 * (desempate: maior objetivo, depois nome). Lista vazia → `null`.
 */
export function pickPokedex<T extends PokedexChoice>(list: readonly T[], requested: string | null): T | null {
  if (list.length === 0) return null;
  const wanted = requested?.toLowerCase();
  const byParam = wanted ? list.find((c) => c.id.toLowerCase() === wanted) : undefined;
  if (byParam) return byParam;
  return [...list].sort(
    (a, b) => b.satisfiedPositions - a.satisfiedPositions || b.totalPositions - a.totalPositions || a.name.localeCompare(b.name, "pt-BR"),
  )[0]!;
}

/** `?pokedex=` → id candidato (formato de UUID); a página confere se pertence ao titular. */
export function parsePokedexParam(raw: string | string[] | undefined): string | null {
  const value = Array.isArray(raw) ? raw[0] : raw;
  return typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value) ? value.toLowerCase() : null;
}

/** Barra de uma geração: conquistadas, prontas no acervo (5211) e o resto — larguras sobre o total da geração. */
export type GenerationBar = {
  code: string;
  label: string;
  region: string | null;
  total: number;
  owned: number;
  ready: number;
  missing: number;
  complete: boolean;
  percent: number;
  ownedWidth: number;
  readyWidth: number;
};

export function generationBars(
  generations: readonly { code: string; title: string; region: string | null; total: number; owned: number; ready: number; missing: number; complete: boolean; percent: number }[],
): GenerationBar[] {
  return generations.map((g) => {
    const total = Math.max(0, g.total);
    const owned = Math.min(Math.max(0, g.owned), total);
    // "Prontas" nunca passam do que falta (a 5211 conta Pokémon que faltam; defesa contra arredondamento visual).
    const ready = Math.min(Math.max(0, g.ready), total - owned);
    return {
      code: g.code,
      label: g.title,
      region: g.region,
      total,
      owned,
      ready,
      missing: g.missing,
      complete: g.complete,
      percent: g.percent,
      ownedWidth: total > 0 ? (owned / total) * 100 : 0,
      readyWidth: total > 0 ? (ready / total) * 100 : 0,
    };
  });
}

/** Gerações concluídas do objetivo. */
export function completedGenerations(generations: readonly { complete: boolean }[]): { done: number; of: number } {
  return { done: generations.filter((g) => g.complete).length, of: generations.length };
}

// ---------------------------------------------------------------------------
// DASH-V1-06A — apresentação
// ---------------------------------------------------------------------------

/**
 * Percentual exibido no Dashboard Pokédex: uma casa, arredondamento convencional (DASH-V1-06C) — a
 * MESMA função usada na recomendação de Meu progresso (`percentOneDecimal`), para que a mesma proporção
 * nunca apareça com dois valores. Só apresentação.
 */
export function percentTenths(part: number, total: number): string {
  return percentOneDecimal(part, total);
}

// ---------------------------------------------------------------------------
// DASH-V1-06B — recomendação com redação fiel ao critério (P8-02, sem mudar a regra)
// ---------------------------------------------------------------------------

/**
 * Texto do próximo objetivo no Dashboard. A ESCOLHA é a regra canônica `recommend` (P8-02, intocada);
 * a frase comparativa é a mesma de Meu progresso (`recommendationComparison`, DASH-V1-06C), que diz o
 * universo comparado (ex.: "entre as gerações com espécies prontas") e trata empates ("uma das").
 */
export function dashboardRecommendation(rec: Recommendation, generations: readonly GenerationProgress[]): { title: string; reason: string } {
  if (rec.kind === "all_complete") return { title: "Pokédex completa", reason: "Todas as gerações do seu objetivo estão completas." };
  if (rec.kind === "empty_scope") return { title: "Escolha as gerações", reason: "Esta coleção ainda não tem gerações no objetivo. Escolha-as nos Ajustes da coleção." };
  const g = rec.generation;
  const comparison = recommendationComparison(rec, generations) ?? "";
  if (rec.kind === "complete_with_ready") {
    return { title: `Completar a ${genName(g)}`, reason: `Faltam ${species(g.missing)} e todas já têm carta livre no seu acervo. ${comparison}` };
  }
  if (rec.kind === "advance_with_ready") {
    return {
      title: `Oportunidade em ${g.region ?? g.title}`,
      reason: `Conquistando ${g.ready === 1 ? "a espécie pronta" : `as ${species(g.ready)} prontas`}, você pode avançar de ${percentOneDecimal(g.owned, g.total)} para ${percentOneDecimal(g.owned + g.ready, g.total)} na ${g.title}, com cartas que já possui. ${comparison}`,
    };
  }
  return { title: `Buscar o que falta na ${genName(g)}`, reason: `Seu acervo não tem carta livre para as espécies que faltam agora. ${comparison}` };
}

const species = (n: number) => `${n.toLocaleString("pt-BR")} ${n === 1 ? "espécie" : "espécies"}`;
const genName = (g: { title: string; region: string | null }) => (g.region ? `${g.title} · ${g.region}` : g.title);

export type GenerationTag = { label: "Completa" | "Oportunidade" | "Mais avançada"; hint: string };

/**
 * Etiquetas das linhas de geração, cada uma com o seu critério (nada de "maior potencial" ambíguo):
 * "Completa"; "Oportunidade" = a geração do próximo objetivo (P8-02); "Mais avançada" = maior
 * percentual conquistado entre as incompletas (empates recebem a etiqueta).
 */
export function generationTags(generations: readonly { code: string; owned: number; total: number; complete: boolean }[], recommendedCode: string | null): Map<string, GenerationTag[]> {
  const out = new Map<string, GenerationTag[]>();
  const open = generations.filter((g) => !g.complete && g.total > 0);
  const top = open.reduce<{ owned: number; total: number } | null>((best, g) => (!best || g.owned * best.total > best.owned * g.total ? g : best), null);
  for (const g of generations) {
    const tags: GenerationTag[] = [];
    if (g.complete) tags.push({ label: "Completa", hint: "todas as espécies da geração conquistadas" });
    if (g.code === recommendedCode) tags.push({ label: "Oportunidade", hint: "geração do próximo objetivo recomendado" });
    if (!g.complete && top && g.total > 0 && g.owned * top.total === top.owned * g.total && g.owned > 0)
      tags.push({ label: "Mais avançada", hint: "maior percentual conquistado entre as gerações incompletas" });
    out.set(g.code, tags);
  }
  return out;
}

// ---------------------------------------------------------------------------
// DASH-V1-06B — evolução acumulada (observações registradas + agora)
// ---------------------------------------------------------------------------

type ChangeLike = { day: string; kind: "start" | "change"; since: string | null; conquered: { before: number | null; after: number }; objective: unknown; keptVariation: number | null };

type EvolutionLike = {
  first: { day: string; conquered: number } | null;
  last: { day: string; conquered: number } | null;
  lastCoveredDay: string | null;
  now: { conquered: number };
  sinceStart: { conquered: number } | null;
  changes: readonly ChangeLike[];
  /** Lacunas sem registro entre intervalos comprovados (P8-H; `open` = depois do último dia comprovado). */
  gaps: readonly { from: string; to: string; open: boolean }[];
};

export type ChartPoint = { x: number; y: number };

export type JourneyMarker = {
  day: string;
  kind: "start" | "closing" | "resume";
  x: number;
  y: number;
  conquered: number;
  /** Variação contra a observação anterior (`null` no início); com objetivo alterado, a das gerações mantidas. */
  delta: number | null;
  objectiveChanged: boolean;
  /** Rótulo (valor e data) visível sem colidir com os vizinhos. */
  labeled: boolean;
  /** Marcador desenhado (séries longas só desenham início, último e agora). */
  dotted: boolean;
};

export type JourneyChart = {
  /**
   * Ligações SECUNDÁRIAS entre observações consecutivas (tracejadas): indicam só a diferença entre
   * duas fotografias — nunca a trajetória entre elas. `gap` = a ligação atravessa período sem registro.
   */
  links: { from: ChartPoint; to: ChartPoint; gap: boolean }[];
  /** Faixas dos períodos sem registro entre observações. */
  gapBands: { x0: number; x1: number }[];
  markers: JourneyMarker[];
  /** Estado atual sem fotografia (ligado à última observação por traço próprio). */
  now: { day: string; x: number; y: number; conquered: number; delta: number; from: ChartPoint } | null;
  firstDay: string;
  spanDays: number;
  sinceStart: number;
  recorded: number;
  pending: number;
  observations: number;
};

const DAY_MS = 86_400_000;
const dayNumber = (day: string) => Math.round(Date.parse(`${day}T00:00:00Z`) / DAY_MS);

/**
 * Evolução por OBSERVAÇÕES DISCRETAS (DASH-V1-06C), sem leitura nova: cada fechamento da 5401 é um
 * ponto (data real × total observado); x proporcional ao calendário (lacunas ocupam o seu tempo).
 * Nada é desenhado como trajetória: entre dois pontos só há uma ligação secundária tracejada — não
 * há trecho horizontal (estabilidade) nem rampa (crescimento gradual) inferidos. O "agora" sem
 * registro tem marcador e traço próprios. Nada antes do primeiro registro. Funciona com 1 registro,
 * reduções, mudança de objetivo e séries longas (rótulos que colidiriam somem; marcadores só nas
 * pontas acima de 40 registros; o histórico completo fica na página própria).
 */
export function journeyChart(evo: EvolutionLike, nowDay: string, minLabelGap = 10): JourneyChart | null {
  if (!evo.first || !evo.last || !evo.sinceStart) return null;
  const covered = evo.lastCoveredDay && evo.lastCoveredDay > evo.last.day ? evo.lastCoveredDay : evo.last.day;
  const pending = evo.now.conquered - evo.last.conquered;
  const showNow = nowDay > covered;
  const d0 = dayNumber(evo.first.day);
  const d1 = Math.max(dayNumber(evo.last.day), showNow ? dayNumber(nowDay) : 0);
  const spanDays = d1 - d0;
  const xAt = (n: number) => (spanDays <= 0 ? 50 : Math.min(100, Math.max(0, ((n - d0) / spanDays) * 100)));
  const xOf = (day: string) => xAt(dayNumber(day));

  const ordered = [...evo.changes].sort((a, b) => (a.day < b.day ? -1 : a.day > b.day ? 1 : 0));
  const values = [...ordered.map((c) => c.conquered.after), ...(showNow ? [evo.now.conquered] : [])];
  const lo = Math.min(...values);
  const hi = Math.max(...values);
  const pad = Math.max((hi - lo) * 0.18, 1);
  const yMin = Math.max(0, lo - pad);
  const yMax = hi + pad;
  const yOf = (v: number) => ((yMax - v) / (yMax - yMin)) * 100;

  const markers: JourneyMarker[] = ordered.map((c) => {
    const objectiveChanged = c.objective !== null;
    return {
      day: c.day,
      kind: c.kind === "start" ? "start" : c.since !== null ? "resume" : "closing",
      x: xOf(c.day),
      y: yOf(c.conquered.after),
      conquered: c.conquered.after,
      delta: c.conquered.before === null ? null : objectiveChanged ? c.keptVariation : c.conquered.after - c.conquered.before,
      objectiveChanged,
      labeled: false,
      dotted: false,
    };
  });
  const links = markers.slice(1).map((m, i) => ({ from: { x: markers[i]!.x, y: markers[i]!.y }, to: { x: m.x, y: m.y }, gap: m.kind === "resume" }));
  const gapBands = evo.gaps
    .filter((g) => !g.open && g.from >= evo.first!.day && g.to <= evo.last!.day)
    // A faixa vai do último dia comprovado antes da lacuna ao dia da retomada (os dias da lacuna ficam dentro dela).
    .map((g) => ({ x0: xAt(dayNumber(g.from) - 1), x1: xAt(dayNumber(g.to) + 1) }));

  const lastIdx = markers.length - 1;
  const nowX = showNow ? xOf(nowDay) : null;
  // Rótulos: início, último registro e agora; os demais só se não colidirem. O último registro cede ao "agora" quando colados.
  const kept: number[] = nowX === null ? [] : [nowX];
  for (const i of lastIdx > 0 ? [0, lastIdx] : [0]) {
    const m = markers[i];
    if (m && (i === 0 || nowX === null || Math.abs(nowX - m.x) >= minLabelGap)) {
      m.labeled = true;
      kept.push(m.x);
    }
  }
  for (let i = lastIdx - 1; i > 0; i -= 1) {
    const m = markers[i]!;
    if (kept.every((x) => Math.abs(x - m.x) >= minLabelGap)) {
      m.labeled = true;
      kept.push(m.x);
    }
  }
  const dense = markers.length > 40;
  markers.forEach((m, i) => {
    m.dotted = !dense || i === 0 || i === lastIdx;
  });
  const lastMarker = markers[lastIdx]!;

  return {
    links,
    gapBands,
    markers,
    now: showNow ? { day: nowDay, x: nowX!, y: yOf(evo.now.conquered), conquered: evo.now.conquered, delta: pending, from: { x: lastMarker.x, y: lastMarker.y } } : null,
    firstDay: evo.first.day,
    spanDays,
    sinceStart: evo.sinceStart.conquered,
    recorded: evo.last.conquered - evo.first.conquered,
    pending,
    observations: markers.length,
  };
}

const MONTHS = ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"];

/** Data do eixo: "dd/mm" até ~10 meses de série; depois "mmm/aa" (evita ambiguidade entre anos). */
export function axisDay(day: string, spanDays: number): string {
  const [y, m, d] = day.split("-");
  return spanDays > 300 ? `${MONTHS[Number(m) - 1]}/${y!.slice(2)}` : `${d}/${m}`;
}

// ---------------------------------------------------------------------------
// DASH-V1-06B — trilha simbólica dos dez níveis (P8-UX, sem regra nova)
// ---------------------------------------------------------------------------

export type TrainerSymbol = "medal" | "star" | "trophy" | "crown";

export type TrainerStep = {
  level: number;
  name: string;
  at: number;
  /** done = alcançado antes do atual; current = onde está; next = o próximo a conquistar; future = bloqueado. */
  state: "done" | "current" | "next" | "future";
  /** Famílias por etapa da jornada: medalhas (1–3), estrelas (4–6), troféus (7–9), coroa (10). */
  symbol: TrainerSymbol;
  /** Alinhamento do selo "Você está aqui" (as pontas encostam na borda em vez de transbordar). */
  align: "start" | "center" | "end";
};

export function trainerSymbol(level: number): TrainerSymbol {
  return level >= 10 ? "crown" : level >= 7 ? "trophy" : level >= 4 ? "star" : "medal";
}

export function trainerPath(levels: readonly { level: number; name: string; at: number }[], currentLevel: number): TrainerStep[] {
  const last = levels.length;
  return levels.map((l) => ({
    level: l.level,
    name: l.name,
    at: l.at,
    state: l.level < currentLevel ? "done" : l.level === currentLevel ? "current" : l.level === currentLevel + 1 ? "next" : "future",
    symbol: trainerSymbol(l.level),
    align: l.level <= 1 ? "start" : l.level >= last ? "end" : "center",
  }));
}
