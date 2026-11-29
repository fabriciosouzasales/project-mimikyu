import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { Users } from "lucide-react";
import { SharedCollectionScreen } from "@/components/colecoes/sharing/shared-collection-screen";
import { isCollectionId } from "@/lib/colecoes/colecoes";

export const metadata: Metadata = { title: "Coleção compartilhada", robots: { index: false, follow: false } };

/**
 * Coleção vista pelo participante VIEWER — /colecoes/compartilhada/[id]
 * (V1-12). Mesma composição da página do titular; o fichário abre em
 * sobreposição (SHARED EXPERIENCE-01). /fichario segue como link direto.
 *
 * Acesso decidido só pelo banco (5312, só OWNER/VIEWER desde a v1.1). Quem
 * não participa — inclusive sem sessão — e chega aqui por um link antigo de
 * coleção publicada vai para a vitrine pública do fichário (5317); sem
 * publicação, 404 (inexistente, privada alheia, convite pendente ou recusado
 * são indistinguíveis). O titular é levado à página completa dele.
 * `noindex`.
 */
export default async function ColecaoCompartilhadaPage({
  params,
  searchParams,
}: {
  params: Promise<{ id: string }>;
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const [{ id }, query] = await Promise.all([params, searchParams]);
  if (!isCollectionId(id)) notFound();
  // Composição em `SharedCollectionScreen` (P7: a mesma tela abre também no módulo Pokédex).
  return <SharedCollectionScreen collectionId={id.toLowerCase()} query={query} icon={Users} />;
}
