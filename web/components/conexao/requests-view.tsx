"use client";

import { useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { AlertCircle, Handshake, Info, Lock, ShieldCheck } from "lucide-react";
import {
  acceptConnectionRequest,
  cancelConnectionRequest,
  refuseConnectionRequest,
} from "@/app/conexao-inteligente/solicitacoes/actions";
import { CardArt } from "@/components/colecoes/acervo/card-art";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import regionStyles from "@/components/colecoes/colecoes/library-modes.module.css";
import { BlockCollectorAction } from "@/components/conexao/block-collector-action";
import { ReportAction } from "@/components/conexao/report-action";
import { Button } from "@/components/ui/button";
import { cardConditionLabel } from "@/lib/colecoes/card-condition";
import { type ProximityBand, type StateCopy, opportunityLanguageLabel, proximityLabel } from "@/lib/conexao/opportunities-core";
import {
  type ActionResult,
  type Connection,
  type ConnectionRequest,
  type ListIssue,
  type RequestBox,
  type RequestTab,
  actionCopy,
  formatDayLabel,
  listIssueCopy,
  requestStatusLabel,
} from "@/lib/conexao/requests-core";
import tradeStyles from "./opportunities.module.css";
import styles from "./requests.module.css";

/** Carta em comum já pronta para a tela (URL pública da imagem montada no servidor). */
export type RequestCardView = {
  cardName: string;
  caption: string;
  variantLabel: string | null;
  languageCode: string | null;
  conditionCode: string;
  imageUrl: string | null;
};

export type RequestView = Omit<ConnectionRequest, "card"> & { card: RequestCardView };
export type ConnectionView = Omit<Connection, "card"> & { card: RequestCardView | null };

export type RequestsListing =
  | { kind: "issue"; issue: ListIssue }
  | { kind: "requests"; box: RequestBox; page: number; hasMore: boolean; discoveryOpen: boolean; requests: RequestView[] }
  | { kind: "connections"; page: number; hasMore: boolean; connections: ConnectionView[] };

const TABS: { id: RequestTab; label: string }[] = [
  { id: "recebidas", label: "Recebidas" },
  { id: "enviadas", label: "Enviadas" },
  { id: "conexoes", label: "Conexões" },
];

const BASE = "/conexao-inteligente/solicitacoes";

function tabHref(tab: RequestTab, page = 1): string {
  return page > 1 ? `${BASE}?aba=${tab}&pagina=${page}` : `${BASE}?aba=${tab}`;
}

/**
 * Solicitações (CI-03a): Recebidas, Enviadas e Conexões. Só dados reais da 5424 — nada é simulado.
 * Antes do aceite, o outro colecionador aparece só pelo apelido, "dentro do seu alcance" e a carta em comum.
 * Enviadas nunca distinguem recusa de falta de resposta (CI03A-D02).
 */
export function RequestsView({ tab, listing, discoveryOpen }: { tab: RequestTab; listing: RequestsListing; discoveryOpen: boolean }) {
  return (
    <div className={acervoStyles.root}>
      <header className={`${acervoStyles.hero} ${tradeStyles.hero}`}>
        <div className={acervoStyles.stageGlow} aria-hidden="true" />
        <div className={acervoStyles.heroContent}>
          <h1 className={acervoStyles.title}>Solicitações</h1>
          <p className={acervoStyles.lede}>
            Pedidos de conexão feitos a partir das suas possibilidades de troca. Uma conexão aceita prepara a conversa entre
            vocês — a troca continua combinada entre os dois.
          </p>
        </div>
      </header>

      <div className={`${regionStyles.region} ${tradeStyles.region}`}>
        <aside className={tradeStyles.privacy} aria-label="Privacidade">
          <ShieldCheck className={tradeStyles.privacyIcon} aria-hidden="true" />
          <p>
            <strong>Antes de uma conexão ser aceita</strong>, cada lado vê só o apelido da Rede, que está dentro do alcance e a
            carta em comum. Acervo, Lista de desejos e contatos continuam privados.
          </p>
        </aside>

        <nav className={styles.tabs} aria-label="Solicitações">
          {TABS.map((t) => (
            <Link key={t.id} href={tabHref(t.id)} className={styles.tab} aria-current={t.id === tab ? "page" : undefined}>
              {t.label}
            </Link>
          ))}
        </nav>

        {!discoveryOpen && listing.kind !== "issue" ? (
          <Notice
            copy={{
              tone: "closed",
              title: "A Rede está em preparação",
              text: "Enviar e aceitar solicitações ficam disponíveis na abertura. O seu histórico continua disponível aqui, e você pode recusar ou cancelar.",
            }}
          />
        ) : null}

        {listing.kind === "issue" ? (
          <Notice copy={listIssueCopy(listing.issue)} />
        ) : listing.kind === "connections" ? (
          <ConnectionsList listing={listing} />
        ) : (
          <RequestsList listing={listing} />
        )}
      </div>
    </div>
  );
}

function Notice({ copy }: { copy: StateCopy }) {
  const Icon = copy.tone === "closed" ? Lock : copy.tone === "error" ? AlertCircle : Info;
  return (
    <div className={tradeStyles.notice} data-tone={copy.tone} role={copy.tone === "error" ? "alert" : "status"}>
      <Icon className={tradeStyles.noticeIcon} aria-hidden="true" />
      <div>
        <p className={tradeStyles.noticeTitle}>{copy.title}</p>
        <p className={tradeStyles.noticeText}>{copy.text}</p>
      </div>
    </div>
  );
}

const EMPTY: Readonly<Record<RequestTab, StateCopy>> = {
  recebidas: { tone: "info", title: "Nenhuma solicitação recebida", text: "Quando um colecionador pedir conexão por uma carta sua disponível para troca, ela aparece aqui." },
  enviadas: { tone: "info", title: "Nenhuma solicitação enviada", text: "Consulte uma carta em Troca de Cartas e use Solicitar conexão com quem a tem disponível." },
  conexoes: { tone: "info", title: "Nenhuma conexão ainda", text: "Conexões aceitas aparecem aqui, com acesso à conversa entre vocês." },
};

function Pagination({ tab, page, hasMore }: { tab: RequestTab; page: number; hasMore: boolean }) {
  if (page <= 1 && !hasMore) return null;
  return (
    <nav className={acervoStyles.pagination} aria-label="Páginas de solicitações">
      {page > 1 ? (
        <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
          <Link href={tabHref(tab, page - 1)}>Anterior</Link>
        </Button>
      ) : null}
      <span>Página {page}</span>
      {hasMore ? (
        <Button asChild variant="outline" className="h-11 min-w-11 md:h-9 md:min-w-9">
          <Link href={tabHref(tab, page + 1)}>Próxima</Link>
        </Button>
      ) : null}
    </nav>
  );
}

function CardFacts({ card, withinReach, band = null }: { card: RequestCardView; withinReach: boolean; band?: ProximityBand | null }) {
  const proximity = proximityLabel(band);
  const condition = cardConditionLabel(card.conditionCode);
  return (
    <>
      <p className={styles.cardName}>
        {card.cardName}
        {card.variantLabel ? ` · ${card.variantLabel}` : ""}
      </p>
      <div className={styles.facts}>
        <span className={styles.fact}>{card.caption}</span>
        {card.languageCode ? <span className={styles.fact}>{opportunityLanguageLabel(card.languageCode)}</span> : null}
        {condition ? <span className={styles.fact} title={condition.label}>{condition.short} · {condition.name}</span> : null}
        {proximity ? <span className={styles.fact}>{proximity}</span> : withinReach ? <span className={styles.fact}>Dentro do seu alcance</span> : null}
      </div>
    </>
  );
}

type Busy = { id: string; action: "accept" | "refuse" | "cancel" } | null;

function RequestsList({ listing }: { listing: Extract<RequestsListing, { kind: "requests" }> }) {
  const router = useRouter();
  const tab: RequestTab = listing.box === "SENT" ? "enviadas" : "recebidas";
  const [confirming, setConfirming] = useState<{ id: string; action: "refuse" | "cancel" } | null>(null);
  const [busy, setBusy] = useState<Busy>(null);
  const [feedback, setFeedback] = useState<Record<string, StateCopy>>({});
  const [announcement, setAnnouncement] = useState("");

  async function run(id: string, action: "accept" | "refuse" | "cancel") {
    if (busy) return;
    setBusy({ id, action });
    setConfirming(null);
    let result: ActionResult;
    try {
      result =
        action === "accept" ? await acceptConnectionRequest(id) : action === "refuse" ? await refuseConnectionRequest(id) : await cancelConnectionRequest(id);
    } catch {
      result = { status: "FAILED", connectionId: null };
    }
    const copy = actionCopy(result);
    setFeedback((prev) => ({ ...prev, [id]: copy }));
    setAnnouncement(copy.title);
    setBusy(null);
    if (result.status !== "FAILED" && result.status !== "UNEXPECTED") router.refresh();
  }

  if (listing.requests.length === 0 && listing.page === 1) return <Notice copy={EMPTY[tab]} />;

  return (
    <>
      <ul className={styles.list} aria-label={listing.box === "SENT" ? "Solicitações enviadas" : "Solicitações recebidas"}>
        {listing.requests.map((q) => {
          const active = q.status === "PENDING" || q.status === "AWAITING";
          const working = busy?.id === q.requestId;
          return (
            <li key={q.requestId} id={`solicitacao-${q.requestId}`} className={styles.item}>
              <div className={styles.thumb}>
                <CardArt src={q.card.imageUrl} alt={q.card.cardName} name={q.card.cardName} caption={q.card.caption} sizes="4.5rem" />
              </div>
              <div className={styles.body}>
                <div className={styles.who}>
                  <span className={styles.nickname}>{q.counterpartNickname ?? "Colecionador indisponível"}</span>
                  <span className={styles.status} data-tone={active ? "active" : undefined}>
                    {requestStatusLabel(listing.box, q.status)}
                  </span>
                </div>
                <CardFacts card={q.card} withinReach={q.withinReach} band={q.proximityBand} />
                <p className={styles.when}>
                  {listing.box === "SENT" ? "Enviada" : "Recebida"} em {formatDayLabel(q.createdAt)}
                  {active ? ` · ${listing.box === "SENT" ? "aberta" : "responda"} até ${formatDayLabel(q.expiresAt)}` : ""}
                </p>
              </div>
              {q.canAccept || q.canRefuse || q.canCancel || q.counterpartNickname ? (
                <div className={styles.actions}>
                  {q.canAccept ? (
                    <Button
                      type="button"
                      size="sm"
                      disabled={busy !== null || !listing.discoveryOpen}
                      title={listing.discoveryOpen ? undefined : "Disponível na abertura da Rede"}
                      aria-busy={(working && busy?.action === "accept") || undefined}
                      onClick={() => void run(q.requestId, "accept")}
                    >
                      {working && busy?.action === "accept" ? "Aceitando…" : "Aceitar"}
                    </Button>
                  ) : null}
                  {q.canRefuse ? (
                    <Button type="button" variant="ghost" size="sm" disabled={busy !== null} onClick={() => setConfirming({ id: q.requestId, action: "refuse" })}>
                      Recusar
                    </Button>
                  ) : null}
                  {q.canCancel ? (
                    <Button type="button" variant="ghost" size="sm" disabled={busy !== null} onClick={() => setConfirming({ id: q.requestId, action: "cancel" })}>
                      Cancelar solicitação
                    </Button>
                  ) : null}
                  {/* CI-03c-1: bloquear a partir da solicitação (só quando o outro ainda aparece com apelido). */}
                  {q.counterpartNickname ? (
                    <>
                      <ReportAction target={{ kind: "collector", context: "REQUEST", reference: q.requestId }} nickname={q.counterpartNickname} compact />
                      <BlockCollectorAction context="REQUEST" reference={q.requestId} nickname={q.counterpartNickname} compact />
                    </>
                  ) : null}
                </div>
              ) : null}
              {confirming?.id === q.requestId ? (
                <div className={styles.confirm} role="group" aria-label="Confirmar">
                  <p>
                    {confirming.action === "refuse"
                      ? `Recusar a solicitação de ${q.counterpartNickname ?? "este colecionador"}? A outra pessoa não é avisada da recusa.`
                      : "Cancelar esta solicitação? Ela deixa de aparecer para o outro colecionador, e uma nova só poderá ser enviada depois do prazo da atual mais 30 dias."}
                  </p>
                  <div className={styles.confirmActions}>
                    <Button type="button" size="sm" variant={confirming.action === "refuse" ? "default" : "outline"} onClick={() => void run(q.requestId, confirming.action)}>
                      {confirming.action === "refuse" ? "Recusar" : "Cancelar solicitação"}
                    </Button>
                    <Button type="button" size="sm" variant="ghost" onClick={() => setConfirming(null)}>
                      Voltar
                    </Button>
                  </div>
                </div>
              ) : null}
              {feedback[q.requestId] !== undefined ? (
                <div className={styles.feedback}>
                  <Notice copy={feedback[q.requestId] as StateCopy} />
                </div>
              ) : null}
            </li>
          );
        })}
      </ul>
      <Pagination tab={tab} page={listing.page} hasMore={listing.hasMore} />
      <p className="sr-only" aria-live="polite">
        {announcement}
      </p>
    </>
  );
}

function ConnectionsList({ listing }: { listing: Extract<RequestsListing, { kind: "connections" }> }) {
  if (listing.connections.length === 0 && listing.page === 1) return <Notice copy={EMPTY.conexoes} />;
  return (
    <>
      <ul className={styles.list} aria-label="Conexões">
        {listing.connections.map((c) => (
          <li key={c.connectionId} id={`conexao-${c.connectionId}`} className={styles.item}>
            <div className={styles.thumb}>
              {c.card ? (
                <CardArt src={c.card.imageUrl} alt={c.card.cardName} name={c.card.cardName} caption={c.card.caption} sizes="4.5rem" />
              ) : (
                <Handshake className="h-6 w-6" aria-hidden="true" />
              )}
            </div>
            <div className={styles.body}>
              <div className={styles.who}>
                <span className={styles.nickname}>{c.counterpartNickname ?? "Colecionador"}</span>
                <span className={styles.status} data-tone="active">
                  Conectados
                </span>
              </div>
              {c.card ? <CardFacts card={c.card} withinReach={false} /> : null}
              <p className={styles.when}>Conectados desde {formatDayLabel(c.connectedAt)}</p>
            </div>
            <div className={styles.actions}>
              <Button asChild size="sm" variant="outline">
                <Link href={`/conexao-inteligente/conversas/${c.connectionId}`}>Abrir conversa</Link>
              </Button>
              <ReportAction target={{ kind: "collector", context: "CONNECTION", reference: c.connectionId }} nickname={c.counterpartNickname} compact />
              <BlockCollectorAction context="CONNECTION" reference={c.connectionId} nickname={c.counterpartNickname} compact />
            </div>
          </li>
        ))}
      </ul>
      <Pagination tab="conexoes" page={listing.page} hasMore={listing.hasMore} />
    </>
  );
}
