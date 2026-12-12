// CI-01B-3a — Rede de Conexão Inteligente: textos e modelo de tela da preparação (puro, sem rede).
// A autoridade é o banco (5409); isto só traduz o estado devolvido por get_my_network_status() para a
// linguagem do colecionador. Nenhum código técnico chega à tela.

import type { NetworkErrorCode, NetworkStatus, NicknameIssue, Reach } from "./network-core.ts";
import { REQUIRED_PURPOSES } from "./network-core.ts";
import { type ApprovedDocuments, APPROVED_DOCUMENT_VERSIONS, activationBlock, documentRows } from "./network-documents.ts";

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

// ---- jornada de participação (CI-01-UX-01) ----
// Só apresentação: as três etapas traduzem o estado devolvido pelo banco (5409) e as regras de
// network-documents.ts. Nenhuma regra nova; ativar/retomar continuam presos a activationBlock().

export type JourneyStepId = "profile" | "documents" | "activation";
/** done = concluída; current = a próxima ação é aqui; waiting = depende do MMKYU; upcoming = depois. */
export type JourneyStepState = "done" | "current" | "waiting" | "upcoming";
/** Estados que o colecionador precisa entender (§ CI-01-UX-01). */
export type JourneyStage = "off" | "preparing" | "ready" | "active" | "paused" | "attention" | "restricted";

export type Journey = {
  stage: JourneyStage;
  steps: Array<{ id: JourneyStepId; state: JourneyStepState }>;
  /** Etapa onde está a próxima ação do colecionador (null quando não há nada a fazer). */
  current: JourneyStepId | null;
};

export const JOURNEY_STEPS: Record<JourneyStepId, { title: string; upcoming: string }> = {
  profile: { title: "Prepare seu perfil", upcoming: "Apelido, localização e alcance." },
  documents: { title: "Confirme sua participação", upcoming: "Leia e confirme os Termos, a Política de privacidade e a declaração de maioridade." },
  activation: { title: "Ative sua participação", upcoming: "Disponível depois das etapas anteriores. Você decide quando ativar." },
};

export function networkJourney(
  status: NetworkStatus,
  approved: ApprovedDocuments = APPROVED_DOCUMENT_VERSIONS,
): Journey {
  const intro = networkPhase(status) === "intro";
  const profileDone = !intro && buildChecklist(status).slice(0, 3).every((i) => i.state === "done");
  const rows = documentRows(status, approved);
  const docsDone = rows.every((r) => r.state === "done");
  const docsWaiting = rows.some((r) => r.state === "in_review");
  const participating = status.persistedStatus === "ACTIVE" || status.persistedStatus === "PAUSED";

  const profile: JourneyStepState = profileDone ? "done" : "current";
  const documents: JourneyStepState = !profileDone ? "upcoming" : docsDone ? "done" : docsWaiting ? "waiting" : "current";
  const activation: JourneyStepState = participating ? "done" : profileDone && docsDone ? "current" : "upcoming";
  const steps = [
    { id: "profile" as const, state: profile },
    { id: "documents" as const, state: documents },
    { id: "activation" as const, state: activation },
  ];
  const current = steps.find((s) => s.state === "current" || s.state === "waiting")?.id ?? null;

  const stage: JourneyStage = intro
    ? "off"
    : status.status === "RESTRICTED"
      ? "restricted"
      : status.status === "REQUIRES_ATTENTION"
      ? "attention"
      : status.status === "ACTIVE"
        ? "active"
        : status.status === "PAUSED"
          ? "paused"
          : current === "activation" && activationBlock(status, approved) === null
            ? "ready"
            : "preparing";
  return { stage, steps, current };
}

export const JOURNEY_STAGES: Record<JourneyStage, { badge: string; tone: "outline" | "primary" | "success" | "warning"; headline: string }> = {
  off: { badge: "Desligada", tone: "outline", headline: "Você não participa da Rede" },
  preparing: { badge: "Em preparação", tone: "outline", headline: "Perfil em preparação" },
  ready: { badge: "Pronto para ativar", tone: "primary", headline: "Pronto para ativar" },
  active: { badge: "Participando", tone: "success", headline: "Você está participando" },
  paused: { badge: "Pausada", tone: "outline", headline: "Participação pausada" },
  attention: { badge: "Requer atenção", tone: "warning", headline: "Sua participação requer atenção" },
  restricted: { badge: "Restrita", tone: "warning", headline: "Participação restrita pela moderação" },
};

/** Uma frase que diz onde o colecionador está e o que falta. */
export function journeyLede(journey: Journey, status: Pick<NetworkStatus, "status"> & { missing?: readonly string[]; leftByModeration?: boolean; discoveryOpen?: boolean }): string {
  switch (journey.stage) {
    case "restricted":
      return "Uma decisão da moderação limita sua participação. Você lê suas conversas, mas não envia mensagens nem aparece para ninguém. Veja a decisão e como pedir revisão abaixo.";
    case "off":
      if (status.status === "LEFT" && status.missing?.includes("NETWORK_RESTRICTED")) {
        return "Sua participação foi encerrada pela moderação. Veja a decisão, como pedir revisão e quando pode pedir o retorno abaixo.";
      }
      if (status.status === "LEFT" && status.leftByModeration) {
        return "Sua participação foi encerrada pela moderação e a medida não está mais em vigor. Para voltar, prepare o perfil e confirme os documentos de novo; conexões, solicitações e conversas anteriores não são restauradas.";
      }
      return status.status === "LEFT"
        ? "Você saiu da Rede. Para voltar, revise seu perfil e confirme os documentos novamente."
        : "A participação é opcional e começa desligada. São três etapas: perfil, confirmação e ativação.";
    case "ready":
      return "Perfil e documentos concluídos. Ativar é uma decisão sua e pode ser desfeita quando quiser.";
    case "active":
      return status.discoveryOpen === true
        ? "Seu apelido pode aparecer para outros participantes em oportunidades de troca e solicitações. Endereço e CEP nunca aparecem."
        : "A descoberta ainda está fechada: ninguém vê seu perfil por enquanto. Avisaremos quando ela abrir.";
    case "paused":
      return "Você não aparece para ninguém enquanto estiver pausado. Suas escolhas continuam guardadas.";
    case "attention":
      return journey.current === "documents"
        ? "Um documento da Rede foi atualizado. Confirme a nova versão para continuar participando."
        : "Falta um requisito para continuar participando. Enquanto isso, você não aparece na Rede.";
    case "preparing":
      return journey.current === "profile"
        ? "Etapa 1 de 3: conclua seu perfil para seguir."
        : journey.steps[1]!.state === "waiting"
          ? "Etapa 2 de 3: os documentos da Rede estão em revisão. A ativação será liberada quando forem publicados."
          : journey.current === "documents"
            ? "Etapa 2 de 3: falta confirmar os documentos da Rede."
            : "Conclua as pendências indicadas para ativar.";
  }
}
