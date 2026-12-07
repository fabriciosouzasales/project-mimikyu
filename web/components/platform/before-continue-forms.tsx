"use client";

// "Antes de continuar" (5413) — formulários do titular: primeira declaração de mês e ano de nascimento e
// aceite dos documentos gerais (aceite dos Termos e ciência da Política em duas caixas separadas).

import { useState, useTransition } from "react";
import { useRouter } from "next/navigation";
import { AuthSubmitButton, authInputClassName, authLabelClassName } from "@/components/auth/auth-form-kit";
import { Alert } from "@/components/ui/alert";
import { Select } from "@/components/ui/select";
import {
  type AcceptableDocument,
  MONTH_LABELS,
  PLATFORM_DOCUMENTS,
  PLATFORM_ERROR_MESSAGES,
  birthYearOptions,
  todayParts,
} from "@/lib/platform/platform-core";
import { acceptPlatformDocumentsAction, declareBirthMonthAction } from "@/app/antes-de-continuar/actions";

export function BirthMonthForm() {
  const router = useRouter();
  const [pending, startTransition] = useTransition();
  const [error, setError] = useState<string | null>(null);

  function submit(formData: FormData) {
    setError(null);
    startTransition(async () => {
      const r = await declareBirthMonthAction(formData.get("birth_year"), formData.get("birth_month"));
      if (r.ok) router.refresh();
      else setError(PLATFORM_ERROR_MESSAGES[r.error]);
    });
  }

  return (
    <form action={submit} className="space-y-5" noValidate>
      {error && <Alert variant="destructive">{error}</Alert>}
      <fieldset className="space-y-1.5">
        <legend className={authLabelClassName}>Mês e ano de nascimento</legend>
        <div className="grid grid-cols-[minmax(0,1.4fr)_minmax(0,1fr)] gap-2">
          <Select name="birth_month" aria-label="Mês de nascimento" required defaultValue="" className={authInputClassName} aria-describedby="birth-hint">
            <option value="" disabled>
              Mês
            </option>
            {MONTH_LABELS.map((label, i) => (
              <option key={label} value={i + 1}>
                {label}
              </option>
            ))}
          </Select>
          <Select name="birth_year" aria-label="Ano de nascimento" required defaultValue="" className={authInputClassName} aria-describedby="birth-hint">
            <option value="" disabled>
              Ano
            </option>
            {birthYearOptions(todayParts()).map((y) => (
              <option key={y} value={y}>
                {y}
              </option>
            ))}
          </Select>
        </div>
        <p id="birth-hint" className="text-xs text-[hsl(var(--auth-form-ink-muted))]">
          Usado só para adequar o MMKYU à sua idade. Não pedimos o dia nem documento. Para corrigir depois, fale com
          suporte@mmkyu.com.br.
        </p>
      </fieldset>
      <AuthSubmitButton pending={pending} pendingLabel="Salvando…" label="Continuar" />
    </form>
  );
}

export function PlatformDocumentsForm({ documents }: { documents: AcceptableDocument[] }) {
  const router = useRouter();
  const [pending, startTransition] = useTransition();
  const [checked, setChecked] = useState<Record<string, boolean>>({});
  const [error, setError] = useState<string | null>(null);
  const all = documents.every((d) => checked[d.purpose]);
  const terms = documents.find((d) => d.purpose === "GENERAL_TERMS")!;
  const privacy = documents.find((d) => d.purpose === "PRIVACY_POLICY")!;

  function submit() {
    setError(null);
    startTransition(async () => {
      const r = await acceptPlatformDocumentsAction(terms.version, privacy.version);
      if (r.ok) router.refresh();
      else setError(PLATFORM_ERROR_MESSAGES[r.error]);
    });
  }

  return (
    <form action={submit} className="space-y-5">
      {error && <Alert variant="destructive">{error}</Alert>}
      <div className="space-y-2.5">
        {documents.map((d) => (
          <label key={d.purpose} className="flex items-start gap-2.5 text-sm text-[hsl(var(--auth-form-ink))]">
            <input
              type="checkbox"
              checked={!!checked[d.purpose]}
              onChange={(e) => setChecked((c) => ({ ...c, [d.purpose]: e.target.checked }))}
              className="mt-0.5 h-4 w-4 shrink-0 accent-[hsl(var(--primary))]"
            />
            <span>
              {PLATFORM_DOCUMENTS[d.purpose].checkbox}{" "}
              <a href={d.href} target="_blank" rel="noopener" className="font-medium underline underline-offset-4">
                (versão {d.version})
              </a>
              .
            </span>
          </label>
        ))}
      </div>
      <AuthSubmitButton pending={pending || !all} pendingLabel={pending ? "Registrando…" : "Continuar"} label="Continuar" />
    </form>
  );
}
