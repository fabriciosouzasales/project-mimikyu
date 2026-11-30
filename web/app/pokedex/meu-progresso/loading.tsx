import { AppShell } from "@/components/app-shell/app-shell";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { Skeleton } from "@/components/ui/skeleton";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import heroStyles from "@/components/pokedex/pokedex-national.module.css";

/** Pokédex P8-A — carregamento de "Meu progresso": cabeçalho do módulo e os três blocos. */
export default function MeuProgressoLoading() {
  return (
    <AppShell title="Meu progresso" icon={Pokeball}>
      <div className={acervoStyles.root} aria-busy="true" aria-label="Carregando o seu progresso">
        <div className={heroStyles.hero}>
          <div className={heroStyles.heroContent}>
            <Skeleton className="h-4 w-24" />
            <Skeleton className="mt-3 h-[clamp(2.25rem,5.2vw,3.75rem)] w-3/5 rounded-lg" />
            <Skeleton className="mt-4 h-5 w-3/4" />
          </div>
        </div>
        <div className="flex flex-col gap-5">
          <Skeleton className="h-48 w-full rounded-2xl" />
          <Skeleton className="h-72 w-full rounded-2xl" />
          <Skeleton className="h-36 w-full rounded-2xl" />
        </div>
      </div>
    </AppShell>
  );
}
