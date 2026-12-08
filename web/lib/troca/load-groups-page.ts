import { redirect } from "next/navigation";
import type { TradeGroupView } from "@/components/troca/trade-groups-view";
import { formatCollectorNumber } from "@/lib/colecoes/acervo";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";
import { TRADE_GROUPS_PAGE_SIZE, parseTradeGroupFilters, parseTradePage } from "./groups";
import { getMyTradeGroupFacets, getMyTradeGroups } from "./groups-queries";
import type { TradeState } from "./trade";

/**
 * Leitura no servidor das páginas de gestão de troca (CI-02B-4a/4b) — a mesma para "Disponíveis para troca" e
 * "Cartas protegidas", só muda o estado. Sem sessão → /login; a autorização real está no banco (5421 resolve o
 * titular por `auth.uid()`). Duas leituras em paralelo, cada uma falha sozinha: a página de grupos (60, com busca e
 * filtros aplicados ao conjunto inteiro ANTES de paginar) e os indicadores/opções do estado inteiro. Estado da
 * consulta na URL (q, set, idioma, raridade, condicao, pagina), como na Lista de desejos.
 */
export async function loadTradeGroupsPage(state: TradeState, params: Record<string, string | string[] | undefined>) {
  const page = parseTradePage(params.pagina);
  const filters = parseTradeGroupFilters(params);

  const {
    data: { user },
  } = await getCachedUser();
  if (!user) redirect("/login");

  const supabase = await createClient();
  const [result, facets] = await Promise.all([getMyTradeGroups(supabase, state, filters, page), getMyTradeGroupFacets(supabase, state)]);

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
  return { groups, totals, facets, filters, page, totalPages };
}
