// CI-01B-3a — Rede de Conexão Inteligente: textos e modelo de tela da preparação (puro, sem rede).
// A autoridade é o banco (5409); isto só traduz o estado devolvido por get_my_network_status() para a
// linguagem do colecionador. Nenhum código técnico chega à tela.

import type { NetworkErrorCode, NetworkStatus, NicknameIssue, Reach } from "./network-core.ts";
import { REQUIRED_PURPOSES } from "./network-core.ts";

// ---- alcance (D-03) ----

/** Alcances oferecidos na preparação (Todo o Brasil exige a 5412). Bairro depende de autorização própria (fora do CI-01B-3a). */
export const PREPARE_REACHES = ["CITY", "REGION", "STATE", "COUNTRY"] as const satisfies readonly Reach[];

export const REACH_LABELS: Record<Reach, { title: string; hint: string }> = {
  NEIGHBORHOOD: { title: "Meu bairro", hint: "Colecionadores do mesmo bairro." },
  CITY: { title: "Minha cidade", hint: "Colecionadores do mesmo município. Recomendado para começar." },
  REGION: { title: "Minha região", hint: "Inclui municípios vizinhos da sua região (IBGE)." },
  STATE: { title: "Meu estado", hint: "Colecionadores de todo o seu estado." },
  COUNTRY: { title: "Todo o Brasil", hint: "Colecionadores de qualquer estado do Brasil." },
};

/** Explicação prática do alcance com o lugar do próprio colecionador (só município e UF, nunca bairro/CEP). */
export function reachExample(reach: Reach, place: { municipality: string; stateAcronym: string } | null): string {
  if (!place) return REACH_LABELS[reach].hint;
  switch (reach) {
    case "NEIGHBORHOOD":
      return `Só colecionadores do seu bairro em ${place.municipality}.`;
    case "CITY":
      return `Colecionadores de ${place.municipality}. Bom para combinar trocas pessoalmente.`;
    case "REGION":
      return `${place.municipality} e cidades vizinhas da sua região.`;
    case "STATE":
      return `Colecionadores de todo o estado (${place.stateAcronym}).`;
    case "COUNTRY":
      return "Colecionadores de qualquer estado do Brasil. Ideal para trocas por envio.";
  }
}

// ---- mensagens ----

export const NICKNAME_ISSUE_MESSAGES: Record<NicknameIssue, string> = {
  NICKNAME_LENGTH: "Use de 3 a 24 caracteres.",
  NICKNAME_CHARACTERS: "Use letras, números, espaço, ponto, hífen ou sublinhado, sem começar, terminar ou repetir símbolos.",
  NICKNAME_NO_LETTER: "Inclua pelo menos uma letra.",
  NICKNAME_DIGITS: "Evite sequências de 6 ou mais números.",
  NICKNAME_RESERVED: "Esse apelido usa um termo reservado. Escolha outro.",
};

const SAVE_ERROR_MESSAGES: Partial<Record<NetworkErrorCode, string>> = {
  ...NICKNAME_ISSUE_MESSAGES,
  NICKNAME_TAKEN: "Esse apelido já está em uso na Rede. Escolha outro.",
  NICKNAME_CHANGE_TOO_SOON: "Você só pode trocar o apelido uma vez a cada 30 dias.",
  INVALID_REACH: "Escolha até onde você quer ser encontrado.",
  NOT_AUTHENTICATED: "Sua sessão expirou. Entre novamente para continuar.",
  UNAVAILABLE: "A Rede está indisponível no momento. Tente novamente mais tarde.",
  AGE_RESTRICTED: "A Rede de Conexão Inteligente é exclusiva para maiores de 18 anos.",
};

export function saveErrorMessage(code: NetworkErrorCode): string {
  return SAVE_ERROR_MESSAGES[code] ?? "Não foi possível salvar agora. Tente novamente.";
}

/** Campo ao qual o erro do servidor pertence (para associar a mensagem ao controle certo). */
export function saveErrorField(code: NetworkErrorCode): "nickname" | "reach" | null {
  if (code.startsWith("NICKNAME_")) return "nickname";
  if (code === "INVALID_REACH") return "reach";
  return null;
}

// ---- estado e pendências ----

export type ChecklistItemId = "email" | "location" | "profile" | "documents";
export type ChecklistState = "done" | "todo" | "waiting";

export type ChecklistItem = {
  id: ChecklistItemId;
  state: ChecklistState;
  /** Rótulo curto para a apresentação compacta. */
  short: string;
  title: string;
  detail: string;
};

/**
 * O que é preciso para participar, na ordem do contrato (§14.3), a partir das pendências do servidor.
 * "waiting" = depende do MMKYU, não do colecionador (documentos ainda não publicados).
 */
export function buildChecklist(status: Pick<NetworkStatus, "missing">): ChecklistItem[] {
  const missing = new Set<string>(status.missing);
  const docsUnavailable = REQUIRED_PURPOSES.some((p) => missing.has(`${p}_UNAVAILABLE`));
  const docsMissing = REQUIRED_PURPOSES.some((p) => missing.has(`${p}_MISSING`));
  const profileMissing = missing.has("NICKNAME_MISSING") || missing.has("REACH_MISSING");
  return [
    missing.has("EMAIL_NOT_CONFIRMED")
      ? { id: "email", state: "todo", short: "E-mail", title: "Confirme seu e-mail", detail: "Use o link que enviamos quando você criou a conta." }
      : { id: "email", state: "done", short: "E-mail", title: "E-mail confirmado", detail: "Sua conta está verificada por e-mail." },
    missing.has("LOCATION_MISSING")
      ? { id: "location", state: "todo", short: "Localização", title: "Informe onde você coleciona", detail: "A localização é privada e define quem pode encontrar você." }
      : { id: "location", state: "done", short: "Localização", title: "Localização informada", detail: "Continua privada: ninguém vê seu endereço ou CEP." },
    profileMissing
      ? { id: "profile", state: "todo", short: "Apelido e alcance", title: "Escolha apelido e alcance", detail: "É como você aparecerá para outros colecionadores." }
      : { id: "profile", state: "done", short: "Apelido e alcance", title: "Apelido e alcance definidos", detail: "Você pode alterá-los quando quiser." },
    docsUnavailable
      ? {
          id: "documents",
          state: "waiting",
          short: "Termos da Rede",
          title: "Documentos da Rede em revisão",
          detail: "Termos de participação, política de privacidade e declaração de maioridade (18+) serão publicados antes da ativação.",
        }
      : docsMissing
        ? { id: "documents", state: "todo", short: "Termos da Rede", title: "Registre os documentos da Rede", detail: "Aceite dos Termos, ciência da Política de privacidade e declaração de maioridade (18+)." }
        : { id: "documents", state: "done", short: "Termos da Rede", title: "Termos aceitos", detail: "Na versão vigente." },
  ];
}

export type NetworkPhase = "intro" | "draft" | "participant" | "unavailable";

/** Fase da tela: apresentação (sem registro ou depois de sair), rascunho privado, ou participação. */
export function networkPhase(status: NetworkStatus | null): NetworkPhase {
  if (!status) return "unavailable";
  switch (status.status) {
    case "NOT_PARTICIPANT":
    case "LEFT":
      return "intro";
    case "PREPARING":
      return "draft";
    default:
      return "participant";
  }
}

export const STATUS_BADGES: Record<NetworkStatus["status"], string> = {
  NOT_PARTICIPANT: "Desligada",
  LEFT: "Desligada",
  PREPARING: "Rascunho privado",
  ACTIVE: "Participando",
  PAUSED: "Pausada",
  REQUIRES_ATTENTION: "Requer atenção",
};
