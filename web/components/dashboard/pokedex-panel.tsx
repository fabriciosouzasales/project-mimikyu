import Link from "next/link";
import { type CSSProperties, Suspense } from "react";
import { ArrowRight, Award, Layers3, Sparkles, Target, TrendingUp } from "lucide-react";
import { type TrainerSymbol, axisDay, completedGenerations, dashboardRecommendation, generationBars, generationTags, journeyChart, percentTenths, trainerPath } from "@/lib/dashboard/pokedex-panel";
import { readPokedexDashboard } from "@/lib/dashboard/pokedex-queries";
import { count, plural } from "@/lib/dashboard/overview";
import { myPokedexEvolutionHref, shortDayText } from "@/lib/pokedex/evolution";
import { SITUATIONS, SITUATION_HINT, SITUATION_SHORT, type Situation, missingHref } from "@/lib/pokedex/missing";
import { MY_POKEDEX_COLLECTION_PATH } from "@/lib/pokedex/my-collection";
import { generationLabel, myPokedexProgressHref } from "@/lib/pokedex/progress";
import { CardHead, CardSkeleton, ReadError, TextLink } from "./overview-blocks";
import styles from "./dashboard.module.css";

/**
 * Dashboard do Colecionador — DASH-V1-06: painel Pokédex (`/?painel=pokedex`). Perspectiva
 * analítica da jornada rumo à Pokédex Nacional, sobre os modelos homologados da Etapa 2 (P8-A
 * progresso e próximo objetivo, P8-B situações do que falta, P8-H histórico, P8-UX níveis do
 * treinador) — nenhuma regra nova. A operação continua em "Meu progresso" e "O que falta"; cada
 * bloco leva para lá. Três faixas: Panorama → Jornada do treinador · Gerações → Evolução
 * · Próximas conquistas (metade da largura cada). DASH-V1-06B: recomendação com redação fiel ao critério da P8-02 e trilha
 * simbólica dos dez níveis. DASH-V1-06C: percentuais com uma casa e arredondamento convencional; evolução
 * por observações discretas (pontos reais, ligações secundárias, "agora" distinto — sem trajetória).
 * Cada bloco em `<Suspense>`; falha de um não derruba os outros.
 */
export function PokedexPanel({ requested, retryHref }: { requested: string | null; retryHref: string }) {
  return (
    <div className={styles.board}>
      <h2 className={styles.srOnly}>Pokédex</h2>
      <div className={styles.areaWide}>
        <Suspense fallback={<CardSkeleton title="Panorama Nacional" variant="hero" />}>
          <PanoramaCard requested={requested} retryHref={retryHref} />
        </Suspense>
      </div>
      {/* Ordem definida pelo proprietário (2026-12-04): treinador · gerações / evolução · próximas. */}
      <div className={styles.areaPxTrainer}>
        <Suspense fallback={<CardSkeleton title="Jornada do treinador" />}>
          <TrainerCard requested={requested} retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaPxGens}>
        <Suspense fallback={<CardSkeleton title="Conquistas por geração" />}>
          <GenerationsCard requested={requested} retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaPxEvolution}>
        <Suspense fallback={<CardSkeleton title="Evolução da jornada" />}>
          <EvolutionCard requested={requested} retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaPxNext}>
        <Suspense fallback={<CardSkeleton title="Próximas conquistas" />}>
          <NextCard requested={requested} retryHref={retryHref} />
        </Suspense>
      </div>
    </div>
  );
}

type Props = { requested: string | null; retryHref: string };

// ---------------------------------------------------------------------------
// 1. Panorama Nacional
// ---------------------------------------------------------------------------

async function PanoramaCard({ requested, retryHref }: Props) {
  const data = await readPokedexDashboard(requested);
  return (
    <article className={`${styles.card} ${styles.valueCard}`} aria-labelledby="dash-px-panorama">
      <CardHead
        id="dash-px-panorama"
        icon={<Sparkles aria-hidden="true" />}
        title="Panorama Nacional"
        aside={data.status === "ok" ? <TextLink href={myPokedexProgressHref(data.selected.id)}>Meu progresso</TextLink> : null}
      />
      {data.status === "error" ? (
        <ReadError what="a sua Pokédex" retryHref={retryHref} />
      ) : data.status === "none" ? (
        <p className={styles.state}>
          Você ainda não tem uma coleção Pokédex. Crie a sua em{" "}
          <Link href={MY_POKEDEX_COLLECTION_PATH} className={styles.inlineLink}>
            Minha coleção
          </Link>{" "}
          para acompanhar aqui a jornada rumo à Pokédex Nacional.
        </p>
      ) : (
        <PanoramaBody data={data} />
      )}
    </article>
  );
}

function PanoramaBody({ data }: { data: Extract<Awaited<ReturnType<typeof readPokedexDashboard>>, { status: "ok" }> }) {
  const m = data.model;
  const gens = completedGenerations(m.generations);
  const partialScope = data.nationalTotal !== null && m.total !== data.nationalTotal;
  const milestone = m.nextMilestone;
  return (
    <>
      {data.collections.length > 1 ? (
        <nav className={styles.pxSwitch} aria-label="Coleção Pokédex exibida">
          {data.collections.map((c) => (
            <Link key={c.id} href={`/?painel=pokedex&pokedex=${c.id}`} className={styles.pxSwitchItem} aria-current={c.id === data.selected.id ? "true" : undefined} scroll={false}>
              {c.name}
            </Link>
          ))}
        </nav>
      ) : null}
      <div className={styles.panorama}>
        <div className={styles.panoramaHero}>
          <p className={styles.heroNumber}>{percentTenths(m.owned, m.total)}</p>
          <div
            className={styles.pxBar}
            role="img"
            aria-label={`${count(m.owned)} espécies conquistadas${data.readyFailed ? "" : ` e ${count(m.ready)} prontas no acervo`} de ${count(m.total)}${milestone ? `; marco de ${milestone.percent}% em ${count(Math.ceil((milestone.percent * m.total) / 100))}` : ""}.`}
          >
            <span className={styles.pxBarOwned} style={{ width: `${m.total > 0 ? (m.owned / m.total) * 100 : 0}%` }} />
            {!data.readyFailed && m.ready > 0 ? <span className={styles.pxBarReady} style={{ width: `${m.total > 0 ? (Math.min(m.ready, m.missing) / m.total) * 100 : 0}%` }} /> : null}
            {milestone ? <span className={styles.pxBarMark} style={{ left: `${milestone.percent}%` }} aria-hidden="true" /> : null}
          </div>
          <p className={`${styles.meta} ${styles.pxHeroMeta}`}>
            <span>
              <strong className={styles.pxStrong}>{count(m.owned)}</strong> de {plural(m.total, "espécie", "espécies")} {partialScope ? "do objetivo" : "da Pokédex Nacional"}
              {partialScope ? ` · Nacional: ${count(data.nationalTotal!)}` : ""}
            </span>
            {!data.readyFailed && m.ready > 0 ? (
              <span className={styles.pxHeroKey}>
                <span className={`${styles.swatch} ${styles.pxReadySwatch}`} aria-hidden="true" />
                {count(m.ready)} prontas no acervo
              </span>
            ) : null}
            {milestone ? (
              <span className={styles.pxHeroKey}>
                <span className={styles.pxMarkSwatch} aria-hidden="true" />
                marco {milestone.percent}%
              </span>
            ) : null}
          </p>
        </div>

        <div className={styles.panoramaModes}>
          <p className={styles.coverageHead}>
            <span title="Marcos de 25%, 50%, 75% e 100% do objetivo — não são os níveis do treinador.">Próximo marco do objetivo</span>
            <span className={styles.coverageValue}>{milestone ? `${milestone.percent}%` : m.complete ? "100%" : "—"}</span>
          </p>
          {milestone ? (
            <p className={styles.pxMilestone}>
              <span>
                Faltam <strong>{count(milestone.needed)}</strong> {milestone.needed === 1 ? "espécie" : "espécies"}
              </span>
              {!data.readyFailed ? (
                <span className={styles.pxChip} data-ok={milestone.reachableWithReady || undefined}>
                  {milestone.reachableWithReady ? "alcançável com as prontas" : `as ${count(m.ready)} prontas não bastam`}
                </span>
              ) : null}
            </p>
          ) : (
            <p className={styles.pxMilestone}>{m.complete ? "Objetivo completo." : "Sem marco a calcular agora."}</p>
          )}
          <p className={styles.pxFine}>Marco do objetivo, não nível do treinador.</p>
        </div>

        <dl className={styles.miniStats}>
          <div>
            <dt>Faltam</dt>
            <dd>{count(m.missing)}</dd>
            <span>{m.missing === 1 ? "espécie no objetivo" : "espécies no objetivo"}</span>
          </div>
          <div>
            <dt>Gerações</dt>
            <dd>
              {count(gens.done)}
              <small> de {count(gens.of)}</small>
            </dd>
            <span>concluídas</span>
          </div>
          <div>
            <dt>Possível</dt>
            <dd>{data.readyFailed ? "—" : percentTenths(m.potentialOwned, m.total)}</dd>
            <span>se usar as prontas</span>
          </div>
        </dl>
      </div>
      {data.readyFailed ? <p className={styles.note}>As cartas prontas do acervo não puderam ser lidas agora; o progresso conquistado está correto.</p> : null}
    </>
  );
}

// ---------------------------------------------------------------------------
// 2. Gerações e próximas conquistas
// ---------------------------------------------------------------------------

async function GenerationsCard({ requested, retryHref }: Props) {
  const data = await readPokedexDashboard(requested);
  if (data.status === "none") return null;
  const bars = data.status === "ok" ? generationBars(data.model.generations) : [];
  const rec = data.status === "ok" ? data.model.recommendation : null;
  const focus = rec && "generation" in rec ? rec.generation.code : null;
  const tags = generationTags(bars, focus);
  return (
    <article className={`${styles.card} ${styles.cardTier2}`} aria-labelledby="dash-px-gens">
      <CardHead id="dash-px-gens" icon={<Layers3 aria-hidden="true" />} title="Conquistas por geração" />
      {data.status === "error" ? (
        <ReadError what="as gerações" retryHref={retryHref} />
      ) : bars.length === 0 ? (
        <p className={styles.state}>Esta coleção ainda não tem gerações no objetivo. Escolha-as nos Ajustes da coleção.</p>
      ) : (
        <>
          <ol className={styles.pxGens}>
            {bars.map((g) => {
              const gTags = tags.get(g.code) ?? [];
              const desc = `${generationLabel({ title: g.label, region: g.region })}: ${count(g.owned)} de ${count(g.total)} conquistadas (${percentTenths(g.owned, g.total)})${data.readyFailed ? "" : `; ${count(g.ready)} prontas no acervo — possível ${percentTenths(g.owned + g.ready, g.total)}`}; ${count(g.total - g.owned - (data.readyFailed ? 0 : g.ready))} restantes.${gTags.map((t) => ` ${t.label}: ${t.hint}.`).join("")}`;
              return (
                <li key={g.code}>
                  <Link href={missingHref(data.selected.id, "AVAILABLE", g.code)} className={styles.pxGenRow} data-focus={g.code === focus || undefined} title={desc} aria-label={`${desc} Ver o que falta nesta geração.`}>
                    <span className={styles.pxGenBadge} data-complete={g.complete || undefined} aria-hidden="true">
                      {g.label.replace("Geração ", "")}
                    </span>
                    <span className={styles.pxGenName} aria-hidden="true">
                      {g.region ?? g.label}
                      {gTags.map((t) => (
                        <em key={t.label} className={styles.pxGenTag} data-tag={t.label === "Completa" ? "done" : t.label === "Oportunidade" ? "focus" : "top"}>
                          {t.label}
                        </em>
                      ))}
                    </span>
                    <span className={styles.pxGenTrack} aria-hidden="true">
                      <span className={styles.pxGenOwned} data-complete={g.complete || undefined} style={{ width: `${g.ownedWidth}%` }} />
                      {!data.readyFailed && g.ready > 0 ? <span className={styles.pxGenReady} style={{ width: `${g.readyWidth}%` }} /> : null}
                    </span>
                    <span className={styles.pxGenCount} aria-hidden="true">
                      {count(g.owned)}
                      <small>/{count(g.total)}</small>
                    </span>
                    <span className={styles.pxGenPct} aria-hidden="true">
                      {percentTenths(g.owned, g.total)}
                      {!data.readyFailed && g.ready > 0 ? <small>+{count(g.ready)}</small> : null}
                    </span>
                  </Link>
                </li>
              );
            })}
          </ol>
          <p className={styles.chartFoot}>
            <span className={styles.pxKey}>
              <span className={styles.swatch} data-tone="0" aria-hidden="true" /> conquistadas
              <span className={`${styles.swatch} ${styles.pxReadySwatch}`} aria-hidden="true" /> prontas no acervo (+N)
              <span className={`${styles.swatch} ${styles.pxRestSwatch}`} aria-hidden="true" /> restantes
            </span>
          </p>
        </>
      )}
    </article>
  );
}

async function NextCard({ requested, retryHref }: Props) {
  const data = await readPokedexDashboard(requested);
  if (data.status === "none") return null;
  const missing = data.status === "ok" ? data.missing : null;
  // Sem a 5211 as prontas são desconhecidas: nenhuma recomendação que dependa delas.
  const rec = data.status === "ok" && !data.readyFailed ? dashboardRecommendation(data.model.recommendation, data.model.generations) : null;
  const value = (s: Situation) => (missing && missing !== "failed" ? (s === "AVAILABLE" ? missing.scope.available : s === "ELSEWHERE" ? missing.scope.elsewhere : missing.scope.notFound) : 0);
  const total = missing && missing !== "failed" ? missing.scope.missing : 0;
  const ready = value("AVAILABLE");
  return (
    <article className={`${styles.card} ${styles.cardTier2} ${styles.pxNextCard}`} aria-labelledby="dash-px-next">
      <CardHead id="dash-px-next" icon={<Target aria-hidden="true" />} title="Próximas conquistas" />
      {data.status === "error" || missing === "failed" ? (
        <ReadError what="o que falta" retryHref={retryHref} />
      ) : missing === null ? (
        <p className={styles.state}>O que falta aparece aqui quando a coleção estiver ativa e com gerações no objetivo.</p>
      ) : total === 0 ? (
        <p className={styles.state}>Nada falta no objetivo. Pokédex completa!</p>
      ) : (
        <>
          {/* Destaque e ação na mesma faixa; abaixo, as três situações lado a lado quando há largura (proprietário, 2026-12-04). */}
          <div className={styles.pxNextTop}>
            <div className={styles.pxReadyHero}>
              <p className={styles.pxReadyNumber}>{count(ready)}</p>
              <div>
                <p className={styles.pxReadyTitle}>{ready === 1 ? "espécie pronta para conquistar agora" : "espécies prontas para conquistar agora"}</p>
                <p className={styles.pxReadyHint}>{SITUATION_HINT.AVAILABLE}</p>
              </div>
            </div>
            {ready > 0 ? (
              <Link href={missingHref(data.selected.id, "AVAILABLE")} className={styles.pillAction}>
                <Sparkles aria-hidden="true" />
                Ver as {count(ready)} prontas
                <ArrowRight aria-hidden="true" />
              </Link>
            ) : null}
          </div>

          <div className={styles.pxSplit}>
            <p className={styles.pxSplitHead}>
              <span>As {count(total)} que faltam, por situação</span>
            </p>
            <div className={styles.segbar} role="img" aria-label={`O que falta: ${SITUATIONS.map((s) => `${SITUATION_SHORT[s]} ${count(value(s))}`).join(", ")}.`}>
              {SITUATIONS.map((s) => (value(s) > 0 ? <span key={s} className={styles.stackSeg} data-situation={s} style={{ flexGrow: value(s) }} /> : null))}
            </div>
            <ul className={styles.pxSituations}>
              {SITUATIONS.map((s) => (
                <li key={s}>
                  <Link href={missingHref(data.selected.id, s)} className={styles.pxSituation} title={SITUATION_HINT[s]}>
                    <span className={styles.pxSituationDot} data-situation={s} aria-hidden="true" />
                    <span className={styles.pxSituationLabel}>
                      {SITUATION_SHORT[s]}
                      <small>{s === "AVAILABLE" ? "carta livre no acervo" : s === "ELSEWHERE" ? "carta presa em outra coleção" : "nenhuma carta no acervo"}</small>
                    </span>
                    <span className={styles.pxSituationValue}>{count(value(s))}</span>
                    <ArrowRight aria-hidden="true" />
                  </Link>
                </li>
              ))}
            </ul>
          </div>
          {rec ? (
            <p className={styles.pxRec}>
              <strong>{rec.title}.</strong> {rec.reason}
            </p>
          ) : null}
        </>
      )}
    </article>
  );
}

// ---------------------------------------------------------------------------
// 3. Evolução e jornada do treinador
// ---------------------------------------------------------------------------

async function EvolutionCard({ requested, retryHref }: Props) {
  const data = await readPokedexDashboard(requested);
  if (data.status === "none") return null;
  const evo = data.status === "ok" ? data.evolution : "failed";
  const c = data.status === "ok" && evo !== "failed" ? journeyChart(evo, data.nowDay) : null;
  return (
    <article className={`${styles.card} ${styles.cardTier2}`} aria-labelledby="dash-px-evo">
      <CardHead
        id="dash-px-evo"
        icon={<TrendingUp aria-hidden="true" />}
        title="Evolução da jornada"
        aside={data.status === "ok" ? <TextLink href={myPokedexEvolutionHref(data.selected.id)}>Histórico completo</TextLink> : null}
      />
      {data.status === "error" || evo === "failed" ? (
        <ReadError what="o histórico" retryHref={retryHref} />
      ) : c === null || evo.state === "none" ? (
        <p className={styles.state}>O histórico é registrado automaticamente uma vez por dia. A jornada aparece aqui a partir do primeiro registro — nada é estimado para trás.</p>
      ) : (
        <>
          <div className={styles.pxEvoHead}>
            <p className={styles.statNumber}>
              {signed(c.sinceStart)}
              <span className={styles.statUnit}>{Math.abs(c.sinceStart) === 1 ? "espécie" : "espécies"} desde o 1º registro</span>
            </p>
            <p className={styles.pxEvoSplit}>
              <span>
                <strong>{signed(c.recorded)}</strong> registradas ({axisDay(c.firstDay, c.spanDays)}–{axisDay(evo.last!.day, c.spanDays)})
              </span>
              {c.now && c.pending !== 0 ? (
                <span data-kind="now">
                  <strong>{signed(c.pending)}</strong> desde o último registro
                </span>
              ) : null}
            </p>
          </div>
          <figure className={styles.pxEvo}>
            <div
              className={styles.pxEvoPlot}
              role="img"
              aria-label={`Espécies conquistadas: ${count(evo.first!.conquered)} no 1º registro (${shortDayText(evo.first!.day)}), ${count(evo.last!.conquered)} no último registro (${shortDayText(evo.last!.day)})${c.now ? ` e ${count(c.now.conquered)} agora, ainda sem registro` : ""}. ${count(c.observations)} ${c.observations === 1 ? "registro" : "registros"}${c.gapBands.length > 0 ? `, ${c.gapBands.length === 1 ? "um período" : `${c.gapBands.length} períodos`} sem registro` : ""}.`}
            >
              <svg className={styles.pxEvoSvg} viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true">
                {c.gapBands.map((g) => (
                  <rect key={`g${g.x0}`} className={styles.pxEvoGapBand} x={g.x0} y={0} width={Math.max(0, g.x1 - g.x0)} height={100} />
                ))}
                {c.links.map((l) => (
                  <line key={`l${l.to.x}`} className={styles.pxEvoLink} data-gap={l.gap || undefined} x1={l.from.x} y1={l.from.y} x2={l.to.x} y2={l.to.y} vectorEffect="non-scaling-stroke" />
                ))}
                {c.now ? <line className={styles.pxEvoNowLine} x1={c.now.from.x} y1={c.now.from.y} x2={c.now.x} y2={c.now.y} vectorEffect="non-scaling-stroke" /> : null}
              </svg>
              {c.markers.map((m) => (
                <span key={m.day} aria-hidden="true">
                  {m.dotted ? <span className={styles.pxEvoDot} data-kind={m.kind} style={{ left: `${m.x}%`, top: `${m.y}%` }} /> : null}
                  {m.labeled ? (
                    <span className={styles.pxEvoValue} data-edge={edge(m.x)} data-kind={m.kind} style={{ left: `${m.x}%`, top: `${m.y}%` }}>
                      {m.kind === "start" ? count(m.conquered) : signed(m.delta ?? 0)}
                    </span>
                  ) : null}
                </span>
              ))}
              {c.now ? (
                <>
                  <span className={styles.pxEvoNow} style={{ left: `${c.now.x}%`, top: `${c.now.y}%` }} aria-hidden="true" />
                  <span className={styles.pxEvoValue} data-edge={edge(c.now.x)} data-kind="now" style={{ left: `${c.now.x}%`, top: `${c.now.y}%` }} aria-hidden="true">
                    {count(c.now.conquered)}
                  </span>
                </>
              ) : null}
            </div>
            <div className={styles.pxEvoAxis} aria-hidden="true">
              {c.markers
                .filter((m) => m.labeled)
                .map((m) => (
                  <span key={m.day} data-edge={edge(m.x)} style={{ left: `${m.x}%` }}>
                    {axisDay(m.day, c.spanDays)}
                  </span>
                ))}
              {c.now ? (
                <span data-edge={edge(c.now.x)} data-kind="now" style={{ left: `${c.now.x}%` }}>
                  agora
                </span>
              ) : null}
            </div>
            <ol className={styles.srOnly} aria-label="Registros">
              {c.markers.map((m) => (
                <li key={m.day}>
                  {m.kind === "start"
                    ? `1º registro, ${shortDayText(m.day)}: ${count(m.conquered)} espécies.`
                    : `${m.kind === "resume" ? "Retomada depois de período sem registro" : "Registro"}, ${shortDayText(m.day)}: ${count(m.conquered)} espécies (${signed(m.delta ?? 0)} em relação à observação anterior${m.objectiveChanged ? ", nas gerações mantidas — o objetivo mudou" : ""}).`}
                </li>
              ))}
              {c.now ? <li>{`Agora, sem registro: ${count(c.now.conquered)} espécies (${signed(c.now.delta)} desde o último registro).`}</li> : null}
            </ol>
          </figure>
          <p className={styles.chartFoot}>
            <span className={styles.pxKey}>
              <span className={styles.pxEvoKey} data-kind="closing" aria-hidden="true" /> registro
              <span className={styles.pxEvoKey} data-kind="link" aria-hidden="true" /> evolução
              <span className={styles.pxEvoKey} data-kind="now" aria-hidden="true" /> agora, sem registro
              {c.gapBands.length > 0 ? (
                <>
                  <span className={styles.pxEvoKey} data-kind="gap" aria-hidden="true" /> período sem registro
                </>
              ) : null}
            </span>
            <span>Entre registros, só a diferença — não o caminho.</span>
          </p>
        </>
      )}
    </article>
  );
}

function edge(x: number): "start" | "end" | undefined {
  return x < 6 ? "start" : x > 94 ? "end" : undefined;
}

function signed(n: number): string {
  return `${n > 0 ? "+" : ""}${count(n)}`;
}

const STATE_TEXT = { done: "alcançado", current: "nível atual — você está aqui", next: "próximo nível", future: "bloqueado" } as const;

async function TrainerCard({ requested, retryHref }: Props) {
  const data = await readPokedexDashboard(requested);
  if (data.status === "none") return null;
  const j = data.status === "ok" ? data.journey : null;
  const steps = j ? trainerPath(j.levels, j.current.level) : [];
  return (
    <article className={`${styles.card} ${styles.cardTier2} ${styles.pxTrainerCard}`} aria-labelledby="dash-px-trainer">
      <CardHead id="dash-px-trainer" icon={<Award aria-hidden="true" />} title="Jornada do treinador" />
      {data.status === "error" ? (
        <ReadError what="a jornada" retryHref={retryHref} />
      ) : j === null ? (
        <p className={styles.state}>O nível aparece quando o total da Pokédex Nacional puder ser lido.</p>
      ) : (
        <>
          <div className={styles.pxRank}>
            <span className={styles.pxRankBadge} aria-hidden="true">
              <TrainerGlyph symbol={steps[j.current.level - 1]!.symbol} />
            </span>
            <div className={styles.pxRankText}>
              <p className={styles.pxLevelName}>{j.current.name}</p>
              <p className={styles.pxLevelMeta}>
                Nível {j.current.level} de {j.levels.length} · {count(j.conquered)} espécies
              </p>
            </div>
          </div>

          <ol className={styles.pxTrail} aria-label="Os dez níveis do treinador" style={{ "--trail-fill": `${((j.current.level - 0.5) / j.levels.length) * 100}%` } as CSSProperties}>
            {steps.map((s) => (
              <li
                key={s.level}
                className={styles.pxTrailStep}
                data-state={s.state}
                data-align={s.align}
                aria-current={s.state === "current" ? "step" : undefined}
                tabIndex={0}
                aria-label={`Nível ${s.level}, ${s.name}, a partir de ${count(s.at)} espécies: ${STATE_TEXT[s.state]}.`}
                data-tip={`${s.level}. ${s.name} · ${count(s.at)}`}
              >
                <span className={styles.pxTrailHere} aria-hidden="true">
                  {s.state === "current" ? (
                    <>
                      <span className={styles.pxTrailHereText}>Você está aqui</span>
                      <svg viewBox="0 0 12 8" className={styles.pxTrailArrow}>
                        <path d="M1 1l5 5 5-5" />
                      </svg>
                    </>
                  ) : null}
                </span>
                <span className={styles.pxTrailSymbol} aria-hidden="true">
                  <TrainerGlyph symbol={s.symbol} />
                </span>
                <span className={styles.pxTrailDot} aria-hidden="true" />
                <span className={styles.pxTrailNum} aria-hidden="true">
                  {s.level}
                </span>
              </li>
            ))}
          </ol>

          {j.next ? (
            <div className={styles.pxNextLevel}>
              <p className={styles.pxNextLine}>
                <span>
                  Próximo: <strong>{j.next.name}</strong>
                </span>
                <span>
                  Faltam <strong>{count(j.next.remaining)}</strong> {j.next.remaining === 1 ? "espécie" : "espécies"}
                </span>
              </p>
              <div className={styles.bar} role="img" aria-label={`${j.withinPercent}% do caminho de ${j.current.name} (${count(j.current.at)}) até ${j.next.name} (${count(j.next.at)}); ${count(j.conquered)} conquistadas.`}>
                <span className={styles.barFill} style={{ width: `${j.withinPercent}%` }} />
              </div>
              <p className={styles.pxPathEnds} aria-hidden="true">
                <span>
                  {j.current.name} · {count(j.current.at)}
                </span>
                <span>
                  {j.next.name} · {count(j.next.at)}
                </span>
              </p>
            </div>
          ) : (
            <p className={styles.pxFine}>Jornada concluída: todas as {count(j.national)} espécies da Pokédex Nacional.</p>
          )}
        </>
      )}
    </article>
  );
}

/** Símbolos vetoriais próprios (sem assets externos): medalha, estrela, troféu e coroa. */
function TrainerGlyph({ symbol }: { symbol: TrainerSymbol }) {
  return (
    <svg viewBox="0 0 24 24" className={styles.pxGlyph} data-symbol={symbol}>
      {symbol === "medal" ? (
        <>
          <path d="M8 2.5l3 6M16 2.5l-3 6" />
          <circle cx="12" cy="15" r="5.5" />
          <path d="M12 12.2v5.6" />
        </>
      ) : symbol === "star" ? (
        <path d="M12 3l2.6 5.6 6 .7-4.5 4.1 1.3 6L12 16.4 6.6 19.4l1.3-6L3.4 9.3l6-.7z" />
      ) : symbol === "trophy" ? (
        <>
          <path d="M7 3.5h10v4.5a5 5 0 0 1-10 0z" />
          <path d="M7 5.5H4.5a3 3 0 0 0 3 3.5M17 5.5h2.5a3 3 0 0 1-3 3.5M12 13v4M8.5 20.5h7M9.5 17h5v3.5h-5z" />
        </>
      ) : (
        <path d="M3.5 8l4.5 4 4-6.5 4 6.5 4.5-4-1.8 10.5H5.3zM5.3 21h13.4" />
      )}
    </svg>
  );
}
