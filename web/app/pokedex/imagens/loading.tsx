import { Images } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import { Skeleton } from "@/components/ui/skeleton";

/** Carregamento de Pokédex → Imagens — mesma geometria da página real (palco, números, abas, tabela). */
export default function PokedexImagensLoading() {
  return (
    <AppShell title="Imagens" icon={Images}>
      <div className={acervoStyles.root} aria-busy="true" aria-label="Carregando imagens das espécies">
        <div className="pt-5 pb-6">
          <Skeleton className="h-[clamp(2.125rem,4vw,3.25rem)] w-2/5 rounded-lg" />
          <Skeleton className="mt-3 h-5 w-3/5" />
          <Skeleton className="mt-5 h-[5.5rem] w-full max-w-[46rem] rounded-2xl" />
        </div>
        <div className="flex items-center justify-between gap-4 border-b border-border pb-2 pt-6">
          <div className="flex gap-5">
            {Array.from({ length: 4 }).map((_, index) => (
              <Skeleton key={index} className="h-6 w-24" />
            ))}
          </div>
          <Skeleton className="hidden h-9 w-80 md:block" />
        </div>
        <div className="mt-5 overflow-hidden rounded-2xl border border-border">
          {Array.from({ length: 10 }).map((_, index) => (
            <div key={index} className="flex items-center gap-4 border-b border-border/60 px-4 py-2.5 last:border-0">
              <Skeleton className="h-12 w-12 rounded-xl" />
              <Skeleton className="h-4 w-10" />
              <Skeleton className="h-4 w-32" />
              <Skeleton className="h-4 w-16 rounded-full" />
              <Skeleton className="ml-auto h-[26px] w-28" />
            </div>
          ))}
        </div>
      </div>
    </AppShell>
  );
}
