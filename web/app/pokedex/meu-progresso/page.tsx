import type { Metadata } from "next";
import Link from "next/link";
import { redirect } from "next/navigation";
import { AlertTriangle, ArrowLeft, TrendingUp } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { EntryRedirect } from "@/components/pokedex/entry-redirect";
import { Shelf } from "@/components/colecoes/colecoes/library-view";
import { PokedexLens } from "@/components/pokedex/detail/pokedex-lens";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { Button } from "@/components/ui/button";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import libraryStyles from "@/components/colecoes/colecoes/colecoes.module.css";
import manageStyles from "@/components/colecoes/colecoes/collection-manage.module.css";
import modesStyles from "@/components/colecoes/colecoes/library-modes.module.css";
import styles from "@/components/pokedex/pokedex-national.module.css";
import { attachCoverLogos, getCoverLogoUrls } from "@/lib/colecoes/colecoes-queries";
import { MY_POKEDEX_COLLECTION_PATH, accessiblePokedexCollections, myPokedexEntry } from "@/lib/pokedex/my-collection";
import { readMyPokedexSources } from "@/lib/pokedex/my-collection-queries";
import { MY_POKEDEX_PROGRESS_PATH, myPokedexProgressHref } from "@/lib/pokedex/progress";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";
import MeuProgressoLoading from "./loading";

export const metadata: Metadata = { title: "Meu progresso · Pokédex" };

/**
 * Pokédex P8-04 — entrada "Meu progresso" (mecanismo de acesso da P7, só do titular).
 *
 * A P8-A é exclusiva do titular: a disponibilidade no acervo é dado privado. Por isso só as
 * coleções Pokédex PRÓPRIAS e ativas entram (as compartilhadas com a pessoa continuam em
 * "Minha coleção"):
 *  - nenhuma → orientação (criar a coleção em "Minha coleção");
 *  - uma → abre direto o progresso dela;
 *  - várias → a escolha, com os mesmos fichários aprovados na P7.
 */
export default async function MeuProgressoPage() {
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
        <section className={acervoStyles.state} role="alert" aria-labelledby="progresso-erro">
          <div className={`${acervoStyles.stateIcon} ${acervoStyles.stateIconDanger}`} aria-hidden="true">
            <AlertTriangle className="h-6 w-6" />
          </div>
          <h2 id="progresso-erro" className={acervoStyles.stateTitle}>
            Não conseguimos carregar suas coleções
          </h2>
          <p className={acervoStyles.stateText}>Nada foi perdido. Tente novamente em instantes.</p>
          <Button asChild className={acervoStyles.stateAction}>
            <Link href={MY_POKEDEX_PROGRESS_PATH} prefetch={false}>
              Tentar novamente
            </Link>
          </Button>
        </section>
      </Shell>
    );
  }

  // Só as próprias (titular). Compartilhadas não entram: o progresso mostra o acervo de quem vê.
  const entry = myPokedexEntry(accessiblePokedexCollections(owned, []));
  // INC-P8-P9-01: sem `redirect()` aqui (ver EntryRedirect) — o esqueleto continua visível na troca.
  if (entry.kind === "single") {
    return (
      <EntryRedirect href={myPokedexProgressHref(entry.id)}>
        <MeuProgressoLoading />
      </EntryRedirect>
    );
  }

  if (entry.kind === "none") {
    const sharedOnly = accessiblePokedexCollections([], shared).length > 0;
    return (
      <Shell>
        <Hero lede="Veja quanto já conquistou, o que seu acervo já permite conquistar e por onde seguir." />
        <section className={acervoStyles.state} aria-labelledby="progresso-vazio">
          <div className={acervoStyles.stateIcon} aria-hidden="true">
            <TrendingUp className="h-6 w-6" />
          </div>
          <h2 id="progresso-vazio" className={acervoStyles.stateTitle}>
            Seu progresso começa com uma coleção Pokédex
          </h2>
          <p className={acervoStyles.stateText}>
            {sharedOnly
              ? "Meu progresso acompanha as coleções Pokédex que você possui. As coleções compartilhadas com você continuam em Minha coleção."
              : "Crie sua coleção Pokédex em Minha coleção: cada carta do seu acervo conquista a posição da sua espécie, e aqui você acompanha o caminho até completar."}
          </p>
          <Button asChild className={acervoStyles.stateAction}>
            <Link href={MY_POKEDEX_COLLECTION_PATH}>{sharedOnly ? "Ir para Minha coleção" : "Criar minha coleção Pokédex"}</Link>
          </Button>
        </section>
      </Shell>
    );
  }

  // Várias: a mesma estante aprovada na P7, cada fichário abrindo o progresso dele.
  const ids = new Set(entry.items.map((item) => item.id));
  const items = await attachCoverLogos(
    supabase,
    owned.filter((item) => ids.has(item.id)),
  );
  const coverUrls = await getCoverLogoUrls(supabase, items.map((item) => item.coverLogoPath));

  return (
    <AppShell title="Meu progresso" icon={Pokeball}>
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
            <h1 className={acervoStyles.title}>Meu progresso</h1>
            <p className={acervoStyles.lede}>
              Você tem <strong>{items.length} coleções Pokédex</strong>. Escolha de qual quer ver o progresso e os próximos passos.
            </p>
          </div>
        </header>

        <section className={modesStyles.region} aria-labelledby="progresso-estante">
          <div className={modesStyles.head}>
            <div className={modesStyles.headText}>
              <h2 id="progresso-estante" className={modesStyles.headTitle}>
                Suas Pokédex
              </h2>
              <p className={modesStyles.headMeta}>{items.length} coleções</p>
            </div>
          </div>
          <div className={modesStyles.panel} data-mode="cards">
            <ul className={libraryStyles.library} aria-label="Suas coleções Pokédex">
              {items.map((item, index) => (
                <li key={item.id}>
                  <Shelf
                    collection={item}
                    logoUrl={item.coverLogoPath ? (coverUrls.get(item.coverLogoPath) ?? null) : null}
                    priority={index < 4}
                    href={myPokedexProgressHref(item.id)}
                  />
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
    <AppShell title="Meu progresso" icon={Pokeball}>
      <div className="mx-auto max-w-7xl">{children}</div>
    </AppShell>
  );
}

function Hero({ lede }: { lede: string }) {
  return (
    <header className={`${styles.hero} ${styles.heroFavorites}`}>
      <PokedexLens className={styles.lens} />
      <div className={styles.heroContent}>
        <p className={styles.eyebrow}>Minha Pokédex</p>
        <h2 className={styles.title}>Meu progresso</h2>
        <p className={styles.lede}>{lede}</p>
        <Link href="/pokedex" className={styles.myCollectionBack}>
          <ArrowLeft className="h-4 w-4" aria-hidden="true" />
          Pokédex Nacional
        </Link>
      </div>
    </header>
  );
}
