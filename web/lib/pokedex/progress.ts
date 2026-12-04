/**
 * Pokédex P8-A — "Meu progresso" (P8-01 + P8-02 + P8-04, contrato aprovado em 2026-11-29).
 *
 * Regras PURAS da página: nenhuma consulta, nenhum React (testável com `node --test`).
 *
 * Fontes, sem cálculo paralelo:
 * - Progresso conquistado da coleção: R1 (`satisfiedPositions`/`totalPositions`) — o mesmo do cabeçalho.
 * - Por geração (escopo e conquistados): 5201 `get_my_pokedex_generation_options`.
 * - Prontos para conquistar: 5211 `get_my_pokedex_bulk_link_preview` — a MESMA prévia do
 *   "Completar com o acervo". Uma linha = um Pokémon que falta no escopo e tem carta LIVRE da
 *   mesma espécie no acervo. Nunca exceção de espécie.
 *
 * Conquistado ≠ possível: "possível" é sempre conquistado + prontos, mostrado à parte e rotulado.
 * Gerações fora do escopo nunca entram (a 5211 só devolve o escopo; aqui só `selected`).
 */

import { progressPercent, progressPercentText } from "../colecoes/colecoes.ts";
import { type GenerationOption, generationTitle } from "../colecoes/pokedex.ts";

/** Página própria do progresso (P8-04). */
export const MY_POKEDEX_PROGRESS_PATH = "/pokedex/meu-progresso";

export function myPokedexProgressHref(collectionId: string): string {
  return `${MY_POKEDEX_PROGRESS_PATH}/${collectionId.toLowerCase()}`;
}

/** Marcos aprovados (P8-02). */
export const PROGRESS_MILESTONES = [25, 50, 75, 100] as const;

/** Teto da 5211 por chamada (limite da 5046). Acima dele a leitura é refeita por geração. */
export const READY_PREVIEW_CAP = 500;

export type GenerationProgress = {
  code: string;
  ordinal: number;
  title: string;
  region: string | null;
  firstNumber: number;
  lastNumber: number;
  total: number;
  owned: number;
  /** Prontos para conquistar (5211) nesta geração. */
  ready: number;
  missing: number;
  complete: boolean;
  /** Fração inteira conquistada (mesma regra do cabeçalho). */
  percent: number;
  /** Fração inteira possível com o acervo (conquistados + prontos). */
  potentialPercent: number;
};

export type Milestone = {
  /** 25, 50, 75 ou 100. */
  percent: number;
  /** Pokémon que faltam para alcançar o marco. */
  needed: number;
  /** Os prontos do acervo bastam para alcançá-lo. */
  reachableWithReady: boolean;
};

export type Recommendation =
  | { kind: "complete_with_ready"; generation: GenerationProgress }
  | { kind: "advance_with_ready"; generation: GenerationProgress }
  | { kind: "closest_missing"; generation: GenerationProgress }
  | { kind: "all_complete" }
  | { kind: "empty_scope" };

export type ProgressModel = {
  total: number;
  owned: number;
  missing: number;
  /** Prontos em todo o escopo (5211 `total_count`). */
  ready: number;
  percent: number;
  potentialOwned: number;
  potentialPercent: number;
  complete: boolean;
  nextMilestone: Milestone | null;
  /** Gerações do escopo, na ordem nacional. */
  generations: GenerationProgress[];
  /** Gerações com prontos, na ordem de recomendação (mais perto de completar com o acervo primeiro). */
  opportunities: GenerationProgress[];
  /** Gerações incompletas sem nenhum pronto (o acervo não ajuda agora). */
  withoutReady: GenerationProgress[];
  recommendation: Recommendation;
};

/**
 * Conta os prontos por geração a partir das linhas da 5211 (número nacional dentro da faixa da
 * geração). Só vale quando a leitura veio inteira (`total_count` ≤ linhas lidas); senão a página
 * relê por geração.
 */
export function readyByGeneration(
  numbers: readonly number[],
  generations: readonly Pick<GenerationOption, "code" | "firstNumber" | "lastNumber">[],
): Map<string, number> {
  const counts = new Map<string, number>();
  for (const generation of generations) counts.set(generation.code, 0);
  for (const number of numbers) {
    const owner = generations.find((generation) => number >= generation.firstNumber && number <= generation.lastNumber);
    if (owner) counts.set(owner.code, (counts.get(owner.code) ?? 0) + 1);
  }
  return counts;
}

/** A leitura única da 5211 veio cortada pelo teto? Então é preciso ler por geração. */
export function previewTruncated(total: number, read: number): boolean {
  return total > read;
}

/** Próximo marco acima do progresso atual; `null` quando a coleção está completa ou vazia. */
export function nextMilestone(owned: number, total: number, ready: number): Milestone | null {
  if (total <= 0 || owned >= total) return null;
  const current = progressPercent(owned, total);
  for (const percent of PROGRESS_MILESTONES) {
    if (current >= percent) continue;
    const threshold = percent === 100 ? total : Math.ceil((percent * total) / 100);
    const needed = Math.max(1, threshold - owned);
    return { percent, needed, reachableWithReady: ready >= needed };
  }
  return null;
}

/**
 * Regra determinística e explicável do próximo objetivo (P8-02):
 * 1. Uma geração que o acervo completa inteira — a que tem MENOS faltantes.
 * 2. Senão, a geração com prontos que fica MAIS perto de completar depois de usá-los
 *    (maior fração possível), desempate por mais prontos.
 * 3. Sem prontos em lugar nenhum: a geração incompleta mais perto de completar (menos faltantes).
 * Desempate final: ordem nacional. Geração completa nunca é recomendada.
 */
export function recommend(generations: readonly GenerationProgress[]): Recommendation {
  if (generations.length === 0) return { kind: "empty_scope" };
  const open = generations.filter((generation) => !generation.complete);
  if (open.length === 0) return { kind: "all_complete" };
  const completable = open.filter((generation) => generation.ready > 0 && generation.ready >= generation.missing);
  if (completable.length > 0) {
    const [best] = [...completable].sort((a, b) => a.missing - b.missing || a.ordinal - b.ordinal);
    return { kind: "complete_with_ready", generation: best as GenerationProgress };
  }
  const withReady = open.filter((generation) => generation.ready > 0);
  if (withReady.length > 0) {
    const [best] = [...withReady].sort(byPotential);
    return { kind: "advance_with_ready", generation: best as GenerationProgress };
  }
  const [closest] = [...open].sort((a, b) => a.missing - b.missing || b.owned / b.total - a.owned / a.total || a.ordinal - b.ordinal);
  return { kind: "closest_missing", generation: closest as GenerationProgress };
}

/** Mais perto de completar depois de usar os prontos; desempate por mais prontos e ordem nacional. */
function byPotential(a: GenerationProgress, b: GenerationProgress): number {
  const fa = (a.owned + a.ready) / a.total;
  const fb = (b.owned + b.ready) / b.total;
  return fb - fa || b.ready - a.ready || a.ordinal - b.ordinal;
}

export function buildProgress(input: {
  total: number;
  owned: number;
  /** Opções da 5201 da coleção (só as `selected` entram). */
  options: readonly GenerationOption[];
  /** Prontos por geração (5211). */
  readyByCode: ReadonlyMap<string, number>;
  /** Prontos em todo o escopo (5211 `total_count`). */
  readyTotal: number;
}): ProgressModel {
  const total = Math.max(0, input.total);
  const owned = Math.min(Math.max(0, input.owned), total);
  const missing = total - owned;
  const ready = Math.min(Math.max(0, input.readyTotal), missing);
  const generations: GenerationProgress[] = input.options
    .filter((option) => option.selected === true && option.speciesCount > 0)
    .map((option) => {
      const genTotal = option.speciesCount;
      const genOwned = Math.min(Math.max(0, option.satisfied ?? 0), genTotal);
      const genMissing = genTotal - genOwned;
      const genReady = Math.min(Math.max(0, input.readyByCode.get(option.code) ?? 0), genMissing);
      return {
        code: option.code,
        ordinal: option.ordinal,
        title: generationTitle(option.code),
        region: option.region,
        firstNumber: option.firstNumber,
        lastNumber: option.lastNumber,
        total: genTotal,
        owned: genOwned,
        ready: genReady,
        missing: genMissing,
        complete: genMissing === 0,
        percent: progressPercent(genOwned, genTotal),
        potentialPercent: progressPercent(genOwned + genReady, genTotal),
      };
    });
  const opportunities = generations.filter((generation) => generation.ready > 0).sort(byPotential);
  const withoutReady = generations.filter((generation) => !generation.complete && generation.ready === 0);
  return {
    total,
    owned,
    missing,
    ready,
    percent: progressPercent(owned, total),
    potentialOwned: owned + ready,
    potentialPercent: progressPercent(owned + ready, total),
    complete: total > 0 && missing === 0,
    nextMilestone: nextMilestone(owned, total, ready),
    generations,
    opportunities,
    withoutReady,
    recommendation: recommend(generations),
  };
}

// ---------------------------------------------------------------------------
// Textos (linguagem do colecionador; "Pokémon" é invariável)
// ---------------------------------------------------------------------------

const N = new Intl.NumberFormat("pt-BR");

export function pokemonCount(value: number): string {
  return `${N.format(value)} Pokémon`;
}

/** "45%" com a mesma regra do cabeçalho ("<1%" com ao menos uma conquista). */
export function percentText(owned: number, total: number): string {
  return progressPercentText(owned, total);
}

const ONE_DECIMAL = new Intl.NumberFormat("pt-BR", { minimumFractionDigits: 1, maximumFractionDigits: 1 });

/**
 * DASH-V1-06C — percentual de APRESENTAÇÃO com uma casa, arredondamento convencional (meio para cima)
 * sobre numerador e denominador exatos, em aritmética inteira (sem erro de ponto flutuante):
 * 33/96 → 34,4%; 50/96 → 52,1%; 612/1.025 → 59,7%. Só o completo é "100%" (incompleto nunca passa de
 * "99,9%"); algo conquistado nunca vira "0,0%" ("<0,1%"). Não participa de nenhuma regra: escolhas,
 * marcos e níveis continuam nos números inteiros.
 */
export function percentOneDecimal(part: number, total: number): string {
  if (total <= 0) return "—";
  const p = Math.max(0, Math.trunc(part));
  const t = Math.trunc(total);
  if (p >= t) return "100%";
  let tenths = Math.floor((p * 2000 + t) / (2 * t));
  if (tenths >= 1000) tenths = 999;
  if (tenths === 0 && p > 0) return "<0,1%";
  return `${ONE_DECIMAL.format(tenths / 10)}%`;
}

/**
 * Frase comparativa do próximo objetivo, dizendo o UNIVERSO comparado pela regra P8-02 (intocada):
 * completar → entre as gerações que as prontas completam; avançar → entre as gerações com espécies
 * prontas (as sem prontas não entram); buscar → entre as incompletas. Empate no critério → "uma das".
 */
export function recommendationComparison(recommendation: Recommendation, generations: readonly GenerationProgress[]): string | null {
  if (!("generation" in recommendation)) return null;
  const g = recommendation.generation;
  const others = generations.filter((x) => !x.complete && x.code !== g.code);
  if (recommendation.kind === "complete_with_ready") {
    const tied = others.some((x) => x.ready > 0 && x.ready >= x.missing && x.missing === g.missing);
    return `Entre as gerações que as prontas completam, é ${tied ? "uma das que pedem" : "a que pede"} menos espécies.`;
  }
  if (recommendation.kind === "advance_with_ready") {
    const tied = others.some((x) => x.ready > 0 && (x.owned + x.ready) * g.total === (g.owned + g.ready) * x.total);
    return `Entre as gerações com espécies prontas, é ${tied ? "uma das que alcançam" : "a que alcança"} o maior percentual.`;
  }
  const tied = others.some((x) => x.missing === g.missing);
  return `É ${tied ? "uma das gerações incompletas" : "a geração incompleta"} com menos espécies faltando: ${N.format(g.missing)}.`;
}

export function generationLabel(generation: Pick<GenerationProgress, "title" | "region">): string {
  return generation.region ? `${generation.title} · ${generation.region}` : generation.title;
}

export function milestoneText(milestone: Milestone): string {
  const target = milestone.percent === 100 ? "completar a coleção" : `chegar a ${milestone.percent}%`;
  const base = `Faltam ${pokemonCount(milestone.needed)} para ${target}.`;
  return milestone.reachableWithReady ? `${base} Seu acervo já tem cartas para isso.` : base;
}

/** Título e explicação do próximo objetivo — a regra aparece em palavras, sem pontuação nem ranking. */
export function recommendationText(recommendation: Recommendation, generations: readonly GenerationProgress[] = []): { title: string; reason: string } {
  const comparison = recommendationComparison(recommendation, generations);
  switch (recommendation.kind) {
    case "complete_with_ready": {
      const g = recommendation.generation;
      return {
        title: `Completar a ${generationLabel(g)}`,
        reason: `Faltam ${pokemonCount(g.missing)} e você já tem cartas livres para ${g.missing === 1 ? "ele" : "todos"}. ${comparison}`,
      };
    }
    case "advance_with_ready": {
      const g = recommendation.generation;
      return {
        title: `Avançar na ${generationLabel(g)}`,
        reason: `Com ${pokemonCount(g.ready)} prontos no seu acervo, ela vai de ${percentOneDecimal(g.owned, g.total)} para ${percentOneDecimal(g.owned + g.ready, g.total)}. ${comparison}`,
      };
    }
    case "closest_missing": {
      const g = recommendation.generation;
      return {
        title: `Buscar os que faltam na ${generationLabel(g)}`,
        reason: `Seu acervo não tem cartas livres para os Pokémon que faltam agora. ${comparison}`,
      };
    }
    case "all_complete":
      return { title: "Pokédex completa", reason: "Todas as gerações do seu objetivo estão completas." };
    default:
      return { title: "Escolha as gerações", reason: "Esta coleção ainda não tem gerações no objetivo. Escolha-as nos Ajustes da coleção." };
  }
}
