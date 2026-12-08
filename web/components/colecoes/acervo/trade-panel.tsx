"use client";

// CI-02B-2 — "Preparar cartas para troca": painel do Acervo (lateral no desktop, tela cheia no celular).
//
// Regras: a 5419 é a única fonte de elegibilidade, estratégias e contagens; a 5420 só identifica os exemplares.
// Nada é gravado sem confirmação expressa; desmarcar é local, "Não negociar" (proteção) é uma ação explícita do banco;
// cada lote de até 500 mostra as contagens EFETIVAS; falha parcial mostra o que foi confirmado e permite tentar de
// novo só os lotes pendentes. A descoberta da Rede continua fechada (o painel diz isso, não muda isso).

import * as DialogPrimitive from "@radix-ui/react-dialog";
import { AlertTriangle, ArrowLeftRight, Check, ChevronDown, Loader2, Lock, ShieldCheck, X } from "lucide-react";
import { type ReactNode, useCallback, useEffect, useId, useMemo, useRef, useState } from "react";
import {
  applyTradeBatch,
  dismissTradeRevocations,
  readTradeCandidates,
  readTradeClassified,
  readTradeDetails,
  readTradeOverview,
  readTradeRarities,
  readTradeRevocations,
} from "@/app/colecoes/acervo/trade-actions";
import { Button } from "@/components/ui/button";
import { InlineFeedback } from "@/components/ui/feedback";
import { Input } from "@/components/ui/input";
import capsuleStyles from "@/components/ui/action-capsule.module.css";
import { formatCollectorNumber, formatCount, pluralize } from "@/lib/colecoes/acervo";
import { cardConditionLabel } from "@/lib/colecoes/card-condition";
import { cn } from "@/lib/utils";
import {
  type BatchState,
  type CandidateRow,
  type CopyDetail,
  type CopyGroup,
  type RarityIndex,
  type RevocationRow,
  type RunSummary,
  type Selection,
  type TradeAction,
  type TradeErrorCode,
  type TradeOverview,
  type TradeState,
  type TradeStrategy,
  REVOCATION_REASON,
  TRADE_BATCH_MAX,
  TRADE_ERROR_MESSAGES,
  chunk,
  emptySelection,
  applyFilters,
  conditionOptions,
  filterOptions,
  rarityIndex,
  rarityOptions,
  removeCopies,
  groupCopies,
  groupSelectionState,
  hiddenSelected,
  mergeRuns,
  resultSentence,
  selectedIds,
  selectionCounts,
  setCopies,
  summarizeRun,
  toggleGroup,
  tradeLanguageLabel,
  uniqueById,
} from "@/lib/troca/trade";
import { CardArt } from "./card-art";
import styles from "./acervo.module.css";

type Tab = "prepare" | "AVAILABLE" | "NOT_NEGOTIABLE" | "notices";
const VISIBLE_STEP = 100;
const LINK = "font-medium text-primary-ink underline-offset-4 hover:underline disabled:cursor-not-allowed disabled:opacity-50 disabled:no-underline";

/** Gatilho "Troca" (cápsula do cabeçalho, ao lado de "Relatórios"). O painel só monta — e só lê — quando aberto. */
export function AcervoTradeTrigger() {
  const [open, setOpen] = useState(false);
  return (
    <>
      <button type="button" className={capsuleStyles.item} aria-haspopup="dialog" aria-expanded={open} onClick={() => setOpen(true)}>
        <ArrowLeftRight aria-hidden="true" />
        <span className={capsuleStyles.label}>Troca</span>
      </button>
      {open ? <TradePanel onClose={() => setOpen(false)} /> : null}
    </>
  );
}

// ---------------------------------------------------------------- carregamento compartilhado

type Loaded = { groups: CopyGroup[]; total: number };

/** Lê todas as páginas da 5419 (por chave) e identifica cada página na 5420; progresso real. */
async function loadAll(
  page: (after: string | null) => Promise<{ ok: true; ids: string[]; next: string | null; candidates?: CandidateRow[] } | { ok: false; code: TradeErrorCode }>,
  onProgress: (done: number) => void,
): Promise<{ ok: true; loaded: Loaded } | { ok: false; code: TradeErrorCode }> {
  const details: CopyDetail[] = [];
  const candidates = new Map<string, CandidateRow>();
  let after: string | null = null;
  for (;;) {
    const p = await page(after);
    if (!p.ok) return p;
    for (const c of p.candidates ?? []) candidates.set(c.id, c);
    if (p.ids.length > 0) {
      const d = await readTradeDetails(p.ids);
      if (!d.ok) return d;
      details.push(...d.details);
      onProgress(details.length);
    }
    if (!p.next) break;
    after = p.next;
  }
  const unique = uniqueById(details);
  return { ok: true, loaded: { groups: groupCopies(unique, candidates), total: unique.length } };
}

/** Envia os ids em lotes de até 500, um de cada vez, e registra o estado REAL de cada lote. */
async function runBatches(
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

// ---------------------------------------------------------------- painel

function TradePanel({ onClose }: { onClose: () => void }) {
  const [tab, setTab] = useState<Tab>("prepare");
  const [overview, setOverview] = useState<TradeOverview | null>(null);
  const [overviewError, setOverviewError] = useState<TradeErrorCode | null>(null);
  const [locked, setLocked] = useState(false);
  const [rarities, setRarities] = useState<RarityState>({ status: "loading" });

  const refreshOverview = useCallback(async () => {
    const r = await readTradeOverview().catch(() => ({ ok: false as const, code: "UNAVAILABLE" as const }));
    if (r.ok) {
      setOverview(r.overview);
      setOverviewError(null);
    } else setOverviewError(r.code);
  }, []);

  useEffect(() => {
    void refreshOverview();
  }, [refreshOverview]);

  // Raridade: só apresentação (filtro). Lida uma vez por abertura do painel, de leituras já existentes (5159 + 5355).
  useEffect(() => {
    let alive = true;
    readTradeRarities()
      .then((r) => alive && setRarities(r.ok ? { status: "ready", idx: rarityIndex(r.entries, r.catalog, r.complete) } : { status: "error" }))
      .catch(() => alive && setRarities({ status: "error" }));
    return () => {
      alive = false;
    };
  }, []);

  const tabs: Array<{ id: Tab; label: string; count: number | null }> = [
    { id: "prepare", label: "Preparar", count: null },
    { id: "AVAILABLE", label: "Disponíveis", count: overview?.available ?? null },
    { id: "NOT_NEGOTIABLE", label: "Protegidos", count: overview?.notNegotiable ?? null },
    { id: "notices", label: "Avisos", count: overview?.revocations ?? null },
  ];

  return (
    <DialogPrimitive.Root open onOpenChange={(next) => !next && !locked && onClose()}>
      <DialogPrimitive.Portal>
        <DialogPrimitive.Overlay className={styles.overlay} />
        <DialogPrimitive.Content
          className={cn(styles.drawer, "md:w-[min(40rem,100%)]")}
          aria-describedby={undefined}
          onEscapeKeyDown={(e) => locked && e.preventDefault()}
          onPointerDownOutside={(e) => locked && e.preventDefault()}
        >
          <div className={styles.drawerHeader}>
            <DialogPrimitive.Title className="text-sm font-medium text-foreground">Preparar cartas para troca</DialogPrimitive.Title>
            <DialogPrimitive.Close
              aria-disabled={locked || undefined}
              onClick={(e) => locked && e.preventDefault()}
              className="aria-disabled:opacity-40 flex h-11 w-11 md:h-9 md:w-9 items-center justify-center rounded-md text-muted-foreground transition-colors hover:bg-surface-muted hover:text-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
              aria-label="Fechar"
            >
              <X className="h-4 w-4" aria-hidden="true" />
            </DialogPrimitive.Close>
          </div>

          <div role="tablist" aria-label="Seções da troca" className="flex gap-1 overflow-x-auto border-b border-border px-3 pt-2">
            {tabs.map((t) => (
              <button
                key={t.id}
                type="button"
                role="tab"
                aria-selected={tab === t.id}
                disabled={locked && tab !== t.id}
                onClick={() => setTab(t.id)}
                className={cn(
                  "-mb-px flex min-h-11 items-center gap-1.5 whitespace-nowrap border-b-2 px-3 text-sm transition-colors md:min-h-9 disabled:opacity-40",
                  tab === t.id ? "border-primary font-medium text-foreground" : "border-transparent text-muted-foreground hover:text-foreground",
                )}
              >
                {t.label}
                {t.count !== null && t.count > 0 ? (
                  <span className={cn("rounded-full px-1.5 text-xs tabular-nums", t.id === "notices" ? "bg-primary/15 text-primary-ink" : "bg-surface-muted")}>
                    {formatCount(t.count)}
                  </span>
                ) : null}
              </button>
            ))}
          </div>

          <div className={cn(styles.drawerBody, "flex flex-col gap-4")}>
            {overviewError && !overview ? (
              <ErrorBox code={overviewError} onRetry={() => void refreshOverview()} />
            ) : !overview ? (
              <LoadingLine text="Carregando seu acervo…" />
            ) : tab === "prepare" ? (
              <PrepareFlow overview={overview} onChanged={refreshOverview} setLocked={setLocked} onSeeAvailable={() => setTab("AVAILABLE")} rarities={rarities} />
            ) : tab === "notices" ? (
              <NoticesTab key="notices" onChanged={refreshOverview} />
            ) : (
              <ManageTab key={tab} state={tab} onChanged={refreshOverview} setLocked={setLocked} rarities={rarities} />
            )}
          </div>
        </DialogPrimitive.Content>
      </DialogPrimitive.Portal>
    </DialogPrimitive.Root>
  );
}

// ---------------------------------------------------------------- Preparar (3 etapas)

type PrepareStep =
  | { kind: "strategy" }
  | { kind: "loading"; done: number; total: number }
  | { kind: "review" }
  | { kind: "confirm"; hiddenByFilter: number }
  | { kind: "running"; states: BatchState[] }
  | { kind: "result"; summary: RunSummary };

function PrepareFlow({
  overview,
  onChanged,
  setLocked,
  onSeeAvailable,
  rarities,
}: {
  overview: TradeOverview;
  onChanged: () => Promise<void>;
  setLocked: (v: boolean) => void;
  onSeeAvailable: () => void;
  rarities: RarityState;
}) {
  const [strategy, setStrategy] = useState<TradeStrategy>("KEEP_ONE");
  const [step, setStep] = useState<PrepareStep>({ kind: "strategy" });
  const [loadError, setLoadError] = useState<TradeErrorCode | null>(null);
  const [loaded, setLoaded] = useState<Loaded | null>(null);
  const [selection, setSelection] = useState<Selection>(emptySelection);
  const [batches, setBatches] = useState<string[][]>([]);

  if (!overview.canOffer) {
    return (
      <InfoBox icon={<Lock className="h-4 w-4" aria-hidden="true" />}>
        Disponibilizar cartas para troca é exclusivo para maiores de 18 anos.
      </InfoBox>
    );
  }

  async function startPreview() {
    setLoadError(null);
    setSelection(emptySelection());
    const total = overview.candidates[strategy];
    setStep({ kind: "loading", done: 0, total });
    const r = await loadAll(
      async (after) => {
        const p = await readTradeCandidates(strategy, after);
        return p.ok ? { ok: true, ids: p.rows.map((x) => x.id), next: p.next, candidates: p.rows } : p;
      },
      (done) => setStep({ kind: "loading", done, total }),
    ).catch(() => ({ ok: false as const, code: "UNAVAILABLE" as const }));
    if (!r.ok) {
      setLoadError(r.code);
      setStep({ kind: "strategy" });
      return;
    }
    setLoaded(r.loaded);
    setStep({ kind: "review" });
  }

  async function run(ids: string[], previous: RunSummary | null = null) {
    const list = chunk(ids);
    setBatches(list);
    setLocked(true);
    const states = await runBatches(list, "MAKE_AVAILABLE", (s) => setStep({ kind: "running", states: s }));
    setLocked(false);
    const now = summarizeRun(list, states);
    setStep({ kind: "result", summary: previous ? mergeRuns(previous, now) : now });
    await onChanged();
  }

  if (step.kind === "strategy") {
    const kept = Math.max(overview.free - overview.candidates.KEEP_ONE, 0);
    return (
      <>
        <p className="text-sm text-muted-foreground">
          Escolha como preparar. Você revisa tudo antes, e nada é disponibilizado sem a sua confirmação.
        </p>
        <fieldset className="grid gap-2.5">
          <legend className="sr-only">Estratégia</legend>
          <StrategyOption
            checked={strategy === "KEEP_ONE"}
            onSelect={() => setStrategy("KEEP_ONE")}
            title="Preservar um exemplar de cada carta"
            count={overview.candidates.KEEP_ONE}
            hint={kept > 0 ? `Só os repetidos. ${pluralize(kept, "exemplar fica", "exemplares ficam")} com você, um de cada carta.` : "Só os repetidos; um de cada carta fica com você."}
          />
          <StrategyOption
            checked={strategy === "ALL_FREE"}
            onSelect={() => setStrategy("ALL_FREE")}
            title="Todos os exemplares livres, inclusive únicos"
            count={overview.candidates.ALL_FREE}
            hint="Inclui cartas das quais você tem um só exemplar."
          />
        </fieldset>
        <ExcludedLine overview={overview} />
        <InfoBox icon={<Lock className="h-4 w-4" aria-hidden="true" />}>
          Ninguém vê suas cartas por enquanto: a descoberta da Rede está fechada.
        </InfoBox>
        {loadError ? <ErrorBox code={loadError} onRetry={() => void startPreview()} /> : null}
        <div className="sticky bottom-0 -mx-1 mt-auto flex justify-end bg-surface px-1 pt-2">
          <Button type="button" onClick={() => void startPreview()} disabled={overview.candidates[strategy] === 0}>
            {overview.candidates[strategy] === 0 ? "Nenhum candidato nesta opção" : `Ver prévia de ${formatCount(overview.candidates[strategy])}`}
          </Button>
        </div>
      </>
    );
  }

  if (step.kind === "loading") {
    return <LoadingLine text={`Preparando a prévia… ${formatCount(step.done)} de ${formatCount(step.total)} exemplares`} />;
  }

  if (step.kind === "review" && loaded) {
    return (
      <ReviewStep
        loaded={loaded}
        strategy={strategy}
        selection={selection}
        onSelection={setSelection}
        onBack={() => setStep({ kind: "strategy" })}
        onConfirm={(hiddenByFilter) => setStep({ kind: "confirm", hiddenByFilter })}
        onProtected={(id) => {
          // Só o exemplar protegido sai da prévia (a 5419 confirmou); os irmãos do grupo continuam como estavam.
          setLoaded(removeCopies(loaded.groups, [id]));
          setSelection((sel) => setCopies(sel, [id], false));
          void onChanged();
        }}
        rarities={rarities}
        setLocked={setLocked}
      />
    );
  }

  if (step.kind === "confirm" && loaded) {
    const counts = selectionCounts(selection, loaded.groups);
    return (
      <>
        <h3 className="text-base font-semibold text-foreground">Confirmar</h3>
        <div className="rounded-lg border border-border bg-muted/30 px-4 py-3">
          <p className="text-xs text-muted-foreground">Serão disponibilizados para troca</p>
          <p className="text-2xl font-semibold tabular-nums text-foreground">
            {formatCount(counts.copies)} <span className="text-base font-medium">{counts.copies === 1 ? "exemplar" : "exemplares"}</span>
          </p>
          <p className="text-xs text-muted-foreground">
            de {pluralize(counts.cards, "carta", "cartas")} · só o que você marcou ({strategy === "KEEP_ONE" ? "preservando um exemplar de cada carta" : "exemplares livres, inclusive únicos"})
          </p>
        </div>
        {step.hiddenByFilter > 0 ? (
          <InlineFeedback tone="warning">
            {step.hiddenByFilter === counts.copies
              ? `${counts.copies === 1 ? "O exemplar marcado está" : `Todos os ${formatCount(counts.copies)} marcados estão`} fora dos filtros que você usou por último.`
              : `${formatCount(step.hiddenByFilter)} de ${formatCount(counts.copies)} marcados ${step.hiddenByFilter === 1 ? "está" : "estão"} fora dos filtros que você usou por último.`}{" "}
            {step.hiddenByFilter === 1 ? "Ele também entra" : "Eles também entram"}. Se não era isso, volte e ajuste a seleção.
          </InlineFeedback>
        ) : null}
        <ul className="list-disc space-y-1 pl-5 text-sm text-muted-foreground">
          <li>Você pode retirar da troca quando quiser.</li>
          <li>Se algum entrar numa coleção ou fichário, ele sai da troca sozinho e você recebe um aviso.</li>
          <li>Ninguém vê suas cartas por enquanto: a descoberta da Rede está fechada.</li>
          {counts.copies > TRADE_BATCH_MAX ? <li>O envio é feito em {pluralize(Math.ceil(counts.copies / TRADE_BATCH_MAX), "lote", "lotes")} de até 500.</li> : null}
        </ul>
        <div className="sticky bottom-0 -mx-1 mt-auto flex flex-wrap justify-end gap-2 bg-surface px-1 pt-2">
          <Button type="button" variant="ghost" onClick={() => setStep({ kind: "review" })}>
            Voltar
          </Button>
          <Button type="button" disabled={counts.copies === 0} onClick={() => void run(selectedIds(selection, loaded.groups))}>
            Disponibilizar {formatCount(counts.copies)}
          </Button>
        </div>
      </>
    );
  }

  if (step.kind === "running") {
    const s = summarizeRun(batches, step.states);
    const current = step.states.findIndex((x) => x.status === "running");
    return (
      <div aria-live="polite" className="space-y-3">
        <LoadingLine text={`Enviando lote ${current + 1} de ${batches.length}…`} />
        <Progress value={s.done + s.failed} max={batches.length} />
        <p className="text-xs text-muted-foreground">Não feche o painel até terminar.</p>
      </div>
    );
  }

  if (step.kind === "result") {
    return (
      <RunResult
        action="MAKE_AVAILABLE"
        summary={step.summary}
        onRetry={() => void run(step.summary.remainingIds, step.summary)}
        onRefresh={() => void startPreview()}
        primary={
          <Button type="button" onClick={onSeeAvailable}>
            Ver disponíveis
          </Button>
        }
        onDone={() => {
          setLoaded(null);
          setSelection(emptySelection());
          setStep({ kind: "strategy" });
        }}
      />
    );
  }

  return null;
}

function StrategyOption({ checked, onSelect, title, count, hint }: { checked: boolean; onSelect: () => void; title: string; count: number; hint: string }) {
  return (
    <label
      className={cn(
        "flex cursor-pointer items-start gap-3 rounded-xl border px-3.5 py-3 transition-colors has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-ring",
        checked ? "border-primary bg-primary/[0.06]" : "border-border/70 hover:border-border hover:bg-surface-muted/40",
      )}
    >
      <input type="radio" name="trade-strategy" checked={checked} onChange={onSelect} className="sr-only" />
      <span
        className={cn("mt-0.5 flex h-4 w-4 shrink-0 items-center justify-center rounded-full border", checked ? "border-primary bg-primary text-primary-foreground" : "border-control-border")}
        aria-hidden="true"
      >
        {checked ? <Check className="h-3 w-3" strokeWidth={3} /> : null}
      </span>
      <span className="min-w-0 flex-1">
        <span className="flex flex-wrap items-baseline justify-between gap-x-3">
          <span className="text-sm font-medium text-foreground">{title}</span>
          <span className="text-sm font-semibold tabular-nums text-foreground">{pluralize(count, "exemplar", "exemplares")}</span>
        </span>
        <span className="mt-0.5 block text-xs text-muted-foreground">{hint}</span>
      </span>
    </label>
  );
}

/** O que não entra — as categorias da 5419, uma vez cada (partição do acervo, sem dupla contagem). */
function ExcludedLine({ overview }: { overview: TradeOverview }) {
  const parts = [
    overview.organized > 0 ? `${pluralize(overview.organized, "em coleção ou fichário", "em coleções ou fichários")}` : null,
    overview.notNegotiable > 0 ? pluralize(overview.notNegotiable, "protegido", "protegidos") : null,
    overview.available > 0 ? pluralize(overview.available, "já disponível", "já disponíveis") : null,
  ].filter(Boolean);
  if (parts.length === 0) return null;
  return <p className="text-xs text-muted-foreground">Não entram: {parts.join(" · ")}.</p>;
}

// ---------------------------------------------------------------- filtros (busca, Set, idioma, raridade)

type RarityState = { status: "loading" } | { status: "ready"; idx: RarityIndex } | { status: "error" };
type Filters = { text: string; set: string; language: string; rarity: string; conditions: string[] };
const NO_FILTERS: Filters = { text: "", set: "", language: "", rarity: "", conditions: [] };

function useFiltered(groups: CopyGroup[], f: Filters, rarities: RarityState) {
  const idx = rarities.status === "ready" ? rarities.idx : undefined;
  return useMemo(
    () => applyFilters(groups, { text: f.text, set: f.set || null, language: f.language || null, rarity: f.rarity || null, conditions: new Set(f.conditions) }, idx),
    [groups, f, idx],
  );
}

/** Só apresentação. Padrão: busca larga; Set + idioma; raridade. `dense` (Preparar): busca + idioma; Set + raridade; condição. */
function FilterBar({
  groups,
  filters,
  onFilters,
  rarities,
  dense = false,
}: {
  groups: CopyGroup[];
  filters: Filters;
  onFilters: (f: Filters) => void;
  rarities: RarityState;
  /** Preparar: Set e idioma lado a lado também no celular, espaçamentos menores e chips de condição mais baixos. */
  dense?: boolean;
}) {
  const options = useMemo(() => filterOptions(groups), [groups]);
  const rarityList = useMemo(() => (rarities.status === "ready" ? rarityOptions(groups, rarities.idx) : []), [groups, rarities]);
  const conditions = useMemo(() => conditionOptions(groups), [groups]);
  const setList = useMemo(() => options.sets.map((s) => ({ value: s.code, label: s.name })), [options]);
  const languageList = useMemo(() => options.languages.map((l) => ({ value: l, label: tradeLanguageLabel(l) })), [options]);
  const search = (
    <Input
      type="search"
      value={filters.text}
      onChange={(e) => onFilters({ ...filters, text: e.target.value })}
      placeholder={dense ? "Nome ou número (ex.: SWSH095)" : "Nome ou número (ex.: Eevee, SWSH095, 58/102)"}
      aria-label="Filtrar por nome ou número"
      className="w-full min-w-0"
    />
  );
  const setPicker = (
    <FilterPicker
      label="Filtrar por Set"
      listLabel="Sets"
      value={filters.set}
      onChange={(set) => onFilters({ ...filters, set })}
      options={setList}
      placeholder="Todos os Sets"
      shortPlaceholder={dense ? "Set" : undefined}
    />
  );
  const languagePicker = (
    <FilterPicker
      label="Filtrar por idioma"
      listLabel="Idiomas"
      value={filters.language}
      onChange={(language) => onFilters({ ...filters, language })}
      options={languageList}
      placeholder="Todos os idiomas"
      shortPlaceholder={dense ? "Idioma" : undefined}
      align={dense ? "end" : "start"}
    />
  );
  const rarityPicker = (
    <FilterPicker
      label="Filtrar por raridade"
      listLabel="Raridades"
      value={filters.rarity}
      onChange={(rarity) => onFilters({ ...filters, rarity })}
      options={rarityList}
      disabled={rarities.status !== "ready"}
      placeholder={rarities.status === "loading" ? "Carregando raridades…" : rarities.status === "error" ? "Raridade indisponível agora" : "Todas as raridades"}
      shortPlaceholder={dense && rarities.status === "ready" ? "Raridade" : undefined}
      align={dense ? "end" : "start"}
    />
  );
  return (
    <>
      {dense ? (
        // Preparar: 3 linhas — busca (≈65%) + idioma; Set + raridade; condição.
        <>
          <div className="grid grid-cols-[minmax(0,13fr)_minmax(0,7fr)] gap-1.5">
            {search}
            {languagePicker}
          </div>
          <div className="grid grid-cols-2 gap-1.5">
            {setPicker}
            {rarityPicker}
          </div>
        </>
      ) : (
        <>
          {search}
          <div className="grid gap-2 sm:grid-cols-2">
            {setPicker}
            {languagePicker}
          </div>
          {rarityPicker}
        </>
      )}
      <ConditionChips options={conditions} value={filters.conditions} onChange={(c) => onFilters({ ...filters, conditions: c })} dense={dense} />
      {rarities.status === "ready" && !rarities.idx.complete ? (
        <p className="text-xs text-muted-foreground">Acervo grande: parte das cartas ficou sem raridade conhecida e não aparece ao filtrar por raridade.</p>
      ) : null}
    </>
  );
}

/**
 * Seletor dos filtros (Set, idioma, raridade) com o destaque dourado do MMKYU (o `<select>` nativo pinta a opção com a cor do sistema).
 * Mesmo padrão de combobox + listbox do filtro do histórico do fichário: setas, Home/End, Enter/Espaço, Esc, Tab e
 * letra inicial; foco visível; alvo de 44 px no celular. Local ao painel — não é um componente de sistema.
 */
function FilterPicker({
  label,
  listLabel,
  value,
  onChange,
  options,
  placeholder,
  shortPlaceholder,
  align = "start",
  disabled,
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
    <div ref={rootRef} className="relative">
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
function ConditionChips({ options, value, onChange, dense = false }: { options: string[]; value: string[]; onChange: (v: string[]) => void; dense?: boolean }) {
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

const isFilteredBy = (f: Filters) => f.text.trim() !== "" || f.set !== "" || f.language !== "" || f.rarity !== "" || f.conditions.length > 0;

/** Identificação completa de um exemplar físico, para confirmações individuais. */
function copyIdentity(g: CopyGroup, c: CopyDetail): string {
  const number = formatCollectorNumber(g.card.number, g.card.total);
  const variant = g.card.variantLabel ?? (g.card.isDefaultVariant ? "versão padrão" : null);
  return [g.card.cardName, `${g.card.setName} ${number}`, tradeLanguageLabel(g.card.language), variant, cardConditionLabel(c.condition)?.label ?? c.condition]
    .filter(Boolean)
    .join(" · ");
}

// ---------------------------------------------------------------- confirmação individual (um exemplar)

type SingleState = { id: string | null; busy: boolean; message: string | null; error: TradeErrorCode | null };
const SINGLE_IDLE: SingleState = { id: null, busy: false, message: null, error: null };

function SingleConfirm({
  identity,
  question,
  note,
  confirmLabel,
  busy,
  onConfirm,
  onCancel,
}: {
  identity: string;
  question: string;
  note: string;
  confirmLabel: string;
  busy: boolean;
  onConfirm: () => void;
  onCancel: () => void;
}) {
  return (
    <div role="group" aria-label={question} className="mt-1 space-y-2 rounded-md border border-border bg-surface-muted/50 p-2.5 text-xs">
      <p className="font-medium text-foreground">{question}</p>
      <p className="text-foreground">{identity}</p>
      <p className="text-muted-foreground">{note}</p>
      <div className="flex flex-wrap gap-2">
        <Button type="button" size="sm" variant="outline" disabled={busy} onClick={onConfirm}>
          {busy ? <Loader2 className="h-3.5 w-3.5 animate-spin" aria-hidden="true" /> : <ShieldCheck className="h-3.5 w-3.5" aria-hidden="true" />}
          {confirmLabel}
        </Button>
        <Button type="button" size="sm" variant="ghost" disabled={busy} onClick={onCancel}>
          Cancelar
        </Button>
      </div>
    </div>
  );
}

async function applySingle(id: string, action: "PROTECT" | "UNPROTECT") {
  try {
    return await applyTradeBatch([id], action);
  } catch {
    return { ok: false as const, code: "UNAVAILABLE" as const };
  }
}

// ---------------------------------------------------------------- Revisão

function ReviewStep({
  loaded,
  strategy,
  selection,
  onSelection,
  onBack,
  onConfirm,
  onProtected,
  setLocked,
  rarities,
}: {
  loaded: Loaded;
  strategy: TradeStrategy;
  selection: Selection;
  onSelection: (s: Selection) => void;
  onBack: () => void;
  onConfirm: (hiddenByFilter: number) => void;
  onProtected: (id: string) => void;
  setLocked: (v: boolean) => void;
  rarities: RarityState;
}) {
  const [filters, setFilters] = useState<Filters>(NO_FILTERS);
  const [visible, setVisible] = useState(VISIBLE_STEP);
  const [single, setSingle] = useState<SingleState>(SINGLE_IDLE);
  const filtered = useFiltered(loaded.groups, filters, rarities);
  const counts = selectionCounts(selection, loaded.groups);
  const filteredIds = useMemo(() => filtered.flatMap((g) => g.copies.map((c) => c.id)), [filtered]);
  const allIds = useMemo(() => loaded.groups.flatMap((g) => g.copies.map((c) => c.id)), [loaded.groups]);
  const isFiltered = isFilteredBy(filters);
  const hidden = isFiltered ? hiddenSelected(selection, loaded.groups, filtered) : 0;

  useEffect(() => setVisible(VISIBLE_STEP), [filters]);

  // Proteção ESTRITAMENTE individual: um exemplar físico, escolhido e confirmado. Os irmãos do grupo não mudam.
  async function protect(g: CopyGroup, c: CopyDetail) {
    setSingle({ id: c.id, busy: true, message: null, error: null });
    setLocked(true);
    const r = await applySingle(c.id, "PROTECT");
    setLocked(false);
    if (r.ok && r.counts.changed === 1) {
      setSingle({ ...SINGLE_IDLE, message: `Protegido: ${copyIdentity(g, c)}.` });
      onProtected(c.id);
    } else if (r.ok) {
      setSingle({ ...SINGLE_IDLE, message: `Nada mudou: ${resultSentence("PROTECT", r.counts)}.` });
    } else setSingle({ ...SINGLE_IDLE, error: r.code });
  }

  return (
    // Cabeçalho compacto: as cartas aparecem cedo, principalmente no celular (gap próprio, menor que o do painel).
    <div className="flex flex-1 flex-col gap-2.5">
      <div className="space-y-1.5">
        <p className="text-xs leading-snug text-muted-foreground md:text-sm">Nenhum exemplar começa selecionado. Use os filtros e marque o que quiser oferecer.</p>
        <FilterBar groups={loaded.groups} filters={filters} onFilters={setFilters} rarities={rarities} dense />
        <div className="flex flex-wrap items-center gap-x-3 gap-y-0.5 pt-0.5 text-xs text-muted-foreground">
          <span>
            {isFiltered ? `${pluralize(filtered.length, "carta", "cartas")} no filtro · ` : null}
            {pluralize(loaded.groups.length, "carta", "cartas")} · {pluralize(loaded.total, "exemplar", "exemplares")} na prévia
          </span>
          {isFiltered ? (
            <>
              <button type="button" className={LINK} disabled={filteredIds.length === 0} onClick={() => onSelection(setCopies(selection, filteredIds, true))}>
                Marcar filtrados
              </button>
              <button type="button" className={LINK} onClick={() => onSelection(setCopies(selection, filteredIds, false))}>
                Desmarcar filtrados
              </button>
            </>
          ) : null}
          <button type="button" className={LINK} onClick={() => onSelection(setCopies(selection, allIds, true))}>
            Marcar todos
          </button>
          <button type="button" className={LINK} disabled={counts.copies === 0} onClick={() => onSelection(emptySelection())}>
            Desmarcar todos
          </button>
        </div>
      </div>

      {single.message ? <InlineFeedback tone="success">{single.message}</InlineFeedback> : null}
      {single.error ? <InlineFeedback tone="error">{TRADE_ERROR_MESSAGES[single.error]}</InlineFeedback> : null}

      {filtered.length === 0 ? (
        <div className="space-y-1 py-6 text-center text-sm text-muted-foreground">
          <p>Nenhum candidato neste filtro.</p>
          <p className="text-xs">
            A prévia só traz exemplares livres. Não entram os que estão em coleções ou fichários, os protegidos e os já disponíveis
            {strategy === "KEEP_ONE" ? ", nem o exemplar que fica com você de cada carta" : ""}. Para ver um exemplar específico, procure-o no
            Acervo.
          </p>
        </div>
      ) : (
        <ul className="divide-y divide-border/60" aria-label="Candidatos">
          {filtered.slice(0, visible).map((g) => (
            <GroupRow
              key={g.key}
              group={g}
              strategy={strategy}
              selectable
              mode="include"
              selected={(id) => selection.included.has(id)}
              state={groupSelectionState(selection, g)}
              onToggleGroup={() => onSelection(toggleGroup(selection, g))}
              onToggleCopy={(id) => onSelection(setCopies(selection, [id], !selection.included.has(id)))}
              chooseLabel="Não negociar…"
              chooseHint="Escolha abaixo o exemplar a proteger."
              copyAction={(c) =>
                single.id === c.id && !single.busy && single.message === null ? (
                  <SingleConfirm
                    identity={copyIdentity(g, c)}
                    question="Não negociar este exemplar?"
                    note={`Ele fica protegido como não negociável: fora da troca até você remover a proteção. Só este exemplar${g.copies.length > 1 ? "; os outros desta carta não mudam" : ""}.`}
                    confirmLabel="Não negociar"
                    busy={false}
                    onConfirm={() => void protect(g, c)}
                    onCancel={() => setSingle(SINGLE_IDLE)}
                  />
                ) : (
                  <Button
                    type="button"
                    size="sm"
                    variant="ghost"
                    disabled={single.busy}
                    onClick={() => setSingle({ ...SINGLE_IDLE, id: c.id })}
                    aria-label={`Não negociar: ${copyIdentity(g, c)}`}
                  >
                    {single.busy && single.id === c.id ? <Loader2 className="h-3.5 w-3.5 animate-spin" aria-hidden="true" /> : <ShieldCheck className="h-3.5 w-3.5" aria-hidden="true" />}
                    <span className="hidden sm:inline">Não negociar</span>
                  </Button>
                )
              }
            />
          ))}
        </ul>
      )}
      {filtered.length > visible ? (
        <Button type="button" variant="ghost" size="sm" onClick={() => setVisible((v) => v + VISIBLE_STEP)}>
          Mostrar mais {formatCount(Math.min(VISIBLE_STEP, filtered.length - visible))} cartas
        </Button>
      ) : null}

      <div className="sticky bottom-0 -mx-1 mt-auto flex flex-wrap items-center justify-between gap-2 border-t border-border bg-surface px-1 pt-3">
        <span className="text-sm text-foreground" aria-live="polite">
          Selecionados para troca: <strong className="tabular-nums">{formatCount(counts.copies)}</strong> {counts.copies === 1 ? "exemplar" : "exemplares"}.
          {hidden > 0 ? (
            <span className="block text-xs text-muted-foreground">
              Destes, {formatCount(hidden)} {hidden === 1 ? "está" : "estão"} fora dos filtros atuais.
            </span>
          ) : null}
        </span>
        <div className="flex gap-2">
          <Button type="button" variant="ghost" onClick={onBack}>
            Voltar
          </Button>
          <Button type="button" onClick={() => onConfirm(hidden)} disabled={counts.copies === 0}>
            Revisar e confirmar
          </Button>
        </div>
      </div>
    </div>
  );
}

// ---------------------------------------------------------------- linha de carta (grupo) com exemplares

function GroupRow({
  group: g,
  strategy,
  selectable,
  mode,
  selected,
  state,
  onToggleGroup,
  onToggleCopy,
  copyAction,
  chooseLabel,
  chooseHint,
}: {
  group: CopyGroup;
  strategy?: TradeStrategy;
  /** Caixas de seleção (operações em massa). Sem elas, só ações individuais por exemplar. */
  selectable: boolean;
  mode?: "exclude" | "include";
  selected?: (id: string) => boolean;
  state?: "all" | "some" | "none";
  onToggleGroup?: () => void;
  onToggleCopy?: (id: string) => void;
  /** Ação individual de cada exemplar físico (nunca do grupo). */
  copyAction?: (c: CopyDetail) => ReactNode;
  /** Com vários exemplares, o botão do grupo só abre a lista para escolher UM exemplar. */
  chooseLabel?: string;
  chooseHint?: string;
}) {
  const [open, setOpen] = useState(false);
  const [choosing, setChoosing] = useState(false);
  const number = formatCollectorNumber(g.card.number, g.card.total);
  const checkRef = useRef<HTMLInputElement>(null);
  useEffect(() => {
    if (checkRef.current) checkRef.current.indeterminate = state === "some";
  }, [state]);
  const keep =
    strategy === "KEEP_ONE" && g.groupCopies !== null
      ? g.groupPreserved && g.groupPreserved > 0
        ? `${formatCount(g.groupCopies)} no acervo · ${formatCount(g.groupPreserved)} já preservado${g.groupPreserved > 1 ? "s" : ""}`
        : `${formatCount(g.groupCopies)} no acervo · 1 fica com você`
      : null;
  const label = `${g.card.cardName}, ${g.card.setName} ${number}, ${tradeLanguageLabel(g.card.language)}`;
  const single = g.copies.length === 1;
  const showCopies = single || open;

  return (
    <li className="py-3">
      <div className="flex items-center gap-3">
        {selectable ? (
          <input
            ref={checkRef}
            type="checkbox"
            className="h-5 w-5 shrink-0 accent-[hsl(var(--primary))]"
            checked={state === "all"}
            onChange={onToggleGroup}
            aria-label={`${mode === "exclude" ? "Incluir" : "Selecionar"} ${label}`}
          />
        ) : null}
        <span className={cn(styles.art, "block w-10 shrink-0")}>
          <CardArt src={g.card.imageUrl} alt="" name={g.card.cardName} caption={number} sizes="2.5rem" />
        </span>
        <div className="min-w-0 flex-1">
          <p className="truncate text-sm font-medium text-foreground">{g.card.cardName}</p>
          <p className="truncate text-xs text-muted-foreground">
            {g.card.setName} · {number} · {tradeLanguageLabel(g.card.language)}
            {g.card.variantLabel && !g.card.isDefaultVariant ? ` · ${g.card.variantLabel}` : null}
          </p>
          <p className="text-xs text-muted-foreground">
            {pluralize(g.copies.length, "exemplar", "exemplares")}
            {keep ? ` · ${keep}` : null}
            {!single ? (
              <button
                type="button"
                className="ml-2 inline-flex items-center gap-0.5 font-medium text-primary-ink underline-offset-4 hover:underline"
                aria-expanded={open}
                onClick={() => {
                  setOpen((v) => !v);
                  setChoosing(false);
                }}
              >
                {open ? "Ocultar" : "Ver"} exemplares
                <ChevronDown className={cn("h-3 w-3 transition-transform motion-reduce:transition-none", open && "rotate-180")} aria-hidden="true" />
              </button>
            ) : null}
          </p>
        </div>
        {!single && copyAction && chooseLabel ? (
          <Button
            type="button"
            size="sm"
            variant="ghost"
            onClick={() => {
              setOpen(true);
              setChoosing(true);
            }}
            aria-label={`${chooseLabel} Escolher um exemplar de ${label}`}
          >
            <ShieldCheck className="h-3.5 w-3.5" aria-hidden="true" />
            <span className="hidden sm:inline">{chooseLabel}</span>
          </Button>
        ) : null}
      </div>
      {showCopies ? (
        <ul className="ml-8 mt-2 space-y-1" aria-label={`Exemplares de ${g.card.cardName}`}>
          {choosing && chooseHint ? <li className="text-xs font-medium text-primary-ink">{chooseHint}</li> : null}
          {g.copies.map((c, i) => (
            <li key={c.id}>
              <div className="flex min-h-9 flex-wrap items-center justify-between gap-x-2">
                {selectable ? (
                  <label className="flex items-center gap-2 text-xs text-foreground">
                    <input type="checkbox" className="h-4 w-4 accent-[hsl(var(--primary))]" checked={selected?.(c.id) ?? false} onChange={() => onToggleCopy?.(c.id)} />
                    Exemplar {i + 1} · {cardConditionLabel(c.condition)?.short ?? c.condition}
                  </label>
                ) : (
                  <span className="text-xs text-foreground">
                    Exemplar {i + 1} · {cardConditionLabel(c.condition)?.short ?? c.condition}
                  </span>
                )}
                {copyAction ? <div className="shrink-0">{copyAction(c)}</div> : null}
              </div>
            </li>
          ))}
        </ul>
      ) : null}
    </li>
  );
}

// ---------------------------------------------------------------- Disponíveis (em massa) / Protegidos (individual)

function ManageTab({
  state,
  onChanged,
  setLocked,
  rarities,
}: {
  state: TradeState;
  onChanged: () => Promise<void>;
  setLocked: (v: boolean) => void;
  rarities: RarityState;
}) {
  const [loaded, setLoaded] = useState<Loaded | null>(null);
  const [progress, setProgress] = useState(0);
  const [error, setError] = useState<TradeErrorCode | null>(null);
  const [chosen, setChosen] = useState<ReadonlySet<string>>(new Set());
  const [confirming, setConfirming] = useState(false);
  const [running, setRunning] = useState<BatchState[] | null>(null);
  const [batches, setBatches] = useState<string[][]>([]);
  const [summary, setSummary] = useState<RunSummary | null>(null);
  const [visible, setVisible] = useState(VISIBLE_STEP);
  const [filters, setFilters] = useState<Filters>(NO_FILTERS);
  const [single, setSingle] = useState<SingleState>(SINGLE_IDLE);
  const bulk = state === "AVAILABLE"; // Protegidos: remoção estritamente individual.
  const filtered = useFiltered(loaded?.groups ?? [], filters, rarities);

  const load = useCallback(async () => {
    setError(null);
    setLoaded(null);
    setProgress(0);
    const r = await loadAll(
      async (after) => {
        const p = await readTradeClassified(state, after);
        return p.ok ? { ok: true, ids: p.rows.map((x) => x.id), next: p.next } : p;
      },
      setProgress,
    ).catch(() => ({ ok: false as const, code: "UNAVAILABLE" as const }));
    if (r.ok) {
      setLoaded(r.loaded);
      // Mantém marcados só os que continuam na lista (filtros nunca alteram a seleção).
      setChosen((prev) => new Set([...prev].filter((id) => r.loaded.groups.some((g) => g.copies.some((c) => c.id === id)))));
    } else setError(r.code);
  }, [state]);

  useEffect(() => {
    void load();
  }, [load]);

  useEffect(() => setVisible(VISIBLE_STEP), [filters]);

  async function run(ids: string[], previous: RunSummary | null = null) {
    const list = chunk(ids);
    setBatches(list);
    setConfirming(false);
    setSummary(null);
    setLocked(true);
    const states = await runBatches(list, "WITHDRAW", setRunning);
    setLocked(false);
    setRunning(null);
    const now = summarizeRun(list, states);
    setSummary(previous ? mergeRuns(previous, now) : now);
    await onChanged();
    await load();
  }

  async function unprotect(g: CopyGroup, c: CopyDetail) {
    setSingle({ id: c.id, busy: true, message: null, error: null });
    setLocked(true);
    const r = await applySingle(c.id, "UNPROTECT");
    setLocked(false);
    if (r.ok) {
      setSingle({ ...SINGLE_IDLE, message: r.counts.changed === 1 ? `Proteção removida: ${copyIdentity(g, c)}.` : `Nada mudou: ${resultSentence("UNPROTECT", r.counts)}.` });
      await onChanged();
      await load();
    } else setSingle({ ...SINGLE_IDLE, error: r.code });
  }

  if (error) return <ErrorBox code={error} onRetry={() => void load()} />;
  if (!loaded) return <LoadingLine text={`Carregando… ${formatCount(progress)} exemplares`} />;

  const ids = [...chosen];
  const selection: Selection = { included: chosen };
  const isFiltered = isFilteredBy(filters);

  return (
    <>
      <p className="text-sm text-muted-foreground">
        {bulk
          ? "Exemplares que você marcou como disponíveis para troca. Ninguém os vê enquanto a descoberta da Rede estiver fechada."
          : "Exemplares protegidos como não negociáveis: nunca entram na troca. A proteção é removida um exemplar por vez, e remover não disponibiliza."}
      </p>
      {summary ? (
        <RunResult action="WITHDRAW" summary={summary} onRetry={() => void run(summary.remainingIds, summary)} onRefresh={() => void load()} onDone={() => setSummary(null)} />
      ) : null}
      {single.message ? <InlineFeedback tone="success">{single.message}</InlineFeedback> : null}
      {single.error ? <InlineFeedback tone="error">{TRADE_ERROR_MESSAGES[single.error]}</InlineFeedback> : null}
      {running ? (
        <div aria-live="polite" className="space-y-2">
          <LoadingLine text={`Enviando lote ${running.findIndex((x) => x.status === "running") + 1} de ${batches.length}…`} />
          <Progress value={running.filter((x) => x.status === "done" || x.status === "failed").length} max={batches.length} />
        </div>
      ) : loaded.groups.length === 0 ? (
        <p className="py-6 text-center text-sm text-muted-foreground">{bulk ? "Nenhum exemplar disponível para troca." : "Nenhum exemplar protegido."}</p>
      ) : (
        <>
          <div className="space-y-2">
            <FilterBar groups={loaded.groups} filters={filters} onFilters={setFilters} rarities={rarities} />
          </div>
          <div className="flex flex-wrap items-center gap-x-3 text-xs text-muted-foreground">
            <span>
              {isFiltered ? `${pluralize(filtered.length, "carta", "cartas")} no filtro · ` : null}
              {pluralize(loaded.groups.length, "carta", "cartas")} · {pluralize(loaded.total, "exemplar", "exemplares")}
            </span>
            {bulk ? (
              <>
                <button
                  type="button"
                  className="font-medium text-primary-ink underline-offset-4 hover:underline"
                  onClick={() => setChosen(new Set([...chosen, ...filtered.flatMap((g) => g.copies.map((c) => c.id))]))}
                >
                  Selecionar {isFiltered ? "filtrados" : "todos"}
                </button>
                {chosen.size > 0 ? (
                  <button type="button" className="font-medium text-primary-ink underline-offset-4 hover:underline" onClick={() => setChosen(new Set())}>
                    Limpar seleção
                  </button>
                ) : null}
              </>
            ) : null}
          </div>
          {filtered.length === 0 ? (
            <p className="py-6 text-center text-sm text-muted-foreground">Nenhuma carta neste filtro.</p>
          ) : (
            <ul className="divide-y divide-border/60">
              {filtered.slice(0, visible).map((g) =>
                bulk ? (
                  <GroupRow
                    key={g.key}
                    group={g}
                    selectable
                    mode="include"
                    selected={(id) => chosen.has(id)}
                    state={groupSelectionState(selection, g)}
                    onToggleGroup={() => {
                      const all = groupSelectionState(selection, g) === "all";
                      const next = new Set(chosen);
                      for (const c of g.copies) {
                        if (all) next.delete(c.id);
                        else next.add(c.id);
                      }
                      setChosen(next);
                    }}
                    onToggleCopy={(id) => {
                      const next = new Set(chosen);
                      if (next.has(id)) next.delete(id);
                      else next.add(id);
                      setChosen(next);
                    }}
                  />
                ) : (
                  <GroupRow
                    key={g.key}
                    group={g}
                    selectable={false}
                    chooseLabel="Remover proteção…"
                    chooseHint="Escolha abaixo o exemplar."
                    copyAction={(c) =>
                      single.id === c.id && !single.busy && single.message === null ? (
                        <SingleConfirm
                          identity={copyIdentity(g, c)}
                          question="Remover a proteção deste exemplar?"
                          note={`Ele volta a ficar sem marcação; não é disponibilizado${g.copies.length > 1 ? ". Os outros desta carta continuam protegidos" : ""}.`}
                          confirmLabel="Remover proteção"
                          busy={false}
                          onConfirm={() => void unprotect(g, c)}
                          onCancel={() => setSingle(SINGLE_IDLE)}
                        />
                      ) : (
                        <Button
                          type="button"
                          size="sm"
                          variant="ghost"
                          disabled={single.busy}
                          onClick={() => setSingle({ ...SINGLE_IDLE, id: c.id })}
                          aria-label={`Remover proteção: ${copyIdentity(g, c)}`}
                        >
                          {single.busy && single.id === c.id ? <Loader2 className="h-3.5 w-3.5 animate-spin" aria-hidden="true" /> : null}
                          Remover proteção
                        </Button>
                      )
                    }
                  />
                ),
              )}
            </ul>
          )}
          {filtered.length > visible ? (
            <Button type="button" variant="ghost" size="sm" onClick={() => setVisible((v) => v + VISIBLE_STEP)}>
              Mostrar mais {formatCount(Math.min(VISIBLE_STEP, filtered.length - visible))} cartas
            </Button>
          ) : null}
          {bulk ? (
            <div className="sticky bottom-0 -mx-1 mt-auto space-y-2 border-t border-border bg-surface px-1 pt-3">
              {confirming ? (
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <span className="text-sm text-foreground">Retirar da troca {pluralize(ids.length, "exemplar", "exemplares")}?</span>
                  <div className="flex gap-2">
                    <Button type="button" variant="ghost" onClick={() => setConfirming(false)}>
                      Cancelar
                    </Button>
                    <Button type="button" variant="outline" onClick={() => void run(ids)}>
                      Confirmar
                    </Button>
                  </div>
                </div>
              ) : (
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <span className="text-sm text-foreground" aria-live="polite">
                    {pluralize(ids.length, "exemplar selecionado", "exemplares selecionados")}
                  </span>
                  <Button type="button" variant="outline" disabled={ids.length === 0} onClick={() => setConfirming(true)}>
                    Retirar da troca
                  </Button>
                </div>
              )}
            </div>
          ) : null}
        </>
      )}
    </>
  );
}

// ---------------------------------------------------------------- Avisos

function NoticesTab({ onChanged }: { onChanged: () => Promise<void> }) {
  const [rows, setRows] = useState<Array<RevocationRow & { detail: CopyDetail | null }> | null>(null);
  const [error, setError] = useState<TradeErrorCode | null>(null);
  const [busy, setBusy] = useState<string | "all" | null>(null);

  const load = useCallback(async () => {
    setError(null);
    const r = await readTradeRevocations().catch(() => ({ ok: false as const, code: "UNAVAILABLE" as const }));
    if (!r.ok) return setError(r.code);
    const details = new Map<string, CopyDetail>();
    for (const part of chunk(r.rows.map((x) => x.id))) {
      const d = await readTradeDetails(part).catch(() => ({ ok: false as const, code: "UNAVAILABLE" as const }));
      if (!d.ok) return setError(d.code);
      for (const x of d.details) details.set(x.id, x);
    }
    setRows(r.rows.map((x) => ({ ...x, detail: details.get(x.id) ?? null })));
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  async function dismiss(id: string | null) {
    setBusy(id ?? "all");
    const r = await dismissTradeRevocations(id ? [id] : null).catch(() => ({ ok: false as const, code: "UNAVAILABLE" as const }));
    setBusy(null);
    if (!r.ok) return setError(r.code);
    setRows((prev) => (id ? (prev ?? []).filter((x) => x.id !== id) : []));
    await onChanged();
  }

  if (error) return <ErrorBox code={error} onRetry={() => void load()} />;
  if (!rows) return <LoadingLine text="Carregando avisos…" />;
  if (rows.length === 0) return <p className="py-6 text-center text-sm text-muted-foreground">Nenhum aviso.</p>;

  const date = new Intl.DateTimeFormat("pt-BR", { day: "2-digit", month: "2-digit", year: "numeric" });
  return (
    <>
      <div className="flex items-center justify-between gap-2">
        <p className="text-sm text-muted-foreground">Exemplares que saíram da troca sozinhos ao serem organizados. Nada volta automaticamente.</p>
        <Button type="button" size="sm" variant="ghost" disabled={busy !== null} onClick={() => void dismiss(null)}>
          Dispensar todos
        </Button>
      </div>
      <ul className="divide-y divide-border/60">
        {rows.map((r) => {
          const d = r.detail;
          const number = d ? formatCollectorNumber(d.number, d.total) : "";
          return (
            <li key={r.id} className="flex items-center gap-3 py-3">
              <span className={cn(styles.art, "block w-10 shrink-0")}>
                <CardArt src={d?.imageUrl ?? null} alt="" name={d?.cardName ?? "Carta"} caption={number} sizes="2.5rem" />
              </span>
              <div className="min-w-0 flex-1">
                <p className="truncate text-sm font-medium text-foreground">{d?.cardName ?? "Exemplar"}</p>
                <p className="text-xs text-muted-foreground">
                  {REVOCATION_REASON[r.reason]}
                  {r.revokedAt ? ` · ${date.format(new Date(r.revokedAt))}` : null}
                </p>
              </div>
              <Button type="button" size="sm" variant="ghost" disabled={busy !== null} onClick={() => void dismiss(r.id)}>
                {busy === r.id ? <Loader2 className="h-3.5 w-3.5 animate-spin" aria-hidden="true" /> : null}
                Entendi
              </Button>
            </li>
          );
        })}
      </ul>
    </>
  );
}

// ---------------------------------------------------------------- peças

function RunResult({
  action,
  summary,
  onRetry,
  onRefresh,
  onDone,
  primary,
}: {
  action: TradeAction;
  summary: RunSummary;
  onRetry: () => void;
  onRefresh: () => void;
  onDone: () => void;
  primary?: ReactNode;
}) {
  const allDone = summary.done === summary.batches;
  const stale = summary.firstError === "PHYSICAL_CARD_NOT_FOUND";
  return (
    <div aria-live="polite" className="space-y-3">
      {summary.done > 0 ? <InlineFeedback tone={allDone ? "success" : "warning"}>{resultSentence(action, summary.totals)}.</InlineFeedback> : null}
      {!allDone ? (
        <div className="space-y-2 rounded-md border border-warning/40 bg-warning/10 p-3 text-sm">
          <p className="flex items-start gap-2 text-foreground">
            <AlertTriangle className="mt-0.5 h-4 w-4 shrink-0 text-warning" aria-hidden="true" />
            <span>
              {summary.done > 0 ? `${pluralize(summary.done, "lote confirmado", "lotes confirmados")}; ` : null}
              {pluralize(summary.batches - summary.done, "lote não foi aplicado", "lotes não foram aplicados")} ({pluralize(summary.remainingIds.length, "exemplar", "exemplares")}).
              {summary.firstError ? ` ${TRADE_ERROR_MESSAGES[summary.firstError]}` : null}
            </span>
          </p>
          <div className="flex flex-wrap gap-2">
            {stale ? (
              <Button type="button" size="sm" variant="outline" onClick={onRefresh}>
                Atualizar prévia
              </Button>
            ) : (
              <Button type="button" size="sm" variant="outline" onClick={onRetry}>
                Tentar de novo os pendentes
              </Button>
            )}
          </div>
        </div>
      ) : null}
      <div className="flex flex-wrap justify-end gap-2">
        <Button type="button" variant="ghost" onClick={onDone}>
          Concluir
        </Button>
        {primary}
      </div>
    </div>
  );
}

function Progress({ value, max }: { value: number; max: number }) {
  return (
    <div role="progressbar" aria-valuemin={0} aria-valuemax={max} aria-valuenow={value} className="h-1.5 overflow-hidden rounded-full bg-surface-muted">
      <div className="h-full bg-primary transition-[width] motion-reduce:transition-none" style={{ width: `${max ? (value / max) * 100 : 0}%` }} />
    </div>
  );
}

function LoadingLine({ text }: { text: string }) {
  return (
    <p className="flex items-center gap-2 py-4 text-sm text-muted-foreground" role="status">
      <Loader2 className="h-4 w-4 animate-spin motion-reduce:animate-none" aria-hidden="true" />
      {text}
    </p>
  );
}

function ErrorBox({ code, onRetry }: { code: TradeErrorCode; onRetry: () => void }) {
  return (
    <div className="space-y-2">
      <InlineFeedback tone="error">{TRADE_ERROR_MESSAGES[code]}</InlineFeedback>
      <Button type="button" size="sm" variant="outline" onClick={onRetry}>
        Tentar de novo
      </Button>
    </div>
  );
}

function InfoBox({ icon, children }: { icon: ReactNode; children: ReactNode }) {
  return (
    <p className="flex items-start gap-2 rounded-md bg-surface-muted/60 px-3 py-2 text-xs text-muted-foreground">
      <span className="mt-0.5 shrink-0">{icon}</span>
      <span>{children}</span>
    </p>
  );
}
