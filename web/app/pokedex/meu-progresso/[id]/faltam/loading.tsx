import { AppShell } from "@/components/app-shell/app-shell";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { Skeleton } from "@/components/ui/skeleton";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";

/** Pokédex P8-B — carregamento de "O que falta": cabeçalho, filtros e a grade com a geometria final. */
export default function OQueFaltaLoading() {
  return (
    <AppShell title="O que falta" icon={Pokeball}>
      <div className={acervoStyles.root} aria-busy="true" aria-label="Carregando o que falta">
        <div className="pt-5 pb-6">
          <Skeleton className="h-4 w-28" />
          <Skeleton className="mt-3 h-[clamp(2.125rem,4vw,3.25rem)] w-2/5 rounded-lg" />
          <Skeleton className="mt-3 h-5 w-3/5" />
        </div>
        <div className="flex gap-2 pb-3">
          {Array.from({ length: 3 }).map((_, index) => (
            <Skeleton key={index} className="h-11 w-40 rounded-full" />
          ))}
        </div>
        <div className="flex gap-2 pb-6">
          {Array.from({ length: 6 }).map((_, index) => (
            <Skeleton key={index} className="h-9 w-24 rounded-full" />
          ))}
        </div>
        <div className="grid grid-cols-2 gap-4 sm:grid-cols-3 lg:grid-cols-5">
          {Array.from({ length: 10 }).map((_, index) => (
            <Skeleton key={index} className="aspect-[4/5] w-full rounded-xl" />
          ))}
        </div>
      </div>
    </AppShell>
  );
}
