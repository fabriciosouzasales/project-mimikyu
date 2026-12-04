/**
 * Dashboard do Colecionador — DASH-V1-05: painel Acervo (cartas físicas do titular). Regras puras,
 * sem banco e sem rede: `node --experimental-strip-types --test lib/dashboard/acervo-panel.test.ts`.
 *
 * Unidades (nunca usadas como sinônimos):
 *  - exemplar = carta física (`physical_card`), a unidade principal de todas as contagens;
 *  - item = grupo variante + idioma (o "diferente" do Meu acervo, 5160 `distinct_items`);
 *  - variante = `card_variant` (normal, reverse…), independente do idioma.
 *
 * Fontes (todas homologadas, só leitura, sessão do titular): 5160 resumo; 5159 itens (todas as
 * páginas, a mesma leitura dos relatórios por Card Set); 5159 com `p_without_collection` (só o total
 * de exemplares fora de coleção — o filtro "Sem coleção" do Meu acervo); 5219 locais + resumo;
 * 5355 catálogo de raridades; contagens de `physical_card` por condição sob a RLS
 * `physical_card_select_own` (o mesmo caminho do resumo de condições do Meu acervo, V1-16 UX-C).
 * Toda soma é conferida com o resumo 5160; se não fechar, o bloco diz "parcial" (nunca ajusta).
 */
import { acervoShareText, shareTenths } from "../colecoes/storage-locations.ts";

export type AcervoItemInput = {
  cardVariantId: string;
  languageCode: string;
  languageName: string | null;
  cardSetCode: string;
  cardSetName: string;
  rarityCode: string | null;
  copies: number;
};

export type InventorySummary = { totalCopies: number; distinctItems: number; distinctSets: number; duplicateCopies: number };

/** Participação no acervo com uma casa ("14,2%", "<0,1%"); `null` quando vazio. */
export function share(part: number, total: number): string {
  return acervoShareText(part, total) ?? "0%";
}

/** Largura (0–100) de um segmento sobre o mesmo total (nunca desaparece se > 0). */
export function width(part: number, total: number): number {
  const t = shareTenths(part, total);
  return t === null ? 0 : Math.max(part > 0 ? 0.6 : 0, t / 10);
}

// ---------------------------------------------------------------------------
// Panorama
// ---------------------------------------------------------------------------

export type AcervoPanorama = {
  copies: number;
  items: number;
  variants: number;
  sets: number;
  languages: { code: string; name: string; copies: number }[];
  duplicates: number;
  /** A leitura dos itens fechou com o resumo 5160. */
  reconciled: boolean;
};

export function acervoPanorama(summary: InventorySummary, items: readonly AcervoItemInput[], itemsComplete: boolean): AcervoPanorama {
  const langs = new Map<string, { code: string; name: string; copies: number }>();
  for (const it of items) {
    const l = langs.get(it.languageCode) ?? { code: it.languageCode, name: it.languageName ?? it.languageCode, copies: 0 };
    l.copies += it.copies;
    langs.set(it.languageCode, l);
  }
  const sumCopies = items.reduce((a, it) => a + it.copies, 0);
  return {
    copies: summary.totalCopies,
    items: summary.distinctItems,
    variants: new Set(items.map((it) => it.cardVariantId)).size,
    sets: summary.distinctSets,
    languages: [...langs.values()].sort((a, b) => b.copies - a.copies || a.code.localeCompare(b.code)),
    duplicates: summary.duplicateCopies,
    reconciled: itemsComplete && sumCopies === summary.totalCopies && items.length === summary.distinctItems,
  };
}

// ---------------------------------------------------------------------------
// Utilização: possuir → em coleção / fora de coleção
// ---------------------------------------------------------------------------

export type AcervoUsage = { total: number; inCollections: number; outside: number };

/**
 * Exemplares em coleção = total − fora de coleção (5159 `p_without_collection`, o filtro "Sem
 * coleção" do Meu acervo). Um exemplar pertence a no máximo uma coleção (`collection_allocation`
 * UNIQUE por exemplar), então nenhuma referência é somada duas vezes. "Fora de coleção" não quer
 * dizer "disponível para um objetivo": isso depende da carta e da coleção (não afirmado aqui).
 */
export function acervoUsage(total: number, withoutCollection: number): AcervoUsage | null {
  if (withoutCollection < 0 || withoutCollection > total) return null;
  return { total, inCollections: total - withoutCollection, outside: withoutCollection };
}

// ---------------------------------------------------------------------------
// Composição: Card Set, raridade, repetições
// ---------------------------------------------------------------------------

export type SetShare = { code: string; name: string; copies: number; items: number; shareText: string };

export function setComposition(items: readonly AcervoItemInput[], total: number): SetShare[] {
  const by = new Map<string, SetShare>();
  for (const it of items) {
    const s = by.get(it.cardSetCode) ?? { code: it.cardSetCode, name: it.cardSetName, copies: 0, items: 0, shareText: "" };
    s.copies += it.copies;
    s.items += 1;
    by.set(it.cardSetCode, s);
  }
  return [...by.values()]
    .map((s) => ({ ...s, shareText: share(s.copies, total) }))
    .sort((a, b) => b.copies - a.copies || a.code.localeCompare(b.code));
}

/**
 * DASH-V1-05A — destaques por Card Set: os `limit` com mais exemplares e o restante agrupado (com o
 * número de Sets e os exemplares somados — nada omitido; a soma fecha com o total).
 */
export function topSets(sets: readonly SetShare[], total: number, limit = 5): { top: SetShare[]; others: { count: number; copies: number; shareText: string } | null } {
  const top = sets.slice(0, limit);
  const rest = sets.slice(limit);
  if (rest.length === 0) return { top, others: null };
  const copies = rest.reduce((a, x) => a + x.copies, 0);
  return { top, others: { count: rest.length, copies, shareText: share(copies, total) } };
}

export type RarityCatalogEntry = { code: string; name: string; displayOrder: number };

export type RarityBand = {
  key: string;
  label: string;
  copies: number;
  shareText: string;
  kind: "rarity" | "others" | "none" | "unknown";
};

/**
 * Raridade da CARTA, agrupada por `rarity_code` (nunca pelo nome); nomes da 5355. As `limit` com
 * mais exemplares aparecem; o resto vira "N outras" (somadas, nunca omitidas). Sem raridade e
 * código fora do catálogo ficam visíveis à parte. Catálogo indisponível → `null` (bloco não mostra
 * códigos crus como se fossem nomes).
 */
export function rarityComposition(items: readonly AcervoItemInput[], catalog: readonly RarityCatalogEntry[] | null, total: number, limit = 5): RarityBand[] | null {
  if (!catalog) return null;
  const names = new Map(catalog.map((c) => [c.code, c.name]));
  const by = new Map<string, number>();
  let none = 0;
  let unknown = 0;
  for (const it of items) {
    if (!it.rarityCode) none += it.copies;
    else if (!names.has(it.rarityCode)) unknown += it.copies;
    else by.set(it.rarityCode, (by.get(it.rarityCode) ?? 0) + it.copies);
  }
  const ranked = [...by.entries()].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
  // Códigos diferentes com o mesmo nome nunca se mesclam: presentes juntos, ganham o código
  // ("Comum · COMMON"), como na R1-H.
  const nameCount = new Map<string, number>();
  for (const [code] of ranked) nameCount.set(names.get(code)!, (nameCount.get(names.get(code)!) ?? 0) + 1);
  const label = (code: string) => ((nameCount.get(names.get(code)!) ?? 0) > 1 ? `${names.get(code)!} · ${code}` : names.get(code)!);
  const bands: RarityBand[] = ranked.slice(0, limit).map(([code, copies]) => ({ key: code, label: label(code), copies, shareText: share(copies, total), kind: "rarity" }));
  const rest = ranked.slice(limit);
  if (rest.length > 0) {
    const copies = rest.reduce((a, [, c]) => a + c, 0);
    bands.push({
      key: "others",
      label: rest.length === 1 ? label(rest[0]![0]) : `${rest.length} outras`,
      copies,
      shareText: share(copies, total),
      kind: "others",
    });
  }
  if (none > 0) bands.push({ key: "none", label: "Sem raridade", copies: none, shareText: share(none, total), kind: "none" });
  if (unknown > 0) bands.push({ key: "unknown", label: "Não identificada", copies: unknown, shareText: share(unknown, total), kind: "unknown" });
  return bands;
}

export type CopiesBucket = { key: string; label: string; items: number; copies: number; extra: number };

/**
 * Quantos exemplares cada item (variante + idioma) tem: 1, 2, 3, 4, 5 ou mais. `extra` = exemplares
 * além do primeiro (a mesma definição de "repetidas" do Meu acervo — Σ extra = 5160
 * `duplicate_copies`).
 */
export function copiesHistogram(items: readonly AcervoItemInput[]): CopiesBucket[] {
  const keys = ["1", "2", "3", "4", "5+"] as const;
  const buckets = new Map<string, CopiesBucket>(
    keys.map((k) => [k, { key: k, label: k === "1" ? "1 exemplar" : k === "5+" ? "5 ou mais" : `${k} exemplares`, items: 0, copies: 0, extra: 0 }]),
  );
  for (const it of items) {
    const k = it.copies >= 5 ? "5+" : String(it.copies);
    const b = buckets.get(k);
    if (!b) continue;
    b.items += 1;
    b.copies += it.copies;
    b.extra += it.copies - 1;
  }
  return keys.map((k) => buckets.get(k)!);
}

// ---------------------------------------------------------------------------
// Organização física
// ---------------------------------------------------------------------------

export type LocationInput = { id: string; name: string; kindCode: string | null; kindLabel: string | null; cardCount: number };
export type StorageSummaryInput = { totalCards: number; locatedCards: number; unlocatedCards: number; locationCount: number };

export type KindBand = { key: string; label: string; locations: number; copies: number; shareText: string };

export type AcervoOrganization = {
  located: number;
  unlocated: number;
  total: number;
  coverageText: string;
  locationCount: number;
  kinds: KindBand[];
  top: (LocationInput & { shareText: string })[];
  othersCount: number;
  othersCopies: number;
  /** Σ locais = com local e nº de locais = resumo (5219); senão a distribuição é parcial. */
  reconciled: boolean;
};

/**
 * Cobertura de localização e distribuição por tipo de local e pelos locais com mais exemplares.
 * Sem capacidade nem ocupação (não cadastradas): só exemplares por local. Locais vazios não somam.
 */
export function acervoOrganization(summary: StorageSummaryInput, locations: readonly LocationInput[], topN = 4): AcervoOrganization {
  const total = summary.totalCards;
  const kinds = new Map<string, KindBand>();
  for (const l of locations) {
    if (l.cardCount <= 0) continue;
    const key = l.kindCode ?? "none";
    const k = kinds.get(key) ?? { key, label: l.kindLabel ?? "Sem tipo", locations: 0, copies: 0, shareText: "" };
    k.locations += 1;
    k.copies += l.cardCount;
    kinds.set(key, k);
  }
  const ranked = [...locations].filter((l) => l.cardCount > 0).sort((a, b) => b.cardCount - a.cardCount || a.name.localeCompare(b.name, "pt-BR"));
  const top = ranked.slice(0, topN).map((l) => ({ ...l, shareText: share(l.cardCount, total) }));
  const rest = ranked.slice(topN);
  const sum = locations.reduce((a, l) => a + l.cardCount, 0);
  return {
    located: summary.locatedCards,
    unlocated: summary.unlocatedCards,
    total,
    coverageText: total > 0 ? share(summary.locatedCards, total) : "—",
    locationCount: summary.locationCount,
    kinds: [...kinds.values()].map((k) => ({ ...k, shareText: share(k.copies, total) })).sort((a, b) => b.copies - a.copies || a.label.localeCompare(b.label, "pt-BR")),
    top,
    othersCount: rest.length,
    othersCopies: rest.reduce((a, l) => a + l.cardCount, 0),
    reconciled: sum === summary.locatedCards && locations.length === summary.locationCount && summary.locatedCards + summary.unlocatedCards === total,
  };
}

// ---------------------------------------------------------------------------
// Conservação — tradução exibida entre parênteses (pedido do proprietário, DASH-V1-05A). Local ao
// Dashboard: o vocabulário canônico (`card-condition.ts`, V1-16) segue com o nome em inglês do
// mercado; promover estas traduções ao módulo canônico depende de decisão do proprietário.
// ---------------------------------------------------------------------------

export const CONDITION_PT: Readonly<Record<string, string>> = {
  M: "Perfeita",
  NM: "Praticamente nova",
  LP: "Levemente jogada",
  MP: "Moderadamente jogada",
  HP: "Muito jogada",
  DMG: "Danificada",
};

/** "Near Mint (Praticamente nova)"; código sem tradução → só o nome. */
export function conditionNameWithPt(code: string, name: string): string {
  const pt = CONDITION_PT[code];
  return pt ? `${name} (${pt})` : name;
}

// ---------------------------------------------------------------------------
// Conservação
// ---------------------------------------------------------------------------

export type ConditionBand = { code: string; short: string; name: string; copies: number; shareText: string };

/**
 * Condição DECLARADA de cada exemplar (padrão NM). Composição verdadeira do acervo: nada aqui é
 * perda, defeito ou recomendação. Contagens que não fecham com o total (código fora do vocabulário
 * ou leitura incompleta) → `reconciled: false` e o bloco mostra "parcial".
 */
export function conditionComposition(
  counts: readonly { code: string; short: string; name: string; copies: number }[],
  total: number,
): { bands: ConditionBand[]; reconciled: boolean } {
  const bands = counts.filter((c) => c.copies > 0).map((c) => ({ ...c, shareText: share(c.copies, total) }));
  return { bands, reconciled: counts.reduce((a, c) => a + c.copies, 0) === total };
}
