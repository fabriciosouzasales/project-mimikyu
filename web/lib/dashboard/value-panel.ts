/**
 * Dashboard do Colecionador — DASH-V1-07A: painel Valor ("Patrimônio explicado"). Regras puras,
 * sem banco e sem rede (`node --experimental-strip-types --test lib/dashboard/value-panel.test.ts`).
 *
 * Nenhuma métrica monetária nova: tudo sai da MESMA leitura homologada da Visão geral
 * (`value-showcase.ts`: 5160 + 5159 + 3989 → `buildSetInventoryReport` → R1-C), em centavos.
 *  - unidade de classificação = ITEM: grupo Card Variant + idioma (uma linha do inventário), a mesma
 *    do Top 10 (R1-F) e do Meu acervo — cada exemplar físico pertence a exatamente um item;
 *  - contribuição de um item = referência NM unitária × exemplares do item (já calculada no inventário);
 *  - participações sempre sobre o VALOR COTADO (exemplares sem cotação ficam fora, nunca valem zero)
 *    e exibidas com `valueShareText` (a mesma formatação do R1-C e da Visão geral);
 *  - datas: a fonte grava preço só quando ele MUDA (P14.3) — a data disponível é a da última
 *    alteração registrada, não a da última verificação; nada aqui classifica preço como "antigo".
 */
import type { SetInventoryLine, SetInventoryReport } from "../reports/acervo-set-inventory.ts";
import type { AcervoValueReport } from "../reports/acervo-value.ts";

const cents = (brl: number) => Math.round(brl * 100);

/** Um item cotado (grupo variante + idioma) com a sua contribuição ao valor cotado. */
export type ValueItem = {
  cardVariantId: string;
  languageCode: string;
  languageName: string | null;
  cardName: string;
  cardSetCode: string;
  cardSetName: string;
  collectorNumber: string | null;
  collectorTotal: number | null;
  variantLabel: string | null;
  isDefaultVariant: boolean;
  imagePath: string | null;
  copies: number;
  unitBrl: number;
  contributionBrl: number;
  /** Participação no valor cotado (0–1). */
  share: number;
  generalCardPrice: boolean;
};

function pricedItems(inventory: Pick<SetInventoryReport, "sets" | "totalBrl">): { items: ValueItem[]; totalCents: number } {
  const totalCents = inventory.totalBrl === null ? 0 : cents(inventory.totalBrl);
  const items: ValueItem[] = [];
  for (const set of inventory.sets) {
    for (const line of set.lines as readonly SetInventoryLine[]) {
      if (line.unitBrl === null || line.totalBrl === null) continue;
      items.push({
        cardVariantId: line.cardVariantId,
        languageCode: line.languageCode,
        languageName: line.languageName ?? null,
        cardName: line.cardName,
        cardSetCode: line.cardSetCode,
        cardSetName: line.cardSetName,
        collectorNumber: line.collectorNumber,
        collectorTotal: line.collectorTotal,
        variantLabel: line.isDefaultVariant ? null : line.variantLabel,
        isDefaultVariant: line.isDefaultVariant,
        imagePath: line.imagePath ?? null,
        copies: line.copies,
        unitBrl: line.unitBrl,
        contributionBrl: line.totalBrl,
        share: totalCents > 0 ? cents(line.totalBrl) / totalCents : 0,
        generalCardPrice: line.priceBasis === "CARD_FALLBACK",
      });
    }
  }
  return { items, totalCents };
}

/** Desempate determinístico: Set, número, variante, idioma. */
function tiebreak(a: ValueItem, b: ValueItem): number {
  return (
    a.cardSetCode.localeCompare(b.cardSetCode) ||
    (a.collectorNumber ?? "").localeCompare(b.collectorNumber ?? "", "pt-BR", { numeric: true }) ||
    a.cardVariantId.localeCompare(b.cardVariantId) ||
    a.languageCode.localeCompare(b.languageCode)
  );
}

/**
 * Q-V1 — ranking por CONTRIBUIÇÃO (unitário × exemplares), não por preço unitário (o critério do
 * R1-F/Visão geral). Desempate: maior unitário, depois identidade.
 */
export function contributionRanking(inventory: Pick<SetInventoryReport, "sets" | "totalBrl">, limit = 8): ValueItem[] {
  const { items } = pricedItems(inventory);
  return items
    .sort((a, b) => cents(b.contributionBrl) - cents(a.contributionBrl) || cents(b.unitBrl) - cents(a.unitBrl) || tiebreak(a, b))
    .slice(0, limit);
}

/**
 * Ranking das "Cartas em destaque" por PREÇO POR EXEMPLAR (decisão do proprietário, 2026-12-04 —
 * substitui o critério Q-V1 por contribuição nesse bloco). Desempate: maior contribuição, identidade.
 */
export function unitRanking(inventory: Pick<SetInventoryReport, "sets" | "totalBrl">, limit = 10): ValueItem[] {
  const { items } = pricedItems(inventory);
  return items.sort((a, b) => cents(b.unitBrl) - cents(a.unitBrl) || cents(b.contributionBrl) - cents(a.contributionBrl) || tiebreak(a, b)).slice(0, limit);
}

/** Destaque distinto: o item de maior referência unitária (desempate: maior contribuição). */
export function highestUnit(inventory: Pick<SetInventoryReport, "sets" | "totalBrl">): ValueItem | null {
  const { items } = pricedItems(inventory);
  return items.sort((a, b) => cents(b.unitBrl) - cents(a.unitBrl) || cents(b.contributionBrl) - cents(a.contributionBrl) || tiebreak(a, b))[0] ?? null;
}

export type Concentration = {
  /** Itens cotados (grupos variante + idioma) — a população da curva. */
  items: number;
  top10Share: number;
  top50Share: number;
  /** Menor número de itens que soma metade do valor cotado. */
  halfCount: number;
  /** Pontos da curva acumulada: x = fração dos itens (0–1), y = fração do valor (0–1). */
  curve: { x: number; y: number }[];
};

/**
 * Concentração do valor cotado por ITEM (curva de Pareto). Centavos exatos; a curva tem no máximo
 * `points` pontos (sempre inclui o início e o fim).
 */
export function valueConcentration(inventory: Pick<SetInventoryReport, "sets" | "totalBrl">, points = 48): Concentration | null {
  const { items, totalCents } = pricedItems(inventory);
  if (items.length === 0 || totalCents <= 0) return null;
  const sorted = items.map((i) => cents(i.contributionBrl)).sort((a, b) => b - a);
  const n = sorted.length;
  const prefix: number[] = [];
  let acc = 0;
  for (const c of sorted) {
    acc += c;
    prefix.push(acc);
  }
  const shareAt = (k: number) => (k <= 0 ? 0 : prefix[Math.min(k, n) - 1]! / totalCents);
  let halfCount = n;
  for (let i = 0; i < n; i += 1) {
    if (prefix[i]! * 2 >= totalCents) {
      halfCount = i + 1;
      break;
    }
  }
  const step = Math.max(1, Math.ceil(n / points));
  const curve: { x: number; y: number }[] = [{ x: 0, y: 0 }];
  for (let k = step; k < n; k += step) curve.push({ x: k / n, y: shareAt(k) });
  curve.push({ x: 1, y: 1 });
  return { items: n, top10Share: shareAt(10), top50Share: shareAt(50), halfCount, curve };
}

/** Uma linha de "Onde está o valor": participação no valor cotado × participação nos exemplares. */
export type SetValueRow = {
  code: string;
  name: string;
  valueBrl: number;
  /** Participação no valor cotado (0–1). */
  valueShare: number;
  copies: number;
  /** Participação nos exemplares do acervo (0–1) — todos os exemplares, cotados ou não. */
  copiesShare: number;
};

/** Sets com valor, na ordem de valor do R1-C; `unpricedSets` = Sets sem nenhum exemplar cotado. */
export function setValueVsCopies(report: Pick<AcervoValueReport, "sets" | "totalCopies">): { rows: SetValueRow[]; unpricedSets: number } {
  const rows: SetValueRow[] = [];
  let unpricedSets = 0;
  for (const s of report.sets) {
    if (s.valueBrl === null || s.share === null) {
      unpricedSets += 1;
      continue;
    }
    rows.push({ code: s.code, name: s.name, valueBrl: s.valueBrl, valueShare: s.share, copies: s.copies, copiesShare: report.totalCopies > 0 ? s.copies / report.totalCopies : 0 });
  }
  return { rows, unpricedSets };
}

const DATE = new Intl.DateTimeFormat("pt-BR", { day: "2-digit", month: "2-digit", year: "numeric", timeZone: "America/Sao_Paulo" });
const DATE_TIME = new Intl.DateTimeFormat("pt-BR", { day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit", timeZone: "America/Sao_Paulo" });

/** "04/12/2026" (Brasília). Data inválida → `null`. */
export function dateText(iso: string | null): string | null {
  if (!iso) return null;
  const t = Date.parse(iso);
  return Number.isNaN(t) ? null : DATE.format(t);
}

/** "04/12, 20:41" (Brasília) — instante em que a estimativa foi calculada nesta página. */
export function generatedText(at: Date): string {
  return DATE_TIME.format(at);
}

/**
 * Q-V7 — fatos temporais COMPROVÁVEIS: o intervalo das datas de última alteração registrada das
 * referências usadas (não é a idade da verificação) e o instante do cálculo. Nenhuma contagem de
 * "preços antigos" sai daqui.
 */
export function referenceDates(report: Pick<AcervoValueReport, "priceObservedMin" | "priceObservedMax">, at: Date): { changedFrom: string | null; changedTo: string | null; generated: string } {
  return { changedFrom: dateText(report.priceObservedMin), changedTo: dateText(report.priceObservedMax), generated: generatedText(at) };
}

// ---------------------------------------------------------------------------
// DASH-V1-07B — composição (treemap), faixas de preço (V09) e exposição ao preço geral (V10)
// ---------------------------------------------------------------------------

export type TreemapTile = {
  /** `null` = o ladrilho "Outros Card Sets". */
  code: string | null;
  name: string;
  valueBrl: number;
  /** Participação no valor cotado (0–1). */
  share: number;
  /** Participação nos exemplares do acervo (0–1). */
  copiesShare: number;
  /** Quantos Sets o ladrilho agrupa (1 para um Set). */
  sets: number;
  x: number;
  y: number;
  w: number;
  h: number;
};

/**
 * Treemap patrimonial compacto (V03): os Sets com participação ≥ `minShare` (no máximo `max`)
 * ganham ladrilho próprio; os demais viram UM ladrilho "Outros". Área = participação no valor cotado
 * (layout "squarified", coordenadas em % de um retângulo `aspect` = largura/altura). Sem área
 * fictícia: Σ áreas = 100% do valor cotado.
 */
export function valueTreemap(rows: readonly SetValueRow[], aspect = 2, max = 7, minShare = 0.03): TreemapTile[] {
  const main = rows.filter((r) => r.valueShare >= minShare).slice(0, max);
  const rest = rows.slice(main.length);
  const items: Omit<TreemapTile, "x" | "y" | "w" | "h">[] = main.map((r) => ({ code: r.code, name: r.name, valueBrl: r.valueBrl, share: r.valueShare, copiesShare: r.copiesShare, sets: 1 }));
  if (rest.length > 0) {
    const restCents = rest.reduce((s, r) => s + cents(r.valueBrl), 0);
    items.push({
      code: null,
      name: rest.length === 1 ? rest[0]!.name : `Outros ${rest.length} Card Sets`,
      valueBrl: restCents / 100,
      share: rest.reduce((s, r) => s + r.valueShare, 0),
      copiesShare: rest.reduce((s, r) => s + r.copiesShare, 0),
      sets: rest.length,
    });
  }
  const rects = squarify(items.map((i) => i.share), aspect);
  return items.map((item, i) => ({ ...item, ...rects[i]! }));
}

/** Squarified treemap (Bruls et al.) num retângulo aspect×1, devolvido em % (0–100). */
export function squarify(values: readonly number[], aspect = 2): { x: number; y: number; w: number; h: number }[] {
  const total = values.reduce((s, v) => s + Math.max(0, v), 0);
  const out = values.map(() => ({ x: 0, y: 0, w: 0, h: 0 }));
  if (total <= 0) return out;
  const W = aspect;
  const H = 1;
  const scaled = values.map((v, i) => ({ i, a: (Math.max(0, v) / total) * W * H }));
  let x = 0;
  let y = 0;
  let w = W;
  let h = H;
  const worst = (row: { a: number }[], side: number) => {
    const s = row.reduce((t, r) => t + r.a, 0);
    const mx = Math.max(...row.map((r) => r.a));
    const mn = Math.min(...row.map((r) => r.a));
    return Math.max((side * side * mx) / (s * s), (s * s) / (side * side * mn));
  };
  let queue = scaled.filter((s) => s.a > 0);
  while (queue.length > 0) {
    const side = Math.min(w, h);
    const row = [queue[0]!];
    let k = 1;
    while (k < queue.length && worst([...row, queue[k]!], side) <= worst(row, side)) {
      row.push(queue[k]!);
      k += 1;
    }
    queue = queue.slice(k);
    const sum = row.reduce((t, r) => t + r.a, 0);
    if (w >= h) {
      const rw = sum / h;
      let cy = y;
      for (const r of row) {
        const rh = r.a / rw;
        out[r.i] = { x: (x / W) * 100, y: (cy / H) * 100, w: (rw / W) * 100, h: (rh / H) * 100 };
        cy += rh;
      }
      x += rw;
      w -= rw;
    } else {
      const rh = sum / w;
      let cx = x;
      for (const r of row) {
        const rw = r.a / rh;
        out[r.i] = { x: (cx / W) * 100, y: (y / H) * 100, w: (rw / W) * 100, h: (rh / H) * 100 };
        cx += rw;
      }
      y += rh;
      h -= rh;
    }
  }
  return out;
}

/** V05 + V06 — o valor cotado em três faixas de posição: Top 10, 11–50 e demais. */
export function concentrationBands(c: Concentration): { top10: number; next40: number; rest: number } {
  const top10 = c.top10Share;
  const next40 = Math.max(0, c.top50Share - c.top10Share);
  return { top10, next40, rest: Math.max(0, 1 - c.top50Share) };
}

/** V09 — faixas de referência por exemplar (centavos, intervalos "acima de … até …", sem lacuna nem sobreposição). */
export const PRICE_BANDS: readonly { id: string; label: string; upToCents: number | null }[] = [
  { id: "b1", label: "até R$ 1", upToCents: 100 },
  { id: "b5", label: "R$ 1–5", upToCents: 500 },
  { id: "b20", label: "R$ 5–20", upToCents: 2000 },
  { id: "b100", label: "R$ 20–100", upToCents: 10000 },
  { id: "bmax", label: "acima de R$ 100", upToCents: null },
];

export type PriceBand = { id: string; label: string; copies: number; valueBrl: number; copiesShare: number; valueShare: number };

/**
 * V09 — perfil de preço dos EXEMPLARES cotados: cada exemplar cai em exatamente uma faixa pela
 * referência por exemplar do seu item (unitário > 0; faixa = "acima do limite anterior até o
 * limite"). Σ exemplares das faixas = exemplares cotados; Σ valor = valor cotado. Sem preço fica
 * fora das faixas e é devolvido à parte (nunca vira R$ 0).
 */
export function priceBands(inventory: Pick<SetInventoryReport, "sets" | "totalBrl">): { bands: PriceBand[]; pricedCopies: number; unpricedCopies: number } | null {
  const { items, totalCents } = pricedItems(inventory);
  let unpricedCopies = 0;
  for (const set of inventory.sets) for (const line of set.lines) if (line.unitBrl === null) unpricedCopies += line.copies;
  if (items.length === 0 || totalCents <= 0) return null;
  const acc = PRICE_BANDS.map(() => ({ copies: 0, cents: 0 }));
  let pricedCopies = 0;
  for (const it of items) {
    const unit = cents(it.unitBrl);
    const idx = PRICE_BANDS.findIndex((b) => b.upToCents === null || unit <= b.upToCents);
    acc[idx]!.copies += it.copies;
    acc[idx]!.cents += cents(it.contributionBrl);
    pricedCopies += it.copies;
  }
  return {
    bands: PRICE_BANDS.map((b, i) => ({ id: b.id, label: b.label, copies: acc[i]!.copies, valueBrl: acc[i]!.cents / 100, copiesShare: pricedCopies > 0 ? acc[i]!.copies / pricedCopies : 0, valueShare: acc[i]!.cents / totalCents })),
    pricedCopies,
    unpricedCopies,
  };
}

/**
 * V10 — exposição MONETÁRIA ao preço geral da carta: Σ valor dos itens com base `CARD_FALLBACK`
 * ÷ valor cotado. Denominador monetário só com cotados; os sem preço seguem contados à parte.
 * A base vem da própria referência aplicada (3983/3989 `price_basis`) — nenhuma estimativa.
 */
export function fallbackExposure(inventory: Pick<SetInventoryReport, "sets" | "totalBrl">): {
  variantBrl: number;
  fallbackBrl: number;
  fallbackShare: number;
  variantCopies: number;
  fallbackCopies: number;
} | null {
  const { items, totalCents } = pricedItems(inventory);
  if (items.length === 0 || totalCents <= 0) return null;
  let fb = 0;
  let fbCopies = 0;
  let vCopies = 0;
  for (const it of items) {
    if (it.generalCardPrice) {
      fb += cents(it.contributionBrl);
      fbCopies += it.copies;
    } else vCopies += it.copies;
  }
  return { variantBrl: (totalCents - fb) / 100, fallbackBrl: fb / 100, fallbackShare: fb / totalCents, variantCopies: vCopies, fallbackCopies: fbCopies };
}
