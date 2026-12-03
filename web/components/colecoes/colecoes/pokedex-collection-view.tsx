import Link from "next/link";
import { CollectionShareButton } from "@/components/colecoes/sharing/share-panel";
import { SharedCollectionActivityButton } from "@/components/colecoes/sharing/shared-collection-activity";
import { editorCurationFlagOn } from "@/lib/colecoes/editor-binder";
import { CollectionReportsAction } from "@/components/reports/collection-reports-action";
import { ActionCapsule } from "@/components/ui/action-capsule";
import { pokedexReportItems } from "@/lib/reports/collection-checklist";
import capsuleStyles from "@/components/ui/action-capsule.module.css";
import { BinderCoverLink, BinderEntry } from "@/components/colecoes/fichario/binder-entry";
import { type BinderHeader, binderEntryVisible } from "@/lib/colecoes/binder";
import { AlertTriangle, ArrowLeft, Info, TrendingUp, Trophy } from "lucide-react";
import { myPokedexProgressHref } from "@/lib/pokedex/progress";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { Button } from "@/components/ui/button";
import { formatCount } from "@/lib/colecoes/acervo";
import { COLECOES_PATH, missingCount, progressBarPercent, progressPercentText } from "@/lib/colecoes/colecoes";
import type { CollectionSummary } from "@/lib/colecoes/colecoes-queries";
import { COLLECTION_MANAGE_ENABLED } from "@/lib/colecoes/collection-manage";
import { FREE_COVER_CODE_ENABLED, FREE_COVER_UPLOAD_ENABLED } from "@/lib/colecoes/free-collection";
import {
  type GenerationOption,
  type PokedexFilter,
  type PokedexHeroPokemon,
  type PokedexPositionsPage,
  POKEDEX_COLLECTION_ENABLED,
  currentSelection,
  generationNumeral,
  generationTitle,
  pokedexHref,
  selectionLabel,
} from "@/lib/colecoes/pokedex";
import acervoStyles from "../acervo/acervo.module.css";
import { BinderCover } from "./binder-cover";
import heroStyles from "./collection-hero.module.css";
import { CollectionSettingsButton } from "./collection-manage";
import { ReactivateCollectionButton, ReactivatedStatus } from "./collection-lifecycle";
import manageStyles from "./collection-manage.module.css";
import { CollectionTitle } from "./collection-title";
import { PokedexBulkLauncher } from "./pokedex-bulk-link";
import { CollectionAddLauncher } from "./collection-add";
import type { RegisterMode } from "@/lib/colecoes/collection-add";
import type { PositionPrices } from "@/lib/pricing/position-pricing-queries";
import type { VariantPricesStatus } from "@/lib/pricing/variant-pricing";
import { PokedexGrid } from "./pokedex-grid";
import { PokedexHeroBackdrop, PokedexHeroStage } from "./pokedex-hero-stage";
import { PokedexFirstRun } from "./pokedex-first-run";
import { PokedexJump } from "./pokedex-jump";
import styles from "./colecoes.module.css";
import pkxStyles from "./pokedex.module.css";

/**
 * Coleção "Completar a Pokédex" (PKX-02), Server Component.
 *
 * - Progresso: só o canônico — total/conquistadas da coleção vêm de R1
 *   (`collection_completion_summary`, 5102) e, por geração, da 5201. Nada é
 *   recontado aqui.
 * - Grade: 5204 paginada no servidor, ordem nacional, filtros Todas / Tenho /
 *   Faltam e por geração (na URL), "Mostrar mais" incremental.
 * - Ajustes: identidade, gerações (5203) e Onde guardo.
 * - Vínculo de cartas (PKX-03, atrás de POKEDEX_COLLECTION_ENABLED e só com
 *   a coleção ativa): painel por Pokémon na grade (5208–5210 + 6124/6125/5047)
 *   e "Completar com o acervo" em lote (5211 + 5046).
 */
export function PokedexCollectionView({
  collection,
  filter,
  generation,
  focusNumber = null,
  openFocused = false,
  positions,
  options,
  heroLineup = [],
  binder = null,
  coverLogoUrl = null,
  userId = null,
  registerMode = null,
  positionPrices = null,
  priceStatus = null,
  priceNow = 0,
  basePath = null,
  backLink = null,
}: {
  collection: CollectionSummary;
  filter: PokedexFilter;
  generation: string | null;
  /** Número nacional em destaque depois de uma busca (`?n=`, UX-04). */
  focusNumber?: number | null;
  /** P9-1 (D6): `?conquistar=1` — abre o painel existente da posição destacada, uma vez. */
  openFocused?: boolean;
  /** `null` = leitura falhou. */
  positions: PokedexPositionsPage | null;
  /** 5201 com a coleção. `null` = leitura falhou (filtro por geração some). */
  options: GenerationOption[] | null;
  /** Palco do hero (UX-07): iniciais da geração em destaque; vazio = sem palco. */
  heroLineup?: PokedexHeroPokemon[];
  /** Cabeçalho do Fichário Digital (5223); `null` = sem leitura. */
  binder?: BinderHeader | null;
  /** URL assinada da imagem da capa (5176–5178/5206); `null` = placa tipográfica. */
  coverLogoUrl?: string | null;
  /** Dono da sessão — pasta do envio da capa; `null` = envio indisponível. */
  userId?: string | null;
  /** V1-06: `?cadastrar=` — abre o cadastro de cartas novas ao chegar. */
  registerMode?: RegisterMode | null;
  /** V1-09 Fase B: preço NM do exemplar representante por posição (5334 + 3983). */
  positionPrices?: PositionPrices | null;
  /** Estado da leitura de preços (CORRECTION-01). */
  priceStatus?: VariantPricesStatus | null;
  priceNow?: number;
  /** P7: a mesma coleção aberta no módulo Pokédex — filtros e busca ficam nesta base. `null` = página da coleção. */
  basePath?: string | null;
  /** P7: link de volta do topo; `null` = "Minhas coleções". */
  backLink?: { href: string; label: string } | null;
}) {
  const active = collection.lifecycleStatus === "ACTIVE";
  const canManage = COLLECTION_MANAGE_ENABLED && active;
  // Relatórios (D7 §4q, F2-1): mesmo menu e mesma sobreposição da página de Set; só o titular chega
  // aqui e cada relatório confere a titularidade de novo no servidor. Também na coleção arquivada.
  const reportsAction = (
    <CollectionReportsAction
      collectionId={collection.id}
      items={pokedexReportItems(collection.id)}
      className={capsuleStyles.item}
      labelClassName={capsuleStyles.label}
    />
  );
  // P8-04: acesso contextual a "Meu progresso" (só o titular vê esta página; participantes usam a tela compartilhada).
  const progressAction = (
    <Link href={myPokedexProgressHref(collection.id)} className={capsuleStyles.item}>
      <TrendingUp className="h-4 w-4" aria-hidden="true" />
      <span className={capsuleStyles.label}>Meu progresso</span>
    </Link>
  );
  // Capa e código próprios, como na Coleção livre (5178/5180 ampliados pela 5206/5207).
  const coverUpload = FREE_COVER_UPLOAD_ENABLED && POKEDEX_COLLECTION_ENABLED && active && userId !== null;
  const codeEditable = FREE_COVER_CODE_ENABLED && POKEDEX_COLLECTION_ENABLED;
  // Vincular cartas (PKX-03): mesma flag da Pokédex, só em coleção ativa.
  const linkable = POKEDEX_COLLECTION_ENABLED && active;
  const total = collection.totalPositions;
  const owned = collection.satisfiedPositions;
  const missing = missingCount(owned, total);

  const selected = options ? options.filter((option) => option.selected === true) : [];
  const generationOption = generation ? selected.find((option) => option.code === generation) ?? null : null;
  // Contagens das abas: da coleção inteira ou, com geração escolhida, da própria geração (5201).
  const scopeTotal = generationOption ? generationOption.speciesCount : total;
  const scopeOwned = generationOption ? Math.min(generationOption.satisfied ?? 0, generationOption.speciesCount) : owned;
  const segments: { key: PokedexFilter; label: string; count: number }[] = [
    { key: "todas", label: "Todas", count: scopeTotal },
    { key: "tenho", label: "Tenho", count: scopeOwned },
    { key: "faltam", label: "Faltam", count: missingCount(scopeOwned, scopeTotal) },
  ];
  const segment = segments.find((item) => item.key === filter);
  const scopeText = options ? selectionLabel(currentSelection(options), options) : null;
  const heroLabel = "Destaques da sua Pokédex";
  const gridLabel = `Pokémon — ${segment?.label ?? "Todas"}${generationOption ? `, ${generationTitle(generationOption.code)}` : ""}`;

  const cover = (
    <BinderCover
      finish={collection.finish}
      setName={null}
      setCode={collection.coverCode}
      logoUrl={coverLogoUrl}
      fallbackTitle={collection.name}
      complete={collection.isComplete}
      size="compact"
      emblem="pokedex"
      priority
    />
  );

  return (
    <div className={acervoStyles.root}>
      <header className={`${acervoStyles.hero} ${heroStyles.hero} ${pkxStyles.hero}`} data-has-fan={heroLineup.length > 0 || undefined}>
        <div className={acervoStyles.stageGlow} aria-hidden="true" />
        <PokedexHeroBackdrop lineup={heroLineup} />
        <div className={manageStyles.heroBar}>
          <Link href={backLink?.href ?? COLECOES_PATH} className={styles.backLink}>
            <ArrowLeft className="h-4 w-4" aria-hidden="true" />
            {backLink?.label ?? "Minhas coleções"}
          </Link>
          {canManage ? (
            <div className={manageStyles.heroBarActions}>
              <ReactivatedStatus collectionId={collection.id} />
              <ActionCapsule label="Ações da coleção">
                {reportsAction}
                {progressAction}
                {/* E3-7a: histórico da Pokédex (5395) para o titular — mesma leitura, rótulos e autoria da
                    coleção compartilhada; só com a configuração D-E3-1 (barreira CLOSED → "ainda não está disponível"). */}
                {editorCurationFlagOn(process.env) ? (
                  <SharedCollectionActivityButton
                    collectionId={collection.id}
                    collectionName={collection.name}
                    binder={false}
                    pokedex
                    label="Atividade da Pokédex"
                    className={capsuleStyles.item}
                    labelClassName={capsuleStyles.label}
                  />
                ) : null}
                <CollectionShareButton
                  collectionId={collection.id}
                  collectionName={collection.name}
                  className={capsuleStyles.item}
                  labelClassName={capsuleStyles.label}
                />
                <CollectionSettingsButton
                  deleteOrigin={basePath ? "pokedex" : "library"}
                  className={capsuleStyles.item}
                  labelClassName={capsuleStyles.label}
                  collectionId={collection.id}
                  collectionName={collection.name}
                  kind="pokedex"
                  identity={{
                    name: collection.name,
                    finish: collection.finish,
                    finishEditable: collection.finishEditable,
                    coverCode: codeEditable ? collection.coverCode : undefined,
                    hasCoverImage: coverUpload ? collection.coverLogoPath !== null : undefined,
                    userId: coverUpload ? userId : null,
                  }}
                />
              </ActionCapsule>
            </div>
          ) : !active ? (
            <div className={manageStyles.heroBarActions}>
              <ActionCapsule label="Ações da coleção">
                {reportsAction}
                {progressAction}
              </ActionCapsule>
              <ReactivateCollectionButton collectionId={collection.id} collectionName={collection.name} />
            </div>
          ) : (
            <ActionCapsule label="Ações da coleção">{reportsAction}{progressAction}</ActionCapsule>
          )}
        </div>
        <div className={`${heroStyles.stage} ${pkxStyles.heroStage}`}>
          <div className={heroStyles.text}>
        {/* UX-06: identidade compacta (nome, código, imagem e cor ficam em Ajustes); progresso mantém o destaque original. */}
        <div className={pkxStyles.heroRow}>
          <div className={pkxStyles.heroCover}>
            <BinderCoverLink collectionId={collection.id} ready={Boolean(binder?.hasBinder && binder.pageCount > 0)} available={binderEntryVisible(binder)}>{cover}</BinderCoverLink>
          </div>
          <div className={pkxStyles.heroIdentity}>
            <div className={pkxStyles.heroTitle}>
              <CollectionTitle name={collection.name} archived={!active} />
            </div>
            <p className={pkxStyles.heroScope}>
              Pokédex Nacional
              {scopeText ? (
                <>
                  {" · "}
                  <strong>{scopeText}</strong>
                </>
              ) : null}
            </p>
          </div>
        </div>

        <section className={heroStyles.progress} aria-label="Progresso da Pokédex">
          <div className={styles.progressFigure}>
            <span className={heroStyles.progressBig}>{formatCount(owned)}</span>
            <span className={styles.progressOf}>de {formatCount(total)}</span>
            <span className={styles.progressPct}>{collection.isComplete ? "100%" : progressPercentText(owned, total)}</span>
          </div>
          <div
            className={`${styles.track} ${heroStyles.track}`}
            role="progressbar"
            aria-valuemin={0}
            aria-valuemax={total}
            aria-valuenow={owned}
            aria-valuetext={`${formatCount(owned)} de ${formatCount(total)} Pokémon capturados`}
          >
            <div className={collection.isComplete ? `${styles.fill} ${styles.fillComplete}` : styles.fill} style={{ width: `${progressBarPercent(owned, total)}%` }} />
          </div>
          <div className={styles.progressFoot}>
            {collection.isComplete ? (
              <span className={styles.completeNote}>
                <Trophy className="h-4 w-4" aria-hidden="true" />
                Pokédex completa
              </span>
            ) : (
              <span>
                Faltam <strong>{formatCount(missing)}</strong> Pokémon
              </span>
            )}
            <span>
              <strong>{formatCount(collection.copiesCount)}</strong> {collection.copiesCount === 1 ? "carta" : "cartas"} na coleção
            </span>
          </div>
        </section>

        <BinderEntry collectionId={collection.id} collectionName={collection.name} coverCode={collection.coverCode} finish={collection.finish} binder={binder} />
          </div>
          {/* UX-07: a equipe de 6 — favoritos sorteados, completados pelos iniciais. */}
          <PokedexHeroStage lineup={heroLineup} label={heroLabel} />
        </div>
      </header>


      <section className={`${heroStyles.gallery} ${pkxStyles.gallery}`} aria-labelledby="pokedex-especies">
        <div className={`${heroStyles.galleryHead} ${pkxStyles.galleryHead}`}>
          {/* UX-06: o título fica para leitores de tela — hero, abas e faixa de gerações já dizem o recorte. */}
          <h2 id="pokedex-especies" className="sr-only">
            Pokémon da Pokédex
            {positions !== null
              ? ` — ${segment?.label ?? "Todas"}${generationOption ? `, ${generationTitle(generationOption.code)}` : ""}, ${formatCount(positions.total)} Pokémon`
              : ""}
          </h2>
          <div className={`${heroStyles.galleryTools} ${pkxStyles.galleryTools}`}>
            {options && selected.length > 0 ? (
              <PokedexJump
                collectionId={collection.id}
                basePath={basePath}
                ranges={selected.map((option) => ({
                  code: option.code,
                  firstNumber: option.firstNumber,
                  lastNumber: option.lastNumber,
                  selected: true,
                }))}
              />
            ) : null}
            {canManage ? (
              <CollectionAddLauncher
                autoOpen={registerMode}
                target={{ collectionId: collection.id, collectionName: collection.name, kind: "pokedex", cardSet: null }}
              />
            ) : null}
            {linkable && !collection.isComplete ? (
              <PokedexBulkLauncher
                collectionId={collection.id}
                generation={generationOption?.code ?? null}
                quietWhileFirstRun={owned === 0 && total > 0}
              />
            ) : null}
            <nav className={styles.filterTabs} aria-label="Mostrar Pokémon">
              {segments.map((item) => (
                <Link
                  key={item.key}
                  href={pokedexHref(collection.id, item.key, generationOption?.code ?? null, null, basePath)}
                  scroll={false}
                  className={styles.filterTab}
                  aria-current={item.key === filter ? "page" : undefined}
                >
                  {item.label}
                  <span className={styles.filterTabCount}>{formatCount(item.count)}</span>
                </Link>
              ))}
            </nav>
          </div>
        </div>

        {linkable && owned === 0 && total > 0 ? <PokedexFirstRun collectionId={collection.id} /> : null}

        {selected.length > 1 ? (
          <nav className={pkxStyles.genRail} aria-label="Filtrar por geração">
            <Link
              href={pokedexHref(collection.id, filter, null, null, basePath)}
              scroll={false}
              className={pkxStyles.genChip}
              aria-current={generationOption === null ? "page" : undefined}
              aria-label={`Todas as gerações: ${formatCount(owned)} de ${formatCount(total)} Pokémon, ${progressPercentText(owned, total)}`}
            >
              <GenChipBody title="Todas" region={null} got={owned} total={total} />
            </Link>
            {selected.map((option) => {
              const got = Math.min(option.satisfied ?? 0, option.speciesCount);
              return (
                <Link
                  key={option.code}
                  href={pokedexHref(collection.id, filter, option.code, null, basePath)}
                  scroll={false}
                  className={pkxStyles.genChip}
                  aria-current={generationOption?.code === option.code ? "page" : undefined}
                  aria-label={`${generationTitle(option.code)}${option.region ? `, ${option.region}` : ""}: ${formatCount(got)} de ${formatCount(option.speciesCount)} Pokémon, ${progressPercentText(got, option.speciesCount)}`}
                >
                  <GenChipBody
                    title={`Ger. ${generationNumeral(option.code)}`}
                    region={option.region ?? null}
                    got={got}
                    total={option.speciesCount}
                  />
                </Link>
              );
            })}
          </nav>
        ) : null}

        {generation && !generationOption && options !== null ? (
          <p className={pkxStyles.notice} role="status">
            <Info className="mt-0.5 h-4 w-4 shrink-0" aria-hidden="true" />
            Essa geração não faz parte desta Pokédex. Inclua-a em Ajustes, se quiser.
          </p>
        ) : null}

        {positions === null ? (
          <ReadError retryHref={pokedexHref(collection.id, filter, generation, null, basePath)} />
        ) : positions.items.length === 0 ? (
          <Empty filter={filter} collection={collection} hasGeneration={generation !== null} collectionId={collection.id} basePath={basePath} />
        ) : (
          <PokedexGrid
            collectionId={collection.id}
            filter={filter}
            generation={generationOption?.code ?? null}
            initial={positions.items}
            total={positions.total}
            label={gridLabel}
            linkable={linkable}
            focusNumber={focusNumber}
            openFocused={openFocused}
            prices={positionPrices}
            priceStatus={priceStatus}
            priceNow={priceNow}
          />
        )}
      </section>
    </div>
  );
}

/**
 * Miolo da faixa de gerações (UX-03): geração e região; contagem e percentual;
 * barra de progresso com presença. Geração completa ganha o tom de conquista.
 * Todo o conteúdo visual é aria-hidden — o rótulo acessível fica no link.
 */
function GenChipBody({ title, region, got, total }: { title: string; region: string | null; got: number; total: number }) {
  const complete = total > 0 && got >= total;
  return (
    <span className={pkxStyles.genChipBody} data-complete={complete || undefined} aria-hidden="true">
      <span className={pkxStyles.genChipHead}>
        <span className={pkxStyles.genChipTitle}>{title}</span>
        {region ? <span className={pkxStyles.genChipRegion}>{region}</span> : null}
      </span>
      <span className={pkxStyles.genChipNumbers}>
        <span className={pkxStyles.genChipMeta}>
          {formatCount(got)}/{formatCount(total)}
        </span>
        <span className={pkxStyles.genChipPct}>
          {complete ? <Trophy className="h-3 w-3" strokeWidth={2.5} /> : null}
          {progressPercentText(got, total)}
        </span>
      </span>
      <span className={pkxStyles.genChipTrack}>
        <span className={pkxStyles.genChipFill} style={{ width: `${progressBarPercent(got, total)}%` }} />
      </span>
    </span>
  );
}

function Empty({
  filter,
  collection,
  hasGeneration,
  collectionId,
  basePath,
}: {
  filter: PokedexFilter;
  collection: CollectionSummary;
  hasGeneration: boolean;
  collectionId: string;
  basePath: string | null;
}) {
  if (filter === "faltam") {
    return (
      <section className={acervoStyles.state} aria-labelledby="pokedex-completa">
        <div className={acervoStyles.stateIcon} aria-hidden="true">
          <Trophy className="h-6 w-6" />
        </div>
        <h2 id="pokedex-completa" className={acervoStyles.stateTitle}>
          {hasGeneration ? "Geração completa" : "Não falta nenhum Pokémon"}
        </h2>
        <p className={acervoStyles.stateText}>
          {hasGeneration ? "Cada Pokémon desta geração já tem uma carta na coleção." : `${collection.name} está completa — uma carta de cada Pokémon.`}
        </p>
      </section>
    );
  }
  if (filter === "tenho") {
    return (
      <section className={acervoStyles.state} aria-labelledby="pokedex-vazia">
        <div className={acervoStyles.stateIcon} aria-hidden="true">
          <Pokeball className="h-6 w-6" />
        </div>
        <h2 id="pokedex-vazia" className={acervoStyles.stateTitle}>
          Nenhum Pokémon capturado ainda
        </h2>
        <p className={acervoStyles.stateText}>
          Cada Pokémon capturado aparece aqui com a carta que o representa. Em “Todas”, os marcados “No seu acervo” são os que
          você já tem ao alcance.
        </p>
        <Button asChild variant="outline" className={acervoStyles.stateAction}>
          <Link href={pokedexHref(collectionId, "todas", null, null, basePath)}>Ver todos os Pokémon</Link>
        </Button>
      </section>
    );
  }
  return (
    <section className={acervoStyles.state} aria-labelledby="pokedex-sem-especies">
      <h2 id="pokedex-sem-especies" className={acervoStyles.stateTitle}>
        Nenhum Pokémon para mostrar
      </h2>
      <p className={acervoStyles.stateText}>As gerações desta Pokédex podem ter mudado. Volte ao início da coleção.</p>
      <Button asChild variant="outline" className={acervoStyles.stateAction}>
        <Link href={pokedexHref(collectionId, "todas", null, null, basePath)}>Ver a coleção</Link>
      </Button>
    </section>
  );
}

function ReadError({ retryHref }: { retryHref: string }) {
  return (
    <section className={acervoStyles.state} role="alert" aria-labelledby="pokedex-erro">
      <div className={`${acervoStyles.stateIcon} ${acervoStyles.stateIconDanger}`} aria-hidden="true">
        <AlertTriangle className="h-6 w-6" />
      </div>
      <h2 id="pokedex-erro" className={acervoStyles.stateTitle}>
        Não conseguimos carregar os Pokémon
      </h2>
      <p className={acervoStyles.stateText}>Nada foi perdido. Tente novamente em instantes.</p>
      <Button asChild className={acervoStyles.stateAction}>
        <Link href={retryHref} prefetch={false}>
          Tentar novamente
        </Link>
      </Button>
    </section>
  );
}
