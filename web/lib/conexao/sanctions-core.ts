// CI-03c-2b — regras puras das decisões, recursos e retorno (5428). Só apresentação e validação de formato: a autoridade
// (papéis, prazos, revisor independente, vigência) é sempre do banco. Nenhum id de usuário entra ou sai daqui.

import { isUuid } from "./opportunities-core.ts";
import { CATEGORY_LABEL, isReportCategory, type ReportCategory } from "./reporting-core.ts";

export const DECISION_KINDS = ["WARNING", "PRECAUTION", "SUSPENSION_7", "SUSPENSION_30", "TERMINATION"] as const;
export type DecisionKind = (typeof DECISION_KINDS)[number];
export const REDUCIBLE_TO = ["WARNING", "SUSPENSION_7", "SUSPENSION_30"] as const;
export type ReduceTo = (typeof REDUCIBLE_TO)[number];
export const GRAVE_CATEGORIES: readonly ReportCategory[] = ["HARASSMENT", "FRAUD", "PERSONAL_DATA"];

export const RATIONALE_MIN = 30;
export const RATIONALE_MAX = 1000;
export const STATEMENT_MIN = 20;
export const STATEMENT_MAX = 1000;
export const PRECAUTION_MAX_DAYS = 7;

export const DECISION_KIND_LABEL: Record<DecisionKind, string> = {
  WARNING: "Advertência",
  PRECAUTION: "Medida cautelar",
  SUSPENSION_7: "Suspensão de 7 dias",
  SUSPENSION_30: "Suspensão de 30 dias",
  TERMINATION: "Encerramento da participação",
};

/** O que cada medida faz, em linguagem do colecionador (só a Rede). */
export const DECISION_KIND_EFFECT: Record<DecisionKind, string> = {
  WARNING: "Nenhuma restrição. Fica registrada por até 24 meses e pode ser considerada se houver nova ocorrência.",
  PRECAUTION:
    "Medida provisória, de até 7 dias, enquanto o caso é analisado. Você continua lendo suas conversas, mas não envia mensagens, não aparece para outros colecionadores e não envia nem aceita solicitações.",
  SUSPENSION_7:
    "Por 7 dias você continua lendo suas conversas, mas não envia mensagens, não aparece para outros colecionadores e não envia nem aceita solicitações.",
  SUSPENSION_30:
    "Por 30 dias você continua lendo suas conversas, mas não envia mensagens, não aparece para outros colecionadores e não envia nem aceita solicitações.",
  TERMINATION:
    "Sua participação na Rede foi encerrada, com os mesmos efeitos de uma saída. Você pode pedir o retorno depois de 12 meses; nada anterior é restaurado.",
};

export const SCOPE_NOTE = "Medidas da Rede não afetam sua conta, seu acervo, suas coleções nem a Pokédex.";

export type DecisionState = "IN_EFFECT" | "ENDED" | "ANNULLED" | "RECORDED";
export const DECISION_STATE_LABEL: Record<DecisionState, string> = {
  IN_EFFECT: "Em vigor",
  ENDED: "Encerrada",
  ANNULLED: "Anulada",
  RECORDED: "Registrada",
};

export type AppealStatus = "PENDING" | "UPHELD" | "REDUCED" | "ANNULLED";
export const APPEAL_STATUS_LABEL: Record<AppealStatus, string> = {
  PENDING: "Em análise",
  UPHELD: "Mantida",
  REDUCED: "Reduzida",
  ANNULLED: "Anulada",
};
export type ReturnStatus = "PENDING" | "GRANTED" | "DENIED";
export const RETURN_STATUS_LABEL: Record<ReturnStatus, string> = { PENDING: "Em análise", GRANTED: "Concedido", DENIED: "Negado" };

export type NoticeKind = "DECISION" | "PRECAUTION_LIFTED" | "APPEAL_RESULT" | "RETURN_RESULT";
export const NOTICE_LABEL: Record<NoticeKind, string> = {
  DECISION: "Nova decisão da moderação",
  PRECAUTION_LIFTED: "Medida cautelar levantada",
  APPEAL_RESULT: "Resultado do pedido de revisão",
  RETURN_RESULT: "Resultado do pedido de retorno",
};

/** Regra do catálogo (DR9). `categories`: categorias de denúncia que a regra enquadra (A1; só no painel do moderador). */
export type Rule = { code: string; version: string; title: string; termsRef: string; summary: string | null; categories: ReportCategory[] };

export type MyDecision = {
  decisionId: string;
  kind: DecisionKind;
  effectiveKind: DecisionKind;
  category: ReportCategory;
  rule: Rule | null;
  /** Fundamentação COMUNICADA (validada no servidor). A interna nunca chega ao colecionador (A3). */
  rationale: string;
  decidedAt: string;
  startsAt: string;
  endsAt: string | null;
  state: DecisionState;
  appealDeadline: string;
  canAppeal: boolean;
  appeal: { status: AppealStatus; filedAt: string; reviewedAt: string | null; reducedTo: ReduceTo | null; reviewRationale: string | null } | null;
  returnAvailableFrom: string | null;
  returnRequest: { status: ReturnStatus; filedAt: string; reviewedAt: string | null; reviewRationale: string | null } | null;
};
export type MyNotice = { noticeId: string; kind: NoticeKind; decisionId: string; createdAt: string; read: boolean };
export type MyDecisionsResult =
  | { kind: "list"; unread: number; notices: MyNotice[]; decisions: MyDecision[] }
  | { kind: "issue"; issue: "FAILED" | "NOT_DEPLOYED" | "UNEXPECTED" };

const isKind = (v: unknown): v is DecisionKind => typeof v === "string" && (DECISION_KINDS as readonly string[]).includes(v);
const str = (v: unknown): string | null => (typeof v === "string" ? v : null);
// Chaves que nunca podem chegar ao colecionador (identidades, caso, evidência, fundamentação interna, reenquadramento).
const FORBIDDEN_KEY = /(^case_id$|_by$|reporter|reported|moderator|reviewer_id|subject|evidence|messages?$|body|^rationale$|^review_rationale$|reclassification|case_categories)/;

function hasForbiddenKey(o: Record<string, unknown>): boolean {
  return Object.keys(o).some((k) => FORBIDDEN_KEY.test(k));
}

function parseRule(raw: unknown): Rule | null {
  if (typeof raw !== "object" || raw === null) return null;
  const r = raw as Record<string, unknown>;
  if (typeof r.code !== "string" || typeof r.version !== "string" || typeof r.title !== "string" || typeof r.terms_ref !== "string") return null;
  return { code: r.code, version: r.version, title: r.title, termsRef: r.terms_ref, summary: str(r.summary),
           categories: (Array.isArray(r.categories) ? r.categories : []).filter(isReportCategory) };
}

/** list_my_moderation_decisions (5428). Forma inesperada ou chave proibida = UNEXPECTED (nada é mostrado). */
export function parseMyDecisions(raw: unknown): MyDecisionsResult {
  if (typeof raw !== "object" || raw === null) return { kind: "issue", issue: "UNEXPECTED" };
  const r = raw as Record<string, unknown>;
  if (r.status !== "OK" || !Array.isArray(r.decisions) || !Array.isArray(r.notices)) return { kind: "issue", issue: "UNEXPECTED" };
  const decisions: MyDecision[] = [];
  for (const x of r.decisions) {
    if (typeof x !== "object" || x === null) return { kind: "issue", issue: "UNEXPECTED" };
    const d = x as Record<string, unknown>;
    if (hasForbiddenKey(d) || !isUuid(d.decision_id) || !isKind(d.kind) || !isKind(d.effective_kind) || !isReportCategory(d.category)
        || typeof d.public_rationale !== "string" || typeof d.decided_at !== "string" || typeof d.state !== "string") {
      return { kind: "issue", issue: "UNEXPECTED" };
    }
    const a = d.appeal as Record<string, unknown> | null;
    const q = d.return as Record<string, unknown> | null;
    if ((a && typeof a === "object" && hasForbiddenKey(a)) || (q && typeof q === "object" && hasForbiddenKey(q))) return { kind: "issue", issue: "UNEXPECTED" };
    decisions.push({
      decisionId: d.decision_id,
      kind: d.kind,
      effectiveKind: d.effective_kind,
      category: d.category,
      rule: parseRule(d.rule),
      rationale: d.public_rationale,
      decidedAt: d.decided_at,
      startsAt: String(d.starts_at ?? d.decided_at),
      endsAt: str(d.ends_at),
      state: (["IN_EFFECT", "ENDED", "ANNULLED", "RECORDED"].includes(d.state) ? d.state : "ENDED") as DecisionState,
      appealDeadline: String(d.appeal_deadline ?? ""),
      canAppeal: d.can_appeal === true,
      appeal: a && typeof a === "object" && typeof a.status === "string"
        ? { status: a.status as AppealStatus, filedAt: String(a.filed_at ?? ""), reviewedAt: str(a.reviewed_at),
            reducedTo: (REDUCIBLE_TO as readonly string[]).includes(String(a.reduced_to)) ? (a.reduced_to as ReduceTo) : null,
            reviewRationale: str(a.public_rationale) }
        : null,
      returnAvailableFrom: str(d.return_available_from),
      returnRequest: q && typeof q === "object" && typeof q.status === "string"
        ? { status: q.status as ReturnStatus, filedAt: String(q.filed_at ?? ""), reviewedAt: str(q.reviewed_at), reviewRationale: str(q.public_rationale) }
        : null,
    });
  }
  const notices: MyNotice[] = [];
  for (const x of r.notices) {
    const n = x as Record<string, unknown>;
    if (typeof x !== "object" || x === null || hasForbiddenKey(n) || !isUuid(n.notice_id) || !isUuid(n.decision_id)
        || !["DECISION", "PRECAUTION_LIFTED", "APPEAL_RESULT", "RETURN_RESULT"].includes(String(n.kind))) {
      return { kind: "issue", issue: "UNEXPECTED" };
    }
    notices.push({ noticeId: n.notice_id, kind: n.kind as NoticeKind, decisionId: n.decision_id, createdAt: String(n.created_at ?? ""), read: n.read === true });
  }
  return { kind: "list", unread: Number(r.unread ?? 0), notices, decisions };
}

/** O recurso ainda pode ser pedido? (o banco decide; isto só esconde o botão fora do prazo). */
export function appealOpen(d: Pick<MyDecision, "canAppeal" | "appealDeadline">, now: Date = new Date()): boolean {
  return d.canAppeal && Date.parse(d.appealDeadline) >= now.getTime();
}

export function returnOpen(d: Pick<MyDecision, "returnAvailableFrom" | "returnRequest">, now: Date = new Date()): boolean {
  if (!d.returnAvailableFrom || d.returnRequest?.status === "PENDING") return false;
  return Date.parse(d.returnAvailableFrom) <= now.getTime();
}

export function validRationale(text: string): boolean {
  const n = text.trim().length;
  return n >= RATIONALE_MIN && n <= RATIONALE_MAX;
}

export function validStatement(text: string): boolean {
  const n = text.trim().length;
  return n >= STATEMENT_MIN && n <= STATEMENT_MAX;
}

/** Resposta das ações do colecionador (recurso e retorno), em linguagem de produto. */
export function memberActionCopy(status: unknown): { tone: "info" | "warning"; text: string } {
  switch (status) {
    case "FILED":
      return { tone: "info", text: "Pedido de revisão enviado. Outra pessoa da moderação vai analisar; a meta é responder em até 5 dias úteis. A medida continua valendo enquanto isso." };
    case "ALREADY_FILED":
      return { tone: "info", text: "Você já pediu revisão desta decisão. Acompanhe o resultado aqui." };
    case "DEADLINE_PASSED":
      return { tone: "warning", text: "O prazo de 15 dias para pedir revisão desta decisão terminou." };
    case "REQUESTED":
      return { tone: "info", text: "Pedido de retorno enviado. A análise é individual; avisaremos o resultado aqui." };
    case "ALREADY_PENDING":
      return { tone: "info", text: "Já existe um pedido de retorno em análise." };
    case "TOO_EARLY":
      return { tone: "warning", text: "O retorno pode ser pedido a partir de 12 meses do encerramento (ou da última análise)." };
    case "NOT_ELIGIBLE":
      return { tone: "warning", text: "Esta decisão não admite pedido de retorno." };
    case "INVALID":
      return { tone: "warning", text: `Explique o pedido com ${STATEMENT_MIN} a ${STATEMENT_MAX} caracteres.` };
    case "NOT_DEPLOYED":
      return { tone: "warning", text: "Esta opção chega com a próxima etapa da Rede." };
    default:
      return { tone: "warning", text: "Não foi possível enviar agora. Tente de novo em instantes." };
  }
}

/** Faixa de restrição (dados do próprio titular em get_my_network_status). */
export function restrictionBanner(r: { kind: "TERMINATION" | "SUSPENSION" | "PRECAUTION"; endsAt: string | null } | null, fmt: (iso: string) => string): string | null {
  if (!r) return null;
  if (r.kind === "TERMINATION") return "Sua participação na Rede foi encerrada pela moderação. Veja a decisão e como pedir revisão em Configurações.";
  const until = r.endsAt ? ` até ${fmt(r.endsAt)}` : "";
  const what = r.kind === "PRECAUTION" ? "Uma medida cautelar limita" : "Uma suspensão limita";
  return `${what} sua participação na Rede${until}. Você pode ler suas conversas e solicitações, mas não enviar. Veja a decisão e como pedir revisão em Configurações.`;
}

// ---------------------------------------------------------------- moderador
export type DecisionOptions = {
  caseStatus: string;
  canDecide: boolean;
  reviewerAvailable: boolean;
  categories: ReportCategory[];
  evidenceConsulted: boolean;
  precautionInCase: boolean;
  precautionRecent: boolean;
  subjectRestricted: boolean;
  rules: Rule[];
  decisions: Array<{ decisionId: string; kind: DecisionKind; effectiveKind: DecisionKind; category: ReportCategory; decidedAt: string;
                     endsAt: string | null; annulled: boolean; inEffect: boolean; mine: boolean; appealStatus: AppealStatus | null; reclassified: boolean }>;
  history: Partial<Record<DecisionKind, number>>;
};

export function parseDecisionOptions(raw: unknown): { kind: "ok"; options: DecisionOptions } | { kind: "issue"; status: string } {
  if (typeof raw !== "object" || raw === null) return { kind: "issue", status: "UNEXPECTED" };
  const r = raw as Record<string, unknown>;
  if (r.status !== "OK") return { kind: "issue", status: String(r.status ?? "UNEXPECTED") };
  if (Object.keys(r).some((k) => /(_by$|_id$|reporter|reported|moderator|nickname)/.test(k))) return { kind: "issue", status: "UNEXPECTED" };
  const decisions: DecisionOptions["decisions"] = [];
  for (const x of Array.isArray(r.decisions) ? r.decisions : []) {
    const d = x as Record<string, unknown>;
    if (typeof x !== "object" || x === null || hasForbiddenKey(d) || !isUuid(d.decision_id) || !isKind(d.kind) || !isKind(d.effective_kind)
        || !isReportCategory(d.category)) return { kind: "issue", status: "UNEXPECTED" };
    decisions.push({ decisionId: d.decision_id, kind: d.kind, effectiveKind: d.effective_kind, category: d.category,
                     decidedAt: String(d.decided_at ?? ""), endsAt: str(d.ends_at), annulled: d.annulled === true, inEffect: d.in_effect === true,
                     mine: d.mine === true, appealStatus: (str(d.appeal_status) as AppealStatus | null), reclassified: d.reclassified === true });
  }
  const history: Partial<Record<DecisionKind, number>> = {};
  if (r.history && typeof r.history === "object") {
    for (const [k, v] of Object.entries(r.history as Record<string, unknown>)) if (isKind(k)) history[k] = Number(v);
  }
  return {
    kind: "ok",
    options: {
      caseStatus: String(r.case_status ?? ""),
      canDecide: r.can_decide === true,
      reviewerAvailable: r.reviewer_available === true,
      categories: (Array.isArray(r.categories) ? r.categories : []).filter(isReportCategory),
      evidenceConsulted: r.evidence_consulted === true,
      precautionInCase: r.precaution_in_case === true,
      precautionRecent: r.precaution_recent === true,
      subjectRestricted: r.subject_restricted === true,
      rules: (Array.isArray(r.rules) ? r.rules : []).map(parseRule).filter((x): x is Rule => x !== null),
      decisions,
      history,
    },
  };
}

/** Medidas que o banco aceitaria agora, para orientar o formulário (o banco confere tudo de novo). */
export function availableKinds(o: Pick<DecisionOptions, "canDecide" | "reviewerAvailable" | "categories" | "evidenceConsulted" | "precautionInCase" | "precautionRecent">): Record<DecisionKind, string | null> {
  const blocked = (why: string | null) => (o.canDecide ? why : "Inicie a apuração do caso para decidir.");
  const noReviewer = o.reviewerAvailable ? null : "Exige um revisor independente disponível (diferente de você e fora das partes).";
  const grave = o.categories.some((c) => GRAVE_CATEGORIES.includes(c));
  return {
    WARNING: blocked(null),
    SUSPENSION_7: blocked(noReviewer),
    SUSPENSION_30: blocked(noReviewer),
    TERMINATION: blocked(noReviewer),
    PRECAUTION: blocked(
      noReviewer
        ?? (!grave ? "Só para assédio ou ameaças, fraude ou dados pessoais relatados no caso." : null)
        ?? (!o.evidenceConsulted ? "Consulte antes a evidência (consulta registrada)." : null)
        ?? (o.precautionInCase ? "Este caso já teve uma medida cautelar." : null)
        ?? (o.precautionRecent ? "Já houve medida cautelar para esta pessoa nos últimos 30 dias." : null),
    ),
  };
}

/**
 * A1: vínculo da decisão com o caso. A regra precisa enquadrar a categoria; categoria fora das denúncias exige
 * reenquadramento fundamentado (e evidência consultada — o banco confere). Cautelar nunca reenquadra.
 */
export function framing(o: Pick<DecisionOptions, "categories" | "rules">, kind: DecisionKind, category: ReportCategory | "", ruleCode: string):
  { ok: boolean; needsReclassification: boolean; problem: string | null } {
  if (!category) return { ok: false, needsReclassification: false, problem: "Escolha a categoria." };
  const rule = o.rules.find((r) => r.code === ruleCode);
  if (!rule) return { ok: false, needsReclassification: false, problem: "Escolha a regra violada." };
  if (!rule.categories.includes(category)) return { ok: false, needsReclassification: false, problem: "Esta regra não enquadra a categoria escolhida." };
  const reported = o.categories.includes(category);
  if (!reported && kind === "PRECAUTION") return { ok: false, needsReclassification: false, problem: "Medida cautelar só para a categoria relatada no caso." };
  return { ok: true, needsReclassification: !reported, problem: null };
}

/** Regras que enquadram a categoria escolhida (A1). */
export function rulesFor(rules: Rule[], category: ReportCategory | ""): Rule[] {
  return category ? rules.filter((r) => r.categories.includes(category)) : rules;
}

export type ReviewItem = {
  type: "APPEAL" | "PRECAUTION" | "RETURN";
  appealId: string | null;
  requestId: string | null;
  decisionId: string;
  caseId: string | null;
  kind: DecisionKind;
  category: ReportCategory;
  rule: Rule | null;
  /** Fundamentação INTERNA (acesso administrativo autorizado) e a COMUNICADA à pessoa afetada. */
  rationale: string;
  publicRationale: string;
  reclassification: string | null;
  decidedAt: string;
  endsAt: string | null;
  statement: string | null;
  dueBy: string;
  history: Partial<Record<DecisionKind, number>>;
};

export function parseReviews(raw: unknown): { kind: "list"; items: ReviewItem[] } | { kind: "issue"; status: string } {
  if (typeof raw !== "object" || raw === null) return { kind: "issue", status: "UNEXPECTED" };
  const r = raw as Record<string, unknown>;
  if (r.status !== "OK" || !Array.isArray(r.items)) return { kind: "issue", status: String(r.status ?? "UNEXPECTED") };
  const items: ReviewItem[] = [];
  for (const x of r.items) {
    const i = x as Record<string, unknown>;
    // Só ids opacos de caso/decisão/recurso/pedido: nenhuma identidade de pessoa.
    if (typeof x !== "object" || x === null || Object.keys(i).some((k) => /(decided_by|created_by|released_by|reporter|reported|subject|user_id|moderator|reviewer|nickname)/.test(k))
        || !["APPEAL", "PRECAUTION", "RETURN"].includes(String(i.type)) || !isUuid(i.decision_id) || !isKind(i.kind) || !isReportCategory(i.category)) {
      return { kind: "issue", status: "UNEXPECTED" };
    }
    const history: Partial<Record<DecisionKind, number>> = {};
    if (i.history && typeof i.history === "object") for (const [k, v] of Object.entries(i.history as Record<string, unknown>)) if (isKind(k)) history[k] = Number(v);
    items.push({
      type: i.type as ReviewItem["type"],
      appealId: isUuid(i.appeal_id) ? i.appeal_id : null,
      requestId: isUuid(i.request_id) ? i.request_id : null,
      decisionId: i.decision_id,
      caseId: isUuid(i.case_id) ? i.case_id : null,
      kind: i.kind,
      category: i.category,
      rule: parseRule(i.rule),
      rationale: String(i.rationale ?? ""),
      publicRationale: String(i.public_rationale ?? ""),
      reclassification: str(i.reclassification),
      decidedAt: String(i.decided_at ?? ""),
      endsAt: str(i.ends_at),
      statement: str(i.statement),
      dueBy: String(i.due_by ?? ""),
      history,
    });
  }
  return { kind: "list", items };
}

/** Respostas das ações do moderador/revisor. */
const PUBLIC_TEXT_REASON: Record<string, string> = {
  LENGTH: `a fundamentação comunicada precisa ter de ${30} a ${1000} caracteres`,
  IDENTIFIER: "a fundamentação comunicada não pode ter ids, e-mails, telefones ou documentos",
  REPORTER_IDENTITY: "a fundamentação comunicada menciona quem denunciou",
  PROTECTED_CONTENT: "a fundamentação comunicada reproduz trecho (12 caracteres ou mais) de mensagens da evidência ou de relatos das denúncias",
  VERIFICATION_LIMIT: "o volume de conteúdo protegido do caso excede o limite de verificação automática; registre a fundamentação pelo procedimento manual",
};

export function moderatorActionCopy(status: unknown): string {
  if (typeof status === "string" && status.startsWith("PUBLIC_TEXT_REJECTED")) {
    const reason = status.split(":")[1] ?? "";
    return `Texto recusado: ${PUBLIC_TEXT_REASON[reason] ?? "a fundamentação comunicada não pode revelar identidades nem conteúdo protegido"}. Descreva a conduta e a regra, sem citar pessoas nem copiar mensagens.`;
  }
  switch (status) {
    case "RULE_CATEGORY_MISMATCH":
      return "A regra escolhida não enquadra esta categoria.";
    case "CATEGORY_NOT_IN_CASE":
      return "Esta categoria não foi relatada no caso: fundamente o reenquadramento (com a evidência consultada) ou use uma categoria relatada.";
    case "DECIDED":
      return "Decisão registrada. A pessoa afetada recebe um aviso privado com a medida, a regra e como pedir revisão.";
    case "NO_REVIEWER":
      return "Não há revisor independente disponível (diferente de você e fora das partes). Suspensões, cautelares e encerramentos ficam indisponíveis.";
    case "NOT_GRAVE":
      return "Medida cautelar só para assédio ou ameaças, fraude ou dados pessoais relatados neste caso.";
    case "EVIDENCE_NOT_CONSULTED":
      return "Consulte a evidência do caso antes de aplicar uma medida cautelar.";
    case "PRECAUTION_EXISTS":
      return "Este caso já teve uma medida cautelar.";
    case "PRECAUTION_RECENT":
      return "Já houve medida cautelar para esta pessoa nos últimos 30 dias: decida o caso de forma definitiva.";
    case "NOT_IN_REVIEW":
      return "Inicie a apuração do caso antes de decidir.";
    case "SUBJECT_UNAVAILABLE":
      return "A conta denunciada foi excluída: não há medida a aplicar.";
    case "INVALID_RULE":
      return "Escolha uma regra do catálogo vigente.";
    case "JUSTIFICATION_REQUIRED":
      return `Fundamente com ${RATIONALE_MIN} a ${RATIONALE_MAX} caracteres (interna e comunicada).`;
    case "SAME_PERSON":
      return "Você decidiu esta medida: a revisão precisa ser feita por outra pessoa.";
    case "NOT_REVIEWER":
      return "Seu usuário não tem a autorização de revisão.";
    case "ALREADY_REVIEWED":
      return "Este item já foi revisto.";
    case "NOT_IN_EFFECT":
      return "Esta medida cautelar não está mais em vigor.";
    case "MAINTAINED":
    case "LIFTED":
    case "UPHELD":
    case "REDUCED":
    case "ANNULLED":
    case "GRANTED":
    case "DENIED":
      return "Revisão registrada. A pessoa afetada recebe um aviso privado com o resultado.";
    case "HELD":
      return "Preservação registrada com prazo de reavaliação.";
    case "HOLD_ACTIVE":
      return "Já existe uma preservação vigente neste caso.";
    case "HOLD_LIMIT":
      return "Limite de preservações excepcionais deste caso atingido.";
    case "RELEASED":
      return "Preservação encerrada.";
    case "NOT_FOUND":
      return "Não disponível para você (item inexistente ou você é parte do caso).";
    case "INVALID":
      return "Dados inválidos.";
    case "NOT_DEPLOYED":
      return "Esta opção chega com a próxima etapa da Rede.";
    default:
      return "Não foi possível concluir agora.";
  }
}

export function categoryLabel(c: ReportCategory): string {
  return CATEGORY_LABEL[c];
}
