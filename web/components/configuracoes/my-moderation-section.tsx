"use client";

import { useCallback, useEffect, useId, useState } from "react";
import { fileAppeal, markNoticesRead, readMyDecisions, requestReturn } from "@/app/conexao-inteligente/decisoes/actions";
import { SettingsCard } from "@/components/configuracoes/settings-card";
import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Dialog, DialogBody, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Textarea } from "@/components/ui/textarea";
import { formatDayLabel } from "@/lib/conexao/requests-core";
import {
  APPEAL_STATUS_LABEL,
  DECISION_KIND_EFFECT,
  DECISION_KIND_LABEL,
  DECISION_STATE_LABEL,
  type MyDecision,
  RETURN_STATUS_LABEL,
  SCOPE_NOTE,
  STATEMENT_MAX,
  STATEMENT_MIN,
  appealOpen,
  categoryLabel,
  memberActionCopy,
  returnOpen,
  validStatement,
} from "@/lib/conexao/sanctions-core";

type View = { kind: "loading" } | { kind: "list"; unread: number; decisions: MyDecision[] } | { kind: "issue"; text: string };
type Ask = { decision: MyDecision; mode: "appeal" | "return" } | null;

/**
 * CI-03c-2b — Configurações → Rede → Decisões da moderação. Disponível em qualquer estado de participação (A2): a
 * pessoa vê a medida, a regra (código e versão), a fundamentação, a vigência e o caminho de revisão; pede revisão (uma
 * por decisão, até 15 dias) e, depois de encerramento, o retorno (a partir de 12 meses). Sem denunciante, moderador,
 * caso ou evidências. Sem decisões, a seção não aparece.
 */
export function MyModerationSection() {
  const [view, setView] = useState<View>({ kind: "loading" });
  const [ask, setAsk] = useState<Ask>(null);
  const [text, setText] = useState("");
  const [pending, setPending] = useState(false);
  const [feedback, setFeedback] = useState<{ tone: "info" | "warning"; text: string } | null>(null);
  const textId = useId();

  const load = useCallback(async () => {
    try {
      const r = await readMyDecisions();
      if (r.kind === "list") setView({ kind: "list", unread: r.unread, decisions: r.decisions });
      else setView({ kind: "issue", text: r.issue === "NOT_DEPLOYED" ? "" : "Não foi possível carregar as decisões da moderação agora." });
    } catch {
      setView({ kind: "issue", text: "Não foi possível carregar as decisões da moderação agora." });
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  // Abrir a seção com avisos não lidos marca-os como lidos (o conteúdo fica visível aqui).
  useEffect(() => {
    if (view.kind === "list" && view.unread > 0) void markNoticesRead().catch(() => undefined);
  }, [view]);

  if (view.kind === "loading") return null;
  if (view.kind === "issue") return view.text ? <Alert variant="warning">{view.text}</Alert> : null;
  if (view.decisions.length === 0) return null;

  async function submit() {
    if (!ask || pending || !validStatement(text)) return;
    setPending(true);
    let status = "FAILED";
    try {
      status = ask.mode === "appeal" ? await fileAppeal(ask.decision.decisionId, text) : await requestReturn(ask.decision.decisionId, text);
    } catch {
      status = "FAILED";
    }
    setPending(false);
    setFeedback(memberActionCopy(status));
    setAsk(null);
    setText("");
    void load();
  }

  return (
    <SettingsCard
      id="decisoes-da-moderacao"
      title="Decisões da moderação"
      description={`Medidas da moderação sobre a sua participação na Rede, com a regra, a fundamentação e como pedir revisão. ${SCOPE_NOTE}`}
      badge={view.unread > 0 ? <span className="rounded-full border border-warning/40 px-2 py-0.5 text-xs text-warning">{view.unread} novo(s)</span> : undefined}
    >
      {feedback ? (
        <Alert variant={feedback.tone === "warning" ? "warning" : "default"} className="mb-3">
          {feedback.text}
        </Alert>
      ) : null}
      <ul className="divide-y divide-border" aria-label="Decisões da moderação">
        {view.decisions.map((d) => (
          <li key={d.decisionId} className="space-y-2 py-4">
            <div className="flex flex-wrap items-baseline justify-between gap-2">
              <p className="text-sm font-medium text-foreground">
                {DECISION_KIND_LABEL[d.effectiveKind]}
                {d.effectiveKind !== d.kind ? <span className="text-muted-foreground"> (reduzida de {DECISION_KIND_LABEL[d.kind].toLowerCase()})</span> : null}
              </p>
              <span className="rounded-full border border-border px-2 py-0.5 text-xs text-muted-foreground">{DECISION_STATE_LABEL[d.state]}</span>
            </div>
            <p className="text-xs text-muted-foreground">
              {categoryLabel(d.category)} · decidida em {formatDayLabel(d.decidedAt)}
              {d.state === "IN_EFFECT" ? (d.endsAt ? ` · em vigor até ${formatDayLabel(d.endsAt)}` : " · sem data de término") : ""}
            </p>
            {d.rule ? (
              <p className="text-sm">
                Regra: <strong>{d.rule.title}</strong> <span className="text-xs text-muted-foreground">(Termos da Rede {d.rule.termsRef}, versão {d.rule.version})</span>
              </p>
            ) : null}
            <p className="text-sm text-muted-foreground">{DECISION_KIND_EFFECT[d.effectiveKind]}</p>
            <p className="rounded-md bg-surface-muted p-2 text-sm">
              <span className="block text-xs text-muted-foreground">Fundamentação</span>
              {d.rationale}
            </p>
            {d.appeal ? (
              <p className="text-sm">
                Pedido de revisão: <strong>{APPEAL_STATUS_LABEL[d.appeal.status]}</strong>
                {d.appeal.reviewRationale ? <span className="block text-muted-foreground">{d.appeal.reviewRationale}</span> : null}
              </p>
            ) : appealOpen(d) ? (
              <div className="flex flex-wrap items-center gap-2">
                <Button type="button" size="sm" variant="outline" onClick={() => { setAsk({ decision: d, mode: "appeal" }); setText(""); setFeedback(null); }}>
                  Pedir revisão
                </Button>
                <span className="text-xs text-muted-foreground">até {formatDayLabel(d.appealDeadline)} · a medida continua valendo durante a análise</span>
              </div>
            ) : null}
            {d.returnRequest ? (
              <p className="text-sm">
                Pedido de retorno: <strong>{RETURN_STATUS_LABEL[d.returnRequest.status]}</strong>
                {d.returnRequest.reviewRationale ? <span className="block text-muted-foreground">{d.returnRequest.reviewRationale}</span> : null}
              </p>
            ) : null}
            {d.returnAvailableFrom && d.returnRequest?.status !== "PENDING" ? (
              returnOpen(d) ? (
                <Button type="button" size="sm" variant="outline" onClick={() => { setAsk({ decision: d, mode: "return" }); setText(""); setFeedback(null); }}>
                  Pedir retorno à Rede
                </Button>
              ) : (
                <p className="text-xs text-muted-foreground">Você poderá pedir o retorno a partir de {formatDayLabel(d.returnAvailableFrom)}.</p>
              )
            ) : null}
          </li>
        ))}
      </ul>

      <Dialog open={ask !== null} onOpenChange={(o) => { if (!o) setAsk(null); }}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>{ask?.mode === "return" ? "Pedir retorno à Rede" : "Pedir revisão"}</DialogTitle>
            <DialogDescription>
              {ask?.mode === "return"
                ? "Explique por que pode voltar. A análise é individual; se aceita, você volta como participante novo: conexões, solicitações e conversas anteriores não são restauradas."
                : "Explique por que a decisão deveria ser revista. Outra pessoa da moderação analisa, e é possível um pedido por decisão."}
            </DialogDescription>
          </DialogHeader>
          <DialogBody>
            <label htmlFor={textId} className="mb-1 block text-sm font-medium">
              Seu pedido ({STATEMENT_MIN} a {STATEMENT_MAX} caracteres)
            </label>
            <Textarea id={textId} value={text} onChange={(e) => setText(e.target.value)} maxLength={STATEMENT_MAX} rows={5} />
            <p className="mt-1 text-xs text-muted-foreground">{text.trim().length}/{STATEMENT_MAX}</p>
          </DialogBody>
          <DialogFooter>
            <Button type="button" variant="ghost" onClick={() => setAsk(null)}>
              Cancelar
            </Button>
            <Button type="button" disabled={pending || !validStatement(text)} onClick={() => void submit()}>
              {pending ? "Enviando…" : "Enviar pedido"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </SettingsCard>
  );
}
