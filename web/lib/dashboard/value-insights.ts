/**
 * Dashboard do Colecionador — DASH-V1-03: projeções visuais do painel patrimonial da Visão geral.
 * Regras puras, sem banco e sem rede (`node --experimental-strip-types --test`).
 *
 * Nada aqui é métrica nova: tudo sai dos relatórios homologados que o Dashboard já lê numa única
 * leitura (`value-showcase.ts`):
 *  - cobertura por base de preço = R1-C (`pricedCopies`, `fallbackCopies`, `unpricedCopies`);
 *  - valor por Card Set = R1-C (`sets`, já ordenados por valor; participação em centavos);
 * Este módulo só agrupa para desenhar (segmentos, "outros") e formata com as funções dos relatórios
 * (`valueShareText`, participação truncada; nunca "100%" sem ser o total).
 */
import type { AcervoValueReport, AcervoValueSetRow } from "../reports/acervo-value.ts";

const cents = (brl: number) => Math.round(brl * 100);

// ---------------------------------------------------------------------------
// Cobertura de preços por base (R1-C)
// ---------------------------------------------------------------------------

export type CoverageSegment = { id: "variant" | "fallback" | "unpriced"; label: string; copies: number; share: number };

/**
 * Exemplares por base de preço: referência da própria variante, preço geral da carta (fallback) e
 * sem cotação (fora da soma). Os três somam o total do acervo; segmento vazio não aparece.
 */
export function coverageSegments(report: Pick<AcervoValueReport, "totalCopies" | "pricedCopies" | "fallbackCopies" | "unpricedCopies">): CoverageSegment[] {
  const total = report.totalCopies;
  if (total <= 0) return [];
  const variant = Math.max(0, report.pricedCopies - report.fallbackCopies);
  const raw: Omit<CoverageSegment, "share">[] = [
    { id: "variant", label: "Preço da variante", copies: variant },
    { id: "fallback", label: "Preço geral da carta", copies: report.fallbackCopies },
    { id: "unpriced", label: "Sem cotação", copies: report.unpricedCopies },
  ];
  return raw.filter((s) => s.copies > 0).map((s) => ({ ...s, share: s.copies / total }));
}

// ---------------------------------------------------------------------------
// Valor por Card Set (R1-C) — composição e ranking
// ---------------------------------------------------------------------------

export type SetShare = Pick<AcervoValueSetRow, "code" | "name" | "copies"> & { valueBrl: number; share: number };

export type SetComposition = {
  /** Os maiores Card Sets por valor, na ordem do relatório R1-C. */
  top: SetShare[];
  /** Demais Card Sets com valor (agrupados); `null` quando não há. */
  others: { count: number; valueBrl: number; share: number } | null;
  /** Card Sets sem nenhum exemplar cotado (fora da composição, nunca "R$ 0"). */
  unpricedSets: number;
};

/** A Visão geral mostra os 3 Card Sets mais valiosos (pedido do proprietário); os demais viram "outros". */
export const SET_COMPOSITION_LIMIT = 3;

export function setComposition(report: Pick<AcervoValueReport, "totalBrl" | "sets">, limit = SET_COMPOSITION_LIMIT): SetComposition {
  const totalCents = report.totalBrl === null ? 0 : cents(report.totalBrl);
  const priced = report.sets.filter((s): s is AcervoValueSetRow & { valueBrl: number } => s.valueBrl !== null && s.valueBrl > 0);
  const unpricedSets = report.sets.length - priced.length;
  if (totalCents <= 0 || priced.length === 0) return { top: [], others: null, unpricedSets };
  const top = priced.slice(0, limit).map((s) => ({ code: s.code, name: s.name, copies: s.copies, valueBrl: s.valueBrl, share: cents(s.valueBrl) / totalCents }));
  const rest = priced.slice(limit);
  const restCents = rest.reduce((sum, s) => sum + cents(s.valueBrl), 0);
  return {
    top,
    others: rest.length > 0 ? { count: rest.length, valueBrl: restCents / 100, share: restCents / totalCents } : null,
    unpricedSets,
  };
}
