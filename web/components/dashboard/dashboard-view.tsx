import Link from "next/link";
import { Suspense } from "react";
import type { CompareOrder } from "@/lib/dashboard/collections-panel";
import { DASHBOARD_PANELS, type DashboardPanel, greeting, panelHref, todayText } from "@/lib/dashboard/overview";
import {
  CardSkeleton,
  CollectionsStat,
  InventoryStat,
  CompletionCard,
  PokedexStat,
  SetValueCard,
  StatSkeleton,
  TopCardsCard,
  ValueCard,
} from "./overview-blocks";
import { AcervoPanel } from "./acervo-panel";
import { CollectionsPanel } from "./collections-panel";
import { PokedexPanel } from "./pokedex-panel";
import { ValuePanel } from "./value-panel";
import styles from "./dashboard.module.css";

/**
 * Dashboard do Colecionador — DASH-V1-01 (Etapa 3). Página inicial autenticada (DASH-01).
 *
 * - Navegação temática horizontal no topo da área do Dashboard (Q-01): cinco painéis (DASH-02 + DASH-08: Acervo),
 *   estado na URL (`?painel=`), links reais (teclado, voltar do navegador). Posição inicial
 *   reversível — o componente `DashboardTabs` pode descer para a base sem mudar o resto.
 * - Visão geral (DASH-07): Situação → Oportunidades e ações. Cada bloco em `<Suspense>` próprio.
 *   DASH-V1-02: faixa compacta de indicadores rápidos no topo (Acervo, Coleções, Pokédex).
 *   DASH-V1-03: largura fluida (sem coluna central estreita); patrimônio em três blocos da mesma
 *   leitura (valor + cobertura, 3 cartas mais valiosas, valor por Card Set); "Prontas para
 *   conquistar" saiu da Visão geral (pertence ao Dashboard Pokédex, decisão do proprietário).
 * - Coleções (DASH-V1-04), Acervo (DASH-V1-05), Pokédex (DASH-V1-06) e Valor (DASH-V1-07A, "Patrimônio
 *   explicado") — cada um com a sua leitura homologada; nenhum indicador simulado.
 * Contrato de produto: `docs/domain-modeling/dashboard/dashboard-product-contract.md`.
 */
export function DashboardView({
  panel,
  name,
  at,
  order = "recentes",
  pokedex = null,
}: {
  panel: DashboardPanel;
  name: string | null;
  at: Date;
  order?: CompareOrder;
  /** `?pokedex=` (painel Pokédex): coleção Pokédex própria pedida; a leitura confere se é do titular. */
  pokedex?: string | null;
}) {
  const retryHref = panelHref(panel);
  return (
    <div className={styles.root}>
      <header className={styles.header}>
        <div>
          <p className={styles.date}>{todayText(at)}</p>
          <h1 className={styles.title}>
            {greeting(at)}
            {name ? `, ${name}` : ""}
          </h1>
          <p className={styles.lede}>Sua coleção hoje: onde você está, o que já pode avançar e por onde seguir.</p>
        </div>
        <DashboardTabs active={panel} />
      </header>

      {panel === "visao-geral" ? (
        <Overview retryHref={retryHref} />
      ) : panel === "acervo" ? (
        <AcervoPanel retryHref={retryHref} />
      ) : panel === "pokedex" ? (
        <PokedexPanel requested={pokedex} retryHref={pokedex ? `${retryHref}&pokedex=${pokedex}` : retryHref} />
      ) : panel === "colecoes" ? (
        <CollectionsPanel order={order} retryHref={order === "recentes" ? retryHref : `${retryHref}&ordem=${order}`} />
      ) : (
        <ValuePanel retryHref={retryHref} />
      )}
    </div>
  );
}

function DashboardTabs({ active }: { active: DashboardPanel }) {
  return (
    <nav aria-label="Painéis do Dashboard" className={styles.tabs}>
      {DASHBOARD_PANELS.map((p) => (
        <Link key={p.id} href={panelHref(p.id)} className={styles.tab} aria-current={p.id === active ? "page" : undefined} scroll={false}>
          {p.label}
        </Link>
      ))}
    </nav>
  );
}

function Overview({ retryHref }: { retryHref: string }) {
  return (
    <div className={styles.board}>
      <section className={styles.areaStrip} aria-labelledby="dash-situacao">
        <h2 id="dash-situacao" className={styles.srOnly}>
          Situação atual
        </h2>
        <div className={styles.strip}>
          <Suspense fallback={<StatSkeleton label="Acervo" />}>
            <InventoryStat retryHref={retryHref} />
          </Suspense>
          <Suspense fallback={<StatSkeleton label="Coleções ativas" />}>
            <CollectionsStat retryHref={retryHref} />
          </Suspense>
          <Suspense fallback={<StatSkeleton label="Minha Pokédex" />}>
            <PokedexStat retryHref={retryHref} />
          </Suspense>
        </div>
      </section>

      <h2 className={styles.srOnly}>Patrimônio</h2>
      <div className={styles.areaValue}>
        <Suspense fallback={<CardSkeleton title="Valor estimado do acervo" variant="hero" />}>
          <ValueCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaTop}>
        <Suspense fallback={<CardSkeleton title="Suas cartas mais valiosas" variant="cards" />}>
          <TopCardsCard retryHref={retryHref} />
        </Suspense>
      </div>
      <div className={styles.areaSets}>
        <Suspense fallback={<CardSkeleton title="Onde está o valor" />}>
          <SetValueCard retryHref={retryHref} />
        </Suspense>
      </div>

      <h2 className={styles.srOnly}>Coleções</h2>
      <div className={styles.areaNear}>
        <Suspense fallback={<CardSkeleton title="Completude das coleções" />}>
          <CompletionCard retryHref={retryHref} />
        </Suspense>
      </div>
    </div>
  );
}
