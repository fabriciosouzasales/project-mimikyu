import { cache } from "react";
import { CARD_CONDITION_CODES, cardConditionLabel } from "@/lib/colecoes/card-condition";
import { toStorageLocation, toStorageSummary } from "@/lib/colecoes/storage-locations";
import { readRarityCatalog } from "@/lib/reports/distribution-queries";
import { readInventoryItems } from "@/lib/reports/acervo-set-inventory-queries";
import { createClient } from "@/lib/supabase/server";
import type { AcervoItemInput, InventorySummary, LocationInput, RarityCatalogEntry, StorageSummaryInput } from "./acervo-panel";

/**
 * Dashboard do Colecionador — DASH-V1-05: leituras do painel Acervo. **Nenhuma SQL nova**: só
 * contratos homologados, com a sessão do próprio usuário (`auth.uid()`/RLS no banco; nenhum
 * identificador vem do cliente; nada em cache compartilhado). `React.cache` evita repetir a mesma
 * leitura entre os blocos da mesma requisição. Falha → `null` só para o bloco que depende dela.
 */

/** 5160 + 5159 (todas as páginas, `SET_NUMBER`, sem filtro) — a leitura comum dos relatórios por Card Set. */
export const readAcervoInventory = cache(async (): Promise<{ summary: InventorySummary; items: AcervoItemInput[]; complete: boolean } | null> => {
  const startedAt = Date.now();
  try {
    const supabase = await createClient();
    const read = await readInventoryItems(supabase);
    if (read.status === "error") {
      console.error("[dashboard] acervo: itens", { stage: read.stage, code: read.code ?? "BAD_SHAPE", ms: Date.now() - startedAt });
      return null;
    }
    console.info(JSON.stringify({ scope: "dashboard.acervo.items", ms: Date.now() - startedAt, items: read.items.length, complete: read.complete }));
    return {
      summary: read.summary,
      complete: read.complete,
      items: read.items.map((it) => ({
        cardVariantId: it.cardVariantId,
        languageCode: it.languageCode,
        languageName: it.languageName ?? null,
        cardSetCode: it.cardSetCode,
        cardSetName: it.cardSetName,
        rarityCode: it.rarityCode ?? null,
        copies: it.copies,
      })),
    };
  } catch {
    return null;
  }
});

/**
 * Exemplares fora de coleção: 5159 com `p_without_collection` (o filtro "Sem coleção" do Meu
 * acervo), só a 1ª linha — `total_copies` vem agregado no banco. Sem linhas = zero fora de coleção.
 */
export const readWithoutCollection = cache(async (): Promise<number | null> => {
  try {
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("get_my_inventory_items", {
      p_search: null,
      p_card_set_code: null,
      p_language_code: null,
      p_collection_id: null,
      p_without_collection: true,
      p_sort: "SET_NUMBER",
      p_limit: 1,
      p_offset: 0,
    });
    if (error || !Array.isArray(data)) return null;
    if (data.length === 0) return 0;
    const v = Number((data[0] as Record<string, unknown>).total_copies);
    return Number.isInteger(v) && v >= 0 ? v : null;
  } catch {
    return null;
  }
});

/** 5219: locais do titular (com `card_count` agregado no banco) + resumo (total, com e sem local). */
export const readAcervoStorage = cache(async (): Promise<{ summary: StorageSummaryInput; locations: LocationInput[] } | null> => {
  try {
    const supabase = await createClient();
    const [locations, summary] = await Promise.all([supabase.rpc("get_my_storage_locations"), supabase.rpc("get_my_storage_summary")]);
    if (locations.error || !Array.isArray(locations.data) || summary.error) return null;
    const parsedSummary = toStorageSummary(Array.isArray(summary.data) ? (summary.data[0] as Record<string, unknown> | undefined) : undefined);
    if (!parsedSummary) return null;
    const parsed = (locations.data as Record<string, unknown>[]).map(toStorageLocation);
    if (parsed.some((l) => l === null)) return null;
    return {
      summary: parsedSummary,
      locations: parsed.map((l) => ({ id: l!.id, name: l!.name, kindCode: l!.kindCode, kindLabel: l!.kindLabel, cardCount: l!.cardCount })),
    };
  } catch {
    return null;
  }
});

/** 5355 — nomes e ordem das raridades; indisponível → `null` (o bloco não mostra códigos crus). */
export const readRarityNames = cache(async (): Promise<RarityCatalogEntry[] | null> => {
  try {
    const supabase = await createClient();
    const read = await readRarityCatalog(supabase);
    return read.status === "ok" ? read.entries.map((e) => ({ code: e.code, name: e.name, displayOrder: e.displayOrder })) : null;
  } catch {
    return null;
  }
});

/** Teto da leitura dos exemplares não-NM (só o código de condição). Acima: bloco parcial. */
const NON_NM_READ_MAX = 5000;

/**
 * Condição declarada dos exemplares sob a RLS `physical_card_select_own` (só o inventário do
 * titular), o mesmo caminho do resumo de condições do Meu acervo (V1-16 UX-C): (1) contagem dos NM
 * (`head`, sem linhas) e (2) só a coluna `condition_code` dos não-NM, com contagem exata. Nenhum id
 * de exemplar sai do banco. Código fora do vocabulário canônico → não entra em nenhuma faixa e a
 * soma deixa de fechar (bloco "parcial").
 */
export const readConditionCounts = cache(async (): Promise<{ code: string; short: string; name: string; copies: number }[] | null> => {
  const startedAt = Date.now();
  try {
    const supabase = await createClient();
    const [nm, others] = await Promise.all([
      supabase.from("physical_card").select("id", { count: "exact", head: true }).eq("condition_code", "NM"),
      supabase.from("physical_card").select("condition_code", { count: "exact" }).neq("condition_code", "NM").limit(NON_NM_READ_MAX),
    ]);
    if (nm.error || nm.count === null || others.error || !Array.isArray(others.data) || others.count === null || others.count > others.data.length) {
      console.error(JSON.stringify({ scope: "dashboard.acervo.condition", ms: Date.now() - startedAt, code: nm.error?.code ?? others.error?.code ?? "INCOMPLETE" }));
      return null;
    }
    const tally = new Map<string, number>([["NM", nm.count]]);
    for (const row of others.data as { condition_code: unknown }[]) {
      const code = typeof row.condition_code === "string" ? row.condition_code : "";
      tally.set(code, (tally.get(code) ?? 0) + 1);
    }
    return CARD_CONDITION_CODES.map((code) => {
      const label = cardConditionLabel(code)!;
      return { code, short: label.short, name: label.name, copies: tally.get(code) ?? 0 };
    });
  } catch {
    return null;
  }
});
