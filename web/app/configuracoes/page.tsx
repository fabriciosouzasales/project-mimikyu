import Link from "next/link";
import { redirect } from "next/navigation";
import type { LucideIcon } from "lucide-react";
import {
  ArrowRight,
  CircleUserRound,
  Handshake,
  Layers,
  Lock,
  MapPin,
  Settings,
  ShieldCheck,
  ToggleLeft,
  Users,
} from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { ProfileCard } from "@/components/perfil/profile-card";
import { Alert } from "@/components/ui/alert";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { formatPostalCode } from "@/lib/location/location-core";
import { loadMyCollectorLocation } from "@/lib/location/load-my-location";
import { getCachedUserProfile } from "@/lib/supabase/request-auth-cache";
import { createClient } from "@/lib/supabase/server";
import acervoStyles from "@/components/colecoes/acervo/acervo.module.css";
import styles from "@/components/perfil/profile.module.css";

// Configurações — CI-01A (conteúdo) e CI-01B-SETTINGS-UX-01 (composição visual no padrão de Meu perfil).
// Reúne conta e localização (já disponíveis) e apresenta a Rede de Conexão Inteligente SEM controle de
// adesão: a participação (CI-01-R01) só existirá no CI-01B, com consentimento e privacidade próprios.
// Nada aqui coleta consentimento. A grade aceita novos cartões (contato, notificações, privacidade,
// segurança) sem mudar a estrutura — nenhum deles existe antes de contrato aprovado.

const NETWORK_PRINCIPLES: Array<{ icon: LucideIcon; title: string; text: string }> = [
  { icon: ToggleLeft, title: "Voluntária", text: "Começa desligada. Você decide se participa." },
  { icon: ShieldCheck, title: "Privada", text: "Você controla quem pode encontrar você." },
  { icon: Layers, title: "Cartas com autorização", text: "Nada é disponibilizado automaticamente." },
  { icon: Handshake, title: "Contato com aceite", text: "Só depois que os dois lados autorizarem." },
];

export default async function ConfiguracoesPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect("/login");

  // Perfil: mesma leitura em cache por requisição que o cabeçalho global já faz (sem consulta extra).
  const [location, { profile, avatarUrl }] = await Promise.all([
    loadMyCollectorLocation(supabase),
    getCachedUserProfile(),
  ]);

  const displayName = profile?.display_name ?? null;
  const initial = (displayName ?? profile?.username ?? "?").trim().charAt(0).toUpperCase();
  const needsLocationForNetwork = location.status === "ready" && !location.location;

  return (
    <AppShell title="Configurações" icon={Settings}>
      {/* Cabeçalho canônico (acervo.module.css) e luz de palco de Meu perfil — mesmo padrão, sem cópia. */}
      <div className={`${acervoStyles.root} ${styles.page}`}>
        <div className={styles.pageGlow} aria-hidden="true" />
        <header className={acervoStyles.hero}>
          <div className={acervoStyles.heroContent}>
            <h1 className={acervoStyles.title}>Configurações</h1>
            <p className={acervoStyles.lede}>Gerencie sua conta, localização e preferências no MMKYU Collector.</p>
          </div>
        </header>
        <div className={styles.headerRule} aria-hidden="true" />

        <div className={`${styles.grid} ${styles.gridSettings}`}>
          {/* ---- Minha conta ---- */}
          <ProfileCard
            id="minha-conta"
            icon={CircleUserRound}
            title="Minha conta"
            description="Sua identidade no MMKYU: foto, nome de exibição e nome de usuário."
            className="flex flex-col"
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
            <div className="mt-auto flex justify-end pt-5">
              <Button asChild variant="outline" size="sm">
                <Link href="/perfil">
                  Abrir Meu perfil
                  <ArrowRight className="h-3.5 w-3.5" aria-hidden="true" />
                </Link>
              </Button>
            </div>
          </ProfileCard>

          {/* ---- Localização ---- */}
          <ProfileCard
            id="localizacao"
            icon={MapPin}
            title="Localização"
            description="Onde você coleciona. Privada: só você vê."
            className="flex flex-col"
          >
            {location.status === "unavailable" ? (
              <p className="text-sm text-muted-foreground">Ainda não disponível.</p>
            ) : location.status === "error" ? (
              <Alert variant="destructive">Não foi possível carregar sua localização agora.</Alert>
            ) : location.location ? (
              <div className="min-w-0">
                <p className="text-lg font-semibold leading-snug text-foreground">
                  {location.location.neighborhood}
                  <span className="font-normal text-muted-foreground">
                    {" · "}
                    {location.location.municipalityName} ({location.location.stateAcronym})
                  </span>
                </p>
                <p className="mt-1.5 flex items-center gap-1.5 text-sm text-muted-foreground">
                  <Lock className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                  CEP {formatPostalCode(location.location.postalCode)} · visível só para você
                </p>
              </div>
            ) : (
              <p className="text-sm text-muted-foreground">
                Você ainda não informou onde coleciona. Leva menos de um minuto: comece pelo CEP.
              </p>
            )}
            {location.status === "ready" && (
              <div className="mt-auto flex justify-end pt-5">
                <Button asChild variant={location.location ? "outline" : "default"} size="sm">
                  <Link href="/perfil#onde-voce-coleciona">
                    <MapPin className="h-3.5 w-3.5" aria-hidden="true" />
                    {location.location ? "Editar localização" : "Adicionar localização"}
                  </Link>
                </Button>
              </div>
            )}
          </ProfileCard>

          {/* ---- Rede de Conexão Inteligente (informativo; sem adesão nesta versão) ---- */}
          <ProfileCard
            id="rede-conexao-inteligente"
            icon={Users}
            title="Rede de Conexão Inteligente"
            description="Encontre colecionadores próximos que têm cartas da sua lista de desejos e complete suas coleções."
            className={styles.spanAll}
            aside={<Badge variant="outline">Em breve</Badge>}
          >
            <ul className="grid gap-2.5 sm:grid-cols-2 xl:grid-cols-4">
              {NETWORK_PRINCIPLES.map(({ icon: Icon, title, text }) => (
                <li
                  key={title}
                  className="flex min-w-0 items-start gap-3 rounded-xl border border-border/60 bg-surface-muted/50 px-3.5 py-3"
                >
                  <Icon className="mt-0.5 h-4 w-4 shrink-0 text-muted-foreground" aria-hidden="true" />
                  <div className="min-w-0">
                    <p className="text-sm font-medium text-foreground">{title}</p>
                    <p className="mt-0.5 text-xs leading-relaxed text-muted-foreground">{text}</p>
                  </div>
                </li>
              ))}
            </ul>
            <p className="mt-4 text-xs text-muted-foreground">
              A opção de participar ficará disponível aqui quando a rede for aberta.
              {needsLocationForNetwork ? " Para participar, você precisará informar onde coleciona." : ""}
            </p>
          </ProfileCard>
        </div>
      </div>
    </AppShell>
  );
}
