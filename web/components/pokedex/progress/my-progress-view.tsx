import Link from "next/link";
import { AlertTriangle, ArrowLeft, ArrowRight, Check, Compass, Flag, LibraryBig, Sparkles } from "lucide-react";
import { PokedexBulkLauncher } from "@/components/colecoes/colecoes/pokedex-bulk-link";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { PokedexLens } from "@/components/pokedex/detail/pokedex-lens";
import { SpeciesArtwork } from "@/components/pokedex/species-artwork";
import { Button } from "@/components/ui/button";
import heroStyles from "@/components/pokedex/pokedex-national.module.css";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import libraryStyles from "@/components/colecoes/colecoes/colecoes.module.css";
import manageStyles from "@/components/colecoes/colecoes/collection-manage.module.css";
import { generationNumeral, pokedexHref } from "@/lib/colecoes/pokedex";
import { speciesArtworkUrl } from "@/lib/pokedex/artwork";
import type { EvolutionModel } from "@/lib/pokedex/evolution";
import { myPokedexCollectionHref } from "@/lib/pokedex/my-collection";
import { type MissingPosition, type MissingSummary, type Situation, heldUnlinkedSummary, missingHref as p8bHref } from "@/lib/pokedex/missing";
import {
  type GenerationProgress,
  MY_POKEDEX_PROGRESS_PATH,
  PROGRESS_MILESTONES,
  type ProgressModel,
  generationLabel,
  myPokedexProgressHref,
  percentOneDecimal,
  percentText,
  pokemonCount,
  recommendationComparison,
  recommendationText,
} from "@/lib/pokedex/progress";
import { trainerJourney } from "@/lib/pokedex/trainer-levels";
import { HistorySection } from "./history-section";
import { TrainerJourney } from "./trainer-journey";
import styles from "./my-progress.module.css";
import page from "./progress-page.module.css";

const N = new Intl.NumberFormat("pt-BR");

/** Até quantos rostos da próxima conquista aparecem, numa só fileira (o resto vira "+N"). */
const FACES = 5;

/**
 * Pokédex P8 — "Meu progresso" (P8-UX, terceira rodada).
 *
 * Uma ideia visual dominante: a TRILHA da Pokédex. Uma única faixa de 0 ao total do objetivo,
 * dividida exatamente como o produto já classifica cada espécie — conquistada · pronta no acervo ·
 * em outra coleção · sem carta (P8-A + P8-B, mesma soma) —, com os marcos 25/50/75/100 fincados
 * nela e "você está aqui" no fim do conquistado. O mesmo código visual se repete, vertical, em
 * cada geração (o horizonte das gerações), e a evolução (P8-H) fecha a trilha em uma frase.
 *
 * Entre os dois, a próxima conquista: a recomendação existente (P8-02), com os rostos das espécies
 * prontas e a ÚNICA ação de conquista da página (o mesmo lote revisado antes de confirmar).
 *
 * Só apresentação: R1, 5201, 5211, 5399, 5400 (rostos) e 5401; nenhuma regra ou escrita nova.
 */
export function MyProgressView({
  collectionId,
  collectionName,
  model,
  readyState,
  archived,
  canSwitch,
  missing = null,
  evolution = null,
  readyFaces = null,
  nowDay = "",
  nationalTotal = null,
}: {
  collectionId: string;
  collectionName: string;
  model: ProgressModel;
  /** `failed`: a 5201 ou a 5211 não responderam — a página nunca mostra "0 prontos" nesse caso. */
  readyState: "ok" | "failed";
  archived: boolean;
  canSwitch: boolean;
  /** P8-B (5399): `failed` = leitura falhou (nunca vira zero); `null` = sem dados (arquivada). */
  missing?: MissingSummary | "failed" | null;
  /** P8-H (5401): `failed` = leitura falhou; `null` = não exibir. */
  evolution?: EvolutionModel | "failed" | null;
  /** P8-B (5400): espécies prontas da geração recomendada (rostos); `null` = sem leitura. */
  readyFaces?: { items: MissingPosition[]; total: number } | null;
  /** Dia de Brasília da leitura (ponto "agora" do gráfico da jornada). */
  nowDay?: string;
  /** Total da Pokédex Nacional (soma das gerações da 5201); `null` = sem leitura, sem Jornada. */
  nationalTotal?: number | null;
}) {
  const collectionHref = myPokedexCollectionHref(collectionId);
  const readyKnown = readyState === "ok" && !archived;
  const summary = missing !== null && missing !== "failed" ? missing : null;
  const generationHref = (generation: GenerationProgress): string => {
    if (!summary) return pokedexHref(collectionId, "faltam", generation.code, null, collectionHref);
    const row = summary.generations.find((g) => g.code === generation.code);
    const situation: Situation = generation.ready > 0 ? "AVAILABLE" : row && row.elsewhere > 0 ? "ELSEWHERE" : "NOT_FOUND";
    return p8bHref(collectionId, situation, generation.code);
  };
  const journey = nationalTotal === null ? null : trainerJourney(model.owned, nationalTotal);
  const recommended = readyKnown && "generation" in model.recommendation ? model.recommendation.generation.code : null;

  return (
    <div className={acervoStyles.root}>
      <header className={`${acervoStyles.hero} ${libraryStyles.libraryHero} ${page.hero}`}>
        <div className={acervoStyles.stageGlow} aria-hidden="true" />
        <PokedexLens className={heroStyles.myCollectionLens} />
        <div className={manageStyles.heroBar}>
          <Link href={collectionHref} className={`${libraryStyles.backLink} ${styles.backToCollection} ${page.barLink}`} aria-label={`Voltar para a coleção ${collectionName}`}>
            <ArrowLeft className="h-4 w-4 shrink-0" aria-hidden="true" />
            <span className={styles.backName}>{collectionName}</span>
          </Link>
          {canSwitch ? (
            <div className={manageStyles.heroBarActions}>
              <Link href={MY_POKEDEX_PROGRESS_PATH} className={`${libraryStyles.backLink} ${page.barLink}`}>
                <LibraryBig className="h-4 w-4" aria-hidden="true" />
                Outra coleção
              </Link>
            </div>
          ) : null}
        </div>
        <ProgressHeader collectionId={collectionId} model={model} showReady={readyKnown} summary={summary} missing={missing} />
      </header>

      <section className={`${styles.moduleRegion} ${page.region}`} aria-label="Progresso da coleção">
        <div className={page.layout}>
          {/* Jornada e oportunidade formam um par: no desktop largo, as duas faixas têm a mesma altura. */}
          <div className={page.pair}>
          {journey ? <TrainerJourney journey={journey} objectiveTotal={model.total} /> : null}

          {archived ? (
            <section className={page.next} aria-labelledby="progresso-arquivada">
              <div className={page.nextText}>
                <h2 id="progresso-arquivada" className={page.nextTitle}>
                  Coleção arquivada
                </h2>
                <p className={page.text}>Uma coleção arquivada fica só para consulta. Para voltar a conquistar Pokémon, reative-a na página da coleção.</p>
                <Button asChild variant="outline" className="min-h-11 self-start md:min-h-10">
                  <Link href={collectionHref}>Ir para a coleção</Link>
                </Button>
              </div>
            </section>
          ) : (
            <NextConquest collectionId={collectionId} model={model} readyState={readyState} faces={readyFaces} generationHref={generationHref} />
          )}
          </div>

          <Skyline model={model} summary={summary} showReady={readyKnown} recommended={recommended} generationHref={generationHref} />

          {evolution ? <HistorySection evolution={evolution} nowDay={nowDay} /> : null}
        </div>
      </section>
    </div>
  );
}

// ---------------------------------------------------------------------------
// A trilha — onde estou, o que falta e como venho evoluindo, numa só faixa
// ---------------------------------------------------------------------------

type Segment = { key: "owned" | "ready" | "elsewhere" | "none"; value: number; label: string };

function trailSegments(model: ProgressModel, summary: MissingSummary | null, showReady: boolean): Segment[] {
  const owned: Segment = { key: "owned", value: model.owned, label: model.owned === 1 ? "conquistada" : "conquistadas" };
  if (summary && showReady) {
    // A soma canônica da P8-B: faltantes = prontas + em outra coleção + sem carta.
    return [
      owned,
      { key: "ready", value: summary.scope.available, label: summary.scope.available === 1 ? "pronta no acervo" : "prontas no acervo" },
      { key: "elsewhere", value: summary.scope.elsewhere, label: "em outras coleções" },
      { key: "none", value: summary.scope.notFound, label: "sem carta" },
    ];
  }
  if (showReady && model.ready > 0) {
    return [owned, { key: "ready", value: model.ready, label: "prontas no acervo" }, { key: "none", value: model.missing - model.ready, label: "ainda faltam" }];
  }
  return [owned, { key: "none", value: model.missing, label: "ainda faltam" }];
}

function ProgressHeader({
  collectionId,
  model,
  showReady,
  summary,
  missing,
}: {
  collectionId: string;
  model: ProgressModel;
  showReady: boolean;
  summary: MissingSummary | null;
  missing: MissingSummary | "failed" | null;
}) {
  const segments = trailSegments(model, summary, showReady);
  const next = model.nextMilestone;
  const held = summary ? heldUnlinkedSummary(summary.scope.heldUnlinked) : null;
  const describe = segments.map((s) => `${N.format(s.value)} ${s.label}`).join(", ");
  const pct = model.complete ? "100%" : percentText(model.owned, model.total);

  return (
    <div className={page.head}>
      <div className={page.headTop}>
        <div className={page.headTitle}>
          <h1 className={`${acervoStyles.title} ${page.title}`}>Meu progresso</h1>
          <p className={page.headLede}>Sua jornada para completar a Pokédex.</p>
        </div>
        <p className={page.figure} aria-label={`${N.format(model.owned)} de ${N.format(model.total)} espécies conquistadas, ${pct}`}>
          <span className={page.figureOwned}>{N.format(model.owned)}</span>
          <span className={page.figureOf}>/ {N.format(model.total)} espécies</span>
          <span className={page.figurePct}>{pct}</span>
        </p>
      </div>

      <div className={page.trackHead}>
        <span>Sua Pokédex hoje</span>
        {!model.complete && next ? (
          <span className={page.trackNext}>
            <Flag className="h-3.5 w-3.5" aria-hidden="true" />
            Próximo marco: <strong>{next.percent === 100 ? "completa" : `${next.percent}%`},</strong> faltam {N.format(next.needed)}
            {showReady && next.reachableWithReady ? <span className={page.trackNextHint}> (seu acervo já basta)</span> : null}
          </span>
        ) : model.complete ? (
          <span className={page.trackNext}>Objetivo completo</span>
        ) : null}
      </div>

      <div className={page.track} role="img" aria-label={`Trilha da Pokédex: ${describe}, de ${N.format(model.total)} espécies.`}>
        <div className={page.band}>
          {segments.map((s) =>
            s.value > 0 ? <span key={s.key} className={page.segment} data-kind={s.key} style={{ flexGrow: s.value }} /> : null,
          )}
        </div>
        {PROGRESS_MILESTONES.map((percent) => {
          const reached = model.percent >= percent;
          const isNext = next?.percent === percent;
          return (
            <span
              key={percent}
              className={page.flag}
              data-reached={reached || undefined}
              data-next={isNext || undefined}
              data-end={percent === 100 || undefined}
              style={{ left: `${percent}%` }}
              aria-hidden="true"
            >
              <span className={page.flagLabel}>
                {reached ? <Check className="h-3 w-3" /> : null}
                {percent}%
              </span>
            </span>
          );
        })}
      </div>

      <div className={page.legend}>
        <p className={`${page.legendItem} ${page.legendOwned}`}>
          <span className={page.swatch} data-kind="owned" aria-hidden="true" />
          <strong>{N.format(segments[0]!.value)}</strong> {segments[0]!.label}
        </p>
        {segments.length > 1 && !model.complete ? (
          <div className={page.legendGroup}>
            <span className={page.legendGroupLabel}>{segments.length > 2 ? "Do que falta, hoje:" : "Falta:"}</span>
            <ul className={page.legendList}>
              {segments.slice(1).map((s) => (
                <li key={s.key} className={page.legendItem}>
                  <span className={page.swatch} data-kind={s.key} aria-hidden="true" />
                  <strong>{N.format(s.value)}</strong> {s.label}
                </li>
              ))}
            </ul>
          </div>
        ) : null}
      </div>

      {missing === "failed" ? (
        <p className={page.note} role="status">
          <AlertTriangle className="h-4 w-4" aria-hidden="true" />
          <span>
            Não conseguimos separar o que falta por situação agora.{" "}
            <Link href={myPokedexProgressHref(collectionId)} className={page.link}>
              Tentar novamente
            </Link>
          </span>
        </p>
      ) : null}

      <div className={page.headFoot}>
        {held || (summary && summary.unidentifiedCopies > 0) ? (
          <p className={page.fine}>
            {held ? `${held} ` : ""}
            {summary && summary.unidentifiedCopies > 0
              ? `${N.format(summary.unidentifiedCopies)} ${summary.unidentifiedCopies === 1 ? "exemplar Pokémon do acervo ainda não tem" : "exemplares Pokémon do acervo ainda não têm"} espécie identificada e não entram nesta conta.`
              : ""}
          </p>
        ) : (
          <span />
        )}
        {summary && summary.scope.missing > 0 ? (
          <Link href={p8bHref(collectionId, "AVAILABLE")} className={page.link}>
            Ver o que falta
            <ArrowRight className="h-4 w-4" aria-hidden="true" />
          </Link>
        ) : null}
      </div>
    </div>
  );
}

// ---------------------------------------------------------------------------
// A próxima conquista — a recomendação existente, com a única ação de conquista
// ---------------------------------------------------------------------------

function NextConquest({
  collectionId,
  model,
  readyState,
  faces,
  generationHref,
}: {
  collectionId: string;
  model: ProgressModel;
  readyState: "ok" | "failed";
  faces: { items: MissingPosition[]; total: number } | null;
  generationHref: (generation: GenerationProgress) => string;
}) {
  if (readyState === "failed") {
    return (
      <section className={page.next} aria-labelledby="progresso-proxima">
        <div className={page.nextText}>
          <h2 id="progresso-proxima" className={page.nextTitle}>
            Próxima conquista
          </h2>
          <div className={styles.notice} role="alert">
            <AlertTriangle className="h-4 w-4 shrink-0" aria-hidden="true" />
            <div>
              <p>Não conseguimos verificar as cartas livres do seu acervo agora. Seu progresso não mudou.</p>
              <Link href={myPokedexProgressHref(collectionId)} className={styles.inlineLink}>
                Tentar novamente
              </Link>
            </div>
          </div>
        </div>
      </section>
    );
  }

  const recommendation = model.recommendation;
  const { title, reason } = recommendationText(recommendation, model.generations);
  // DASH-V1-06C: frase comparativa com o universo da regra P8-02 (sem mudar a escolha).
  const comparison = recommendationComparison(recommendation, model.generations);
  const generation = "generation" in recommendation ? recommendation.generation : null;
  const withReady = recommendation.kind === "complete_with_ready" || recommendation.kind === "advance_with_ready";
  const shown = withReady && faces ? faces.items.slice(0, FACES) : [];
  const more = withReady && generation ? Math.max(0, generation.ready - shown.length) : 0;

  return (
    <section className={page.next} data-kind={recommendation.kind} aria-labelledby="progresso-proxima">
      <div className={page.nextText}>
        <h2 id="progresso-proxima" className={page.nextTitle}>
          {recommendation.kind === "all_complete" ? <Sparkles className="h-5 w-5" aria-hidden="true" /> : <Compass className="h-5 w-5" aria-hidden="true" />}
          {title}
        </h2>
        {generation && withReady ? (
          <p className={page.nextLead}>
            <strong>{N.format(generation.ready)}</strong> {generation.ready === 1 ? "espécie pronta" : "espécies prontas"} no seu acervo levam a geração de{" "}
            <strong>{percentOneDecimal(generation.owned, generation.total)}</strong> a <strong>{percentOneDecimal(generation.owned + generation.ready, generation.total)}</strong>
            {recommendation.kind === "complete_with_ready" ? " — completa." : "."}
          </p>
        ) : (
          <p className={page.text}>{reason}</p>
        )}
        {generation && withReady ? (
          <p className={page.text}>{comparison}</p>
        ) : null}

        <div className={page.nextActions}>
          {generation && withReady ? (
            <PokedexBulkLauncher
              collectionId={collectionId}
              generation={generation.code}
              label={`Revisar e conquistar ${N.format(generation.ready)}`}
              ariaLabel={`Revisar e conquistar ${pokemonCount(generation.ready)} na ${generationLabel(generation)}`}
              variant="default"
              className="min-h-11 gap-1.5 rounded-full px-5 text-sm md:min-h-10"
            />
          ) : generation ? (
            <Button asChild className="min-h-11 gap-1.5 rounded-full px-5 md:min-h-10">
              <Link href={generationHref(generation)}>
                Ver o que falta nesta geração
                <ArrowRight className="h-4 w-4" aria-hidden="true" />
              </Link>
            </Button>
          ) : recommendation.kind === "empty_scope" ? (
            <Button asChild variant="outline" className="min-h-11 rounded-full px-5 md:min-h-10">
              <Link href={myPokedexCollectionHref(collectionId)}>Abrir a coleção</Link>
            </Button>
          ) : null}
          {generation && withReady ? <span className={page.fineInline}>Você revisa tudo antes de confirmar. Cada carta continua no mesmo lugar.</span> : null}
        </div>
      </div>

      {shown.length > 0 ? (
        <ul className={page.faces} aria-label={`Algumas das espécies prontas na ${generationLabel(generation!)}`}>
          {shown.map((item, index) => {
            const art = speciesArtworkUrl(item.artworkPath);
            return (
              <li key={item.positionId} className={page.face} title={item.speciesName}>
                {art ? (
                  <SpeciesArtwork src={art} priority={index < 3} alt={item.speciesName} className={page.faceArt} fallbackClassName={page.faceFallback} />
                ) : (
                  <Pokeball className={page.faceFallback} strokeWidth={1.25} aria-label={item.speciesName} />
                )}
              </li>
            );
          })}
          {more > 0 ? (
            <li className={`${page.face} ${page.faceMore}`}>
              <span>+{N.format(more)}</span>
            </li>
          ) : null}
        </ul>
      ) : null}
    </section>
  );
}

// ---------------------------------------------------------------------------
// O horizonte das gerações — a mesma trilha, vertical, uma coluna por geração
// ---------------------------------------------------------------------------

function Skyline({
  model,
  summary,
  showReady,
  recommended,
  generationHref,
}: {
  model: ProgressModel;
  summary: MissingSummary | null;
  showReady: boolean;
  recommended: string | null;
  generationHref: (generation: GenerationProgress) => string;
}) {
  if (model.generations.length === 0) return null;
  return (
    <section className={page.skyline} aria-labelledby="progresso-geracoes">
      <div className={page.skylineHead}>
        <h2 id="progresso-geracoes" className={page.sectionTitle}>
          {model.generations.length === 1 ? "Sua geração" : `Suas ${N.format(model.generations.length)} gerações`}
        </h2>
        <p className={page.text}>Toque numa geração para ver o que falta nela.</p>
      </div>
      <ol className={page.columns}>
        {model.generations.map((g) => {
          const row = summary?.generations.find((r) => r.code === g.code) ?? null;
          const ready = showReady ? (row ? row.available : g.ready) : 0;
          const elsewhere = showReady && row ? row.elsewhere : 0;
          const rest = Math.max(0, g.total - g.owned - ready - elsewhere);
          const isRecommended = g.code === recommended;
          const parts = [
            `${N.format(g.owned)} de ${N.format(g.total)} conquistadas (${percentText(g.owned, g.total)})`,
            ready > 0 ? `${N.format(ready)} prontas no acervo` : null,
            elsewhere > 0 ? `${N.format(elsewhere)} em outras coleções` : null,
            isRecommended ? "próxima conquista recomendada" : null,
          ].filter(Boolean);
          return (
            <li key={g.code} className={page.column} data-recommended={isRecommended || undefined} data-complete={g.complete || undefined}>
              <Link href={generationHref(g)} className={page.columnLink} aria-label={`${generationLabel(g)}: ${parts.join("; ")}.`}>
                <span className={page.columnPct}>{g.complete ? <Check className="h-3.5 w-3.5" aria-hidden="true" /> : percentText(g.owned, g.total)}</span>
                <span className={page.columnBar} aria-hidden="true">
                  {rest > 0 ? <span className={page.segment} data-kind="none" style={{ flexGrow: rest }} /> : null}
                  {elsewhere > 0 ? <span className={page.segment} data-kind="elsewhere" style={{ flexGrow: elsewhere }} /> : null}
                  {ready > 0 ? <span className={page.segment} data-kind="ready" style={{ flexGrow: ready }} /> : null}
                  {g.owned > 0 ? <span className={page.segment} data-kind="owned" style={{ flexGrow: g.owned }} /> : null}
                </span>
                <span className={page.columnNumeral}>{generationNumeral(g.code)}</span>
                <span className={page.columnRegion}>{g.region ?? ""}</span>
                {isRecommended ? (
                  <span className={page.columnMark} aria-hidden="true">
                    <Compass className="h-3 w-3" />
                  </span>
                ) : null}
              </Link>
            </li>
          );
        })}
      </ol>
    </section>
  );
}
