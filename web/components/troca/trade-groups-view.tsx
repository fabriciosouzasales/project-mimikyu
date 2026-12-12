"use client";

// CI-02B-4a/4b — páginas de gestão de troca: "Disponíveis para troca" e "Cartas protegidas", a mesma tela com
// regras próprias por estado (a primeira página feita, CI-02B-4a, é a referência; a 4b só troca textos e ações).
//
// Cartas protegidas: sem seleção nem ação em lote; cada exemplar oferece só "Remover proteção" (5419 UNPROTECT,
// com confirmação). Depois, se a 5419 disser que ele pode ser disponibilizado, a página OFERECE — com confirmação
// própria — "Disponibilizar para troca"; nunca automaticamente, nunca restaura a proteção.
//
// Mesmo palco da Lista de desejos (cabeçalho, indicadores, barra, grade, modo "Selecionar" com barra inferior,
// estados). Cada cartão é uma carta + variante + idioma; ao abrir, os exemplares físicos aparecem um a um.
// Regras: a leitura é a 5421 (só consulta); toda mudança passa pela ação canônica da 5419 (set_my_trade_classification):
// - Retirar da troca: individual (no detalhe) ou em massa (seleção EXPRESSA desta página, começa vazia), sempre com
//   confirmação, em lotes de até 500, mostrando as contagens efetivas e a falha parcial;
// - "Não negociar": só um exemplar por vez, com confirmação; os outros do grupo não mudam.
// Nada é automático e nada fica visível a terceiros (a descoberta da Rede continua fechada).

import * as DialogPrimitive from "@radix-ui/react-dialog";
import { AlertCircle, ArrowLeftRight, Check, CheckSquare, Layers, Loader2, LogOut, SearchX, ShieldCheck, ShieldOff, X } from "lucide-react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useRef, useState, useTransition } from "react";
import { applyTradeBatch, readTradeOverview, readTradeStates } from "@/app/colecoes/acervo/trade-actions";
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
  PROTECTED_PATH,
  makeAvailableOffer,
  stateKpis,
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
import { type BatchState, type TradeAction, type TradeErrorCode, type TradeState, TRADE_ERROR_MESSAGES, chunk, resultSentence, summarizeRun, tradeLanguageLabel } from "@/lib/troca/trade";
import { cn } from "@/lib/utils";
import { runBatches } from "./trade-controls";
import { TradeFilterChips, TradeToolbar } from "./trade-toolbar";

/** Grupo pronto para a tela (legenda e imagem resolvidas no servidor). */
export type TradeGroupView = TradeGroup & { caption: string; imageUrl: string | null };

type Notice = { tone: "success" | "error"; text: string; retryIds?: string[] };
type Bulk = { phase: "confirm" } | { phase: "running"; states: BatchState[]; batches: number };

const NOTICE_MS = 8000;

type Kind = TradeState;
const CFG: Record<Kind, {
  path: string;
  title: string;
  lede: string;
  gridLabel: string;
  pagesLabel: string;
  noun: string;
  copyOne: string;
  copyMany: string;
  sheetTitle: string;
  emptyTitle: string;
  emptyText: string;
  since: string;
}> = {
  AVAILABLE: {
    path: AVAILABLE_PATH,
    title: "Disponíveis para troca",
    lede: "Os exemplares que você separou para trocar. Só você vê: a Rede ainda não está aberta.",
    gridLabel: "Suas cartas disponíveis para troca",
    pagesLabel: "Páginas das cartas disponíveis para troca",
    noun: "disponível",
    copyOne: "exemplar disponível",
    copyMany: "exemplares disponíveis",
    sheetTitle: "Exemplares para troca",
    emptyTitle: "Nenhuma carta disponível para troca",
    emptyText: "No Meu acervo, toque em “Troca” e escolha os exemplares que quer oferecer. Eles aparecem aqui, só para você.",
    since: "disponível desde",
  },
  NOT_NEGOTIABLE: {
    path: PROTECTED_PATH,
    title: "Cartas protegidas",
    lede: "Os exemplares que você marcou para não negociar. Ficam fora da troca até você remover a proteção.",
    gridLabel: "Suas cartas protegidas",
    pagesLabel: "Páginas das cartas protegidas",
    noun: "protegida",
    copyOne: "exemplar protegido",
    copyMany: "exemplares protegidos",
    sheetTitle: "Exemplares protegidos",
    emptyTitle: "Nenhuma carta protegida",
    emptyText: "No Meu acervo, em “Troca”, use “Não negociar” num exemplar que você quer manter fora de qualquer troca. Ele aparece aqui.",
    since: "protegido desde",
  },
};

/** Depois de remover a proteção: oferta opcional de disponibilizar, confirmada à parte. */
type FollowUp = {
  id: string;
  who: string;
  phase: "checking" | "offer" | "confirm" | "running" | "blocked" | "done" | "failed";
  message?: string;
};

export function AvailableTradeView(props: Omit<Parameters<typeof TradeGroupsView>[0], "kind">) {
  return <TradeGroupsView kind="AVAILABLE" {...props} />;
}

export function ProtectedCardsView(props: Omit<Parameters<typeof TradeGroupsView>[0], "kind">) {
  return <TradeGroupsView kind="NOT_NEGOTIABLE" {...props} />;
}

function TradeGroupsView({
  kind,
  groups,
  totals,
  facets,
  filters,
  page,
  totalPages,
}: {
  kind: Kind;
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
  const cfg = CFG[kind];
  /** Seleção e ação em lote só existem em "Disponíveis para troca" (proteção é estritamente individual). */
  const bulkEnabled = kind === "AVAILABLE";
  const scope = tradeGroupsHref(cfg.path, filters, page);
  const [selecting, setSelecting] = useState(false);
  const [selection, setSelection] = useState<{ scope: string; ids: CopySelection }>(() => ({ scope, ids: emptyCopySelection() }));
  const [bulk, setBulk] = useState<Bulk | null>(null);
  const [notice, setNotice] = useState<Notice | null>(null);
  const [openKey, setOpenKey] = useState<string | null>(null);
  const [followUp, setFollowUp] = useState<FollowUp | null>(null);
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

  // ---- Cartas protegidas: depois de remover a proteção, pergunta à 5419 se ele pode ser disponibilizado.
  async function afterUnprotect(id: string, who: string) {
    setFollowUp({ id, who, phase: "checking" });
    const [states, overview] = await Promise.all([
      readTradeStates([id]).catch(() => null),
      readTradeOverview().catch(() => null),
    ]);
    const copy = states && states.ok ? (states.states.find((x) => x.id === id) ?? null) : null;
    const offer = makeAvailableOffer(copy, overview && overview.ok ? overview.overview.canOffer : null);
    setFollowUp((f) => (f?.id === id ? (offer.offer ? { ...f, phase: "offer" } : { ...f, phase: "blocked", message: offer.reason }) : f));
  }

  async function makeAvailable(f: FollowUp) {
    setFollowUp({ ...f, phase: "running" });
    let r: Awaited<ReturnType<typeof applyTradeBatch>>;
    try {
      r = await applyTradeBatch([f.id], "MAKE_AVAILABLE");
    } catch {
      r = { ok: false, code: "UNAVAILABLE" };
    }
    if (r.ok && r.counts.changed === 1) {
      setFollowUp({ ...f, phase: "done", message: `${f.who}: disponível para troca.` });
      refresh();
    } else {
      // Segunda operação falhou: ele continua SEM marcação (a proteção nunca é restaurada sozinha).
      const why = r.ok ? resultSentence("MAKE_AVAILABLE", r.counts) : TRADE_ERROR_MESSAGES[r.code];
      setFollowUp({ ...f, phase: "failed", message: `${f.who} continua sem marcação (nem protegido, nem disponível). ${why}` });
    }
  }

  return (
    <div className={acervoStyles.root}>
      <header className={`${acervoStyles.hero} ${colecoesStyles.libraryHero}`}>
        <div className={acervoStyles.stageGlow} aria-hidden="true" />
        {kind === "AVAILABLE" ? <HeroTrade /> : <HeroShield />}
        {hasAny && totalAvailable !== null ? (
          <span className={acervoStyles.numeral} aria-hidden="true">
            {formatCount(totalAvailable)}
          </span>
        ) : null}
        <div className={acervoStyles.heroContent}>
          <h1 className={acervoStyles.title}>{cfg.title}</h1>
          <p className={acervoStyles.lede}>{cfg.lede}</p>
        </div>
        {hasAny ? (
          <div className={acervoStyles.heroRow}>
            <TradeLedger facets={facets} kind={kind} />
          </div>
        ) : null}
      </header>

      <div className={showToolbar ? `${regionStyles.region} ${acervoStyles.workspace}` : regionStyles.region}>
        {showToolbar && facets ? (
          <>
            <TradeToolbar path={cfg.path} filters={filters} facets={facets} />
            <TradeFilterChips path={cfg.path} filters={filters} facets={facets} />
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
              {filtered ? "Não foi possível aplicar os filtros agora" : `Não foi possível carregar suas ${kind === "AVAILABLE" ? "cartas para troca" : "cartas protegidas"}`}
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
              {filters.query ? `Nenhuma carta ${cfg.noun} corresponde a “${filters.query}” com esses filtros.` : `Nenhuma carta ${cfg.noun} corresponde a esses filtros.`}
            </p>
            <div className={acervoStyles.stateActions}>
              <Button asChild variant="outline" className={acervoStyles.stateAction}>
                <Link href={cfg.path} scroll={false}>
                  Limpar filtros
                </Link>
              </Button>
            </div>
          </section>
        ) : list.length === 0 && page === 1 ? (
          <section className={acervoStyles.state} aria-labelledby="troca-vazio">
            <div className={acervoStyles.stateIcon} aria-hidden="true">
              {kind === "AVAILABLE" ? <ArrowLeftRight className="h-6 w-6" /> : <ShieldCheck className="h-6 w-6" />}
            </div>
            <h2 id="troca-vazio" className={acervoStyles.stateTitle}>
              {cfg.emptyTitle}
            </h2>
            <p className={acervoStyles.stateText}>{cfg.emptyText}</p>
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
            <p className={acervoStyles.stateText}>Suas cartas mudaram desde a última visita.</p>
            <div className={acervoStyles.stateActions}>
              <Button asChild variant="outline" className={acervoStyles.stateAction}>
                <Link href={tradeGroupsHref(cfg.path, filters)}>Voltar ao início</Link>
              </Button>
            </div>
          </section>
        ) : (
          <>
            {bulkEnabled && !selecting ? (
              <div className={wishStyles.selectRow}>
                <Button variant="outline" size="sm" className={selectionStyles.toggle} onClick={startSelecting}>
                  <CheckSquare className="mr-1.5 h-3.5 w-3.5" aria-hidden="true" />
                  Selecionar
                </Button>
              </div>
            ) : null}
            <ul className={cn(acervoStyles.grid, !bulkEnabled && "mt-4")} aria-label={cfg.gridLabel} data-selecting={selecting || undefined}>
              {list.map((g) => (
                <GroupTile
                  key={g.key}
                  group={g}
                  words={[cfg.copyOne, cfg.copyMany]}
                  selecting={bulkEnabled && selecting}
                  state={groupSelectionState(selection.ids, g)}
                  onToggle={() => setIds(toggleGroupSelection(selection.ids, g))}
                  onOpen={() => setOpenKey(g.key)}
                />
              ))}
            </ul>

            {bulkEnabled && selecting ? (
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
              <nav className={acervoStyles.pagination} aria-label={cfg.pagesLabel}>
                {page > 1 ? (
                  <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
                    <Link href={tradeGroupsHref(cfg.path, filters, page - 1)}>Anterior</Link>
                  </Button>
                ) : null}
                <span>
                  Página {page} de {totalPages}
                </span>
                {page < totalPages ? (
                  <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
                    <Link href={tradeGroupsHref(cfg.path, filters, page + 1)}>Próxima</Link>
                  </Button>
                ) : null}
              </nav>
            ) : null}
          </>
        )}
      </div>

      <Dialog open={bulkEnabled && bulk !== null} onOpenChange={(open) => !open && bulk?.phase === "confirm" && setBulk(null)}>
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
          kind={kind}
          group={openGroup}
          onClose={() => setOpenKey(null)}
          onDone={(text, unprotected) => {
            refresh();
            if (unprotected) {
              // Fecha o detalhe para a oferta (opcional) aparecer na página; os irmãos não mudam.
              setOpenKey(null);
              setNotice(null);
              void afterUnprotect(unprotected.id, unprotected.who);
            } else setNotice({ tone: "success", text });
          }}
        />
      ) : null}

      {followUp ? <FollowUpCard f={followUp} onClose={() => setFollowUp(null)} onAsk={() => setFollowUp({ ...followUp, phase: "confirm" })} onConfirm={() => void makeAvailable(followUp)} onCancel={() => setFollowUp({ ...followUp, phase: "offer" })} /> : null}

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
  words,
  selecting,
  state,
  onToggle,
  onOpen,
}: {
  group: TradeGroupView;
  words: [string, string];
  selecting: boolean;
  state: "all" | "some" | "none";
  onToggle: () => void;
  onOpen: () => void;
}) {
  const language = tradeLanguageLabel(g.language);
  const tags = [g.variantLabel, g.rarityName, language].filter(Boolean) as string[];
  const count = g.copyCount;
  const partial = g.copyCount < g.stateCopyCount;
  const accessible = `${g.cardName} · ${g.caption} · ${tags.join(" · ")} · ${count === 1 ? `1 ${words[0]}` : `${count} ${words[1]}`} (${conditionSummary(g.copies)})`;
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

type RowAction = Extract<TradeAction, "WITHDRAW" | "PROTECT" | "UNPROTECT">;
type Pending = { id: string; action: RowAction } | null;

const ACTION_TEXT: Record<RowAction, { button: string; question: string; note: string; done: string }> = {
  WITHDRAW: { button: "Retirar", question: "Retirar este exemplar da troca?", note: "Ele continua no seu acervo, sem marcação.", done: "retirado da troca" },
  PROTECT: {
    button: "Não negociar",
    question: "Não negociar este exemplar?",
    note: "Ele sai da troca e fica protegido como não negociável até você remover a proteção.",
    done: "protegido (não negociar)",
  },
  UNPROTECT: {
    button: "Remover proteção",
    question: "Remover a proteção deste exemplar?",
    note: "Ele fica sem marcação no seu acervo. Remover a proteção NÃO o disponibiliza para troca; isso é outra decisão sua.",
    done: "sem proteção",
  },
};

function GroupSheet({
  kind,
  group: g,
  onClose,
  onDone,
}: {
  kind: Kind;
  group: TradeGroupView;
  onClose: () => void;
  /** `unprotected` só quando a 5419 confirmou a remoção da proteção deste exemplar (abre a oferta opcional). */
  onDone: (text: string, unprotected?: { id: string; who: string }) => void;
}) {
  const cfg = CFG[kind];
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
      const changed = r.counts.changed === 1;
      onDone(
        changed ? `${who}: ${ACTION_TEXT[pending.action].done}.` : `${who}: ${resultSentence(pending.action, r.counts)}.`,
        changed && pending.action === "UNPROTECT" ? { id: pending.id, who } : undefined,
      );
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
            <DialogPrimitive.Title className="text-sm font-medium text-foreground">{cfg.sheetTitle}</DialogPrimitive.Title>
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
                  {g.copyCount === 1 ? `1 ${cfg.copyOne}` : `${g.copyCount} ${cfg.copyMany}`}
                  {g.copyCount < g.stateCopyCount ? ` neste filtro (${g.stateCopyCount} no total)` : ""}
                </p>
              </div>
            </div>

            {error ? <InlineFeedback tone="error">{TRADE_ERROR_MESSAGES[error]}</InlineFeedback> : null}

            <ul className="divide-y divide-border/60" aria-label="Exemplares físicos">
              {g.copies.map((c) => (
                <CopyRow
                  key={c.id}
                  actions={kind === "AVAILABLE" ? ["WITHDRAW", "PROTECT"] : ["UNPROTECT"]}
                  since={cfg.since}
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
              Cada ação vale só para o exemplar escolhido; os outros desta carta não mudam. Só participantes da Rede que
              desejam a carta veem que você a tem, nunca a quantidade.
            </p>
          </div>
        </DialogPrimitive.Content>
      </DialogPrimitive.Portal>
    </DialogPrimitive.Root>
  );
}

function CopyRow({
  actions,
  since: sinceLabel,
  group: g,
  copy: c,
  pending,
  busy,
  onAsk,
  onCancel,
  onConfirm,
}: {
  actions: RowAction[];
  since: string;
  group: TradeGroupView;
  copy: TradeGroupCopy;
  pending: RowAction | null;
  busy: boolean;
  onAsk: (action: RowAction) => void;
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
            {since ? ` · ${sinceLabel} ${since}` : ""}
          </p>
        </div>
        {pending === null ? (
          <div className="flex gap-1">
            {actions.map((a) => {
              const Icon = a === "WITHDRAW" ? LogOut : a === "PROTECT" ? ShieldCheck : ShieldOff;
              return (
                <Button key={a} type="button" size="sm" variant="ghost" disabled={busy} onClick={() => onAsk(a)} aria-label={`${ACTION_TEXT[a].button}: ${g.cardName} · ${label}`}>
                  <Icon className="h-3.5 w-3.5" aria-hidden="true" />
                  <span className={a === "UNPROTECT" ? undefined : "hidden sm:inline"}>{ACTION_TEXT[a].button}</span>
                </Button>
              );
            })}
          </div>
        ) : null}
      </div>
      {pending !== null ? (
        <div className="mt-2 rounded-lg border border-border bg-surface-muted/40 p-3" role="group" aria-label="Confirmar">
          <p className="text-sm font-medium text-foreground">{ACTION_TEXT[pending].question}</p>
          <p className="mt-1 text-xs text-muted-foreground">
            {g.cardName} · {g.caption} · {tradeLanguageLabel(g.language)} · {label}.{" "}
            {ACTION_TEXT[pending].note}
          </p>
          <div className="mt-2 flex justify-end gap-2">
            <Button type="button" size="sm" variant="outline" disabled={busy} onClick={onCancel}>
              Cancelar
            </Button>
            <Button type="button" size="sm" disabled={busy} aria-busy={busy || undefined} onClick={onConfirm}>
              {busy ? <Loader2 className="h-3.5 w-3.5 animate-spin motion-reduce:animate-none" aria-hidden="true" /> : null}
              {ACTION_TEXT[pending].button}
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

function TradeLedger({ facets, kind }: { facets: TradeFacets | null; kind: Kind }) {
  return (
    <dl className={acervoStyles.ledger} aria-label={`Resumo: ${CFG[kind].title}`}>
      {stateKpis(facets, kind).map((kpi) => (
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

/** Cartas protegidas: depois de remover a proteção, a oferta (opcional, confirmada à parte) de disponibilizar. */
function FollowUpCard({
  f,
  onClose,
  onAsk,
  onConfirm,
  onCancel,
}: {
  f: FollowUp;
  onClose: () => void;
  onAsk: () => void;
  onConfirm: () => void;
  onCancel: () => void;
}) {
  const tone = f.phase === "failed" ? "error" : "success";
  return (
    <div className="pointer-events-none sticky bottom-4 z-20 mt-6 flex justify-center">
      <div className="pointer-events-auto max-w-md bg-surface shadow-lg" role={f.phase === "failed" ? "alert" : "status"} aria-live="polite">
        <InlineFeedback tone={tone}>
          <span className={wishStyles.notice}>
            <span className="flex flex-col gap-2">
              {f.phase === "done" || f.phase === "failed" ? (
                <span>{f.message}</span>
              ) : (
                <span>
                  {f.who}: proteção removida. Ele está sem marcação no seu acervo — não foi disponibilizado.
                </span>
              )}
              {f.phase === "checking" ? (
                <span className="flex items-center gap-2 text-xs text-muted-foreground">
                  <Loader2 className="h-3.5 w-3.5 animate-spin motion-reduce:animate-none" aria-hidden="true" />
                  Conferindo se ele pode ser disponibilizado…
                </span>
              ) : null}
              {f.phase === "blocked" ? <span className="text-xs text-muted-foreground">{f.message}</span> : null}
              {f.phase === "offer" ? (
                <span>
                  <Button type="button" size="sm" variant="outline" onClick={onAsk}>
                    <ArrowLeftRight className="h-3.5 w-3.5" aria-hidden="true" />
                    Disponibilizar para troca…
                  </Button>
                </span>
              ) : null}
              {f.phase === "confirm" || f.phase === "running" ? (
                <span className="rounded-lg border border-border bg-surface-muted/40 p-3" role="group" aria-label="Confirmar disponibilização">
                  <span className="block text-sm font-medium text-foreground">Disponibilizar este exemplar para troca?</span>
                  <span className="mt-1 block text-xs text-muted-foreground">
                    Ele passa a aparecer em Disponíveis para troca, só para você — a Rede ainda não está aberta. Você pode retirar
                    quando quiser.
                  </span>
                  <span className="mt-2 flex justify-end gap-2">
                    <Button type="button" size="sm" variant="outline" disabled={f.phase === "running"} onClick={onCancel}>
                      Agora não
                    </Button>
                    <Button type="button" size="sm" disabled={f.phase === "running"} aria-busy={f.phase === "running" || undefined} onClick={onConfirm}>
                      {f.phase === "running" ? <Loader2 className="h-3.5 w-3.5 animate-spin motion-reduce:animate-none" aria-hidden="true" /> : null}
                      Disponibilizar
                    </Button>
                  </span>
                </span>
              ) : null}
            </span>
            {f.phase !== "running" && f.phase !== "checking" ? (
              <Button type="button" variant="ghost" size="icon-sm" aria-label="Fechar aviso" title="Fechar" onClick={onClose}>
                <X className="h-3.5 w-3.5" aria-hidden="true" />
              </Button>
            ) : null}
          </span>
        </InlineFeedback>
      </div>
    </div>
  );
}

/** Elemento cenográfico de Cartas protegidas: uma carta com um escudo, em traço fino (mesma família das demais). */
function HeroShield() {
  return (
    <svg className={colecoesStyles.heroShelf} viewBox="0 0 520 300" fill="none" aria-hidden="true" focusable="false">
      <g stroke="currentColor" strokeWidth="1.5" strokeLinejoin="round" strokeLinecap="round">
        <rect x="196" y="40" width="150" height="208" rx="12" transform="rotate(-6 271 144)" />
        <path d="M352 96l46 16v38c0 34-22 58-46 68-24-10-46-34-46-68v-38z" />
        <path d="M334 152l14 14 26-30" />
      </g>
    </svg>
  );
}
