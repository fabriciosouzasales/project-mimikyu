import { AppShell } from "@/components/app-shell/app-shell";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { Skeleton } from "@/components/ui/skeleton";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";

/** Pokédex P8 — carregamento de "Meu progresso" com a geometria do centro de comando (P8-UX). */
export default function MeuProgressoLoading() {
  return (
    <AppShell title="Meu progresso" icon={Pokeball}>
      <div className={acervoStyles.root} aria-busy="true" aria-label="Carregando o seu progresso">
        <div className="pt-5 pb-6">
          <Skeleton className="h-4 w-28" />
          <Skeleton className="mt-3 h-[clamp(2.125rem,4vw,3.25rem)] w-2/5 rounded-lg" />
          <Skeleton className="mt-3 h-5 w-3/5" />
        </div>
        <div className="grid grid-cols-1 gap-4 pt-6 lg:grid-cols-12">
          <Skeleton className="h-40 w-full rounded-2xl lg:col-span-12" />
          <Skeleton className="h-64 w-full rounded-2xl lg:col-span-7" />
          <Skeleton className="h-64 w-full rounded-2xl lg:col-span-5" />
          <Skeleton className="h-44 w-full rounded-2xl lg:col-span-12" />
          <Skeleton className="h-24 w-full rounded-2xl lg:col-span-12" />
        </div>
      </div>
    </AppShell>
  );
}
