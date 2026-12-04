import Link from "next/link";
import { Suspense } from "react";
import { Archive, ArrowRight, BookOpen, Box, Boxes, Gem, LayoutDashboard, LayoutGrid, ListOrdered, MapPin, MapPinOff, Package, ShieldCheck } from "lucide-react";
import { ACERVO_PATH, acervoHref } from "@/lib/colecoes/acervo";
import { LOCAIS_PATH, UNLOCATED_ACERVO_HREF, locationAcervoHref } from "@/lib/colecoes/storage-locations";
import {
  acervoOrganization,
  acervoPanorama,
  acervoUsage,
  conditionComposition,
  conditionNameWithPt,
  copiesHistogram,
  rarityComposition,
  setComposition,
  share,
  topSets,
  width,
} from "@/lib/dashboard/acervo-panel";
import { readAcervoInventory, readAcervoStorage, readConditionCounts, readRarityNames, readWithoutCollection } from "@/lib/dashboard/acervo-queries";
import { count, plural } from "@/lib/dashboard/overview";
import { SetTreemap } from "./acervo-charts";
import { ViewSwitch } from "./view-switch";
import { CardHead, CardSkeleton, ReadError, TextLink } from "./overview-blocks";
import styles from "./dashboard.module.css";

/**
 * Dashboard do Colecionador — DASH-V1-05: painel Acervo (`/?painel=acervo`). Perspectiva analítica
 * das cartas físicas do titular; a gestão continua no Meu acervo e em Meus locais (cada bloco leva
 * para lá, nada é editado aqui). Leituras homologadas, sem SQL nova (ver `acervo-queries.ts`).
 * Três faixas: Panorama → Composição (Card Set, exemplares por carta, raridade) → Organização e
 * conservação. DASH-V1-05A: hierarquia em três níveis — Panorama (herói), análises centrais (Card
 * Set, exemplares por carta, organização física) e complementares (raridade, conservação).
 * Cada bloco em `<Suspense>` próprio; a falha de um não derruba os outros.
 */
export function AcervoPanel({ retryHref }: { retryHref: string }) {
  return (
    <div className={styles.board}>
      <h2 className={styles.srOnly}>Acervo</h2>
      <div className={styles.areaWide}>
        <Suspense fallback={<CardSkeleton title="Panorama do acervo" variant="hero" />}>
          <PanoramaCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaAcSets}>
        <Suspense fallback={<CardSkeleton title="Onde está o acervo" />}>
          <SetsCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaAcRepeats}>
        <Suspense fallback={<CardSkeleton title="Exemplares por carta" />}>
          <RepeatsCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaAcRarity}>
        <Suspense fallback={<CardSkeleton title="Raridade" />}>
          <RarityCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaAcPlaces}>
        <Suspense fallback={<CardSkeleton title="Organização física" />}>
          <PlacesCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaAcCondition}>
        <Suspense fallback={<CardSkeleton title="Conservação" />}>
          <ConditionCard retryHref={retryHref} />
        </Suspense>
      </div>
    </div>
  );
}

function Partial({ children }: { children: React.ReactNode }) {
  return <p className={styles.note}>{children}</p>;
}

// ---------------------------------------------------------------------------
// 1. Panorama do acervo — possuir → em coleção / fora de coleção
// ---------------------------------------------------------------------------

async function PanoramaCard({ retryHref }: { retryHref: string }) {
  const [inv, without] = await Promise.all([readAcervoInventory(), readWithoutCollection()]);
  const p = inv ? acervoPanorama(inv.summary, inv.items, inv.complete) : null;
  const usage = p && without !== null ? acervoUsage(p.copies, without) : null;
  const main = p?.languages[0];
  return (
    <article className={`${styles.card} ${styles.valueCard}`} aria-labelledby="dash-ac-panorama">
      <CardHead id="dash-ac-panorama" icon={<Archive aria-hidden="true" />} title="Panorama do acervo" aside={<TextLink href={ACERVO_PATH}>Meu acervo</TextLink>} />
      {p === null ? (
        <ReadError what="o acervo" retryHref={retryHref} />
      ) : p.copies === 0 ? (
        <p className={styles.state}>Seu acervo ainda está vazio. Adicione cartas no Meu acervo para ver aqui como ele se distribui.</p>
      ) : (
        <div className={styles.panorama}>
          <div className={styles.panoramaHero}>
            <p className={styles.heroNumber}>{count(p.copies)}</p>
            <p className={styles.meta}>
              {p.copies === 1 ? "exemplar físico" : "exemplares físicos"} em {plural(p.sets, "Card Set", "Card Sets")}
            </p>
          </div>

          <div className={styles.panoramaModes}>
            {usage ? (
              <>
                <p className={styles.coverageHead}>
                  <span>Uso nas coleções</span>
                  <span className={styles.coverageValue}>{share(usage.inCollections, usage.total)}</span>
                </p>
                <div className={styles.segbar} role="img" aria-label={`${count(usage.inCollections)} exemplares em coleções e ${count(usage.outside)} fora de coleções.`}>
                  <span className={styles.stackSeg} data-tone="0" style={{ flexGrow: usage.inCollections }} />
                  <span className={styles.stackSeg} data-tone="others" style={{ flexGrow: usage.outside }} />
                </div>
                <ul className={styles.legend}>
                  <li>
                    <span className={styles.swatch} data-tone="0" aria-hidden="true" />
                    <span className={styles.legendLabel}>Em coleções</span>
                    <span className={styles.legendValue}>{count(usage.inCollections)}</span>
                  </li>
                  <li>
                    <span className={styles.swatch} data-tone="others" aria-hidden="true" />
                    <Link href={acervoHref({ collection: { kind: "none" } })} className={styles.legendLink}>
                      Fora de coleções
                    </Link>
                    <span className={styles.legendValue}>{count(usage.outside)}</span>
                  </li>
                </ul>
              </>
            ) : (
              <p className={styles.state}>Não foi possível ler agora quantos exemplares estão em coleções.</p>
            )}
          </div>

          <dl className={styles.miniStats}>
            <div>
              <dt>Diferentes</dt>
              <dd>{count(p.items)}</dd>
              <span>variante + idioma · {plural(p.variants, "variante", "variantes")}</span>
            </div>
            <div>
              <dt>Repetidos</dt>
              <dd>{count(p.duplicates)}</dd>
              <span>exemplares além do 1º</span>
            </div>
            <div>
              <dt>Idiomas</dt>
              <dd>{count(p.languages.length)}</dd>
              <span>{main ? `${main.name} ${share(main.copies, p.copies)}` : "—"}</span>
            </div>
          </dl>
          {!p.reconciled ? <Partial>Leitura parcial: os detalhes por carta não fecharam com o total do acervo agora.</Partial> : null}
        </div>
      )}
    </article>
  );
}

// ---------------------------------------------------------------------------
// 2. Composição
// ---------------------------------------------------------------------------

async function SetsCard({ retryHref }: { retryHref: string }) {
  const inv = await readAcervoInventory();
  const total = inv?.summary.totalCopies ?? 0;
  const sets = inv ? setComposition(inv.items, total) : null;
  const highlights = sets ? topSets(sets, total, 5) : null;
  const mapData = sets ? topSets(sets, total, 11) : null;
  return (
    <article className={`${styles.card} ${styles.cardTier2}`} aria-labelledby="dash-ac-sets">
      <CardHead id="dash-ac-sets" icon={<LayoutGrid aria-hidden="true" />} title="Onde está o acervo" />
      {inv === null || sets === null || highlights === null || mapData === null ? (
        <ReadError what="a composição do acervo" retryHref={retryHref} />
      ) : sets.length === 0 ? (
        <p className={styles.state}>Os Card Sets aparecem aqui quando houver cartas no acervo.</p>
      ) : (
        <>
          <ViewSwitch
            label="Forma da distribuição por Card Set"
            options={[
              { label: "Destaques", icon: <ListOrdered aria-hidden="true" /> },
              { label: "Mapa", icon: <LayoutDashboard aria-hidden="true" /> },
            ]}
          >
            <SetHighlights sets={highlights.top} others={highlights.others} total={total} setCount={sets.length} />
            <SetTreemap
              height={196}
              data={[
                ...mapData.top.map((s) => ({ id: s.code, code: s.code, name: s.name, copies: s.copies, items: s.items, shareText: s.shareText, href: acervoHref({ setCode: s.code }) })),
                ...(mapData.others
                  ? [
                      {
                        id: "outros",
                        code: `+${mapData.others.count}`,
                        name: `outros ${plural(mapData.others.count, "Card Set", "Card Sets")}`,
                        copies: mapData.others.copies,
                        items: sets.slice(11).reduce((a, x) => a + x.items, 0),
                        shareText: mapData.others.shareText,
                        href: ACERVO_PATH,
                      },
                    ]
                  : []),
              ]}
              ariaLabel={`Exemplares por Card Set: ${mapData.top.map((s) => `${s.code} ${count(s.copies)}`).join("; ")}${mapData.others ? `; outros ${mapData.others.count} Card Sets ${count(mapData.others.copies)}` : ""}.`}
            />
          </ViewSwitch>
          <ul className={styles.chartLinks} aria-label="Todos os Card Sets do acervo">
            {sets.map((s) => (
              <li key={s.code}>
                <Link href={acervoHref({ setCode: s.code })}>
                  {s.code} · {s.name}: {count(s.copies)} exemplares, {s.shareText}
                </Link>
              </li>
            ))}
          </ul>
        </>
      )}
    </article>
  );
}

/**
 * Destaques (padrão): uma faixa proporcional com todos os Sets (os 5 maiores em dourado, os demais
 * somados num só segmento — área verdadeira, nada omitido) e a lista editorial dos 5 maiores.
 */
function SetHighlights({
  sets,
  others,
  total,
  setCount,
}: {
  sets: ReturnType<typeof setComposition>;
  others: { count: number; copies: number; shareText: string } | null;
  total: number;
  setCount: number;
}) {
  const topShare = share(sets.reduce((a, x) => a + x.copies, 0), total);
  return (
    <div className={styles.setHi}>
      <p className={styles.setHiLead}>
        <strong>{topShare}</strong> dos exemplares em {plural(sets.length, "Card Set", "Card Sets")} · {plural(setCount, "Set", "Sets")} no total
      </p>
      <div className={styles.segbar} role="img" aria-label={`${sets.map((x) => `${x.code} ${x.shareText}`).join(", ")}${others ? `; outros ${others.count} Card Sets ${others.shareText}` : ""}.`}>
        {sets.map((x, i) => (
          <span key={x.code} className={styles.stackSeg} data-tone={i} style={{ flexGrow: x.copies }} />
        ))}
        {others ? <span className={styles.stackSeg} data-tone="others" style={{ flexGrow: others.copies }} /> : null}
      </div>
      <ol className={styles.setRank}>
        {sets.map((x, i) => (
          <li key={x.code}>
            <Link href={acervoHref({ setCode: x.code })} className={styles.setRankRow}>
              <span className={styles.swatch} data-tone={i} aria-hidden="true" />
              <span className={styles.setRankCode}>{x.code}</span>
              <span className={styles.setRankName}>{x.name}</span>
              <span className={styles.setRankValue}>{count(x.copies)}</span>
              <span className={styles.setRankShare}>{x.shareText}</span>
            </Link>
          </li>
        ))}
        {others ? (
          <li>
            <Link href={ACERVO_PATH} className={`${styles.setRankRow} ${styles.setRankOthers}`}>
              <span className={styles.swatch} data-tone="others" aria-hidden="true" />
              <span className={styles.setRankCode}>+{others.count}</span>
              <span className={styles.setRankName}>outros Card Sets</span>
              <span className={styles.setRankValue}>{count(others.copies)}</span>
              <span className={styles.setRankShare}>{others.shareText}</span>
            </Link>
          </li>
        ) : null}
      </ol>
    </div>
  );
}

async function RarityCard({ retryHref }: { retryHref: string }) {
  const [inv, catalog] = await Promise.all([readAcervoInventory(), readRarityNames()]);
  // Todas as raridades, sem agrupar em "outras" (pedido do proprietário): 7 linhas visíveis e as
  // demais por rolagem dentro da lista. Sem raridade / não identificada continuam à parte, no fim.
  const bands = inv ? rarityComposition(inv.items, catalog, inv.summary.totalCopies, Number.POSITIVE_INFINITY) : null;
  const tone = (b: { kind: string }, i: number) => (b.kind === "rarity" && i < 7 ? i : "others");
  return (
    <article className={`${styles.card} ${styles.cardTier3}`} aria-labelledby="dash-ac-rarity">
      <CardHead id="dash-ac-rarity" icon={<Gem aria-hidden="true" />} title="Raridade" />
      {inv === null ? (
        <ReadError what="a composição do acervo" retryHref={retryHref} />
      ) : bands === null ? (
        <p className={styles.state}>Os nomes das raridades não puderam ser lidos agora.</p>
      ) : bands.length === 0 ? (
        <p className={styles.state}>Aparece quando houver cartas no acervo.</p>
      ) : (
        <>
          <p className={styles.statCompact}>
            <strong>{bands[0]!.shareText}</strong> {bands[0]!.label}
          </p>
          <div className={styles.segbar} role="img" aria-label={`Exemplares por raridade: ${bands.map((b) => `${b.label} ${count(b.copies)}`).join(", ")}.`}>
            {bands.map((b, i) => (
              <span key={b.key} className={styles.stackSeg} data-tone={tone(b, i)} style={{ flexGrow: b.copies }} />
            ))}
          </div>
          <ul className={`${styles.keyList} ${styles.keyListScroll}`} aria-label={`Todas as ${bands.length} raridades do acervo`} tabIndex={0}>
            {bands.map((b, i) => (
              <li key={b.key}>
                <span className={styles.swatch} data-tone={tone(b, i)} aria-hidden="true" />
                <span className={styles.keyLabel}>{b.label}</span>
                <span className={styles.keyValue}>
                  {count(b.copies)} <small>{b.shareText}</small>
                </span>
              </li>
            ))}
          </ul>
        </>
      )}
    </article>
  );
}

async function RepeatsCard({ retryHref }: { retryHref: string }) {
  const inv = await readAcervoInventory();
  const buckets = inv ? copiesHistogram(inv.items) : null;
  const maxItems = Math.max(1, ...(buckets ?? []).map((b) => b.items));
  const totalItems = inv?.items.length ?? 0;
  const repeated = buckets ? buckets.slice(1).reduce((a, b) => a + b.items, 0) : 0;
  return (
    <article className={`${styles.card} ${styles.cardTier2}`} aria-labelledby="dash-ac-repeats">
      <CardHead id="dash-ac-repeats" icon={<Boxes aria-hidden="true" />} title="Exemplares por carta" />
      {inv === null || buckets === null ? (
        <ReadError what="a composição do acervo" retryHref={retryHref} />
      ) : totalItems === 0 ? (
        <p className={styles.state}>Aparece quando houver cartas no acervo.</p>
      ) : (
        <>
          <p className={styles.statNumber}>
            {count(repeated)}
            <span className={styles.statUnit}>
              de {count(totalItems)} cartas diferentes têm 2+ exemplares ({share(repeated, totalItems)})
            </span>
          </p>
          <ol className={styles.histo} aria-label="Cartas diferentes (variante + idioma) por número de exemplares">
            {buckets.map((b) => {
              const label = b.key === "5+" ? "5 ou mais exemplares" : b.key === "1" ? "1 exemplar" : `${b.key} exemplares`;
              const text = `${count(b.items)} ${b.items === 1 ? "carta diferente" : "cartas diferentes"} com ${label} (${share(b.items, totalItems)})${b.extra > 0 ? ` · ${count(b.extra)} exemplares além do 1º` : ""}`;
              return (
                <li key={b.key} className={styles.histoItem} data-single={b.key === "1" || undefined} title={text}>
                  <span className={styles.srOnly}>{text}</span>
                  <span className={styles.histoValue} aria-hidden="true">
                    {count(b.items)}
                  </span>
                  <span className={styles.histoTrack} aria-hidden="true">
                    <span className={styles.histoFill} style={{ height: `${Math.max(b.items > 0 ? 4 : 0, (b.items / maxItems) * 100)}%` }} />
                  </span>
                  <span className={styles.histoLabel} aria-hidden="true">
                    {b.key === "5+" ? "5+" : `${b.key}×`}
                    <small>{share(b.items, totalItems)}</small>
                  </span>
                </li>
              );
            })}
          </ol>
          <p className={styles.chartFoot}>
            <span>Cada coluna: cartas diferentes (variante + idioma) com aquele número de exemplares.</span>
          </p>
        </>
      )}
    </article>
  );
}

// ---------------------------------------------------------------------------
// 3. Organização física e conservação
// ---------------------------------------------------------------------------

/** Ícone discreto por tipo de local (vocabulário 5212); tipo desconhecido → arquivo genérico. */
function KindIcon({ code }: { code: string | null }) {
  if (code === "BINDER") return <BookOpen aria-hidden="true" />;
  if (code === "ETB") return <Package aria-hidden="true" />;
  if (code === "BOX") return <Box aria-hidden="true" />;
  return <Archive aria-hidden="true" />;
}

async function PlacesCard({ retryHref }: { retryHref: string }) {
  const storage = await readAcervoStorage();
  // Todos os locais com exemplares (pedido do proprietário): 5 visíveis e os demais por rolagem.
  const o = storage ? acervoOrganization(storage.summary, storage.locations, Number.POSITIVE_INFINITY) : null;
  return (
    <article className={`${styles.card} ${styles.cardTier2}`} aria-labelledby="dash-ac-places">
      <CardHead id="dash-ac-places" icon={<MapPin aria-hidden="true" />} title="Organização física" aside={<TextLink href={LOCAIS_PATH}>Meus locais</TextLink>} />
      {o === null ? (
        <ReadError what="os locais" retryHref={retryHref} />
      ) : o.total === 0 ? (
        <p className={styles.state}>Quando houver cartas, aqui aparece onde elas estão guardadas.</p>
      ) : (
        <div className={styles.placesBody}>
          <div className={styles.placesCoverage}>
            <p className={styles.statNumber}>
              {o.coverageText}
              <span className={styles.statUnit}>com local definido</span>
            </p>
            <div className={styles.segbar} role="img" aria-label={`Por tipo de local: ${o.kinds.map((k) => `${k.label} ${count(k.copies)}`).join(", ")}; sem local ${count(o.unlocated)}.`}>
              {o.kinds.map((k, i) => (
                <span key={k.key} className={styles.stackSeg} data-tone={i} style={{ flexGrow: k.copies }} />
              ))}
              {o.unlocated > 0 ? <span className={styles.stackSeg} data-tone="others" style={{ flexGrow: o.unlocated }} /> : null}
            </div>
            {o.unlocated > 0 ? (
              <Link href={UNLOCATED_ACERVO_HREF} className={styles.pillAction}>
                <MapPinOff aria-hidden="true" />
                {plural(o.unlocated, "exemplar", "exemplares")} sem local
                <ArrowRight aria-hidden="true" />
              </Link>
            ) : (
              <p className={styles.chartFoot}>
                <span>Todos os exemplares têm local.</span>
              </p>
            )}
          </div>

          <ul className={styles.kindList} aria-label="Exemplares por tipo de local">
            {o.kinds.map((k, i) => (
              <li key={k.key}>
                <span className={styles.kindIcon} data-tone={i}>
                  <KindIcon code={k.key === "none" ? null : k.key} />
                </span>
                <span className={styles.kindText}>
                  <span className={styles.kindLabel}>{k.label}</span>
                  <span className={styles.kindMeta}>{plural(k.locations, "local", "locais")}</span>
                </span>
                <span className={styles.kindValue}>
                  {count(k.copies)} <small>{k.shareText}</small>
                </span>
              </li>
            ))}
          </ul>

          <div className={styles.placesTop}>
            <p className={styles.placesHead}>Locais com mais exemplares</p>
            <ol className={styles.placeList} aria-label={`${plural(o.top.length, "local", "locais")} com exemplares, do maior para o menor`} tabIndex={0}>
              {o.top.map((l) => (
                <li key={l.id}>
                  <Link href={locationAcervoHref(l.id)} className={styles.placeRow}>
                    <span className={styles.placeName} title={l.name}>
                      {l.name}
                    </span>
                    <span className={styles.placeCount}>
                      {count(l.cardCount)} <small>{l.shareText}</small>
                    </span>
                  </Link>
                </li>
              ))}
            </ol>
          </div>
          {!o.reconciled ? <Partial>Distribuição parcial: as contagens dos locais não fecharam com o resumo agora.</Partial> : null}
        </div>
      )}
    </article>
  );
}

async function ConditionCard({ retryHref }: { retryHref: string }) {
  const [counts, inv] = await Promise.all([readConditionCounts(), readAcervoInventory()]);
  const total = inv?.summary.totalCopies ?? (counts ? counts.reduce((a, c) => a + c.copies, 0) : 0);
  const comp = counts ? conditionComposition(counts, total) : null;
  const nm = comp?.bands.find((b) => b.code === "NM");
  return (
    <article className={`${styles.card} ${styles.cardTier3}`} aria-labelledby="dash-ac-condition">
      <CardHead id="dash-ac-condition" icon={<ShieldCheck aria-hidden="true" />} title="Conservação" />
      {comp === null ? (
        <ReadError what="a condição dos exemplares" retryHref={retryHref} />
      ) : total === 0 ? (
        <p className={styles.state}>A condição declarada de cada exemplar aparece aqui.</p>
      ) : (
        <>
          <p className={styles.statCompact}>
            <strong>{nm ? nm.shareText : "0%"}</strong> NM · {conditionNameWithPt("NM", "Near Mint")}
          </p>
          <div className={styles.condBar} role="img" aria-label={`Condição declarada: ${comp.bands.map((b) => `${b.short} ${conditionNameWithPt(b.code, b.name)} ${count(b.copies)}`).join(", ")}.`}>
            {comp.bands.map((b) => (
              <span key={b.code} className={styles.condSeg} data-cond={b.code} style={{ width: `${width(b.copies, total)}%` }} />
            ))}
          </div>
          <ul className={`${styles.keyList} ${styles.condKey}`}>
            {comp.bands.map((b) => (
              <li key={b.code} title={`${b.short} · ${conditionNameWithPt(b.code, b.name)}`}>
                <span className={styles.condDot} data-cond={b.code} aria-hidden="true" />
                <span className={styles.keyLabel}>
                  <strong>{b.short}</strong> {conditionNameWithPt(b.code, b.name)}
                </span>
                <span className={styles.keyValue}>
                  {count(b.copies)} <small>{b.shareText}</small>
                </span>
              </li>
            ))}
          </ul>
          <p className={styles.chartFoot}>
            <span>Condição declarada no cadastro, não uma avaliação ou certificação.</span>
          </p>
          {!comp.reconciled ? <Partial>Leitura parcial: a soma das condições não fechou com o total do acervo agora.</Partial> : null}
        </>
      )}
    </article>
  );
}
