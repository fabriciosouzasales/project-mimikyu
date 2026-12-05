import Link from "next/link";
import { redirect } from "next/navigation";
import { ArrowRight, CircleUserRound, MapPin, Settings, Users } from "lucide-react";
import { AppShell } from "@/components/app-shell/app-shell";
import { Alert } from "@/components/ui/alert";
import { Badge } from "@/components/ui/badge";
import { SettingsRow } from "@/components/ui/settings-row";
import { SettingsSection } from "@/components/ui/settings-section";
import { formatPostalCode } from "@/lib/location/location-core";
import { loadMyCollectorLocation } from "@/lib/location/load-my-location";
import { createClient } from "@/lib/supabase/server";

// CI-01A — Configurações deixa de ser "em breve". Reúne conta e localização (já disponíveis) e
// apresenta a Rede de Conexão Inteligente SEM controle de adesão: a participação (CI-01-R01) só
// existirá no CI-01B, com consentimento e privacidade próprios. Nada aqui coleta consentimento.

const linkClass =
  "inline-flex items-center gap-1 rounded-sm text-sm text-primary-ink underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring";

export default async function ConfiguracoesPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect("/login");

  const location = await loadMyCollectorLocation(supabase);

  return (
    <AppShell title="Configurações" icon={Settings}>
      <div className="mx-auto max-w-2xl">
        <div className="mb-6">
          <div className="flex items-center gap-2">
            <Settings className="h-5 w-5 shrink-0 text-muted-foreground" aria-hidden="true" />
            <h1 className="font-heading text-xl font-medium text-foreground">Configurações</h1>
          </div>
          <p className="mt-1 text-sm text-muted-foreground">Preferências da sua conta e da sua participação no MMKYU.</p>
        </div>

        <SettingsSection title="Conta" description="Identidade e foto que aparecem no seu perfil." divider={false}>
          <SettingsRow label="Meu perfil" description="Nome de exibição, nome de usuário e foto.">
            <Link href="/perfil" className={linkClass}>
              <CircleUserRound className="h-4 w-4" aria-hidden="true" />
              Abrir Meu perfil
              <ArrowRight className="h-3.5 w-3.5" aria-hidden="true" />
            </Link>
          </SettingsRow>
        </SettingsSection>

        <SettingsSection title="Localização" description="Onde você coleciona. Privada: só você vê.">
          <SettingsRow label="Onde você coleciona" description="Estado, município, CEP e bairro.">
            {location.status === "unavailable" ? (
              <p className="text-sm text-muted-foreground">Ainda não disponível.</p>
            ) : location.status === "error" ? (
              <Alert variant="destructive">Não foi possível carregar sua localização agora.</Alert>
            ) : location.location ? (
              <div className="space-y-1.5">
                <p className="text-sm text-foreground">
                  {location.location.neighborhood}, {location.location.municipalityName} ({location.location.stateAcronym})
                </p>
                <p className="text-xs text-muted-foreground">CEP {formatPostalCode(location.location.postalCode)}</p>
                <Link href="/perfil#onde-voce-coleciona" className={linkClass}>
                  <MapPin className="h-4 w-4" aria-hidden="true" />
                  Editar localização
                </Link>
              </div>
            ) : (
              <div className="space-y-1.5">
                <p className="text-sm text-muted-foreground">Não informada.</p>
                <Link href="/perfil#onde-voce-coleciona" className={linkClass}>
                  <MapPin className="h-4 w-4" aria-hidden="true" />
                  Adicionar localização
                </Link>
              </div>
            )}
          </SettingsRow>
        </SettingsSection>

        <SettingsSection title="Comunidade" description="Como você participa da rede de colecionadores do MMKYU.">
          <section className="rounded-lg border border-border px-4 py-4" aria-labelledby="rede-ci-titulo">
            <div className="flex flex-wrap items-start justify-between gap-3">
              <div className="flex items-start gap-3">
                <Users className="mt-0.5 h-5 w-5 shrink-0 text-muted-foreground" aria-hidden="true" />
                <div>
                  <h3 id="rede-ci-titulo" className="text-sm font-medium text-foreground">
                    Rede de Conexão Inteligente
                  </h3>
                  <p className="mt-1 text-sm text-muted-foreground">
                    Encontre colecionadores próximos que possuem cartas da sua lista de desejos e descubra novas
                    oportunidades para completar suas coleções.
                  </p>
                </div>
              </div>
              <Badge variant="outline">Em breve</Badge>
            </div>

            <ul className="mt-4 space-y-1.5 pl-8 text-sm text-foreground">
              <li>A participação será opcional e começará desligada.</li>
              <li>Você terá controle sobre quem pode encontrar você.</li>
              <li>Nenhuma carta será disponibilizada automaticamente.</li>
              <li>O contato entre colecionadores dependerá de autorização.</li>
            </ul>

            <p className="mt-4 pl-8 text-xs text-muted-foreground">
              A opção de participar ficará disponível aqui quando a rede for aberta.
              {location.status === "ready" && !location.location ? " Para participar, você precisará informar onde coleciona." : ""}
            </p>
          </section>
        </SettingsSection>
      </div>
    </AppShell>
  );
}
