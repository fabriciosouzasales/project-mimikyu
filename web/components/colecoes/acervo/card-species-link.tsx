import Link from "next/link";
import { ChevronRight } from "lucide-react";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { cardSpeciesHref, speciesLinkLabel } from "@/lib/pokedex/species-inventory";
import { readCardVariantSpecies } from "@/lib/pokedex/species-inventory-queries";
import { createClient } from "@/lib/supabase/server";
import styles from "./card-species-link.module.css";

/**
 * Pokédex P9-2B / P9-04 — carta → espécie no detalhe do Meu acervo. Componente de servidor dentro
 * de um <Suspense fallback={null}>: o detalhe abre sem esperar por ele. Lê a 5404 (espécie
 * principal da carta, `card_primary_species`, dado de catálogo) e só mostra o vínculo quando a
 * correspondência é confirmada. Sem espécie reconhecida ou falha de leitura = nada aparece (nunca
 * um vínculo fictício nem um erro no detalhe). Não mexe em exemplares, locais ou fichário.
 */
export async function CardSpeciesLink({ cardVariantId }: { cardVariantId: string }) {
  const supabase = await createClient();
  const result = await readCardVariantSpecies(supabase, cardVariantId);
  const species = result?.species;
  if (!species) return null;
  const label = speciesLinkLabel(species);

  return (
    <p className={styles.row}>
      <Pokeball className={styles.icon} aria-hidden="true" />
      <span className={styles.label}>Pokémon na Pokédex</span>
      <Link href={cardSpeciesHref(species)} className={styles.link} aria-label={`Abrir ${label} na Pokédex Nacional`}>
        {label}
        <ChevronRight className={styles.chevron} aria-hidden="true" />
      </Link>
    </p>
  );
}
