import { AppShell } from "@/components/app-shell/app-shell";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { Skeleton } from "@/components/ui/skeleton";
import heroStyles from "@/components/pokedex/pokedex-national.module.css";

/** Pokédex P7 — carregamento de "Minha coleção": mesma geometria do cabeçalho do módulo. */
export default function MinhaColecaoLoading() {
  return (
    <AppShell title="Minha coleção" icon={Pokeball}>
      <div className="mx-auto max-w-7xl" aria-busy="true" aria-label="Carregando a sua coleção">
        <div className={`${heroStyles.hero} ${heroStyles.heroFavorites}`}>
          <div className={heroStyles.heroContent}>
            <Skeleton className="h-4 w-20" />
            <Skeleton className="mt-3 h-[clamp(2.25rem,5.2vw,3.75rem)] w-3/5 rounded-lg" />
            <Skeleton className="mt-4 h-5 w-3/4" />
          </div>
        </div>
        <div className="grid grid-cols-2 gap-6 sm:grid-cols-4 lg:grid-cols-6">
          {Array.from({ length: 6 }).map((_, index) => (
            <Skeleton key={index} className="aspect-[26/33] w-full rounded-xl" />
          ))}
        </div>
      </div>
    </AppShell>
  );
}
