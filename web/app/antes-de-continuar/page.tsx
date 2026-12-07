import { redirect } from "next/navigation";
import { AuthHeroShell } from "@/components/auth/auth-hero-shell";
import { AuthPanelHeading } from "@/components/auth/auth-form-kit";
import { BirthMonthForm, PlatformDocumentsForm } from "@/components/platform/before-continue-forms";
import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { logout } from "@/app/(auth)/actions";
import { getCachedPlatformStatus } from "@/lib/platform/load-my-platform";
import { platformGate } from "@/lib/platform/platform-core";
import { getCachedUser } from "@/lib/supabase/request-auth-cache";

/**
 * "Antes de continuar" (cadastro geral, 5413). Uma única tela para o que a conta precisa antes de usar o
 * MMKYU: (1) mês e ano de nascimento, para contas sem faixa registrada; (2) aceite dos Termos Gerais e
 * ciência da Política, quando houver versão publicada e aprovada ainda não aceita; (3) bloqueio explicado
 * para faixas sem acesso nesta versão (menor de 12; 12–16 enquanto o vínculo com responsável não existir).
 * Sem pendência → volta ao início. Fora do AppShell (que é quem redireciona para cá).
 */
export default async function BeforeContinuePage() {
  const {
    data: { user },
  } = await getCachedUser();
  if (!user) redirect("/login");

  const gate = platformGate(await getCachedPlatformStatus());
  if (gate.kind === "none") redirect("/");

  return (
    <AuthHeroShell>
      {gate.kind === "age" ? (
        <div>
          <AuthPanelHeading title="Antes de continuar" description="Informe o mês e o ano em que você nasceu." />
          <BirthMonthForm />
          <SignOut />
        </div>
      ) : gate.kind === "documents" ? (
        <div>
          <AuthPanelHeading title="Documentos atualizados" description="Para continuar usando o MMKYU, confira os documentos abaixo." />
          <PlatformDocumentsForm documents={gate.documents} />
          <SignOut />
        </div>
      ) : (
        <div className="space-y-5">
          <AuthPanelHeading
            title={gate.reason === "GUARDIAN_REQUIRED" ? "Falta um responsável" : "Conta indisponível"}
            description={
              gate.reason === "UNDER_MINIMUM_AGE"
                ? "O MMKYU Collector está disponível a partir de 12 anos."
                : "Contas de 12 a 16 anos precisam estar vinculadas a um responsável legal."
            }
          />
          <Alert>
            {gate.reason !== "UNDER_MINIMUM_AGE"
              ? "O vínculo com o responsável estará disponível em breve. Até lá, a conta fica pausada. Dúvidas: suporte@mmkyu.com.br."
              : "Se a sua idade foi registrada incorretamente, fale com suporte@mmkyu.com.br."}
          </Alert>
          <form action={logout}>
            <Button type="submit" variant="outline" className="w-full">
              Sair da conta
            </Button>
          </form>
        </div>
      )}
    </AuthHeroShell>
  );
}

/** Saída sempre disponível: sem ela, quem não quer ou não pode informar a idade ficaria preso nesta tela. */
function SignOut() {
  return (
    <form action={logout} className="mt-4 text-center">
      <button type="submit" className="text-sm text-[hsl(var(--auth-form-ink-muted))] underline-offset-4 hover:underline">
        Sair da conta
      </button>
    </form>
  );
}
