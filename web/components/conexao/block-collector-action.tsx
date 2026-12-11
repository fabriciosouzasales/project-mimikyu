"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Ban } from "lucide-react";
import { blockCollector } from "@/app/conexao-inteligente/bloqueios/actions";
import { Button } from "@/components/ui/button";
import { Dialog, DialogBody, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { type BlockContext, type BlockResult, blockConfirmCopy, blockResultCopy } from "@/lib/conexao/blocking-core";
import tradeStyles from "./opportunities.module.css";

/**
 * CI-03c-1 — "Bloquear colecionador" (conversa, conexões, solicitações e, com a descoberta aberta, oportunidades).
 * Confirmação em diálogo com os efeitos (interrompe interações, encerra solicitações e conexão, sem aviso ao outro,
 * desbloquear não restaura). A chave de idempotência nasce ao abrir o diálogo: repetir a confirmação não duplica.
 * Nenhum id de usuário: só a referência que a tela já tem.
 */
export function BlockCollectorAction({
  context,
  reference,
  nickname,
  onBlocked,
  compact = false,
}: {
  context: BlockContext;
  reference: string;
  nickname: string | null;
  onBlocked?: (r: BlockResult) => void;
  compact?: boolean;
}) {
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [key, setKey] = useState<string | null>(null);
  const [pending, setPending] = useState(false);
  const [result, setResult] = useState<BlockResult | null>(null);
  const copy = blockConfirmCopy(nickname);

  function openDialog() {
    setKey(crypto.randomUUID());
    setResult(null);
    setOpen(true);
  }

  async function confirm() {
    if (pending || !key) return;
    setPending(true);
    let r: BlockResult;
    try {
      r = await blockCollector(context, reference, key);
    } catch {
      r = { status: "FAILED", blockId: null };
    }
    setPending(false);
    setResult(r);
    if (r.status === "BLOCKED") {
      onBlocked?.(r);
      router.refresh();
    }
  }

  const done = result?.status === "BLOCKED";
  const feedback = result ? blockResultCopy(result) : null;

  return (
    <>
      <Button type="button" variant="ghost" size="sm" onClick={openDialog} aria-haspopup="dialog">
        <Ban className="mr-1.5 h-4 w-4" aria-hidden="true" />
        {compact ? "Bloquear" : "Bloquear colecionador"}
      </Button>
      <Dialog open={open} onOpenChange={(next) => (!pending ? setOpen(next) : undefined)}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>{done ? "Colecionador bloqueado" : copy.title}</DialogTitle>
            <DialogDescription className={done ? "sr-only" : undefined}>{copy.body[0]}</DialogDescription>
          </DialogHeader>
          <DialogBody>
            {done ? null : (
              <ul className="list-disc space-y-1.5 pl-5 text-sm text-muted-foreground">
                {copy.body.slice(1).map((line) => (
                  <li key={line}>{line}</li>
                ))}
              </ul>
            )}
            {feedback ? (
              <div className={tradeStyles.notice} data-tone={feedback.tone} role="status">
                <div>
                  <p className={tradeStyles.noticeTitle}>{feedback.title}</p>
                  <p className={tradeStyles.noticeText}>{feedback.text}</p>
                </div>
              </div>
            ) : null}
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
                <Button type="button" variant="destructive" size="sm" onClick={() => void confirm()} disabled={pending} aria-busy={pending || undefined}>
                  {pending ? "Bloqueando…" : "Bloquear"}
                </Button>
              </>
            )}
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </>
  );
}
