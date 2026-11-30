import { ChevronLeft, ChevronRight } from "lucide-react";
import Link from "next/link";
import type { ReactNode } from "react";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import libraryStyles from "@/components/colecoes/colecoes/colecoes.module.css";
import galleryStyles from "@/components/colecoes/colecoes/collection-hero.module.css";
import { PokedexLens } from "@/components/pokedex/detail/pokedex-lens";
import heroStyles from "@/components/pokedex/pokedex-national.module.css";
import { ArtworkAdminSearch } from "@/components/pokedex/admin/artwork-admin-search";
import { ArtworkAdminTable, type ArtworkAdminItem } from "@/components/pokedex/admin/artwork-admin-table";
import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { EmptyState } from "@/components/ui/empty-state";
import { ARTWORK_ADMIN_PAGE_SIZE, type ArtworkAdminRow, type ArtworkCoverage } from "@/lib/pokedex/admin-artwork";
import {
  STATUS_LABEL,
  STATUS_PARAM_BY_STATUS,
  artworkErrorLabel,
  formatArtworkDate,
  formatBytes,
  isTransientArtworkError,
  rightsLabel,
  type ArtworkStatus,
} from "@/lib/pokedex/admin-artwork-format";
import { speciesArtworkUrl } from "@/lib/pokedex/artwork";
import { formatCount, formatDexNumber } from "@/lib/pokedex/format";
import { POKEDEX_QUERY_MAX_LENGTH } from "@/lib/pokedex/queries";
import { cn } from "@/lib/utils";
import styles from "./artwork-admin.module.css";

/**
 * Pokédex → Cadastro → Imagens (Pokédex P2 Lote E). Harmonização do módulo: palco
 * e painel de números da Minha Pokédex, régua dourada, abas de texto. Renderizada no
 * servidor; só a pesquisa e a tabela (detalhes/reprocessamento) são ilhas
 * cliente. Miniaturas usam o WebP de 320 px — o PNG original nunca é
 * carregado na listagem.
 */

function hrefFor(params: { query: string | null; status: ArtworkStatus | null; page?: number }) {
  const search = new URLSearchParams();
  if (params.query) search.set("q", params.query);
  if (params.status) search.set("status", STATUS_PARAM_BY_STATUS[params.status]);
  if (params.page && params.page > 0) search.set("pagina", String(params.page + 1));
  const text = search.toString();
  return text ? `/pokedex/imagens?${text}` : "/pokedex/imagens";
}

function toItem(row: ArtworkAdminRow): ArtworkAdminItem {
  return {
    number: row.national_dex_number,
    numberLabel: formatDexNumber(row.national_dex_number),
    name: row.species_name,
    status: row.artwork_status,
    statusLabel: STATUS_LABEL[row.artwork_status],
    attempts: row.attempt_count,
    lastAttempt: formatArtworkDate(row.last_attempt_at),
    importedAt: formatArtworkDate(row.imported_at),
    errorCode: row.last_error_code,
    errorLabel: artworkErrorLabel(row.last_error_code),
    errorMessage: row.last_error_message,
    errorTransient: isTransientArtworkError(row.last_error_code),
    sourcePokemonId: row.source_pokemon_id,
    originalPath: row.original_storage_path,
    displayPath: row.display_storage_path,
    displaySize: formatBytes(row.display_size_bytes),
    rights: rightsLabel(row.rights_status),
    thumbUrl: speciesArtworkUrl(row.display_storage_path),
  };
}

export function ArtworkAdminView({
  coverage,
  result,
  query,
  status,
  page,
}: {
  coverage: ArtworkCoverage | null;
  result: { rows: ArtworkAdminRow[]; total: number } | null;
  query: string | null;
  status: ArtworkStatus | null;
  page: number;
}) {
  const percent = coverage && coverage.total > 0 ? Math.floor((coverage.imported / coverage.total) * 1000) / 10 : 0;
  const totalPages = result ? Math.max(1, Math.ceil(result.total / ARTWORK_ADMIN_PAGE_SIZE)) : 1;
  const firstShown = result && result.total > 0 ? page * ARTWORK_ADMIN_PAGE_SIZE + 1 : 0;
  const lastShown = result ? Math.min(result.total, page * ARTWORK_ADMIN_PAGE_SIZE + result.rows.length) : 0;
  const filtered = Boolean(query || status);

  const chips: { status: ArtworkStatus | null; label: string; count: number | null }[] = [
    { status: null, label: "Todas", count: coverage?.total ?? null },
    { status: "IMPORTED", label: "Importadas", count: coverage?.imported ?? null },
    { status: "PENDING", label: "Pendentes", count: coverage?.pending ?? null },
    { status: "FAILED", label: "Com falha", count: coverage?.failed ?? null },
  ];

  const lede = coverage
    ? `Arte oficial da Pokédex Nacional: ${formatCount(coverage.imported)} de ${formatCount(coverage.total)} espécies com imagem. Diagnóstico e reprocessamento pontual.`
    : "Arte oficial da Pokédex Nacional — cobertura, diagnóstico e reprocessamento pontual.";
  const activeLabel = chips.find((chip) => chip.status === status && chip.status !== null)?.label ?? "Todas as espécies";

  return (
    <div className={acervoStyles.root}>
      <header className={`${acervoStyles.hero} ${libraryStyles.libraryHero}`}>
        <div className={acervoStyles.stageGlow} aria-hidden="true" />
        <PokedexLens className={heroStyles.myCollectionLens} />
        {coverage ? (
          <span className={acervoStyles.numeral} aria-hidden="true">
            {formatCount(coverage.imported)}
          </span>
        ) : null}
        <div className={acervoStyles.heroContent}>
          <h1 className={acervoStyles.title}>Imagens das espécies</h1>
          <p className={acervoStyles.lede}>{lede}</p>
        </div>
        {coverage ? (
          <div className={acervoStyles.heroRow}>
            <dl className={`${acervoStyles.ledger} ${styles.ledger}`} aria-label="Situação das imagens">
              <div className={`${acervoStyles.ledgerItem} ${acervoStyles.ledgerLead}`}>
                <dt className={acervoStyles.ledgerLabel}>
                  <span className={acervoStyles.ledgerName}>Com imagem</span>
                  <span className={acervoStyles.ledgerHint}>
                    {percent.toLocaleString("pt-BR")}% de {formatCount(coverage.total)} espécies
                  </span>
                  <span className={styles.coverageTrack} aria-hidden="true">
                    <span className={styles.coverageFill} style={{ transform: `scaleX(${Math.min(1, percent / 100)})` }} />
                  </span>
                </dt>
                <dd className={acervoStyles.ledgerValue}>{formatCount(coverage.imported)}</dd>
              </div>
              <div className={acervoStyles.ledgerItem}>
                <dt className={acervoStyles.ledgerLabel}>
                  <span className={acervoStyles.ledgerName}>Pendentes</span>
                  <span className={acervoStyles.ledgerHint}>
                    {coverage.pending === 0 ? "Nenhuma sem imagem" : "Ainda sem importação"}
                  </span>
                </dt>
                <dd className={acervoStyles.ledgerValue}>{formatCount(coverage.pending)}</dd>
              </div>
              <div className={cn(acervoStyles.ledgerItem, coverage.failed > 0 && styles.ledgerAlert)}>
                <dt className={acervoStyles.ledgerLabel}>
                  <span className={acervoStyles.ledgerName}>Com falha</span>
                  <span className={acervoStyles.ledgerHint}>
                    {coverage.failed === 0 ? "Nenhuma falha registrada" : "Precisam de atenção"}
                  </span>
                </dt>
                <dd className={cn(acervoStyles.ledgerValue, styles.ledgerValueTone)}>{formatCount(coverage.failed)}</dd>
              </div>
            </dl>
          </div>
        ) : null}
      </header>

      {!coverage || !result ? (
        <section className={galleryStyles.gallery} aria-label="Espécies">
          <div className={styles.alertWrap}>
            <Alert variant="destructive">
              Não foi possível carregar a situação das imagens agora. Recarregue a página em instantes.
            </Alert>
          </div>
        </section>
      ) : (
        <section className={galleryStyles.gallery} aria-labelledby="imagens-especies">
          <div className={galleryStyles.galleryHead}>
            <div className={galleryStyles.galleryHeadText}>
              <h2 id="imagens-especies" className={galleryStyles.galleryTitle}>
                {activeLabel}
              </h2>
              <p className={galleryStyles.galleryMeta}>
                {result.total > 0 ? (
                  <>
                    <span className="tabular-nums">
                      {formatCount(firstShown)}–{formatCount(lastShown)}
                    </span>{" "}
                    de <span className="tabular-nums">{formatCount(result.total)}</span>
                    {query ? ` para “${query}”` : ""}
                  </>
                ) : query ? (
                  `Nada para “${query}”`
                ) : (
                  "Nenhuma espécie nesta situação"
                )}
              </p>
            </div>
          </div>

          <div className={styles.toolbar}>
            <nav aria-label="Filtrar por situação" className={styles.tabsNav}>
              <ul className={`${libraryStyles.filterTabs} ${styles.tabs}`}>
                {chips.map((chip) => {
                  const active = chip.status === status;
                  return (
                    <li key={chip.label}>
                      <Link
                        href={hrefFor({ query, status: chip.status })}
                        scroll={false}
                        aria-current={active ? "page" : undefined}
                        className={libraryStyles.filterTab}
                      >
                        {chip.label}
                        {chip.count !== null ? (
                          <span className={libraryStyles.filterTabCount}>{formatCount(chip.count)}</span>
                        ) : null}
                      </Link>
                    </li>
                  );
                })}
              </ul>
            </nav>
            <div className={styles.search}>
              <ArtworkAdminSearch
                initialQuery={query}
                statusParam={status ? STATUS_PARAM_BY_STATUS[status] : null}
                maxLength={POKEDEX_QUERY_MAX_LENGTH}
              />
            </div>
          </div>

          <div className={styles.surface}>
            {result.rows.length === 0 ? (
              <div className="space-y-3 pb-8">
                <EmptyState
                  title={
                    status === "FAILED" && !query
                      ? "Nenhuma falha registrada"
                      : status === "PENDING" && !query
                        ? "Nenhuma espécie pendente"
                        : "Nenhuma espécie encontrada"
                  }
                  description={
                    filtered && query
                      ? `Nada corresponde a “${query}” neste filtro.`
                      : "Todas as espécies desta situação estão em ordem."
                  }
                />
                {filtered ? (
                  <div className="flex justify-center">
                    <Button asChild variant="outline" size="sm">
                      <Link href="/pokedex/imagens">Ver todas as espécies</Link>
                    </Button>
                  </div>
                ) : null}
              </div>
            ) : (
              <ArtworkAdminTable items={result.rows.map(toItem)} />
            )}

            {result.total > 0 ? (
              <div className={styles.footer}>
                <span className="tabular-nums">
                  {formatCount(firstShown)}–{formatCount(lastShown)} de{" "}
                  <span className="font-medium text-foreground">{formatCount(result.total)}</span>
                </span>
                <div className="flex items-center gap-1.5">
                  <PageLink href={page > 0 ? hrefFor({ query, status, page: page - 1 }) : null} label="Página anterior">
                    <ChevronLeft className="h-3.5 w-3.5" />
                  </PageLink>
                  <span className="min-w-[3rem] text-center tabular-nums">
                    {page + 1}/{totalPages}
                  </span>
                  <PageLink
                    href={page < totalPages - 1 ? hrefFor({ query, status, page: page + 1 }) : null}
                    label="Próxima página"
                  >
                    <ChevronRight className="h-3.5 w-3.5" />
                  </PageLink>
                </div>
              </div>
            ) : null}
          </div>
        </section>
      )}
    </div>
  );
}

function PageLink({ href, label, children }: { href: string | null; label: string; children: ReactNode }) {
  if (!href) {
    return (
      <Button type="button" variant="outline" size="icon-sm" disabled aria-label={label}>
        {children}
      </Button>
    );
  }
  return (
    <Button asChild variant="outline" size="icon-sm" aria-label={label}>
      <Link href={href} scroll={false}>
        {children}
      </Link>
    </Button>
  );
}
