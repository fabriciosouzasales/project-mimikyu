import Link from "next/link";
import { AlertTriangle, ArrowRight, Coins, Layers, Library, PieChart, Target, Trophy } from "lucide-react";
import { CardZoomProvider, CardZoomTrigger } from "@/components/card/card-zoom";
import { CardArt } from "@/components/colecoes/acervo/card-art";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { ACERVO_PATH, acervoHref } from "@/lib/colecoes/acervo";
import { libraryHref, collectionHref } from "@/lib/colecoes/colecoes";
import { count, missingText, plural, policyLabel, progressPercent, progressWidth, splitBrl } from "@/lib/dashboard/overview";
import { readAcervoShowcase, readCollectionsOverview, readInventorySummary } from "@/lib/dashboard/overview-queries";
import { coverageSegments, setComposition } from "@/lib/dashboard/value-insights";
import { showcaseIdentity, showcaseLines } from "@/lib/dashboard/value-showcase";
import { MY_POKEDEX_COLLECTION_PATH } from "@/lib/pokedex/my-collection";
import { MY_POKEDEX_PROGRESS_PATH, myPokedexProgressHref } from "@/lib/pokedex/progress";
import { formatBrl } from "@/lib/reports/acervo-set-inventory";
import type { AcervoValueReport } from "@/lib/reports/acervo-value";
import { valueShareBarPercent, valueShareText } from "@/lib/reports/acervo-value";
import type { TopCardLine } from "@/lib/reports/top-cards";
import styles from "./dashboard.module.css";

/**
 * Blocos da Visão geral (DASH-V1-01; refinados no DASH-V1-02 e no DASH-V1-03). Cada um é um Server Component
 * assíncrono dentro do seu próprio `<Suspense>` (`dashboard-view.tsx`): os rápidos aparecem primeiro
 * e a falha de um bloco fica só nele (DASH-05). Todos os números vêm de contratos já homologados
 * (`lib/dashboard/overview-queries.ts`); nada é fixo ou de demonstração.
 */

// ---------------------------------------------------------------------------
// Situação — faixa de indicadores (leituras rápidas)
// ---------------------------------------------------------------------------

/** Acervo físico — 5160 (o mesmo resumo do Meu acervo). */
export async function InventoryStat({ retryHref }: { retryHref: string }) {
  const summary = await readInventorySummary();
  return (
    <Stat id="dash-acervo" icon={<Library aria-hidden="true" />} label="Acervo">
      {summary === null ? (
        <ReadError what="o acervo" retryHref={retryHref} />
      ) : (
        <>
          <p className={styles.statNumber}>
            {count(summary.totalCopies)}
            <span className={styles.statUnit}>{summary.totalCopies === 1 ? "exemplar" : "exemplares"}</span>
          </p>
          <p className={styles.meta}>
            {summary.totalCopies === 0
              ? "Nenhuma carta registrada ainda"
              : `${plural(summary.distinctItems, "carta diferente", "cartas diferentes")} · ${plural(summary.distinctSets, "Set", "Sets")}`}
          </p>
          <TextLink href={ACERVO_PATH}>{summary.totalCopies === 0 ? "Adicionar cartas" : "Meu acervo"}</TextLink>
        </>
      )}
    </Stat>
  );
}

/** Coleções ativas — `get_my_collections` (só próprias). */
export async function CollectionsStat({ retryHref }: { retryHref: string }) {
  const overview = await readCollectionsOverview();
  return (
    <Stat id="dash-colecoes" icon={<Layers aria-hidden="true" />} label="Coleções ativas">
      {overview === null ? (
        <ReadError what="as coleções" retryHref={retryHref} />
      ) : (
        <>
          <p className={styles.statNumber}>{count(overview.active)}</p>
          <p className={styles.meta}>
            {overview.withObjective > 0
              ? `${plural(overview.withObjective, "Set com objetivo", "Sets com objetivo")} · ${plural(overview.complete, "completa", "completas")}`
              : overview.active === 0
                ? "Nenhuma coleção ainda"
                : "Sem Set com objetivo de completude"}
          </p>
          <TextLink href={libraryHref()}>{overview.active === 0 ? "Criar uma coleção" : "Minhas coleções"}</TextLink>
        </>
      )}
    </Stat>
  );
}

/** Progresso da Pokédex — coleção Pokédex própria (mesmo total e conquistadas de "Meu progresso"). */
export async function PokedexStat({ retryHref }: { retryHref: string }) {
  const overview = await readCollectionsOverview();
  const pokedex = overview?.pokedex ?? [];
  const single = pokedex.length === 1 ? pokedex[0]! : null;
  return (
    <Stat id="dash-pokedex" icon={<Pokeball aria-hidden="true" />} label="Minha Pokédex">
      {overview === null ? (
        <ReadError what="a Pokédex" retryHref={retryHref} />
      ) : pokedex.length === 0 ? (
        <>
          <p className={styles.meta}>Você ainda não tem uma coleção Pokédex.</p>
          <TextLink href={MY_POKEDEX_COLLECTION_PATH}>Criar minha Pokédex</TextLink>
        </>
      ) : single ? (
        <>
          <p className={styles.statNumber}>{progressPercent(single.satisfiedPositions, single.totalPositions)}</p>
          <p className={styles.meta}>
            {count(single.satisfiedPositions)} de {plural(single.totalPositions, "espécie", "espécies")}
          </p>
          <div className={styles.bar} role="img" aria-label={`${count(single.satisfiedPositions)} de ${count(single.totalPositions)} espécies conquistadas`}>
            <span className={styles.barFill} style={{ width: `${progressWidth(single.satisfiedPositions, single.totalPositions)}%` }} />
          </div>
          <TextLink href={myPokedexProgressHref(single.id)}>Meu progresso</TextLink>
        </>
      ) : (
        <>
          <p className={styles.statNumber}>{count(pokedex.length)}</p>
          <p className={styles.meta}>coleções Pokédex próprias</p>
          <TextLink href={MY_POKEDEX_PROGRESS_PATH}>Escolher em Meu progresso</TextLink>
        </>
      )}
    </Stat>
  );
}

// ---------------------------------------------------------------------------
// Patrimônio — uma leitura (R1-C + R1-F), três blocos independentes
// ---------------------------------------------------------------------------

/** Valor estimado + cobertura por base de preço + atualidade e limites da estimativa (R1-C). */
export async function ValueCard({ retryHref }: { retryHref: string }) {
  const showcase = await readAcervoShowcase();
  return (
    <article className={`${styles.card} ${styles.valueCard}`} aria-labelledby="dash-valor">
      <CardHead id="dash-valor" icon={<Coins aria-hidden="true" />} title="Valor estimado do acervo" />
      {showcase === null ? (
        <ReadError what="o valor do acervo" retryHref={retryHref} />
      ) : showcase.top.totalCopies === 0 ? (
        <>
          <p className={styles.state}>Seu acervo ainda não tem cartas. O valor estimado aparece assim que você registrar os primeiros exemplares.</p>
          <TextLink href={ACERVO_PATH}>Adicionar cartas</TextLink>
        </>
      ) : showcase.value === null ? (
        <ReadError what="todos os preços de referência" retryHref={retryHref} />
      ) : showcase.value.totalBrl === null ? (
        <>
          <p className={styles.state}>Nenhum exemplar do seu acervo tem referência de preço ainda — o valor fica indisponível, nunca zero.</p>
          <TextLink href={ACERVO_PATH}>Meu acervo</TextLink>
        </>
      ) : (
        <ValueBody report={showcase.value} />
      )}
    </article>
  );
}

function ValueBody({ report }: { report: AcervoValueReport }) {
  const { main, cents } = splitBrl(formatBrl(report.totalBrl ?? 0));
  const segments = coverageSegments(report);
  const coverage = valueShareText(report.pricedCopies / report.totalCopies);
  return (
    <>
      <p className={styles.heroNumber}>
        {main}
        <span className={styles.heroCents}>{cents}</span>
      </p>
      <p className={styles.meta}>
        Referência NM de mercado
      </p>
      <div className={styles.coverage}>
        <p className={styles.coverageHead}>
          <span>Cobertura de preços</span>
          <span className={styles.coverageValue}>
            {coverage} <small>dos exemplares</small>
          </span>
        </p>
        <div
          className={styles.segbar}
          role="img"
          aria-label={`Cobertura de preços: ${segments.map((s) => `${s.label}, ${count(s.copies)} ${s.copies === 1 ? "exemplar" : "exemplares"}`).join("; ")}.`}
        >
          {segments.map((s) => (
            <span key={s.id} className={styles.seg} data-kind={s.id} style={{ flexGrow: s.copies }} />
          ))}
        </div>
        <ul className={styles.legend}>
          {segments.map((s) => (
            <li key={s.id}>
              <span className={styles.swatch} data-kind={s.id} aria-hidden="true" />
              <span className={styles.legendLabel}>{s.label}</span>
              <span className={styles.legendValue}>{count(s.copies)}</span>
            </li>
          ))}
        </ul>
      </div>
      {!report.complete ? <p className={styles.note}>Leitura parcial: o acervo passou do limite desta visão.</p> : null}
      <TextLink href={ACERVO_PATH}>Relatórios do Meu acervo</TextLink>
    </>
  );
}

/** As 3 primeiras posições do Top 10 (R1-F) — imagens em primeiro plano, ampliáveis. */
export async function TopCardsCard({ retryHref }: { retryHref: string }) {
  const showcase = await readAcervoShowcase();
  const lines = showcase ? showcaseLines(showcase.top) : [];
  return (
    <article className={styles.card} aria-labelledby="dash-top">
      <CardHead id="dash-top" icon={<Trophy aria-hidden="true" />} title="Suas cartas mais valiosas" />
      {showcase === null ? (
        <ReadError what="as cartas mais valiosas" retryHref={retryHref} />
      ) : lines.length === 0 ? (
        <p className={styles.state}>
          {showcase.top.totalCopies === 0 ? "As cartas mais valiosas aparecem quando o acervo tiver exemplares com preço." : "Nenhuma carta do acervo tem referência de preço ainda."}
        </p>
      ) : (
        <>
          <CardZoomProvider>
            <ol className={styles.topList}>
              {lines.map((line) => (
                <TopCard key={`${line.cardVariantId}.${line.languageCode}`} line={line} />
              ))}
            </ol>
          </CardZoomProvider>
          {!showcase.top.complete ? <p className={styles.note}>Ranking provisório: alguns preços não puderam ser lidos agora.</p> : null}
        </>
      )}
    </article>
  );
}

/**
 * Acima da dobra e só 3 imagens pequenas: carregamento imediato (sem lazy), proporção fixa (sem CLS).
 * Clique/Enter na carta = ampliar, com o MESMO efeito das coleções e do Catálogo (`CardZoomTrigger`:
 * overlay + HoloCard + morph da View Transitions; zoom+fade sem suporte ou com reduced-motion).
 * Sem link para o detalhe no Meu acervo (pedido do proprietário).
 */
function TopCard({ line }: { line: TopCardLine }) {
  const identity = showcaseIdentity(line);
  return (
    <li className={styles.topItem}>
      <CardZoomTrigger id={`dash-top-${line.cardVariantId}.${line.languageCode}`} imageUrl={line.imageUrl} name={line.cardName} className={styles.topZoom}>
        <span className={styles.topArt}>
          <CardArt src={line.imageUrl} alt="" name={line.cardName} caption={identity} priority sizes="(max-width: 767px) 30vw, 6.5rem" />
          <span className={styles.topRank} aria-hidden="true">
            {line.rank}
          </span>
        </span>
      </CardZoomTrigger>
      <p className={styles.topText}>
        <span className={styles.srOnly}>{line.rank}º: </span>
        <span className={styles.topName}>{line.cardName}</span>
        <span className={styles.topSub}>
          <span className={styles.srOnly}>{line.cardSetName}, </span>
          {identity}
        </span>
        <span className={styles.topValue}>{formatBrl(line.unitBrl)}</span>
      </p>
    </li>
  );
}

/** Onde está o valor: composição (barra empilhada) + ranking dos maiores Card Sets (R1-C). */
export async function SetValueCard({ retryHref }: { retryHref: string }) {
  const showcase = await readAcervoShowcase();
  const value = showcase?.value ?? null;
  const composition = value ? setComposition(value) : null;
  return (
    <article className={styles.card} aria-labelledby="dash-sets">
      <CardHead
        id="dash-sets"
        icon={<PieChart aria-hidden="true" />}
        title="Onde está o valor"
        aside={value ? <span className={styles.headNote}>{plural(value.pricedSetCount, "Card Set com valor", "Card Sets com valor")}</span> : null}
      />
      {showcase === null || (showcase.top.totalCopies > 0 && value === null) ? (
        <ReadError what="o valor por Card Set" retryHref={retryHref} />
      ) : !composition || composition.top.length === 0 ? (
        <p className={styles.state}>A distribuição do valor por Card Set aparece quando o acervo tiver exemplares com preço.</p>
      ) : (
        <>
          <div
            className={styles.stackbar}
            role="img"
            aria-label={`Participação no valor estimado: ${composition.top.map((s) => `${s.name} ${valueShareText(s.share)}`).join("; ")}${composition.others ? `; outros ${composition.others.count} Card Sets ${valueShareText(composition.others.share)}` : ""}.`}
          >
            {composition.top.map((s, i) => (
              <span key={s.code} className={styles.stackSeg} data-tone={i} style={{ flexGrow: s.share }} />
            ))}
            {composition.others ? <span className={styles.stackSeg} data-tone="others" style={{ flexGrow: composition.others.share }} /> : null}
          </div>
          <ol className={styles.setList}>
            {composition.top.map((s, i) => (
              <li key={s.code}>
                <Link
                  href={acervoHref({ setCode: s.code })}
                  className={styles.setLink}
                  aria-label={`${s.name} (${s.code.toUpperCase()}): ${formatBrl(s.valueBrl)}, ${valueShareText(s.share)} do valor, ${plural(s.copies, "exemplar", "exemplares")}. Ver no Meu acervo.`}
                >
                  <span className={styles.swatch} data-tone={i} aria-hidden="true" />
                  <span className={styles.setName} aria-hidden="true">
                    {s.name}
                    <small>{s.code.toUpperCase()}</small>
                  </span>
                  <span className={styles.setValue} aria-hidden="true">
                    {formatBrl(s.valueBrl)}
                  </span>
                  <span className={styles.setShare} aria-hidden="true">
                    {valueShareText(s.share)}
                  </span>
                  <span className={styles.setBar} aria-hidden="true">
                    <span style={{ width: `${valueShareBarPercent(s.share / composition.top[0]!.share)}%` }} />
                  </span>
                </Link>
              </li>
            ))}
          </ol>
          {composition.others ? (
            <p className={styles.note}>
              <span className={styles.swatch} data-tone="others" aria-hidden="true" /> Outros {plural(composition.others.count, "Card Set", "Card Sets")}: {formatBrl(composition.others.valueBrl)} ·{" "}
              {valueShareText(composition.others.share)}
              {composition.unpricedSets > 0 ? ` · ${plural(composition.unpricedSets, "Card Set sem cotação", "Card Sets sem cotação")}` : ""}
            </p>
          ) : null}
          <TextLink href={ACERVO_PATH}>Valor por Card Set nos relatórios</TextLink>
        </>
      )}
    </article>
  );
}

// ---------------------------------------------------------------------------
// Coleções
// ---------------------------------------------------------------------------

/**
 * Completude das coleções — gráfico de barras verticais (DASH-V1-03, pedido do proprietário; modelo
 * de referência: barras em pílula com trilho, rótulo embaixo, destaque em cor diferente). Uma
 * barra por coleção ativa com objetivo (Set/Master Set), rótulo = código da coleção. A incompleta
 * mais próxima da completude (maior %) fica em dourado e vai para o rodapé. Mesma leitura da
 * Biblioteca (`get_my_collections`), sem SQL novo. Cada barra abre as faltantes da coleção.
 */
export async function CompletionCard({ retryHref }: { retryHref: string }) {
  const overview = await readCollectionsOverview();
  const bars = overview?.completion ?? [];
  const closest = bars.find((b) => b.id === overview?.closestId) ?? null;
  return (
    <article className={styles.card} aria-labelledby="dash-completude">
      <CardHead
        id="dash-completude"
        icon={<Target aria-hidden="true" />}
        title="Completude das coleções"
        aside={overview && bars.length > 0 ? <span className={styles.headNote}>{`${count(overview.complete)} de ${plural(bars.length, "completa", "completas")}`}</span> : null}
      />
      {overview === null ? (
        <ReadError what="as coleções" retryHref={retryHref} />
      ) : bars.length === 0 ? (
        <>
          <p className={styles.state}>Crie uma coleção de Set ou Master Set para acompanhar a completude de cada uma.</p>
          <TextLink href={libraryHref()}>Minhas coleções</TextLink>
        </>
      ) : (
        <>
          <ol className={styles.colChart} style={{ "--bars": bars.length } as React.CSSProperties}>
            {bars.map((bar) => {
              const isClosest = bar.id === closest?.id;
              const percent = progressPercent(bar.satisfied, bar.total);
              return (
                <li key={bar.id} className={styles.colItem} data-closest={isClosest || undefined}>
                  <Link
                    href={collectionHref(bar.id, "faltam")}
                    className={styles.colLink}
                    aria-label={`${bar.label}, ${bar.name} (${policyLabel(bar.policy)}): ${percent}, ${count(bar.satisfied)} de ${count(bar.total)}${bar.missing > 0 ? `, ${missingText(bar.missing).toLowerCase()}` : ", completa"}${isClosest ? ". Mais perto da completude" : ""}. Ver as faltantes.`}
                  >
                    <span className={styles.colValue} aria-hidden="true">
                      {percent}
                    </span>
                    <span className={styles.colTrack} aria-hidden="true">
                      <span className={styles.colFill} style={{ height: `${Math.max(progressWidth(bar.satisfied, bar.total), 4)}%` }} />
                    </span>
                    <span className={styles.colLabel} aria-hidden="true">
                      {bar.label}
                    </span>
                  </Link>
                </li>
              );
            })}
          </ol>
          {closest ? (
            <div className={styles.colFooter}>
              <p className={styles.colFooterText}>
                <span className={styles.colFooterName}>{closest.name}</span>
                <span>
                  Mais perto da completude · {count(closest.satisfied)} de {count(closest.total)} · {progressPercent(closest.satisfied, closest.total)}
                </span>
              </p>
              <Link href={collectionHref(closest.id, "faltam")} className={styles.colBadge}>
                {missingText(closest.missing)}
              </Link>
            </div>
          ) : (
            <p className={styles.note}>Todas as suas coleções com objetivo estão completas.</p>
          )}
        </>
      )}
    </article>
  );
}

// ---------------------------------------------------------------------------
// Peças comuns
// ---------------------------------------------------------------------------

function Stat({ id, icon, label, children }: { id: string; icon: React.ReactNode; label: string; children: React.ReactNode }) {
  return (
    <article className={styles.stat} aria-labelledby={id}>
      <h3 id={id} className={styles.statLabel}>
        <span className={styles.statIcon}>{icon}</span>
        {label}
      </h3>
      {children}
    </article>
  );
}

export function CardHead({ id, icon, title, aside }: { id: string; icon: React.ReactNode; title: string; aside?: React.ReactNode }) {
  return (
    <div className={styles.cardHead}>
      <h3 id={id} className={styles.cardTitle}>
        <span className={styles.cardIcon}>{icon}</span>
        {title}
      </h3>
      {aside}
    </div>
  );
}

/** Ação secundária discreta (texto + seta), no pé do bloco. */
export function TextLink({ href, children }: { href: string; children: React.ReactNode }) {
  return (
    <Link href={href} className={styles.textLink}>
      {children}
      <ArrowRight aria-hidden="true" />
    </Link>
  );
}

export function ReadError({ what, retryHref }: { what: string; retryHref: string }) {
  return (
    <p className={`${styles.state} ${styles.stateError}`} role="status">
      <AlertTriangle aria-hidden="true" />
      <span>
        Não conseguimos ler {what} agora. O restante do Dashboard continua disponível.{" "}
        <Link href={retryHref} className={styles.inlineLink} prefetch={false}>
          Tentar novamente
        </Link>
      </span>
    </p>
  );
}

/** Esqueleto de um indicador da faixa (sem números inventados). */
export function StatSkeleton({ label }: { label: string }) {
  return (
    <article className={styles.stat} aria-busy="true">
      <h3 className={styles.statLabel}>{label}</h3>
      <span className={`${styles.skeleton} ${styles.skeletonNumber}`} aria-hidden="true" />
      <span className={`${styles.skeleton} ${styles.skeletonLine}`} aria-hidden="true" />
      <span className={styles.srOnly}>Carregando…</span>
    </article>
  );
}

/** Esqueleto de um cartão (mesma moldura, sem números inventados); `cards` reserva o lugar das 3 cartas (sem CLS). */
export function CardSkeleton({ title, variant = "plain" }: { title: string; variant?: "plain" | "hero" | "cards" }) {
  return (
    <article className={variant === "hero" ? `${styles.card} ${styles.valueCard}` : styles.card} aria-busy="true">
      <div className={styles.cardHead}>
        <h3 className={styles.cardTitle}>{title}</h3>
      </div>
      {variant === "cards" ? (
        <div className={styles.topList} aria-hidden="true">
          {[0, 1, 2].map((i) => (
            <span key={i} className={`${styles.skeleton} ${styles.skeletonCard}`} />
          ))}
        </div>
      ) : (
        <>
          <span className={`${styles.skeleton} ${variant === "hero" ? styles.skeletonHero : styles.skeletonNumber}`} aria-hidden="true" />
          <span className={`${styles.skeleton} ${styles.skeletonLine}`} aria-hidden="true" />
          <span className={`${styles.skeleton} ${styles.skeletonLine} ${styles.skeletonShort}`} aria-hidden="true" />
        </>
      )}
      <span className={styles.srOnly}>Carregando…</span>
    </article>
  );
}
