import type { Metadata } from "next";
import Link from "next/link";
import { redirect } from "next/navigation";
import { AlertTriangle, ArrowLeft } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { CreateCollectionLauncher } from "@/components/colecoes/colecoes/create-collection";
import { Shelf } from "@/components/colecoes/colecoes/library-view";
import { PokedexLens } from "@/components/pokedex/detail/pokedex-lens";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { Button } from "@/components/ui/button";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import libraryStyles from "@/components/colecoes/colecoes/colecoes.module.css";
import manageStyles from "@/components/colecoes/colecoes/collection-manage.module.css";
import modesStyles from "@/components/colecoes/colecoes/library-modes.module.css";
import styles from "@/components/pokedex/pokedex-national.module.css";
import { type CollectionSummary, attachCoverLogos, getCoverLogoUrls, getMyStorageLocations } from "@/lib/colecoes/colecoes-queries";
import { sharedLibraryItem, withSharedIdentity } from "@/lib/colecoes/shared-library";
import { getSharedLibraryIdentities } from "@/lib/colecoes/sharing-queries";
import { MY_POKEDEX_COLLECTION_PATH, accessiblePokedexCollections, myPokedexCollectionHref, myPokedexEntry } from "@/lib/pokedex/my-collection";
import { readMyPokedexSources } from "@/lib/pokedex/my-collection-queries";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";
import { EntryRedirect } from "@/components/pokedex/entry-redirect";
import MinhaColecaoLoading from "./loading";

export const metadata: Metadata = { title: "Minha coleção · Pokédex" };

/**
 * Pokédex P7 — entrada "Minha coleção" do módulo Pokédex (P7-01, P7-02, P7-06, P7-07).
 *
 * Descobre as coleções Pokédex que a pessoa pode abrir — as próprias e as compartilhadas com ela
 * (leituras da Biblioteca; o banco decide o acesso) — e então:
 *  - uma só → abre direto a coleção, dentro do módulo (`/pokedex/minha-colecao/[id]`);
 *  - várias → a escolha, com os mesmos fichários da Biblioteca;
 *  - nenhuma → estado vazio com "Criar minha coleção Pokédex" (o fluxo de criação de sempre, já no tipo Pokédex).
 */
export default async function MinhaColecaoPokedexPage() {
  const {
    data: { user },
  } = await getCachedUser();
  if (!user) redirect("/login");

  const supabase = await createClient();
  const { owned, shared } = await readMyPokedexSources(supabase);

  if (owned === null) {
    return (
      <Shell>
        <Hero lede="Não conseguimos carregar suas coleções agora." />
        <section className={acervoStyles.state} role="alert" aria-labelledby="minha-colecao-erro">
          <div className={`${acervoStyles.stateIcon} ${acervoStyles.stateIconDanger}`} aria-hidden="true">
            <AlertTriangle className="h-6 w-6" />
          </div>
          <h2 id="minha-colecao-erro" className={acervoStyles.stateTitle}>
            Não conseguimos carregar suas coleções
          </h2>
          <p className={acervoStyles.stateText}>Nada foi perdido. Tente novamente em instantes.</p>
          <Button asChild className={acervoStyles.stateAction}>
            <Link href={MY_POKEDEX_COLLECTION_PATH} prefetch={false}>
              Tentar novamente
            </Link>
          </Button>
        </section>
      </Shell>
    );
  }

  const entry = myPokedexEntry(accessiblePokedexCollections(owned, shared));
  // INC-P8-P9-01: sem `redirect()` aqui (ver EntryRedirect) — o esqueleto continua visível na troca.
  if (entry.kind === "single") {
    return (
      <EntryRedirect href={myPokedexCollectionHref(entry.id)}>
        <MinhaColecaoLoading />
      </EntryRedirect>
    );
  }

  if (entry.kind === "none") {
    const locations = await getMyStorageLocations(supabase);
    return (
      <Shell>
        <Hero lede="Acompanhe, Pokémon por Pokémon, a sua coleção de cartas da Pokédex Nacional." />
        <section className={acervoStyles.state} aria-labelledby="minha-colecao-vazia">
          <div className={acervoStyles.stateIcon} aria-hidden="true">
            <Pokeball className="h-6 w-6" />
          </div>
          <h2 id="minha-colecao-vazia" className={acervoStyles.stateTitle}>
            Comece a sua coleção Pokédex
          </h2>
          <p className={acervoStyles.stateText}>
            Escolha as gerações e veja quais Pokémon você já tem: cada carta do seu acervo conquista a posição da sua espécie, e o
            que falta fica à vista.
          </p>
          <CreateCollectionLauncher
            locations={locations}
            ownedSets={[]}
            layout="empty"
            kind="pokedex"
            label="Criar minha coleção Pokédex"
            openHref={MY_POKEDEX_COLLECTION_PATH}
          />
          {locations === null ? (
            <p className={acervoStyles.stateText}>A criação está indisponível no momento. Tente novamente em instantes.</p>
          ) : null}
        </section>
      </Shell>
    );
  }

  // Várias: os mesmos fichários da Biblioteca (capa, tipo, progresso), cada um abrindo no módulo Pokédex.
  const ids = new Set(entry.items.map((item) => item.id));
  const ownedItems = owned.filter((item) => ids.has(item.id));
  const sharedItems = shared.filter((item) => ids.has(item.collectionId)).map(sharedLibraryItem);
  const [ownedWithCover, sharedIdentities] = await Promise.all([attachCoverLogos(supabase, ownedItems), getSharedLibraryIdentities(supabase, sharedItems)]);
  const sharedCovers = new Map<string, string>();
  const sharedShown = sharedItems.map((item) => {
    const applied = withSharedIdentity(item, sharedIdentities.get(item.id));
    if (applied.coverUrl) sharedCovers.set(applied.coverUrl[0], applied.coverUrl[1]);
    return applied.item;
  });
  const items: CollectionSummary[] = [...ownedWithCover, ...sharedShown];
  const coverUrls = await getCoverLogoUrls(supabase, items.map((item) => item.coverLogoPath));
  const logoOf = (item: CollectionSummary) => (item.coverLogoPath ? (coverUrls.get(item.coverLogoPath) ?? sharedCovers.get(item.coverLogoPath) ?? null) : null);

  // P7 (ajuste de UX): mesma estrutura de "Minhas coleções" — cabeçalho com título forte, número
  // vazado e decoração, seção "biblioteca" com a estante — no contexto do módulo Pokédex
  // (volta à Pokédex Nacional, lente da Pokédex no lugar das lombadas).
  return (
    <AppShell title="Minha coleção" icon={Pokeball}>
      <div className={acervoStyles.root}>
        <header className={`${acervoStyles.hero} ${libraryStyles.libraryHero}`}>
          <div className={acervoStyles.stageGlow} aria-hidden="true" />
          <PokedexLens className={styles.myCollectionLens} />
          <span className={acervoStyles.numeral} aria-hidden="true">
            {items.length}
          </span>
          <div className={manageStyles.heroBar}>
            <Link href="/pokedex" className={libraryStyles.backLink}>
              <ArrowLeft className="h-4 w-4" aria-hidden="true" />
              Pokédex Nacional
            </Link>
          </div>
          <div className={acervoStyles.heroContent}>
            <h1 className={acervoStyles.title}>Minha coleção</h1>
            <p className={acervoStyles.lede}>
              Você tem <strong>{items.length} coleções Pokédex</strong>. Escolha qual abrir — cada fichário mostra o progresso
              da sua Pokédex.
            </p>
          </div>
        </header>

        <section className={modesStyles.region} aria-labelledby="minha-colecao-estante">
          <div className={modesStyles.head}>
            <div className={modesStyles.headText}>
              <h2 id="minha-colecao-estante" className={modesStyles.headTitle}>
                Suas Pokédex
              </h2>
              <p className={modesStyles.headMeta}>{items.length} coleções</p>
            </div>
          </div>
          <div className={modesStyles.panel} data-mode="cards">
            <ul className={libraryStyles.library} aria-label="Suas coleções Pokédex">
              {items.map((item, index) => (
                <li key={item.id}>
                  <Shelf collection={item} logoUrl={logoOf(item)} priority={index < 4} href={myPokedexCollectionHref(item.id)} />
                </li>
              ))}
            </ul>
          </div>
        </section>
      </div>
    </AppShell>
  );
}

function Shell({ children }: { children: React.ReactNode }) {
  return (
    <AppShell title="Minha coleção" icon={Pokeball}>
      <div className="mx-auto max-w-7xl">{children}</div>
    </AppShell>
  );
}

function Hero({ lede }: { lede: string }) {
  return (
    <header className={`${styles.hero} ${styles.heroFavorites}`}>
      <PokedexLens className={styles.lens} />
      <div className={styles.heroContent}>
        <p className={styles.eyebrow}>Pokédex</p>
        <h2 className={styles.title}>Minha coleção</h2>
        <p className={styles.lede}>{lede}</p>
        <Link href="/pokedex" className={styles.myCollectionBack}>
          <ArrowLeft className="h-4 w-4" aria-hidden="true" />
          Pokédex Nacional
        </Link>
      </div>
    </header>
  );
}
