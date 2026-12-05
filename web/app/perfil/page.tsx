import { redirect } from "next/navigation";
import { CircleUserRound } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { CollectorLocationSection } from "@/components/perfil/collector-location-section";
import { PerfilForm } from "@/components/perfil/perfil-form";
import { Alert } from "@/components/ui/alert";
import { loadMyCollectorLocation } from "@/lib/location/load-my-location";
import { createClient } from "@/lib/supabase/server";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import styles from "@/components/perfil/profile.module.css";

export default async function PerfilPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  // Não existe guarda de rota global no projeto ainda (ver
  // lib/supabase/middleware.ts) — cada página protegida precisa checar a
  // sessão por conta própria. Sessão ausente/expirada aqui = redireciona
  // para o login, comportamento padrão para uma página autenticada.
  if (!user) {
    redirect("/login");
  }

  const [{ data: profile, error }, location] = await Promise.all([
    supabase.from("user_profile").select("username, display_name, avatar_path").eq("id", user.id).maybeSingle(),
    loadMyCollectorLocation(supabase),
  ]);

  return (
    <AppShell title="Meu perfil" icon={CircleUserRound}>
      {/* Cabeçalho canônico de Collection/Pokédex (acervo.module.css: palco, título Manrope 800 e
          lede), reutilizado sem cópia — mesmo padrão de Meu acervo e Meu progresso. */}
      <div className={`${acervoStyles.root} ${styles.page}`}>
        {/* Luz do palco no nível da página, com bordas dissolvidas: o .stageGlow do acervo, recortado
            pelo overflow do cabeçalho baixo desta página, formava um retângulo visível. */}
        <div className={styles.pageGlow} aria-hidden="true" />
        <header className={acervoStyles.hero}>
          <div className={acervoStyles.heroContent}>
            <h1 className={acervoStyles.title}>Meu perfil</h1>
            <p className={acervoStyles.lede}>
              Sua identidade no MMKYU e <strong>onde você coleciona</strong>. Só você vê a sua localização.
            </p>
          </div>
        </header>
        <div className={styles.headerRule} aria-hidden="true" />

        {error ? (
          <Alert variant="destructive">
            Não foi possível carregar seu perfil agora. Tente recarregar a página.
          </Alert>
        ) : !profile ? (
          <Alert variant="warning">
            Perfil ainda não carregado. Se você acabou de criar sua conta, aguarde alguns instantes
            e recarregue a página.
          </Alert>
        ) : (
          <div className={styles.grid}>
            <PerfilForm
              userId={user.id}
              username={profile.username}
              initialDisplayName={profile.display_name}
              initialAvatarPath={profile.avatar_path}
            />
            <CollectorLocationSection initial={location} />
          </div>
        )}
      </div>
    </AppShell>
  );
}
