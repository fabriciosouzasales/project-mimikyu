/**
 * Ciclo de vida da coleção — arquivar e reativar (V1-04, incremento 01).
 * Regras puras de apresentação; sem banco, sem React (testável com `node --test`).
 *
 * Contratos LIVE e canônicos, sem mudança:
 * - `5037 archive_collection(p_collection_id)` — ACTIVE → ARCHIVED (C-06, C-30).
 * - `5038 reactivate_collection(p_collection_id)` — ARCHIVED → ACTIVE (C-37).
 * Ambos: SECURITY DEFINER, só o dono (`owner_user_id = auth.uid()`), idempotentes
 * (repetir devolve o estado atual sem novo UPDATE). Coleção alheia ou inexistente
 * recebe a mesma recusa ("collection not found or not owned by caller").
 *
 * Arquivar não toca exemplares, vínculos, fichário nem progresso: a coleção só
 * fica em modo de consulta (C-37) até ser reativada.
 */

import { COLECOES_PATH } from "./colecoes.ts";

/** Parâmetro da Biblioteca que mostra as coleções arquivadas. */
export const ARCHIVED_PARAM = "arquivadas";

type Params = Record<string, string | string[] | undefined>;

export function isArchivedView(params: Params): boolean {
  const raw = params[ARCHIVED_PARAM];
  const value = Array.isArray(raw) ? raw[0] : raw;
  return value === "1";
}

/** Biblioteca de arquivadas, com página opcional. */
export function archivedLibraryHref(page = 1): string {
  return page > 1 ? `${COLECOES_PATH}?${ARCHIVED_PARAM}=1&pagina=${page}` : `${COLECOES_PATH}?${ARCHIVED_PARAM}=1`;
}

/**
 * A leitura da Biblioteca (5182) ordena ativas primeiro e arquivadas depois.
 * Com `p_include_archived = true`, a página N das arquivadas começa logo depois
 * de todas as ativas — paginação no banco, sem ler a lista inteira.
 */
export function archivedOffset(activeTotal: number, page: number, pageSize: number): number {
  const active = Number.isFinite(activeTotal) && activeTotal > 0 ? Math.floor(activeTotal) : 0;
  const index = Number.isFinite(page) && page > 1 ? Math.floor(page) - 1 : 0;
  return active + index * pageSize;
}

/** Arquivadas = todas − ativas (nunca negativo). */
export function archivedCount(allTotal: number, activeTotal: number): number {
  const all = Number.isFinite(allTotal) ? allTotal : 0;
  const active = Number.isFinite(activeTotal) ? activeTotal : 0;
  return Math.max(0, Math.floor(all) - Math.floor(active));
}

export type LifecycleStatus = "ACTIVE" | "ARCHIVED";

export function isLifecycleStatus(value: unknown): value is LifecycleStatus {
  return value === "ACTIVE" || value === "ARCHIVED";
}

export type LifecycleFailure = "not_found" | "not_authenticated" | "invalid" | "unavailable";

/** Classifica pela mensagem estável das 5037/5038; o texto cru nunca chega ao usuário. */
export function classifyLifecycleFailure(code: string | null | undefined, message: string | null | undefined): LifecycleFailure {
  const text = message ?? "";
  if (code === "28000" || code === "42501" || text === "authentication required") return "not_authenticated";
  if (text.startsWith("collection not found")) return "not_found";
  if (code === "22P02" || code === "22023") return "invalid";
  return "unavailable";
}

export function lifecycleFailureMessage(reason: LifecycleFailure, action: "archive" | "reactivate"): string {
  switch (reason) {
    case "not_authenticated":
      return "Sua sessão expirou. Entre novamente para continuar.";
    case "not_found":
      return "Esta coleção não está disponível para você. Nada foi alterado.";
    case "invalid":
      return "Algo no pedido não está certo. Recarregue a página e tente de novo.";
    default:
      return action === "archive"
        ? "Não foi possível arquivar agora. A coleção continua ativa — tente novamente."
        : "Não foi possível reativar agora. A coleção continua arquivada — tente novamente.";
  }
}

/** O que acontece ao arquivar — mesmo texto na confirmação e no aviso da página. */
export const ARCHIVE_EFFECTS: readonly string[] = [
  "Sai da estante e passa para “Arquivadas”.",
  "Cartas, organização, fichário e progresso ficam preservados — nada é apagado.",
  "Fica em modo de consulta até você reativá-la.",
]

// ---------------------------------------------------------------------------
// Excluir coleção vazia (V1-04, correção da lacuna — `5039 delete_collection` v1.4 no LIVE)
// ---------------------------------------------------------------------------
//
// Contrato do banco, sem mudança (SECURITY DEFINER, `search_path ''`, só `authenticated`):
// - sem sessão → "authentication required";
// - coleção alheia ou inexistente → "collection not found or not owned by caller";
// - exemplares vinculados (collection_allocation) → recusa;
// - fichário digital (collection_layout) → recusa, hint BINDER_EXISTS;
// - convidada de fichário compartilhado (collection_layout_guest) → recusa, hint BINDER_GUEST;
// - qualquer outra dependência RESTRICT → 23503 (violação de FK).
// Sucesso devolve a linha `{ id }` apagada. A elegibilidade lida pela tela é só uma
// prévia para explicar o porquê; a decisão final é sempre do banco.

/** Destino ao terminar de excluir: a Biblioteca ou a entrada "Minha coleção" da Pokédex. */
export type DeleteOrigin = "library" | "pokedex";

/** Prévia lida para os Ajustes — nunca substitui as recusas do banco. */
export type DeletionCheck = {
  /** Exemplares físicos vinculados à coleção. */
  cards: number;
  /** A coleção tem fichário digital próprio. */
  binder: boolean;
  /** A coleção usa (como convidada) o fichário compartilhado de outra. */
  guestBinder: boolean;
  /** Participantes ativos ou com convite pendente (perdem o acesso ao excluir). */
  participants: number;
  /** Vitrine pública ligada (deixa de existir ao excluir). */
  publicShowcase: boolean;
};

export type DeletionBlocker = "has_cards" | "has_binder" | "guest_binder";

/** O que impede a exclusão, na ordem em que o colecionador resolve (cartas primeiro). */
export function deletionBlockers(check: DeletionCheck): DeletionBlocker[] {
  const blockers: DeletionBlocker[] = [];
  if (check.cards > 0) blockers.push("has_cards");
  if (check.binder) blockers.push("has_binder");
  if (check.guestBinder) blockers.push("guest_binder");
  return blockers;
}

export function deletionBlockerMessage(blocker: DeletionBlocker, check: Pick<DeletionCheck, "cards">): string {
  switch (blocker) {
    case "has_cards":
      return check.cards === 1
        ? "Há 1 carta vinculada a esta coleção. Tire-a da coleção antes de excluir."
        : `Há ${check.cards.toLocaleString("pt-BR")} cartas vinculadas a esta coleção. Tire-as da coleção antes de excluir.`;
    case "has_binder":
      return "A coleção tem um fichário digital. Desmonte o fichário antes de excluir.";
    case "guest_binder":
      return "A coleção usa o fichário compartilhado de outra coleção. Saia desse fichário antes de excluir.";
  }
}

export type DeleteFailure =
  | "not_authenticated"
  | "not_found"
  | "has_cards"
  | "has_binder"
  | "guest_binder"
  | "dependencies"
  | "invalid"
  | "unavailable";

/** Classifica pela mensagem/hint estáveis da 5039; o texto cru nunca chega ao usuário. */
export function classifyDeleteFailure(
  code: string | null | undefined,
  message: string | null | undefined,
  hint?: string | null,
): DeleteFailure {
  const text = message ?? "";
  if (code === "28000" || code === "42501" || text === "authentication required") return "not_authenticated";
  if (text.startsWith("collection not found")) return "not_found";
  if (text.startsWith("collection has allocated physical cards")) return "has_cards";
  if (hint === "BINDER_EXISTS" || text.startsWith("collection has a digital binder")) return "has_binder";
  if (hint === "BINDER_GUEST" || text.startsWith("collection uses a shared digital binder")) return "guest_binder";
  if (code === "23503") return "dependencies";
  if (code === "22P02" || code === "22023") return "invalid";
  return "unavailable";
}

export function deleteFailureMessage(reason: DeleteFailure): string {
  switch (reason) {
    case "not_authenticated":
      return "Sua sessão expirou. Entre novamente para continuar — nada foi excluído.";
    case "not_found":
      return "Esta coleção não está mais disponível para você. Ela pode já ter sido excluída.";
    case "has_cards":
      return "A coleção ainda tem cartas vinculadas. Tire-as da coleção antes de excluir — nada foi excluído.";
    case "has_binder":
      return "A coleção ainda tem um fichário digital. Desmonte o fichário antes de excluir — nada foi excluído.";
    case "guest_binder":
      return "A coleção usa o fichário compartilhado de outra coleção. Saia dele antes de excluir — nada foi excluído.";
    case "dependencies":
      return "A coleção ainda tem itens ligados a ela (como reservas de fichário). Remova-os antes de excluir — nada foi excluído.";
    case "invalid":
      return "Algo no pedido não está certo. Recarregue a página e tente de novo.";
    default:
      return "Não foi possível excluir agora. A coleção continua como estava — tente novamente.";
  }
}

/** Recusas que mudam a elegibilidade: a prévia é relida para a tela refletir o banco. */
export function deleteFailureRefreshesCheck(reason: DeleteFailure): boolean {
  return reason === "has_cards" || reason === "has_binder" || reason === "guest_binder" || reason === "dependencies";
}

/** O banco confirmou exatamente esta coleção? Só então a tela mostra sucesso. */
export function deleteConfirmed(data: unknown, collectionId: string): boolean {
  if (!Array.isArray(data) || data.length !== 1) return false;
  const row = data[0] as { id?: unknown } | null;
  return typeof row?.id === "string" && row.id.toLowerCase() === collectionId.toLowerCase();
}

/** Um efeito da exclusão; `kept` = o que NÃO é apagado (mostrado como garantia, não como alerta). */
export type DeleteEffect = { text: string; kept: boolean };

/** O que acontece ao excluir — o mesmo texto na confirmação. */
export function deleteEffects(check: Pick<DeletionCheck, "participants" | "publicShowcase">): DeleteEffect[] {
  const effects = [
    "É definitiva: não dá para desfazer nem recuperar a coleção depois.",
    "Apaga os registros da coleção — nome, capa, escopo, progresso e histórico.",
  ];
  if (check.participants > 0) {
    effects.push(
      check.participants === 1
        ? "Encerra o compartilhamento: a pessoa que participa perde o acesso."
        : `Encerra o compartilhamento: as ${check.participants} pessoas que participam perdem o acesso.`,
    );
  } else {
    effects.push("Encerra qualquer compartilhamento e convite da coleção.");
  }
  if (check.publicShowcase) effects.push("A vitrine pública da coleção sai do ar.");
  return [
    ...effects.map((text) => ({ text, kept: false })),
    { text: "Suas cartas físicas não são excluídas: continuam no seu acervo.", kept: true },
  ];
}

/** Marcador de sessão: a página de destino confirma a exclusão uma vez. */
export const DELETED_COLLECTION_KEY = "mmkyu:colecao-excluida";

/** Para onde a tela segue depois de excluir (P7: quem veio pela Pokédex volta à Pokédex). */
export function afterDeleteHref(origin: DeleteOrigin): string {
  return origin === "pokedex" ? "/pokedex/minha-colecao" : COLECOES_PATH;
}
