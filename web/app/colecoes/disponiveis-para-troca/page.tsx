import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { ArrowLeftRight } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { AvailableTradeView, type TradeGroupView } from "@/components/troca/available-view";
import { formatCollectorNumber } from "@/lib/colecoes/acervo";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";
import { TRADE_GROUPS_PAGE_SIZE, parseTradeGroupFilters, parseTradePage } from "@/lib/troca/groups";
import { getMyTradeGroupFacets, getMyTradeGroups } from "@/lib/troca/groups-queries";

export const metadata: Metadata = { title: "Disponíveis para troca · Coleções" };

/**
 * Disponíveis para troca — /colecoes/disponiveis-para-troca (CI-02B-4a).
 *
 * Página pessoal e privada: sem sessão → /login; a autorização real está no banco (5421 resolve o titular por
 * `auth.uid()`). Duas leituras em paralelo, cada uma falha sozinha: a página de grupos (carta + variante + idioma,
 * 60 por página, com busca e filtros aplicados ao conjunto inteiro ANTES de paginar) e os indicadores/opções do
 * estado inteiro. O estado da consulta vive na URL (q, set, idioma, raridade, condicao, pagina), como na Lista de
 * desejos. As ações (retirar, "Não negociar") usam só a escrita canônica da 5419; a descoberta da Rede está fechada.
 */
export default async function AvailableForTradePage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const params = await searchParams;
  const page = parseTradePage(params.pagina);
  const filters = parseTradeGroupFilters(params);

  const {
    data: { user },
  } = await getCachedUser();
  if (!user) redirect("/login");

  const supabase = await createClient();
  const [result, facets] = await Promise.all([
    getMyTradeGroups(supabase, "AVAILABLE", filters, page),
    getMyTradeGroupFacets(supabase, "AVAILABLE"),
  ]);

  const publicUrl = (path: string | null) => (path ? supabase.storage.from("card-front").getPublicUrl(path).data.publicUrl : null);
  const groups: TradeGroupView[] | null = result
    ? result.groups.map((g) => ({
        ...g,
        caption: [g.setCode.toUpperCase(), formatCollectorNumber(g.number, g.total)].filter(Boolean).join(" · "),
        imageUrl: publicUrl(g.imagePathPt) ?? publicUrl(g.imagePathEn),
      }))
    : null;

  const totals = result?.totals ?? null;
  const totalPages = totals ? Math.max(1, Math.ceil(totals.groups / TRADE_GROUPS_PAGE_SIZE)) : 1;

  return (
    <AppShell title="Disponíveis para troca" icon={ArrowLeftRight}>
      <AvailableTradeView groups={groups} totals={totals} facets={facets} filters={filters} page={page} totalPages={totalPages} />
    </AppShell>
  );
}
