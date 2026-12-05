"use client";

import { useRef, useState } from "react";
import type React from "react";
import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { createClient } from "@/lib/supabase/client";

const MAX_AVATAR_BYTES = 2 * 1024 * 1024; // 2 MB — mesmo limite do bucket (ver Query 1040).
const EXTENSION_BY_MIME: Record<string, string> = {
  "image/png": "png",
  "image/jpeg": "jpg",
  "image/webp": "webp",
};

type UploadState = "idle" | "uploading" | "success" | "error" | "session-expired";

export function AvatarUploader({
  userId,
  initialAvatarPath,
  size = "md",
  children,
}: {
  userId: string;
  initialAvatarPath: string | null;
  /** "lg" (Meu perfil, CI-01A-PROFILE-UX-REFINEMENT-01): foto maior, com conteúdo opcional ao lado. */
  size?: "md" | "lg";
  /** Conteúdo exibido acima do botão (ex.: nome e @username). */
  children?: React.ReactNode;
}) {
  const [avatarPath, setAvatarPath] = useState(initialAvatarPath);
  const [state, setState] = useState<UploadState>("idle");
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const inputRef = useRef<HTMLInputElement>(null);

  const supabase = createClient();
  const avatarUrl = avatarPath
    ? supabase.storage.from("avatars").getPublicUrl(avatarPath).data.publicUrl
    : null;

  async function handleFileSelected(file: File) {
    setErrorMessage(null);

    // Sessão pode ter expirado entre o carregamento da página e a ação do
    // usuário — checagem explícita antes de qualquer chamada de Storage,
    // já que não existe guarda de rota global no projeto ainda.
    const {
      data: { user },
    } = await supabase.auth.getUser();
    if (!user) {
      setState("session-expired");
      return;
    }

    const extension = EXTENSION_BY_MIME[file.type];
    if (!extension) {
      setState("error");
      setErrorMessage("Formato não suportado. Envie uma imagem PNG, JPEG ou WEBP.");
      return;
    }
    if (file.size > MAX_AVATAR_BYTES) {
      setState("error");
      setErrorMessage("Imagem maior que 2 MB. Escolha um arquivo menor.");
      return;
    }

    setState("uploading");

    const previousPath = avatarPath;
    const newPath = `${userId}/${crypto.randomUUID()}.${extension}`;

    // 1) Envia o novo arquivo primeiro — nunca remove o avatar atual antes
    //    de garantir que o novo já está salvo (ver escopo do Incremento 1,
    //    ponto 6).
    const { error: uploadError } = await supabase.storage.from("avatars").upload(newPath, file, {
      contentType: file.type,
      upsert: false,
    });
    if (uploadError) {
      setState("error");
      setErrorMessage("Não foi possível enviar a imagem. Tente novamente.");
      return;
    }

    // 2) Só depois do upload confirmado, aponta o perfil para o novo caminho.
    const { error: updateError } = await supabase
      .from("user_profile")
      .update({ avatar_path: newPath })
      .eq("id", userId);

    if (updateError) {
      // Upload teve sucesso mas não conseguimos salvar o ponteiro — remove o
      // arquivo órfão e preserva o avatar anterior, que continua íntegro.
      await supabase.storage.from("avatars").remove([newPath]);
      setState("error");
      setErrorMessage("Não foi possível salvar a nova foto. Tente novamente.");
      return;
    }

    setAvatarPath(newPath);
    setState("success");

    // 3) Só agora remove o arquivo anterior. Falha aqui é apenas um arquivo
    //    órfão no bucket — não afeta a foto já atualizada com sucesso.
    if (previousPath) {
      await supabase.storage.from("avatars").remove([previousPath]);
    }
  }

  return (
    <div className="space-y-3">
      <div className={size === "lg" ? "flex items-center gap-5" : "flex items-center gap-4"}>
        <div
          className={
            size === "lg"
              ? "flex h-20 w-20 shrink-0 items-center justify-center overflow-hidden rounded-full border border-border bg-surface-muted text-lg font-medium text-muted-foreground shadow-subtle ring-4 ring-primary/10 sm:h-24 sm:w-24"
              : "flex h-14 w-14 shrink-0 items-center justify-center overflow-hidden rounded-full border border-border bg-surface-muted text-base font-medium text-muted-foreground"
          }
        >
          {avatarUrl ? (
            // Foto hospedada no Supabase Storage — sem config de
            // images.remotePatterns no projeto ainda, por isso <img> simples
            // em vez de next/image (ver decisão registrada para a Task 356).
            // eslint-disable-next-line @next/next/no-img-element
            <img src={avatarUrl} alt="Foto do perfil" className="h-full w-full object-cover" />
          ) : (
            <span aria-hidden>?</span>
          )}
        </div>

        <div className="min-w-0 space-y-1">
          {children}
          <input
            ref={inputRef}
            type="file"
            accept="image/png,image/jpeg,image/webp"
            className="hidden"
            onChange={(event) => {
              const file = event.target.files?.[0];
              event.target.value = "";
              if (file) void handleFileSelected(file);
            }}
          />
          <Button
            type="button"
            variant="outline"
            size="sm"
            disabled={state === "uploading"}
            onClick={() => inputRef.current?.click()}
          >
            {state === "uploading" ? "Enviando…" : "Alterar foto"}
          </Button>
          <p className="text-xs text-muted-foreground">PNG, JPEG ou WEBP, até 2 MB.</p>
        </div>
      </div>

      {state === "error" && errorMessage && <Alert variant="destructive">{errorMessage}</Alert>}
      {state === "session-expired" && (
        <Alert variant="destructive">
          Sua sessão expirou. Recarregue a página e faça login novamente antes de tentar de novo.
        </Alert>
      )}
      {state === "success" && <Alert variant="success">Foto do perfil atualizada.</Alert>}
    </div>
  );
}
