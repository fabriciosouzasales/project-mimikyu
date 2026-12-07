import { AuthHeroShell } from "@/components/auth/auth-hero-shell";
import { SignupForm } from "@/components/auth/signup-form";
import { acceptableDocuments } from "@/lib/platform/platform-core";
import { createClient } from "@/lib/supabase/server";

/**
 * Server Component "casca" — a lógica (useActionState, debounce de
 * username, estado de sucesso) vive em `SignupForm` (Client Component),
 * migrada para lá nesta rodada (fechamento da Auth Experience V1,
 * 2026-08-16, ver docs/log.md). Mesmo padrão de `/login`: a página só
 * decide a casca (`AuthHeroShell`, compartilhada com as outras 3 rotas de
 * autenticação) e delega o conteúdo do painel ao form component.
 *
 * Cadastro geral (5413): lê as versões publicadas dos documentos gerais (função pública) para mostrar as
 * caixas de aceite só quando houver texto publicado e aprovado. Função ausente ou erro → sem caixas.
 */
export default async function SignupPage() {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("get_published_platform_documents");
  const documents = !error && data && typeof data === "object" ? acceptableDocuments(data as Record<string, string>) : null;
  return (
    <AuthHeroShell>
      <SignupForm documents={documents} />
    </AuthHeroShell>
  );
}
