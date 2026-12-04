import Link from "next/link";
import { Suspense } from "react";
import { BarChart3, CalendarDays, ChartBar, ChartColumn, LayoutDashboard, List, Layers, ListChecks, TrendingUp } from "lucide-react";
import { collectionHref, libraryHref } from "@/lib/colecoes/colecoes";
import {
  COMPARE_ORDERS,
  type CompareOrder,
  missingComposition,
  modalityBreakdown,
  objectiveSummary,
  sortBars,
} from "@/lib/dashboard/collections-panel";
import { count, plural, policyLabel, progressPercent, progressWidth } from "@/lib/dashboard/overview";
import { SPARK_H, SPARK_W, calendarModel, evolutionCaptureSource, sparklines } from "@/lib/dashboard/collections-visuals";
import type { EvolutionModel } from "@/lib/dashboard/collections-panel";
import { readArchivedCollections, readCollectionsEvolution, readCollectionsOverview, readOwnActiveCollections } from "@/lib/dashboard/overview-queries";
import { type CompareDatum, CompareColumns, MissingTreemap } from "./collections-charts";
import { ViewSwitch } from "./view-switch";
import { CollectionsEvolutionChart } from "./collections-evolution-chart";
import { CardHead, CardSkeleton, ReadError, TextLink } from "./overview-blocks";
import styles from "./dashboard.module.css";

/**
 * Dashboard do Colecionador — DASH-V1-04: painel Coleções (`/?painel=colecoes`). Camada de
 * inteligência sobre as coleções do titular; a gestão continua na Collection (cada indicador leva
 * à coleção ou às faltantes, nada é editado aqui). Leituras homologadas, sem SQL nova:
 *  - 5182 `get_my_collections` (a mesma leitura da Visão geral e da Biblioteca — `React.cache`
 *    evita repetir na mesma requisição) + duas leituras de uma linha para as arquivadas;
 *  - 5358 `get_my_collection_completion_history`, uma por objetivo, só no bloco de evolução.
 * Cada bloco em `<Suspense>` próprio; a falha de um não derruba os outros.
 * Fatos, comparações e critérios são ditos como tal — nada aqui é recomendação.
 */
export function CollectionsPanel({ order, retryHref }: { order: CompareOrder; retryHref: string }) {
  return (
    <div className={styles.board}>
      <h2 className={styles.srOnly}>Coleções</h2>
      <div className={styles.areaWide}>
        <Suspense fallback={<CardSkeleton title="Panorama dos objetivos" variant="hero" />}>
          <PanoramaCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaCompare}>
        <Suspense fallback={<CardSkeleton title="Completude comparada" />}>
          <CompareCard order={order} retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaMissing}>
        <Suspense fallback={<CardSkeleton title="Onde estão as faltantes" />}>
          <MissingCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaEvolution}>
        <Suspense fallback={<CardSkeleton title="Evolução das Conquistas" />}>
          <EvolutionCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaCalendar}>
        <Suspense fallback={<CardSkeleton title="Ritmo de conquistas" />}>
          <CalendarCard retryHref={retryHref} />
        </Suspense>
      </div>
    </div>
  );
}

// ---------------------------------------------------------------------------
// A. Panorama dos objetivos
// ---------------------------------------------------------------------------

async function PanoramaCard({ retryHref }: { retryHref: string }) {
  const [read, overview, archived] = await Promise.all([readOwnActiveCollections(), readCollectionsOverview(), readArchivedCollections()]);
  return (
    <article className={`${styles.card} ${styles.valueCard}`} aria-labelledby="dash-col-panorama">
      <CardHead
        id="dash-col-panorama"
        icon={<Layers aria-hidden="true" />}
        title="Panorama dos objetivos"
        aside={<TextLink href={libraryHref()}>Minhas coleções</TextLink>}
      />
      {read === null || overview === null ? (
        <ReadError what="as coleções" retryHref={retryHref} />
      ) : overview.active === 0 ? (
        <p className={styles.state}>Você ainda não tem coleções. Crie uma em Minhas coleções para acompanhar seus objetivos aqui.</p>
      ) : (
        <PanoramaBody items={read.items} bars={overview.completion} active={overview.active} archived={archived} partial={!read.complete} />
      )}
    </article>
  );
}

function PanoramaBody({
  items,
  bars,
  active,
  archived,
  partial,
}: {
  items: Parameters<typeof modalityBreakdown>[0];
  bars: Parameters<typeof objectiveSummary>[0];
  active: number;
  archived: number | null;
  partial: boolean;
}) {
  const summary = objectiveSummary(bars);
  const modalities = modalityBreakdown(items);
  return (
    <div className={styles.panorama}>
      <div className={styles.panoramaHero}>
        {summary.ratio === null ? (
          <p className={styles.state}>Nenhuma coleção de Set ou Master Set — os objetivos de completude aparecem quando houver uma.</p>
        ) : (
          <>
            <p className={styles.heroNumber}>{progressPercent(summary.satisfied, summary.total)}</p>
            <p className={styles.meta}>
              {count(summary.satisfied)} de {plural(summary.total, "posição", "posições")} somando {plural(summary.objectives, "objetivo", "objetivos")} (Set e Master Set)
            </p>
            <div className={styles.bar} role="img" aria-label={`${count(summary.satisfied)} de ${count(summary.total)} posições dos objetivos`}>
              <span className={styles.barFill} style={{ width: `${progressWidth(summary.satisfied, summary.total)}%` }} />
            </div>
          </>
        )}
      </div>

      <div className={styles.panoramaModes}>
        <p className={styles.coverageHead}>
          <span>Coleções ativas por modalidade</span>
          <span className={styles.coverageValue}>{count(active)}</span>
        </p>
        <div className={styles.segbar} role="img" aria-label={`Modalidades: ${modalities.map((m) => `${m.label} ${m.count}`).join(", ")}.`}>
          {modalities.map((m, i) => (
            <span key={m.id} className={styles.stackSeg} data-tone={i} style={{ flexGrow: m.count }} />
          ))}
        </div>
        <ul className={styles.legend}>
          {modalities.map((m, i) => (
            <li key={m.id}>
              <span className={styles.swatch} data-tone={i} aria-hidden="true" />
              <span className={styles.legendLabel}>{m.label}</span>
              <span className={styles.legendValue}>{count(m.count)}</span>
            </li>
          ))}
        </ul>
      </div>

      <dl className={styles.miniStats}>
        <div>
          <dt>Faltam</dt>
          <dd>{count(summary.missing)}</dd>
          <span>posições nos objetivos</span>
        </div>
        <div>
          <dt>Completas</dt>
          <dd>
            {count(summary.complete)}
            <small> de {count(summary.objectives)}</small>
          </dd>
          <span>objetivos concluídos</span>
        </div>
        <div>
          <dt>Arquivadas</dt>
          <dd>{archived === null ? "—" : count(archived)}</dd>
          <span>{archived === null ? "não foi possível ler agora" : "fora dos indicadores"}</span>
        </div>
      </dl>
      {partial ? <p className={styles.note}>Leitura parcial: você tem mais coleções do que esta visão lê de uma vez.</p> : null}
    </div>
  );
}

// ---------------------------------------------------------------------------
// DASH-V1-04B — blocos analíticos compactos: três cartões numa linha (desktop), cada um com um
// número ou uma pergunta em destaque e uma visualização pequena; detalhe sob demanda (tooltip,
// lista de links equivalente para teclado e leitor de tela).
// ---------------------------------------------------------------------------

/** Lista de links equivalente ao gráfico: leitor de tela e teclado (aparece ao receber foco). */
function ChartLinks({ label, items }: { label: string; items: { id: string; href: string; text: string }[] }) {
  return (
    <ul className={styles.chartLinks} aria-label={label}>
      {items.map((item) => (
        <li key={item.id}>
          <Link href={item.href}>{item.text}</Link>
        </li>
      ))}
    </ul>
  );
}

// B. Completude comparada — mini-colunas (escala única 0–100%), ordenação explícita
async function CompareCard({ order, retryHref }: { order: CompareOrder; retryHref: string }) {
  const overview = await readCollectionsOverview();
  const bars = overview ? sortBars(overview.completion, order) : [];
  const orderInfo = COMPARE_ORDERS.find((o) => o.id === order)!;
  const data: CompareDatum[] = bars.map((bar) => ({
    id: bar.id,
    code: bar.label,
    name: bar.name,
    policy: policyLabel(bar.policy),
    value: Math.round(bar.ratio * 1000) / 10,
    pctText: progressPercent(bar.satisfied, bar.total),
    satisfied: bar.satisfied,
    total: bar.total,
    missing: bar.missing,
    highlight: bar.id === overview?.closestId,
    href: collectionHref(bar.id, bar.missing > 0 ? "faltam" : "todas"),
  }));
  const closest = bars.find((b) => b.id === overview?.closestId) ?? null;
  return (
    <article className={styles.card} aria-labelledby="dash-col-compare">
      <CardHead id="dash-col-compare" icon={<BarChart3 aria-hidden="true" />} title="Completude comparada" />
      {overview === null ? (
        <ReadError what="as coleções" retryHref={retryHref} />
      ) : bars.length === 0 ? (
        <p className={styles.state}>Crie uma coleção de Set ou Master Set para comparar a completude entre elas.</p>
      ) : (
        <>
          <ViewSwitch
            label="Forma da comparação"
            options={[
              { label: "Colunas", icon: <ChartColumn aria-hidden="true" /> },
              { label: "Barras", icon: <ChartBar aria-hidden="true" /> },
            ]}
            leading={
              <nav aria-label="Ordenar a comparação" className={`${styles.segmented} ${styles.segmentedSmall}`}>
                {COMPARE_ORDERS.map((o) => (
                  <Link
                    key={o.id}
                    href={o.id === "recentes" ? "/?painel=colecoes" : `/?painel=colecoes&ordem=${o.id}`}
                    className={styles.segmentedItem}
                    aria-current={o.id === order ? "true" : undefined}
                    scroll={false}
                  >
                    {o.label}
                  </Link>
                ))}
              </nav>
            }
          >
            <CompareColumns
              data={data}
              height={140}
              ariaLabel={`Completude por coleção (${orderInfo.label.toLowerCase()}): ${data.map((d) => `${d.code} ${d.pctText}`).join("; ")}.`}
            />
            <BulletList data={data} />
          </ViewSwitch>
          <ChartLinks
            label="Coleções da comparação"
            items={data.map((d) => ({ id: d.id, href: d.href, text: `${d.code} · ${d.name}: ${d.pctText}, ${d.missing > 0 ? `faltam ${count(d.missing)}` : "completa"}` }))}
          />
          <p className={`${styles.chartFoot} ${styles.chartFootRule}`} title={orderInfo.criterion || undefined}>
            {closest ? (
              <span className={styles.chartFootHi}>
                <span className={styles.dotGold} aria-hidden="true" /> Mais perto: {closest.label} · {closest.name} · {progressPercent(closest.satisfied, closest.total)}
              </span>
            ) : null}
            {orderInfo.criterion ? <span>{orderInfo.criterion}</span> : null}
          </p>
        </>
      )}
    </article>
  );
}

// E. Onde estão as faltantes — total + uma barra de composição + as 5 maiores
async function MissingCard({ retryHref }: { retryHref: string }) {
  const overview = await readCollectionsOverview();
  const composition = overview ? missingComposition(overview.completion, 5) : null;
  const full = overview ? missingComposition(overview.completion, Number.POSITIVE_INFINITY) : null;
  return (
    <article className={styles.card} aria-labelledby="dash-col-missing">
      <CardHead id="dash-col-missing" icon={<ListChecks aria-hidden="true" />} title="Onde estão as faltantes" />
      {overview === null || composition === null ? (
        <ReadError what="as coleções" retryHref={retryHref} />
      ) : composition.top.length === 0 ? (
        <p className={styles.state}>
          {overview.completion.length > 0 ? "Nenhuma carta faltando: todos os seus objetivos estão completos." : "As pendências aparecem quando houver coleções de Set ou Master Set."}
        </p>
      ) : (
        <>
          <p className={styles.statNumber}>
            {count(composition.totalMissing)}
            <span className={styles.statUnit}>{composition.totalMissing === 1 ? "posição" : "posições"}</span>
          </p>
          <ViewSwitch
            label="Forma da distribuição"
            options={[
              { label: "Lista", icon: <List aria-hidden="true" /> },
              { label: "Mapa", icon: <LayoutDashboard aria-hidden="true" /> },
            ]}
          >
            <div>
            <div
              className={`${styles.stackbar} ${styles.stackbarTight}`}
              role="img"
              aria-label={`Faltantes por coleção: ${composition.top.map((m) => `${m.label} ${count(m.missing)}`).join("; ")}${composition.others ? `; outras ${composition.others.count} coleções ${count(composition.others.missing)}` : ""}.`}
            >
              {composition.top.map((m, i) => (
                <span key={m.id} className={styles.stackSeg} data-tone={i} style={{ flexGrow: m.missing }} title={`${m.label}: ${count(m.missing)}`} />
              ))}
              {composition.others ? <span className={styles.stackSeg} data-tone="others" style={{ flexGrow: composition.others.missing }} /> : null}
            </div>
            <ul className={styles.missingTop}>
              {composition.top.map((m, i) => (
                <li key={m.id}>
                  <Link
                    href={collectionHref(m.id, "faltam")}
                    className={styles.missingLink}
                    aria-label={`${m.name} (${m.label}): faltam ${count(m.missing)}, ${shareText(m.share)} das faltantes. Ver as faltantes.`}
                  >
                    <span className={styles.swatch} data-tone={i} aria-hidden="true" />
                    <span className={styles.missingCode} aria-hidden="true">
                      {m.label}
                    </span>
                    <span className={styles.missingNum} aria-hidden="true">
                      {count(m.missing)}
                    </span>
                    <span className={styles.missingShare} aria-hidden="true">
                      {shareText(m.share)}
                    </span>
                  </Link>
                </li>
              ))}
              {composition.others ? (
                <li className={styles.missingOthers}>
                  <span className={styles.swatch} data-tone="others" aria-hidden="true" />
                  <span>
                    + {plural(composition.others.count, "coleção", "coleções")}: {count(composition.others.missing)} · {shareText(composition.others.share)}
                  </span>
                </li>
              ) : null}
            </ul>
            </div>
            <MissingTreemap
              height={176}
              data={(full?.top ?? []).map((m) => ({ id: m.id, code: m.label, name: m.name, missing: m.missing, shareText: shareText(m.share), href: collectionHref(m.id, "faltam") }))}
              ariaLabel={`Mapa das posições faltantes: ${(full?.top ?? []).map((m) => `${m.label} ${count(m.missing)}`).join("; ")}.`}
            />
          </ViewSwitch>
        </>
      )}
    </article>
  );
}

const SHARE = new Intl.NumberFormat("pt-BR", { minimumFractionDigits: 1, maximumFractionDigits: 1 });

/** Participação truncada em uma casa ("<0,1%"; nunca "100,0%" sem ser o total). */
function shareText(share: number): string {
  if (share >= 1) return "100%";
  const tenths = Math.floor(share * 1000 + 1e-9);
  return tenths === 0 ? "<0,1%" : `${SHARE.format(tenths / 10)}%`;
}

// D. Evolução das Conquistas (título desde 2026-12-04, pedido do proprietário; antes "Evolução da
// completude") — histórico R2-F + Pokédex: número + gráfico compacto anotado
function shortDay(day: string): string {
  const [, m, d] = day.split("-");
  return `${d}/${m}`;
}

async function EvolutionCard({ retryHref }: { retryHref: string }) {
  const model = await readCollectionsEvolution();
  const lastAdvance = model ? [...model.events].reverse().find((e) => e.gained !== 0) ?? null : null;
  return (
    <article className={styles.card} aria-labelledby="dash-col-evolution">
      <CardHead
        id="dash-col-evolution"
        icon={<TrendingUp aria-hidden="true" />}
        title="Evolução das Conquistas"
      />
      {model === null ? (
        <ReadError what="a evolução das coleções" retryHref={retryHref} />
      ) : model.series.length === 0 ? (
        <p className={styles.state}>
          {model.failed > 0
            ? "Não foi possível ler o histórico agora."
            : "O histórico começa no primeiro fechamento diário depois que a coleção de Set ou Master Set existir. Nada é estimado antes disso."}
        </p>
      ) : (
        <>
          <p className={styles.statNumber}>
            {model.gainedNow === null ? "—" : `${model.gainedNow > 0 ? "+" : ""}${count(model.gainedNow)}`}
            <span className={styles.statUnit}>
              {model.gainedNow === 1 || model.gainedNow === -1 ? "posição conquistada" : "posições conquistadas"}
              {model.trackingSince ? ` desde ${shortDay(model.trackingSince)}` : ""}
            </span>
          </p>
          <ViewSwitch label="Forma da evolução" options={["Geral", "Por coleção"]}>
            <CollectionsEvolutionChart model={model} nowDay={model.nowDay} height={150} />
            <SmallMultiples model={model} />
          </ViewSwitch>
          <ChartLinks
            label="Acontecimentos registrados"
            items={[...model.events].reverse().flatMap((e) =>
              e.items.map((it, k) => ({
                id: `${e.day}-${k}`,
                href: collectionHref(it.id),
                text: `${shortDay(e.day)} · ${it.label} ${it.name}: ${it.diff !== 0 ? `${it.diff > 0 ? "+" : ""}${count(it.diff)} posições` : `objetivo ${count(it.prevTotal)} → ${count(it.total)}`}`,
              })),
            )}
          />
          <p className={styles.chartFoot}>
            {lastAdvance ? (
              <span className={styles.chartFootHi}>
                <span className={styles.dotGold} aria-hidden="true" /> Última conquista {shortDay(lastAdvance.day)}:{" "}
                {lastAdvance.items
                  .filter((i) => i.diff !== 0)
                  .map((i) => `${i.label} ${i.diff > 0 ? "+" : ""}${count(i.diff)}`)
                  .join(", ")}
              </span>
            ) : null}
            <span className={styles.evoKey}>
              <span className={styles.evoDash} aria-hidden="true" /> desde o último fechamento
            </span>
          </p>
          {model.failed > 0 ? <p className={styles.note}>{plural(model.failed, "coleção ficou", "coleções ficaram")} de fora por falha de leitura.</p> : null}
        </>
      )}
    </article>
  );
}

// ---------------------------------------------------------------------------
// DASH-V1-04C — visualizações adicionais (mesmas leituras; nenhuma chamada nova ao banco)
// ---------------------------------------------------------------------------

/** 01 — Barras "bullet" (alternativa da comparação): trilho 0–100% com marca da meta, mesma escala. */
function BulletList({ data }: { data: CompareDatum[] }) {
  return (
    <ul className={styles.bulletList}>
      {data.map((d) => (
        <li key={d.id}>
          <Link href={d.href} className={styles.bulletRow} aria-label={`${d.code} · ${d.name}: ${d.pctText}, ${d.missing > 0 ? `faltam ${count(d.missing)}` : "completa"}. Abrir.`}>
            <span className={styles.bulletCode} aria-hidden="true">
              {d.code}
            </span>
            <span className={styles.bulletTrack} aria-hidden="true">
              <span className={styles.bulletFill} data-hi={d.highlight || undefined} style={{ width: `${Math.max(d.value, 1.5)}%` }} />
            </span>
            <span className={styles.bulletPct} aria-hidden="true">
              {d.pctText}
            </span>
          </Link>
        </li>
      ))}
    </ul>
  );
}

/** 10 — Pequenos múltiplos (alternativa da evolução): um degrau por coleção, histórico real. */
function SmallMultiples({ model }: { model: EvolutionModel }) {
  const lines = sparklines(model.series, model.trackingSince, model.nowDay);
  return (
    <ul className={styles.sparkList}>
      {lines.map((l) => (
        <li key={l.id} className={styles.sparkRow}>
          <span className={styles.sparkCode} title={l.name}>
            {l.label}
          </span>
          <svg viewBox={`0 0 ${SPARK_W} ${SPARK_H}`} preserveAspectRatio="none" className={styles.spark} role="img" aria-label={`${l.name}: ${l.nowPercent.toLocaleString("pt-BR")}% agora${l.delta !== null ? `, ${l.delta >= 0 ? "+" : ""}${l.delta} posições desde o início` : ""}`}>
            {l.paths.map((d, i) => (
              <path key={i} d={d} className={styles.sparkPath} vectorEffect="non-scaling-stroke" />
            ))}
          </svg>
          <span className={styles.sparkDelta} data-up={(l.delta ?? 0) > 0 || undefined}>
            {l.delta === null ? "—" : `${l.delta > 0 ? "+" : ""}${count(l.delta)}`}
          </span>
        </li>
      ))}
    </ul>
  );
}

/** 06 — Calendário de conquistas: avanço, sem avanço e sem registro (lacuna ≠ inatividade). */
async function CalendarCard({ retryHref }: { retryHref: string }) {
  // Mesmo modelo da Evolução: Set/Master Set (5358) + Pokédex (5401); Livres não têm histórico gravado.
  const model = await readCollectionsEvolution();
  const cal = model ? calendarModel([evolutionCaptureSource(model)], model.nowDay) : null;
  const partial = (model?.failed ?? 0) > 0;
  const WD = ["seg", "ter", "qua", "qui", "sex", "sáb", "dom"];
  return (
    <article className={`${styles.card} ${styles.calendarCard}`} aria-labelledby="dash-col-calendar">
      <CardHead id="dash-col-calendar" icon={<CalendarDays aria-hidden="true" />} title="Ritmo de conquistas" />
      {cal === null ? (
        <ReadError what="o histórico" retryHref={retryHref} />
      ) : cal.weeks.length === 0 ? (
        <p className={styles.state}>O calendário começa no primeiro fechamento diário. Nada é estimado antes disso.</p>
      ) : (
        <>
          <div className={styles.calendarSummary}>
            <p className={styles.statNumber}>
              {count(cal.advanceDays)}
              <span className={styles.statUnit}>
                {cal.advanceDays === 1 ? "dia com conquista" : "dias com conquista"} desde {shortDay(cal.from!)}
              </span>
            </p>
            <p className={styles.calendarTotal} title="Soma das posições conquistadas nos objetivos de Set/Master Set e das espécies conquistadas nas Pokédex, nos dias com conquista.">
              <strong>{count(cal.gainedTotal)}</strong> {cal.gainedTotal === 1 ? "posição conquistada" : "posições conquistadas"} no período
            </p>
            <ul className={styles.calendarLegend} aria-label="Legenda do calendário">
              <li>
                <span className={styles.calendarCell} data-state="advance" data-level="3" /> conquista
              </li>
              <li>
                <span className={styles.calendarCell} data-state="quiet" /> sem avanço
              </li>
              <li>
                <span className={styles.calendarCell} data-state="unrecorded" /> sem registro
              </li>
            </ul>
            {partial ? <p className={styles.calendarNote}>Parte do histórico não pôde ser lida agora.</p> : null}
          </div>
          <div className={styles.calendar} role="img" aria-label={`Calendário de conquistas de todas as coleções com histórico, desde ${shortDay(cal.from!)}: ${cal.advanceDays} dias com conquista, ${cal.gainedTotal} posições conquistadas, ${cal.quietDays} sem avanço, ${cal.unrecordedDays} sem registro.`}>
            <span className={styles.calendarWd} aria-hidden="true">
              {WD.map((w, i) => (
                <span key={w}>{i % 2 === 0 ? w : ""}</span>
              ))}
            </span>
            {cal.weeks.map((week) => (
              <span key={week[0]!.day} className={styles.calendarWeek} aria-hidden="true">
                {week.map((c) => (
                  <span
                    key={c.day}
                    className={styles.calendarCell}
                    data-state={c.state}
                    data-level={c.level || undefined}
                    title={
                      c.state === "outside"
                        ? undefined
                        : `${shortDay(c.day)}: ${c.state === "advance" ? `+${count(c.gained)} ${c.gained === 1 ? "posição" : "posições"}` : c.state === "objective" ? "só alteração de objetivo" : c.state === "quiet" ? "sem avanço" : "sem registro"}`
                    }
                  />
                ))}
              </span>
            ))}
          </div>
        </>
      )}
    </article>
  );
}

