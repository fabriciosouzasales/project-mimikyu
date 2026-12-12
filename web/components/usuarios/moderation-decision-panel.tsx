"use client";

import { useId, useState } from "react";
import { decide, getDecisionOptions, holdEvidence } from "@/app/usuarios/moderacao/decision-actions";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Textarea } from "@/components/ui/textarea";
import { formatDayLabel } from "@/lib/conexao/requests-core";
import { type ReportCategory, REPORT_CATEGORIES } from "@/lib/conexao/reporting-core";
import {
  APPEAL_STATUS_LABEL,
  DECISION_KINDS,
  DECISION_KIND_LABEL,
  type DecisionKind,
  type DecisionOptions,
  PRECAUTION_MAX_DAYS,
  RATIONALE_MAX,
  RATIONALE_MIN,
  availableKinds,
  categoryLabel,
  framing,
  rulesFor,
  moderatorActionCopy,
  validRationale,
} from "@/lib/conexao/sanctions-core";

/**
 * CI-03c-2b — decisão fundamentada a partir de um caso (5428). Mostra só o que o banco aceitaria agora (revisor
 * independente disponível, cautelar admissível), as regras do catálogo vigente, as decisões do caso e o histórico
 * agregado da pessoa afetada. Duas fundamentações (AUDIT-CORRECTION-01, A3): a INTERNA (completa, só moderação
 * autorizada) e a COMUNICADA (o que a pessoa afetada lê; o banco recusa identidades, identificadores e conteúdo
 * protegido). Categoria vinculada às denúncias do caso; fora delas, reenquadramento fundamentado (A1).
 * Nenhuma decisão é automática; o banco confere tudo de novo.
 */
export function ModerationDecisionPanel({ caseId }: { caseId: string }) {
  const [options, setOptions] = useState<DecisionOptions | null>(null);
  const [kind, setKind] = useState<DecisionKind>("WARNING");
  const [category, setCategory] = useState<ReportCategory | "">("");
  const [rule, setRule] = useState("");
  const [rationale, setRationale] = useState("");
  const [publicRationale, setPublicRationale] = useState("");
  const [reclassification, setReclassification] = useState("");
  const [days, setDays] = useState(3);
  const [key, setKey] = useState(() => crypto.randomUUID());
  const [hold, setHold] = useState("");
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const ids = { kind: useId(), category: useId(), rule: useId(), rationale: useId(), publicRationale: useId(), reclass: useId(), days: useId(), hold: useId() };

  async function load() {
    setBusy(true);
    setMessage(null);
    try {
      const r = await getDecisionOptions(caseId);
      if (r.kind === "ok") {
        setOptions(r.options);
        if (!category && r.options.categories[0]) setCategory(r.options.categories[0]);
      } else setMessage(moderatorActionCopy(r.status));
    } catch {
      setMessage(moderatorActionCopy("FAILED"));
    }
    setBusy(false);
  }

  async function submit() {
    if (busy || !options || !category || !rule || !validRationale(rationale) || !validRationale(publicRationale)) return;
    const f = framing(options, kind, category, rule);
    if (!f.ok || (f.needsReclassification && !validRationale(reclassification))) return;
    setBusy(true);
    let status = "FAILED";
    try {
      status = await decide(caseId, kind, category, rule, rationale, publicRationale, f.needsReclassification ? reclassification : null,
                            kind === "PRECAUTION" ? days : null, key);
    } catch {
      status = "FAILED";
    }
    setMessage(moderatorActionCopy(status));
    if (status === "DECIDED") {
      setRationale("");
      setPublicRationale("");
      setReclassification("");
      setKey(crypto.randomUUID());
    }
    setBusy(false);
    void load();
  }

  async function submitHold() {
    if (busy || !validRationale(hold)) return;
    setBusy(true);
    let status = "FAILED";
    try {
      status = await holdEvidence(caseId, "SAFETY_INVESTIGATION", hold, 30);
    } catch {
      status = "FAILED";
    }
    setMessage(moderatorActionCopy(status));
    if (status === "HELD") setHold("");
    setBusy(false);
  }

  if (!options) {
    return (
      <div className="space-y-2 border-t border-border pt-4">
        <p className="text-sm font-medium">Decisão</p>
        <Button type="button" size="sm" variant="outline" disabled={busy} onClick={() => void load()}>
          Ver medidas disponíveis
        </Button>
        {message ? <p role="status" className="text-sm text-muted-foreground">{message}</p> : null}
      </div>
    );
  }

  const blocks = availableKinds(options);
  const frame = framing(options, kind, category, rule);
  const blockedWhy = blocks[kind] ?? (rule && category ? frame.problem : null);
  const history = Object.entries(options.history).filter(([, n]) => (n ?? 0) > 0);

  return (
    <div className="space-y-4 border-t border-border pt-4 text-sm">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <p className="font-medium">Decisão</p>
        <p className="text-xs text-muted-foreground">
          Revisor independente: {options.reviewerAvailable ? "disponível" : "indisponível"}
          {options.subjectRestricted ? " · a pessoa já está sob restrição" : ""}
        </p>
      </div>

      {options.decisions.length > 0 ? (
        <ul className="space-y-1" aria-label="Decisões deste caso">
          {options.decisions.map((d) => (
            <li key={d.decisionId} className="text-muted-foreground">
              {DECISION_KIND_LABEL[d.effectiveKind]} · {formatDayLabel(d.decidedAt)}
              {d.annulled ? " · anulada" : d.inEffect ? (d.endsAt ? ` · em vigor até ${formatDayLabel(d.endsAt)}` : " · em vigor") : ""}
              {d.appealStatus ? ` · revisão: ${APPEAL_STATUS_LABEL[d.appealStatus]}` : ""}
              {d.mine ? " · sua decisão" : ""}
            </li>
          ))}
        </ul>
      ) : null}
      <p className="text-xs text-muted-foreground">
        Histórico da pessoa (24 meses, outros casos, sem cautelares nem anuladas):{" "}
        {history.length === 0 ? "nenhuma decisão" : history.map(([k, n]) => `${DECISION_KIND_LABEL[k as DecisionKind]}: ${n}`).join(" · ")}.
        Considere com proporcionalidade; nada é aplicado automaticamente.
      </p>

      {options.canDecide ? (
        <fieldset className="space-y-3 rounded-md border border-border p-3" disabled={busy}>
          <legend className="px-1 text-xs text-muted-foreground">Nova decisão</legend>
          <div className="grid gap-3 sm:grid-cols-3">
            <div>
              <label htmlFor={ids.kind} className="mb-1 block text-xs font-medium">Medida</label>
              <select id={ids.kind} className="w-full rounded-md border border-border bg-surface px-2 py-1.5" value={kind}
                onChange={(e) => setKind(e.target.value as DecisionKind)}>
                {DECISION_KINDS.map((k) => (
                  <option key={k} value={k}>{DECISION_KIND_LABEL[k]}{blocks[k] ? " (indisponível)" : ""}</option>
                ))}
              </select>
            </div>
            <div>
              <label htmlFor={ids.category} className="mb-1 block text-xs font-medium">Categoria</label>
              <select id={ids.category} className="w-full rounded-md border border-border bg-surface px-2 py-1.5" value={category}
                onChange={(e) => { setCategory(e.target.value as ReportCategory); setRule(""); }}>
                <option value="" disabled>Escolha</option>
                {REPORT_CATEGORIES.map((c) => (
                  <option key={c} value={c}>{categoryLabel(c)}{options.categories.includes(c) ? " (relatada)" : " (exige reenquadramento)"}</option>
                ))}
              </select>
            </div>
            <div>
              <label htmlFor={ids.rule} className="mb-1 block text-xs font-medium">Regra violada</label>
              <select id={ids.rule} className="w-full rounded-md border border-border bg-surface px-2 py-1.5" value={rule}
                onChange={(e) => setRule(e.target.value)}>
                <option value="" disabled>Escolha</option>
                {rulesFor(options.rules, category).map((r) => <option key={r.code} value={r.code}>{r.termsRef} — {r.title}</option>)}
              </select>
            </div>
          </div>
          {kind === "PRECAUTION" ? (
            <div className="max-w-[12rem]">
              <label htmlFor={ids.days} className="mb-1 block text-xs font-medium">Duração (dias, até {PRECAUTION_MAX_DAYS})</label>
              <Input id={ids.days} type="number" min={1} max={PRECAUTION_MAX_DAYS} value={days}
                onChange={(e) => setDays(Math.max(1, Math.min(PRECAUTION_MAX_DAYS, Number(e.target.value) || 1)))} />
            </div>
          ) : null}
          {frame.needsReclassification ? (
            <div>
              <label htmlFor={ids.reclass} className="mb-1 block text-xs font-medium">
                Reenquadramento ({RATIONALE_MIN} a {RATIONALE_MAX} caracteres) — por que a categoria difere das denúncias; exige evidência consultada por você
              </label>
              <Textarea id={ids.reclass} rows={2} maxLength={RATIONALE_MAX} value={reclassification} onChange={(e) => setReclassification(e.target.value)} />
            </div>
          ) : null}
          <div>
            <label htmlFor={ids.rationale} className="mb-1 block text-xs font-medium">
              Fundamentação interna ({RATIONALE_MIN} a {RATIONALE_MAX} caracteres) — completa; só moderação e revisão autorizadas leem
            </label>
            <Textarea id={ids.rationale} rows={4} maxLength={RATIONALE_MAX} value={rationale} onChange={(e) => setRationale(e.target.value)} />
          </div>
          <div>
            <label htmlFor={ids.publicRationale} className="mb-1 block text-xs font-medium">
              Fundamentação comunicada ({RATIONALE_MIN} a {RATIONALE_MAX} caracteres) — o que a pessoa afetada lê; o sistema recusa nomes, apelidos, ids, contatos e trechos de mensagens ou relatos
            </label>
            <Textarea id={ids.publicRationale} rows={3} maxLength={RATIONALE_MAX} value={publicRationale} onChange={(e) => setPublicRationale(e.target.value)} />
          </div>
          {blockedWhy ? <p role="status" className="text-xs text-warning">{blockedWhy}</p> : null}
          <Button type="button" size="sm"
            disabled={busy || !!blockedWhy || !category || !rule || !validRationale(rationale) || !validRationale(publicRationale)
                      || (frame.needsReclassification && !validRationale(reclassification))}
            onClick={() => void submit()}>
            Registrar decisão
          </Button>
        </fieldset>
      ) : (
        <p className="text-xs text-muted-foreground">
          {options.caseStatus === "CLOSED" ? "Caso encerrado." : "Inicie a apuração do caso para registrar uma decisão."}
        </p>
      )}

      <div className="space-y-2">
        <label htmlFor={ids.hold} className="block text-xs font-medium">
          Preservação excepcional de evidências (30 dias, reavaliável; registrada)
        </label>
        <Textarea id={ids.hold} rows={2} maxLength={RATIONALE_MAX} value={hold} onChange={(e) => setHold(e.target.value)}
          placeholder="Finalidade e justificativa da preservação" />
        <Button type="button" size="sm" variant="outline" disabled={busy || !validRationale(hold)} onClick={() => void submitHold()}>
          Preservar evidências
        </Button>
      </div>
      {message ? <p role="status" className="text-sm text-muted-foreground">{message}</p> : null}
    </div>
  );
}
