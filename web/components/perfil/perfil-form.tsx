"use client";

// Meu perfil — foto, nome de exibição e nome de usuário em cartões de configuração (corpo + rodapé de
// ação, mesmo padrão de Configurações). Só composição visual: upload de foto, username imutável e
// edição do nome de exibição seguem exatamente como antes.

import { useActionState, useState } from "react";
import { Lock } from "lucide-react";
import { updateDisplayName, type ProfileActionState } from "@/app/perfil/actions";
import { AvatarUploader } from "@/components/perfil/avatar-uploader";
import { SettingsCard } from "@/components/configuracoes/settings-card";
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
    <>
      {/* ---- Foto ---- */}
      <SettingsCard
        id="identidade"
        title="Foto e nome"
        description="Como você aparece no MMKYU para outras pessoas."
        footer="A foto é opcional, mas ajuda a reconhecer você."
      >
        <AvatarUploader userId={userId} initialAvatarPath={initialAvatarPath} size="lg">
          <p className="truncate text-lg font-semibold leading-tight text-foreground" title={shownName}>
            {shownName}
          </p>
          <p className="truncate text-sm text-muted-foreground">@{username}</p>
          <div className="h-1.5" aria-hidden="true" />
        </AvatarUploader>
      </SettingsCard>

      {/* ---- Nome de exibição ---- */}
      <form action={formAction} noValidate>
        <SettingsCard
          id="nome-de-exibicao"
          title="Nome de exibição"
          description="Como seu nome aparece para outras pessoas."
          footer={
            displayNameInvalid ? (
              <span id="display_name-hint" className="text-destructive dark:text-destructive-foreground">
                Informe de 1 a 60 caracteres.
              </span>
            ) : (
              <span id="display_name-hint">
                Até {DISPLAY_NAME_MAX_LENGTH} caracteres · {normalizeDisplayName(displayName).length}/{DISPLAY_NAME_MAX_LENGTH}
              </span>
            )
          }
          action={
            <Button type="submit" size="sm" disabled={pending || displayNameInvalid || displayName.length === 0}>
              {pending ? "Salvando…" : "Salvar"}
            </Button>
          }
        >
          <div className="max-w-md space-y-3">
            {state.error && <Alert variant="destructive">{state.error}</Alert>}
            {state.success && <Alert variant="success">Nome de exibição atualizado.</Alert>}
            <Label htmlFor="display_name" className="sr-only">
              Nome de exibição
            </Label>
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
            />
          </div>
        </SettingsCard>
      </form>

      {/* ---- Nome de usuário ---- */}
      <SettingsCard
        id="nome-de-usuario"
        title="Nome de usuário"
        description="Identifica sua conta no MMKYU."
        badge={<Badge variant="warning">Fixo</Badge>}
        footer="Não pode ser alterado depois de criado."
      >
        <div
          aria-label="Nome de usuário"
          className="flex h-11 max-w-md items-center gap-2 rounded-control border border-control-border bg-surface-muted px-3 text-sm text-muted-foreground md:h-9"
        >
          <Lock className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
          <span className="truncate">@{username}</span>
        </div>
      </SettingsCard>
    </>
  );
}
