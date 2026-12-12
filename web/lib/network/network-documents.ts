// CI-01B-3b — Rede de Conexão Inteligente: documentos de adesão e ações da participação (puro, sem rede).
//
// Três atos distintos, cada um com a sua finalidade no banco (5409):
//   Termos de participação → ACEITE     (TERMS_OF_USE)
//   Política de privacidade → CIÊNCIA    (PRIVACY_POLICY)
//   Declaração de maioridade → DECLARAÇÃO (AGE_DECLARATION, D-06)
//
// Trava dupla da ativação: um documento só pode ser aceito quando (1) o banco tem uma versão PUBLICADA e
// (2) essa versão consta em APPROVED_DOCUMENT_VERSIONS, isto é, o texto aprovado juridicamente está
// incorporado ao site com o endereço onde pode ser lido. Enquanto o registro estiver vazio, nenhuma
// versão é aceitável — mesmo que alguém publique um documento no banco — e a ativação fica bloqueada.
// O banco continua sendo a autoridade sobre elegibilidade (network_apply recusa NOT_ELIGIBLE).

import type { NetworkErrorCode, NetworkStatus, PersistedStatus } from "./network-core.ts";
import { REQUIRED_PURPOSES } from "./network-core.ts";
import { approvedDocumentVersions } from "../legal/catalog.ts";

export type RequiredPurpose = (typeof REQUIRED_PURPOSES)[number];
export type DocumentAct = "ACCEPT" | "ACKNOWLEDGE" | "DECLARE";

/** Versão das minutas em revisão jurídica (docs/domain-modeling/connections/legal/). Não aceitável. */
export const PRELIMINARY_DOCUMENT_VERSION = "2026-12";

/**
 * Versões com texto aprovado e incorporado ao site: versão → endereço da página do texto.
 * VAZIO até a aprovação jurídica e a publicação (CI-01B-3b). Incluir uma versão aqui é parte da
 * publicação, junto com a migration que a marca como PUBLISHED com o mesmo content_sha256.
 */
export type ApprovedDocuments = Record<RequiredPurpose, Readonly<Record<string, string>>> &
  Partial<Record<"WISHLIST_MATCHING", Readonly<Record<string, string>>>>;
/** CI-01B-3b: derivado do catálogo dos textos publicados (web/lib/legal) — vazio até o build_5418 aprovar os textos. */
export const APPROVED_DOCUMENT_VERSIONS: ApprovedDocuments = approvedDocumentVersions();

export const NETWORK_DOCUMENTS: Record<
  RequiredPurpose,
  { title: string; act: DocumentAct; actLabel: string; actionLabel: string; doneLabel: string; about: string; statement?: string }
> = {
  TERMS_OF_USE: {
    title: "Termos de participação da Rede",
    act: "ACCEPT",
    actLabel: "Aceite",
    actionLabel: "Aceitar os termos",
    doneLabel: "Aceitos",
    about: "Regras da Rede: quem pode participar, o que outros verão, apelido, conduta e negociações entre colecionadores.",
  },
  PRIVACY_POLICY: {
    title: "Política de privacidade",
    act: "ACKNOWLEDGE",
    actLabel: "Ciência",
    actionLabel: "Confirmar que li",
    doneLabel: "Lida",
    about: "Como o MMKYU trata seus dados, com uma seção própria sobre a Rede e sobre sua localização privada.",
  },
  AGE_DECLARATION: {
    title: "Declaração de maioridade",
    act: "DECLARE",
    actLabel: "Declaração",
    actionLabel: "Declarar",
    doneLabel: "Declarado",
    about: "A Rede é exclusiva para maiores de 18 anos. Não pedimos data de nascimento nem documento.",
    statement: "Declaro que tenho 18 anos ou mais.",
  },
};

/**
 * in_review = texto em revisão ou ainda não publicado (nada a fazer pelo colecionador);
 * ready     = versão publicada e aprovada, ainda não aceita;
 * update    = aceita em versão anterior; a vigente precisa de novo ato;
 * done      = ato registrado na versão vigente.
 */
export type DocumentState = "in_review" | "ready" | "update" | "done";

export type DocumentRow = {
  purpose: RequiredPurpose;
  state: DocumentState;
  /** Versão exibida: a vigente quando aceitável; senão a preliminar das minutas. */
  version: string;
  versionLabel: string;
  /** Endereço do texto aprovado (só quando aceitável). */
  href: string | null;
  grantedAt: string | null;
} & (typeof NETWORK_DOCUMENTS)[RequiredPurpose];

export function documentRows(
  status: Pick<NetworkStatus, "documents" | "consents">,
  approved: ApprovedDocuments = APPROVED_DOCUMENT_VERSIONS,
): DocumentRow[] {
  return REQUIRED_PURPOSES.map((purpose) => {
    const meta = NETWORK_DOCUMENTS[purpose];
    const published = status.documents[purpose] ?? null;
    const href = published ? (approved[purpose][published] ?? null) : null;
    const consent = status.consents[purpose];
    if (!published || !href) {
      return {
        ...meta,
        purpose,
        state: "in_review",
        version: PRELIMINARY_DOCUMENT_VERSION,
        versionLabel: `Versão preliminar ${PRELIMINARY_DOCUMENT_VERSION} · em revisão`,
        href: null,
        grantedAt: null,
      };
    }
    const state: DocumentState = consent && consent.current && consent.version === published ? "done" : consent ? "update" : "ready";
    return {
      ...meta,
      purpose,
      state,
      version: published,
      versionLabel: state === "update" ? `Nova versão ${published} (você aceitou a ${consent!.version})` : `Versão ${published}`,
      href,
      grantedAt: state === "done" ? consent!.grantedAt : null,
    };
  });
}

/** Versão que pode ser registrada para a finalidade, ou null (não publicada, não aprovada ou já registrada). */
export function grantableVersion(
  status: Pick<NetworkStatus, "documents" | "consents">,
  purpose: string,
  approved: ApprovedDocuments = APPROVED_DOCUMENT_VERSIONS,
): string | null {
  const row = documentRows(status, approved).find((r) => r.purpose === purpose);
  return row && (row.state === "ready" || row.state === "update") ? row.version : null;
}

// ---- autorização opcional: uso da Lista de desejos (WISHLIST_MATCHING, CI-OPEN-02) ----
//
// Mesma trava dupla dos documentos: só é concedível a versão PUBLISHED no banco que também consta no registro do
// site. Começa desligada; conceder e revogar usam grant_/revoke_my_network_consent (5409), sem sair da Rede.
// Só para quem participa (ativa ou pausada) — a 5409 recusa sem participação; quem não autoriza continua na Rede,
// só sem oportunidades de troca (5422/5423/5424 respondem NO_AUTHORIZATION).

export const WISHLIST_PURPOSE = "WISHLIST_MATCHING" as const;
export type OptionalAuthorization =
  | { state: "unavailable" }
  | { state: "off" | "on" | "update"; version: string; href: string; grantedAt: string | null };

export function wishlistAuthorization(
  status: Pick<NetworkStatus, "documents" | "consents" | "persistedStatus">,
  approved: ApprovedDocuments = APPROVED_DOCUMENT_VERSIONS,
): OptionalAuthorization {
  if (status.persistedStatus !== "ACTIVE" && status.persistedStatus !== "PAUSED") return { state: "unavailable" };
  const published = status.documents[WISHLIST_PURPOSE] ?? null;
  const href = published ? (approved[WISHLIST_PURPOSE]?.[published] ?? null) : null;
  if (!published || !href) return { state: "unavailable" };
  const consent = status.consents[WISHLIST_PURPOSE];
  if (!consent) return { state: "off", version: published, href, grantedAt: null };
  return { state: consent.version === published ? "on" : "update", version: published, href, grantedAt: consent.grantedAt || null };
}

// ---- ações da participação ----

export type ParticipationAction = "ACTIVATE" | "PAUSE" | "RESUME" | "LEAVE";
export type ActivationBlock = "DOCUMENTS_IN_REVIEW" | "DOCUMENTS_PENDING" | "REQUIREMENTS" | null;

/** Pode ativar/retomar: banco elegível E os três documentos registrados em versão aprovada e vigente. */
export function activationBlock(
  status: Pick<NetworkStatus, "eligible" | "documents" | "consents">,
  approved: ApprovedDocuments = APPROVED_DOCUMENT_VERSIONS,
): ActivationBlock {
  const rows = documentRows(status, approved);
  if (rows.some((r) => r.state === "in_review")) return "DOCUMENTS_IN_REVIEW";
  if (rows.some((r) => r.state !== "done")) return "DOCUMENTS_PENDING";
  if (!status.eligible) return "REQUIREMENTS";
  return null;
}

export const ACTIVATION_BLOCK_MESSAGES: Record<Exclude<ActivationBlock, null>, string> = {
  DOCUMENTS_IN_REVIEW: "A ativação será liberada quando os documentos da Rede forem publicados.",
  DOCUMENTS_PENDING: "Confirme os três documentos da etapa 2 para ativar.",
  REQUIREMENTS: "Conclua as pendências indicadas para ativar.",
};

/** Ações oferecidas por estado persistido (5409, network_transition). ACTIVATE e RESUME dependem de activationBlock. */
export function participationActions(persisted: PersistedStatus | null): ParticipationAction[] {
  switch (persisted) {
    case "PREPARING":
      return ["ACTIVATE"];
    case "ACTIVE":
      return ["PAUSE", "LEAVE"];
    case "PAUSED":
      return ["RESUME", "LEAVE"];
    default:
      return [];
  }
}

export const PARTICIPATION_ACTION_LABELS: Record<ParticipationAction, { label: string; pending: string; done: string }> = {
  ACTIVATE: { label: "Ativar participação", pending: "Ativando…", done: "Participação ativada." },
  PAUSE: { label: "Pausar", pending: "Pausando…", done: "Participação pausada." },
  RESUME: { label: "Retomar", pending: "Retomando…", done: "Participação retomada." },
  LEAVE: { label: "Sair da Rede", pending: "Saindo…", done: "Você saiu da Rede." },
};

export const PARTICIPATION_RPC: Record<ParticipationAction, string> = {
  ACTIVATE: "activate_my_network_participation",
  PAUSE: "pause_my_network_participation",
  RESUME: "resume_my_network_participation",
  LEAVE: "leave_my_network_participation",
};

const ACTION_ERROR_MESSAGES: Partial<Record<NetworkErrorCode, string>> = {
  NOT_AUTHENTICATED: "Sua sessão expirou. Entre novamente para continuar.",
  DOCUMENT_UNAVAILABLE: "Este documento ainda não está disponível para registro.",
  DOCUMENT_VERSION_MISMATCH: "O documento foi atualizado. Recarregue a página para ver a versão vigente.",
  NOT_ELIGIBLE: "Ainda há pendências para ativar. Confira as etapas acima.",
  INVALID_TRANSITION: "Essa ação não está disponível no estado atual da sua participação.",
  PARTICIPATION_NOT_STARTED: "Crie seu perfil na Rede antes de continuar.",
  NICKNAME_TAKEN: "Seu apelido passou a ser usado por outro participante. Escolha outro para continuar.",
  UNAVAILABLE: "A Rede está indisponível no momento. Tente novamente mais tarde.",
  AGE_RESTRICTED: "A Rede de Conexão Inteligente é exclusiva para maiores de 18 anos.",
};

export function actionErrorMessage(code: NetworkErrorCode): string {
  return ACTION_ERROR_MESSAGES[code] ?? "Não foi possível concluir agora. Tente novamente.";
}

/** O que acontece ao sair (D-07, D-14), mostrado na confirmação. */
export const LEAVE_EFFECTS = [
  "Sua participação termina e suas autorizações da Rede são revogadas.",
  "Apelido e alcance ficam guardados como rascunho privado, para facilitar uma nova adesão.",
  "Suas cartas, coleções e sua localização privada não mudam.",
  "Para voltar, você fará uma nova adesão, com novos registros dos documentos.",
] as const;
