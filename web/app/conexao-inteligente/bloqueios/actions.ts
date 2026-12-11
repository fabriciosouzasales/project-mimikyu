"use server";

// CI-03c-1 — ações do bloqueio entre colecionadores (5426). Únicos pontos da aplicação que chamam as funções do bloqueio.
//
// - A autoridade é o banco: a 5426 resolve o outro colecionador a partir da referência, aplica as travas, os limites e
//   os efeitos. Aqui só se valida o formato e se lê a resposta de forma estrita.
// - Nenhum id de usuário entra ou sai. Logs sem identificadores (só a função, o tempo e o código).
// - Com a 5426 ainda não implantada (função ausente), o resultado é NOT_DEPLOYED — nada é simulado.

import {
  type BlockContext,
  type BlockResult,
  type BlockedListResult,
  type UnblockStatus,
  isBlockContext,
  parseBlock,
  parseBlockedList,
  parseUnblock,
} from "@/lib/conexao/blocking-core";
import { issueFromError } from "@/lib/conexao/conversations-core";
import { isUuid } from "@/lib/conexao/opportunities-core";
import { createClient } from "@/lib/supabase/server";

function logFailure(fn: string, startedAt: number, code: string | null) {
  console.error(JSON.stringify({ scope: "blocking", fn, ms: Date.now() - startedAt, code: code ?? "BAD_SHAPE" }));
}

/** Bloquear a partir da conexão/conversa, da solicitação ou da oportunidade. A chave nasce ao abrir a confirmação. */
export async function blockCollector(context: BlockContext, reference: string, blockKey: string): Promise<BlockResult> {
  if (!isBlockContext(context) || !isUuid(reference) || !isUuid(blockKey)) return { status: "NOT_FOUND", blockId: null };
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("block_my_collector", { p_context: context, p_ref: reference, p_block_key: blockKey });
  if (error) {
    logFailure("block_my_collector", startedAt, error.code ?? null);
    return { status: issueFromError(error), blockId: null };
  }
  const r = parseBlock(data);
  if (r.status === "UNEXPECTED") logFailure("block_my_collector", startedAt, null);
  return r;
}

export async function unblockCollector(blockId: string): Promise<UnblockStatus> {
  if (!isUuid(blockId)) return "NOT_FOUND";
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("unblock_my_collector", { p_block_id: blockId });
  if (error) {
    logFailure("unblock_my_collector", startedAt, error.code ?? null);
    return issueFromError(error);
  }
  return parseUnblock(data);
}

export async function readBlockedCollectors(): Promise<BlockedListResult> {
  const supabase = await createClient();
  const startedAt = Date.now();
  const { data, error } = await supabase.rpc("list_my_blocked_collectors", { p_limit: 100, p_offset: 0 });
  if (error) {
    logFailure("list_my_blocked_collectors", startedAt, error.code ?? null);
    return { kind: "issue", issue: issueFromError(error) };
  }
  return parseBlockedList(data);
}
