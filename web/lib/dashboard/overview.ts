/**
 * Dashboard do Colecionador — DASH-V1-01: regras puras da Visão geral e da navegação temática.
 *
 * Sem React, sem Supabase, sem rede: testável com
 * `node --experimental-strip-types --test lib/dashboard/overview.test.ts`.
 *
 * Nenhuma regra de domínio é redefinida aqui: completude, conquista e valor vêm prontos das leituras
 * canônicas (`get_my_collections`/R1, 5211, relatório R1-C). Este módulo só escolhe, ordena e
 * formata o que a primeira tela mostra (`docs/domain-modeling/dashboard/dashboard-product-contract.md`).
 */

// ---------------------------------------------------------------------------
// Navegação temática (DASH-02, Q-01)
// ---------------------------------------------------------------------------

export type DashboardPanel = "visao-geral" | "acervo" | "colecoes" | "pokedex" | "valor";

export const DASHBOARD_PATH = "/";

export const DASHBOARD_PANELS: readonly { id: DashboardPanel; label: string }[] = [
  { id: "visao-geral", label: "Visão geral" },
  // DASH-08 (DASH-V1-05): Acervo é um dos cinco dashboards obrigatórios da V1.
  { id: "acervo", label: "Acervo" },
  { id: "colecoes", label: "Coleções" },
  { id: "pokedex", label: "Pokédex" },
  { id: "valor", label: "Valor" },
];

/** `?painel=` → painel; ausente ou desconhecido → Visão geral (link editado à mão nunca vira erro). */
export function parsePanel(raw: string | string[] | undefined): DashboardPanel {
  const value = Array.isArray(raw) ? raw[0] : raw;
  return DASHBOARD_PANELS.some((p) => p.id === value) ? (value as DashboardPanel) : "visao-geral";
}

/** URL canônica do painel: a Visão geral é a própria home, sem parâmetro. */
export function panelHref(panel: DashboardPanel): string {
  return panel === "visao-geral" ? DASHBOARD_PATH : `${DASHBOARD_PATH}?painel=${panel}`;
}

// ---------------------------------------------------------------------------
// Coleções: situação e completude (gráfico de barras, DASH-V1-03)
// ---------------------------------------------------------------------------

/** Modalidades com objetivo de completude no Dashboard de coleções (a Pokédex tem bloco próprio). */
const OBJECTIVE_POLICIES = new Set(["STANDARD_SET", "MASTER_SET"]);
export const POKEDEX_POLICY = "REFERENCE_POSITION";

export type CollectionInput = {
  id: string;
  name: string;
  completionPolicy: string;
  lifecycleStatus: string;
  totalPositions: number;
  satisfiedPositions: number;
  isComplete: boolean;
  cardSetCode: string | null;
  /** Card Set de referência (painel Coleções: comparação com os fechamentos do histórico). */
  cardSetId?: string | null;
};

export type CompletionBar = {
  id: string;
  name: string;
  policy: "STANDARD_SET" | "MASTER_SET";
  cardSetCode: string | null;
  /** Rótulo do eixo: código da coleção ("ME1"); "ME1 M" quando o mesmo código tem Set e Master Set. */
  label: string;
  satisfied: number;
  total: number;
  missing: number;
  /** satisfied ÷ total (0–1). */
  ratio: number;
};

/**
 * Partes do código do Set: "ME5.5CC" → { prefix: "ME", number: 5.5, suffix: "CC" }. Códigos fora
 * do padrão (sem número) → `null`.
 */
export function parseSetCode(code: string | null): { prefix: string; number: number; suffix: string } | null {
  const m = /^([A-Za-z]+)(\d+(?:\.\d+)?)(.*)$/.exec((code ?? "").trim());
  return m ? { prefix: m[1]!.toUpperCase(), number: Number(m[2]), suffix: m[3]!.toUpperCase() } : null;
}

/**
 * Da coleção mais recente para a mais antiga pela numeração do Set (pedido do proprietário:
 * ME6, ME5.5, ME5.5CC, ME5, ME4, ME3, ME2.5, ME2, ME1). Na série, o número cresce com o
 * lançamento; o Set principal vem antes do seu subconjunto (ME5.5 antes de ME5.5CC). Mesmo
 * código: Set antes de Master Set. Sem código no padrão: no fim, por nome. A leitura usada não
 * traz a data de lançamento — a numeração é a aproximação, sem leitura nova.
 */
function compareRecentFirst(a: CompletionBar, b: CompletionBar, collator: Intl.Collator): number {
  const pa = parseSetCode(a.cardSetCode);
  const pb = parseSetCode(b.cardSetCode);
  if (pa && !pb) return -1;
  if (!pa && pb) return 1;
  if (pa && pb) {
    const byPrefix = collator.compare(pa.prefix, pb.prefix);
    if (byPrefix) return byPrefix;
    if (pa.number !== pb.number) return pb.number - pa.number;
    if (pa.suffix !== pb.suffix) return pa.suffix === "" ? -1 : pb.suffix === "" ? 1 : collator.compare(pa.suffix, pb.suffix);
  }
  const policyRank = (p: CompletionBar["policy"]) => (p === "STANDARD_SET" ? 0 : 1);
  return policyRank(a.policy) - policyRank(b.policy) || collator.compare(a.name, b.name);
}

export type CollectionsOverview = {
  /** Coleções próprias ativas (todas as modalidades). */
  active: number;
  /** Ativas com objetivo de Set padrão ou Master Set. */
  withObjective: number;
  /** Dessas, as já completas. */
  complete: number;
  /** Todas as coleções com objetivo (Set/Master Set), do Set mais recente para o mais antigo. */
  completion: CompletionBar[];
  /** A incompleta mais perto da completude (maior percentual); `null` sem incompletas. */
  closestId: string | null;
  /** Coleções Pokédex próprias ativas (bloco Pokédex). */
  pokedex: CollectionInput[];
};

/**
 * Completude de cada coleção própria e ativa com objetivo (Set padrão ou Master Set), para o
 * gráfico de barras da Visão geral (DASH-V1-03, pedido do proprietário; substitui "Mais perto do
 * objetivo", que ordenava pelo número de faltantes — proposta 7.2).
 *  - Ordem das barras (pedido do proprietário): do Set mais recente para o mais antigo, pela
 *    numeração do código (`compareRecentFirst`).
 *  - Destaque: a INCOMPLETA mais próxima da completude = maior percentual; empate → menos
 *    faltantes → nome. Coleções completas não concorrem ao destaque (já chegaram).
 *  - Pokédex e coleções livres ficam fora (a Pokédex tem indicador próprio; a livre não tem objetivo).
 */
export function collectionsOverview(items: readonly CollectionInput[]): CollectionsOverview {
  const active = items.filter((c) => c.lifecycleStatus === "ACTIVE");
  const objective = active.filter((c) => OBJECTIVE_POLICIES.has(c.completionPolicy) && c.totalPositions > 0);
  const collator = new Intl.Collator("pt-BR", { sensitivity: "base", numeric: true });
  const codeCount = new Map<string, number>();
  for (const c of objective) {
    const code = (c.cardSetCode ?? "").toUpperCase();
    if (code) codeCount.set(code, (codeCount.get(code) ?? 0) + 1);
  }
  const completion: CompletionBar[] = objective
    .map((c) => {
      const policy = c.completionPolicy as CompletionBar["policy"];
      const code = c.cardSetCode ? c.cardSetCode.toUpperCase() : null;
      const satisfied = Math.min(c.satisfiedPositions, c.totalPositions);
      const label = code ? ((codeCount.get(code) ?? 0) > 1 && policy === "MASTER_SET" ? `${code} M` : code) : c.name.slice(0, 6);
      return {
        id: c.id,
        name: c.name,
        policy,
        cardSetCode: c.cardSetCode,
        label,
        satisfied,
        total: c.totalPositions,
        missing: c.isComplete ? 0 : c.totalPositions - satisfied,
        ratio: c.isComplete ? 1 : satisfied / c.totalPositions,
      };
    })
    .sort((a, b) => compareRecentFirst(a, b, collator));
  const closest = completion
    .filter((c) => c.missing > 0)
    .sort((a, b) => b.ratio - a.ratio || a.missing - b.missing || collator.compare(a.name, b.name))[0];
  return {
    active: active.length,
    withObjective: objective.length,
    complete: objective.filter((c) => c.isComplete || c.satisfiedPositions >= c.totalPositions).length,
    completion,
    closestId: closest?.id ?? null,
    pokedex: active.filter((c) => c.completionPolicy === POKEDEX_POLICY),
  };
}

// ---------------------------------------------------------------------------
// Texto
// ---------------------------------------------------------------------------

const COUNT = new Intl.NumberFormat("pt-BR");
const ONE_DECIMAL = new Intl.NumberFormat("pt-BR", { minimumFractionDigits: 1, maximumFractionDigits: 1 });

export function count(n: number): string {
  return COUNT.format(n);
}

export function plural(n: number, one: string, many: string): string {
  return `${count(n)} ${n === 1 ? one : many}`;
}

/** Percentual com uma casa TRUNCADA: nunca "100,0%" sem estar completo, nunca arredonda para cima. */
export function progressPercent(done: number, total: number): string {
  if (total <= 0) return "—";
  if (done >= total) return "100%";
  const tenths = Math.floor((done / total) * 1000 + 1e-9);
  return `${ONE_DECIMAL.format(tenths / 10)}%`;
}

/** Largura (0–100) da barra de progresso, exata. */
export function progressWidth(done: number, total: number): number {
  if (total <= 0) return 0;
  return Math.max(0, Math.min(100, (done / total) * 100));
}

export function policyLabel(policy: CompletionBar["policy"]): string {
  return policy === "MASTER_SET" ? "Master Set" : "Set";
}

/** "Faltam 4 cartas" — posições do objetivo ainda não satisfeitas. */
export function missingText(missing: number): string {
  return missing === 1 ? "Falta 1 carta" : `Faltam ${count(missing)} cartas`;
}

/** Saudação pelo horário de Brasília (o produto é pt-BR e o servidor pode estar em outro fuso). */
export function greeting(at: Date): string {
  const hour = Number(new Intl.DateTimeFormat("pt-BR", { hour: "numeric", hourCycle: "h23", timeZone: "America/Sao_Paulo" }).format(at));
  if (hour >= 5 && hour < 12) return "Bom dia";
  if (hour >= 12 && hour < 18) return "Boa tarde";
  return "Boa noite";
}

/** "quarta-feira, 3 de dezembro" — data do dia, em Brasília. */
export function todayText(at: Date): string {
  return new Intl.DateTimeFormat("pt-BR", { weekday: "long", day: "numeric", month: "long", timeZone: "America/Sao_Paulo" }).format(at);
}

/** Primeiro nome para a saudação; sem nome → saudação sem vocativo. */
export function firstName(displayName: string | null | undefined, username: string | null | undefined): string | null {
  const source = (displayName ?? "").trim() || (username ?? "").trim();
  if (!source) return null;
  return source.split(/\s+/)[0] ?? null;
}

/** "R$ 12.345,67" → { main: "R$ 12.345", cents: ",67" } — os centavos ficam atenuados no número herói. */
export function splitBrl(formatted: string): { main: string; cents: string } {
  const match = /^(.*?)(,\d{2})$/.exec(formatted);
  return match ? { main: match[1]!, cents: match[2]! } : { main: formatted, cents: "" };
}
