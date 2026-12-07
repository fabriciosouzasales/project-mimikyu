"use client";

// Regularização assistida de contas existentes de menores (5415) — ferramenta do suporte em Usuários.
// Fluxo: consultar a conta → registrar a faixa confirmada pelo responsável → registrar o vínculo (dados da
// confirmação escrita) → revogar quando pedido. Sem painel de responsáveis nem supervisão. Com a regularização
// fechada no banco, o registro do vínculo é recusado. Com ela aberta (5416), registrar faixa e vínculo só é
// possível depois de o suporte confirmar os três requisitos do procedimento (PROCEDURE_STEPS).

import { useState, useTransition } from "react";
import { SettingsCard } from "@/components/configuracoes/settings-card";
import { Alert } from "@/components/ui/alert";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { InlineFeedback } from "@/components/ui/feedback";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Select } from "@/components/ui/select";
import {
  BAND_LABELS,
  GUARDIAN_TERM_VERSION,
  PROCEDURE_STEPS,
  type ProcedureStepId,
  type GuardianForm,
  type GuardianLookup,
  RELATIONSHIPS,
  RELATIONSHIP_LABELS,
  SCOPE_LABELS,
  guardianScopeFor,
  procedureComplete,
} from "@/lib/platform/guardian-core";
import { MONTH_LABELS } from "@/lib/platform/platform-core";
import {
  lookupGuardianStatusAction,
  recordBirthMonthAction,
  recordGuardianConsentAction,
  revokeGuardianConsentAction,
} from "@/app/usuarios/guardian-actions";

type Feedback = { tone: "success" | "error"; text: string } | null;

const EMPTY_FORM: GuardianForm = {
  guardianName: "",
  guardianEmail: "",
  relationship: "",
  documentVersion: GUARDIAN_TERM_VERSION,
  confirmedOn: "",
  requestReference: "",
};

export function GuardianRegularizationCard() {
  const [username, setUsername] = useState("");
  const [lookup, setLookup] = useState<GuardianLookup | null>(null);
  const [feedback, setFeedback] = useState<Feedback>(null);
  const [pending, start] = useTransition();
  const [birth, setBirth] = useState({ year: "", month: "", reason: "" });
  const [form, setForm] = useState<GuardianForm>(EMPTY_FORM);
  const [revokeReason, setRevokeReason] = useState("");
  const [steps, setSteps] = useState<Partial<Record<ProcedureStepId, boolean>>>({});

  function refresh(name = lookup?.username ?? username) {
    start(async () => {
      const r = await lookupGuardianStatusAction(name);
      setSteps({});
      if (r.ok) setLookup(r.lookup);
      else {
        setLookup(null);
        setFeedback({ tone: "error", text: r.error });
      }
    });
  }

  function run(action: () => Promise<{ ok: true } | { ok: false; error: string }>, done: string) {
    setFeedback(null);
    start(async () => {
      const r = await action();
      if (r.ok) {
        setFeedback({ tone: "success", text: done });
        const again = await lookupGuardianStatusAction(lookup!.username);
        if (again.ok) setLookup(again.lookup);
      } else setFeedback({ tone: "error", text: r.error });
    });
  }

  const scope = lookup ? guardianScopeFor(lookup.age.band) : null;
  const closed = lookup ? !lookup.regularizationOpen : true;
  const ready = !closed && procedureComplete(steps);

  return (
    <SettingsCard
      id="regularizacao-assistida"
      title="Regularização assistida de menores"
      description="Contas já existentes de menores: registrar a faixa e o vínculo do responsável depois do procedimento (termo enviado, confirmação expressa por escrito, verificação da condição de responsável). Só o necessário; nenhum documento é guardado."
      badge={<Badge variant="warning">Procedimento assistido</Badge>}
      footer="Rede, localização com CEP e coleção pública continuam indisponíveis para menores. Convites, indisponíveis para menores de 12."
    >
      <form
        className="flex flex-wrap items-end gap-2"
        onSubmit={(e) => {
          e.preventDefault();
          setFeedback(null);
          refresh(username);
        }}
      >
        <div className="min-w-[14rem] flex-1 space-y-1.5">
          <Label htmlFor="guardian-username">Nome de usuário da conta</Label>
          <Input id="guardian-username" value={username} onChange={(e) => setUsername(e.target.value)} placeholder="@usuario" autoComplete="off" />
        </div>
        <Button type="submit" size="sm" variant="outline" disabled={pending || !username.trim()}>
          Consultar
        </Button>
      </form>

      {feedback && (
        <div className="mt-4" aria-live="polite">
          <InlineFeedback tone={feedback.tone}>{feedback.text}</InlineFeedback>
        </div>
      )}

      {lookup && (
        <div className="mt-5 space-y-5 border-t border-border/60 pt-5">
          <dl className="grid gap-x-6 gap-y-2 text-sm sm:grid-cols-2">
            <div>
              <dt className="text-xs text-muted-foreground">Conta</dt>
              <dd className="font-medium text-foreground">
                {lookup.displayName} <span className="text-muted-foreground">@{lookup.username}</span>
              </dd>
            </div>
            <div>
              <dt className="text-xs text-muted-foreground">Faixa registrada</dt>
              <dd className="font-medium text-foreground">
                {BAND_LABELS[lookup.age.band]}
                {lookup.age.declared && lookup.age.birthMonth && lookup.age.birthYear
                  ? ` · ${MONTH_LABELS[lookup.age.birthMonth - 1]} de ${lookup.age.birthYear}`
                  : ""}
              </dd>
            </div>
            <div className="sm:col-span-2">
              <dt className="text-xs text-muted-foreground">Responsável</dt>
              <dd className="text-foreground">
                {lookup.guardian
                  ? `${lookup.guardian.guardianName} (${RELATIONSHIP_LABELS[lookup.guardian.relationship] ?? lookup.guardian.relationship}) · ${lookup.guardian.guardianEmail} · termo ${lookup.guardian.documentVersion} · confirmado em ${lookup.guardian.confirmedOn} · ref. ${lookup.guardian.requestReference}`
                  : scope
                    ? "Sem vínculo ativo."
                    : "Não se aplica."}
                {lookup.history > (lookup.guardian ? 1 : 0) ? ` Histórico: ${lookup.history} registro(s).` : ""}
              </dd>
            </div>
          </dl>

          {closed ? (
            <Alert variant="warning">A regularização assistida está fechada no momento. Nenhum vínculo pode ser registrado.</Alert>
          ) : (
            scope && (
              <fieldset className="space-y-2">
                <legend className="text-sm font-semibold text-foreground">Antes de registrar, confirme o procedimento</legend>
                {PROCEDURE_STEPS.map((s) => (
                  <label key={s.id} className="flex items-start gap-2.5 text-sm text-foreground">
                    <input
                      type="checkbox"
                      checked={steps[s.id] === true}
                      onChange={(e) => setSteps((c) => ({ ...c, [s.id]: e.target.checked }))}
                      className="mt-0.5 h-4 w-4 shrink-0 accent-[hsl(var(--primary))]"
                    />
                    {s.label}
                  </label>
                ))}
                <p className="text-xs text-muted-foreground">
                  Na referência do pedido, anote o e-mail recebido (data/assunto) e como a condição de responsável foi verificada.
                </p>
              </fieldset>
            )
          )}

          {/* 1. faixa confirmada pelo responsável */}
          <fieldset className="space-y-2">
            <legend className="text-sm font-semibold text-foreground">1. Faixa confirmada pelo responsável</legend>
            <div className="grid gap-2 sm:grid-cols-[minmax(0,1fr)_minmax(0,1fr)_minmax(0,2fr)_auto] sm:items-end">
              <Select aria-label="Mês de nascimento" value={birth.month} onChange={(e) => setBirth({ ...birth, month: e.target.value })}>
                <option value="">Mês</option>
                {MONTH_LABELS.map((l, i) => (
                  <option key={l} value={i + 1}>
                    {l}
                  </option>
                ))}
              </Select>
              <Input aria-label="Ano de nascimento" inputMode="numeric" placeholder="Ano" value={birth.year} onChange={(e) => setBirth({ ...birth, year: e.target.value })} />
              <Input aria-label="Motivo (referência da confirmação)" placeholder="Motivo: confirmação do responsável, ref. …" value={birth.reason} onChange={(e) => setBirth({ ...birth, reason: e.target.value })} />
              <Button
                type="button"
                size="sm"
                variant="outline"
                disabled={pending || !ready}
                onClick={() => run(() => recordBirthMonthAction(lookup.userId, birth.year, birth.month, birth.reason), "Faixa registrada.")}
              >
                Registrar faixa
              </Button>
            </div>
          </fieldset>

          {/* 2. vínculo do responsável */}
          {scope && !lookup.guardian && (
            <fieldset className="space-y-2">
              <legend className="text-sm font-semibold text-foreground">2. {SCOPE_LABELS[scope]}</legend>
              <div className="grid gap-2 sm:grid-cols-2">
                <Input aria-label="Nome do responsável" placeholder="Nome do responsável" value={form.guardianName} onChange={(e) => setForm({ ...form, guardianName: e.target.value })} />
                <Input aria-label="E-mail do responsável" type="email" placeholder="E-mail do responsável" value={form.guardianEmail} onChange={(e) => setForm({ ...form, guardianEmail: e.target.value })} />
                <Select aria-label="Relação com o menor" value={form.relationship} onChange={(e) => setForm({ ...form, relationship: e.target.value })}>
                  <option value="">Relação com o menor</option>
                  {RELATIONSHIPS.map((r) => (
                    <option key={r} value={r}>
                      {RELATIONSHIP_LABELS[r]}
                    </option>
                  ))}
                </Select>
                <Input aria-label="Versão do termo aceito" value={form.documentVersion} onChange={(e) => setForm({ ...form, documentVersion: e.target.value })} />
                <Input aria-label="Data da confirmação escrita" type="date" value={form.confirmedOn} onChange={(e) => setForm({ ...form, confirmedOn: e.target.value })} />
                <Input aria-label="Referência do pedido" placeholder="Referência do pedido (ex.: assunto/data do e-mail)" value={form.requestReference} onChange={(e) => setForm({ ...form, requestReference: e.target.value })} />
              </div>
              <Button
                type="button"
                size="sm"
                disabled={pending || !ready}
                onClick={() => run(() => recordGuardianConsentAction(lookup.userId, form), "Vínculo registrado. A conta volta a usar o colecionismo privado.")}
              >
                Registrar vínculo
              </Button>
            </fieldset>
          )}

          {/* 3. revogação */}
          {lookup.guardian && (
            <fieldset className="space-y-2">
              <legend className="text-sm font-semibold text-foreground">Revogar vínculo</legend>
              <div className="flex flex-wrap items-end gap-2">
                <Input className="min-w-[16rem] flex-1" aria-label="Motivo da revogação" placeholder="Motivo da revogação" value={revokeReason} onChange={(e) => setRevokeReason(e.target.value)} />
                <Button
                  type="button"
                  size="sm"
                  variant="destructive"
                  disabled={pending}
                  onClick={() => run(() => revokeGuardianConsentAction(lookup.userId, revokeReason), "Vínculo revogado. A conta volta ao bloqueio da faixa.")}
                >
                  Revogar
                </Button>
              </div>
            </fieldset>
          )}
        </div>
      )}
    </SettingsCard>
  );
}
