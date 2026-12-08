"use client";

// Peças compartilhadas da gestão de troca (CI-02B-2 painel "Preparar"; CI-02B-4a página "Disponíveis para troca"):
// seletor de filtro com o destaque dourado do MMKYU, chips de condição e o envio em lotes de até 500 pela ação
// canônica da 5419 (set_my_trade_classification), com o estado REAL de cada lote. Extraídas de trade-panel.tsx sem
// mudança de comportamento.

import { Check, ChevronDown } from "lucide-react";
import { useEffect, useId, useMemo, useRef, useState } from "react";
import { applyTradeBatch } from "@/app/colecoes/acervo/trade-actions";
import { cardConditionLabel } from "@/lib/colecoes/card-condition";
import type { BatchState, TradeAction } from "@/lib/troca/trade";
import { cn } from "@/lib/utils";

/** Envia os ids em lotes de até 500, um de cada vez, e registra o estado REAL de cada lote. */
export async function runBatches(
  batches: string[][],
  action: TradeAction,
  onState: (states: BatchState[]) => void,
): Promise<BatchState[]> {
  const states: BatchState[] = batches.map(() => ({ status: "pending" }));
  onState([...states]);
  for (let i = 0; i < batches.length; i++) {
    states[i] = { status: "running" };
    onState([...states]);
    let result: Awaited<ReturnType<typeof applyTradeBatch>>;
    try {
      result = await applyTradeBatch(batches[i]!, action);
    } catch {
      result = { ok: false, code: "UNAVAILABLE" };
    }
    states[i] = result.ok ? { status: "done", counts: result.counts } : { status: "failed", code: result.code };
    onState([...states]);
    // Erros que valem para todos os lotes (sessão, idade): para aqui; o resto fica pendente para nova tentativa.
    if (!result.ok && (result.code === "NOT_AUTHENTICATED" || result.code === "AGE_RESTRICTED")) break;
  }
  return states;
}

/**
 * Seletor dos filtros (Set, idioma, raridade) com o destaque dourado do MMKYU (o `<select>` nativo pinta a opção com a cor do sistema).
 * Mesmo padrão de combobox + listbox do filtro do histórico do fichário: setas, Home/End, Enter/Espaço, Esc, Tab e
 * letra inicial; foco visível; alvo de 44 px no celular. Local ao painel — não é um componente de sistema.
 */
export function FilterPicker({
  label,
  listLabel,
  value,
  onChange,
  options,
  placeholder,
  shortPlaceholder,
  align = "start",
  disabled,
  className,
}: {
  label: string;
  listLabel: string;
  value: string;
  onChange: (v: string) => void;
  options: Array<{ value: string; label: string }>;
  placeholder: string;
  /** Texto do botão fechado quando nada está escolhido e a coluna é estreita (a lista mostra `placeholder`). */
  shortPlaceholder?: string;
  /** Lado em que a lista aberta se alinha; "end" para colunas da direita não saírem do painel. */
  align?: "start" | "end";
  disabled?: boolean;
  className?: string;
}) {
  const id = useId();
  const listId = `${id}-list`;
  const all = useMemo(() => [{ value: "", label: placeholder }, ...options], [options, placeholder]);
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(0);
  const rootRef = useRef<HTMLDivElement>(null);
  const current = all.find((o) => o.value === value) ?? all[0]!;

  useEffect(() => {
    if (!open) return;
    const close = (e: PointerEvent) => {
      if (!rootRef.current?.contains(e.target as Node)) setOpen(false);
    };
    document.addEventListener("pointerdown", close);
    return () => document.removeEventListener("pointerdown", close);
  }, [open]);

  useEffect(() => {
    if (open) document.getElementById(`${id}-opt-${active}`)?.scrollIntoView({ block: "nearest" });
  }, [open, active, id]);

  const openMenu = () => {
    setActive(Math.max(0, all.findIndex((o) => o.value === value)));
    setOpen(true);
  };
  const choose = (i: number) => {
    onChange(all[i]!.value);
    setOpen(false);
  };

  const onKeyDown = (e: React.KeyboardEvent<HTMLButtonElement>) => {
    switch (e.key) {
      case "ArrowDown":
        e.preventDefault();
        if (!open) openMenu();
        else setActive((a) => Math.min(a + 1, all.length - 1));
        return;
      case "ArrowUp":
        e.preventDefault();
        if (!open) openMenu();
        else setActive((a) => Math.max(a - 1, 0));
        return;
      case "Home":
        if (open) {
          e.preventDefault();
          setActive(0);
        }
        return;
      case "End":
        if (open) {
          e.preventDefault();
          setActive(all.length - 1);
        }
        return;
      case "Enter":
      case " ":
        e.preventDefault();
        if (open) choose(active);
        else openMenu();
        return;
      case "Escape":
        if (open) {
          // Esc fecha só a lista, não o painel.
          e.preventDefault();
          e.stopPropagation();
          setOpen(false);
        }
        return;
      case "Tab":
        setOpen(false);
        return;
      default:
        if (open && e.key.length === 1) {
          const k = e.key.toLocaleLowerCase("pt-BR");
          const next = all.findIndex((o, i) => i > active && o.label.toLocaleLowerCase("pt-BR").startsWith(k));
          const wrap = next >= 0 ? next : all.findIndex((o) => o.label.toLocaleLowerCase("pt-BR").startsWith(k));
          if (wrap >= 0) setActive(wrap);
        }
    }
  };

  return (
    <div ref={rootRef} className={cn("relative", className)}>
      <button
        type="button"
        role="combobox"
        aria-haspopup="listbox"
        aria-expanded={open}
        aria-controls={listId}
        aria-label={`${label}: ${current.label}`}
        title={current.label}
        aria-activedescendant={open ? `${id}-opt-${active}` : undefined}
        disabled={disabled}
        onClick={() => (open ? setOpen(false) : openMenu())}
        onKeyDown={onKeyDown}
        className="flex h-11 w-full items-center justify-between gap-2 rounded-control border border-control-border bg-control-surface px-3 text-left text-base shadow-subtle transition-colors focus-visible:border-primary focus-visible:outline-none focus-visible:ring-[3px] focus-visible:ring-primary/15 disabled:cursor-not-allowed disabled:opacity-50 md:h-9 md:text-sm"
      >
        <span className={cn("truncate", value === "" && "text-muted-foreground")}>{value === "" && shortPlaceholder ? shortPlaceholder : current.label}</span>
        <ChevronDown className={cn("h-4 w-4 shrink-0 opacity-70 transition-transform motion-reduce:transition-none", open && "rotate-180")} aria-hidden="true" />
      </button>
      {open ? (
        <ul
          id={listId}
          role="listbox"
          aria-label={listLabel}
          tabIndex={-1}
          className={cn(
            // Ao menos a largura do botão; cresce até caber o nome inteiro (sem sair do painel) e quebra linha se preciso.
            "absolute top-[calc(100%+0.25rem)] z-20 max-h-64 w-max min-w-full max-w-[min(20rem,calc(100vw-3rem))] overflow-y-auto rounded-lg border border-border bg-surface p-1 shadow-panel",
            align === "end" ? "right-0" : "left-0",
          )}
        >
          {all.map((o, i) => {
            const selected = o.value === value;
            return (
              <li
                key={o.value || "all"}
                id={`${id}-opt-${i}`}
                role="option"
                aria-selected={selected}
                onPointerEnter={() => setActive(i)}
                onPointerDown={(e) => e.preventDefault()}
                onClick={() => choose(i)}
                className={cn(
                  "flex min-h-11 cursor-pointer items-center justify-between gap-2 rounded-md px-2.5 text-sm md:min-h-8",
                  i === active && "bg-primary/15 text-foreground",
                  selected ? "font-medium text-primary-ink" : "text-foreground",
                )}
              >
                <span className="min-w-0 break-words py-1.5 md:py-1">{o.label}</span>
                {selected ? <Check className="h-3.5 w-3.5 shrink-0 text-primary" aria-hidden="true" /> : null}
              </li>
            );
          })}
        </ul>
      ) : null}
    </div>
  );
}

/** Condições do exemplar, várias de uma vez (botões de alternância). Nenhuma escolhida = todas. */
export function ConditionChips({ options, value, onChange, dense = false }: { options: string[]; value: string[]; onChange: (v: string[]) => void; dense?: boolean }) {
  if (options.length === 0) return null;
  return (
    <div role="group" aria-label="Filtrar por condição do exemplar" className={cn("flex flex-wrap items-center", dense ? "gap-1" : "gap-1.5")}>
      <span className="mr-1 text-xs text-muted-foreground">Condição</span>
      {options.map((code) => {
        const on = value.includes(code);
        const label = cardConditionLabel(code);
        return (
          <button
            key={code}
            type="button"
            aria-pressed={on}
            title={label?.name ?? code}
            onClick={() => onChange(on ? value.filter((c) => c !== code) : [...value, code])}
            className={cn(
              "rounded-full border px-3 text-xs font-medium transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring",
              // dense: 36 px visíveis no celular, mas área de toque de 44 px (pseudo-elemento), sem crescer a linha.
              dense ? "relative min-h-9 before:absolute before:inset-x-0 before:-inset-y-1 before:content-[''] md:min-h-7 md:before:hidden" : "min-h-11 md:min-h-8",
              on ? "border-primary bg-primary/15 text-primary-ink" : "border-border text-muted-foreground hover:border-primary/50 hover:text-foreground",
            )}
          >
            {label?.short ?? code}
          </button>
        );
      })}
      {value.length > 0 ? (
        <button type="button" className="ml-1 text-xs font-medium text-primary-ink underline-offset-4 hover:underline" onClick={() => onChange([])}>
          Todas
        </button>
      ) : null}
    </div>
  );
}
