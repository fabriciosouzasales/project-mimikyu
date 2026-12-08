"use client";

import { useEffect, useRef, useState, useTransition } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { Loader2, Search, SlidersHorizontal, X } from "lucide-react";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { formatCount } from "@/lib/colecoes/acervo";
import { cardConditionLabel } from "@/lib/colecoes/card-condition";
import {
  type TradeFacetOption,
  type TradeFacets,
  type TradeGroupFilters,
  NO_TRADE_GROUP_FILTERS,
  TRADE_SEARCH_MAX,
  activeTradeSelectCount,
  tradeGroupsHref,
} from "@/lib/troca/groups";
import { tradeLanguageLabel } from "@/lib/troca/trade";
import { cn } from "@/lib/utils";
import { ConditionChips, FilterPicker } from "./trade-controls";

const DEBOUNCE_MS = 300;

/**
 * Busca e filtros das páginas de gestão de troca — a mesma barra da Lista de desejos e do Meu acervo (mesmas
 * classes e comportamento: estado na URL, busca com debounce de 300 ms, filtros na hora via `router.replace` em
 * `useTransition`, "Filtros" recolhe no celular). Os seletores usam o destaque dourado do painel de troca; condição
 * em chips de seleção múltipla. Só mudam o que se vê — nunca a classificação nem a seleção de outra página.
 * Mudar qualquer critério volta para a página 1.
 */
export function TradeToolbar({ path, filters, facets }: { path: string; filters: TradeGroupFilters; facets: TradeFacets }) {
  const router = useRouter();
  const [query, setQuery] = useState(filters.query ?? "");
  const [filtersOpen, setFiltersOpen] = useState(false);
  const [isPending, startTransition] = useTransition();
  const lastQuery = useRef(filters.query ?? "");
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);

  useEffect(() => {
    const next = filters.query ?? "";
    if (next !== lastQuery.current) {
      lastQuery.current = next;
      setQuery(next);
    }
  }, [filters.query]);

  useEffect(
    () => () => {
      if (timer.current) clearTimeout(timer.current);
    },
    [],
  );

  function go(next: Partial<TradeGroupFilters>) {
    startTransition(() => {
      router.replace(tradeGroupsHref(path, { ...filters, ...next }), { scroll: false });
    });
  }

  function submitQuery(raw: string) {
    const trimmed = raw.trim().slice(0, TRADE_SEARCH_MAX);
    if (trimmed === lastQuery.current) return;
    lastQuery.current = trimmed;
    go({ query: trimmed || null });
  }

  const withCount = (list: TradeFacetOption[]) => list.map((o) => ({ value: o.value, label: `${o.label} (${formatCount(o.count)})` }));
  // Valor da URL que não está mais entre as opções (a lista mudou): continua visível como "Filtro atual".
  const keep = (list: TradeFacetOption[], value: string | null) =>
    value && !list.some((o) => o.value === value) ? [{ value, label: "Filtro atual" }, ...withCount(list)] : withCount(list);
  const selectCount = activeTradeSelectCount(filters);

  return (
    <form
      role="search"
      method="get"
      action={path}
      className={acervoStyles.toolbar}
      onSubmit={(event) => {
        event.preventDefault();
        if (timer.current) clearTimeout(timer.current);
        submitQuery(query);
      }}
    >
      <div className={acervoStyles.controls}>
        <div className={cn("relative", acervoStyles.search)}>
          <label htmlFor="troca-busca" className="sr-only">
            Buscar por nome, número ou Set
          </label>
          <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-control-muted-foreground" aria-hidden="true" />
          <Input
            id="troca-busca"
            name="q"
            type="search"
            inputMode="search"
            autoComplete="off"
            spellCheck={false}
            maxLength={TRADE_SEARCH_MAX}
            placeholder="Nome ou número (ex.: SWSH095)"
            value={query}
            onChange={(event) => {
              setQuery(event.target.value);
              if (timer.current) clearTimeout(timer.current);
              const value = event.target.value;
              timer.current = setTimeout(() => submitQuery(value), DEBOUNCE_MS);
            }}
            className="h-11 pl-9 pr-9 md:h-9 [&::-webkit-search-cancel-button]:hidden"
          />
          <div className="absolute right-1.5 top-1/2 flex -translate-y-1/2 items-center">
            {isPending ? (
              <Loader2 className="mr-1 h-4 w-4 animate-spin text-muted-foreground motion-reduce:animate-none" aria-hidden="true" />
            ) : query ? (
              <button
                type="button"
                onClick={() => {
                  setQuery("");
                  if (timer.current) clearTimeout(timer.current);
                  submitQuery("");
                }}
                className="flex h-7 w-7 items-center justify-center rounded-md text-muted-foreground transition-colors hover:bg-surface-muted hover:text-foreground focus-visible:outline-none focus-visible:ring-[3px] focus-visible:ring-primary/15"
                aria-label="Limpar busca"
              >
                <X className="h-4 w-4" aria-hidden="true" />
              </button>
            ) : null}
          </div>
        </div>

        <Button
          type="button"
          variant="outline"
          className={cn("h-11 md:h-9", acervoStyles.filtersButton)}
          aria-expanded={filtersOpen}
          aria-controls="troca-filtros"
          onClick={() => setFiltersOpen((open) => !open)}
        >
          <SlidersHorizontal className="h-4 w-4" aria-hidden="true" />
          Filtros{selectCount > 0 ? ` · ${selectCount}` : ""}
        </Button>

        <div id="troca-filtros" className={acervoStyles.filterGroup} data-open={filtersOpen}>
          <div>
            <FilterPicker
              label="Filtrar por Set"
              listLabel="Sets"
              value={filters.cardSetId ?? ""}
              onChange={(v) => go({ cardSetId: v || null })}
              options={keep(facets.cardSets, filters.cardSetId)}
              placeholder="Todos os Sets"
              shortPlaceholder="Set"
            />
          </div>
          <div>
            <FilterPicker
              label="Filtrar por raridade"
              listLabel="Raridades"
              value={filters.rarity ?? ""}
              onChange={(v) => go({ rarity: v || null })}
              options={keep(facets.rarities, filters.rarity)}
              placeholder="Todas as raridades"
              shortPlaceholder="Raridade"
            />
          </div>
          <div>
            <FilterPicker
              label="Filtrar por idioma"
              listLabel="Idiomas"
              value={filters.language ?? ""}
              onChange={(v) => go({ language: v || null })}
              options={keep(facets.languages, filters.language)}
              placeholder="Todos os idiomas"
              shortPlaceholder="Idioma"
              align="end"
            />
          </div>
        </div>

        <span className="sr-only" aria-live="polite">
          {isPending ? "Atualizando resultados…" : ""}
        </span>
      </div>
      {facets.conditions.length > 0 ? (
        <div className="mt-2.5">
          <ConditionChips
            options={facets.conditions.map((o) => o.value)}
            value={filters.conditions}
            onChange={(conditions) => go({ conditions: sortConditions(conditions) })}
            dense
          />
        </div>
      ) : null}
    </form>
  );
}

const ORDER = ["M", "NM", "LP", "MP", "HP", "DMG"];
const sortConditions = (codes: string[]) => [...codes].sort((a, b) => ORDER.indexOf(a) - ORDER.indexOf(b));

type Chip = { key: string; label: string; href: string };

/** Critérios ativos como chips removíveis + "Limpar filtros" (volta à página inteira). */
export function TradeFilterChips({ path, filters, facets }: { path: string; filters: TradeGroupFilters; facets: TradeFacets | null }) {
  const without = (patch: Partial<TradeGroupFilters>) => tradeGroupsHref(path, { ...filters, ...patch });
  const name = (list: TradeFacetOption[] | undefined, v: string) => list?.find((o) => o.value === v)?.label;
  const chips: Chip[] = [];
  if (filters.query) chips.push({ key: "q", label: `Busca: “${filters.query}”`, href: without({ query: null }) });
  if (filters.cardSetId) chips.push({ key: "set", label: `Set: ${name(facets?.cardSets, filters.cardSetId) ?? "selecionado"}`, href: without({ cardSetId: null }) });
  if (filters.rarity) chips.push({ key: "rar", label: `Raridade: ${name(facets?.rarities, filters.rarity) ?? filters.rarity}`, href: without({ rarity: null }) });
  if (filters.language) chips.push({ key: "lang", label: `Idioma: ${tradeLanguageLabel(filters.language)}`, href: without({ language: null }) });
  if (filters.conditions.length > 0) {
    chips.push({
      key: "cond",
      label: `Condição: ${filters.conditions.map((c) => cardConditionLabel(c)?.short ?? c).join(", ")}`,
      href: without({ conditions: [] }),
    });
  }
  if (chips.length === 0) return null;
  return (
    <div className={acervoStyles.chips}>
      {chips.map((chip) => (
        <span key={chip.key} className={acervoStyles.chip}>
          {chip.label}
          <Link href={chip.href} scroll={false} className={acervoStyles.chipRemove} aria-label={`Remover filtro ${chip.label}`}>
            <X className="h-3 w-3" aria-hidden="true" />
          </Link>
        </span>
      ))}
      <Link href={tradeGroupsHref(path, NO_TRADE_GROUP_FILTERS)} scroll={false} className={acervoStyles.chipClear}>
        Limpar filtros
      </Link>
    </div>
  );
}
