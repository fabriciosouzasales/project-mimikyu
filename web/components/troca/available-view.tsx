"use client";

// CI-02B-4a — "Disponíveis para troca": gestão permanente dos exemplares físicos que o colecionador disponibilizou.
//
// Mesmo palco da Lista de desejos (cabeçalho, indicadores, barra, grade, modo "Selecionar" com barra inferior,
// estados). Cada cartão é uma carta + variante + idioma; ao abrir, os exemplares físicos aparecem um a um.
// Regras: a leitura é a 5421 (só consulta); toda mudança passa pela ação canônica da 5419 (set_my_trade_classification):
// - Retirar da troca: individual (no detalhe) ou em massa (seleção EXPRESSA desta página, começa vazia), sempre com
//   confirmação, em lotes de até 500, mostrando as contagens efetivas e a falha parcial;
// - "Não negociar": só um exemplar por vez, com confirmação; os outros do grupo não mudam.
// Nada é automático e nada fica visível a terceiros (a descoberta da Rede continua fechada).

import * as DialogPrimitive from "@radix-ui/react-dialog";
import { AlertCircle, ArrowLeftRight, Check, CheckSquare, Layers, Loader2, LogOut, SearchX, ShieldCheck, X } from "lucide-react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useRef, useState, useTransition } from "react";
import { applyTradeBatch } from "@/app/colecoes/acervo/trade-actions";
import { CARD_GRID_SIZES as GRID_SIZES, CardArt } from "@/components/colecoes/acervo/card-art";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import selectionStyles from "@/components/colecoes/acervo/acervo-selection.module.css";
import colecoesStyles from "@/components/colecoes/colecoes/colecoes.module.css";
import regionStyles from "@/components/colecoes/colecoes/library-modes.module.css";
import favStyles from "@/components/favorites/card-favorite.module.css";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { InlineFeedback } from "@/components/ui/feedback";
import wishStyles from "@/components/wishlist/wishlist.module.css";
import { formatCount } from "@/lib/colecoes/acervo";
import { cardConditionLabel } from "@/lib/colecoes/card-condition";
import {
  type CopySelection,
  type TradeFacets,
  type TradeGroup,
  type TradeGroupCopy,
  type TradeGroupFilters,
  type TradeGroupTotals,
  AVAILABLE_PATH,
  availableKpis,
  conditionSummary,
  copyLabel,
  effectiveSelection,
  emptyCopySelection,
  groupSelectionState,
  hasActiveTradeGroupFilters,
  pageCopyIds,
  setSelectedCopies,
  toggleGroupSelection,
  tradeGroupsHref,
  tradeResultSummary,
  withdrawQuestion,
} from "@/lib/troca/groups";
import { type BatchState, type TradeAction, type TradeErrorCode, TRADE_ERROR_MESSAGES, chunk, resultSentence, summarizeRun, tradeLanguageLabel } from "@/lib/troca/trade";
import { cn } from "@/lib/utils";
import { runBatches } from "./trade-controls";
import { TradeFilterChips, TradeToolbar } from "./trade-toolbar";

/** Grupo pronto para a tela (legenda e imagem resolvidas no servidor). */
export type TradeGroupView = TradeGroup & { caption: string; imageUrl: string | null };

type Notice = { tone: "success" | "error"; text: string; retryIds?: string[] };
type Bulk = { phase: "confirm" } | { phase: "running"; states: BatchState[]; batches: number };

const NOTICE_MS = 8000;

export function AvailableTradeView({
  groups,
  totals,
  facets,
  filters,
  page,
  totalPages,
}: {
  /** `null` = leitura indisponível. */
  groups: TradeGroupView[] | null;
  totals: TradeGroupTotals | null;
  /** Indicadores e opções do estado inteiro; `null` = indisponível (a barra some). */
  facets: TradeFacets | null;
  filters: TradeGroupFilters;
  page: number;
  totalPages: number;
}) {
  const router = useRouter();
  const [, startRefresh] = useTransition();
  const scope = tradeGroupsHref(AVAILABLE_PATH, filters, page);
  const [selecting, setSelecting] = useState(false);
  const [selection, setSelection] = useState<{ scope: string; ids: CopySelection }>(() => ({ scope, ids: emptyCopySelection() }));
  const [bulk, setBulk] = useState<Bulk | null>(null);
  const [notice, setNotice] = useState<Notice | null>(null);
  const [openKey, setOpenKey] = useState<string | null>(null);
  const barRef = useRef<HTMLDivElement>(null);

  // Página, busca ou filtro diferentes → seleção recomeça VAZIA (nunca carrega exemplares de outra consulta).
  if (selection.scope !== scope) {
    setSelection({ scope, ids: emptyCopySelection() });
    setSelecting(false);
    setBulk(null);
  }
  useEffect(() => {
    if (selecting) barRef.current?.focus();
  }, [selecting]);
  useEffect(() => {
    if (!notice || notice.tone !== "success") return;
    const t = setTimeout(() => setNotice(null), NOTICE_MS);
    return () => clearTimeout(t);
  }, [notice]);

  const filtered = hasActiveTradeGroupFilters(filters);
  const list = groups ?? [];
  const selectedIds = effectiveSelection(selection.ids, list);
  const selectedCount = selectedIds.length;
  const pageIds = pageCopyIds(list);
  const allPage = pageIds.length > 0 && selectedCount === pageIds.length;
  const totalAvailable = facets?.copies ?? null;
  const hasAny = filtered ? (totalAvailable ?? 1) > 0 : (totals?.groups ?? 0) > 0;
  const showToolbar = facets !== null && (filtered || (groups !== null && (totals?.groups ?? 0) > 0));
  const openGroup = openKey ? (list.find((g) => g.key === openKey) ?? null) : null;
  // A carta saiu da página depois de uma ação (releitura): o detalhe fecha sozinho.
  if (openKey && groups !== null && !openGroup) setOpenKey(null);

  function setIds(ids: CopySelection) {
    setSelection({ scope, ids });
  }
  function refresh() {
    startRefresh(() => router.refresh());
  }
  function startSelecting() {
    setNotice(null);
    setIds(emptyCopySelection());
    setSelecting(true);
  }
  function stopSelecting() {
    setSelecting(false);
    setBulk(null);
    setIds(emptyCopySelection());
  }

  async function withdraw(ids: string[]) {
    if (ids.length === 0) return;
    const batches = chunk(ids);
    setBulk({ phase: "running", states: batches.map(() => ({ status: "pending" })), batches: batches.length });
    const states = await runBatches(batches, "WITHDRAW", (s) => setBulk({ phase: "running", states: s, batches: batches.length }));
    const summary = summarizeRun(batches, states);
    setBulk(null);
    if (summary.done > 0) refresh();
    if (summary.failed === 0 && summary.pending === 0) {
      setNotice({ tone: "success", text: `${resultSentence("WITHDRAW", summary.totals)}.` });
      setSelecting(false);
      setIds(emptyCopySelection());
    } else {
      const done = summary.done > 0 ? `${resultSentence("WITHDRAW", summary.totals)}. ` : "";
      setNotice({
        tone: "error",
        text: `${done}${summary.remainingIds.length} não ${summary.remainingIds.length === 1 ? "foi confirmado" : "foram confirmados"}: ${TRADE_ERROR_MESSAGES[summary.firstError ?? "UNAVAILABLE"]}`,
        retryIds: summary.remainingIds,
      });
      // A seleção fica só com o que não foi confirmado (o que saiu da troca some da página na releitura).
      setIds(new Set(summary.remainingIds));
    }
  }

  return (
    <div className={acervoStyles.root}>
      <header className={`${acervoStyles.hero} ${colecoesStyles.libraryHero}`}>
        <div className={acervoStyles.stageGlow} aria-hidden="true" />
        <HeroTrade />
        {hasAny && totalAvailable !== null ? (
          <span className={acervoStyles.numeral} aria-hidden="true">
            {formatCount(totalAvailable)}
          </span>
        ) : null}
        <div className={acervoStyles.heroContent}>
          <h1 className={acervoStyles.title}>Disponíveis para troca</h1>
          <p className={acervoStyles.lede}>Os exemplares que você separou para trocar. Só você vê: a Rede ainda não está aberta.</p>
        </div>
        {hasAny ? (
          <div className={acervoStyles.heroRow}>
            <TradeLedger facets={facets} />
          </div>
        ) : null}
      </header>

      <div className={showToolbar ? `${regionStyles.region} ${acervoStyles.workspace}` : regionStyles.region}>
        {showToolbar && facets ? (
          <>
            <TradeToolbar path={AVAILABLE_PATH} filters={filters} facets={facets} />
            <TradeFilterChips path={AVAILABLE_PATH} filters={filters} facets={facets} />
            {filtered && totals ? (
              // Do conjunto filtrado inteiro (totais da 5421), nunca só da página.
              <p className={acervoStyles.resultCount} aria-live="polite">
                {tradeResultSummary(totals, formatCount)}
              </p>
            ) : null}
          </>
        ) : null}

        {groups === null ? (
          <section className={acervoStyles.state} aria-labelledby="troca-erro">
            <div className={`${acervoStyles.stateIcon} ${acervoStyles.stateIconDanger}`} aria-hidden="true">
              <AlertCircle className="h-6 w-6" />
            </div>
            <h2 id="troca-erro" className={acervoStyles.stateTitle}>
              {filtered ? "Não foi possível aplicar os filtros agora" : "Não foi possível carregar suas cartas para troca"}
            </h2>
            <p className={acervoStyles.stateText}>Nada mudou nas suas cartas. Recarregue a página para tentar de novo.</p>
            <div className={acervoStyles.stateActions}>
              <Button asChild variant="outline" className={acervoStyles.stateAction}>
                <a href={scope}>Tentar novamente</a>
              </Button>
            </div>
          </section>
        ) : list.length === 0 && page === 1 && filtered ? (
          <section className={acervoStyles.state} aria-labelledby="troca-sem-resultado">
            <div className={acervoStyles.stateIcon} aria-hidden="true">
              <SearchX className="h-6 w-6" />
            </div>
            <h2 id="troca-sem-resultado" className={acervoStyles.stateTitle}>
              Nenhum exemplar encontrado
            </h2>
            <p className={acervoStyles.stateText}>
              {filters.query ? `Nenhuma carta disponível corresponde a “${filters.query}” com esses filtros.` : "Nenhuma carta disponível corresponde a esses filtros."}
            </p>
            <div className={acervoStyles.stateActions}>
              <Button asChild variant="outline" className={acervoStyles.stateAction}>
                <Link href={AVAILABLE_PATH} scroll={false}>
                  Limpar filtros
                </Link>
              </Button>
            </div>
          </section>
        ) : list.length === 0 && page === 1 ? (
          <section className={acervoStyles.state} aria-labelledby="troca-vazio">
            <div className={acervoStyles.stateIcon} aria-hidden="true">
              <ArrowLeftRight className="h-6 w-6" />
            </div>
            <h2 id="troca-vazio" className={acervoStyles.stateTitle}>
              Nenhuma carta disponível para troca
            </h2>
            <p className={acervoStyles.stateText}>
              No Meu acervo, toque em “Troca” e escolha os exemplares que quer oferecer. Eles aparecem aqui, só para você.
            </p>
            <div className={acervoStyles.stateActions}>
              <Button asChild className={acervoStyles.stateAction}>
                <Link href="/colecoes/acervo">
                  <Layers className="h-4 w-4" aria-hidden="true" />
                  Ir para o Meu acervo
                </Link>
              </Button>
            </div>
          </section>
        ) : list.length === 0 ? (
          <section className={acervoStyles.state} aria-labelledby="troca-pagina-vazia">
            <h2 id="troca-pagina-vazia" className={acervoStyles.stateTitle}>
              Esta página não tem cartas
            </h2>
            <p className={acervoStyles.stateText}>Suas cartas para troca mudaram desde a última visita.</p>
            <div className={acervoStyles.stateActions}>
              <Button asChild variant="outline" className={acervoStyles.stateAction}>
                <Link href={tradeGroupsHref(AVAILABLE_PATH, filters)}>Voltar ao início</Link>
              </Button>
            </div>
          </section>
        ) : (
          <>
            {!selecting ? (
              <div className={wishStyles.selectRow}>
                <Button variant="outline" size="sm" className={selectionStyles.toggle} onClick={startSelecting}>
                  <CheckSquare className="mr-1.5 h-3.5 w-3.5" aria-hidden="true" />
                  Selecionar
                </Button>
              </div>
            ) : null}
            <ul className={acervoStyles.grid} aria-label="Suas cartas disponíveis para troca" data-selecting={selecting || undefined}>
              {list.map((g) => (
                <GroupTile
                  key={g.key}
                  group={g}
                  selecting={selecting}
                  state={groupSelectionState(selection.ids, g)}
                  onToggle={() => setIds(toggleGroupSelection(selection.ids, g))}
                  onOpen={() => setOpenKey(g.key)}
                />
              ))}
            </ul>

            {selecting ? (
              <div ref={barRef} tabIndex={-1} role="region" aria-label="Seleção de exemplares" className={selectionStyles.bar}>
                <div className={selectionStyles.barMain}>
                  <p className={selectionStyles.count} aria-live="polite" aria-atomic="true">
                    {selectedCount === 0
                      ? "Marque as cartas desta página"
                      : selectedCount === 1
                        ? "1 exemplar selecionado"
                        : `${formatCount(selectedCount)} exemplares selecionados`}
                  </p>
                  <div className={selectionStyles.actions}>
                    <Button variant="ghost" size="sm" onClick={() => setIds(allPage ? emptyCopySelection() : setSelectedCopies(emptyCopySelection(), pageIds, true))}>
                      {allPage ? "Desmarcar esta página" : "Selecionar esta página"}
                    </Button>
                    {selectedCount > 0 ? (
                      <Button variant="ghost" size="sm" onClick={() => setIds(emptyCopySelection())}>
                        Limpar
                      </Button>
                    ) : null}
                    <Button
                      size="sm"
                      className="aria-disabled:pointer-events-none aria-disabled:opacity-50"
                      aria-disabled={selectedCount === 0 || undefined}
                      onClick={() => selectedCount > 0 && setBulk({ phase: "confirm" })}
                    >
                      <LogOut className="mr-1.5 h-3.5 w-3.5" aria-hidden="true" />
                      Retirar{selectedCount > 0 ? ` (${formatCount(selectedCount)})` : ""}
                    </Button>
                    <Button variant="outline" size="sm" onClick={stopSelecting} aria-label="Sair da seleção">
                      <X className="h-3.5 w-3.5 sm:mr-1.5" aria-hidden="true" />
                      <span className="max-sm:sr-only">Sair</span>
                    </Button>
                  </div>
                </div>
              </div>
            ) : null}

            {totalPages > 1 ? (
              <nav className={acervoStyles.pagination} aria-label="Páginas das cartas disponíveis para troca">
                {page > 1 ? (
                  <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
                    <Link href={tradeGroupsHref(AVAILABLE_PATH, filters, page - 1)}>Anterior</Link>
                  </Button>
                ) : null}
                <span>
                  Página {page} de {totalPages}
                </span>
                {page < totalPages ? (
                  <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
                    <Link href={tradeGroupsHref(AVAILABLE_PATH, filters, page + 1)}>Próxima</Link>
                  </Button>
                ) : null}
              </nav>
            ) : null}
          </>
        )}
      </div>

      <Dialog open={bulk !== null} onOpenChange={(open) => !open && bulk?.phase === "confirm" && setBulk(null)}>
        <DialogContent
          hideClose={bulk?.phase === "running"}
          onEscapeKeyDown={(e) => bulk?.phase === "running" && e.preventDefault()}
          onInteractOutside={(e) => bulk?.phase === "running" && e.preventDefault()}
        >
          <DialogHeader>
            <DialogTitle>{withdrawQuestion(selectedCount)}</DialogTitle>
            <DialogDescription>
              Saem da troca só os exemplares marcados nesta página; eles continuam no seu acervo, sem marcação, e você pode
              disponibilizá-los de novo quando quiser. Coleções e fichários não mudam.
            </DialogDescription>
          </DialogHeader>
          {bulk?.phase === "running" ? (
            <p className="flex items-center gap-2 text-sm text-muted-foreground" aria-live="polite">
              <Loader2 className="h-4 w-4 animate-spin motion-reduce:animate-none" aria-hidden="true" />
              {bulk.batches > 1
                ? `Enviando lote ${Math.min(bulk.states.filter((s) => s.status === "done" || s.status === "failed").length + 1, bulk.batches)} de ${bulk.batches}…`
                : "Retirando…"}
            </p>
          ) : null}
          <DialogFooter className="mt-4">
            <Button type="button" variant="outline" size="sm" disabled={bulk?.phase === "running"} onClick={() => setBulk(null)}>
              Cancelar
            </Button>
            <Button type="button" size="sm" disabled={bulk?.phase === "running" || selectedCount === 0} onClick={() => void withdraw(selectedIds)}>
              {selectedCount === 1 ? "Retirar exemplar" : `Retirar ${formatCount(selectedCount)} exemplares`}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      {openGroup ? (
        <GroupSheet
          group={openGroup}
          onClose={() => setOpenKey(null)}
          onDone={(text) => {
            setNotice({ tone: "success", text });
            refresh();
          }}
        />
      ) : null}

      {notice ? (
        <div className="pointer-events-none sticky bottom-4 z-20 mt-6 flex justify-center">
          <div className="pointer-events-auto max-w-md bg-surface shadow-lg" role={notice.tone === "error" ? "alert" : "status"}>
            <InlineFeedback tone={notice.tone}>
              <span className={wishStyles.notice}>
                <span className={wishStyles.undo}>
                  {notice.text}
                  {notice.retryIds && notice.retryIds.length > 0 ? (
                    <Button type="button" variant="outline" size="sm" onClick={() => void withdraw(notice.retryIds!)}>
                      Tentar de novo
                    </Button>
                  ) : null}
                </span>
                <Button type="button" variant="ghost" size="icon-sm" aria-label="Fechar aviso" title="Fechar" onClick={() => setNotice(null)}>
                  <X className="h-3.5 w-3.5" aria-hidden="true" />
                </Button>
              </span>
            </InlineFeedback>
          </div>
        </div>
      ) : null}
    </div>
  );
}

// ---------------------------------------------------------------- cartão

function GroupTile({
  group: g,
  selecting,
  state,
  onToggle,
  onOpen,
}: {
  group: TradeGroupView;
  selecting: boolean;
  state: "all" | "some" | "none";
  onToggle: () => void;
  onOpen: () => void;
}) {
  const language = tradeLanguageLabel(g.language);
  const tags = [g.variantLabel, g.rarityName, language].filter(Boolean) as string[];
  const count = g.copyCount;
  const partial = g.copyCount < g.stateCopyCount;
  const accessible = `${g.cardName} · ${g.caption} · ${tags.join(" · ")} · ${count === 1 ? "1 exemplar" : `${count} exemplares`} (${conditionSummary(g.copies)})`;
  const checkboxId = `troca-sel-${g.key}`;
  return (
    <li className={`${acervoStyles.tileSlot} ${wishStyles.wishHost}`} data-selected={(selecting && state !== "none") || undefined}>
      {selecting ? (
        // Marcar a carta marca SÓ os exemplares mostrados (os que atendem aos filtros ativos).
        <label htmlFor={checkboxId} className={wishStyles.selectHit}>
          <input
            id={checkboxId}
            type="checkbox"
            className={wishStyles.selectInput}
            checked={state === "all"}
            ref={(el) => {
              if (el) el.indeterminate = state === "some";
            }}
            onChange={onToggle}
            aria-label={`Selecionar ${accessible}`}
          />
          <span className={`${selectionStyles.mark} ${wishStyles.selectMark}`} aria-hidden="true">
            {state === "all" ? <Check className="h-3.5 w-3.5" strokeWidth={3} /> : state === "some" ? <span className="block h-0.5 w-2.5 rounded bg-current" /> : null}
          </span>
        </label>
      ) : null}
      <button type="button" className={cn(acervoStyles.tile, "w-full text-left")} onClick={onOpen} aria-label={`Ver exemplares: ${accessible}`} tabIndex={selecting ? -1 : 0}>
        <div className={count > 1 ? `${acervoStyles.artWrap} ${acervoStyles.stack}` : acervoStyles.artWrap}>
          <div className={acervoStyles.art}>
            <CardArt src={g.imageUrl} alt="" name={g.cardName} caption={g.caption} sizes={GRID_SIZES} />
          </div>
        </div>
        <div className={acervoStyles.meta} aria-hidden="true">
          <div className={acervoStyles.nameRow}>
            <div className={acervoStyles.name} title={g.cardName}>
              {g.cardName}
            </div>
            {count > 1 ? <span className={acervoStyles.qtyInline}>×{formatCount(count)}</span> : null}
          </div>
          <div className={acervoStyles.sub}>
            <span>{g.caption}</span>
          </div>
          <div className={wishStyles.tagRow}>
            {tags.map((t) => (
              <span key={t} className={acervoStyles.tag}>
                {t}
              </span>
            ))}
          </div>
          <div className="mt-1 text-xs text-muted-foreground">
            {conditionSummary(g.copies)}
            {partial ? ` · ${g.copyCount} de ${g.stateCopyCount} no filtro` : ""}
          </div>
        </div>
      </button>
    </li>
  );
}

// ---------------------------------------------------------------- exemplares de uma carta

type Pending = { id: string; action: Extract<TradeAction, "WITHDRAW" | "PROTECT"> } | null;

function GroupSheet({ group: g, onClose, onDone }: { group: TradeGroupView; onClose: () => void; onDone: (text: string) => void }) {
  const [pending, setPending] = useState<Pending>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<TradeErrorCode | null>(null);

  async function confirm() {
    if (!pending || busy) return;
    setBusy(true);
    setError(null);
    let r: Awaited<ReturnType<typeof applyTradeBatch>>;
    try {
      r = await applyTradeBatch([pending.id], pending.action);
    } catch {
      r = { ok: false, code: "UNAVAILABLE" };
    }
    setBusy(false);
    const c = g.copies.find((x) => x.id === pending.id);
    const who = c ? `${g.cardName} · ${copyLabel(g, c)}` : g.cardName;
    if (r.ok) {
      setPending(null);
      onDone(r.counts.changed === 1 ? `${who}: ${pending.action === "PROTECT" ? "protegido (não negociar)" : "retirado da troca"}.` : `${who}: ${resultSentence(pending.action, r.counts)}.`);
    } else setError(r.code);
  }

  return (
    <DialogPrimitive.Root open onOpenChange={(next) => !next && !busy && onClose()}>
      <DialogPrimitive.Portal>
        <DialogPrimitive.Overlay className={acervoStyles.overlay} />
        <DialogPrimitive.Content
          className={cn(acervoStyles.drawer, "md:w-[min(32rem,100%)]")}
          aria-describedby={undefined}
          onEscapeKeyDown={(e) => busy && e.preventDefault()}
          onPointerDownOutside={(e) => busy && e.preventDefault()}
        >
          <div className={acervoStyles.drawerHeader}>
            <DialogPrimitive.Title className="text-sm font-medium text-foreground">Exemplares para troca</DialogPrimitive.Title>
            <DialogPrimitive.Close
              className="flex h-11 w-11 items-center justify-center rounded-md text-muted-foreground transition-colors hover:bg-surface-muted hover:text-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring md:h-9 md:w-9"
              aria-label="Fechar"
            >
              <X className="h-4 w-4" aria-hidden="true" />
            </DialogPrimitive.Close>
          </div>
          <div className={cn(acervoStyles.drawerBody, "flex flex-col gap-4")}>
            <div className="flex gap-4">
              <div className={cn(acervoStyles.art, "w-24 shrink-0")}>
                <CardArt src={g.imageUrl} alt="" name={g.cardName} caption={g.caption} sizes="96px" />
              </div>
              <div className="min-w-0 space-y-1">
                <p className="text-base font-semibold text-foreground">{g.cardName}</p>
                <p className="text-sm text-muted-foreground">
                  {g.setName} · {g.caption}
                </p>
                <p className="text-xs text-muted-foreground">
                  {[g.variantLabel, g.rarityName, tradeLanguageLabel(g.language)].filter(Boolean).join(" · ")}
                </p>
                <p className="text-xs text-muted-foreground">
                  {g.copyCount === 1 ? "1 exemplar disponível" : `${g.copyCount} exemplares disponíveis`}
                  {g.copyCount < g.stateCopyCount ? ` neste filtro (${g.stateCopyCount} no total)` : ""}
                </p>
              </div>
            </div>

            {error ? <InlineFeedback tone="error">{TRADE_ERROR_MESSAGES[error]}</InlineFeedback> : null}

            <ul className="divide-y divide-border/60" aria-label="Exemplares físicos">
              {g.copies.map((c) => (
                <CopyRow
                  key={c.id}
                  group={g}
                  copy={c}
                  pending={pending?.id === c.id ? pending.action : null}
                  busy={busy}
                  onAsk={(action) => {
                    setError(null);
                    setPending({ id: c.id, action });
                  }}
                  onCancel={() => setPending(null)}
                  onConfirm={() => void confirm()}
                />
              ))}
            </ul>
            <p className="text-xs text-muted-foreground">
              Cada ação vale só para o exemplar escolhido; os outros desta carta não mudam. Ninguém vê suas cartas: a Rede
              ainda não está aberta.
            </p>
          </div>
        </DialogPrimitive.Content>
      </DialogPrimitive.Portal>
    </DialogPrimitive.Root>
  );
}

function CopyRow({
  group: g,
  copy: c,
  pending,
  busy,
  onAsk,
  onCancel,
  onConfirm,
}: {
  group: TradeGroupView;
  copy: TradeGroupCopy;
  pending: "WITHDRAW" | "PROTECT" | null;
  busy: boolean;
  onAsk: (action: "WITHDRAW" | "PROTECT") => void;
  onCancel: () => void;
  onConfirm: () => void;
}) {
  const label = copyLabel(g, c);
  const condition = cardConditionLabel(c.condition);
  const since = formatDate(c.classifiedAt);
  return (
    <li className="py-3">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="min-w-0">
          <p className="text-sm font-medium text-foreground">{label}</p>
          <p className="text-xs text-muted-foreground">
            {condition?.name ?? c.condition}
            {since ? ` · disponível desde ${since}` : ""}
          </p>
        </div>
        {pending === null ? (
          <div className="flex gap-1">
            <Button type="button" size="sm" variant="ghost" disabled={busy} onClick={() => onAsk("WITHDRAW")} aria-label={`Retirar da troca: ${g.cardName} · ${label}`}>
              <LogOut className="h-3.5 w-3.5" aria-hidden="true" />
              <span className="hidden sm:inline">Retirar</span>
            </Button>
            <Button type="button" size="sm" variant="ghost" disabled={busy} onClick={() => onAsk("PROTECT")} aria-label={`Não negociar: ${g.cardName} · ${label}`}>
              <ShieldCheck className="h-3.5 w-3.5" aria-hidden="true" />
              <span className="hidden sm:inline">Não negociar</span>
            </Button>
          </div>
        ) : null}
      </div>
      {pending !== null ? (
        <div className="mt-2 rounded-lg border border-border bg-surface-muted/40 p-3" role="group" aria-label="Confirmar">
          <p className="text-sm font-medium text-foreground">
            {pending === "WITHDRAW" ? "Retirar este exemplar da troca?" : "Não negociar este exemplar?"}
          </p>
          <p className="mt-1 text-xs text-muted-foreground">
            {g.cardName} · {g.caption} · {tradeLanguageLabel(g.language)} · {label}.{" "}
            {pending === "WITHDRAW"
              ? "Ele continua no seu acervo, sem marcação."
              : "Ele sai da troca e fica protegido como não negociável até você remover a proteção."}
          </p>
          <div className="mt-2 flex justify-end gap-2">
            <Button type="button" size="sm" variant="outline" disabled={busy} onClick={onCancel}>
              Cancelar
            </Button>
            <Button type="button" size="sm" disabled={busy} aria-busy={busy || undefined} onClick={onConfirm}>
              {busy ? <Loader2 className="h-3.5 w-3.5 animate-spin motion-reduce:animate-none" aria-hidden="true" /> : null}
              {pending === "WITHDRAW" ? "Retirar" : "Não negociar"}
            </Button>
          </div>
        </div>
      ) : null}
    </li>
  );
}

function formatDate(iso: string): string | null {
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? null : d.toLocaleDateString("pt-BR");
}

// ---------------------------------------------------------------- cabeçalho

function TradeLedger({ facets }: { facets: TradeFacets | null }) {
  return (
    <dl className={acervoStyles.ledger} aria-label="Resumo das cartas disponíveis para troca">
      {availableKpis(facets).map((kpi) => (
        <div
          key={kpi.key}
          className={[acervoStyles.ledgerItem, kpi.lead ? acervoStyles.ledgerLead : "", kpi.value === null ? favStyles.ledgerPending : ""].filter(Boolean).join(" ")}
        >
          <dt className={acervoStyles.ledgerLabel}>
            <span className={acervoStyles.ledgerName}>{kpi.name}</span>
            <span className={acervoStyles.ledgerHint}>{kpi.hint}</span>
          </dt>
          <dd className={acervoStyles.ledgerValue}>
            {kpi.value === null ? (
              <>
                <span aria-hidden="true">—</span>
                <span className="sr-only">indisponível</span>
              </>
            ) : (
              formatCount(kpi.value)
            )}
          </dd>
        </div>
      ))}
    </dl>
  );
}

/** Elemento cenográfico do palco: duas cartas trocando de lugar, em traço fino (mesmo desenho da Lista de desejos). */
function HeroTrade() {
  return (
    <svg className={colecoesStyles.heroShelf} viewBox="0 0 520 300" fill="none" aria-hidden="true" focusable="false">
      <g stroke="currentColor" strokeWidth="1.5" strokeLinejoin="round" strokeLinecap="round">
        <rect x="140" y="46" width="150" height="208" rx="12" transform="rotate(-10 215 150)" />
        <rect x="262" y="40" width="150" height="208" rx="12" transform="rotate(8 337 144)" />
        <path d="M232 22c40-18 86-18 124 4" />
        <path d="M346 14l12 12-16 6" />
        <path d="M300 282c-40 18-86 18-124-4" />
        <path d="M186 290l-12-12 16-6" />
      </g>
    </svg>
  );
}
