// CI-03c-1 — regras puras do bloqueio entre colecionadores (5426). Sem React e sem ações de servidor (node --test).
//
// - O navegador nunca recebe nem envia id de usuário: bloqueia a partir do que a tela já tem (conexão/conversa,
//   solicitação ou referência opaca de oportunidade) e desbloqueia pelo id opaco do próprio bloqueio.
// - Textos neutros: nada aqui é mostrado a quem foi bloqueado (ele só vê "Indisponível"/"Conversa encerrada").

import { type StateCopy, isUuid } from "./opportunities-core.ts";

export const BLOCK_CONTEXTS = ["CONNECTION", "REQUEST", "OPPORTUNITY"] as const;
export type BlockContext = (typeof BLOCK_CONTEXTS)[number];

export type BlockStatus = "BLOCKED" | "NOT_FOUND" | "LIMIT" | "STALE_KEY" | "NOT_PARTICIPANT" | "UNEXPECTED" | "FAILED" | "NOT_DEPLOYED";
export type BlockResult = { status: BlockStatus; blockId: string | null };
export type UnblockStatus = "UNBLOCKED" | "NOT_FOUND" | "UNEXPECTED" | "FAILED" | "NOT_DEPLOYED";

export type BlockedCollector = { blockId: string; nickname: string | null; blockedAt: string };
export type BlockedListResult =
  | { kind: "list"; blocked: BlockedCollector[]; hasMore: boolean }
  | { kind: "issue"; issue: "FAILED" | "NOT_DEPLOYED" | "UNEXPECTED" };

export function isBlockContext(v: unknown): v is BlockContext {
  return typeof v === "string" && (BLOCK_CONTEXTS as readonly string[]).includes(v);
}

const BLOCK_STATUSES: readonly BlockStatus[] = ["BLOCKED", "NOT_FOUND", "LIMIT", "STALE_KEY", "NOT_PARTICIPANT"];

export function parseBlock(raw: unknown): BlockResult {
  if (typeof raw !== "object" || raw === null) return { status: "UNEXPECTED", blockId: null };
  const r = raw as { status?: unknown; block_id?: unknown };
  if (typeof r.status !== "string" || !(BLOCK_STATUSES as readonly string[]).includes(r.status)) return { status: "UNEXPECTED", blockId: null };
  if (r.status === "BLOCKED") {
    return isUuid(r.block_id) ? { status: "BLOCKED", blockId: r.block_id } : { status: "UNEXPECTED", blockId: null };
  }
  return { status: r.status as BlockStatus, blockId: null };
}

export function parseUnblock(raw: unknown): UnblockStatus {
  if (typeof raw !== "object" || raw === null) return "UNEXPECTED";
  const s = (raw as { status?: unknown }).status;
  return s === "UNBLOCKED" || s === "NOT_FOUND" ? s : "UNEXPECTED";
}

export function parseBlockedList(raw: unknown): BlockedListResult {
  if (typeof raw !== "object" || raw === null) return { kind: "issue", issue: "UNEXPECTED" };
  const r = raw as { status?: unknown; blocked?: unknown; has_more?: unknown };
  if (r.status !== "OK" || !Array.isArray(r.blocked) || typeof r.has_more !== "boolean") return { kind: "issue", issue: "UNEXPECTED" };
  const blocked: BlockedCollector[] = [];
  for (const x of r.blocked) {
    if (typeof x !== "object" || x === null) return { kind: "issue", issue: "UNEXPECTED" };
    const i = x as { block_id?: unknown; nickname?: unknown; blocked_at?: unknown };
    const keys = Object.keys(i).sort().join(",");
    if (keys !== "block_id,blocked_at,nickname") return { kind: "issue", issue: "UNEXPECTED" };
    if (!isUuid(i.block_id) || typeof i.blocked_at !== "string" || Number.isNaN(Date.parse(i.blocked_at))) return { kind: "issue", issue: "UNEXPECTED" };
    if (i.nickname !== null && typeof i.nickname !== "string") return { kind: "issue", issue: "UNEXPECTED" };
    blocked.push({ blockId: i.block_id, nickname: i.nickname, blockedAt: i.blocked_at });
  }
  return { kind: "list", blocked, hasMore: r.has_more };
}

/** Texto da confirmação (D: interrompe interações, encerra solicitações e conexão, sem aviso, sem restauração). */
export function blockConfirmCopy(nickname: string | null): { title: string; body: string[] } {
  const who = nickname ?? "este colecionador";
  return {
    title: nickname ? `Bloquear ${nickname}?` : "Bloquear este colecionador?",
    body: [
      `Vocês deixam de se encontrar na Rede: nada de oportunidades, solicitações ou mensagens entre vocês.`,
      `Solicitações em aberto e a conexão com ${who} são encerradas. A conversa fica só para leitura, para você, por até 30 dias.`,
      `${nickname ?? "O outro colecionador"} não é avisado.`,
      "Desbloquear depois não traz de volta a conexão nem a conversa.",
    ],
  };
}

export function blockResultCopy(r: BlockResult): StateCopy {
  switch (r.status) {
    case "BLOCKED":
      return { tone: "info", title: "Colecionador bloqueado", text: "Você pode desbloquear em Configurações → Rede → Colecionadores bloqueados." };
    case "LIMIT":
      return { tone: "warning", title: "Muitos bloqueios hoje", text: "Tente de novo mais tarde. Se precisar de ajuda, fale com o suporte." };
    case "NOT_FOUND":
      return { tone: "warning", title: "Não foi possível bloquear", text: "Este colecionador não está mais disponível aqui." };
    case "NOT_PARTICIPANT":
      return { tone: "warning", title: "Disponível para participantes da Rede", text: "Ative sua participação para usar esta opção." };
    case "NOT_DEPLOYED":
      return { tone: "closed", title: "Bloqueio ainda não disponível", text: "Esta opção chega com a próxima etapa da Rede." };
    default:
      return { tone: "warning", title: "Não foi possível bloquear", text: "Tente de novo em instantes." };
  }
}

export function unblockConfirmCopy(nickname: string | null): { title: string; body: string } {
  return {
    title: nickname ? `Desbloquear ${nickname}?` : "Desbloquear este colecionador?",
    body: "Vocês voltam a poder se encontrar na Rede. A conexão, as solicitações e as conversas anteriores não voltam: uma nova conexão precisa de nova solicitação e novo aceite.",
  };
}

export function blockedNickname(b: Pick<BlockedCollector, "nickname">): string {
  return b.nickname ?? "Colecionador indisponível";
}
