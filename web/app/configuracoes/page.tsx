import Link from "next/link";
import { redirect } from "next/navigation";
import { Lock, MapPin, Settings } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { BlockedCollectorsSection } from "@/components/configuracoes/blocked-collectors-section";
import { MyReportsSection } from "@/components/configuracoes/my-reports-section";
import { MyModerationSection } from "@/components/configuracoes/my-moderation-section";
import { NetworkPrepareSection } from "@/components/configuracoes/network-prepare-section";
import { SettingsCard } from "@/components/configuracoes/settings-card";
import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { formatPostalCode } from "@/lib/location/location-core";
import { loadMyCollectorLocation } from "@/lib/location/load-my-location";
import { loadMyNetworkStatus } from "@/lib/network/load-my-network";
import { getCachedPlatformStatus } from "@/lib/platform/load-my-platform";
import { getCachedUserProfile } from "@/lib/supabase/request-auth-cache";
import { createClient } from "@/lib/supabase/server";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import styles from "@/components/perfil/profile.module.css";

// Configurações — CI-01A (conteúdo), CI-01B-3a (preparação do perfil na Rede de Conexão Inteligente:
// rascunho privado, sem ativação nem autorizações; a descoberta segue fechada). Composição em coluna
// central de leitura, com cartões de corpo + rodapé de ação (referência do proprietário: configurações
// do Vercel). Novos cartões entram na mesma coluna sem mudar a estrutura.

export default async function ConfiguracoesPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect("/login");

  // Perfil: mesma leitura em cache por requisição que o cabeçalho global já faz (sem consulta extra).
  const [location, { profile, avatarUrl }, network, platform] = await Promise.all([
    loadMyCollectorLocation(supabase),
    getCachedUserProfile(),
    loadMyNetworkStatus(supabase),
    getCachedPlatformStatus(),
  ]);
  // CI-01B-3b: Rede só para adultos (5414 recusa no servidor); para quem não é adulto o cartão não oferece adesão.
  const networkAllowed = !platform || platform.capabilities.network;

  const displayName = profile?.display_name ?? null;
  const initial = (displayName ?? profile?.username ?? "?").trim().charAt(0).toUpperCase();
  const place =
    location.status === "ready" && location.location
      ? { municipality: location.location.municipalityName, stateAcronym: location.location.stateAcronym }
      : null;

  return (
    <AppShell title="Configurações" icon={Settings}>
      <div className={`${acervoStyles.root} ${styles.page}`}>
        <div className={styles.pageGlow} aria-hidden="true" />
        <div className="mx-auto w-full max-w-3xl">
          <header className={acervoStyles.hero}>
            <div className={acervoStyles.heroContent}>
              <h1 className={acervoStyles.title}>Configurações</h1>
              <p className={acervoStyles.lede}>Gerencie sua conta, localização e preferências no MMKYU Collector.</p>
            </div>
          </header>
          <div className={styles.headerRule} aria-hidden="true" />

          <div className="mt-6 flex flex-col gap-5 pb-10">
            {/* ---- Minha conta ---- */}
            <SettingsCard
              id="minha-conta"
              title="Minha conta"
              description="Sua identidade no MMKYU: foto, nome de exibição e nome de usuário."
              footer="Esses dados são editados em Meu perfil."
              action={
                <Button asChild variant="outline" size="sm">
                  <Link href="/perfil">Abrir Meu perfil</Link>
                </Button>
              }
            >
              {profile ? (
                <div className="flex min-w-0 items-center gap-4">
                  <span className="flex h-14 w-14 shrink-0 items-center justify-center overflow-hidden rounded-full border border-border bg-surface-muted text-lg font-semibold text-muted-foreground ring-4 ring-primary/10">
                    {avatarUrl ? (
                      // Avatar no Supabase Storage — <img>, mesma decisão do cabeçalho e de Meu perfil.
                      // eslint-disable-next-line @next/next/no-img-element
                      <img src={avatarUrl} alt="" className="h-full w-full object-cover" />
                    ) : (
                      <span aria-hidden="true">{initial}</span>
                    )}
                  </span>
                  <div className="min-w-0">
                    <p className="truncate text-base font-semibold leading-tight text-foreground" title={displayName ?? undefined}>
                      {displayName}
                    </p>
                    <p className="truncate text-sm text-muted-foreground">@{profile.username}</p>
                  </div>
                </div>
              ) : (
                <p className="text-sm text-muted-foreground">Seu perfil ainda não foi carregado.</p>
              )}
            </SettingsCard>

            {/* ---- Localização ---- */}
            <SettingsCard
              id="localizacao"
              title="Localização"
              description="Onde você coleciona. Usada para encontrar colecionadores próximos, se você participar da Rede."
              footer={
                <span className="flex items-center gap-1.5">
                  <Lock className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                  Privada: só você vê.
                </span>
              }
              action={
                location.status === "ready" ? (
                  <Button asChild variant={location.location ? "outline" : "default"} size="sm">
                    <Link href="/perfil#onde-voce-coleciona">
                      <MapPin className="h-3.5 w-3.5" aria-hidden="true" />
                      {location.location ? "Editar localização" : "Adicionar localização"}
                    </Link>
                  </Button>
                ) : null
              }
            >
              {location.status === "unavailable" ? (
                <p className="text-sm text-muted-foreground">Ainda não disponível.</p>
              ) : location.status === "error" ? (
                <Alert variant="destructive">Não foi possível carregar sua localização agora.</Alert>
              ) : location.location ? (
                <div className="min-w-0">
                  <p className="text-base font-semibold leading-snug text-foreground">
                    {location.location.neighborhood}
                    <span className="font-normal text-muted-foreground">
                      {" · "}
                      {location.location.municipalityName} ({location.location.stateAcronym})
                    </span>
                  </p>
                  <p className="mt-1 text-sm text-muted-foreground">CEP {formatPostalCode(location.location.postalCode)}</p>
                </div>
              ) : (
                <p className="text-sm text-muted-foreground">Você ainda não informou onde coleciona. Leva menos de um minuto: comece pelo CEP.</p>
              )}
            </SettingsCard>

            {/* ---- Rede de Conexão Inteligente (CI-01B-3a: preparação; sem ativação) ---- */}
            {networkAllowed ? (
              <>
                <NetworkPrepareSection initialStatus={network} username={profile?.username ?? null} place={place} />
                {/* CI-03c-2b: Rede → Decisões da moderação (em qualquer estado de participação; só aparece se houver). */}
                <MyModerationSection />
                {/* CI-03c-1: Rede → Colecionadores bloqueados (só os bloqueios do próprio titular). */}
                <BlockedCollectorsSection />
                {/* CI-03c-2a: Rede → Minhas denúncias (só o andamento das próprias). */}
                <MyReportsSection />
              </>
            ) : (
              <SettingsCard
                id="rede-conexao-inteligente"
                title="Rede de Conexão Inteligente"
                description="Encontre colecionadores próximos que têm cartas da sua lista de desejos."
                footer="Disponível a partir de 18 anos."
              />
            )}
          </div>
        </div>
      </div>
    </AppShell>
  );
}
