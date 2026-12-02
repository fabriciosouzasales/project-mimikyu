import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  type MissingPosition,
  type MissingTypes,
  SITUATIONS,
  appendPage,
  copiesLine,
  countsConsistent,
  countsFor,
  emptyListText,
  missingCardLabel,
  pickTypes,
  heldUnlinkedSummary,
  hiddenArchived,
  missingHref,
  nextMissingOffset,
  othersAccessibleLabel,
  othersOverflow,
  parseMissingGeneration,
  parseMissingPage,
  parseMissingSummary,
  parseSituation,
  situationCount,
  unidentifiedNotice,
} from "./missing.ts";

/** P8-B — interface sobre 5399/5400. Linhas no formato real das funções (LIVE 2026-11-29). */

const CID = "01352192-af60-4f97-9394-4dc5b5418bcc";

function gen(code: string, ordinal: number, total: number, owned: number, av: number, el: number, held = 0) {
  const missing = total - owned;
  return {
    row_kind: "GENERATION", generation_code: code, generation_ordinal: ordinal, scope_total: total, owned_count: owned,
    missing_count: missing, available_count: av, elsewhere_count: el, not_found_count: missing - av - el,
    held_unlinked_count: held, unidentified_copies: null, unidentified_cards: null,
  };
}

const GENS = [gen("GENERATION_I", 1, 151, 107, 0, 3), gen("GENERATION_VI", 6, 72, 0, 58, 10, 1)];
const SCOPE = {
  row_kind: "SCOPE", generation_code: null, generation_ordinal: null, scope_total: 223, owned_count: 107, missing_count: 116,
  available_count: 58, elsewhere_count: 13, not_found_count: 45, held_unlinked_count: 1, unidentified_copies: 212, unidentified_cards: 88,
};

test("5399 → resumo: linha de escopo, gerações em ordem, D4 só do escopo", () => {
  const s = parseMissingSummary([GENS[1], SCOPE, GENS[0]]);
  assert.ok(s && s !== "invalid");
  assert.equal(s.scope.missing, 116);
  assert.deepEqual(s.generations.map((g) => g.code), ["GENERATION_I", "GENERATION_VI"]);
  assert.equal(s.unidentifiedCopies, 212);
  assert.equal(s.unidentifiedCards, 88);
  assert.equal(s.generations[1]?.title, "Geração VI");
});

test("soma das três situações = faltantes; conquistados + faltantes = escopo", () => {
  const s = parseMissingSummary([...GENS, SCOPE]);
  assert.ok(s && s !== "invalid");
  for (const c of [s.scope, ...s.generations]) {
    assert.equal(c.available + c.elsewhere + c.notFound, c.missing);
    assert.ok(countsConsistent(c));
  }
});

test("resumo incoerente é falha, nunca zero", () => {
  assert.equal(parseMissingSummary([...GENS]), "invalid"); // sem SCOPE
  assert.equal(parseMissingSummary([...GENS, { ...SCOPE, available_count: 59 }]), "invalid"); // soma não fecha
  assert.equal(parseMissingSummary([...GENS, { ...SCOPE, missing_count: 117, not_found_count: 46, scope_total: 224 }]), "invalid"); // SCOPE ≠ soma
  assert.equal(parseMissingSummary([{ ...GENS[0], unidentified_copies: 5 }, GENS[1], SCOPE]), "invalid"); // D4 em geração
  assert.equal(parseMissingSummary("x"), "invalid");
  assert.equal(parseMissingSummary([]), null); // arquivada / alheia: indisponível, não zero
});

test("filtros na URL: situação e geração; inválidos caem no padrão", () => {
  assert.equal(parseSituation({ situacao: "outra-colecao" }), "ELSEWHERE");
  assert.equal(parseSituation({ situacao: "sem-carta" }), "NOT_FOUND");
  assert.equal(parseSituation({ situacao: "OWNED" }), "AVAILABLE");
  assert.equal(parseSituation({}), "AVAILABLE");
  assert.equal(parseMissingGeneration({ geracao: "GENERATION_VI" }), "GENERATION_VI");
  assert.equal(parseMissingGeneration({ geracao: "x';--" }), null);
  assert.equal(missingHref(CID, "ELSEWHERE", "GENERATION_VI"), `/pokedex/meu-progresso/${CID}/faltam?situacao=outra-colecao&geracao=GENERATION_VI`);
  assert.equal(missingHref(CID, "AVAILABLE"), `/pokedex/meu-progresso/${CID}/faltam?situacao=pronto`);
  for (const sit of SITUATIONS) assert.equal(parseSituation(Object.fromEntries(new URL(missingHref(CID, sit), "http://x").searchParams)), sit);
});

test("contagens do filtro: geração escolhida ou escopo", () => {
  const s = parseMissingSummary([...GENS, SCOPE]);
  assert.ok(s && s !== "invalid");
  assert.equal(situationCount(countsFor(s, "GENERATION_VI"), "AVAILABLE"), 58);
  assert.equal(situationCount(countsFor(s, null), "NOT_FOUND"), 45);
  assert.equal(situationCount(countsFor(s, "GENERATION_X"), "ELSEWHERE"), 13);
});

function row(n: number, extra: Record<string, unknown> = {}) {
  return {
    pokedex_position_id: `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`, position_number: n, species_id: "s", species_name: `P${n}`,
    generation_code: "GENERATION_VI", generation_ordinal: 6, species_artwork_path: null, situation: "ELSEWHERE", copies_available: 0,
    copies_elsewhere: 2, held_unlinked: false, elsewhere_collection_names: ["Ativa"], elsewhere_collection_archived: [false],
    elsewhere_collection_count: 1, elsewhere_archived_count: 0, total_count: 71, ...extra,
  };
}

test("5400 → página: D6 alinhado, ativas primeiro preservado, +N e arquivadas ocultas", () => {
  const page = parseMissingPage([
    row(650, { elsewhere_collection_names: ["A", "B", "Z"], elsewhere_collection_archived: [false, false, true], elsewhere_collection_count: 5, elsewhere_archived_count: 2 }),
  ], "ELSEWHERE");
  assert.ok(page);
  const item = page.items[0] as MissingPosition;
  assert.deepEqual(item.others, [{ name: "A", archived: false }, { name: "B", archived: false }, { name: "Z", archived: true }]);
  assert.equal(othersOverflow(item), 2);
  assert.equal(hiddenArchived(item), 1);
  assert.equal(othersAccessibleLabel(item), "Cartas em: A, B, Z (arquivada) e mais 2 (1 arquivada)");
  assert.equal(page.total, 71);
});

test("5400 incoerente → página inválida (nunca uma lista menor em silêncio)", () => {
  assert.equal(parseMissingPage([row(1, { elsewhere_collection_archived: [] })], "ELSEWHERE"), null); // desalinhado
  assert.equal(parseMissingPage([row(1, { elsewhere_collection_names: ["a", "b", "c", "d"], elsewhere_collection_archived: [false, false, false, false], elsewhere_collection_count: 4 })], "ELSEWHERE"), null);
  assert.equal(parseMissingPage([row(1, { elsewhere_collection_count: 2 })], "ELSEWHERE"), null); // 1 nome para 2 coleções
  assert.equal(parseMissingPage([row(1)], "AVAILABLE"), null); // situação diferente da pedida
  assert.equal(parseMissingPage("x", "ELSEWHERE"), null);
  assert.deepEqual(parseMissingPage([], "NOT_FOUND"), { items: [], total: 0 });
});

test("paginação: próximo deslocamento e junção sem repetir", () => {
  assert.equal(nextMissingOffset(60, 401), 60);
  assert.equal(nextMissingOffset(401, 401), null);
  const a = parseMissingPage([row(1), row(2)], "ELSEWHERE")!.items;
  const b = parseMissingPage([row(2), row(3)], "ELSEWHERE")!.items;
  assert.deepEqual(appendPage(a, b).map((i) => i.number), [1, 2, 3]);
});

test("textos: quantidades por situação, D4, D5 e vazios", () => {
  assert.equal(copiesLine({ situation: "AVAILABLE", copiesAvailable: 1, copiesElsewhere: 0 }), "1 carta livre");
  assert.equal(copiesLine({ situation: "ELSEWHERE", copiesAvailable: 0, copiesElsewhere: 3 }), "3 cartas em outras coleções");
  assert.equal(copiesLine({ situation: "NOT_FOUND", copiesAvailable: 0, copiesElsewhere: 0 }), null);
  assert.equal(unidentifiedNotice({ unidentifiedCopies: 212, unidentifiedCards: 88 }),
    "212 exemplares de 88 cartas Pokémon do seu acervo ainda não têm espécie identificada no catálogo e não entram nesta classificação.");
  assert.equal(unidentifiedNotice({ unidentifiedCopies: 0, unidentifiedCards: 0 }), null);
  assert.equal(heldUnlinkedSummary(0), null);
  assert.equal(heldUnlinkedSummary(2), "2 Pokémon têm carta nesta coleção sem vínculo.");
  assert.match(emptyListText("AVAILABLE", "Geração VI"), /Nenhum Pokémon pronto para conquistar na Geração VI\./);
  // D4 nunca afirma algo sobre um Pokémon específico.
  assert.doesNotMatch(unidentifiedNotice({ unidentifiedCopies: 1, unidentifiedCards: 1 })!, /este Pokémon|deste Pokémon/);
});

// --- Estrutura: integração, ações existentes, nenhuma escrita nova ---
const read = (p: string) => readFileSync(new URL(p, import.meta.url), "utf8");
const browser = read("../../components/pokedex/progress/missing-browser.tsx");
const view = read("../../components/pokedex/progress/missing-view.tsx");
const progress = read("../../components/pokedex/progress/my-progress-view.tsx");
const queries = read("./missing-queries.ts");
const action = read("../../app/pokedex/meu-progresso/[id]/faltam/actions.ts");
const page = read("../../app/pokedex/meu-progresso/[id]/faltam/page.tsx");

test("leituras só pelas 5399/5400; nenhuma escrita nova", () => {
  assert.deepEqual([...queries.matchAll(/\.rpc\("([a-z_]+)"/g)].map((m) => m[1]), ["get_my_pokedex_missing_summary", "get_my_pokedex_missing_positions"]);
  assert.doesNotMatch(action + browser + view, /\.rpc\(|linkPokedex|allocate|deallocate|insert|update\(|delete\(/i);
  assert.match(queries, /p_limit: MISSING_PAGE_SIZE/);
});

test("ação de 'pronto' = lote existente filtrado; D5 leva ao painel existente na coleção", () => {
  assert.match(browser, /<PokedexBulkLauncher[\s\S]*?generation=\{generation\}/);
  assert.match(browser, /pokedexHref\(collectionId, "faltam", item\.generationCode \|\| null, item\.number, collectionBase\)/);
  assert.match(browser, /item\.heldUnlinked \? \(/);
});

test("titular apenas; geração fora do escopo volta ao endereço canônico; arquivada como na P8-A", () => {
  assert.match(page, /if \(!collection \|\| !isPokedexCollection\(collection\)\) notFound\(\);/);
  assert.match(page, /redirect\(missingHref\(collectionId, situation\)\)/);
  assert.match(page, /kind: "archived"/);
  assert.match(view, /Coleção arquivada/);
});

test("P8-A (P8-UX): a trilha usa a soma canônica da P8-B; uma ação para o detalhe; completude e lote preservados", () => {
  // Faltantes = prontas + em outra coleção + sem carta (5399), na mesma faixa do conquistado.
  assert.match(progress, /summary\.scope\.available/);
  assert.match(progress, /summary\.scope\.elsewhere/);
  assert.match(progress, /summary\.scope\.notFound/);
  assert.match(progress, /Ver o que falta/);
  assert.match(progress, /missing === "failed"/);
  // Ressalva D4/D5 acessível, sem virar quarta situação.
  assert.match(progress, /summary\.unidentifiedCopies > 0/);
  assert.match(progress, /heldUnlinkedSummary\(summary\.scope\.heldUnlinked\)/);
  // Recomendação e lote da P8-A continuam lá; nenhuma escrita nova.
  assert.match(progress, /function NextConquest/);
  assert.match(progress, /function ProgressHeader/);
  assert.doesNotMatch(progress, /\.rpc\(/);
});

test("harmonização: tipos por número só para os itens da página; rótulo do card inclui tipos e destino", () => {
  const fire: MissingTypes = { primaryCode: "FIRE", primaryLabel: "Fogo", secondaryCode: "FLYING", secondaryLabel: "Voador" };
  const index = new Map<number, MissingTypes>([[6, fire], [7, { primaryCode: "WATER", primaryLabel: "Água", secondaryCode: null, secondaryLabel: null }]]);
  assert.deepEqual(pickTypes(index, [{ number: 6 }, { number: 999 }]), { 6: fire });
  assert.deepEqual(pickTypes(null, [{ number: 6 }]), {});
  const item: MissingPosition = {
    positionId: CID, number: 6, speciesId: CID, speciesName: "Charizard", generationCode: "GEN_1", artworkPath: null,
    situation: "NOT_FOUND", copiesAvailable: 0, copiesElsewhere: 0, heldUnlinked: true,
    others: [], othersCount: 0, othersArchivedCount: 0,
  };
  const label = missingCardLabel(item, fire);
  assert.match(label, /^Nº 0006, Charizard\. Fogo e Voador\./);
  assert.match(label, /sem vínculo/);
  assert.match(label, /ver na coleção$/);
  assert.doesNotMatch(missingCardLabel(item, undefined), /Fogo/);
});
