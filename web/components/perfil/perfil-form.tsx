"use client";

// Meu perfil — cartão "Identidade" (CI-01A-PROFILE-UX-REFINEMENT-01: só composição visual; upload de
// foto, username imutável e edição do nome de exibição seguem exatamente como antes).

import { useActionState, useState } from "react";
import { CircleUserRound, Lock } from "lucide-react";
import { updateDisplayName, type ProfileActionState } from "@/app/perfil/actions";
import { AvatarUploader } from "@/components/perfil/avatar-uploader";
import { ProfileCard } from "@/components/perfil/profile-card";
import { Alert } from "@/components/ui/alert";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { DISPLAY_NAME_MAX_LENGTH, isDisplayNameValid, normalizeDisplayName } from "@/lib/username";

const initialState: ProfileActionState = { error: null };

export function PerfilForm({
  userId,
  username,
  initialDisplayName,
  initialAvatarPath,
}: {
  userId: string;
  username: string;
  initialDisplayName: string;
  initialAvatarPath: string | null;
}) {
  const [state, formAction, pending] = useActionState(updateDisplayName, initialState);
  const [displayName, setDisplayName] = useState(initialDisplayName);

  const displayNameInvalid = displayName.length > 0 && !isDisplayNameValid(displayName);
  const shownName = normalizeDisplayName(displayName) || initialDisplayName;

  return (
    <ProfileCard
      id="identidade"
      icon={CircleUserRound}
      title="Identidade"
      description="Sua foto e como você aparece para outras pessoas."
    >
      {/* Cartão largo (página em uma coluna, 768–1279 px): foto à esquerda, campos à direita; a partir de
          1280 px a página tem duas colunas e o cartão volta a empilhar. */}
      <div className="md:grid md:grid-cols-[minmax(0,5fr)_minmax(0,7fr)] md:items-start md:gap-8 xl:block">
      <AvatarUploader userId={userId} initialAvatarPath={initialAvatarPath} size="lg">
        <p className="truncate text-lg font-semibold leading-tight text-foreground" title={shownName}>
          {shownName}
        </p>
        <p className="truncate text-sm text-muted-foreground">@{username}</p>
        <div className="h-1.5" aria-hidden="true" />
      </AvatarUploader>

      <div className="mt-6 space-y-5 border-t border-border/70 pt-5 md:mt-0 md:border-l md:border-t-0 md:pl-8 md:pt-0 xl:mt-6 xl:border-l-0 xl:border-t xl:pl-0 xl:pt-5">
        <div className="space-y-1.5">
          <p id="perfil-username-label" className="text-sm font-medium leading-none">Nome de usuário</p>
          <div className="flex items-center gap-2">
            <div
              aria-labelledby="perfil-username-label"
              className="flex h-11 min-w-0 flex-1 items-center gap-2 rounded-control border border-control-border bg-surface-muted px-3 text-sm text-muted-foreground md:h-9"
              aria-describedby="perfil-username-hint"
            >
              <Lock className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
              <span className="truncate">@{username}</span>
            </div>
            <Badge variant="warning">Fixo</Badge>
          </div>
          <p id="perfil-username-hint" className="text-xs text-muted-foreground">
            Não pode ser alterado depois de criado.
          </p>
        </div>

        <form action={formAction} className="space-y-1.5" noValidate>
          <Label htmlFor="display_name">Nome de exibição</Label>
          {state.error && <Alert variant="destructive">{state.error}</Alert>}
          {state.success && <Alert variant="success">Nome de exibição atualizado.</Alert>}
          <div className="flex items-start gap-2">
            <Input
              id="display_name"
              name="display_name"
              type="text"
              maxLength={DISPLAY_NAME_MAX_LENGTH}
              required
              value={displayName}
              onChange={(event) => setDisplayName(event.target.value)}
              invalid={displayNameInvalid}
              aria-describedby="display_name-hint"
              className="min-w-0 flex-1"
            />
            <Button
              type="submit"
              size="default"
              className="shrink-0"
              disabled={pending || displayNameInvalid || displayName.length === 0}
            >
              {pending ? "Salvando…" : "Salvar"}
            </Button>
          </div>
          {displayNameInvalid ? (
            <p id="display_name-hint" className="text-xs text-destructive dark:text-destructive-foreground">
              Informe de 1 a 60 caracteres.
            </p>
          ) : (
            <p id="display_name-hint" className="text-xs text-muted-foreground">
              Como seu nome aparece para outras pessoas · {normalizeDisplayName(displayName).length}/{DISPLAY_NAME_MAX_LENGTH}
            </p>
          )}
        </form>
      </div>
      </div>
    </ProfileCard>
  );
}
