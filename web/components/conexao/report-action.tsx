"use client";

import { useId, useState } from "react";
import { Flag } from "lucide-react";
import { reportCollector, reportMessage } from "@/app/conexao-inteligente/denuncias/actions";
import { Button } from "@/components/ui/button";
import { Dialog, DialogBody, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Textarea } from "@/components/ui/textarea";
import type { BlockContext } from "@/lib/conexao/blocking-core";
import {
  CATEGORY_LABEL,
  REPORT_CATEGORIES,
  REPORT_DETAILS_MAX,
  REPORT_NOTICE,
  type ReportCategory,
  type ReportResult,
  reportResultCopy,
} from "@/lib/conexao/reporting-core";
import { BlockCollectorAction } from "./block-collector-action";
import tradeStyles from "./opportunities.module.css";

type Target =
  | { kind: "collector"; context: BlockContext; reference: string }
  | { kind: "message"; connectionId: string; messageId: string };

/**
 * CI-03c-2a — "Denunciar" (colecionador ou mensagem recebida). Categoria obrigatória, descrição opcional (até 500),
 * aviso sobre a evidência e o sigilo do denunciante. Denunciar e bloquear são independentes: depois do envio, o diálogo
 * oferece bloquear (ação separada, com a própria confirmação). A chave nasce ao abrir: repetir não duplica.
 */
export function ReportAction({ target, nickname, compact = false }: { target: Target; nickname: string | null; compact?: boolean }) {
  const [open, setOpen] = useState(false);
  const [key, setKey] = useState<string | null>(null);
  const [category, setCategory] = useState<ReportCategory | null>(null);
  const [details, setDetails] = useState("");
  const [pending, setPending] = useState(false);
  const [result, setResult] = useState<ReportResult | null>(null);
  const groupId = useId();
  const detailsId = useId();
  const who = nickname ?? "este colecionador";
  const isMessage = target.kind === "message";

  function openDialog() {
    setKey(crypto.randomUUID());
    setCategory(null);
    setDetails("");
    setResult(null);
    setOpen(true);
  }

  async function submit() {
    if (pending || !key || !category) return;
    setPending(true);
    let r: ReportResult;
    try {
      r = target.kind === "message"
        ? await reportMessage(target.connectionId, target.messageId, category, details || null, key)
        : await reportCollector(target.context, target.reference, category, details || null, key);
    } catch {
      r = { status: "FAILED", reportId: null };
    }
    setPending(false);
    setResult(r);
  }

  const done = result?.status === "RECEIVED";
  const feedback = result ? reportResultCopy(result) : null;
  const blockContext: { context: BlockContext; reference: string } | null =
    target.kind === "collector" ? { context: target.context, reference: target.reference } : { context: "CONNECTION", reference: target.connectionId };

  return (
    <>
      <Button
        type="button"
        variant="ghost"
        size="sm"
        onClick={openDialog}
        aria-haspopup="dialog"
        aria-label={isMessage ? "Denunciar esta mensagem" : undefined}
      >
        <Flag className={compact || isMessage ? "h-3.5 w-3.5" : "mr-1.5 h-4 w-4"} aria-hidden="true" />
        {isMessage ? null : compact ? "Denunciar" : "Denunciar colecionador"}
      </Button>
      <Dialog open={open} onOpenChange={(next) => (!pending ? setOpen(next) : undefined)}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>{done ? "Denúncia recebida" : isMessage ? "Denunciar mensagem" : `Denunciar ${who}`}</DialogTitle>
            <DialogDescription>{done ? (feedback?.text ?? "") : "Escolha o motivo. A descrição é opcional."}</DialogDescription>
          </DialogHeader>
          <DialogBody>
            {done ? (
              <div className="space-y-2 text-sm text-muted-foreground">
                <p>Se quiser também deixar de interagir com {who}, você pode bloquear agora. Bloquear é independente da denúncia.</p>
                <BlockCollectorAction context={blockContext.context} reference={blockContext.reference} nickname={nickname} />
              </div>
            ) : (
              <div className="space-y-4">
                <fieldset>
                  <legend id={groupId} className="mb-2 text-sm font-medium text-foreground">
                    Motivo
                  </legend>
                  <div className="space-y-1.5" role="radiogroup" aria-labelledby={groupId}>
                    {REPORT_CATEGORIES.map((c) => (
                      <label key={c} className="flex cursor-pointer items-start gap-2 text-sm">
                        <input type="radio" name={groupId} value={c} checked={category === c} onChange={() => setCategory(c)} className="mt-1" />
                        <span>{CATEGORY_LABEL[c]}</span>
                      </label>
                    ))}
                  </div>
                </fieldset>
                <div>
                  <label htmlFor={detailsId} className="mb-1 block text-sm font-medium text-foreground">
                    Descrição (opcional)
                  </label>
                  <Textarea
                    id={detailsId}
                    value={details}
                    maxLength={REPORT_DETAILS_MAX}
                    rows={3}
                    onChange={(e) => setDetails(e.target.value)}
                    aria-describedby={`${detailsId}-count`}
                  />
                  <p id={`${detailsId}-count`} className="mt-1 text-xs text-muted-foreground">
                    {details.length}/{REPORT_DETAILS_MAX}
                  </p>
                </div>
                <ul className="list-disc space-y-1 pl-5 text-xs text-muted-foreground">
                  {REPORT_NOTICE.map((line) => (
                    <li key={line}>{line}</li>
                  ))}
                </ul>
                {feedback && !done ? (
                  <div className={tradeStyles.notice} data-tone={feedback.tone} role="status">
                    <div>
                      <p className={tradeStyles.noticeTitle}>{feedback.title}</p>
                      <p className={tradeStyles.noticeText}>{feedback.text}</p>
                    </div>
                  </div>
                ) : null}
              </div>
            )}
          </DialogBody>
          <DialogFooter>
            {done ? (
              <Button type="button" size="sm" onClick={() => setOpen(false)}>
                Fechar
              </Button>
            ) : (
              <>
                <Button type="button" variant="outline" size="sm" onClick={() => setOpen(false)} disabled={pending}>
                  Cancelar
                </Button>
                <Button type="button" size="sm" onClick={() => void submit()} disabled={pending || !category} aria-busy={pending || undefined}>
                  {pending ? "Enviando…" : "Enviar denúncia"}
                </Button>
              </>
            )}
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </>
  );
}
