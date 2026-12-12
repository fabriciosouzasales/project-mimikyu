"use client";

import { useEffect, useId, useState } from "react";
import { listReviews, reviewAppeal, reviewPrecaution, reviewReturn } from "@/app/usuarios/moderacao/decision-actions";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { formatDayLabel } from "@/lib/conexao/requests-core";
import {
  DECISION_KIND_LABEL,
  type DecisionKind,
  REDUCIBLE_TO,
  type ReduceTo,
  type ReviewItem,
  RATIONALE_MAX,
  RATIONALE_MIN,
  categoryLabel,
  moderatorActionCopy,
  validRationale,
} from "@/lib/conexao/sanctions-core";

const ORDER: DecisionKind[] = ["WARNING", "SUSPENSION_7", "SUSPENSION_30", "TERMINATION"];
const TYPE_LABEL: Record<ReviewItem["type"], string> = {
  APPEAL: "Pedido de revisão",
  PRECAUTION: "Reavaliação de medida cautelar",
  RETURN: "Pedido de retorno",
};

/**
 * CI-03c-2b — fila de revisão (só para quem tem a autorização de revisão). O banco só devolve o que a pessoa pode
 * rever: nunca as próprias decisões nem casos em que ela é parte. Sem identidades. Metas administrativas em dias úteis
 * (America/Sao_Paulo, sem fins de semana e feriados do calendário): cautelar 2, recurso 5, retorno 20 — sem efeito automático.
 */
export function ModerationReviews() {
  const [items, setItems] = useState<ReviewItem[] | null>(null);
  const [message, setMessage] = useState<string | null>(null);
  const [open, setOpen] = useState<string | null>(null);
  const [rationale, setRationale] = useState("");
  const [publicRationale, setPublicRationale] = useState("");
  const [reduceTo, setReduceTo] = useState<ReduceTo>("WARNING");
  const [busy, setBusy] = useState(false);
  const textId = useId();
  const publicId = useId();

  async function load() {
    try {
      const r = await listReviews();
      if (r.kind === "list") setItems(r.items);
      else setMessage(moderatorActionCopy(r.status));
    } catch {
      setMessage(moderatorActionCopy("FAILED"));
    }
  }

  useEffect(() => {
    void load();
  }, []);

  async function act(item: ReviewItem, outcome: string) {
    if (busy || !validRationale(rationale) || (item.type !== "PRECAUTION" && !validRationale(publicRationale))) return;
    setBusy(true);
    let status = "FAILED";
    try {
      if (item.type === "APPEAL" && item.appealId) {
        status = await reviewAppeal(item.appealId, outcome as "UPHOLD" | "REDUCE" | "ANNUL", outcome === "REDUCE" ? reduceTo : null, rationale, publicRationale);
      } else if (item.type === "PRECAUTION") {
        status = await reviewPrecaution(item.decisionId, outcome as "MAINTAIN" | "LIFT", rationale);
      } else if (item.type === "RETURN" && item.requestId) {
        status = await reviewReturn(item.requestId, outcome as "GRANT" | "DENY", rationale, publicRationale);
      }
    } catch {
      status = "FAILED";
    }
    setMessage(moderatorActionCopy(status));
    setRationale("");
    setPublicRationale("");
    setOpen(null);
    setBusy(false);
    void load();
  }

  return (
    <section className="space-y-3 rounded-md border border-border p-4" aria-label="Revisões pendentes">
      <div>
        <h2 className="text-base font-semibold">Revisões pendentes</h2>
        <p className="text-sm text-muted-foreground">
          Recursos, reavaliações de cautelares e pedidos de retorno que você pode rever: nunca decisões suas nem casos em que você é parte.
        </p>
      </div>
      {message ? <p role="status" className="text-sm text-muted-foreground">{message}</p> : null}
      {items === null ? (
        <p className="text-sm text-muted-foreground" aria-busy="true">Carregando…</p>
      ) : items.length === 0 ? (
        <p className="text-sm text-muted-foreground">Nada para rever agora.</p>
      ) : (
        <ul className="divide-y divide-border" aria-label="Itens de revisão">
          {items.map((it) => {
            const id = it.appealId ?? it.requestId ?? it.decisionId;
            const lighter = REDUCIBLE_TO.filter((k) => ORDER.indexOf(k) < ORDER.indexOf(it.kind));
            const outcomes: Array<[string, string]> =
              it.type === "APPEAL"
                ? [["UPHOLD", "Manter"], ...(it.kind !== "PRECAUTION" && lighter.length > 0 ? [["REDUCE", "Reduzir"] as [string, string]] : []), ["ANNUL", "Anular"]]
                : it.type === "PRECAUTION"
                  ? [["MAINTAIN", "Manter até o prazo"], ["LIFT", "Levantar agora"]]
                  : [["GRANT", "Conceder retorno"], ["DENY", "Negar"]];
            return (
              <li key={id} className="space-y-2 py-3 text-sm">
                <p className="font-medium">
                  {TYPE_LABEL[it.type]} · {DECISION_KIND_LABEL[it.kind]} · {categoryLabel(it.category)}
                </p>
                <p className="text-xs text-muted-foreground">
                  Decidida em {formatDayLabel(it.decidedAt)}
                  {it.endsAt ? ` · vigência até ${formatDayLabel(it.endsAt)}` : ""} · meta até {formatDayLabel(it.dueBy)}
                  {it.rule ? ` · ${it.rule.termsRef} ${it.rule.title} (v. ${it.rule.version})` : ""}
                </p>
                <p className="rounded-md bg-surface-muted p-2"><span className="block text-xs text-muted-foreground">Fundamentação interna da decisão</span>{it.rationale}</p>
                <p className="rounded-md bg-surface-muted p-2"><span className="block text-xs text-muted-foreground">Fundamentação comunicada à pessoa afetada</span>{it.publicRationale}</p>
                {it.reclassification ? (
                  <p className="rounded-md bg-surface-muted p-2"><span className="block text-xs text-muted-foreground">Reenquadramento</span>{it.reclassification}</p>
                ) : null}
                {it.statement ? (
                  <p className="rounded-md bg-surface-muted p-2"><span className="block text-xs text-muted-foreground">Pedido da pessoa afetada</span>{it.statement}</p>
                ) : null}
                {open === id ? (
                  <div className="space-y-2">
                    <label htmlFor={textId} className="block text-xs font-medium">
                      Fundamentação interna da revisão ({RATIONALE_MIN} a {RATIONALE_MAX} caracteres) — só moderação autorizada
                    </label>
                    <Textarea id={textId} rows={3} maxLength={RATIONALE_MAX} value={rationale} onChange={(e) => setRationale(e.target.value)} />
                    {it.type !== "PRECAUTION" ? (
                      <>
                        <label htmlFor={publicId} className="block text-xs font-medium">
                          Resultado comunicado ({RATIONALE_MIN} a {RATIONALE_MAX} caracteres) — o que a pessoa afetada lê; o sistema recusa identidades e trechos protegidos
                        </label>
                        <Textarea id={publicId} rows={2} maxLength={RATIONALE_MAX} value={publicRationale} onChange={(e) => setPublicRationale(e.target.value)} />
                      </>
                    ) : null}
                    {it.type === "APPEAL" && lighter.length > 0 && it.kind !== "PRECAUTION" ? (
                      <select aria-label="Reduzir para" className="rounded-md border border-border bg-surface px-2 py-1.5" value={reduceTo}
                        onChange={(e) => setReduceTo(e.target.value as ReduceTo)}>
                        {lighter.map((k) => <option key={k} value={k}>{DECISION_KIND_LABEL[k]}</option>)}
                      </select>
                    ) : null}
                    <div className="flex flex-wrap gap-2">
                      {outcomes.map(([o, label]) => (
                        <Button key={o} type="button" size="sm" variant={o === "ANNUL" || o === "LIFT" || o === "GRANT" ? "default" : "outline"}
                          disabled={busy || !validRationale(rationale) || (it.type !== "PRECAUTION" && !validRationale(publicRationale))}
                          onClick={() => void act(it, o)}>
                          {label}
                        </Button>
                      ))}
                      <Button type="button" size="sm" variant="ghost" onClick={() => setOpen(null)}>Cancelar</Button>
                    </div>
                  </div>
                ) : (
                  <Button type="button" size="sm" variant="outline" onClick={() => { setOpen(id); setRationale(""); setPublicRationale(""); setReduceTo(lighter[0] ?? "WARNING"); }}>
                    Rever
                  </Button>
                )}
              </li>
            );
          })}
        </ul>
      )}
    </section>
  );
}
