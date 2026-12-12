import type { LucideIcon } from "lucide-react";
import type { ReactNode } from "react";
import { Header } from "@/components/app-shell/header";
import { Sidebar } from "@/components/app-shell/sidebar";
import { DeletedCollectionNotice } from "@/components/colecoes/colecoes/collection-lifecycle";
import { redirect } from "next/navigation";
import { getCachedPlatformStatus } from "@/lib/platform/load-my-platform";
import { platformGate } from "@/lib/platform/platform-core";
import { getCachedIsAdmin } from "@/lib/supabase/request-auth-cache";
import { getCachedOpportunitiesAccess } from "@/lib/conexao/opportunities-access";
import { getCachedModerationRole } from "@/lib/conexao/moderation-access";

/**
 * Casca visual das telas autenticadas (sidebar + header + conteúdo).
 * Busca o status administrativo uma única vez aqui (via is_admin(), ver
 * ADR-021) e repassa para Sidebar e Header — evita duplicar a chamada em
 * cada um. Isso é só para decidir o que MOSTRAR no menu; a autorização de
 * verdade é sempre revalidada em cada página/função do lado do servidor.
 *
 * `icon` (2026-07-31, pedido de Fabrício: "o ícone do menu deve ser mantido
 * antes do título da página") — opcional, repassado ao `Header`. Primeira
 * aplicação em /catalogo/expansoes (mesmo ícone do item de menu, `Layers`);
 * as demais telas não passam `icon` e continuam idênticas.
 *
 * `chromeVariant` (2026-08-16, existiu como prova visual isolada de
 * Catálogo Editorial > Visão Geral, "onyx-preview") foi REMOVIDO — a
 * arquitetura cromática que ele testava (navegação preta/grafite fixa,
 * workspace off-white/preto profundo, dourado como accent) foi aprovada e
 * promovida a baseline de `app/globals.css`. Não há mais variante: todo
 * `AppShell` usa o mesmo tratamento visual, sempre.
 */
export async function AppShell({
  title,
  icon,
  children,
}: {
  title: string;
  icon?: LucideIcon;
  children: ReactNode;
}) {
  // getCachedIsAdmin() (Incremento 1 de performance, 2026-08-14): mesma
  // chamada de sempre (rpc("is_admin")), memoizada por requisição — reusa o
  // resultado já obtido por requireCatalogoAdmin() (quando a página passa por
  // ele) em vez de refazer a chamada de rede. Ver
  // lib/supabase/request-auth-cache.ts.
  // Cadastro geral (5413): pendência da conta (faixa etária, documentos aceitáveis, bloqueio por idade)
  // leva à tela "Antes de continuar". Sem 5413 ou com erro de leitura, nada é exigido aqui.
  // CI-04a-UI-01 (UI-D01): participação efetiva na Rede decide se "Conexão Inteligente" aparece (mesma leitura
  // memoizada que a página Oportunidades usa; a 5422 continua sendo a autoridade).
  // CI-03c-2a (AUDIT-CORRECTION-01): o papel de moderação decide só se "Moderação da Rede" aparece; não dá acesso
  // administrativo geral (a 5427 confere o papel a cada chamada).
  const [{ data: isAdmin }, platform, networkParticipant, moderation] = await Promise.all([
    getCachedIsAdmin(),
    getCachedPlatformStatus(),
    getCachedOpportunitiesAccess(),
    getCachedModerationRole(),
  ]);
  if (platformGate(platform).kind !== "none") redirect("/antes-de-continuar");

  return (
    <div className="flex h-dvh overflow-hidden bg-background print:h-auto print:overflow-visible">
      <Sidebar isAdmin={!!isAdmin} networkParticipant={networkParticipant} isModerator={moderation.isModerator} />
      <div className="flex min-w-0 flex-1 flex-col bg-background print:overflow-visible">
        <Header title={title} icon={icon} isAdmin={!!isAdmin} networkParticipant={networkParticipant} isModerator={moderation.isModerator} />
        {/* print:overflow-visible/print:p-0: sem isso, o corte de altura (h-dvh/overflow-y-auto,
            necessário para o scroll normal da tela) clipa o conteúdo ao imprimir — a Central
            de Relatórios (2026-08-09) é o primeiro uso real de impressão no projeto. */}
        {/* `relative` (APP-SHELL-SCROLL-BUGFIX-01, 2026-10-17): torna o <main> o bloco de
            contenção dos elementos `position: absolute` das páginas que não têm ancestral
            posicionado (ex.: os `.sr-only` dos títulos de capítulo da Pokédex). Sem isso, o
            bloco de contenção deles é o documento: ficam fora do recorte do <main>, aumentam a
            altura do <html> e criam uma segunda barra de rolagem que arrasta a navegação lateral. */}
        <main className="relative flex-1 overflow-y-auto p-6 print:overflow-visible print:p-0">
          {/* V1-04: confirma, uma vez, a exclusão de uma coleção na página para onde a tela seguiu. */}
          <DeletedCollectionNotice />
          {children}
        </main>
      </div>
    </div>
  );
}
