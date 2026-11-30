import Link from "next/link";
import { AlertTriangle, ArrowLeft, Sparkles } from "lucide-react";
import { PokedexLens } from "@/components/pokedex/detail/pokedex-lens";
import { Button } from "@/components/ui/button";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import libraryStyles from "@/components/colecoes/colecoes/colecoes.module.css";
import manageStyles from "@/components/colecoes/colecoes/collection-manage.module.css";
import heroStyles from "@/components/pokedex/pokedex-national.module.css";
import { myPokedexCollectionHref } from "@/lib/pokedex/my-collection";
import {
  type MissingPage,
  type MissingSummary,
  type MissingTypes,
  SITUATIONS,
  type Situation,
  countsFor,
  missingHref,
  situationCount,
  unidentifiedNotice,
} from "@/lib/pokedex/missing";
import { myPokedexProgressHref, pokemonCount } from "@/lib/pokedex/progress";
import { MissingBrowser } from "./missing-browser";
import progressStyles from "./my-progress.module.css";

const N = new Intl.NumberFormat("pt-BR");

export type MissingViewState =
  | {
      kind: "ready";
      summary: MissingSummary;
      situation: Situation;
      generation: string | null;
      page: MissingPage | null;
      types: Record<number, MissingTypes>;
      regions: Record<string, string | null>;
    }
  | { kind: "error"; retryHref: string }
  | { kind: "archived" };

/**
 * Pokédex P8-B — página "O que falta" (Server Component), na gramática do módulo:
 * palco da Collection (como a Minha Pokédex) → régua com a marca dourada → conteúdo.
 * Filtros, grade e "Mostrar mais" no cliente (`MissingBrowser`).
 */
export function MissingView({ collectionId, collectionName, state }: { collectionId: string; collectionName: string; state: MissingViewState }) {
  const progressHref = myPokedexProgressHref(collectionId);
  const total = state.kind === "ready" ? state.summary.scope.missing : null;
  return (
    <div className={acervoStyles.root}>
      <header className={`${acervoStyles.hero} ${libraryStyles.libraryHero}`}>
        <div className={acervoStyles.stageGlow} aria-hidden="true" />
        <PokedexLens className={heroStyles.myCollectionLens} />
        {total !== null ? (
          <span className={`${acervoStyles.numeral} ${progressStyles.numeral}`} aria-hidden="true">
            {N.format(total)}
          </span>
        ) : null}
        <div className={manageStyles.heroBar}>
          <Link href={progressHref} className={libraryStyles.backLink}>
            <ArrowLeft className="h-4 w-4 shrink-0" aria-hidden="true" />
            Meu progresso
          </Link>
        </div>
        <div className={acervoStyles.heroContent}>
          <h1 className={acervoStyles.title}>O que falta</h1>
          <p className={acervoStyles.lede}>
            <strong>{collectionName}</strong>
            {total !== null
              ? total > 0
                ? ` — ${pokemonCount(total)} faltam para completar o objetivo, separados pelo que o seu acervo já tem.`
                : " — nada falta: o objetivo está completo."
              : " — o que falta para completar o objetivo, por situação."}
          </p>
        </div>
      </header>

      {state.kind === "ready" && state.summary.scope.missing > 0 ? (
        <MissingBrowser
          key={`${state.situation}:${state.generation ?? ""}`}
          collectionId={collectionId}
          situation={state.situation}
          generation={state.generation}
          tabs={SITUATIONS.map((situation) => ({
            situation,
            count: situationCount(countsFor(state.summary, state.generation), situation),
            href: missingHref(collectionId, situation, state.generation),
          }))}
          chips={[
            {
              code: null,
              title: "Todas",
              region: null,
              count: situationCount(state.summary.scope, state.situation),
              missing: state.summary.scope.missing,
              href: missingHref(collectionId, state.situation),
            },
            ...state.summary.generations.map((g) => ({
              code: g.code,
              title: g.title.replace("Geração ", "Ger. "),
              region: state.regions[g.code] ?? null,
              count: situationCount(g, state.situation),
              missing: g.missing,
              href: missingHref(collectionId, state.situation, g.code),
            })),
          ]}
          unidentified={state.situation === "NOT_FOUND" ? unidentifiedNotice(state.summary) : null}
          initial={state.page}
          initialTypes={state.types}
          retryHref={missingHref(collectionId, state.situation, state.generation)}
        />
      ) : (
        <section className={progressStyles.moduleRegion} aria-labelledby="faltam-estado">
          {state.kind === "archived" ? (
            <div className={progressStyles.stateBlock}>
              <h2 id="faltam-estado" className={progressStyles.blockTitle}>
                Coleção arquivada
              </h2>
              <p className={progressStyles.blockText}>
                Uma coleção arquivada fica só para consulta. Para voltar a conquistar Pokémon, reative-a na página da coleção.
              </p>
              <Button asChild variant="outline" className="min-h-11 self-start md:min-h-9">
                <Link href={myPokedexCollectionHref(collectionId)}>Ir para a coleção</Link>
              </Button>
            </div>
          ) : state.kind === "error" ? (
            <div className={progressStyles.notice} role="alert">
              <AlertTriangle className="h-4 w-4 shrink-0" aria-hidden="true" />
              <div>
                <h2 id="faltam-estado" className="font-semibold">
                  Não conseguimos carregar o que falta agora
                </h2>
                <p>Seu progresso não mudou. Tente de novo em instantes.</p>
                <Link href={state.retryHref} className={progressStyles.inlineLink}>
                  Tentar novamente
                </Link>
              </div>
            </div>
          ) : (
            <div className={progressStyles.nextBody}>
              <span className={progressStyles.nextIcon} aria-hidden="true">
                <Sparkles className="h-5 w-5" />
              </span>
              <div className={progressStyles.nextText}>
                <h2 id="faltam-estado" className={progressStyles.nextTitle}>
                  Nada falta
                </h2>
                <p className={progressStyles.blockText}>Todos os Pokémon do objetivo desta coleção foram conquistados.</p>
                <Link href={progressHref} className={progressStyles.inlineLink}>
                  Voltar ao Meu progresso
                </Link>
              </div>
            </div>
          )}
        </section>
      )}
    </div>
  );
}
