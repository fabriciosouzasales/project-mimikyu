"use client";

import { useState } from "react";
import {
  addNote,
  closeCase,
  getCase,
  getEvidence,
  listCases,
  readIndicators,
  revealReporter,
  setPriority,
  startReview,
} from "@/app/usuarios/moderacao/actions";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Textarea } from "@/components/ui/textarea";
import { ModerationDecisionPanel } from "@/components/usuarios/moderation-decision-panel";
import { formatDayLabel } from "@/lib/conexao/requests-core";
import {
  CASE_STATUS_LABEL,
  CATEGORY_LABEL,
  type CaseRow,
  type Priority,
  PRIORITY_LABEL,
  isReportCategory,
  moderationStatusCopy,
  validJustification,
} from "@/lib/conexao/reporting-core";

type Detail = Record<string, unknown>;
type Evidence = { reportId: string; data: Detail };

/**
 * CI-03c-2a — fila mínima de moderação da Rede (área administrativa, papel network_moderator).
 * A fila mostra só metadados. Abrir o caso, ver evidências e identificar um denunciante exigem justificativa — o banco
 * registra cada consulta antes de devolver o conteúdo. Decisões fundamentadas (CI-03c-2b) ficam no painel de decisão do
 * caso; "encerrar sem ação" continua disponível e levanta a medida cautelar vigente do caso.
 */
export function ModerationQueue({ initial, canIdentify }: { initial: CaseRow[]; canIdentify: boolean }) {
  const [tab, setTab] = useState<"ACTIVE" | "CLOSED">("ACTIVE");
  const [cases, setCases] = useState<CaseRow[]>(initial);
  const [selected, setSelected] = useState<string | null>(null);
  const [justification, setJustification] = useState("");
  const [detail, setDetail] = useState<Detail | null>(null);
  const [evidence, setEvidence] = useState<Evidence | null>(null);
  const [identity, setIdentity] = useState<Detail | null>(null);
  const [note, setNote] = useState("");
  const [priority, setPriorityValue] = useState<Priority>("HIGH");
  const [message, setMessage] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [indicators, setIndicators] = useState<Detail | null>(null);

  const okJustification = validJustification(justification);

  async function refresh(next: "ACTIVE" | "CLOSED" = tab) {
    const r = await listCases(next);
    if (r.kind === "list") setCases(r.cases);
  }

  async function run<T extends { ok: boolean; status?: string; data?: Detail }>(fn: () => Promise<T>, onOk: (d: Detail) => void) {
    if (busy) return;
    setBusy(true);
    setMessage(null);
    try {
      const r = await fn();
      if (r.ok && r.data) onOk(r.data);
      else setMessage(moderationStatusCopy(r.status) ?? "Não foi possível concluir agora.");
    } catch {
      setMessage("Não foi possível concluir agora.");
    }
    setBusy(false);
  }

  function select(caseId: string) {
    setSelected(caseId);
    setDetail(null);
    setEvidence(null);
    setIdentity(null);
    setMessage(null);
  }

  const reports = (detail?.reports as Detail[] | undefined) ?? [];
  const caseInfo = (detail?.case as Detail | undefined) ?? null;
  const notes = (detail?.notes as Detail[] | undefined) ?? [];

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center gap-2">
        {(["ACTIVE", "CLOSED"] as const).map((t) => (
          <Button key={t} type="button" size="sm" variant={tab === t ? "default" : "outline"} onClick={() => { setTab(t); select(""); void refresh(t); }}>
            {t === "ACTIVE" ? "Em andamento" : "Encerrados"}
          </Button>
        ))}
        <Button type="button" size="sm" variant="ghost" onClick={() => void run(readIndicators, setIndicators)}>
          Indicadores
        </Button>
      </div>

      {indicators ? (
        <dl className="grid grid-cols-2 gap-2 rounded-md border border-border p-3 text-sm sm:grid-cols-4">
          <div><dt className="text-muted-foreground">Denúncias (30 dias)</dt><dd>{String(indicators.reports_30d ?? 0)}</dd></div>
          <div><dt className="text-muted-foreground">Em apuração</dt><dd>{String(indicators.in_review ?? 0)}</dd></div>
          <div><dt className="text-muted-foreground">Aberto mais antigo (h)</dt><dd>{String(indicators.oldest_open_hours ?? "—")}</dd></div>
          <div><dt className="text-muted-foreground">Consultas excepcionais (30 dias)</dt><dd>{String(indicators.exceptional_accesses_30d ?? 0)}</dd></div>
        </dl>
      ) : null}

      {cases.length === 0 ? (
        <p className="text-sm text-muted-foreground">Nenhum caso nesta lista.</p>
      ) : (
        <ul className="divide-y divide-border rounded-md border border-border" aria-label="Casos">
          {cases.map((c) => (
            <li key={c.caseId} className="flex flex-wrap items-center justify-between gap-2 px-3 py-2 text-sm">
              <div className="min-w-0">
                <p className="font-medium">
                  {PRIORITY_LABEL[c.priority]} · {CASE_STATUS_LABEL[c.status]}
                </p>
                <p className="text-xs text-muted-foreground">
                  {c.categories.map((k) => CATEGORY_LABEL[k]).join(" · ")} — {c.reports} denúncia(s), {c.independentReporters} denunciante(s) · última em{" "}
                  {formatDayLabel(c.lastReportAt)}
                </p>
              </div>
              <Button type="button" size="sm" variant={selected === c.caseId ? "default" : "outline"} onClick={() => select(c.caseId)}>
                Selecionar
              </Button>
            </li>
          ))}
        </ul>
      )}

      {selected ? (
        <section className="space-y-4 rounded-md border border-border p-4" aria-label="Caso selecionado">
          <div>
            <label htmlFor="mod-justificativa" className="mb-1 block text-sm font-medium">
              Justificativa (registrada a cada consulta ou ação)
            </label>
            <Input id="mod-justificativa" value={justification} onChange={(e) => setJustification(e.target.value)} maxLength={500} />
          </div>
          <div className="flex flex-wrap gap-2">
            <Button type="button" size="sm" disabled={busy || !okJustification} onClick={() => void run(() => getCase(selected, justification), setDetail)}>
              Abrir caso
            </Button>
            <Button type="button" size="sm" variant="outline" disabled={busy || !okJustification}
              onClick={() => void run(() => startReview(selected, justification), () => { void refresh(); void run(() => getCase(selected, justification), setDetail); })}>
              Iniciar apuração
            </Button>
            <select aria-label="Prioridade" className="rounded-md border border-border bg-surface px-2 text-sm" value={priority}
              onChange={(e) => setPriorityValue(e.target.value as Priority)}>
              {(["CRITICAL", "HIGH", "NORMAL"] as const).map((p) => <option key={p} value={p}>{PRIORITY_LABEL[p]}</option>)}
            </select>
            <Button type="button" size="sm" variant="outline" disabled={busy || !okJustification}
              onClick={() => void run(() => setPriority(selected, priority, justification), () => void refresh())}>
              Alterar prioridade
            </Button>
            <Button type="button" size="sm" variant="ghost" disabled={busy || !okJustification}
              onClick={() => void run(() => closeCase(selected, justification), () => { setDetail(null); select(""); void refresh(); })}>
              Encerrar sem ação
            </Button>
          </div>
          {message ? <p role="status" className="text-sm text-muted-foreground">{message}</p> : null}

          {caseInfo ? (
            <div className="space-y-3 text-sm">
              <p>
                Denunciado: <strong>{String(caseInfo.reported_nickname ?? "—")}</strong>
                {caseInfo.reported_account_active === false ? " (conta excluída)" : ""} · {CASE_STATUS_LABEL[String(caseInfo.status) as keyof typeof CASE_STATUS_LABEL] ?? ""}
              </p>
              <ul className="divide-y divide-border" aria-label="Denúncias do caso">
                {reports.map((r) => {
                  const id = String(r.report_id);
                  const cat = isReportCategory(r.category) ? CATEGORY_LABEL[r.category] : "";
                  return (
                    <li key={id} className="space-y-1 py-2">
                      <p>
                        <strong>{String(r.reporter_alias)}</strong> · {cat} · {r.target === "MESSAGE" ? "mensagem" : "colecionador"} · {formatDayLabel(String(r.created_at))}
                      </p>
                      {r.details ? <p className="text-muted-foreground">“{String(r.details)}”</p> : null}
                      <div className="flex flex-wrap gap-2">
                        <Button type="button" size="sm" variant="outline" disabled={busy || !okJustification}
                          onClick={() => void run(() => getEvidence(selected, id, justification), (d) => setEvidence({ reportId: id, data: d }))}>
                          Ver evidência
                        </Button>
                        {canIdentify ? (
                          <Button type="button" size="sm" variant="ghost" disabled={busy || !okJustification}
                            onClick={() => void run(() => revealReporter(selected, id, justification), setIdentity)}>
                            Identificar denunciante (excepcional)
                          </Button>
                        ) : null}
                      </div>
                      {evidence?.reportId === id ? (
                        <ol className="mt-2 space-y-1 rounded-md bg-surface-muted p-2">
                          {((evidence.data.messages as Detail[] | undefined) ?? []).map((m) => (
                            <li key={String(m.position)} className={Number(m.position) === 0 ? "font-medium" : undefined}>
                              <span className="text-xs text-muted-foreground">{m.author === "REPORTER" ? "Denunciante" : "Denunciado"}:</span> {String(m.body)}
                            </li>
                          ))}
                          {((evidence.data.messages as Detail[] | undefined) ?? []).length === 0 ? (
                            <li className="text-muted-foreground">Denúncia de colecionador: só metadados do contexto.</li>
                          ) : null}
                        </ol>
                      ) : null}
                    </li>
                  );
                })}
              </ul>
              {identity ? (
                <p role="status" className="rounded-md border border-border p-2">
                  Denunciante: {String(identity.reporter_nickname ?? "conta excluída")} · denúncias nos últimos 90 dias: {String(identity.reports_last_90_days ?? 0)}
                </p>
              ) : null}
              <div>
                <p className="mb-1 font-medium">Anotações</p>
                <ul className="mb-2 space-y-1 text-muted-foreground">
                  {notes.map((n, i) => <li key={i}>{formatDayLabel(String(n.created_at))}: {String(n.note)}</li>)}
                </ul>
                <Textarea value={note} onChange={(e) => setNote(e.target.value)} maxLength={2000} rows={2} aria-label="Nova anotação" />
                <Button type="button" size="sm" variant="outline" className="mt-2" disabled={busy || note.trim().length === 0}
                  onClick={() => void run(() => addNote(selected, note), () => { setNote(""); if (okJustification) void run(() => getCase(selected, justification), setDetail); })}>
                  Registrar anotação
                </Button>
              </div>
              {/* CI-03c-2b: decisão fundamentada a partir do caso (o banco confere papel, revisor independente e conflito). */}
              <ModerationDecisionPanel key={selected} caseId={selected} />
            </div>
          ) : null}
        </section>
      ) : null}
    </div>
  );
}
