import Link from "next/link";
import { AlertTriangle, ArrowLeft, ArrowRight, Check, Compass, Flag, LibraryBig, Sparkles } from "lucide-react";
import { PokedexBulkLauncher } from "@/components/colecoes/colecoes/pokedex-bulk-link";
import { PokedexLens } from "@/components/pokedex/detail/pokedex-lens";
import { Button } from "@/components/ui/button";
import heroStyles from "@/components/pokedex/pokedex-national.module.css";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import libraryStyles from "@/components/colecoes/colecoes/colecoes.module.css";
import manageStyles from "@/components/colecoes/colecoes/collection-manage.module.css";
import { progressBarPercent } from "@/lib/colecoes/colecoes";
import { pokedexHref } from "@/lib/colecoes/pokedex";
import { myPokedexCollectionHref } from "@/lib/pokedex/my-collection";
import {
  type GenerationProgress,
  MY_POKEDEX_PROGRESS_PATH,
  PROGRESS_MILESTONES,
  type ProgressModel,
  generationLabel,
  milestoneText,
  myPokedexProgressHref,
  percentText,
  pokemonCount,
  recommendationText,
} from "@/lib/pokedex/progress";
import { type MissingSummary, SITUATIONS, SITUATION_SHORT, heldUnlinkedSummary, missingHref as p8bHref, situationCount } from "@/lib/pokedex/missing";
import styles from "./my-progress.module.css";

const N = new Intl.NumberFormat("pt-BR");

/**
 * Pokédex P8-A — "Meu progresso" de uma coleção Pokédex do titular, em três blocos:
 * 1. Onde estou — conquistado (R1) e, separado, o possível com o acervo; marcos 25/50/75/100.
 * 2. Onde posso avançar — prontos para conquistar (5211) por geração, cada um abrindo o
 *    "Completar com o acervo" já filtrado (o mesmo diálogo da coleção; ao concluir ele relê a página).
 * 3. Minha próxima conquista — a recomendação determinística, com a ação.
 *
 * Server Component: só o botão do lote (diálogo existente) roda no cliente.
 */
export function MyProgressView({
  collectionId,
  collectionName,
  model,
  readyState,
  archived,
  canSwitch,
  missing = null,
}: {
  collectionId: string;
  collectionName: string;
  model: ProgressModel;
  /** P8-B (5399): resumo do que falta por situação; `failed` = leitura falhou (nunca vira zero); `null` = sem dados (arquivada). */
  missing?: MissingSummary | "failed" | null;
  /** `failed`: a 5201 ou a 5211 não responderam — a página nunca mostra "0 prontos" nesse caso. */
  readyState: "ok" | "failed";
  archived: boolean;
  /** Há outras coleções Pokédex do titular (link para a escolha). */
  canSwitch: boolean;
}) {
  const collectionHref = myPokedexCollectionHref(collectionId);
  const missingHref = (code: string | null) => pokedexHref(collectionId, "faltam", code, null, collectionHref);
  const readyKnown = readyState === "ok" && !archived;

  return (
    <div className={acervoStyles.root}>
      {/* P8-UX-01: cabeçalho no padrão aprovado da Collection (palco do acervo: luz, numeral de
          contorno, barra do topo com a volta, título forte e lede) — o mesmo já usado pela escolha
          de coleções da P7 —, com a lente da Pokédex no lugar das lombadas. A volta identifica a
          coleção (nome uma única vez); o título é o da página. */}
      <header className={`${acervoStyles.hero} ${libraryStyles.libraryHero}`}>
        <div className={acervoStyles.stageGlow} aria-hidden="true" />
        <PokedexLens className={heroStyles.myCollectionLens} />
        <span className={`${acervoStyles.numeral} ${styles.numeral}`} aria-hidden="true">
          {model.complete ? "100%" : percentText(model.owned, model.total)}
        </span>
        <div className={manageStyles.heroBar}>
          <Link href={collectionHref} className={`${libraryStyles.backLink} ${styles.backToCollection}`} aria-label={`Voltar para a coleção ${collectionName}`}>
            <ArrowLeft className="h-4 w-4 shrink-0" aria-hidden="true" />
            <span className={styles.backName}>{collectionName}</span>
          </Link>
          {canSwitch ? (
            <div className={manageStyles.heroBarActions}>
              <Link href={MY_POKEDEX_PROGRESS_PATH} className={libraryStyles.backLink}>
                <LibraryBig className="h-4 w-4" aria-hidden="true" />
                Outra coleção
              </Link>
            </div>
          ) : null}
        </div>
        <div className={acervoStyles.heroContent}>
          <h1 className={acervoStyles.title}>Meu progresso</h1>
          <p className={acervoStyles.lede}>
            O que você já conquistou, <strong>o que seu acervo já permite conquistar</strong> e por onde seguir.
          </p>
        </div>
      </header>

      {/* Harmonização do módulo: régua com a marca dourada entre o palco e o conteúdo, como na Minha Pokédex. */}
      <section className={styles.moduleRegion} aria-label="Progresso da coleção">
      <div className={styles.blocks}>
        <WhereIAm model={model} showPotential={readyKnown} />

        {archived ? (
          <section className={styles.block} aria-labelledby="progresso-arquivada">
            <h2 id="progresso-arquivada" className={styles.blockTitle}>
              Coleção arquivada
            </h2>
            <p className={styles.blockText}>
              Uma coleção arquivada fica só para consulta. Para voltar a conquistar Pokémon, reative-a na página da coleção.
            </p>
            <Button asChild variant="outline" className="min-h-11 self-start md:min-h-9">
              <Link href={collectionHref}>Ir para a coleção</Link>
            </Button>
          </section>
        ) : (
          <>
            <WhereICanAdvance
              collectionId={collectionId}
              model={model}
              readyState={readyState}
              retryHref={myPokedexProgressHref(collectionId)}
              missingHref={missingHref}
              missing={missing}
            />
            <NextConquest collectionId={collectionId} model={model} readyKnown={readyKnown} missingHref={missingHref} />
          </>
        )}
      </div>
      </section>
    </div>
  );
}

// ---------------------------------------------------------------------------
// 1. Onde estou
// ---------------------------------------------------------------------------

function WhereIAm({ model, showPotential }: { model: ProgressModel; showPotential: boolean }) {
  const potential = showPotential && model.ready > 0;
  const ownedWidth = progressBarPercent(model.owned, model.total);
  const potentialWidth = potential ? Math.max(0, progressBarPercent(model.potentialOwned, model.total) - ownedWidth) : 0;
  return (
    <section className={styles.block} aria-labelledby="progresso-onde-estou">
      <div className={styles.blockHead}>
        <span className={styles.blockIndex} aria-hidden="true">
          1
        </span>
        <h2 id="progresso-onde-estou" className={styles.blockTitle}>
          Onde estou
        </h2>
      </div>

      <div className={styles.figures}>
        <p className={styles.figure}>
          <span className={styles.figureBig}>{N.format(model.owned)}</span>
          <span className={styles.figureOf}>de {pokemonCount(model.total)} conquistados</span>
          <span className={styles.figurePct}>{model.complete ? "100%" : percentText(model.owned, model.total)}</span>
        </p>
        {potential ? (
          <p className={styles.figurePotential}>
            <span className={styles.potentialSwatch} aria-hidden="true" />
            <span>
              Possível com seu acervo: <strong>{N.format(model.potentialOwned)}</strong> ({percentText(model.potentialOwned, model.total)})
              <span className={styles.figureNote}> — ainda não conquistados</span>
            </span>
          </p>
        ) : null}
      </div>

      <div className={styles.track}>
        <div
          className={styles.bar}
          role="img"
          aria-label={
            potential
              ? `${N.format(model.owned)} de ${pokemonCount(model.total)} conquistados; com o acervo seriam ${N.format(model.potentialOwned)}`
              : `${N.format(model.owned)} de ${pokemonCount(model.total)} conquistados`
          }
        >
          <span className={model.complete ? `${styles.fill} ${styles.fillComplete}` : styles.fill} style={{ width: `${ownedWidth}%` }} />
          {potentialWidth > 0 ? <span className={styles.fillPotential} style={{ left: `${ownedWidth}%`, width: `${potentialWidth}%` }} /> : null}
          {PROGRESS_MILESTONES.slice(0, -1).map((percent) => (
            <span key={percent} className={styles.tick} style={{ left: `${percent}%` }} aria-hidden="true" />
          ))}
        </div>
        <ol className={styles.milestones} aria-label="Marcos">
          {PROGRESS_MILESTONES.map((percent) => {
            const reached = model.percent >= percent;
            const next = model.nextMilestone?.percent === percent;
            return (
              <li key={percent} className={styles.milestone} data-reached={reached || undefined} data-next={next || undefined} style={{ left: `${percent}%` }}>
                {reached ? <Check className="h-3 w-3" aria-hidden="true" /> : null}
                {percent}%<span className="sr-only">{reached ? " — alcançado" : next ? " — próximo marco" : ""}</span>
              </li>
            );
          })}
        </ol>
      </div>

      <p className={styles.milestoneLine}>
        <Flag className="h-4 w-4 shrink-0" aria-hidden="true" />
        {model.complete
          ? "Coleção completa: todos os Pokémon do seu objetivo foram conquistados."
          : model.nextMilestone
            ? showPotential
              ? milestoneText(model.nextMilestone)
              : milestoneText({ ...model.nextMilestone, reachableWithReady: false })
            : "Escolha as gerações do objetivo nos Ajustes da coleção."}
      </p>
    </section>
  );
}

// ---------------------------------------------------------------------------
// 2. Onde posso avançar
// ---------------------------------------------------------------------------

function WhereICanAdvance({
  collectionId,
  model,
  readyState,
  retryHref,
  missingHref,
  missing,
}: {
  collectionId: string;
  model: ProgressModel;
  readyState: "ok" | "failed";
  retryHref: string;
  missingHref: (code: string | null) => string;
  missing: MissingSummary | "failed" | null;
}) {
  const summary = missing !== null && missing !== "failed" ? missing : null;
  // P8-B: as linhas de geração levam ao detalhe já filtrado pela geração; sem o resumo, ao filtro "Faltam" da coleção.
  const detailHref = (code: string, situation: "AVAILABLE" | "ELSEWHERE" | "NOT_FOUND") => (summary ? p8bHref(collectionId, situation, code) : missingHref(code));
  const quietSituation = (code: string) => {
    const g = summary?.generations.find((row) => row.code === code);
    return g && g.elsewhere > 0 ? "ELSEWHERE" : "NOT_FOUND";
  };
  return (
    <section className={styles.block} aria-labelledby="progresso-avancar">
      <div className={styles.blockHead}>
        <span className={styles.blockIndex} aria-hidden="true">
          2
        </span>
        <h2 id="progresso-avancar" className={styles.blockTitle}>
          Onde posso avançar
        </h2>
      </div>

      {readyState === "failed" ? (
        <div className={styles.notice} role="alert">
          <AlertTriangle className="h-4 w-4 shrink-0" aria-hidden="true" />
          <div>
            <p>Não conseguimos verificar as cartas livres do seu acervo agora. Seu progresso não mudou.</p>
            <Link href={retryHref} className={styles.inlineLink}>
              Tentar novamente
            </Link>
          </div>
        </div>
      ) : model.complete ? (
        <p className={styles.blockText}>Nada a avançar aqui: a coleção está completa.</p>
      ) : (
        <>
          <p className={styles.readyLead}>
            {model.ready > 0 ? (
              <>
                <strong>{pokemonCount(model.ready)}</strong> {model.ready === 1 ? "pronto" : "prontos"} para conquistar
              </>
            ) : (
              "Nenhum Pokémon pronto para conquistar agora"
            )}
          </p>
          <p className={styles.blockText}>
            {model.ready > 0
              ? "São Pokémon que faltam e têm carta livre da mesma espécie no seu acervo. Ao conquistar, a carta continua no seu acervo, no mesmo lugar, e passa a contar nesta coleção — você revisa tudo antes de confirmar."
              : "As cartas livres do seu acervo não correspondem a nenhum Pokémon que falta. Novas cartas registradas no acervo aparecem aqui."}
          </p>

          {model.opportunities.length > 0 ? (
            <ul className={styles.genList} aria-label="Gerações com Pokémon prontos para conquistar">
              {model.opportunities.map((generation) => (
                <li key={generation.code} className={styles.genRow}>
                  <div className={styles.genMain}>
                    <GenerationFigures generation={generation} />
                    <Link href={detailHref(generation.code, "AVAILABLE")} className={styles.genDetailLink}>
                      Ver o que falta<span className="sr-only"> na {generationLabel(generation)}</span>
                    </Link>
                  </div>
                  <PokedexBulkLauncher
                    collectionId={collectionId}
                    generation={generation.code}
                    label={`Conquistar ${N.format(generation.ready)}`}
                    ariaLabel={`Conquistar ${pokemonCount(generation.ready)} na ${generationLabel(generation)}`}
                    variant="outline"
                    className="min-h-11 shrink-0 gap-1.5 rounded-full px-4 md:min-h-9"
                  />
                </li>
              ))}
            </ul>
          ) : null}

          {model.withoutReady.length > 0 ? (
            <div className={styles.quiet}>
              <p className={styles.quietTitle}>Sem cartas livres no acervo para estas gerações</p>
              <ul className={styles.quietList}>
                {model.withoutReady.map((generation) => (
                  <li key={generation.code}>
                    <Link href={detailHref(generation.code, quietSituation(generation.code))} className={styles.quietLink}>
                      {generationLabel(generation)}
                      <span className={styles.quietCount}>faltam {N.format(generation.missing)}</span>
                    </Link>
                  </li>
                ))}
              </ul>
            </div>
          ) : null}
        </>
      )}

      {!model.complete && missing === "failed" ? (
        <p className={styles.missingFailed} role="status">
          Não conseguimos carregar o que falta por situação agora.{" "}
          <Link href={retryHref} className={styles.inlineLink}>
            Tentar novamente
          </Link>
        </p>
      ) : !model.complete && summary && summary.scope.missing > 0 ? (
        <MissingStrip collectionId={collectionId} summary={summary} />
      ) : null}
    </section>
  );
}

/**
 * P8-B — faixa "O que falta" (D1): o total canônico de faltantes e as três situações (5399), cada
 * uma levando ao detalhamento já filtrado. Proporções com texto e número, nunca só cor. Avisos D5 e
 * D4 discretos, uma vez. Não muda a completude nem as leituras da P8-A.
 */
function MissingStrip({ collectionId, summary }: { collectionId: string; summary: MissingSummary }) {
  const total = summary.scope.missing;
  const held = heldUnlinkedSummary(summary.scope.heldUnlinked);
  return (
    <div className={styles.missingStrip}>
      <div className={styles.missingHead}>
        <p className={styles.missingTitle}>
          O que falta: <strong>{pokemonCount(total)}</strong>
        </p>
        <Link href={p8bHref(collectionId, "AVAILABLE")} className={styles.inlineLink}>
          Ver o que falta
        </Link>
      </div>
      <div className={styles.missingBar} aria-hidden="true">
        {SITUATIONS.map((situation) => {
          const value = situationCount(summary.scope, situation);
          return value > 0 ? <span key={situation} className={styles.missingSegment} data-situation={situation} style={{ flexGrow: value }} /> : null;
        })}
      </div>
      <ul className={styles.missingList} aria-label="O que falta, por situação">
        {SITUATIONS.map((situation) => (
          <li key={situation}>
            <Link href={p8bHref(collectionId, situation)} className={styles.missingItem}>
              <span className={styles.missingSwatch} data-situation={situation} aria-hidden="true" />
              <span className={styles.missingCount}>{N.format(situationCount(summary.scope, situation))}</span>
              <span>{SITUATION_SHORT[situation].toLowerCase()}</span>
            </Link>
          </li>
        ))}
      </ul>
      {held ? <p className={styles.missingNote}>{held}</p> : null}
      {summary.unidentifiedCopies > 0 ? (
        <p className={styles.missingNote}>
          {N.format(summary.unidentifiedCopies)} {summary.unidentifiedCopies === 1 ? "exemplar Pokémon" : "exemplares Pokémon"} do acervo ainda sem espécie
          identificada não entram nesta conta.
        </p>
      ) : null}
    </div>
  );
}

function GenerationFigures({ generation }: { generation: GenerationProgress }) {
  const ownedWidth = progressBarPercent(generation.owned, generation.total);
  const potentialWidth = Math.max(0, progressBarPercent(generation.owned + generation.ready, generation.total) - ownedWidth);
  return (
    <div className={styles.genFigures}>
      <p className={styles.genName}>
        {generation.title}
        {generation.region ? <span className={styles.genRegion}> · {generation.region}</span> : null}
      </p>
      <p className={styles.genStats}>
        <span>
          {N.format(generation.owned)}/{N.format(generation.total)} · {percentText(generation.owned, generation.total)}
        </span>
        <span className={styles.genGain}>
          <ArrowRight className="h-3 w-3" aria-hidden="true" />
          <span className="sr-only">com o acervo, </span>
          {percentText(generation.owned + generation.ready, generation.total)} com +{N.format(generation.ready)}
        </span>
      </p>
      <div className={`${styles.bar} ${styles.barSmall}`} aria-hidden="true">
        <span className={styles.fill} style={{ width: `${ownedWidth}%` }} />
        {potentialWidth > 0 ? <span className={styles.fillPotential} style={{ left: `${ownedWidth}%`, width: `${potentialWidth}%` }} /> : null}
      </div>
    </div>
  );
}

// ---------------------------------------------------------------------------
// 3. Minha próxima conquista
// ---------------------------------------------------------------------------

function NextConquest({
  collectionId,
  model,
  readyKnown,
  missingHref,
}: {
  collectionId: string;
  model: ProgressModel;
  readyKnown: boolean;
  missingHref: (code: string | null) => string;
}) {
  // Sem saber os prontos, a recomendação não pode afirmar nada sobre o acervo.
  if (!readyKnown && !model.complete) return null;
  const recommendation = model.recommendation;
  const { title, reason } = recommendationText(recommendation);
  return (
    <section className={`${styles.block} ${styles.next}`} aria-labelledby="progresso-proxima">
      <div className={styles.blockHead}>
        <span className={styles.blockIndex} aria-hidden="true">
          3
        </span>
        <h2 id="progresso-proxima" className={styles.blockTitle}>
          Minha próxima conquista
        </h2>
      </div>
      <div className={styles.nextBody}>
        <span className={styles.nextIcon} aria-hidden="true">
          {recommendation.kind === "all_complete" ? <Sparkles className="h-5 w-5" /> : <Compass className="h-5 w-5" />}
        </span>
        <div className={styles.nextText}>
          <p className={styles.nextTitle}>{title}</p>
          <p className={styles.blockText}>{reason}</p>
          <div className={styles.nextActions}>
            {recommendation.kind === "complete_with_ready" || recommendation.kind === "advance_with_ready" ? (
              <PokedexBulkLauncher
                collectionId={collectionId}
                generation={recommendation.generation.code}
                label={`Conquistar ${pokemonCount(recommendation.generation.ready)}`}
                ariaLabel={`Conquistar ${pokemonCount(recommendation.generation.ready)} na ${generationLabel(recommendation.generation)}`}
                variant="default"
                className="min-h-11 gap-1.5 rounded-full px-5 md:min-h-10"
              />
            ) : recommendation.kind === "closest_missing" ? (
              <Button asChild className="min-h-11 gap-1.5 rounded-full px-5 md:min-h-10">
                <Link href={missingHref(recommendation.generation.code)}>
                  Ver os que faltam
                  <ArrowRight className="h-4 w-4" aria-hidden="true" />
                </Link>
              </Button>
            ) : recommendation.kind === "empty_scope" ? (
              <Button asChild variant="outline" className="min-h-11 rounded-full px-5 md:min-h-10">
                <Link href={myPokedexCollectionHref(collectionId)}>Abrir a coleção</Link>
              </Button>
            ) : null}
          </div>
        </div>
      </div>
    </section>
  );
}
