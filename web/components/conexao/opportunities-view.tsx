"use client";

import { useState } from "react";
import Link from "next/link";
import { AlertCircle, Bookmark, Check, EyeOff, Handshake, Info, Lock, Radar, ShieldCheck, UserPlus } from "lucide-react";
import {
  hideOpportunity,
  listHiddenOpportunities,
  queryOpportunities,
  unhideOpportunity,
} from "@/app/conexao-inteligente/oportunidades/actions";
import { sendConnectionRequest } from "@/app/conexao-inteligente/solicitacoes/actions";
import { CardArt } from "@/components/colecoes/acervo/card-art";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import regionStyles from "@/components/colecoes/colecoes/library-modes.module.css";
import wishStyles from "@/components/wishlist/wishlist.module.css";
import { BlockCollectorAction } from "@/components/conexao/block-collector-action";
import { ReportAction } from "@/components/conexao/report-action";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogTitle } from "@/components/ui/dialog";
import { cardConditionLabel } from "@/lib/colecoes/card-condition";
import {
  type HiddenOpportunity,
  type Opportunity,
  type OpportunityUiState,
  MORE_LATER_COPY,
  NO_RESULTS_COPY,
  type StateCopy,
  type TradeListing,
  LISTING_CLOSED_COPY,
  LISTING_NO_SOURCE_COPY,
  NO_RECENT_TRADES_COPY,
  areaLabel,
  opportunityConditionOptions,
  opportunityLanguageLabel,
  proximityLabel,
  stateCopy,
} from "@/lib/conexao/opportunities-core";
import { type SendResult, sendCopy } from "@/lib/conexao/requests-core";
import { wishLanguageLabel } from "@/lib/wishlist/wishlist";
import styles from "./opportunities.module.css";

/**
 * Carta da PRÓPRIA Lista de desejos com troca possível identificada (R2-D02), pronta para a tela. Só existe quando
 * houver fonte autorizada que diga quais cartas têm correspondência real (contrato §21.16) — hoje não há, e a página
 * nunca monta esta lista a partir da Lista de desejos inteira.
 */
export type OpportunityCardView = {
  entryId: string;
  cardName: string;
  /** "ME2 · 125/094": Card Set e número. */
  caption: string;
  cardSetName: string | null;
  variantLabel: string | null;
  variantAvailable: boolean;
  languageCode: string | null;
  imageUrl: string | null;
};

/** O que a página mostra: o estado verdadeiro da listagem, ou (com fonte autorizada) as cartas com troca possível. */
export type TradeView =
  | TradeListing
  | { kind: "STATE"; state: OpportunityUiState }
  | { kind: "CARDS"; cards: OpportunityCardView[]; page: number; hasMore: boolean };

const SETTINGS_HREF = "/configuracoes#rede-conexao-inteligente";
/** Estados em que o caminho é Configurações → Rede. */
const SETTINGS_STATES: readonly OpportunityUiState[] = ["NOT_PARTICIPANT", "LEFT", "PREPARING", "PAUSED", "REQUIRES_ATTENTION", "NOT_ELIGIBLE"];

/**
 * Troca de Cartas — visão geral (CI-04a-UI-01, R2).
 *
 * R2-D02 (revisão expressa de C1): a grade mostra SÓ cartas com correspondência real identificada de forma autorizada,
 * nunca a Lista de desejos inteira, e abrir a página não chama a 5422. Sem fonte autorizada (hoje), a página mostra o
 * estado verdadeiro — busca fechada ou listagem indisponível — sem afirmar que não existem trocas possíveis.
 * R2-D03: o cartão tem só imagem, nome, Card Set · número e a ação; variante e idioma ficam no painel.
 */
export function OpportunitiesView({ listing }: { listing: TradeView }) {
  const [active, setActive] = useState<OpportunityCardView | null>(null);

  return (
    <div className={acervoStyles.root}>
      <header className={`${acervoStyles.hero} ${styles.hero}`}>
        <div className={acervoStyles.stageGlow} aria-hidden="true" />
        <HeroRadar />
        <div className={acervoStyles.heroContent}>
          <h1 className={acervoStyles.title}>Troca de Cartas</h1>
          <p className={acervoStyles.lede}>
            As cartas da sua Lista de desejos que algum colecionador da Rede tem disponível para trocar. Nada é consultado até
            você pedir.
          </p>
        </div>
      </header>

      <div className={`${regionStyles.region} ${styles.region}`}>
        <aside className={styles.privacy} aria-label="Privacidade">
          <ShieldCheck className={styles.privacyIcon} aria-hidden="true" />
          <p>
            <strong>Só você vê esta página.</strong> Cada consulta usa apenas a carta escolhida; a sua Lista de desejos não é
            mostrada a outros colecionadores.
          </p>
        </aside>

        {listing.kind === "CLOSED" || listing.kind === "NO_SOURCE" ? (
          <ListingState copy={listing.kind === "CLOSED" ? LISTING_CLOSED_COPY : LISTING_NO_SOURCE_COPY} closed={listing.kind === "CLOSED"} />
        ) : listing.kind === "STATE" ? (
          <ListingState copy={stateCopy(listing.state)} closed={listing.state === "DISCOVERY_CLOSED"} />
        ) : listing.cards.length === 0 && listing.page === 1 ? (
          <ListingState copy={NO_RECENT_TRADES_COPY} closed={false} />
        ) : (
          <>
          {/* R3 §5: a grade reúne o que as BUSCAS do colecionador encontraram — não é a cobertura completa da Rede. */}
          <p className={styles.gridCaption}>
            Encontradas nas suas buscas das últimas 24 horas e ainda disponíveis. Para procurar outras cartas, use{" "}
            <Link href="/colecoes/lista-de-desejos">Buscar troca na Lista de desejos</Link>.
          </p>
          <ul className={styles.grid} aria-label="Cartas com troca possível">
            {listing.cards.map((card) => (
              <li key={card.entryId} className={styles.tile} data-unavailable={!card.variantAvailable || undefined}>
                <div className={acervoStyles.artWrap}>
                  <div className={acervoStyles.art}>
                    <CardArt src={card.imageUrl} alt={card.cardName} name={card.cardName} caption={card.caption} sizes={TRADE_GRID_SIZES} />
                  </div>
                </div>
                <div className={styles.tileMeta}>
                  <div className={acervoStyles.name}>{card.cardName}</div>
                  <div className={acervoStyles.sub}>
                    <span>{card.caption}</span>
                  </div>
                </div>
                <Button
                  type="button"
                  variant="outline"
                  size="sm"
                  className={styles.consult}
                  onClick={() => setActive(card)}
                  aria-label={`Consultar troca de ${nameOf(card)} · ${wishLanguageLabel(card.languageCode)}`}
                >
                  <Radar className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                  <span>Consultar troca</span>
                </Button>
              </li>
            ))}
          </ul>
          {listing.page > 1 || listing.hasMore ? (
            <nav className={acervoStyles.pagination} aria-label="Páginas de Troca de Cartas">
              {listing.page > 1 ? (
                <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
                  <Link href={tradeHref(listing.page - 1)}>Anterior</Link>
                </Button>
              ) : null}
              <span>Página {listing.page}</span>
              {listing.hasMore ? (
                <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
                  <Link href={tradeHref(listing.page + 1)}>Próxima</Link>
                </Button>
              ) : null}
            </nav>
          ) : null}
          </>
        )}
      </div>

      <Dialog open={active !== null} onOpenChange={(open) => !open && setActive(null)}>
        {active ? (
          <DialogContent size="xl" className={styles.dialog}>
            {/* key: trocar de carta recomeça o painel (nunca mostra resultado de outra carta). */}
            <OpportunityPanel key={active.entryId} card={active} />
          </DialogContent>
        ) : null}
      </Dialog>
    </div>
  );
}

/** `sizes` da grade de Troca de Cartas (colunas mais largas que as do acervo: a ação precisa caber no cartão). */
const TRADE_GRID_SIZES = "(max-width: 639px) 50vw, 12rem";

function ListingState({ copy, closed }: { copy: StateCopy; closed: boolean }) {
  const Icon = closed ? Lock : Info;
  return (
    <section className={acervoStyles.state} aria-labelledby="troca-estado" role="status">
      <div className={`${acervoStyles.stateIcon} ${closed ? styles.stateIconClosed : ""}`} aria-hidden="true">
        <Icon className="h-6 w-6" />
      </div>
      <h2 id="troca-estado" className={acervoStyles.stateTitle}>
        {copy.title}
      </h2>
      <p className={acervoStyles.stateText}>{copy.text}</p>
      <div className={acervoStyles.stateActions}>
        <Button asChild variant="outline" className={acervoStyles.stateAction}>
          <Link href="/colecoes/lista-de-desejos">
            <Bookmark className="h-4 w-4" aria-hidden="true" />
            Abrir a Lista de desejos
          </Link>
        </Button>
      </div>
    </section>
  );
}

function tradeHref(page: number): string {
  return page > 1 ? `/conexao-inteligente/oportunidades?pagina=${page}` : "/conexao-inteligente/oportunidades";
}

function nameOf(card: OpportunityCardView): string {
  return card.variantLabel ? `${card.cardName} · ${card.variantLabel}` : card.cardName;
}

type Outcome =
  | { kind: "idle" }
  | { kind: "loading" }
  | { kind: "state"; copy: StateCopy; state: OpportunityUiState }
  | { kind: "results"; opportunities: Opportunity[]; moreLater: boolean };

type HiddenView = { kind: "closed" } | { kind: "loading" } | { kind: "state"; copy: StateCopy; state: OpportunityUiState } | { kind: "list"; items: HiddenOpportunity[] };

/**
 * Painel de uma carta: filtros, consulta EXPLÍCITA ("Consultar troca", sujeita a D-27), resultado da 5422 tal como veio,
 * ocultar/reexibir. Abrir o painel não consulta nada — nem na Troca de Cartas, nem na Lista de desejos ("Buscar troca").
 * `origin` só ajusta o texto de orientação.
 */
export function OpportunityPanel({ card, origin = "trade" }: { card: OpportunityCardView; origin?: "trade" | "wishlist" }) {
  const options = opportunityConditionOptions();
  const [selected, setSelected] = useState<ReadonlySet<string>>(() => new Set());
  const [queriedWith, setQueriedWith] = useState<string | null>(null);
  const [outcome, setOutcome] = useState<Outcome>({ kind: "idle" });
  const [busyRef, setBusyRef] = useState<string | null>(null);
  const [inlineIssue, setInlineIssue] = useState<StateCopy | null>(null);
  const [hidden, setHidden] = useState<HiddenView>({ kind: "closed" });
  const [announcement, setAnnouncement] = useState("");
  // CI-03a: estado de "Solicitar conexão" por colecionador revelado (ref). A chave de idempotência nasce ao abrir a
  // confirmação: cliques repetidos e novas tentativas da mesma confirmação nunca criam duas solicitações.
  const [requests, setRequests] = useState<Record<string, RequestPhase>>({});

  const selectionKey = [...selected].sort().join(",");
  const stale = queriedWith !== null && queriedWith !== selectionKey && outcome.kind !== "loading";

  function toggle(code: string) {
    setSelected((prev) => {
      const next = new Set(prev);
      if (next.has(code)) next.delete(code);
      else next.add(code);
      return next;
    });
  }

  async function consult() {
    if (outcome.kind === "loading") return;
    setOutcome({ kind: "loading" });
    setInlineIssue(null);
    setAnnouncement("Consultando…");
    let next: Outcome;
    try {
      const r = await queryOpportunities(card.entryId, [...selected]);
      next =
        r.kind === "results"
          ? { kind: "results", opportunities: r.opportunities, moreLater: r.moreLater }
          : { kind: "state", state: r.state, copy: stateCopy(r.state, r.retryAfterSeconds) };
    } catch {
      next = { kind: "state", state: "FAILED", copy: stateCopy("FAILED") };
    }
    setQueriedWith(selectionKey);
    setOutcome(next);
    setAnnouncement(
      next.kind === "results"
        ? next.opportunities.length === 0
          ? NO_RESULTS_COPY.title
          : next.opportunities.length === 1
            ? "1 colecionador encontrado"
            : `${next.opportunities.length} colecionadores encontrados`
        : next.kind === "state"
          ? next.copy.title
          : "",
    );
  }

  function askRequest(o: Opportunity) {
    setRequests((prev) => ({ ...prev, [o.ref]: { phase: "confirm", key: crypto.randomUUID() } }));
  }

  function dropRequest(o: Opportunity) {
    setRequests((prev) => {
      const next = { ...prev };
      delete next[o.ref];
      return next;
    });
  }

  async function sendRequest(o: Opportunity) {
    const current = requests[o.ref];
    if (!current || current.phase !== "confirm") return;
    const key = current.key;
    setRequests((prev) => ({ ...prev, [o.ref]: { phase: "sending", key } }));
    let result: SendResult;
    try {
      result = await sendConnectionRequest(card.entryId, o.ref, key);
    } catch {
      result = { status: "FAILED", requestId: null, retryAt: null };
    }
    // Falha de rede: volta à confirmação com a MESMA chave (repetir não duplica).
    setRequests((prev) => ({ ...prev, [o.ref]: result.status === "FAILED" ? { phase: "confirm", key, failed: true } : { phase: "done", result } }));
    setAnnouncement(sendCopy(result).title);
  }

  async function hide(o: Opportunity) {
    if (busyRef || outcome.kind !== "results") return;
    setBusyRef(o.ref);
    setInlineIssue(null);
    try {
      const r = await hideOpportunity(card.entryId, o.ref);
      if (r.kind === "hidden") {
        setOutcome((prev) => {
          if (prev.kind !== "results") return prev;
          const kept = prev.opportunities.filter((x) => x.ref !== o.ref);
          const known = new Set(kept.map((x) => x.ref));
          return { kind: "results", opportunities: [...kept, ...r.replacements.filter((x) => !known.has(x.ref))].slice(0, 5), moreLater: r.moreLater };
        });
        setAnnouncement(
          r.replacements.length > 0 ? `${o.nickname} foi ocultado; uma nova sugestão apareceu.` : `${o.nickname} foi ocultado.`,
        );
        if (hidden.kind === "list") setHidden({ kind: "closed" });
      } else {
        setInlineIssue(stateCopy(r.state, r.retryAfterSeconds));
      }
    } catch {
      setInlineIssue(stateCopy("FAILED"));
    }
    setBusyRef(null);
  }

  async function openHidden() {
    setHidden({ kind: "loading" });
    try {
      const r = await listHiddenOpportunities(card.entryId);
      setHidden(r.kind === "hidden-list" ? { kind: "list", items: r.hidden } : { kind: "state", state: r.state, copy: stateCopy(r.state, r.retryAfterSeconds) });
    } catch {
      setHidden({ kind: "state", state: "FAILED", copy: stateCopy("FAILED") });
    }
  }

  async function unhide(h: HiddenOpportunity) {
    if (busyRef) return;
    setBusyRef(h.ref);
    setInlineIssue(null);
    try {
      const r = await unhideOpportunity(card.entryId, h.ref);
      if (r.kind === "unhidden") {
        setHidden((prev) => (prev.kind === "list" ? { kind: "list", items: prev.items.filter((x) => x.ref !== h.ref) } : prev));
        setAnnouncement(`${h.nickname} volta a aparecer numa próxima consulta.`);
      } else {
        setInlineIssue(stateCopy(r.state, r.retryAfterSeconds));
      }
    } catch {
      setInlineIssue(stateCopy("FAILED"));
    }
    setBusyRef(null);
  }

  return (
    <>
      <div className={styles.wishHeader}>
        <div className={styles.wishThumb}>
          <CardArt src={card.imageUrl} alt={card.cardName} name={card.cardName} caption={card.caption} sizes="4.5rem" />
        </div>
        <div className="min-w-0">
          <p className={styles.eyebrow}>Sua carta desejada</p>
          <DialogTitle className={styles.wishName}>{card.cardName}</DialogTitle>
          <dl className={styles.identity}>
            <div>
              <dt>Card Set</dt>
              <dd>{card.cardSetName ? `${card.cardSetName} · ${card.caption}` : card.caption}</dd>
            </div>
            <div>
              <dt>Variante</dt>
              <dd>{card.variantLabel ?? "Padrão"}</dd>
            </div>
            <div>
              <dt>Idioma</dt>
              <dd>{wishLanguageLabel(card.languageCode)}</dd>
            </div>
          </dl>
        </div>
      </div>
      <DialogDescription className="sr-only">
        Consulte colecionadores da Rede com esta variante disponível para troca. A consulta só acontece quando você pressiona Consultar troca.
      </DialogDescription>

      <section className={styles.block} aria-labelledby={`cond-${card.entryId}`}>
        <h3 id={`cond-${card.entryId}`} className={styles.blockTitle}>
          Condição do exemplar
        </h3>
        <p className={styles.blockHint}>Nenhuma marcada = todas as condições.</p>
        <div className={styles.conditions} role="group" aria-labelledby={`cond-${card.entryId}`}>
          {options.map((o) => (
            <button
              key={o.code}
              type="button"
              className={styles.condition}
              aria-pressed={selected.has(o.code)}
              onClick={() => toggle(o.code)}
              title={o.label}
            >
              <span className={styles.conditionShort}>{o.short}</span>
              <span className={styles.conditionName}>{o.name}</span>
            </button>
          ))}
        </div>
        <div className={styles.actions}>
          <Button type="button" onClick={() => void consult()} disabled={outcome.kind === "loading"} aria-busy={outcome.kind === "loading" || undefined}>
            <Radar className="mr-1.5 h-4 w-4" aria-hidden="true" />
            {outcome.kind === "loading" ? "Consultando…" : queriedWith === null ? "Consultar troca" : "Consultar de novo"}
          </Button>
          {stale ? <span className={styles.stale}>Filtro alterado — consulte de novo para aplicar.</span> : null}
        </div>
      </section>

      <section className={styles.block} aria-labelledby={`res-${card.entryId}`} aria-busy={outcome.kind === "loading" || undefined}>
        <h3 id={`res-${card.entryId}`} className={styles.blockTitle}>
          Colecionadores da Rede
        </h3>
        {outcome.kind === "idle" ? (
          <p className={styles.blockHint}>
            Até 5 colecionadores por carta. Nada foi consultado ainda: pressione Consultar troca (conta como uma consulta da
            sua cota diária).
          </p>
        ) : outcome.kind === "loading" ? (
          <p className={styles.blockHint}>Consultando…</p>
        ) : outcome.kind === "state" ? (
          <StateNotice copy={outcome.copy} state={outcome.state} />
        ) : outcome.opportunities.length === 0 ? (
          <>
            <StateNotice copy={NO_RESULTS_COPY} state={null} />
            {outcome.moreLater ? <p className={styles.later}>{MORE_LATER_COPY}</p> : null}
          </>
        ) : (
          <>
            <ul className={styles.results} aria-label="Colecionadores encontrados">
              {outcome.opportunities.map((o) => (
                <OpportunityRow
                  key={o.ref}
                  opportunity={o}
                  busy={busyRef === o.ref}
                  disabled={busyRef !== null}
                  onHide={() => void hide(o)}
                  request={requests[o.ref] ?? null}
                  onAskRequest={() => askRequest(o)}
                  onSendRequest={() => void sendRequest(o)}
                  onDropRequest={() => dropRequest(o)}
                  onBlocked={() => {
                    setOutcome((prev) => (prev.kind === "results" ? { ...prev, opportunities: prev.opportunities.filter((x) => x.ref !== o.ref) } : prev));
                    setAnnouncement("Colecionador bloqueado.");
                  }}
                />
              ))}
            </ul>
            {outcome.moreLater ? <p className={styles.later}>{MORE_LATER_COPY}</p> : null}
            {origin === "wishlist" ? (
              <p className={styles.later}>
                Esta carta fica em <Link href="/conexao-inteligente/oportunidades">Troca de Cartas</Link> pelas próximas 24 horas,
                enquanto alguém ainda a tiver disponível.
              </p>
            ) : null}
          </>
        )}
        {inlineIssue ? <StateNotice copy={inlineIssue} state={null} /> : null}
      </section>

      <section className={styles.block} aria-labelledby={`hid-${card.entryId}`}>
        <div className="flex items-center justify-between gap-2">
          <h3 id={`hid-${card.entryId}`} className={styles.blockTitle}>
            Ocultados
          </h3>
          {hidden.kind === "closed" ? (
            <Button type="button" variant="ghost" size="sm" onClick={() => void openHidden()}>
              <EyeOff className="mr-1.5 h-3.5 w-3.5" aria-hidden="true" />
              Ver ocultados
            </Button>
          ) : null}
        </div>
        {hidden.kind === "closed" ? (
          <p className={styles.blockHint}>Quem você ocultar nesta carta fica aqui, e pode voltar quando você quiser.</p>
        ) : hidden.kind === "loading" ? (
          <p className={styles.blockHint}>Carregando…</p>
        ) : hidden.kind === "state" ? (
          <StateNotice copy={hidden.copy} state={hidden.state} />
        ) : hidden.items.length === 0 ? (
          <p className={styles.blockHint}>Ninguém está ocultado nesta carta.</p>
        ) : (
          <ul className={styles.hiddenList} aria-label="Colecionadores ocultados nesta carta">
            {hidden.items.map((h) => (
              <li key={h.ref} className={styles.hiddenRow}>
                <span>
                  <span className={styles.nickname}>{h.nickname}</span>
                  <span className={styles.hiddenWhen}>Ocultado em {formatDay(h.hiddenAt)}</span>
                </span>
                <Button
                  type="button"
                  variant="outline"
                  size="sm"
                  disabled={busyRef !== null}
                  aria-busy={busyRef === h.ref || undefined}
                  onClick={() => void unhide(h)}
                >
                  Reexibir
                </Button>
              </li>
            ))}
          </ul>
        )}
      </section>

      <p className="sr-only" aria-live="polite">
        {announcement}
      </p>
    </>
  );
}

type RequestPhase =
  | { phase: "confirm"; key: string; failed?: boolean }
  | { phase: "sending"; key: string }
  | { phase: "done"; result: SendResult };

/** Envios que encerram a ação nesta linha (o botão some e fica o selo). */
const REQUEST_SETTLED = new Set(["SENT", "ALREADY_PENDING", "ALREADY_CONNECTED"]);

/** Uma oportunidade: exatamente os campos de D-28 (a carta e a variante estão no cabeçalho do diálogo). */
function OpportunityRow({
  opportunity: o,
  busy,
  disabled,
  onHide,
  request,
  onAskRequest,
  onSendRequest,
  onDropRequest,
  onBlocked,
}: {
  opportunity: Opportunity;
  busy: boolean;
  disabled: boolean;
  onHide: () => void;
  request: RequestPhase | null;
  onAskRequest: () => void;
  onSendRequest: () => void;
  onDropRequest: () => void;
  onBlocked: () => void;
}) {
  const settled = request?.phase === "done" && REQUEST_SETTLED.has(request.result.status);
  const condition = cardConditionLabel(o.bestCondition);
  const proximity = proximityLabel(o.proximityBand);
  return (
    <li className={styles.resultRow}>
      <div className={styles.resultMain}>
        <div className={styles.nickname}>{o.nickname}</div>
        <div className={styles.facts}>
          {condition ? (
            <span className={`${styles.fact} ${styles.factStrong}`} title={`Melhor condição disponível: ${condition.label}`}>
              Melhor condição: {condition.short} · {condition.name}
            </span>
          ) : null}
          <span className={styles.fact}>{opportunityLanguageLabel(o.language)}</span>
          {proximity ? <span className={styles.fact}>{proximity}</span> : null}
          <span className={styles.fact}>{areaLabel(o.area)}</span>
        </div>
      </div>
      <div className={styles.rowActions}>
        {settled ? (
          <span className={styles.requestDone}>
            <Check className="h-3.5 w-3.5" aria-hidden="true" />
            {request.result.status === "ALREADY_CONNECTED" ? "Conectados" : "Solicitação enviada"}
          </span>
        ) : request === null || request.phase === "done" ? (
          <Button type="button" variant="outline" size="sm" disabled={disabled} onClick={onAskRequest} aria-label={`Solicitar conexão com ${o.nickname}`}>
            <UserPlus className="mr-1.5 h-3.5 w-3.5" aria-hidden="true" />
            Solicitar conexão
          </Button>
        ) : null}
        <Button type="button" variant="ghost" size="sm" disabled={disabled || request?.phase === "sending"} aria-busy={busy || undefined} onClick={onHide} aria-label={`Ocultar ${o.nickname}`}>
          <EyeOff className="mr-1.5 h-3.5 w-3.5" aria-hidden="true" />
          {busy ? "Ocultando…" : "Ocultar"}
        </Button>
        {/* CI-03c-1: bloquear a partir da oportunidade (referência opaca; nenhum id de usuário). */}
        <ReportAction target={{ kind: "collector", context: "OPPORTUNITY", reference: o.ref }} nickname={o.nickname} compact />
        <BlockCollectorAction context="OPPORTUNITY" reference={o.ref} nickname={o.nickname} onBlocked={onBlocked} compact />
      </div>
      {request && request.phase !== "done" ? (
        <div className={styles.requestBox}>
          <div className={styles.requestConfirm} role="group" aria-label={`Confirmar solicitação para ${o.nickname}`}>
            <p>
              <strong>Enviar solicitação de conexão para {o.nickname}?</strong>
            </p>
            <p>
              {o.nickname} verá o seu apelido da Rede, que você está dentro do alcance e esta carta (variante, idioma e condição).
              Seu acervo, sua Lista de desejos e seus contatos continuam privados. A solicitação fica aberta por 14 dias.
            </p>
            {request.phase === "confirm" && request.failed ? (
              <p role="alert">Não foi possível enviar agora. Tente de novo — nada foi duplicado.</p>
            ) : null}
            <div className={styles.requestConfirmActions}>
              <Button type="button" size="sm" onClick={onSendRequest} disabled={request.phase === "sending"} aria-busy={request.phase === "sending" || undefined}>
                {request.phase === "sending" ? "Enviando…" : "Enviar solicitação"}
              </Button>
              <Button type="button" variant="ghost" size="sm" onClick={onDropRequest} disabled={request.phase === "sending"}>
                Voltar
              </Button>
            </div>
          </div>
        </div>
      ) : request?.phase === "done" ? (
        <div className={styles.requestBox}>
          <StateNotice copy={sendCopy(request.result)} state={null} />
          {request.result.status === "REVERSE_PENDING" || request.result.status === "SENT" || request.result.status === "ALREADY_CONNECTED" ? (
            <Link
              href={`/conexao-inteligente/solicitacoes?aba=${request.result.status === "REVERSE_PENDING" ? "recebidas" : request.result.status === "SENT" ? "enviadas" : "conexoes"}`}
              className={styles.noticeLink}
            >
              Abrir Solicitações
            </Link>
          ) : null}
        </div>
      ) : null}
    </li>
  );
}

function StateNotice({ copy, state }: { copy: StateCopy; state: OpportunityUiState | null }) {
  const Icon = copy.tone === "closed" ? Lock : copy.tone === "error" ? AlertCircle : Info;
  return (
    <div className={styles.notice} data-tone={copy.tone} role={copy.tone === "error" ? "alert" : "status"}>
      <Icon className={styles.noticeIcon} aria-hidden="true" />
      <div>
        <p className={styles.noticeTitle}>{copy.title}</p>
        <p className={styles.noticeText}>{copy.text}</p>
        {state && SETTINGS_STATES.includes(state) ? (
          <Link href={SETTINGS_HREF} className={styles.noticeLink}>
            Abrir Configurações → Rede
          </Link>
        ) : null}
      </div>
    </div>
  );
}

function formatDay(iso: string): string {
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? "—" : d.toLocaleDateString("pt-BR", { day: "2-digit", month: "short", year: "numeric" });
}

/** Quem não é participante efetivo da Rede (acesso direto à rota): só a explicação — nada é lido nem consultado. */
export function OpportunitiesGate() {
  return (
    <div className={acervoStyles.root}>
      <section className={acervoStyles.state} aria-labelledby="oportunidades-restrito">
        <div className={acervoStyles.stateIcon} aria-hidden="true">
          <Handshake className="h-6 w-6" />
        </div>
        <h1 id="oportunidades-restrito" className={acervoStyles.stateTitle}>
          Troca de Cartas é para participantes da Rede
        </h1>
        <p className={acervoStyles.stateText}>
          Esta página fica disponível para quem participa ativamente da Rede de Conexão Inteligente. Você pode preparar e
          ativar sua participação em Configurações.
        </p>
        <div className={acervoStyles.stateActions}>
          <Button asChild className={acervoStyles.stateAction}>
            <Link href={SETTINGS_HREF}>Abrir Configurações → Rede</Link>
          </Button>
        </div>
      </section>
    </div>
  );
}

/** Elemento cenográfico do palco: carta com ondas de radar em traço fino (sem dado). */
function HeroRadar() {
  return (
    <svg className={styles.heroArt} viewBox="0 0 520 300" fill="none" aria-hidden="true" focusable="false">
      <g stroke="currentColor" strokeWidth="1.5" strokeLinejoin="round">
        <rect x="190" y="50" width="140" height="196" rx="12" />
        <circle cx="260" cy="148" r="150" opacity="0.5" />
        <circle cx="260" cy="148" r="118" opacity="0.7" />
        <path d="M222 112l38 36 38-36" />
      </g>
    </svg>
  );
}
