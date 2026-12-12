// CI-04a-UI-01 — Troca de Cartas (Conexão Inteligente; R2-D01: nome editorial da página "Oportunidades"): regras puras
// da interface (sem rede, sem banco). Identificadores técnicos ("opportunities") mantidos de propósito.
//
// A autoridade é a fundação 5422 (funções públicas get_my_wishlist_opportunities, hide_/unhide_my_wishlist_opportunity,
// list_my_hidden_wishlist_opportunities). Este módulo só:
//   - decide quem VÊ o item e a página (UI-D01: participante efetivo e adulto; não substitui a checagem do banco);
//   - normaliza o filtro de condição (D-21/D-32: os seis códigos canônicos, rótulos de C-229);
//   - lê as respostas da 5422 de forma ESTRITA: só os campos de D-28 passam; qualquer chave fora do contrato faz a
//     resposta inteira ser recusada (nada inesperado chega à tela);
//   - traduz cada status em texto para o colecionador (sem códigos técnicos).

import { CARD_CONDITION_CODES, type CardConditionCode, cardConditionLabel, isCardConditionCode } from "../colecoes/card-condition.ts";

// ---- acesso (UI-D01) ----

/** O mínimo do estado da Rede (get_my_network_status, 5409) que decide o acesso. */
export type NetworkAccessInput = { status: string; eligible: boolean } | null;
/** O mínimo do cadastro geral (get_my_platform_status, 5413/5414): capacidade "Rede" = adulto. */
export type PlatformAccessInput = { capabilities: { network: boolean } } | null;

/**
 * Participante efetivo da Rede: participação ACTIVE (derivada — REQUIRES_ATTENTION não conta), elegível pela 5409
 * e com a capacidade "Rede" do cadastro geral (só adultos, 5414). É o mesmo recorte da 5422 (o interessado precisa
 * estar ACTIVE, elegível e adulto). Leitura indisponível = sem acesso. Não depende da descoberta estar aberta.
 */
export function canSeeOpportunities(network: NetworkAccessInput, platform: PlatformAccessInput): boolean {
  if (!network || !platform) return false;
  return network.status === "ACTIVE" && network.eligible === true && platform.capabilities.network === true;
}

// ---- listagem da página (R2-D02) ----

/**
 * O que a grade de Troca de Cartas pode mostrar. R2-D02: só cartas com correspondência real identificada de forma
 * autorizada — nunca a Lista de desejos inteira. A 5422 não expõe nenhuma leitura "cartas com correspondência" sem
 * nova consulta de matching (as tabelas da 5422 não têm privilégio para o app; as funções públicas consultam UMA
 * entrada por chamada, consomem D-27 e devolvem DISCOVERY_CLOSED com a Rede fechada). Logo:
 *   - descoberta fechada (`discovery_open` de get_my_network_status, 5409 — sem consulta de matching) → CLOSED;
 *   - descoberta aberta → NO_SOURCE (falta a capacidade de listagem; decisão pendente, contrato §21.16).
 * Nenhum dos dois estados afirma que não existem possibilidades de troca.
 */
export type TradeListing = { kind: "CLOSED" } | { kind: "NO_SOURCE" };

/**
 * Antes de qualquer leitura: com a descoberta fechada a página não chama nada (CLOSED). Com a descoberta aberta, a
 * página lê list_my_trade_cards (5423, CI-04a-R3); se a 5423 ainda não estiver implantada, a leitura cai em NO_SOURCE.
 */
export function tradeListing(network: { discoveryOpen: boolean } | null): TradeListing | { kind: "READ" } {
  return network?.discoveryOpen === true ? { kind: "READ" } : { kind: "CLOSED" };
}

// ---- list_my_trade_cards (5423, CI-04a-R3) ----

/** Uma carta da página Troca de Cartas: SÓ dados da própria entrada da Lista de desejos e do catálogo. */
export type TradeCardRow = {
  entryId: string;
  cardVariantId: string;
  cardName: string;
  collectorNumber: string | null;
  collectorTotal: number | null;
  cardSetCode: string;
  cardSetName: string;
  variantLabel: string | null;
  variantAvailable: boolean;
  languageCode: string | null;
  imagePathPt: string | null;
  imagePathEn: string | null;
};

export type TradeCardsResult =
  | { kind: "cards"; cards: TradeCardRow[]; hasMore: boolean }
  | { kind: "state"; state: OpportunityUiState; retryAfterSeconds: null }
  | { kind: "no-source" };

export const TRADE_CARDS_PAGE_SIZE = 60;

const TRADE_CARD_KEYS = [
  "entry_id",
  "card_variant_id",
  "card_name",
  "collector_number",
  "collector_total",
  "card_set_code",
  "card_set_name",
  "variant_label",
  "variant_available",
  "language_code",
  "image_path_pt",
  "image_path_en",
] as const;

function optText(v: unknown): v is string | null {
  return v === null || (typeof v === "string" && v.length <= 300);
}

/**
 * Resposta de list_my_trade_cards, lida de forma ESTRITA: só as 12 chaves da própria entrada e do catálogo; qualquer
 * chave a mais (apelido, dono, ref, área, contagem…) ou forma inesperada recusa a resposta inteira (nada é exibido).
 */
export function parseTradeCardsResponse(raw: unknown): TradeCardsResult {
  if (!isObject(raw)) return UNEXPECTED;
  if (raw.status !== "OK") {
    const st = parseState(raw);
    return st && st.state !== "RATE_LIMITED" && st.state !== "DAILY_LIMIT" ? { ...st, retryAfterSeconds: null } : UNEXPECTED;
  }
  if (!exactKeys(raw, ["status", "entries", "has_more"]) || typeof raw.has_more !== "boolean" || !Array.isArray(raw.entries)) return UNEXPECTED;
  if (raw.entries.length > TRADE_CARDS_PAGE_SIZE) return UNEXPECTED;
  const out: TradeCardRow[] = [];
  const seen = new Set<string>();
  for (const it of raw.entries) {
    if (!isObject(it) || !exactKeys(it, TRADE_CARD_KEYS)) return UNEXPECTED;
    if (!isUuid(it.entry_id) || !isUuid(it.card_variant_id) || seen.has(it.entry_id)) return UNEXPECTED;
    if (!nonEmpty(it.card_name, 300) || !nonEmpty(it.card_set_code, 40) || !nonEmpty(it.card_set_name, 300)) return UNEXPECTED;
    if (!optText(it.collector_number) || !optText(it.variant_label) || !optText(it.language_code)) return UNEXPECTED;
    if (!optText(it.image_path_pt) || !optText(it.image_path_en) || typeof it.variant_available !== "boolean") return UNEXPECTED;
    if (!(it.collector_total === null || (typeof it.collector_total === "number" && Number.isInteger(it.collector_total)))) return UNEXPECTED;
    seen.add(it.entry_id);
    out.push({
      entryId: it.entry_id,
      cardVariantId: it.card_variant_id,
      cardName: it.card_name,
      collectorNumber: it.collector_number,
      collectorTotal: it.collector_total as number | null,
      cardSetCode: it.card_set_code,
      cardSetName: it.card_set_name,
      variantLabel: it.variant_label,
      variantAvailable: it.variant_available,
      languageCode: it.language_code,
      imagePathPt: it.image_path_pt,
      imagePathEn: it.image_path_en,
    });
  }
  return { kind: "cards", cards: out, hasMore: raw.has_more };
}

/** Função ainda não implantada no LIVE (PostgREST PGRST202 / Postgres 42883): a listagem não existe — não é "vazio". */
export function tradeCardsFromError(error: { code?: string | null } | null): TradeCardsResult {
  if (error && (error.code === "PGRST202" || error.code === "42883")) return { kind: "no-source" };
  return { kind: "state", state: "FAILED", retryAfterSeconds: null };
}

/**
 * Nenhuma carta listada: verdade sobre as BUSCAS RECENTES do colecionador, não sobre a Rede inteira (R3 §5).
 */
export const NO_RECENT_TRADES_COPY: StateCopy = {
  tone: "info",
  title: "Nenhuma troca encontrada nas suas buscas recentes",
  text:
    "Aqui aparecem as cartas da sua Lista de desejos em que uma busca sua, nas últimas 24 horas, encontrou alguém " +
    "com a carta disponível — e que continuam disponíveis. Use Buscar troca nas cartas da sua Lista de desejos.",
};

export const LISTING_CLOSED_COPY: StateCopy = {
  tone: "closed",
  title: "A identificação de possibilidades de troca ainda não está disponível",
  text:
    "Você participa da Rede, mas a busca por outros colecionadores ainda está fechada. Quando for liberada, aparecerão aqui " +
    "só as cartas da sua Lista de desejos para as quais houver troca possível. Enquanto isso, ninguém vê as suas cartas " +
    "nem a sua Lista de desejos.",
};

export const LISTING_NO_SOURCE_COPY: StateCopy = {
  tone: "info",
  title: "A lista de cartas com troca possível ainda não está disponível",
  text: "A busca na Rede está aberta, mas esta página ainda não consegue reunir as cartas com troca identificada. Nada foi consultado.",
};

// ---- filtro de condição (D-21, D-32) ----

export type ConditionOption = { code: CardConditionCode; short: string; name: string; label: string };

/** As seis condições canônicas, na ordem canônica, com os rótulos de C-229 (Mint incluído). */
export function opportunityConditionOptions(): ConditionOption[] {
  return CARD_CONDITION_CODES.map((code) => {
    const l = cardConditionLabel(code);
    if (!l) throw new Error(`condição sem rótulo: ${code}`);
    return { code, short: l.short, name: l.name, label: l.label };
  });
}

/**
 * Argumento `p_conditions` da 5422: nenhuma marcada ou todas marcadas = `null` (semântica homologada: todas as
 * condições); senão, os códigos canônicos marcados, sem repetição, na ordem canônica. Valor fora da escala é
 * descartado — nunca vira rótulo nem código inventado.
 */
export function conditionsArgument(selected: readonly unknown[]): CardConditionCode[] | null {
  const set = new Set(selected.filter(isCardConditionCode));
  if (set.size === 0 || set.size === CARD_CONDITION_CODES.length) return null;
  return CARD_CONDITION_CODES.filter((code) => set.has(code));
}

// ---- respostas da 5422 ----

export const OPPORTUNITY_LIMIT = 5;

export const OPPORTUNITY_STATUSES = [
  "OK",
  "DISCOVERY_CLOSED",
  "NOT_PARTICIPANT",
  "PREPARING",
  "PAUSED",
  "LEFT",
  "REQUIRES_ATTENTION",
  "NOT_ELIGIBLE",
  "NO_AUTHORIZATION",
  "ENTRY_NOT_FOUND",
  "NOT_FOUND",
  "RATE_LIMITED",
  "DAILY_LIMIT",
] as const;
export type OpportunityStatus = (typeof OPPORTUNITY_STATUSES)[number];
/** Estados da tela além dos status do banco: resposta fora do contrato e falha de chamada. */
export type OpportunityUiState = Exclude<OpportunityStatus, "OK"> | "UNEXPECTED" | "FAILED";

export const PROXIMITY_BANDS = ["SAME_CITY", "UP_TO_25", "UP_TO_50", "UP_TO_100", "UP_TO_250", "OVER_250"] as const;
export type ProximityBand = (typeof PROXIMITY_BANDS)[number];

export type OpportunityArea =
  | { level: "MUNICIPALITY"; municipality: string; uf: string }
  | { level: "IMMEDIATE_REGION"; region: string; uf: string }
  | { level: "UF"; uf: string }
  | { level: "COUNTRY"; country: "BR" }
  | { level: "WITHIN_REACH" };

/** Uma oportunidade — exatamente os campos de D-28 (carta e variante vêm da própria entrada do desejo). */
export type Opportunity = {
  /** Identificador opaco (por interessado + variante + dono), usado só para ocultar. */
  ref: string;
  nickname: string;
  language: string;
  bestCondition: CardConditionCode;
  proximityBand: ProximityBand | null;
  area: OpportunityArea;
};

export type HiddenOpportunity = { ref: string; nickname: string; hiddenAt: string };

export type OpportunityQueryResult =
  | { kind: "results"; opportunities: Opportunity[]; moreLater: boolean }
  | { kind: "state"; state: OpportunityUiState; retryAfterSeconds: number | null };

export type HideResult =
  | { kind: "hidden"; replacements: Opportunity[]; moreLater: boolean }
  | { kind: "state"; state: OpportunityUiState; retryAfterSeconds: number | null };

export type UnhideResult = { kind: "unhidden" } | { kind: "state"; state: OpportunityUiState; retryAfterSeconds: number | null };

export type HiddenListResult =
  | { kind: "hidden-list"; hidden: HiddenOpportunity[] }
  | { kind: "state"; state: OpportunityUiState; retryAfterSeconds: number | null };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const UF = /^[A-Z]{2}$/;

export function isUuid(value: unknown): value is string {
  return typeof value === "string" && UUID.test(value);
}

function isObject(v: unknown): v is Record<string, unknown> {
  return !!v && typeof v === "object" && !Array.isArray(v);
}

/** Chaves exatamente iguais ao conjunto permitido (nem a mais, nem a menos). */
function exactKeys(o: Record<string, unknown>, allowed: readonly string[]): boolean {
  const keys = Object.keys(o);
  return keys.length === allowed.length && keys.every((k) => allowed.includes(k));
}

function nonEmpty(v: unknown, max = 120): v is string {
  return typeof v === "string" && v.trim() !== "" && v.length <= max;
}

export function parseArea(raw: unknown): OpportunityArea | null {
  if (!isObject(raw) || typeof raw.level !== "string") return null;
  switch (raw.level) {
    case "MUNICIPALITY":
      return exactKeys(raw, ["level", "municipality", "uf"]) && nonEmpty(raw.municipality) && typeof raw.uf === "string" && UF.test(raw.uf)
        ? { level: "MUNICIPALITY", municipality: raw.municipality, uf: raw.uf }
        : null;
    case "IMMEDIATE_REGION":
      return exactKeys(raw, ["level", "region", "uf"]) && nonEmpty(raw.region) && typeof raw.uf === "string" && UF.test(raw.uf)
        ? { level: "IMMEDIATE_REGION", region: raw.region, uf: raw.uf }
        : null;
    case "UF":
      return exactKeys(raw, ["level", "uf"]) && typeof raw.uf === "string" && UF.test(raw.uf) ? { level: "UF", uf: raw.uf } : null;
    case "COUNTRY":
      return exactKeys(raw, ["level", "country"]) && raw.country === "BR" ? { level: "COUNTRY", country: "BR" } : null;
    case "WITHIN_REACH":
      return exactKeys(raw, ["level"]) ? { level: "WITHIN_REACH" } : null;
    default:
      return null;
  }
}

const OPPORTUNITY_KEYS = ["ref", "nickname", "language", "best_condition", "proximity_band", "area"] as const;

/** Uma oportunidade da 5422; qualquer chave além de D-28 (ou valor fora do contrato) → `null`. */
export function parseOpportunity(raw: unknown): Opportunity | null {
  if (!isObject(raw) || !exactKeys(raw, OPPORTUNITY_KEYS)) return null;
  if (!isUuid(raw.ref) || !nonEmpty(raw.nickname, 40) || !nonEmpty(raw.language, 16) || !isCardConditionCode(raw.best_condition)) return null;
  const band = raw.proximity_band;
  if (band !== null && !(typeof band === "string" && (PROXIMITY_BANDS as readonly string[]).includes(band))) return null;
  const area = parseArea(raw.area);
  if (!area) return null;
  return {
    ref: raw.ref,
    nickname: raw.nickname,
    language: raw.language,
    bestCondition: raw.best_condition,
    proximityBand: (band as ProximityBand | null) ?? null,
    area,
  };
}

function parseList(raw: unknown): Opportunity[] | null {
  if (!Array.isArray(raw) || raw.length > OPPORTUNITY_LIMIT) return null;
  const out: Opportunity[] = [];
  const seen = new Set<string>();
  for (const item of raw) {
    const o = parseOpportunity(item);
    if (!o || seen.has(o.ref)) return null;
    seen.add(o.ref);
    out.push(o);
  }
  return out;
}

/** Status que não é OK: estado de tela (com espera aproximada só nos limites). */
function parseState(o: Record<string, unknown>): { kind: "state"; state: OpportunityUiState; retryAfterSeconds: number | null } | null {
  const status = o.status;
  if (typeof status !== "string" || status === "OK" || !(OPPORTUNITY_STATUSES as readonly string[]).includes(status)) return null;
  const limited = status === "RATE_LIMITED" || status === "DAILY_LIMIT";
  if (limited) {
    if (!exactKeys(o, ["status", "retry_after_seconds"])) return null;
    const r = o.retry_after_seconds;
    if (typeof r !== "number" || !Number.isInteger(r) || r < 1) return null;
    return { kind: "state", state: status as OpportunityUiState, retryAfterSeconds: r };
  }
  if (!exactKeys(o, ["status"])) return null;
  return { kind: "state", state: status as OpportunityUiState, retryAfterSeconds: null };
}

const UNEXPECTED = { kind: "state", state: "UNEXPECTED", retryAfterSeconds: null } as const;

/** Resposta de get_my_wishlist_opportunities. Forma fora do contrato → estado UNEXPECTED (nada é exibido). */
export function parseQueryResponse(raw: unknown): OpportunityQueryResult {
  if (!isObject(raw)) return UNEXPECTED;
  if (raw.status !== "OK") return parseState(raw) ?? UNEXPECTED;
  if (!exactKeys(raw, ["status", "opportunities", "more_later"]) || typeof raw.more_later !== "boolean") return UNEXPECTED;
  const list = parseList(raw.opportunities);
  return list ? { kind: "results", opportunities: list, moreLater: raw.more_later } : UNEXPECTED;
}

/** Resposta de hide_my_wishlist_opportunity: reposição vem na mesma operação (C2). */
export function parseHideResponse(raw: unknown): HideResult {
  if (!isObject(raw)) return UNEXPECTED;
  if (raw.status !== "OK") return parseState(raw) ?? UNEXPECTED;
  if (!exactKeys(raw, ["status", "hidden", "replacements", "more_later"]) || raw.hidden !== true || typeof raw.more_later !== "boolean") {
    return UNEXPECTED;
  }
  const list = parseList(raw.replacements);
  return list ? { kind: "hidden", replacements: list, moreLater: raw.more_later } : UNEXPECTED;
}

export function parseUnhideResponse(raw: unknown): UnhideResult {
  if (!isObject(raw)) return UNEXPECTED;
  if (raw.status !== "OK") return parseState(raw) ?? UNEXPECTED;
  return exactKeys(raw, ["status"]) ? { kind: "unhidden" } : UNEXPECTED;
}

export function parseHiddenListResponse(raw: unknown): HiddenListResult {
  if (!isObject(raw)) return UNEXPECTED;
  if (raw.status !== "OK") return parseState(raw) ?? UNEXPECTED;
  if (!exactKeys(raw, ["status", "hidden"]) || !Array.isArray(raw.hidden)) return UNEXPECTED;
  const out: HiddenOpportunity[] = [];
  for (const h of raw.hidden) {
    if (!isObject(h) || !exactKeys(h, ["ref", "nickname", "hidden_at"]) || !isUuid(h.ref) || !nonEmpty(h.nickname, 40)) return UNEXPECTED;
    if (typeof h.hidden_at !== "string" || Number.isNaN(Date.parse(h.hidden_at))) return UNEXPECTED;
    out.push({ ref: h.ref, nickname: h.nickname, hiddenAt: h.hidden_at });
  }
  return { kind: "hidden-list", hidden: out };
}

/**
 * Erro da chamada (PostgREST/RPC): sessão expirada (28000), condição inválida (22023), função ausente ou falha de
 * rede — todos viram FAILED na tela, sem código técnico. Nenhum erro é interpretado como ausência de oportunidades.
 */
export function stateFromError(): OpportunityUiState {
  return "FAILED";
}

// ---- textos (linguagem do colecionador; nada de código técnico) ----

export type StateCopy = { tone: "closed" | "info" | "warning" | "error"; title: string; text: string };

/** Tempo aproximado de espera, sem prometer horário. */
export function waitLabel(seconds: number | null): string {
  if (seconds === null) return "mais tarde";
  if (seconds < 90) return "em cerca de 1 minuto";
  const minutes = Math.round(seconds / 60);
  if (minutes < 90) return `em cerca de ${minutes} minutos`;
  const hours = Math.round(minutes / 60);
  return hours <= 1 ? "em cerca de 1 hora" : `em cerca de ${hours} horas`;
}

export function stateCopy(state: OpportunityUiState, retryAfterSeconds: number | null = null): StateCopy {
  switch (state) {
    case "DISCOVERY_CLOSED":
      return {
        tone: "closed",
        title: "A identificação de possibilidades de troca ainda não está disponível",
        text:
          "Participar da Rede não libera, por enquanto, a busca por outros colecionadores. Enquanto a busca estiver fechada, " +
          "nenhum colecionador tem os dados revelados por aqui e a sua Lista de desejos não é mostrada a ninguém.",
      };
    case "NOT_PARTICIPANT":
    case "LEFT":
      return {
        tone: "info",
        title: "Troca de Cartas é para participantes da Rede",
        text: "Ative sua participação na Rede de Conexão Inteligente em Configurações para usar esta página.",
      };
    case "PREPARING":
      return {
        tone: "info",
        title: "Sua participação ainda está em preparação",
        text: "Conclua a ativação da sua participação na Rede em Configurações.",
      };
    case "PAUSED":
      return {
        tone: "info",
        title: "Sua participação na Rede está pausada",
        text: "Com a participação pausada, nenhuma troca é consultada. Retome em Configurações quando quiser.",
      };
    case "REQUIRES_ATTENTION":
    case "NOT_ELIGIBLE":
      return {
        tone: "warning",
        title: "Sua participação precisa de atenção",
        text: "Falta algum requisito da Rede (por exemplo, um documento atualizado ou a localização). Confira em Configurações.",
      };
    case "NO_AUTHORIZATION":
      return {
        tone: "info",
        title: "Falta autorizar o uso da sua Lista de desejos",
        text:
          "A Troca de Cartas usa as cartas da sua Lista de desejos somente com a sua autorização. " +
          "Você pode ativá-la em Configurações, na seção da Rede, e retirá-la quando quiser.",
      };
    case "ENTRY_NOT_FOUND":
      return {
        tone: "warning",
        title: "Esta carta não está mais na sua Lista de desejos",
        text: "Atualize a página para ver a sua lista atual.",
      };
    case "NOT_FOUND":
      return {
        tone: "warning",
        title: "Este colecionador não aparece mais para esta carta",
        text: "Faça uma nova consulta para ver as sugestões atuais desta carta.",
      };
    case "RATE_LIMITED":
      return {
        tone: "warning",
        title: "Muitas consultas em pouco tempo",
        text: `Para proteger todos os participantes, as consultas têm um ritmo máximo. Tente de novo ${waitLabel(retryAfterSeconds)}.`,
      };
    case "DAILY_LIMIT":
      return {
        tone: "warning",
        title: "Você atingiu o limite diário de consultas",
        text: `As consultas voltam a ficar disponíveis ${waitLabel(retryAfterSeconds)}. Nenhum dado foi revelado nesta tentativa.`,
      };
    case "UNEXPECTED":
      return {
        tone: "error",
        title: "Não foi possível mostrar o resultado",
        text: "A resposta chegou num formato inesperado e, por segurança, nada foi exibido. Tente de novo mais tarde.",
      };
    case "FAILED":
      return {
        tone: "error",
        title: "Não foi possível consultar agora",
        text: "Verifique sua conexão e tente de novo.",
      };
  }
}

/** Sem resultados (status OK, lista vazia). */
export const NO_RESULTS_COPY: StateCopy = {
  tone: "info",
  title: "Nenhuma troca possível para esta carta agora",
  text: "Nenhum participante elegível tem esta variante disponível dentro do alcance de vocês, com as condições escolhidas.",
};

/** Sem saldo de novas sugestões na janela (C2/D-27): aviso honesto, sem números. */
export const MORE_LATER_COPY = "Novas sugestões para esta carta aparecem mais tarde.";

const BAND_LABEL: Readonly<Record<ProximityBand, string>> = {
  SAME_CITY: "Na mesma cidade",
  UP_TO_25: "Até 25 km",
  UP_TO_50: "Até 50 km",
  UP_TO_100: "Até 100 km",
  UP_TO_250: "Até 250 km",
  OVER_250: "Mais de 250 km",
};

export function proximityLabel(band: ProximityBand | null): string | null {
  return band ? BAND_LABEL[band] : null;
}

export function areaLabel(area: OpportunityArea): string {
  switch (area.level) {
    case "MUNICIPALITY":
      return `${area.municipality} · ${area.uf}`;
    case "IMMEDIATE_REGION":
      return `Região de ${area.region} · ${area.uf}`;
    case "UF":
      return area.uf;
    case "COUNTRY":
      return "Brasil";
    case "WITHIN_REACH":
      return "Dentro do seu alcance";
  }
}

const LANGUAGE_LABEL: Readonly<Record<string, string>> = { "pt-BR": "Português", en: "Inglês" };

export function opportunityLanguageLabel(code: string): string {
  return LANGUAGE_LABEL[code] ?? code;
}
