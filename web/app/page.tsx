import { redirect } from "next/navigation";
import { LayoutDashboard } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { DashboardView } from "@/components/dashboard/dashboard-view";
import { parseCompareOrder } from "@/lib/dashboard/collections-panel";
import { firstName, parsePanel } from "@/lib/dashboard/overview";
import { parsePokedexParam } from "@/lib/dashboard/pokedex-panel";
import { getCachedUser, getCachedUserProfile } from "@/lib/supabase/request-auth-cache";

/**
 * Página inicial autenticada — Dashboard do Colecionador (Etapa 3, DASH-01; incremento DASH-V1-01).
 *
 * Substitui o placeholder da Etapa 0. Guarda de rota: sem sessão → `/login` (não há guarda global
 * no middleware; cada página protegida confere a sessão). O destino do login/cadastro e o item
 * "Visão geral" do menu continuam apontando para `/`.
 *
 * `?painel=` escolhe o painel temático (Visão geral, Acervo, Coleções, Pokédex, Valor); valor desconhecido
 * cai na Visão geral. `?ordem=` (painel Coleções) escolhe a ordenação da completude comparada; `?pokedex=` (painel Pokédex) escolhe a coleção Pokédex própria exibida. Os dados de cada bloco são lidos dentro do próprio bloco (`<Suspense>`), com a
 * sessão do usuário — esta página não espera por nenhum deles.
 */
export default async function HomePage({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  const [params, auth] = await Promise.all([searchParams, getCachedUser()]);
  if (!auth.data.user) redirect("/login");

  const { profile } = await getCachedUserProfile();
  const panel = parsePanel(params.painel);

  return (
    <AppShell title="Visão geral" icon={LayoutDashboard}>
      <DashboardView panel={panel} name={firstName(profile?.display_name, profile?.username)} at={new Date()} order={parseCompareOrder(params.ordem)} pokedex={parsePokedexParam(params.pokedex)} />
    </AppShell>
  );
}
