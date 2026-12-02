/**
 * Pokédex P8-UX — Jornada do Treinador (gamificação VISUAL, sem persistência).
 *
 * Dez níveis oficiais, nesta ordem. O nível é derivado SÓ das espécies conquistadas da coleção
 * (o mesmo número canônico do cabeçalho: R1/5188, dentro do objetivo), comparado com a Pokédex
 * Nacional inteira (soma das espécies de todas as gerações catalogadas, 5201). Nada de pontos, XP,
 * moedas, ranking, badges gravados ou escrita: é uma leitura do progresso que já existe.
 *
 * Limiares: o nível k (2–9) começa em ⌈N·(k−1)/10⌉ espécies, onde N é o total da Pokédex Nacional
 * (com N = 1.025: 103, 205, 308, 410, 513, 615, 718, 820). Lendário exige TODAS as N espécies —
 * nunca é concedido por percentual. Objetivo parcial (menos gerações) conta as espécies
 * conquistadas no objetivo; como nunca chega a N, nunca vira Lendário.
 */

export const TRAINER_LEVELS = [
  "Iniciante",
  "Aprendiz",
  "Explorador",
  "Pesquisador",
  "Colecionador",
  "Treinador",
  "Especialista",
  "Mestre",
  "Elite",
  "Lendário",
] as const;

export type TrainerLevelName = (typeof TRAINER_LEVELS)[number];

/** Espécies necessárias para ENTRAR em cada nível (índice 0 = nível 1). Estritamente crescente. */
export function levelThresholds(national: number): number[] {
  const n = Math.max(0, Math.trunc(national));
  const out: number[] = [0];
  for (let k = 2; k <= 9; k += 1) {
    const raw = Math.ceil((n * (k - 1)) / 10);
    out.push(Math.max(out[out.length - 1]! + 1, raw));
  }
  out.push(Math.max(out[out.length - 1]! + 1, n));
  return out;
}

export type TrainerLevel = { level: number; name: TrainerLevelName; at: number };

export type TrainerJourney = {
  conquered: number;
  national: number;
  levels: TrainerLevel[];
  current: TrainerLevel;
  next: (TrainerLevel & { remaining: number }) | null;
  /** Avanço dentro do nível atual rumo ao próximo (0–100); 100 no nível máximo. */
  withinPercent: number;
  legendary: boolean;
};

/** `null` quando o total da Pokédex Nacional não é conhecido (sem leitura da 5201). */
export function trainerJourney(conquered: number, national: number): TrainerJourney | null {
  if (!Number.isFinite(national) || national <= 0) return null;
  const n = Math.trunc(national);
  const c = Math.min(Math.max(0, Math.trunc(conquered)), n);
  const thresholds = levelThresholds(n);
  const levels: TrainerLevel[] = TRAINER_LEVELS.map((name, i) => ({ level: i + 1, name, at: thresholds[i]! }));
  let index = 0;
  for (let i = 0; i < levels.length; i += 1) if (c >= levels[i]!.at) index = i;
  const current = levels[index]!;
  const nextLevel = levels[index + 1] ?? null;
  const next = nextLevel ? { ...nextLevel, remaining: nextLevel.at - c } : null;
  const withinPercent = next ? Math.floor(((c - current.at) / (next.at - current.at)) * 100) : 100;
  return { conquered: c, national: n, levels, current, next, withinPercent, legendary: current.level === 10 };
}
