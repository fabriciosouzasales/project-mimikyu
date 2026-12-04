import Link from "next/link";
import { type ReactNode, Suspense } from "react";
import { CalendarClock, ChevronDown, Gem, Landmark, LayoutGrid, ListOrdered, ScanSearch, Target } from "lucide-react";
import { CardZoomProvider, CardZoomTrigger } from "@/components/card/card-zoom";
import { CardArt } from "@/components/colecoes/acervo/card-art";
import { ACERVO_PATH, acervoHref } from "@/lib/colecoes/acervo";
import { count, plural, splitBrl } from "@/lib/dashboard/overview";
import { coverageSegments } from "@/lib/dashboard/value-insights";
import {
  type ValueItem,
  concentrationBands,
  fallbackExposure,
  priceBands,
  referenceDates,
  setValueVsCopies,
  unitRanking,
  valueConcentration,
  valueTreemap,
} from "@/lib/dashboard/value-panel";
import { readValuePanel } from "@/lib/dashboard/value-queries";
import { showcaseIdentity } from "@/lib/dashboard/value-showcase";
import { formatBrl } from "@/lib/reports/acervo-set-inventory";
import { valueShareText } from "@/lib/reports/acervo-value";
import { CardHead, CardSkeleton, ReadError, TextLink } from "./overview-blocks";
import styles from "./dashboard.module.css";

/**
 * Dashboard do Colecionador — painel Valor. DASH-V1-07A ("Patrimônio explicado") redesenhado no
 * DASH-V1-07B (contrato §32): dez indicadores em quatro blocos, narrativa Valor → Distribuição →
 * Concentração → Cartas → Qualidade da estimativa.
 *  1. Panorama patrimonial (V01 valor, V02 base de preço);
 *  2. Composição patrimonial (V03 treemap + V04 peso no valor × peso físico) · 7
 *     Valor por Card Set (lista completa com rolagem) · 5;
 *  3. Concentração e perfil (V05, V06, V09 — concentração e histograma juntos) · 7
 *     Qualidade da estimativa (V10 + ressalvas) · 5;
 *  4. Cartas em destaque (V07 + V08) — linha inteira.
 *  3. Cartas em destaque (V07 galeria por contribuição + V08 maior preço por exemplar) · 8
 *     Qualidade da estimativa (V10 exposição ao preço geral + ressalvas em divulgação progressiva) · 4.
 * Tudo da MESMA leitura da Visão geral (`readValuePanel`), sem SQL nova; centavos; sem cotação fora
 * da soma (nunca zero); sem histórico, sem linguagem de ganho/perda.
 */
export function ValuePanel({ retryHref }: { retryHref: string }) {
  return (
    <div className={styles.board}>
      <h2 className={styles.srOnly}>Valor</h2>
      <div className={styles.areaWide}>
        <Suspense fallback={<CardSkeleton title="Panorama patrimonial" variant="hero" />}>
          <PanoramaCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaVlSets}>
        <Suspense fallback={<CardSkeleton title="Composição patrimonial" />}>
          <CompositionCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaVlSetList}>
        <Suspense fallback={<CardSkeleton title="Valor por Card Set" />}>
          <SetListCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaVlConc}>
        <Suspense fallback={<CardSkeleton title="Concentração e perfil de preço" />}>
          <ConcentrationCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaVlQuality}>
        <Suspense fallback={<CardSkeleton title="Qualidade da estimativa" />}>
          <QualityCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaVlCards}>
        <Suspense fallback={<CardSkeleton title="Cartas em destaque" variant="cards" />}>
          <CardsCard retryHref={retryHref} />
        </Suspense>
      </div>
    </div>
  );
}

type Props = { retryHref: string };
type PanelData = NonNullable<Awaited<ReturnType<typeof readValuePanel>>>;

/** Estado comum: erro, acervo vazio, preço indisponível (tudo ou nada do R1-C) ou nada cotado. */
function blocked(data: Awaited<ReturnType<typeof readValuePanel>>, retryHref: string, what: string): ReactNode | null {
  if (data === null) return <ReadError what={what} retryHref={retryHref} />;
  if (data.inventory.totalCopies === 0)
    return (
      <>
        <p className={styles.state}>Seu acervo ainda não tem cartas. O valor estimado aparece assim que você registrar os primeiros exemplares.</p>
        <TextLink href={ACERVO_PATH}>Adicionar cartas</TextLink>
      </>
    );
  if (data.value === null) return <ReadError what="todos os preços de referência" retryHref={retryHref} />;
  if (data.value.totalBrl === null) return <p className={styles.state}>Nenhum exemplar do seu acervo tem referência de preço ainda — o valor fica indisponível, nunca zero.</p>;
  return null;
}

// ---------------------------------------------------------------------------
// 1. Panorama patrimonial — V01 · V02
// ---------------------------------------------------------------------------

async function PanoramaCard({ retryHref }: Props) {
  const data = await readValuePanel();
  const stop = blocked(data, retryHref, "o valor do acervo");
  return (
    <article className={`${styles.card} ${styles.valueCard} ${styles.vlHeroCard}`} aria-labelledby="dash-vl-panorama">
      <CardHead id="dash-vl-panorama" icon={<Landmark aria-hidden="true" />} title="Panorama patrimonial" aside={<TextLink href={ACERVO_PATH}>Relatórios do Meu acervo</TextLink>} />
      {stop ?? <PanoramaBody data={data!} />}
    </article>
  );
}

function PanoramaBody({ data }: { data: PanelData }) {
  const report = data.value!;
  const { main, cents } = splitBrl(formatBrl(report.totalBrl ?? 0));
  const segments = coverageSegments(report);
  const dates = referenceDates(report, data.at);
  const conc = valueConcentration(data.inventory);
  return (
    <div className={styles.vlPanorama}>
      <div className={styles.vlHero}>
        <p className={styles.vlHeroLabel}>Valor estimado do acervo</p>
        <p className={styles.vlHeroValue}>
          {main}
          <span>{cents}</span>
        </p>
        <p className={styles.vlHeroMeta}>
          Referência NM do mercado internacional, em reais · <CalendarClock aria-hidden="true" /> calculado em {dates.generated}
        </p>
      </div>

      <div className={styles.vlCoverage}>
        <p className={styles.vlCoverageHead}>
          <strong>{valueShareText(report.pricedCopies / report.totalCopies)}</strong>
          <span>
            dos {count(report.totalCopies)} exemplares têm referência de preço
            <small>Cobertura mede quantos têm preço, não a precisão do valor.</small>
          </span>
        </p>
        <div className={styles.vlSegbar} role="img" aria-label={`Base de preço dos exemplares: ${segments.map((s) => `${s.label}, ${count(s.copies)}`).join("; ")}.`}>
          {segments.map((s) => (
            <span key={s.id} className={styles.seg} data-kind={s.id} style={{ flexGrow: s.copies }} />
          ))}
        </div>
        <ul className={styles.vlCoverageKey}>
          {segments.map((s) => (
            <li key={s.id}>
              <span className={styles.swatch} data-kind={s.id} aria-hidden="true" />
              {s.id === "variant" ? "preço da variante" : s.id === "fallback" ? "preço geral da carta" : "sem preço (fora da soma)"} <strong>{count(s.copies)}</strong>
            </li>
          ))}
        </ul>
      </div>

      <dl className={styles.vlFacts}>
        <div>
          <dt>Cartas cotadas</dt>
          <dd>
            {count(conc?.items ?? 0)}
            <small> / {count(data.inventory.distinctItems)}</small>
          </dd>
        </div>
        <div>
          <dt>Card Sets com valor</dt>
          <dd>
            {count(report.pricedSetCount)}
            <small> / {count(report.setCount)}</small>
          </dd>
        </div>
      </dl>
      {!report.complete ? <p className={styles.note}>Leitura parcial: o acervo passou do limite desta visão.</p> : null}
    </div>
  );
}

// ---------------------------------------------------------------------------
// 2. Composição patrimonial — V03 · V04
// ---------------------------------------------------------------------------

async function CompositionCard({ retryHref }: Props) {
  const data = await readValuePanel();
  const stop = blocked(data, retryHref, "o valor por Card Set");
  const sets = stop ? null : setValueVsCopies(data!.value!);
  const tiles = sets ? valueTreemap(sets.rows, 4 / 3) : [];
  const named = tiles.filter((t) => t.code !== null);
  const scale = Math.max(...named.map((t) => Math.max(t.share, t.copiesShare)), 0.0001);
  return (
    <article className={`${styles.card} ${styles.cardTier2}`} aria-labelledby="dash-vl-sets">
      <CardHead id="dash-vl-sets" icon={<LayoutGrid aria-hidden="true" />} title="Composição patrimonial" aside={sets ? <span className={styles.headNote}>{plural(sets.rows.length, "Card Set com valor", "Card Sets com valor")}</span> : null} />
      {stop ?? (
        <>
          <div className={styles.vlCompGrid}>
          <div className={styles.vlTreemap} role="list" aria-label="Participação de cada Card Set no valor cotado (área proporcional)">
            {tiles.map((t, i) => {
              const label = `${t.name}: ${formatBrl(t.valueBrl)}, ${valueShareText(t.share)} do valor cotado e ${valueShareText(t.copiesShare)} dos exemplares.`;
              const room = t.w >= 14 && t.h >= 30 ? "full" : t.w >= 9 && t.h >= 18 ? "short" : t.w >= 10 && t.h >= 8 ? "line" : "none";
              const style = { left: `${t.x}%`, top: `${t.y}%`, width: `${t.w}%`, height: `${t.h}%` };
              const body = (
                <>
                  {room !== "none" ? (
                    <span className={styles.vlTileText} data-room={room} aria-hidden="true">
                      <strong>{t.code ? t.code.toUpperCase() : t.name}</strong>
                      {room === "full" ? <small>{t.code ? t.name : plural(t.sets, "Card Set", "Card Sets")}</small> : null}
                      <em>{valueShareText(t.share)}</em>
                    </span>
                  ) : null}
                </>
              );
              return t.code ? (
                <Link key={t.code} role="listitem" href={acervoHref({ setCode: t.code })} className={styles.vlTile} data-tone={i} style={style} aria-label={`${label} Ver no Meu acervo.`} title={label}>
                  {body}
                </Link>
              ) : (
                <span key="outros" role="listitem" className={styles.vlTile} data-tone="others" style={style} aria-label={label} title={label}>
                  {body}
                </span>
              );
            })}
          </div>

          <div className={styles.vlWeights}>
            <p className={styles.vlWeightsHead}>
              <span>Peso no valor × peso físico</span>
              <span className={styles.vlWeightsKey}>
                <i data-kind="value" aria-hidden="true" /> % do valor cotado <i data-kind="copies" aria-hidden="true" /> % dos exemplares
              </span>
            </p>
            <ul className={styles.vlWeightList}>
              {named.map((t, i) => {
                const a = (t.share / scale) * 100;
                const b = (t.copiesShare / scale) * 100;
                const ratio = t.copiesShare > 0 ? t.share / t.copiesShare : null;
                return (
                  <li key={t.code} aria-label={`${t.name}: ${valueShareText(t.share)} do valor cotado e ${valueShareText(t.copiesShare)} dos exemplares.`}>
                    <span className={styles.vlWeightName} aria-hidden="true">
                      <span className={styles.vlTileDot} data-tone={i} />
                      {t.code!.toUpperCase()}
                    </span>
                    <span className={styles.vlDumbbell} aria-hidden="true">
                      <span className={styles.vlDumbbellLink} style={{ left: `${Math.min(a, b)}%`, width: `${Math.abs(a - b)}%` }} />
                      <span className={styles.vlDotCopies} style={{ left: `${b}%` }} />
                      <span className={styles.vlDotValue} style={{ left: `${a}%` }} />
                    </span>
                    <span className={styles.vlWeightNums} aria-hidden="true">
                      {valueShareText(t.share)} <small>· {valueShareText(t.copiesShare)}</small>
                    </span>
                    <span className={styles.vlWeightRatio} data-high={ratio !== null && ratio >= 2 ? true : undefined} aria-hidden="true">
                      {ratio === null ? "—" : `${ratio.toLocaleString("pt-BR", { maximumFractionDigits: 1, minimumFractionDigits: 1 })}×`}
                    </span>
                  </li>
                );
              })}
            </ul>
            <p className={styles.chartFoot}>
              <span>× = peso no valor ÷ peso físico (acima de 2× em dourado). Não é valorização.</span>
            </p>
          </div>
          </div>

        </>
      )}
    </article>
  );
}

/** Todos os Card Sets com valor (ordem do R1-C), ao lado da composição, com rolagem própria. */
async function SetListCard({ retryHref }: Props) {
  const data = await readValuePanel();
  const stop = blocked(data, retryHref, "o valor por Card Set");
  const sets = stop ? null : setValueVsCopies(data!.value!);
  return (
    <article className={`${styles.card} ${styles.cardTier2} ${styles.vlSetListCard}`} aria-labelledby="dash-vl-setlist">
      <CardHead
        id="dash-vl-setlist"
        icon={<ListOrdered aria-hidden="true" />}
        title="Valor por Card Set"
        aside={sets ? <span className={styles.headNote}>{plural(sets.rows.length, "com valor", "com valor")}{sets.unpricedSets > 0 ? ` · ${sets.unpricedSets} sem cotação` : ""}</span> : null}
      />
      {stop ?? (
        <>
          <p className={styles.vlSetListHead} aria-hidden="true">
            <span>Card Set</span>
            <span>Valor</span>
            <span title="% do valor cotado · % dos exemplares">% valor · % ex.</span>
          </p>
          <ol className={styles.vlSetListBody}>
            {sets!.rows.map((s) => (
              <li key={s.code}>
                <Link
                  href={acervoHref({ setCode: s.code })}
                  className={styles.vlAllSetRow}
                  aria-label={`${s.name} (${s.code.toUpperCase()}): ${formatBrl(s.valueBrl)}, ${valueShareText(s.valueShare)} do valor cotado e ${valueShareText(s.copiesShare)} dos exemplares. Ver no Meu acervo.`}
                >
                  <span aria-hidden="true">
                    {s.name} <small>{s.code.toUpperCase()}</small>
                  </span>
                  <strong aria-hidden="true">{formatBrl(s.valueBrl)}</strong>
                  <small aria-hidden="true">
                    {valueShareText(s.valueShare)} · {valueShareText(s.copiesShare)}
                  </small>
                </Link>
              </li>
            ))}
          </ol>
        </>
      )}
    </article>
  );
}

// ---------------------------------------------------------------------------
// 3. Concentração e perfil de preço — V05 · V06 · V09
// ---------------------------------------------------------------------------

async function ConcentrationCard({ retryHref }: Props) {
  const data = await readValuePanel();
  const stop = blocked(data, retryHref, "a concentração do valor");
  const c = stop ? null : valueConcentration(data!.inventory);
  const bands = c ? concentrationBands(c) : null;
  const profile = stop ? null : priceBands(data!.inventory);
  const maxBand = profile ? Math.max(...profile.bands.map((b) => Math.max(b.copiesShare, b.valueShare)), 0.0001) : 1;
  return (
    <article className={`${styles.card} ${styles.cardTier2} ${styles.vlConcCard}`} aria-labelledby="dash-vl-conc">
      <CardHead id="dash-vl-conc" icon={<Target aria-hidden="true" />} title="Concentração e perfil de preço" />
      {stop ?? (c === null || bands === null ? (
        <p className={styles.state}>A concentração aparece quando houver cartas cotadas.</p>
      ) : (
        <div className={styles.vlConcGrid}>
          <div>
          <div className={styles.vlHalf}>
            <p className={styles.vlHalfNumber}>{count(c.halfCount)}</p>
            <p className={styles.vlHalfText}>
              <strong>{c.halfCount === 1 ? "carta sustenta" : "cartas sustentam"} metade do valor</strong>
              <span>
                {valueShareText(c.halfCount / c.items)} das {count(c.items)} cartas cotadas (carta + variante + idioma)
              </span>
            </p>
          </div>
          <div className={styles.vlConcBar} role="img" aria-label={`Valor cotado: 10 cartas de maior contribuição ${valueShareText(bands.top10)}; posições 11 a 50 ${valueShareText(bands.next40)}; demais ${valueShareText(bands.rest)}.`}>
            <span data-kind="top10" style={{ flexGrow: bands.top10 }} />
            <span data-kind="next40" style={{ flexGrow: bands.next40 }} />
            <span data-kind="rest" style={{ flexGrow: bands.rest }} />
          </div>
          <ul className={styles.vlConcKey}>
            <li>
              <i data-kind="top10" aria-hidden="true" /> Top 10 <strong>{valueShareText(c.top10Share)}</strong>
            </li>
            <li>
              <i data-kind="next40" aria-hidden="true" /> 11–50 <strong>{valueShareText(bands.next40)}</strong>
            </li>
            <li>
              <i data-kind="rest" aria-hidden="true" /> demais {count(Math.max(0, c.items - 50))} <strong>{valueShareText(bands.rest)}</strong>
            </li>
          </ul>

          </div>
          {profile ? (
            <div className={styles.vlProfile}>
              <p className={styles.vlProfileHead}>
                <span>Perfil de preço por exemplar</span>
                <span className={styles.vlWeightsKey}>
                  <i data-kind="copies" aria-hidden="true" /> exemplares <i data-kind="value" aria-hidden="true" /> valor
                </span>
              </p>
              <ol className={styles.vlHisto} aria-label="Exemplares cotados por faixa de referência por exemplar">
                {profile.bands.map((b) => (
                  <li key={b.id} aria-label={`${b.label}: ${plural(b.copies, "exemplar", "exemplares")} (${valueShareText(b.copiesShare)} dos cotados), ${valueShareText(b.valueShare)} do valor cotado.`}>
                    <span className={styles.vlHistoBars} aria-hidden="true">
                      <span className={styles.vlHistoCopies} style={{ height: `${(b.copiesShare / maxBand) * 100}%` }} />
                      <span className={styles.vlHistoValue} style={{ height: `${(b.valueShare / maxBand) * 100}%` }} />
                    </span>
                    <span className={styles.vlHistoCount} aria-hidden="true">
                      {count(b.copies)}
                    </span>
                    <span className={styles.vlHistoLabel} aria-hidden="true">
                      {b.label}
                    </span>
                  </li>
                ))}
              </ol>
              {profile.unpricedCopies > 0 ? <p className={styles.chartFoot}><span>{plural(profile.unpricedCopies, "exemplar sem preço fica", "exemplares sem preço ficam")} fora das faixas.</span></p> : null}
            </div>
          ) : null}
        </div>
      ))}
    </article>
  );
}

// ---------------------------------------------------------------------------
// 4. Cartas em destaque — V07 · V08
// ---------------------------------------------------------------------------

async function CardsCard({ retryHref }: Props) {
  const data = await readValuePanel();
  const stop = blocked(data, retryHref, "as cartas de maior contribuição");
  // Proprietário (2026-12-04): ordem por preço por exemplar (o 1º já é o maior unitário — sem selo extra).
  const rank = stop ? [] : unitRanking(data!.inventory, 10);
  return (
    <article className={`${styles.card} ${styles.cardTier2} ${styles.vlCardsCard}`} aria-labelledby="dash-vl-cards">
      <CardHead id="dash-vl-cards" icon={<Gem aria-hidden="true" />} title="Cartas em destaque" aside={<span className={styles.headNote}>maior preço por exemplar</span>} />
      {stop ?? (
        <CardZoomProvider>
          {/* Proprietário (2026-12-04): as 10 cartas numa só linha; as 3 primeiras maiores e em destaque. */}
          <ol className={styles.vlShelf} aria-label="Cartas por preço por exemplar">
            {rank.map((r, i) => (
              <RankTile key={`${r.cardVariantId}.${r.languageCode}`} item={r} rank={i + 1} artUrl={data!.artUrl(r.imagePath)} />
            ))}
          </ol>
          <p className={styles.chartFoot}>
            <span>Ordem pelo preço de referência por exemplar (NM internacional). Arte amplia; nome abre no Meu acervo.</span>
          </p>
        </CardZoomProvider>
      )}
    </article>
  );
}

function details(item: ValueItem): string {
  return [item.variantLabel, item.languageName ?? item.languageCode.toUpperCase()].filter(Boolean).join(" · ");
}

function itemHref(item: ValueItem): string {
  return acervoHref({ detail: { cardVariantId: item.cardVariantId, languageCode: item.languageCode } });
}

function RankTile({ item, rank, artUrl }: { item: ValueItem; rank: number; artUrl: string | null }) {
  const id = showcaseIdentity(item);
  const featured = rank <= 3;
  return (
    <li className={styles.vlTile10} data-featured={featured || undefined}>
      <CardZoomTrigger id={`dash-vl-${item.cardVariantId}.${item.languageCode}`} imageUrl={artUrl} name={item.cardName} className={styles.vlTileArt}>
        <CardArt src={artUrl} alt="" name={item.cardName} caption={id} priority={rank <= 3} sizes={featured ? "6.5rem" : "4.5rem"} />
        <span className={styles.vlRankBadge} data-small={featured ? undefined : true} aria-hidden="true">
          {rank}
        </span>
      </CardZoomTrigger>
      <div className={styles.vlTileInfo}>
        <Link href={itemHref(item)} className={styles.vlTileName} title={`${item.cardName} — ${id} · ${details(item)}${item.generalCardPrice ? " · preço geral da carta" : ""}`}>
          <span className={styles.srOnly}>{rank}º: </span>
          {item.cardName}
        </Link>
        <span className={styles.vlTileValue}>
          {formatBrl(item.unitBrl)}
          <span className={styles.srOnly}> por exemplar</span>
        </span>
        <small>{item.copies > 1 ? `${count(item.copies)} ex. · ${formatBrl(item.contributionBrl)}` : id}</small>
        {featured ? <small>{item.copies > 1 ? `${id} · ` : ""}{valueShareText(item.share)} do valor</small> : null}
      </div>
    </li>
  );
}

// ---------------------------------------------------------------------------
// 5. Qualidade da estimativa — V10 + ressalvas (divulgação progressiva)
// ---------------------------------------------------------------------------

async function QualityCard({ retryHref }: Props) {
  const data = await readValuePanel();
  const stop = blocked(data, retryHref, "a qualidade da estimativa");
  const report = stop ? null : data!.value!;
  const exp = stop ? null : fallbackExposure(data!.inventory);
  const dates = report ? referenceDates(report, data!.at) : null;
  return (
    <article className={`${styles.card} ${styles.cardTier2}`} aria-labelledby="dash-vl-quality">
      <CardHead id="dash-vl-quality" icon={<ScanSearch aria-hidden="true" />} title="Qualidade da estimativa" />
      {stop ?? (
        <>
          {exp ? (
            <div className={styles.vlExposure}>
              <p className={styles.vlExposureHead}>
                <strong>{valueShareText(1 - exp.fallbackShare)}</strong>
                <span>do valor vem de preço específico da variante</span>
              </p>
              <div className={styles.vlSegbar} role="img" aria-label={`Valor cotado por base de preço: preço da variante ${formatBrl(exp.variantBrl)}; preço geral da carta ${formatBrl(exp.fallbackBrl)} (${valueShareText(exp.fallbackShare)}).`}>
                <span className={styles.seg} data-kind="variant" style={{ flexGrow: exp.variantBrl }} />
                {exp.fallbackBrl > 0 ? <span className={styles.seg} data-kind="fallback" style={{ flexGrow: exp.fallbackBrl }} /> : null}
              </div>
              <dl className={styles.vlExposureNums}>
                <div>
                  <dt>
                    <span className={styles.swatch} data-kind="variant" aria-hidden="true" /> Variante
                  </dt>
                  <dd>{formatBrl(exp.variantBrl)}</dd>
                </div>
                <div>
                  <dt>
                    <span className={styles.swatch} data-kind="fallback" aria-hidden="true" /> Preço geral da carta
                  </dt>
                  <dd>
                    {formatBrl(exp.fallbackBrl)} <small>· {plural(exp.fallbackCopies, "exemplar", "exemplares")}</small>
                  </dd>
                </div>
              </dl>
              <p className={styles.vlExposureNote}>
                Preço geral da carta é menos específico (não distingue o acabamento), não necessariamente errado. {report!.unpricedCopies > 0 ? `${plural(report!.unpricedCopies, "exemplar sem preço fica", "exemplares sem preço ficam")} fora da soma.` : ""}
              </p>
            </div>
          ) : null}

          <ul className={styles.vlChips} aria-label="Método da estimativa">
            <li>NM internacional</li>
            <li>PTAX por data do preço</li>
            <li>Datas = alteração</li>
          </ul>

          <div className={styles.vlNotes}>
            <details>
              <summary>
                Referência NM, idioma e condição <ChevronDown aria-hidden="true" />
              </summary>
              <p>Todos os exemplares usam o preço de carta quase nova (NM) do mercado internacional, independente da condição e do idioma registrados. Não é preço de venda garantido.</p>
            </details>
            <details>
              <summary>
                Conversão para reais <ChevronDown aria-hidden="true" />
              </summary>
              <p>Preços em dólar viram reais pela PTAX de venda do dia em que cada preço foi registrado — o total combina cotações de datas diferentes.</p>
            </details>
            <details>
              <summary>
                Datas dos preços <ChevronDown aria-hidden="true" />
              </summary>
              <p>
                {dates?.changedFrom && dates.changedTo
                  ? dates.changedFrom === dates.changedTo
                    ? `Última alteração de preço em ${dates.changedTo}. `
                    : `Últimas alterações de preço entre ${dates.changedFrom} e ${dates.changedTo}. `
                  : ""}
                A fonte grava um preço quando ele muda; preço sem mudança não significa preço desatualizado.
              </p>
            </details>
          </div>
        </>
      )}
    </article>
  );
}
