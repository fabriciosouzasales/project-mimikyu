import Link from "next/link";
import { AlertTriangle } from "lucide-react";
import { startSpeciesInventory, SPECIES_INVENTORY_FIRST_PAGE } from "@/lib/pokedex/species-inventory";
import { readSpeciesInventoryPage } from "@/lib/pokedex/species-inventory-queries";
import { createClient } from "@/lib/supabase/server";
import { SpeciesInventoryGallery } from "./species-inventory-gallery";
import mineStyles from "./species-in-my-pokedex.module.css";
import styles from "./species-in-my-inventory.module.css";

/**
 * Pokédex P9-2B — "No meu acervo" na ficha da espécie (P9-01). Componente de servidor dentro de um
 * <Suspense> próprio: a ficha comum e "Nas minhas Pokédex" não esperam por ele.
 *
 * Primeira leitura: 12 itens da 5403 (`SET_NUMBER`) com a sessão do próprio usuário — o banco
 * resolve o acervo por `auth.uid()`. Os totais da espécie vêm desta primeira página e ficam
 * preservados na expansão (a galeria cliente pede os lotes seguintes pela server action).
 * Estados: erro de leitura localizado (a ficha continua), sem itens (ausência real — a espécie
 * continua existindo no catálogo) e a galeria.
 */
export async function SpeciesInMyInventory({
  nationalNumber,
  speciesName,
  retryHref,
}: {
  nationalNumber: number;
  speciesName: string;
  retryHref: string;
}) {
  const supabase = await createClient();
  const page = await readSpeciesInventoryPage(supabase, nationalNumber, SPECIES_INVENTORY_FIRST_PAGE, 0);

  if (page === null) {
    return (
      <Shell>
        <p className={mineStyles.notice} role="status">
          <AlertTriangle className={mineStyles.noticeIcon} aria-hidden="true" />
          <span>
            Não conseguimos ler as cartas do seu acervo agora. A ficha continua disponível.{" "}
            <Link href={retryHref} className={mineStyles.inlineLink} prefetch={false}>
              Tentar novamente
            </Link>
          </span>
        </p>
      </Shell>
    );
  }

  const list = startSpeciesInventory(page);
  if (list === null) {
    return (
      <Shell>
        <p className={mineStyles.empty}>Você ainda não possui cartas de {speciesName} no seu acervo.</p>
      </Shell>
    );
  }

  return (
    <Shell>
      <SpeciesInventoryGallery nationalNumber={nationalNumber} speciesName={speciesName} initial={list} />
    </Shell>
  );
}

function Shell({ children }: { children: React.ReactNode }) {
  return (
    <section className={styles.section} aria-labelledby="no-meu-acervo">
      <h2 id="no-meu-acervo" className={mineStyles.title}>
        No meu acervo
      </h2>
      {children}
    </section>
  );
}

/** Esqueleto do <Suspense>: resumo e quatro cartas na proporção 8:11 — sem números inventados. */
export function SpeciesInMyInventorySkeleton() {
  return (
    <section className={styles.section} aria-labelledby="no-meu-acervo" aria-busy="true">
      <h2 id="no-meu-acervo" className={mineStyles.title}>
        No meu acervo
      </h2>
      <div className={styles.skeletonSummary} aria-hidden="true">
        <span />
        <span />
      </div>
      <div className={styles.skeletonGrid} aria-hidden="true">
        {Array.from({ length: 4 }, (_, index) => (
          <div key={index} className={styles.skeletonTile}>
            <span className={styles.skeletonArt} />
            <span className={styles.skeletonLine} />
            <span className={styles.skeletonLineShort} />
          </div>
        ))}
      </div>
      <span className={mineStyles.srOnly}>Carregando as cartas do seu acervo…</span>
    </section>
  );
}
