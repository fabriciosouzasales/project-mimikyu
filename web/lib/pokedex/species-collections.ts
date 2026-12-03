import { GENERATION_PARAM, JUMP_PARAM, type PokedexPosition, isPokedexCollection } from "../colecoes/pokedex.ts";
import { myPokedexCollectionHref } from "./my-collection.ts";

/**
 * Pokédex P9-1 — "Nas minhas Pokédex" (P9-02 + P9-03), núcleo PURO.
 *
 * Na ficha de uma espécie, uma linha por coleção Pokédex PRÓPRIA (D3) com a situação da espécie
 * nela, lida da 5204 (`get_my_pokedex_positions`) — a mesma fonte e a mesma precedência da grade,
 * de "Meu progresso" e de "O que falta" (P8-B). O frontend não classifica nada: só traduz o
 * `acervo_state` da 5204. Conquista = posição satisfeita (OWNED), nunca "exemplar na coleção" (D5).
 *
 * Sem posição devolvida (leitura bem-sucedida) = a geração está fora do objetivo da coleção —
 * distinto de falha de leitura. A conquista contextual (D6) leva à posição na coleção com um sinal
 * explícito (`?conquistar=1`) que só abre o painel existente (5208/5210); nada é vinculado aqui.
 */

/** Sinal de intenção de conquista (D6): só ele abre o painel; `?geracao=&n=` sozinho só destaca. */
export const CONQUER_PARAM = "conquistar";

export type SpeciesInCollection =
  | { kind: "conquered"; representative: PokedexPosition["representative"]; copiesInCollection: number }
  | { kind: "ready"; free: number }
  | { kind: "elsewhere"; elsewhere: number }
  | { kind: "none" }
  | { kind: "outside" }
  | { kind: "error" };

/** 5204 → situação da espécie. `read === null` = falha de leitura; `position === null` = fora do objetivo. */
export function speciesStateFromPosition(read: { position: PokedexPosition | null } | null): SpeciesInCollection {
  if (read === null) return { kind: "error" };
  const position = read.position;
  if (position === null) return { kind: "outside" };
  switch (position.state) {
    case "OWNED":
      return { kind: "conquered", representative: position.representative, copiesInCollection: position.copiesInCollection };
    case "AVAILABLE":
      return { kind: "ready", free: position.copiesAvailable };
    case "ELSEWHERE":
      return { kind: "elsewhere", elsewhere: position.copiesElsewhere };
    default:
      return { kind: "none" };
  }
}

export type OwnedPokedex = { id: string; name: string; archived: boolean };

/**
 * Coleções Pokédex PRÓPRIAS (D3): ativas primeiro, depois arquivadas (só consulta), na ordem da
 * Biblioteca. Compartilhadas nunca entram — esta lista vem só de `get_my_collections`.
 */
export function ownedPokedexCollections(
  owned: readonly { id: string; name: string; completionPolicy: string | null; lifecycleStatus: string }[],
): OwnedPokedex[] {
  const seen = new Set<string>();
  const active: OwnedPokedex[] = [];
  const archived: OwnedPokedex[] = [];
  for (const item of owned) {
    if (!isPokedexCollection(item) || seen.has(item.id)) continue;
    seen.add(item.id);
    (item.lifecycleStatus === "ACTIVE" ? active : archived).push({ id: item.id, name: item.name, archived: item.lifecycleStatus !== "ACTIVE" });
  }
  return [...active, ...archived];
}

/** Posição da espécie na coleção (módulo Pokédex): `?geracao=G&n=N`, e `&conquistar=1` só na ação. */
export function speciesPositionHref(collectionId: string, generationCode: string, nationalNumber: number, conquer: boolean): string {
  const params = new URLSearchParams();
  params.set(GENERATION_PARAM, generationCode);
  params.set(JUMP_PARAM, String(nationalNumber));
  if (conquer) params.set(CONQUER_PARAM, "1");
  return `${myPokedexCollectionHref(collectionId)}?${params.toString()}`;
}

type Params = Record<string, string | string[] | undefined>;

/** `?conquistar=1` junto com um número `?n=` válido. Qualquer outro valor = navegação comum. */
export function parseConquerIntent(params: Params): boolean {
  const raw = Array.isArray(params[CONQUER_PARAM]) ? params[CONQUER_PARAM][0] : params[CONQUER_PARAM];
  return raw === "1";
}

const N = new Intl.NumberFormat("pt-BR");

/** "1 exemplar" / "3 exemplares" — sempre exemplares físicos (D5), nunca "cartas". */
export function copiesText(count: number): string {
  return `${N.format(count)} ${count === 1 ? "exemplar" : "exemplares"}`;
}

/** Frase da situação (texto único para tela e leitor de tela). */
export function speciesStateText(state: SpeciesInCollection, generationLabel: string): string {
  switch (state.kind) {
    case "conquered":
      return state.representative ? `Conquistada com ${state.representative.cardName}` : "Conquistada";
    case "ready":
      return `Pronta para conquistar: ${copiesText(state.free)} ${state.free === 1 ? "livre" : "livres"} no acervo`;
    case "elsewhere":
      return state.elsewhere === 1
        ? "Você tem 1 exemplar, mas ele está em outra coleção"
        : `Você tem ${copiesText(state.elsewhere)}, mas todos estão em outras coleções`;
    case "none":
      return "Nenhum exemplar desta espécie no acervo";
    case "outside":
      return `Fora do objetivo desta coleção (${generationLabel} não incluída)`;
    default:
      return "Não foi possível ler esta coleção agora";
  }
}
